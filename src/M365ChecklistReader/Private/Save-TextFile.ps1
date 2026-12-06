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
        throw (Get-ToolFailure -Code FileExists -Message "The file '$Path' already exists. Choose another output folder, or pass -Force to replace it.")
    }
    if ($Path -notmatch '^([A-Za-z]:[\\/]|\\\\|/)') {
        throw (Get-ToolFailure -Code NotFullPath -Message "The file '$Path' cannot be written, because that is not a full path.")
    }
    $content = $Text + [System.Environment]::NewLine
    $encoding = [System.Text.UTF8Encoding]::new($false)
    [System.IO.File]::WriteAllText($Path, $content, $encoding)
}

function Get-SnapshotFromFile {
    # Loads a saved snapshot and checks that it is one this version can read.
    param([Parameter(Mandatory = $true)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw (Get-ToolFailure -Code SnapshotNotFound -Message "The snapshot file '$Path' was not found.")
    }
    $text = Get-Content -LiteralPath $Path -Raw -Encoding UTF8
    try {
        $snapshot = ConvertFrom-Json -InputObject $text
    }
    catch {
        throw (Get-ToolFailure -Code SnapshotNotJson -Message "The snapshot file '$Path' is not valid JSON.")
    }
    if ($null -ne $snapshot -and $null -eq $snapshot.sections -and $null -ne $snapshot.results) {
        # results.json sits beside snapshot.json and is easy to pick by mistake.
        throw (Get-ToolFailure -Code SnapshotIsResults -Message "The file '$Path' holds the results of a read, not its snapshot. Open the file named snapshot.json from the same folder.")
    }
    if ($null -eq $snapshot -or $null -eq $snapshot.sections) {
        throw (Get-ToolFailure -Code SnapshotNotSnapshot -Message "The file '$Path' is not a snapshot from this tool. It has no sections.")
    }
    if ([string]$snapshot.schemaVersion -ne [string]$script:SnapshotSchemaVersion) {
        throw (Get-ToolFailure -Code SnapshotSchema -Message "The snapshot uses schema version '$($snapshot.schemaVersion)'. This version of the tool reads version $($script:SnapshotSchemaVersion).")
    }
    return $snapshot
}
