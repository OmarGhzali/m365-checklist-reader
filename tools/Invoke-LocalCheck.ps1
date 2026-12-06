<#
.SYNOPSIS
Runs the checks for this repository: parser, PSScriptAnalyzer and Pester.

.DESCRIPTION
Parses every PowerShell file. Runs PSScriptAnalyzer if it is installed, and the
Pester tests if Pester 5 is installed. It installs nothing.

The tests are written for Pester 5. Another major version is not used.

When a part is skipped, the last line says "not complete" and names the part.
It says "passed" only when all three parts ran and passed.

With -Strict, a missing PSScriptAnalyzer or Pester 5 is an error. The GitHub
Actions workflow uses -Strict.

.EXAMPLE
.\tools\Invoke-LocalCheck.ps1
#>
[CmdletBinding()]
param(
    [switch]$Strict
)

function Get-LocalCheckResult {
    # The last line of the check, and the exit code. A part that was skipped did
    # not pass, so the line never says "passed" when one was.
    param(
        [switch]$Failed,
        [string[]]$Skipped = @(),
        [int]$PartCount = 3
    )

    $names = @($Skipped | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    $skippedText = ''
    if ($names.Count -eq 1) { $skippedText = "1 of $PartCount parts was skipped: $($names[0])." }
    if ($names.Count -gt 1) { $skippedText = "$($names.Count) of $PartCount parts were skipped: $($names -join ', ')." }
    if ($Failed) {
        return [pscustomobject]@{ Line = ("Result: failed. $skippedText").Trim(); ExitCode = 1 }
    }
    if ($names.Count -gt 0) {
        return [pscustomobject]@{ Line = "Result: not complete. $skippedText What ran found no problem. Install what is missing and run again."; ExitCode = 0 }
    }
    return [pscustomobject]@{ Line = 'Result: passed.'; ExitCode = 0 }
}

function Test-LocalCheckPesterVersion {
    # The tests are written for Pester 5.
    param([version]$Version)

    return ($null -ne $Version -and $Version.Major -eq 5)
}

$ErrorActionPreference = 'Stop'
$root = Split-Path -Path $PSScriptRoot -Parent
$failed = $false
$skipped = @()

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
    $skipped += 'PSScriptAnalyzer'
}

Write-Output 'Pester'
# If an earlier step already loaded Pester 5, use that copy. A second version
# cannot be loaded into the same session.
$loaded = Get-Module -Name Pester | Where-Object { Test-LocalCheckPesterVersion -Version $_.Version } | Select-Object -First 1
$pester = $loaded
if ($null -eq $pester) {
    $pester = Get-Module -ListAvailable -Name Pester | Where-Object { Test-LocalCheckPesterVersion -Version $_.Version } | Sort-Object -Property Version -Descending | Select-Object -First 1
}
if ($null -ne $pester) {
    if ($null -eq $loaded) { Import-Module $pester.Path -Force }
    # Another version of Pester may have been loaded before. Make sure of the one in use.
    if (-not (Test-LocalCheckPesterVersion -Version (Get-Module -Name Pester).Version)) {
        throw "Pester $((Get-Module -Name Pester).Version) is loaded in this session, and the tests need Pester 5. Open a new PowerShell window and run the check again."
    }
    Write-Output "  Pester $((Get-Module -Name Pester).Version)"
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
    $skipped += 'Pester'
}

$result = Get-LocalCheckResult -Failed:$failed -Skipped $skipped
Write-Output $result.Line
exit $result.ExitCode
