# The only place in the module that starts another program. It can open two things,
# and nothing else: the output folder of the run, and the report.html file inside it.
# The folder is the one the person chose. The file name is fixed here. Text that was
# read from a tenant never reaches this file.

function Get-UiOpenTarget {
    # Returns the full path to open, or throws when it is not there.
    param(
        [Parameter(Mandatory = $true)][AllowEmptyString()][string]$OutputFolder,
        [Parameter(Mandatory = $true)][ValidateSet('Folder', 'HtmlReport')][string]$Item
    )

    if ([string]::IsNullOrWhiteSpace($OutputFolder) -or -not (Test-Path -LiteralPath $OutputFolder -PathType Container)) {
        throw (Get-ToolFailure -Code FolderNotFound -Message "The output folder '$OutputFolder' was not found.")
    }
    $folder = (Resolve-Path -LiteralPath $OutputFolder).ProviderPath
    if ($Item -eq 'Folder') {
        return $folder
    }
    $file = Join-Path -Path $folder -ChildPath 'report.html'
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) {
        throw (Get-ToolFailure -Code ReportNotFound -Message "The HTML report was not found in '$folder'. It is written only when 'Also write an HTML report' is ticked.")
    }
    return $file
}

function Open-UiLocalPath {
    # Opens the output folder in File Explorer, or the HTML report in the default browser.
    param(
        [Parameter(Mandatory = $true)][AllowEmptyString()][string]$OutputFolder,
        [Parameter(Mandatory = $true)][ValidateSet('Folder', 'HtmlReport')][string]$Item
    )

    $target = Get-UiOpenTarget -OutputFolder $OutputFolder -Item $Item
    Start-Process -FilePath $target
}
