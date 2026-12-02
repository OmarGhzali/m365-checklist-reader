<#
.SYNOPSIS
Runs the checks for this repository: parser, PSScriptAnalyzer and Pester.

.DESCRIPTION
Parses every PowerShell file. Runs PSScriptAnalyzer if it is installed, and the
Pester tests if Pester 5 or later is installed. It installs nothing.

With -Strict, a missing PSScriptAnalyzer or Pester 5 is an error. The GitHub
Actions workflow uses -Strict.

.EXAMPLE
.\tools\Invoke-LocalCheck.ps1
#>
[CmdletBinding()]
param(
    [switch]$Strict
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Path $PSScriptRoot -Parent
$failed = $false

Write-Output 'Parser check'
$files = @(Get-ChildItem -LiteralPath $root -Recurse -File | Where-Object { $_.FullName -notmatch '[\\/]\.git[\\/]' -and @('.ps1', '.psm1', '.psd1') -contains $_.Extension })
$parseErrorCount = 0
foreach ($file in $files) {
    $tokens = $null
    $parseErrors = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$tokens, [ref]$parseErrors)
    foreach ($parseError in @($parseErrors)) {
        $parseErrorCount++
        Write-Output "  $($file.FullName):$($parseError.Extent.StartLineNumber): $($parseError.Message)"
    }
}
Write-Output "  Files parsed: $($files.Count). Parse errors: $parseErrorCount."
if ($parseErrorCount -gt 0) { $failed = $true }

Write-Output 'PSScriptAnalyzer'
if (Get-Module -ListAvailable -Name PSScriptAnalyzer) {
    Import-Module PSScriptAnalyzer
    $settings = Join-Path -Path $root -ChildPath 'PSScriptAnalyzerSettings.psd1'
    $findings = @(
        Invoke-ScriptAnalyzer -Path (Join-Path -Path $root -ChildPath 'src') -Recurse -Settings $settings
        Invoke-ScriptAnalyzer -Path (Join-Path -Path $root -ChildPath 'tools') -Recurse -Settings $settings
    )
    foreach ($finding in $findings) {
        Write-Output "  $($finding.Severity) $($finding.RuleName) $($finding.ScriptName):$($finding.Line) $($finding.Message)"
    }
    Write-Output "  Findings: $($findings.Count)."
    if ($findings.Count -gt 0) { $failed = $true }
}
elseif ($Strict) {
    Write-Output '  PSScriptAnalyzer is not installed.'
    $failed = $true
}
else {
    Write-Output '  Skipped. PSScriptAnalyzer is not installed.'
}

Write-Output 'Pester'
# If an earlier step already loaded Pester 5, use that copy. A second version
# cannot be loaded into the same session.
$loaded = Get-Module -Name Pester | Where-Object { $_.Version.Major -ge 5 } | Select-Object -First 1
$pester = $loaded
if ($null -eq $pester) {
    $pester = Get-Module -ListAvailable -Name Pester | Where-Object { $_.Version.Major -ge 5 } | Sort-Object -Property Version -Descending | Select-Object -First 1
}
if ($null -ne $pester) {
    if ($null -eq $loaded) { Import-Module $pester.Path -Force }
    Write-Output "  Pester $($pester.Version)"
    $configuration = New-PesterConfiguration
    $configuration.Run.Path = Join-Path -Path $root -ChildPath 'tests'
    $configuration.Run.PassThru = $true
    $configuration.Output.Verbosity = 'Detailed'
    $run = Invoke-Pester -Configuration $configuration
    Write-Output "  Passed: $($run.PassedCount). Failed: $($run.FailedCount). Skipped: $($run.SkippedCount)."
    if ($run.FailedCount -gt 0 -or $run.Result -ne 'Passed') { $failed = $true }
}
elseif ($Strict) {
    Write-Output '  Pester 5 is not installed.'
    $failed = $true
}
else {
    Write-Output '  Skipped. Pester 5 is not installed.'
}

if ($failed) {
    Write-Output 'Result: failed.'
    exit 1
}
Write-Output 'Result: passed.'
exit 0
