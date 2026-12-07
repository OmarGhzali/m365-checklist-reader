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

    .PARAMETER Language
    The language of the report: en, fr or ar. A language that has no file of
    strings yet gives English. Results that hold their messages are put into
    the words of this language. Results from an older version keep the words
    they were written with.

    .EXAMPLE
    $results = Test-M365Checklist -Snapshot $snapshot
    ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result $results -Format Markdown
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)][object]$Snapshot,
        [Parameter(Mandatory = $true)][object[]]$Result,
        [ValidateSet('Markdown', 'Html')][string]$Format = 'Markdown',
        [ValidateSet('en', 'fr', 'ar')][string]$Language
    )

    $previous = $script:Language
    if ($PSBoundParameters.ContainsKey('Language')) { $script:Language = Get-LanguageInUse -Language $Language }
    try {
        $local = @(ConvertTo-LocalResult -Result $Result)
        if ($Format -eq 'Html') {
            return ConvertTo-HtmlReport -Snapshot $Snapshot -Result $local
        }
        return ConvertTo-MarkdownReport -Snapshot $Snapshot -Result $local
    }
    finally {
        $script:Language = $previous
    }
}
