function Save-TextFile {
    # The only place in the module that writes a file. It writes to the local output folder.
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][AllowEmptyString()][string]$Text,
        [switch]$Force
    )

    if ((Test-Path -LiteralPath $Path) -and -not $Force) {
        throw "The file '$Path' already exists. Choose another output folder, or pass -Force to replace it."
    }
    Set-Content -LiteralPath $Path -Value $Text -Encoding UTF8
}

function Get-SnapshotFromFile {
    # Loads a saved snapshot and checks that it is one this version can read.
    param([Parameter(Mandatory = $true)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "The snapshot file '$Path' was not found."
    }
    $text = Get-Content -LiteralPath $Path -Raw -Encoding UTF8
    try {
        $snapshot = ConvertFrom-Json -InputObject $text
    }
    catch {
        throw "The snapshot file '$Path' is not valid JSON."
    }
    if ($null -eq $snapshot -or $null -eq $snapshot.sections) {
        throw "The file '$Path' is not a snapshot from this tool. It has no sections."
    }
    if ([string]$snapshot.schemaVersion -ne [string]$script:SnapshotSchemaVersion) {
        throw "The snapshot uses schema version '$($snapshot.schemaVersion)'. This version of the tool reads version $($script:SnapshotSchemaVersion)."
    }
    return $snapshot
}
