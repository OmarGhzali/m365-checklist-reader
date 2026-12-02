# Helpers that both report writers use. Text from the tenant, such as an application
# name, is escaped before it is written.

$script:StatusOrder = @('Fail', 'Warning', 'Error', 'NotAvailable', 'Manual', 'Pass')
$script:StatusMeaning = [ordered]@{
    Pass         = 'The part the tool can measure meets the check. Read the detail for what a person must still confirm.'
    Fail         = 'The tool found a setting that does not meet the check.'
    Warning      = 'The tool found something that needs a person to look at it.'
    Manual       = 'The tool cannot prove this. A person must check it. Any facts the tool could read are listed.'
    NotAvailable = 'The data could not be read, for example because of a missing permission or licence, or a skipped step.'
    Error        = 'The check could not be evaluated because of a fault. Please report it.'
}

function ConvertTo-MarkdownText {
    # Escapes characters that Markdown would treat as formatting.
    param([AllowNull()][AllowEmptyString()][string]$Text)

    if ([string]::IsNullOrEmpty($Text)) {
        return ''
    }
    $clean = ConvertTo-SafeText -Text $Text
    return [regex]::Replace($clean, '([\\`*_{}\[\]<>|#])', '\$1')
}

function ConvertTo-HtmlText {
    param([AllowNull()][AllowEmptyString()][string]$Text)

    if ([string]::IsNullOrEmpty($Text)) {
        return ''
    }
    return [System.Net.WebUtility]::HtmlEncode((ConvertTo-SafeText -Text $Text))
}

function Get-ReportMethodText {
    # How a check is checked, in one line. A manual check reads nothing.
    param($Item)

    if ([string]$Item.Automation -eq 'Manual') {
        return 'By a person. The tool reads nothing for this check, because the backup is outside the tenant.'
    }
    return "$($Item.Automation). $($Item.DataSource)"
}
