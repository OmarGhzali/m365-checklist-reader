function ConvertTo-M365ChecklistReport {
    <#
    .SYNOPSIS
    Writes the results as a Markdown or HTML report, and returns the text.

    .DESCRIPTION
    Works offline. The HTML report is one file, with no scripts and nothing
    loaded from outside the file. Text that comes from the tenant is escaped.

    .PARAMETER Snapshot
    The snapshot the results were made from. Used for the tenant name and date.

    .PARAMETER Result
    The results from Test-M365Checklist.

    .PARAMETER Format
    Markdown or Html.

    .EXAMPLE
    $results = Test-M365Checklist -Snapshot $snapshot
    ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result $results -Format Markdown
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)][object]$Snapshot,
        [Parameter(Mandatory = $true)][object[]]$Result,
        [ValidateSet('Markdown', 'Html')][string]$Format = 'Markdown'
    )

    if ($Format -eq 'Html') {
        return ConvertTo-HtmlReport -Snapshot $Snapshot -Result $Result
    }
    return ConvertTo-MarkdownReport -Snapshot $Snapshot -Result $Result
}
