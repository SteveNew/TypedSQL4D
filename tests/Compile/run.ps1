<#
.SYNOPSIS
    Checks that statements which must not compile are rejected, each with the expected error.
    build.ps1 runs this.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Compiler,
    [Parameter(Mandatory)][string]$UnitPath,
    [Parameter(Mandatory)][string]$Output
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$source = Join-Path $PSScriptRoot 'CompileChecks.dpr'
New-Item -ItemType Directory -Force $Output | Out-Null
$common = @('-B', '-Q', '-NSSystem;System.Win;Winapi;Data', "-U$UnitPath", "-E$Output", "-NU$Output")

$failed = 0
Push-Location $PSScriptRoot
try {
    $log = & $Compiler @common 'CompileChecks.dpr' 2>&1
    if ($LASTEXITCODE -ne 0) { $log | ForEach-Object { Write-Host $_ }; Write-Host 'CompileChecks does not compile without cases.'; exit 1 }
    $cases = Select-String -Path $source -Pattern '// CASE (\w+) (E\d+)' | ForEach-Object { $_.Matches[0] }
    foreach ($case in $cases) {
        $name = $case.Groups[1].Value
        $code = $case.Groups[2].Value
        $log = (& $Compiler @common "-D$name" 'CompileChecks.dpr' 2>&1) -join "`n"
        if ($LASTEXITCODE -eq 0) { Write-Host "   $name compiled, but must not."; $failed++ }
        elseif ($log -notmatch "Error: $code ") { Write-Host "   $name failed for another reason than ${code}:"; Write-Host $log; $failed++ }
    }
} finally {
    Pop-Location
}
if ($failed) { exit 1 }
Write-Host "   Compile checks: $(@($cases).Count) statements rejected as expected."
exit 0
