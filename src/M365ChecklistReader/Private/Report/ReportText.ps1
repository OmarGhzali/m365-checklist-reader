# Helpers that both report writers use. Text from the tenant, such as an application
# name, is escaped before it is written.

$script:StatusOrder = @('Fail', 'Warning', 'Error', 'NotAvailable', 'Manual', 'Pass')
$script:StatusMeaning = [ordered]@{
    Pass         = 'The part the tool can measure meets the check. Read the detail for what a person must still confirm.'
    Fail         = 'The tool found a setting that does not meet the check.'
    Warning      = 'The tool found something that needs a person to look at it.'
    Manual       = 'The tool cannot prove this. A person must check it. Any facts the tool could read are listed.'
    NotAvailable = 'The data could not be read, for example because of a missing permission or licence, or a skipped step.'
    Error        = 'The check could not be evaluated because of a fault in the tool. Tell the person who ran the tool.'
}

function ConvertTo-MarkdownText {
    # Escapes characters that Markdown would treat as formatting.
    #
    # It also stops a viewer from turning text into a link. GitHub and most other
    # viewers make a link of anything that starts with a scheme and '://', or with
    # 'www.', even when it is not written as a link. A name read from the tenant
    # could so put a link that says "sign in here" into a report that the reader
    # trusts. The colon after the scheme, and the dot after www, are put in square
    # brackets: https[:]//example.org and www[.]example.org. The address can still
    # be read, and no viewer makes a link of it. SPF, DKIM and DMARC records are
    # not changed by this, apart from an address with '://' inside one.
    # 'mailto:' and 'xmpp:' make a link without '//', but only at the start of the
    # text or after a space, a bracket, a star, an underscore or a tilde. There
    # they are treated alike. 'rua=mailto:' in a DMARC record is left as it is.
    # A tilde is escaped, because two of them strike text through.
    param([AllowNull()][AllowEmptyString()][string]$Text)

    if ([string]::IsNullOrEmpty($Text)) {
        return ''
    }
    $clean = ConvertTo-SafeText -Text $Text
    $clean = [regex]::Replace($clean, '(?i)(?<![a-z0-9+.-])([a-z][a-z0-9+.-]*):(?=//)', '$1[:]')
    $clean = [regex]::Replace($clean, '(?i)(?<![^\s(*_~])(mailto|xmpp):(?=\S)', '$1[:]')
    $clean = [regex]::Replace($clean, '(?i)(?<![a-z0-9])www\.(?=\S)', 'www[.]')
    return [regex]::Replace($clean, '([\\`*_{}\[\]<>|#~])', '\$1')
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
    $text = "$($Item.Automation). $($Item.DataSource)"
    # Some checks say more about how they work. That comes from the checklist
    # data, by the ID of the check, so that the finding itself can say what was found.
    $definition = @((Get-ChecklistData).Checks | Where-Object { [string]$_.Id -eq [string]$Item.Id }) | Select-Object -First 1
    if ($null -ne $definition -and -not [string]::IsNullOrWhiteSpace([string]$definition.Method)) {
        $text = "$text $($definition.Method)"
    }
    return $text
}
