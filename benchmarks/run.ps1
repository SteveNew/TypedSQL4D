<#
.SYNOPSIS
    Builds the benchmark with optimisation on and runs it. SQL Server is measured when
    TYPEDSQL_TEST_SQLSERVER names a database ending in _Test.

.EXAMPLE
    .\benchmarks\run.ps1
#>
[CmdletBinding()]
param(
    [string]$Delphi = '37.0',
    [ValidateSet('Win32', 'Win64')]
    [string]$Platform = 'Win64'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$Root = Split-Path $PSScriptRoot -Parent
$studio = "C:\Program Files (x86)\Embarcadero\Studio\$Delphi"
$compiler = Join-Path $studio $(if ($Platform -eq 'Win32') { 'bin\dcc32.exe' } else { 'bin\dcc64.exe' })
$lib = Join-Path $studio "lib\$($Platform.ToLower())\release"
$units = @($lib, "$Root\source\Core", "$Root\source\ADO", "$Root\source\FireDAC") -join ';'
$out = Join-Path $Root "build\benchmark-$Platform"
New-Item -ItemType Directory -Force $out | Out-Null

Push-Location $PSScriptRoot
try {
    $log = & $compiler -B -Q '-$O+' '-$D-' '-DRELEASE' '-NSSystem;System.Win;Winapi;Data;Data.Win' "-U$units" "-E$out" "-NU$out" Benchmark.dpr 2>&1
    if ($LASTEXITCODE -ne 0) { $log | ForEach-Object { Write-Host $_ }; exit 1 }
} finally {
    Pop-Location
}
& (Join-Path $out 'Benchmark.exe') (Join-Path $Root 'build\benchmark.md')
exit $LASTEXITCODE
