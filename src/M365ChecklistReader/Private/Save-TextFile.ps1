function Save-TextFile {
    # The only place in the module that writes a file. It writes to the local output folder.
    # The file is UTF-8 with no byte order mark, under Windows PowerShell and under
    # PowerShell 7 alike, and ends with one line break. The path must be a full
    # path, because .NET would read any other path from a folder of its own.
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][AllowEmptyString()][string]$Text,
        [switch]$Force
    )

    if ((Test-Path -LiteralPath $Path) -and -not $Force) {
        throw (Get-ToolFailure -Code FileExists -Message (Get-Text -Id 'failure.fileExists' -Value (ConvertTo-LtrValue -Text $Path)))
    }
    if ($Path -notmatch '^([A-Za-z]:[\\/]|\\\\|/)') {
        throw (Get-ToolFailure -Code NotFullPath -Message (Get-Text -Id 'failure.notFullPath' -Value (ConvertTo-LtrValue -Text $Path)))
    }
    $content = $Text + [System.Environment]::NewLine
    $encoding = [System.Text.UTF8Encoding]::new($false)
    [System.IO.File]::WriteAllText($Path, $content, $encoding)
}

function Get-SnapshotFromFile {
    # Loads a saved snapshot and checks that it is one this version can read.
    param([Parameter(Mandatory = $true)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw (Get-ToolFailure -Code SnapshotNotFound -Message (Get-Text -Id 'failure.snapshotNotFound' -Value (ConvertTo-LtrValue -Text $Path)))
    }
    $text = Get-Content -LiteralPath $Path -Raw -Encoding UTF8
    try {
        $snapshot = ConvertFrom-Json -InputObject $text
    }
    catch {
        throw (Get-ToolFailure -Code SnapshotNotJson -Message (Get-Text -Id 'failure.snapshotNotJson' -Value (ConvertTo-LtrValue -Text $Path)))
    }
    if ($null -ne $snapshot -and $null -eq $snapshot.sections -and $null -ne $snapshot.results) {
        # results.json sits beside snapshot.json and is easy to pick by mistake.
        throw (Get-ToolFailure -Code SnapshotIsResults -Message (Get-Text -Id 'failure.snapshotIsResults' -Value (ConvertTo-LtrValue -Text $Path)))
    }
    if ($null -eq $snapshot -or $null -eq $snapshot.sections) {
        throw (Get-ToolFailure -Code SnapshotNotSnapshot -Message (Get-Text -Id 'failure.snapshotNotSnapshot' -Value (ConvertTo-LtrValue -Text $Path)))
    }
    if ([string]$snapshot.schemaVersion -ne [string]$script:SnapshotSchemaVersion) {
        throw (Get-ToolFailure -Code SnapshotSchema -Message (Get-Text -Id 'failure.snapshotSchema' -Value ([string]$snapshot.schemaVersion), ([string]$script:SnapshotSchemaVersion)))
    }
    return $snapshot
}
