<#
.SYNOPSIS
Makes the files of a release: the ZIP, its SHA-256, a list of its contents and an SBOM.

.DESCRIPTION
For the maintainer, on release day. It is not part of the tool and reads no tenant.

The ZIP is made by "git archive" from one commit or tag, so it holds exactly the
files of that commit and nothing from the working folder. The same commit gives
the same ZIP, byte for byte, with the same version of git, so anyone can make it
again and compare the SHA-256.

Four files are written to -OutputFolder:

  m365-checklist-reader-<version>.zip
  m365-checklist-reader-<version>.zip.sha256
  m365-checklist-reader-<version>.contents.txt   every file, with its size and SHA-256
  m365-checklist-reader-<version>.spdx.json      the SBOM, in SPDX 2.3

The version is read from the commit too. A version that has no day in CHANGELOG.md
is refused: tools\Set-ReleaseDate.ps1 sets it.

The tool bundles no code from others. The SBOM names the two modules of
Microsoft that a read needs. They are not in the ZIP: the person installs them.

.PARAMETER Ref
The commit or tag to pack, such as v0.2.3. The default is HEAD.

.PARAMETER OutputFolder
Where the four files go. It must be outside the repository.

.PARAMETER GitPath
The full path of git.exe, when git is not on the path.

.EXAMPLE
.\tools\New-ReleasePackage.ps1 -Ref v0.2.3 -OutputFolder C:\Temp\release
#>
[CmdletBinding()]
param(
    [string]$Ref = 'HEAD',
    [Parameter(Mandatory = $true)][string]$OutputFolder,
    [string]$GitPath = 'git'
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Path $PSScriptRoot -Parent
$name = 'm365-checklist-reader'
$script:Git = $GitPath

function Invoke-Git {
    param([Parameter(Mandatory = $true)][string[]]$Argument)
    $output = & $script:Git -C $root @Argument
    if ($LASTEXITCODE -ne 0) {
        throw "git $($Argument -join ' ') failed with exit code $LASTEXITCODE."
    }
    return $output
}

function Get-CommittedValue {
    # One value from a file of the commit that is packed, never from the working folder.
    param(
        [Parameter(Mandatory = $true)][string]$File,
        [Parameter(Mandatory = $true)][string]$Pattern
    )
    $text = (Invoke-Git -Argument @('show', "${commit}:$File")) -join "`n"
    $found = [regex]::Matches($text, $Pattern)
    if ($found.Count -ne 1) { throw "Expected one match in $File of $commit, and found $($found.Count): $Pattern" }
    return $found[0].Groups[1].Value
}

$commit = [string](Invoke-Git -Argument @('rev-parse', '--verify', "$Ref^{commit}"))
$version = Get-CommittedValue -File 'src/M365ChecklistReader/M365ChecklistReader.psd1' -Pattern "(?m)^\s*ModuleVersion\s*=\s*'([\d.]+)'"
$connect = 'src/M365ChecklistReader/Private/Collect/Connect.ps1'
$lowestGraph = Get-CommittedValue -File $connect -Pattern "(?m)^\`$script:LowestModule = @\{ Graph = '([\d.]+)'"
$lowestExchange = Get-CommittedValue -File $connect -Pattern "(?m)^\`$script:LowestModule = .*; Exchange = '([\d.]+)' \}"
$day = Get-CommittedValue -File 'CHANGELOG.md' -Pattern ('(?m)^## ' + [regex]::Escape($version) + ' \((.+)\)')
if ($day -notmatch '^\d{1,2} [A-Z][a-z]+ \d{4}$') {
    throw "Version $version has no day in CHANGELOG.md of $commit. Run tools\Set-ReleaseDate.ps1 and commit first."
}
$committed = [string](Invoke-Git -Argument @('show', '-s', '--format=%cI', $commit))
$gitVersion = [string](Invoke-Git -Argument @('--version'))

$outputPath = [System.IO.Path]::GetFullPath($OutputFolder)
$rootPath = [System.IO.Path]::GetFullPath($root).TrimEnd('\') + '\'
if (($outputPath.TrimEnd('\') + '\').StartsWith($rootPath, [System.StringComparison]::OrdinalIgnoreCase)) {
    throw 'The output folder must be outside the repository.'
}
if (-not (Test-Path -LiteralPath $outputPath)) {
    [void](New-Item -ItemType Directory -Path $outputPath)
}

$base = "$name-$version"
$zipFile = Join-Path -Path $outputPath -ChildPath "$base.zip"
$hashFile = "$zipFile.sha256"
$contentsFile = Join-Path -Path $outputPath -ChildPath "$base.contents.txt"
$sbomFile = Join-Path -Path $outputPath -ChildPath "$base.spdx.json"

# The two settings are given here so that the ZIP does not depend on the settings of this PC.
# Text files get Windows line endings, as the tool is for Windows.
[void](Invoke-Git -Argument @('-c', 'core.autocrlf=false', '-c', 'core.eol=crlf', 'archive', '--format=zip', "--prefix=$base/", "--output=$zipFile", $commit))
$zipHash = (Get-FileHash -LiteralPath $zipFile -Algorithm SHA256).Hash.ToLowerInvariant()
$utf8 = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false
[System.IO.File]::WriteAllText($hashFile, "$zipHash  $base.zip`n", $utf8)

# The contents are read back from the ZIP itself, not from the working folder.
Add-Type -AssemblyName System.IO.Compression.FileSystem
$sha = [System.Security.Cryptography.SHA256]::Create()
$lines = New-Object -TypeName System.Collections.Generic.List[string]
$archive = [System.IO.Compression.ZipFile]::OpenRead($zipFile)
try {
    foreach ($entry in @($archive.Entries | Sort-Object -Property FullName)) {
        if ($entry.FullName.EndsWith('/')) { continue }
        $stream = $entry.Open()
        try { $bytes = $sha.ComputeHash($stream) } finally { $stream.Dispose() }
        $fileHash = ([System.BitConverter]::ToString($bytes) -replace '-', '').ToLowerInvariant()
        $lines.Add(('{0}  {1,9}  {2}' -f $fileHash, $entry.Length, $entry.FullName))
    }
}
finally {
    $archive.Dispose()
    $sha.Dispose()
}
# The app opens this file for 'See an Example'. A release without it is refused.
$example = "$base/src/M365ChecklistReader/Examples/poor-tenant.json"
if (@($lines | Where-Object { $_.EndsWith("  $example", [System.StringComparison]::Ordinal) }).Count -ne 1) {
    throw "The example is not in the ZIP: $example"
}
$header = @(
    "$base.zip"
    "Commit: $commit ($committed)"
    "SHA-256 of the ZIP: $zipHash"
    "Made with: $gitVersion"
    "Files: $($lines.Count)"
    ''
    'SHA-256                                                           Bytes      File'
)
[System.IO.File]::WriteAllText($contentsFile, ((@($header) + @($lines)) -join "`n") + "`n", $utf8)

$sbom = [ordered]@{
    spdxVersion       = 'SPDX-2.3'
    dataLicense       = 'CC0-1.0'
    SPDXID            = 'SPDXRef-DOCUMENT'
    name              = $base
    documentNamespace = "https://github.com/OmarGhzali/$name/releases/download/v$version/$base.spdx.json"
    creationInfo      = [ordered]@{
        created  = ([datetime]$committed).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
        creators = @('Organization: Nexa Core Security', 'Tool: New-ReleasePackage.ps1')
    }
    packages          = @(
        [ordered]@{
            SPDXID           = 'SPDXRef-Package-Reader'
            name             = 'Microsoft 365 Checklist Reader'
            versionInfo      = $version
            packageFileName  = "$base.zip"
            supplier         = 'Organization: Nexa Core Security'
            downloadLocation = "git+https://github.com/OmarGhzali/$name.git@$commit"
            filesAnalyzed    = $false
            checksums        = @([ordered]@{ algorithm = 'SHA256'; checksumValue = $zipHash })
            licenseConcluded = 'MIT'
            licenseDeclared  = 'MIT'
            copyrightText    = 'Copyright (c) 2026 Nexa Core Security'
            comment          = 'Bundles no code from others. See the contents file for every file and its SHA-256.'
        }
        [ordered]@{
            SPDXID           = 'SPDXRef-Package-GraphAuthentication'
            name             = 'Microsoft.Graph.Authentication'
            versionInfo      = "$lowestGraph or later"
            supplier         = 'Organization: Microsoft Corporation'
            downloadLocation = 'https://www.powershellgallery.com/packages/Microsoft.Graph.Authentication'
            filesAnalyzed    = $false
            licenseConcluded = 'NOASSERTION'
            licenseDeclared  = 'NOASSERTION'
            copyrightText    = 'NOASSERTION'
            comment          = 'Not in the ZIP. Needed to read a tenant. The person installs it. The README names the exact version that was tested.'
        }
        [ordered]@{
            SPDXID           = 'SPDXRef-Package-ExchangeOnlineManagement'
            name             = 'ExchangeOnlineManagement'
            versionInfo      = "$lowestExchange or later"
            supplier         = 'Organization: Microsoft Corporation'
            downloadLocation = 'https://www.powershellgallery.com/packages/ExchangeOnlineManagement'
            filesAnalyzed    = $false
            licenseConcluded = 'NOASSERTION'
            licenseDeclared  = 'NOASSERTION'
            copyrightText    = 'NOASSERTION'
            comment          = 'Not in the ZIP. Needed to read a tenant. The person installs it. The README names the exact version that was tested.'
        }
    )
    relationships     = @(
        [ordered]@{ spdxElementId = 'SPDXRef-DOCUMENT'; relationshipType = 'DESCRIBES'; relatedSpdxElement = 'SPDXRef-Package-Reader' }
        [ordered]@{ spdxElementId = 'SPDXRef-Package-GraphAuthentication'; relationshipType = 'RUNTIME_DEPENDENCY_OF'; relatedSpdxElement = 'SPDXRef-Package-Reader' }
        [ordered]@{ spdxElementId = 'SPDXRef-Package-ExchangeOnlineManagement'; relationshipType = 'RUNTIME_DEPENDENCY_OF'; relatedSpdxElement = 'SPDXRef-Package-Reader' }
    )
}
[System.IO.File]::WriteAllText($sbomFile, ((ConvertTo-Json -InputObject $sbom -Depth 6) -replace "`r`n", "`n") + "`n", $utf8)

Write-Output "Packed $commit as $base.zip"
Write-Output "SHA-256: $zipHash"
Write-Output "Files in the ZIP: $($lines.Count)"
Write-Output "Written to $outputPath"
