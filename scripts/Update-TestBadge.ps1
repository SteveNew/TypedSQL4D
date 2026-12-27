<#
.SYNOPSIS
    Rebuilds docs/badges/tests-passed.svg from the current test run output.

.DESCRIPTION
    Compiles the DUnitX console test projects with the Delphi command-line compiler,
    runs each executable, parses the "Tests Passed / Failed / Errored" lines, then
    writes an SVG badge into docs/badges/tests-passed.svg.  Test projects that do not
    exist yet are skipped; if none exist, the badge says "no tests yet".
    No external services are contacted.

.PARAMETER Delphi
    RAD Studio BDS version to build with (default 37.0).

.EXAMPLE
    .\scripts\Update-TestBadge.ps1

.EXAMPLE
    .\scripts\Update-TestBadge.ps1 -Delphi 23.0 -Platform Win64
#>

[CmdletBinding()]
param(
    [string]$Delphi = '37.0',
    [ValidateSet('Win32', 'Win64')]
    [string]$Platform = 'Win32'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------------------
# Paths
# ---------------------------------------------------------------------------
$RepoRoot  = Split-Path $PSScriptRoot -Parent
$Studio    = "C:\Program Files (x86)\Embarcadero\Studio\$Delphi"
$Compiler  = Join-Path $Studio $(if ($Platform -eq 'Win32') { 'bin\dcc32.exe' } else { 'bin\dcc64.exe' })
$LibDir    = Join-Path $Studio "lib\$($Platform.ToLower())\release"
$OutDir    = Join-Path $RepoRoot "build\badge\$Delphi-$Platform"
$BadgePath = Join-Path $RepoRoot 'docs\badges\tests-passed.svg'

# Add further test projects (e.g. integration tests) here
$TestProjects = @(
    'tests\Unit\TypedSql4D.UnitTests.dpr'
    'tests\Integration\TypedSql4D.IntegrationTests.dpr'
)
# The SQL Server tests need a test database, see README
if ($env:TYPEDSQL_TEST_SQLSERVER) {
    $TestProjects += 'tests\SqlServer\TypedSql4D.SqlServerTests.dpr'
}

# The PostgreSQL tests need a local test database and the 64-bit client library, see README
if ($env:TYPEDSQL_TEST_POSTGRES -and $Platform -eq 'Win64') {
    $TestProjects += 'tests\PostgreSql\TypedSql4D.PostgreSqlTests.dpr'
}

# The Firebird tests need local test databases and the 64-bit client library; the badge counts the first one
if ($env:TYPEDSQL_TEST_FIREBIRD -and $Platform -eq 'Win64') {
    $env:TYPEDSQL_TEST_FIREBIRD = ($env:TYPEDSQL_TEST_FIREBIRD -split '\|')[0]
    $TestProjects += 'tests\Firebird\TypedSql4D.FirebirdTests.dpr'
}

# The InterBase tests need a local test database and the 64-bit client library; the badge counts the first one
if ($env:TYPEDSQL_TEST_INTERBASE -and $Platform -eq 'Win64') {
    $env:TYPEDSQL_TEST_INTERBASE = ($env:TYPEDSQL_TEST_INTERBASE -split '\|')[0]
    $TestProjects += 'tests\InterBase\TypedSql4D.InterBaseTests.dpr'
}

$SourceDirs = @(
    'source\Core'
    'source\ADO'
    'source\FireDAC'
)

# ---------------------------------------------------------------------------
# Build and run
# ---------------------------------------------------------------------------
function Get-UnitPath {
    $paths = @($LibDir)
    $paths += $SourceDirs | ForEach-Object { Join-Path $RepoRoot $_ } | Where-Object { Test-Path $_ }

    # Some installations lack the precompiled DUnitX units; borrow the sources
    # from another installed Studio version in that case.
    if (-not (Test-Path (Join-Path $LibDir 'DUnitX.TestFramework.dcu'))) {
        $dunitx = Get-ChildItem (Split-Path $Studio -Parent) -Directory |
            ForEach-Object { Join-Path $_.FullName 'source\DUnitX' } |
            Where-Object { Test-Path $_ } |
            Select-Object -Last 1
        if (-not $dunitx) { throw "DUnitX not found for Delphi $Delphi $Platform." }
        $paths += $dunitx
    }
    $paths -join ';'
}

function Invoke-TestProject([string]$Project) {
    $source = Join-Path $RepoRoot $Project
    $name   = [IO.Path]::GetFileNameWithoutExtension($source)
    $unit   = Get-UnitPath

    New-Item -ItemType Directory -Force $OutDir | Out-Null

    Write-Host "Building $name..."
    Push-Location (Split-Path $source -Parent)
    try {
        $build = & $Compiler -B -Q '-NSSystem;System.Win;Winapi;Data;Data.Win;Datasnap' "-U$unit" "-I$unit" `
            "-E$OutDir" "-NU$OutDir" (Split-Path $source -Leaf) 2>&1
        if ($LASTEXITCODE -ne 0) { throw "Build of $name failed:`n$($build -join "`n")" }
    } finally {
        Pop-Location
    }

    Write-Host "Running $name..."
    $output = & (Join-Path $OutDir "$name.exe") 2>&1
    $exitCode = $LASTEXITCODE
    $passed = $null; $failed = 0
    foreach ($line in $output) {
        if ($line -match 'Tests Passed\s*:\s*(\d+)')  { $passed = [int]$Matches[1] }
        if ($line -match 'Tests Failed\s*:\s*(\d+)')  { $failed += [int]$Matches[1] }
        if ($line -match 'Tests Errored\s*:\s*(\d+)') { $failed += [int]$Matches[1] }
    }
    # A crash must never turn into a green badge
    if ($null -eq $passed) { throw "$name printed no test summary (exit code $exitCode)." }
    if ($exitCode -ne 0 -and $failed -eq 0) { throw "$name exited with code $exitCode without reporting failures." }

    Write-Host "  Passed=$passed  Failed=$failed"
    [PSCustomObject]@{ Passed = $passed; Failed = $failed }
}

$existing = @($TestProjects | Where-Object { Test-Path (Join-Path $RepoRoot $_) })
$totalPassed = 0
$totalFailed = 0

if ($existing.Count -gt 0) {
    if (-not (Test-Path $Compiler)) { throw "Compiler not found: $Compiler" }
    foreach ($project in $existing) {
        $result = Invoke-TestProject $project
        $totalPassed += $result.Passed
        $totalFailed += $result.Failed
    }
}

if ($totalFailed -gt 0) {
    $label = "$totalFailed failed"
    $color = '#e05d44'   # red
} elseif ($totalPassed -gt 0) {
    $label = "$totalPassed passed"
    $color = '#4c1'      # green
} else {
    $label = 'no tests yet'
    $color = '#9f9f9f'   # grey
}

Write-Host "Badge: tests | $label"

# ---------------------------------------------------------------------------
# Generate SVG  (shields.io "flat" style, self-contained)
#
# Layout (px):  [  44  |        78        ]  = 122 total
#               "tests"    "$label"
# Text coords are in the 0.1-scaled space (multiply display px by 10).
# ---------------------------------------------------------------------------
$leftW  = 44    # label section width
$rightW = 78    # value section width
$totalW = $leftW + $rightW   # 122

$leftCx  = [int]($leftW  / 2 * 10)   # 220
$rightCx = [int](($leftW + $rightW / 2) * 10)  # 830

$svg = @"
<svg xmlns="http://www.w3.org/2000/svg" width="$totalW" height="20" role="img" aria-label="tests: $label">
  <title>tests: $label</title>
  <linearGradient id="s" x2="0" y2="100%">
    <stop offset="0" stop-color="#bbb" stop-opacity=".1"/>
    <stop offset="1" stop-opacity=".1"/>
  </linearGradient>
  <clipPath id="r">
    <rect width="$totalW" height="20" rx="3" fill="#fff"/>
  </clipPath>
  <g clip-path="url(#r)">
    <rect width="$leftW" height="20" fill="#555"/>
    <rect x="$leftW" width="$rightW" height="20" fill="$color"/>
    <rect width="$totalW" height="20" fill="url(#s)"/>
  </g>
  <g fill="#fff" text-anchor="middle" font-family="DejaVu Sans,Verdana,Geneva,sans-serif" font-size="110">
    <text aria-hidden="true" x="$leftCx" y="150" fill="#010101" fill-opacity=".3" transform="scale(.1)" textLength="290" lengthAdjust="spacing">tests</text>
    <text x="$leftCx" y="140" transform="scale(.1)" textLength="290" lengthAdjust="spacing">tests</text>
    <text aria-hidden="true" x="$rightCx" y="150" fill="#010101" fill-opacity=".3" transform="scale(.1)" textLength="640" lengthAdjust="spacing">$label</text>
    <text x="$rightCx" y="140" transform="scale(.1)" textLength="640" lengthAdjust="spacing">$label</text>
  </g>
</svg>
"@

# Write with UTF-8, no BOM (GitHub renders BOM-prefixed SVGs as raw text)
New-Item -ItemType Directory -Force (Split-Path $BadgePath -Parent) | Out-Null
[System.IO.File]::WriteAllText($BadgePath, $svg.TrimStart(), [System.Text.UTF8Encoding]::new($false))

Write-Host "Badge written to $BadgePath"
if ($totalFailed -gt 0) {
    Write-Warning "$totalFailed test(s) failed — badge shows failure state."
    exit 1
}
