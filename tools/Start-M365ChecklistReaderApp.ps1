<#
.SYNOPSIS
Opens the Microsoft 365 Checklist Reader window.

.DESCRIPTION
Start-M365ChecklistReader.cmd, in the folder above this one, runs this script.
It loads the module from the src folder and opens the app window. It installs
nothing and changes no setting of the computer.

If the window cannot open, the reason is shown in a message box and in the
console window.

.EXAMPLE
powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File .\tools\Start-M365ChecklistReaderApp.ps1
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$root = Split-Path -Path $PSScriptRoot -Parent
$manifest = Join-Path -Path $root -ChildPath 'src\M365ChecklistReader\M365ChecklistReader.psd1'

try {
    # PowerShell reads a square bracket in a path as a pattern, so the module of a
    # folder beside this one could be loaded instead. Nothing is loaded then. The
    # launcher makes the same check: with -File, Windows PowerShell 5.1 can take the
    # script of the other folder before this line is reached.
    if ($root -match '\[') {
        throw "The name of the folder, or of a folder above it, holds a square bracket: $root`r`nWindows PowerShell can then load files from another folder. Nothing was loaded. Rename the folder, or move it to one without square brackets, and start again."
    }
    Import-Module -Name $manifest -Force
    Show-M365ChecklistReader
}
catch {
    $problem = "Microsoft 365 Checklist Reader could not start.`r`n`r`n$($_.Exception.Message)`r`n`r`nSee the README file, section 'If the app does not start'."
    Write-Output $problem
    try {
        Add-Type -AssemblyName PresentationFramework
        [void][System.Windows.MessageBox]::Show($problem, 'Microsoft 365 Checklist Reader')
    }
    catch {
        # Nobody has seen the reason. The launcher opens a console that can be seen.
        Write-Output 'A message box could not be shown.'
        exit 1
    }
    # 10 tells the launcher that the person has seen the reason already.
    exit 10
}
exit 0
