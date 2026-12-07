# Every text that a person reads comes from a table of strings, one file for each
# language, through Get-Text. Adding a language is adding a file to Data\Strings.
#
# A language file is JSON, read as UTF-8 whether or not it starts with a byte
# order mark. JSON is data: reading it runs nothing. A .psd1 file would be read
# wrongly by Windows PowerShell 5.1 when it holds French or Arabic letters and
# has no byte order mark, so the strings are not kept in one.
#
# An entry is one whole sentence with numbered places, {0}, {1}. Where the
# wording depends on a number, the entry holds one sentence for each plural
# category of the language, and Get-Text chooses by the number.

# The language of what is shown and written. English until something sets it.
$script:Language = 'en'
$script:StringTableCache = @{}
$script:PluralCategories = @('zero', 'one', 'two', 'few', 'many', 'other')

function Get-LanguageList {
    # The languages the tool knows. Tag is for the lang attribute of a report.
    # Direction says which way the text runs.
    return @($script:Languages)
}

# Made once. Get-Text asks for the language of every sentence it gives.
$script:Languages = @(
    [pscustomobject]@{ Code = 'en'; Tag = 'en-GB'; Direction = 'ltr' }
    [pscustomobject]@{ Code = 'fr'; Tag = 'fr'; Direction = 'ltr' }
    [pscustomobject]@{ Code = 'ar'; Tag = 'ar'; Direction = 'rtl' }
)
$script:LanguageByCode = @{}
foreach ($entry in $script:Languages) { $script:LanguageByCode[[string]$entry.Code] = $entry }

function Get-LanguageInfo {
    # The entry of one language. A code that is not known gives English.
    param([string]$Language = $script:Language)

    $found = $script:LanguageByCode[[string]$Language]
    if ($null -eq $found) {
        $found = $script:Languages[0]
    }
    return $found
}

function ConvertTo-StringTable {
    # Turns the text of a language file into a table, and refuses anything that
    # is not what such a file holds: one object, whose values are sentences, or
    # objects of sentences named by plural category.
    param([string]$Text, [string]$Name)

    $document = $null
    try {
        $document = ConvertFrom-Json -InputObject $Text
    }
    catch {
        throw (Get-ToolFailure -Code StringsNotValid -Message "The language file '$Name' is not valid JSON.")
    }
    if ($null -eq $document -or $document -is [string] -or $document -is [object[]]) {
        throw (Get-ToolFailure -Code StringsNotValid -Message "The language file '$Name' does not hold a table of strings.")
    }
    $table = @{}
    foreach ($property in $document.PSObject.Properties) {
        $id = [string]$property.Name
        $value = $property.Value
        if ($value -is [string]) {
            $table[$id] = $value
            continue
        }
        $forms = @{}
        $valid = ($null -ne $value -and $value -is [pscustomobject])
        if ($valid) {
            foreach ($form in $value.PSObject.Properties) {
                if ($script:PluralCategories -notcontains [string]$form.Name -or $form.Value -isnot [string]) { $valid = $false }
                $forms[[string]$form.Name] = $form.Value
            }
        }
        if (-not $valid -or -not $forms.ContainsKey('other')) {
            throw (Get-ToolFailure -Code StringsNotValid -Message "The language file '$Name' has an entry, '$id', that is neither a sentence nor a set of plural forms with 'other'.")
        }
        $table[$id] = $forms
    }
    return $table
}

function Get-StringTable {
    # The table of one language, read once. Only the files of the known
    # languages are read, from the module's own Data\Strings folder.
    param([string]$Language = $script:Language)

    # The usual case first: a known code whose table is already read.
    $ready = $script:StringTableCache[$Language]
    if ($null -ne $ready) { return $ready }
    $code = [string](Get-LanguageInfo -Language $Language).Code
    if ($script:StringTableCache.ContainsKey($code)) {
        return $script:StringTableCache[$code]
    }
    $table = @{}
    $Path = Join-Path -Path $script:ModuleRoot -ChildPath "Data\Strings\$code.json"
    if (Test-Path -LiteralPath $Path -PathType Leaf) {
        $table = ConvertTo-StringTable -Text ([string](Get-Content -LiteralPath $Path -Raw -Encoding UTF8)) -Name "$code.json"
    }
    elseif ($code -eq 'en') {
        throw (Get-ToolFailure -Code StringsNotFound -Message 'The English language file, Data\Strings\en.json, was not found.')
    }
    $script:StringTableCache[$code] = $table
    return $table
}

function Get-PluralCategory {
    # The plural category of a whole number in a language, by the CLDR rules.
    # English: one, other. French: one for 0 and 1, other. Arabic: zero, one, two,
    # few for numbers ending in 03 to 10, many for 11 to 99, other.
    param([int]$Count, [string]$Language = $script:Language)

    $number = $Count
    if ($number -lt 0) { $number = -$number }
    switch ([string](Get-LanguageInfo -Language $Language).Code) {
        'fr' {
            if ($number -le 1) { return 'one' }
            return 'other'
        }
        'ar' {
            if ($number -eq 0) { return 'zero' }
            if ($number -eq 1) { return 'one' }
            if ($number -eq 2) { return 'two' }
            $rest = $number % 100
            if ($rest -ge 3 -and $rest -le 10) { return 'few' }
            if ($rest -ge 11) { return 'many' }
            return 'other'
        }
    }
    if ($number -eq 1) { return 'one' }
    return 'other'
}

function Get-TextEntry {
    # The entry for an ID: from the language asked for, or from English when that
    # language does not have it yet. An ID that English does not have is a fault
    # in the tool, and a test finds it.
    param([string]$Id, [string]$Language = $script:Language)

    $table = Get-StringTable -Language $Language
    if ($table.ContainsKey($Id)) {
        return $table[$Id]
    }
    $english = Get-StringTable -Language 'en'
    if ($english.ContainsKey($Id)) {
        return $english[$Id]
    }
    throw (Get-ToolFailure -Code StringMissing -Message "There is no text with the ID '$Id'.")
}

function Get-Text {
    # The text for an ID, with the values put in their numbered places.
    # -Count chooses the plural form. It does not put the number in the text:
    # pass it in -Value as well, where the sentence shows it.
    param(
        [Parameter(Mandatory = $true)][string]$Id,
        [object[]]$Value = @(),
        [AllowNull()][object]$Count = $null,
        [string]$Language = $script:Language
    )

    $entry = (Get-StringTable -Language $Language)[$Id]
    if ($null -eq $entry) { $entry = Get-TextEntry -Id $Id -Language $Language }
    if ($entry -is [hashtable]) {
        $category = 'other'
        if ($null -ne $Count) { $category = Get-PluralCategory -Count ([int]$Count) -Language $Language }
        if (-not $entry.ContainsKey($category)) { $category = 'other' }
        $entry = $entry[$category]
    }
    # A value that is null is left out, as it always was. Get-Message keeps the
    # place of one.
    $values = @(
        foreach ($item in $Value) {
            if ($null -eq $item) { continue }
            if ($item -is [string]) { $item }
            elseif ($item -is [ValueType]) { [string]$item }
            else { ConvertTo-TextValue -Value $item -Language $Language }
        }
    )
    # Always formatted, so that a brace is written the same way in every entry.
    return ([string]$entry -f $values)
}

function Get-TextList {
    # Joins items into one list in the way of the language: 'a, b and c'.
    param([object[]]$Item, [string]$Language = $script:Language)

    $items = @(Get-ItemList $Item | ForEach-Object { ConvertTo-TextValue -Value $_ -Language $Language })
    if ($items.Count -eq 0) { return '' }
    if ($items.Count -eq 1) { return [string]$items[0] }
    if ($items.Count -eq 2) {
        return (Get-Text -Id 'list.two' -Value $items[0], $items[1] -Language $Language)
    }
    $text = Get-Text -Id 'list.end' -Value $items[$items.Count - 2], $items[$items.Count - 1] -Language $Language
    for ($index = $items.Count - 3; $index -ge 1; $index--) {
        $text = Get-Text -Id 'list.middle' -Value $items[$index], $text -Language $Language
    }
    return (Get-Text -Id 'list.start' -Value $items[0], $text -Language $Language)
}

function Get-TextJoin {
    # Joins items one after another with the entry named: 'a; b; c' with
    # 'list.semicolon'. For rows of names and values, where 'and' has no place.
    param([object[]]$Item, [string]$Id = 'list.comma', [string]$Language = $script:Language)

    $items = @(Get-ItemList $Item | ForEach-Object { ConvertTo-TextValue -Value $_ -Language $Language })
    if ($items.Count -eq 0) { return '' }
    $text = [string]$items[0]
    for ($index = 1; $index -lt $items.Count; $index++) {
        $text = Get-Text -Id $Id -Value $text, $items[$index] -Language $Language
    }
    return $text
}

function Get-TextDate {
    # A date in words, such as 6 December 2026, with the month in the language.
    # The digits are the Western ones in every language.
    param([datetime]$Date, [string]$Language = $script:Language)

    $month = Get-Text -Id ('date.month.' + [string]$Date.Month) -Language $Language
    return (Get-Text -Id 'date.long' -Value ([string]$Date.Day), $month, ([string]$Date.Year) -Language $Language)
}

# A value that must keep running left to right inside right-to-left text: an
# address, a domain name, an ID, the name of a permission, a path, a DNS record
# or the name of a command. In such text it is put between the Unicode marks
# 'left-to-right isolate' and 'pop directional isolate', U+2066 and U+2069.
$script:LtrStart = [string][char]0x2066
$script:LtrEnd = [string][char]0x2069

function ConvertTo-LtrValue {
    # Marks a value as one that runs left to right. Get-Text and Get-TextList
    # isolate it when the language runs right to left, and leave it as it is
    # otherwise.
    param([AllowNull()][AllowEmptyString()][string]$Text)

    return [pscustomobject]@{ PSTypeName = 'M365ChecklistReader.LtrValue'; Text = [string]$Text }
}

# A name that a person typed in the tenant: of a policy, a rule, a mailbox, an
# application or a holder of a role. It may be in any script, so its direction
# is not forced. It is put between 'first strong isolate' and 'pop directional
# isolate', U+2068 and U+2069: the name then runs the way of its own first
# letter and cannot move the punctuation of the sentence round it.
$script:NameStart = [string][char]0x2068
$script:RightToLeftLetter = '[\u0590-\u08FF\uFB1D-\uFDFF\uFE70-\uFEFC]'

function ConvertTo-NameValue {
    # Marks a value as a name from the tenant. Get-Text isolates it in a language
    # that runs right to left. In a language that runs left to right it isolates
    # only a name that holds a right-to-left letter, so that every other name is
    # written as it always was.
    param([AllowNull()][AllowEmptyString()][string]$Text)

    return [pscustomobject]@{ PSTypeName = 'M365ChecklistReader.NameValue'; Text = [string]$Text }
}

function ConvertTo-TextValue {
    # One value on its way into a sentence.
    param([AllowNull()][object]$Value, [string]$Language = $script:Language)

    if ($null -eq $Value) { return '' }
    if ($Value.PSObject.TypeNames -contains 'M365ChecklistReader.NameValue') {
        $text = [string]$Value.Text
        if ($text -eq '') { return '' }
        if ([string](Get-LanguageInfo -Language $Language).Direction -eq 'rtl' -or $text -match $script:RightToLeftLetter) {
            $clean = ConvertTo-SafeText -Text $text
            if ($clean -eq '') { return '' }
            return ($script:NameStart + $clean + $script:LtrEnd)
        }
        return $text
    }
    if ($Value.PSObject.TypeNames -contains 'M365ChecklistReader.LtrValue') {
        $text = [string]$Value.Text
        if ($text -ne '' -and [string](Get-LanguageInfo -Language $Language).Direction -eq 'rtl') {
            # The value is cleaned first, so that the only marks in a sentence
            # are the pair put round it here.
            return ($script:LtrStart + (ConvertTo-SafeText -Text $text) + $script:LtrEnd)
        }
        return $text
    }
    return [string]$Value
}

function ConvertTo-HtmlIsolate {
    # In HTML that is already escaped, turns each pair of isolate marks into an
    # element that does the same and that every browser knows.
    param([AllowNull()][AllowEmptyString()][string]$Html)

    if ([string]::IsNullOrEmpty($Html)) { return '' }
    # A name from the tenant gets the element with no direction, which takes the
    # direction of its own first letter.
    return $Html.Replace($script:LtrStart, '<bdi dir="ltr">').Replace($script:NameStart, '<bdi>').Replace($script:LtrEnd, '</bdi>')
}

# A message is the ID of an entry of the table with the values for its numbered
# places. The checks give messages, not finished sentences, so that a result can
# be put into words in any language, then or later. A message is a plain object
# with the fields that results.json holds: id, values and, where the wording
# depends on a number, count.
#
# A value is a number, a text, another message, or one of these:
#   { ltr }         a text that must stay left to right, see ConvertTo-LtrValue
#   { name }        a name from the tenant, see ConvertTo-NameValue
#   { list, join }  items to join in the way of the language
#   { date }        a day, written in words in the language

function Get-Message {
    # Makes a message. A value that is null takes its place as an empty text,
    # so that the places after it keep their numbers.
    param(
        [Parameter(Mandatory = $true)][string]$Id,
        [AllowNull()][object[]]$Value = @(),
        [AllowNull()][object]$Count = $null
    )

    $values = @(
        foreach ($item in $Value) {
            if ($null -eq $item) { '' }
            elseif ($item -is [string] -or $item -is [int]) { $item }
            elseif ($item -is [datetime]) { [pscustomobject][ordered]@{ date = $item.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ', [System.Globalization.CultureInfo]::InvariantCulture) } }
            elseif ($item -is [bool]) { [string]$item }
            elseif ($item -is [ValueType]) { $item }
            elseif ($item.PSObject.TypeNames -contains 'M365ChecklistReader.LtrValue') { [pscustomobject][ordered]@{ ltr = [string]$item.Text } }
            elseif ($item.PSObject.TypeNames -contains 'M365ChecklistReader.NameValue') { [pscustomobject][ordered]@{ name = [string]$item.Text } }
            else { , $item }
        }
    )
    $message = [ordered]@{ id = $Id; values = $values }
    if ($null -ne $Count) { $message['count'] = [int]$Count }
    return [pscustomobject]$message
}

function ConvertTo-ListValue {
    # A value that is a list of items. -Join says how they are joined: 'and'
    # gives 'a, b and c', 'comma' gives 'a, b, c', 'semicolon' gives 'a; b; c'.
    param([AllowNull()][object[]]$Item, [ValidateSet('and', 'comma', 'semicolon')][string]$Join = 'and')

    $items = New-Object 'System.Collections.Generic.List[object]'
    foreach ($entry in @(Get-ItemList $Item)) {
        if ($entry.PSObject.TypeNames -contains 'M365ChecklistReader.LtrValue') { $items.Add([pscustomobject][ordered]@{ ltr = [string]$entry.Text }) }
        elseif ($entry.PSObject.TypeNames -contains 'M365ChecklistReader.NameValue') { $items.Add([pscustomobject][ordered]@{ name = [string]$entry.Text }) }
        else { $items.Add($entry) }
    }
    return [pscustomobject][ordered]@{ list = $items.ToArray(); join = $Join }
}

function Test-IsMessage {
    # True for a message, as made here or as read back from results.json.
    param([AllowNull()]$Value)

    return ($null -ne $Value -and $Value -isnot [string] -and $Value -isnot [ValueType] -and $null -ne $Value.PSObject.Properties['id'] -and $null -ne $Value.PSObject.Properties['values'])
}

function ConvertTo-MessageValue {
    # One value of a message on its way into a sentence.
    param([AllowNull()]$Value, [string]$Language = $script:Language)

    if ($null -eq $Value) { return '' }
    if ($Value -is [string]) { return $Value }
    if ($Value -is [ValueType]) { return [string]$Value }
    if (Test-IsMessage -Value $Value) { return (ConvertTo-MessageText -Message $Value -Language $Language) }
    if ($null -ne $Value.PSObject.Properties['ltr']) { return (ConvertTo-LtrValue -Text ([string]$Value.ltr)) }
    if ($null -ne $Value.PSObject.Properties['name'] -and @($Value.PSObject.Properties).Count -eq 1) { return (ConvertTo-NameValue -Text ([string]$Value.name)) }
    if ($null -ne $Value.PSObject.Properties['date']) {
        $date = ConvertTo-UtcDate $Value.date
        if ($null -eq $date) { return '' }
        return (Get-TextDate -Date $date -Language $Language)
    }
    if ($null -ne $Value.PSObject.Properties['list']) {
        $items = @(Get-ItemList $Value.list | ForEach-Object { ConvertTo-MessageValue -Value $_ -Language $Language })
        switch ([string]$Value.join) {
            'comma' { return (Get-TextJoin -Item $items -Id 'list.comma' -Language $Language) }
            'semicolon' { return (Get-TextJoin -Item $items -Id 'list.semicolon' -Language $Language) }
        }
        return (Get-TextList -Item $items -Language $Language)
    }
    return [string]$Value
}

function ConvertTo-MessageText {
    # The words of a message in a language. A plain text is given back as it is.
    # Several messages are several sentences, with a space between them.
    param([AllowNull()]$Message, [string]$Language = $script:Language)

    $parts = @()
    foreach ($item in $Message) {
        if ($null -eq $item) { continue }
        $text = ''
        if (Test-IsMessage -Value $item) {
            $values = @(foreach ($value in @($item.values)) { , (ConvertTo-MessageValue -Value $value -Language $Language) })
            $count = $null
            if ($null -ne $item.PSObject.Properties['count']) { $count = $item.count }
            $text = Get-Text -Id ([string]$item.id) -Value $values -Count $count -Language $Language
        }
        else {
            $text = [string]$item
        }
        if (-not [string]::IsNullOrWhiteSpace($text)) { $parts += $text.Trim() }
    }
    return ($parts -join ' ')
}

function Get-MessageId {
    # Every ID that a message and the messages inside it use. For tests.
    param([AllowNull()]$Message)

    foreach ($item in @(Get-ItemList $Message)) {
        if (Test-IsMessage -Value $item) {
            [string]$item.id
            foreach ($value in @(Get-ItemList $item.values)) { Get-MessageId -Message $value }
        }
        elseif ($item -isnot [string] -and $item -isnot [ValueType] -and $null -ne $item.PSObject.Properties['list']) {
            foreach ($value in @(Get-ItemList $item.list)) { Get-MessageId -Message $value }
        }
    }
}

function Get-JoinedMessage {
    # Several sentences as one message, for a place that takes one: a line of
    # evidence, or a value of another message. Up to six.
    param([AllowNull()][object[]]$Message)

    $items = @(Get-ItemList $Message)
    if ($items.Count -eq 0) { return $null }
    if ($items.Count -eq 1) { return $items[0] }
    return (Get-Message -Id "text.join$($items.Count)" -Value $items)
}

function Get-LanguageInUse {
    # The code of the language to use when one is asked for. A language with no
    # file yet gives English, so that the page is not marked as being in a
    # language that none of its words are in.
    param([string]$Language)

    $code = [string](Get-LanguageInfo -Language $Language).Code
    if ($code -ne 'en' -and (Get-StringTable -Language $code).Count -eq 0) {
        return 'en'
    }
    return $code
}

function ConvertTo-LocalResult {
    # Results put into words in the language in use, from the messages they
    # hold. A result from an older version holds no messages and is given back
    # as it is. So is a result with a message this version does not know. The
    # rows of the application table and the short summary beside them are put
    # into words in the same way, where they hold their messages.
    param([AllowNull()][object[]]$Result)

    $all = @(Get-ItemList $Result)
    $first = @($all | Where-Object { $null -ne $_.Messages -and (Test-IsMessage -Value $_.Messages.Title) }) | Select-Object -First 1
    if ($null -eq $first) { return $all }
    $same = $false
    try { $same = ((ConvertTo-MessageText -Message $first.Messages.Title) -ceq [string]$first.Title) } catch { $same = $false }
    if ($same) { return $all }

    foreach ($item in $all) {
        $messages = $item.Messages
        if ($null -eq $messages -or -not (Test-IsMessage -Value $messages.Title)) {
            $item
            continue
        }
        try {
            $copy = [ordered]@{}
            foreach ($property in $item.PSObject.Properties) { $copy[$property.Name] = $property.Value }
            foreach ($name in @('Title', 'GroupTitle', 'StatusLabel', 'DataSource', 'NextStep')) {
                if (Test-IsMessage -Value $messages.$name) {
                    $copy[$name] = ConvertTo-SafeText -Text (ConvertTo-MessageText -Message @(ConvertTo-CleanMessage -Message $messages.$name)) -KeepIsolate
                }
            }
            $finding = ConvertTo-SafeText -Text (ConvertTo-MessageText -Message @(ConvertTo-CleanMessage -Message $messages.Finding)) -KeepIsolate
            $confirm = ConvertTo-SafeText -Text (ConvertTo-MessageText -Message @(ConvertTo-CleanMessage -Message $messages.ToConfirm)) -KeepIsolate
            $copy['Finding'] = $finding
            $copy['ToConfirm'] = $confirm
            $copy['Detail'] = ("$finding $confirm").Trim()
            $copy['Licence'] = ConvertTo-SafeText -Text (ConvertTo-MessageText -Message @(ConvertTo-CleanMessage -Message $messages.Licence)) -KeepIsolate
            $copy['Evidence'] = @(
                foreach ($line in @(ConvertTo-CleanMessage -Message $messages.Evidence)) {
                    ConvertTo-SafeText -Text (ConvertTo-MessageText -Message $line) -KeepIsolate
                }
            )
            if ($null -ne $item.Data) { $copy['Data'] = ConvertTo-LocalData -Data $item.Data }
            [pscustomobject]$copy
        }
        catch {
            $item
        }
    }
}

function ConvertTo-LocalText {
    # The words of one message in the language in use, cleaned as a result is.
    param([AllowNull()]$Message)

    return (ConvertTo-SafeText -Text (ConvertTo-MessageText -Message @(ConvertTo-CleanMessage -Message $Message)) -KeepIsolate)
}

function ConvertTo-LocalData {
    # What a result holds beside its words, in the language in use: the short
    # summary of the application checks and the rows of the application table.
    # Data from an older version holds no messages and is given back as it is.
    param([AllowNull()]$Data)

    if ($null -eq $Data -or $Data -is [string] -or $Data -is [ValueType]) { return $Data }
    $copy = [ordered]@{}
    foreach ($property in $Data.PSObject.Properties) { $copy[$property.Name] = $property.Value }
    $summary = @(Get-ItemList $Data.SummaryMessages | Where-Object { Test-IsMessage -Value $_ })
    if ($summary.Count -gt 0) {
        $copy['Summary'] = @(foreach ($line in $summary) { ConvertTo-LocalText -Message $line })
    }
    if ($null -ne $Data.Applications) {
        $copy['Applications'] = @(foreach ($row in @(Get-ItemList $Data.Applications)) { ConvertTo-LocalApplicationRow -Row $row })
    }
    return [pscustomobject]$copy
}

function ConvertTo-LocalApplicationRow {
    # One row of the application table in the language in use. A row from an
    # older version holds no messages and keeps the words it was made with.
    param($Row)

    $messages = $Row.Messages
    if ($null -eq $messages) { return $Row }
    try {
        $copy = [ordered]@{}
        foreach ($property in $Row.PSObject.Properties) { $copy[$property.Name] = $property.Value }
        foreach ($name in @('Publisher', 'Note', 'NoteShort', 'LastSignIn', 'SignInText')) {
            if (Test-IsMessage -Value $messages.$name) { $copy[$name] = ConvertTo-LocalText -Message $messages.$name }
        }
        foreach ($list in @('ApplicationPermissions', 'DelegatedPermissions')) {
            $copy[$list] = @(foreach ($group in @(Get-ItemList $Row.$list)) { ConvertTo-LocalPermissionGroup -Group $group })
        }
        return [pscustomobject]$copy
    }
    catch {
        return $Row
    }
}

function ConvertTo-LocalPermissionGroup {
    # One group of permissions of a row, with the tool's own words in the
    # language in use: who consented, and the words for a resource with no name.
    param($Group)

    $messages = $Group.Messages
    if ($null -eq $messages) { return $Group }
    $copy = [ordered]@{}
    foreach ($property in $Group.PSObject.Properties) { $copy[$property.Name] = $property.Value }
    foreach ($name in @('Resource', 'Consent', 'ConsentBy', 'ConsentText')) {
        if (Test-IsMessage -Value $messages.$name) { $copy[$name] = ConvertTo-LocalText -Message $messages.$name }
    }
    # A permission that is shown in words, because it has no name any more.
    $inWords = @(Get-ItemList $messages.Permissions | Where-Object { Test-IsMessage -Value $_.message })
    if ($inWords.Count -gt 0) {
        $copy['Permissions'] = @(
            foreach ($permission in @(Get-ItemList $Group.Permissions)) {
                $found = @($inWords | Where-Object { [string]$_.text -ceq [string]$permission }) | Select-Object -First 1
                if ($null -ne $found) { ConvertTo-LocalText -Message $found.message } else { $permission }
            }
        )
    }
    return [pscustomobject]$copy
}
