<#
.SYNOPSIS
Sets the day of a release in the documents: CHANGELOG.md, README.md and ROADMAP.md.

.DESCRIPTION
For the maintainer, on release day. It is not part of the tool and reads no tenant.

The version is the one in the module manifest. In each file, the words "not
released yet" beside that version become the day. The roadmap also gets it as the
day of its last update. Nothing else changes, and nothing is committed.

All three files are checked before the first one is written. If one line is
missing, or the day was set before, no file changes.

.PARAMETER Date
The day, as year-month-day, such as 2027-01-31. There is no default.

.PARAMETER Root
The folder of the repository. The default is the one that holds this script.

.EXAMPLE
.\tools\Set-ReleaseDate.ps1 -Date 2027-01-31
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$Date,
    [string]$Root
)

$ErrorActionPreference = 'Stop'
# Not as a default above: Windows PowerShell 5.1 does not know $PSScriptRoot there.
if (-not $Root) { $Root = Split-Path -Path $PSScriptRoot -Parent }
# The day is written in English, whatever the language of this PC.
$english = [System.Globalization.CultureInfo]::InvariantCulture
$parsed = [datetime]::MinValue
if (-not [datetime]::TryParseExact($Date, 'yyyy-MM-dd', $english, [System.Globalization.DateTimeStyles]::None, [ref]$parsed)) {
    throw "Write the day as year-month-day, such as 2027-01-31. This is not one: $Date"
}
$day = $parsed.ToString('d MMMM yyyy', $english)

$manifest = Import-PowerShellDataFile -LiteralPath (Join-Path -Path $Root -ChildPath 'src\M365ChecklistReader\M365ChecklistReader.psd1')
$version = [string]$manifest.ModuleVersion
$name = [regex]::Escape($version)

$changes = @(
    @{ File = 'CHANGELOG.md'; Pattern = "(?m)^(## $name \()Not released yet(?=\))" }
    @{ File = 'README.md'; Pattern = "(?m)^(Status: version $name, )not released yet(?=\.)" }
    @{ File = 'ROADMAP.md'; Pattern = "(?m)^(- \*\*$name\*\*, )not released yet(?=\.)" }
    @{ File = 'ROADMAP.md'; Pattern = '(Last updated )\d{1,2} [A-Z][a-z]+ \d{4}(?=\.)' }
)
$texts = @{}
foreach ($change in $changes) {
    $file = $change.File
    if (-not $texts.ContainsKey($file)) { $texts[$file] = [System.IO.File]::ReadAllText((Join-Path -Path $Root -ChildPath $file)) }
    $count = [regex]::Matches($texts[$file], $change.Pattern).Count
    if ($count -ne 1) {
        throw "No file was changed. $file must have this once, and has it $count times: $($change.Pattern)"
    }
    $texts[$file] = [regex]::Replace($texts[$file], $change.Pattern, ('${1}' + $day))
}
$utf8 = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false
foreach ($file in @($texts.Keys | Sort-Object)) {
    [System.IO.File]::WriteAllText((Join-Path -Path $Root -ChildPath $file), $texts[$file], $utf8)
    Write-Output "$file`: version $version, $day"
}
