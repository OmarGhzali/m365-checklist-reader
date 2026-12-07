# Helpers that both report writers use. Text from the tenant, such as an application
# name, is escaped before it is written.

$script:StatusOrder = @('Fail', 'Warning', 'Error', 'NotAvailable', 'Manual', 'Pass')

function Get-StatusMeaning {
    # What a status means, in one or two sentences, for the table in the reports.
    param([string]$Status)

    if ($script:StatusOrder -contains $Status) {
        return (Get-Text -Id "status.meaning.$Status")
    }
    return ''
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
    $clean = ConvertTo-SafeText -Text $Text -KeepIsolate
    $clean = [regex]::Replace($clean, '(?i)(?<![a-z0-9+.-])([a-z][a-z0-9+.-]*):(?=//)', '$1[:]')
    $clean = [regex]::Replace($clean, '(?i)(?<![^\s(*_~])(mailto|xmpp):(?=\S)', '$1[:]')
    $clean = [regex]::Replace($clean, '(?i)(?<![a-z0-9])www\.(?=\S)', 'www[.]')
    return [regex]::Replace($clean, '([\\`*_{}\[\]<>|#~])', '\$1')
}

function ConvertTo-MarkdownLtr {
    # For a value from the tenant that runs left to right whatever the language:
    # an address, a domain name or an ID. Cleaned of every mark first, then, in
    # a language that runs the other way, put between the two marks that keep
    # its direction.
    param([AllowNull()][AllowEmptyString()][string]$Text)

    $clean = ConvertTo-SafeText -Text $Text
    if ($clean -eq '') { return '' }
    return (ConvertTo-MarkdownText (Get-Text -Id 'text.value' -Value (ConvertTo-LtrValue -Text $clean)))
}

function ConvertTo-HtmlLtr {
    # The same for the HTML report.
    param([AllowNull()][AllowEmptyString()][string]$Text)

    $clean = ConvertTo-SafeText -Text $Text
    if ($clean -eq '') { return '' }
    return (ConvertTo-HtmlText (Get-Text -Id 'text.value' -Value (ConvertTo-LtrValue -Text $clean)))
}

function ConvertTo-MarkdownName {
    # For a name that a person typed in the tenant, such as the name of an
    # application. It takes the direction of its own first letter, and is kept
    # apart from the text round it where that matters, see ConvertTo-NameValue.
    param([AllowNull()][AllowEmptyString()][string]$Text)

    $clean = ConvertTo-SafeText -Text $Text
    if ($clean -eq '') { return '' }
    return (ConvertTo-MarkdownText (Get-Text -Id 'text.value' -Value (ConvertTo-NameValue -Text $clean)))
}

function ConvertTo-HtmlName {
    # The same for the HTML report.
    param([AllowNull()][AllowEmptyString()][string]$Text)

    $clean = ConvertTo-SafeText -Text $Text
    if ($clean -eq '') { return '' }
    return (ConvertTo-HtmlText (Get-Text -Id 'text.value' -Value (ConvertTo-NameValue -Text $clean)))
}

function ConvertTo-HtmlText {
    param([AllowNull()][AllowEmptyString()][string]$Text)

    if ([string]::IsNullOrEmpty($Text)) {
        return ''
    }
    # A value that the tool marked as running left to right, in a language that
    # runs the other way, gets an element that keeps it so.
    return (ConvertTo-HtmlIsolate -Html ([System.Net.WebUtility]::HtmlEncode((ConvertTo-SafeText -Text $Text -KeepIsolate))))
}

function ConvertTo-HtmlPart {
    # A sentence of the table with pieces of HTML in its numbered places, such as
    # a link. The sentence is escaped. The pieces are written as they are, so
    # they must be made of fixed text and numbers only.
    param(
        [Parameter(Mandatory = $true)][string]$Id,
        [string[]]$Part = @(),
        [AllowNull()][object]$Count = $null,
        [switch]$AsList
    )

    # Each piece is held in the sentence by one character of the private use
    # area, which no cleaning or escaping changes.
    $marks = @(for ($index = 0; $index -lt $Part.Count; $index++) { [string][char](0xE000 + $index) })
    if ($AsList) {
        $text = Get-Text -Id $Id -Value (Get-TextList -Item $marks) -Count $Count
    }
    else {
        $text = Get-Text -Id $Id -Value $marks -Count $Count
    }
    $html = ConvertTo-HtmlText $text
    for ($index = 0; $index -lt $Part.Count; $index++) {
        $html = $html.Replace($marks[$index], [string]$Part[$index])
    }
    return $html
}

function Get-ReportCisText {
    # A CIS reference as the reports show it. The number is data and stays as it
    # is. The words that some references carry after it come from the table.
    param([string]$Reference)

    if ($Reference -cmatch '^(CIS [0-9.]+) \(related section, not an exact match\)$') {
        return (Get-Text -Id 'report.cis.related' -Value (ConvertTo-LtrValue -Text $Matches[1]))
    }
    return $Reference
}

function Get-ReportMethodText {
    # How a check is checked, in one line. A manual check reads nothing.
    param($Item)

    if ([string]$Item.Automation -eq 'Manual') {
        return (Get-Text -Id 'report.method.manual')
    }
    $automation = Get-AutomationLabel -Automation ([string]$Item.Automation)
    $text = Get-Text -Id 'report.method' -Value $automation, ([string]$Item.DataSource)
    # Some checks say more about how they work. That comes from the checklist
    # data, by the ID of the check, so that the finding itself can say what was found.
    $definition = @((Get-ChecklistData).Checks | Where-Object { [string]$_.Id -eq [string]$Item.Id }) | Select-Object -First 1
    if ($null -ne $definition -and -not [string]::IsNullOrWhiteSpace([string]$definition.Method)) {
        $text = Get-Text -Id 'report.method.more' -Value $automation, ([string]$Item.DataSource), ([string]$definition.Method)
    }
    return $text
}
