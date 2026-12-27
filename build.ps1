<#
.SYNOPSIS
    Checks source headers, compiles the packages and tests, and runs the tests.

.PARAMETER Delphi
    RAD Studio BDS version(s) to build with (default 37.0).

.PARAMETER Platform
    Target platform(s) (default Win32 and Win64).

.EXAMPLE
    pwsh ./build.ps1
#>

[CmdletBinding()]
param(
    [string[]]$Delphi = @('37.0'),
    [ValidateSet('Win32', 'Win64')]
    [string[]]$Platform = @('Win32', 'Win64')
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$Root = $PSScriptRoot

# --- every Delphi source file: UTF-8 with BOM, starting with the header ------
$problems = @()
$sources = Get-ChildItem -Path (Join-Path $Root 'source'), (Join-Path $Root 'tests'), (Join-Path $Root 'packages'), (Join-Path $Root 'samples'), (Join-Path $Root 'benchmarks'), (Join-Path $Root 'tools') `
    -Recurse -File -Include *.pas, *.dpr, *.dpk, *.inc -ErrorAction SilentlyContinue
foreach ($file in $sources) {
    $bytes = [IO.File]::ReadAllBytes($file.FullName)
    if ($bytes.Length -lt 3 -or $bytes[0] -ne 0xEF -or $bytes[1] -ne 0xBB -or $bytes[2] -ne 0xBF) {
        $problems += "No UTF-8 BOM: $($file.FullName)"
    }
    $text = [IO.File]::ReadAllText($file.FullName)
    if (-not $text.StartsWith('{*') -or $text -notmatch 'Licensed under the MIT License') {
        $problems += "Missing source header: $($file.FullName)"
    }
}
if ($problems) { $problems | ForEach-Object { Write-Host "  FAIL  $_" -ForegroundColor Red }; exit 1 }

function Invoke-Compiler([string]$Compiler, [string]$Directory, [string[]]$Arguments) {
    Push-Location $Directory
    try {
        $output = & $Compiler @Arguments 2>&1
        $code = $LASTEXITCODE
    } finally {
        Pop-Location
    }
    # W1025: an unrecognised attribute is silently ignored, so treat it as an error
    if ($code -ne 0 -or ($output -match 'W1025')) {
        $output | ForEach-Object { Write-Host $_ }
        Write-Host "Compile failed in $Directory" -ForegroundColor Red
        exit 1
    }
}

# Runs a program with a time limit, so that one stuck test cannot block the whole build. Returns the output
# (standard output, then standard error) as lines and leaves the exit code in $LASTEXITCODE. A program that
# does not finish in time is stopped, with everything it started, and the build ends.
function Invoke-Program([string]$Path, [string[]]$Arguments = @(), [int]$TimeoutSeconds = 300) {
    $log = [IO.Path]::GetTempFileName()
    try {
        $start = @{ FilePath = $Path; NoNewWindow = $true; PassThru = $true; RedirectStandardOutput = $log; RedirectStandardError = "$log.err" }
        if ($Arguments.Count -gt 0) {
            $start.ArgumentList = @($Arguments | ForEach-Object { if ($_ -match '\s') { '"' + $_ + '"' } else { $_ } })
        }
        $process = Start-Process @start
        $null = $process.Handle
        if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
            & taskkill /PID $process.Id /T /F | Out-Null
            Write-Host "$(Split-Path $Path -Leaf) did not finish within $TimeoutSeconds seconds and was stopped." -ForegroundColor Red
            exit 1
        }
        $process.WaitForExit()
        $global:LASTEXITCODE = $process.ExitCode
        Get-Content $log
        Get-Content "$log.err"
    } finally {
        Remove-Item $log, "$log.err" -ErrorAction SilentlyContinue
    }
}

foreach ($version in $Delphi) {
    foreach ($target in $Platform) {
        $studio = "C:\Program Files (x86)\Embarcadero\Studio\$version"
        $compiler = Join-Path $studio $(if ($target -eq 'Win32') { 'bin\dcc32.exe' } else { 'bin\dcc64.exe' })
        if (-not (Test-Path $compiler)) { Write-Host "Compiler not found: $compiler" -ForegroundColor Red; exit 1 }
        $lib = Join-Path $studio "lib\$($target.ToLower())\release"

        $units = @($lib, (Join-Path $Root 'source\Core'), (Join-Path $Root 'source\FireDAC'), (Join-Path $Root 'source\ADO'))
        # Some installations lack the precompiled DUnitX units; borrow the sources elsewhere
        if (-not (Test-Path (Join-Path $lib 'DUnitX.TestFramework.dcu'))) {
            $dunitx = Get-ChildItem (Split-Path $studio -Parent) -Directory |
                ForEach-Object { Join-Path $_.FullName 'source\DUnitX' } |
                Where-Object { Test-Path $_ } | Select-Object -Last 1
            if (-not $dunitx) { Write-Host "DUnitX not found for $version $target" -ForegroundColor Red; exit 1 }
            $units += $dunitx
        }
        $unitPath = $units -join ';'

        $out = Join-Path $Root "build\$version-$target"
        $pkgOut = Join-Path $out 'package'
        $testOut = Join-Path $out 'tests'
        New-Item -ItemType Directory -Force $pkgOut, $testOut | Out-Null
        $common = @('-B', '-Q', '-NSSystem;System.Win;Winapi;Data;Data.Win;Datasnap;Vcl')

        Write-Host "== Delphi $version $target"
        Invoke-Compiler $compiler (Join-Path $Root 'packages') ($common + @(
            "-U$lib", "-LE$pkgOut", "-LN$pkgOut", "-NU$pkgOut", 'TypedSQL4D.Core.dpk'))
        $fdOut = Join-Path $out 'package-firedac'
        New-Item -ItemType Directory -Force $fdOut | Out-Null
        Invoke-Compiler $compiler (Join-Path $Root 'packages') ($common + @(
            "-U$lib;$pkgOut", "-LE$pkgOut", "-LN$pkgOut", "-NU$fdOut", 'TypedSQL4D.FireDAC.dpk'))
        $adoOut = Join-Path $out 'package-ado'
        New-Item -ItemType Directory -Force $adoOut | Out-Null
        Invoke-Compiler $compiler (Join-Path $Root 'packages') ($common + @(
            "-U$lib;$pkgOut", "-LE$pkgOut", "-LN$pkgOut", "-NU$adoOut", 'TypedSQL4D.ADO.dpk'))
        Invoke-Compiler $compiler (Join-Path $Root 'tests\Unit') ($common + @(
            "-U$unitPath", "-I$unitPath", "-E$testOut", "-NU$testOut", 'TypedSql4D.UnitTests.dpr'))

        $output = Invoke-Program (Join-Path $testOut 'TypedSql4D.UnitTests.exe')
        if ($LASTEXITCODE -ne 0) {
            $output | ForEach-Object { Write-Host $_ }
            Write-Host "Tests failed on $version $target" -ForegroundColor Red
            exit 1
        }
        $output | Where-Object { $_ -match 'Tests (Found|Passed|Failed|Errored)' } | ForEach-Object { Write-Host "   $_" }

        # integration tests: SQLite through FireDAC, no database installation needed
        $itOut = Join-Path $out 'integration'
        New-Item -ItemType Directory -Force $itOut | Out-Null
        Invoke-Compiler $compiler (Join-Path $Root 'tests\Integration') ($common + @(
            "-U$unitPath", "-I$unitPath", "-E$itOut", "-NU$itOut", 'TypedSql4D.IntegrationTests.dpr'))
        $output = Invoke-Program (Join-Path $itOut 'TypedSql4D.IntegrationTests.exe')
        if ($LASTEXITCODE -ne 0) {
            $output | ForEach-Object { Write-Host $_ }
            Write-Host "Integration tests failed on $version $target" -ForegroundColor Red
            exit 1
        }
        $output | Where-Object { $_ -match 'Tests (Found|Passed|Failed|Errored)' } | ForEach-Object { Write-Host "   integration $_" }

        # statements that must not compile
        & (Join-Path $Root 'tests\Compile\run.ps1') -Compiler $compiler -UnitPath $unitPath -Output (Join-Path $out 'compile')
        if ($LASTEXITCODE -ne 0) { throw 'Compile checks failed.' }

        # the benchmark is compiled here and run on demand with benchmarks\run.ps1
        $bmOut = Join-Path $out 'benchmark'
        New-Item -ItemType Directory -Force $bmOut | Out-Null
        Invoke-Compiler $compiler (Join-Path $Root 'benchmarks') ($common + @(
            "-U$unitPath", "-E$bmOut", "-NU$bmOut", 'Benchmark.dpr'))

        # SQL Server tests: always compiled; run when a test database is configured
        $msOut = Join-Path $out 'sqlserver'
        New-Item -ItemType Directory -Force $msOut | Out-Null
        Invoke-Compiler $compiler (Join-Path $Root 'tests\SqlServer') ($common + @(
            "-U$unitPath", "-I$unitPath", "-E$msOut", "-NU$msOut", 'TypedSql4D.SqlServerTests.dpr'))
        if ($env:TYPEDSQL_TEST_SQLSERVER) {
            $output = Invoke-Program (Join-Path $msOut 'TypedSql4D.SqlServerTests.exe')
            if ($LASTEXITCODE -ne 0) {
                $output | ForEach-Object { Write-Host $_ }
                Write-Host "SQL Server tests failed on $version $target" -ForegroundColor Red
                exit 1
            }
            $output | Where-Object { $_ -match 'Tests (Found|Passed|Failed|Errored)' } | ForEach-Object { Write-Host "   sqlserver $_" }
        } else {
            Write-Host '   SQL Server tests SKIPPED: set TYPEDSQL_TEST_SQLSERVER to run them.' -ForegroundColor Yellow
        }

        # PostgreSQL tests: always compiled; run on Win64 when a test database is configured (the client library is 64-bit)
        $pgOut = Join-Path $out 'postgresql'
        New-Item -ItemType Directory -Force $pgOut | Out-Null
        Invoke-Compiler $compiler (Join-Path $Root 'tests\PostgreSql') ($common + @(
            "-U$unitPath", "-I$unitPath", "-E$pgOut", "-NU$pgOut", 'TypedSql4D.PostgreSqlTests.dpr'))
        if ($env:TYPEDSQL_TEST_POSTGRES -and $target -eq 'Win64') {
            $output = Invoke-Program (Join-Path $pgOut 'TypedSql4D.PostgreSqlTests.exe')
            if ($LASTEXITCODE -ne 0) {
                $output | ForEach-Object { Write-Host $_ }
                Write-Host "PostgreSQL tests failed on $version $target" -ForegroundColor Red
                exit 1
            }
            $output | Where-Object { $_ -match 'Tests (Found|Passed|Failed|Errored)' } | ForEach-Object { Write-Host "   postgresql $_" }
        } else {
            Write-Host '   PostgreSQL tests SKIPPED: set TYPEDSQL_TEST_POSTGRES and build for Win64 to run them.' -ForegroundColor Yellow
        }

        # Firebird tests: always compiled; run on Win64 (the 64-bit client library) once for every server in
        # TYPEDSQL_TEST_FIREBIRD, whose connections are separated by |
        $fbOut = Join-Path $out 'firebird'
        New-Item -ItemType Directory -Force $fbOut | Out-Null
        Invoke-Compiler $compiler (Join-Path $Root 'tests\Firebird') ($common + @(
            "-U$unitPath", "-I$unitPath", "-E$fbOut", "-NU$fbOut", 'TypedSql4D.FirebirdTests.dpr'))
        if ($env:TYPEDSQL_TEST_FIREBIRD -and $target -eq 'Win64') {
            $allServers = $env:TYPEDSQL_TEST_FIREBIRD
            foreach ($server in ($allServers -split '\|' | Where-Object { $_ })) {
                $env:TYPEDSQL_TEST_FIREBIRD = $server
                $output = Invoke-Program (Join-Path $fbOut 'TypedSql4D.FirebirdTests.exe')
                $code = $LASTEXITCODE
                $env:TYPEDSQL_TEST_FIREBIRD = $allServers
                if ($code -ne 0) {
                    $output | ForEach-Object { Write-Host $_ }
                    Write-Host "Firebird tests failed on $version $target" -ForegroundColor Red
                    exit 1
                }
                $output | Where-Object { $_ -match 'Tests (Found|Passed|Failed|Errored)' } | ForEach-Object { Write-Host "   firebird $_" }
            }
        } else {
            Write-Host '   Firebird tests SKIPPED: set TYPEDSQL_TEST_FIREBIRD and build for Win64 to run them.' -ForegroundColor Yellow
        }

        # InterBase tests: always compiled; run on Win64 (the 64-bit client library) once for every server in
        # TYPEDSQL_TEST_INTERBASE, whose connections are separated by |. Only one InterBase server can run on
        # a developer licence, so list the one that is running.
        $ibOut = Join-Path $out 'interbase'
        New-Item -ItemType Directory -Force $ibOut | Out-Null
        Invoke-Compiler $compiler (Join-Path $Root 'tests\InterBase') ($common + @(
            "-U$unitPath", "-I$unitPath", "-E$ibOut", "-NU$ibOut", 'TypedSql4D.InterBaseTests.dpr'))
        if ($env:TYPEDSQL_TEST_INTERBASE -and $target -eq 'Win64') {
            $allServers = $env:TYPEDSQL_TEST_INTERBASE
            foreach ($server in ($allServers -split '\|' | Where-Object { $_ })) {
                $env:TYPEDSQL_TEST_INTERBASE = $server
                $output = Invoke-Program (Join-Path $ibOut 'TypedSql4D.InterBaseTests.exe')
                $code = $LASTEXITCODE
                $env:TYPEDSQL_TEST_INTERBASE = $allServers
                if ($code -ne 0) {
                    $output | ForEach-Object { Write-Host $_ }
                    Write-Host "InterBase tests failed on $version $target" -ForegroundColor Red
                    exit 1
                }
                $output | Where-Object { $_ -match 'Tests (Found|Passed|Failed|Errored)' } | ForEach-Object { Write-Host "   interbase $_" }
            }
        } else {
            Write-Host '   InterBase tests SKIPPED: set TYPEDSQL_TEST_INTERBASE and build for Win64 to run them.' -ForegroundColor Yellow
        }

        # the SQL survey tool stands alone: runtime library only
        $surveyOut = Join-Path $out 'survey'
        New-Item -ItemType Directory -Force $surveyOut | Out-Null
        $surveyUnits = (@($units | Where-Object { $_ -notlike (Join-Path $Root 'source') + '*' }) + (Join-Path $Root 'tools\SqlSurvey')) -join ';'
        Invoke-Compiler $compiler (Join-Path $Root 'tests\Survey') ($common + @(
            "-U$surveyUnits", "-I$surveyUnits", "-E$surveyOut", "-NU$surveyOut", 'TypedSql4D.SurveyTests.dpr'))
        $output = Invoke-Program (Join-Path $surveyOut 'TypedSql4D.SurveyTests.exe')
        if ($LASTEXITCODE -ne 0) {
            $output | ForEach-Object { Write-Host $_ }
            Write-Host "Survey tests failed on $version $target" -ForegroundColor Red
            exit 1
        }
        $output | Where-Object { $_ -match 'Tests (Found|Passed|Failed|Errored)' } | ForEach-Object { Write-Host "   survey $_" }
        Invoke-Compiler $compiler (Join-Path $Root 'tools\SqlSurvey') ($common + @(
            "-U$surveyUnits", "-E$surveyOut", "-NU$surveyOut", 'SqlSurvey.dpr'))
        $output = Invoke-Program (Join-Path $surveyOut 'SqlSurvey.exe') @((Join-Path $Root 'samples'), '-out', (Join-Path $surveyOut 'samples-report'))
        if ($LASTEXITCODE -ne 0) {
            $output | ForEach-Object { Write-Host $_ }
            Write-Host "SqlSurvey failed on $version $target" -ForegroundColor Red
            exit 1
        }
        Write-Host '   SqlSurvey ran on the samples.'

        # samples are compiled and run, so that they cannot silently fall out of date
        $sampleOut = Join-Path $out 'samples'
        New-Item -ItemType Directory -Force $sampleOut | Out-Null
        Invoke-Compiler $compiler (Join-Path $Root 'samples\SqlPreview') ($common + @(
            "-U$unitPath", "-E$sampleOut", "-NU$sampleOut", 'SqlPreview.dpr'))
        $output = Invoke-Program (Join-Path $sampleOut 'SqlPreview.exe')
        if ($LASTEXITCODE -ne 0) {
            $output | ForEach-Object { Write-Host $_ }
            Write-Host "Sample SqlPreview failed on $version $target" -ForegroundColor Red
            exit 1
        }
        Write-Host '   Sample SqlPreview ran.'

        Invoke-Compiler $compiler (Join-Path $Root 'samples\SQLiteDemo') ($common + @(
            "-U$unitPath", "-E$sampleOut", "-NU$sampleOut", 'SQLiteDemo.dpr'))
        $output = Invoke-Program (Join-Path $sampleOut 'SQLiteDemo.exe')
        if ($LASTEXITCODE -ne 0) {
            $output | ForEach-Object { Write-Host $_ }
            Write-Host "Sample SQLiteDemo failed on $version $target" -ForegroundColor Red
            exit 1
        }
        Write-Host '   Sample SQLiteDemo ran.'

        # the VCL sample is always compiled; its data layer is run when a test database is set
        Invoke-Compiler $compiler (Join-Path $Root 'samples\CustomerBrowser') ($common + @(
            "-U$unitPath", "-E$sampleOut", "-NU$sampleOut", 'CustomerBrowser.dpr'))
        if ($env:TYPEDSQL_TEST_SQLSERVER) {
            $null = Invoke-Program (Join-Path $sampleOut 'CustomerBrowser.exe') @('/smoke')
            if ($LASTEXITCODE -ne 0) { Write-Host "Sample CustomerBrowser failed on $version $target" -ForegroundColor Red; exit 1 }
            Write-Host '   Sample CustomerBrowser smoke test ran.'
        } else {
            Write-Host '   Sample CustomerBrowser compiled.'
        }
    }
}
Write-Host 'Build and tests passed.' -ForegroundColor Green
