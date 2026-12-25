function Get-ItemList {
    # Returns the non-null items of a value that may be null, a single item or a list.
    # Call it as @(Get-ItemList $value) to always get an array.
    param($InputObject)

    if ($null -eq $InputObject) {
        return
    }
    foreach ($item in @($InputObject)) {
        if ($null -ne $item) {
            $item
        }
    }
}

function Get-ChecklistData {
    # The checklist: what Data\Checklist.psd1 holds, with the words of each check
    # put beside it from the table of strings, in the language in use. It is
    # worked out once for each language, and again if the table is replaced.
    param([string]$Language = $script:Language)

    if ($null -eq $script:ChecklistFile) {
        $path = Join-Path -Path $script:ModuleRoot -ChildPath 'Data\Checklist.psd1'
        $script:ChecklistFile = Import-PowerShellDataFile -Path $path
        $script:ChecklistData = @{}
    }
    $code = [string](Get-LanguageInfo -Language $Language).Code
    $table = Get-StringTable -Language $code
    $known = $script:ChecklistData[$code]
    if ($null -ne $known -and $known.Table -eq $table) {
        return $known.Data
    }
    $english = Get-StringTable -Language 'en'
    $groups = @{}
    foreach ($group in $script:ChecklistFile.Groups) {
        $groups[[string]$group] = Get-Text -Id "group.$group" -Language $code
    }
    $checks = foreach ($entry in $script:ChecklistFile.Checks) {
        $check = @{}
        foreach ($key in $entry.Keys) { $check[$key] = $entry[$key] }
        $id = [string]$entry.Id
        $check['Title'] = Get-Text -Id "check.$id.title" -Language $code
        $check['DataSource'] = Get-Text -Id "check.$id.source" -Language $code
        $check['Headline'] = @{}
        $check['NextStep'] = @{}
        foreach ($status in @('Fail', 'Warning')) {
            if ($english.ContainsKey("check.$id.headline.$status")) { $check['Headline'][$status] = Get-Text -Id "check.$id.headline.$status" -Language $code }
            if ($english.ContainsKey("check.$id.next.$status")) { $check['NextStep'][$status] = Get-Text -Id "check.$id.next.$status" -Language $code }
        }
        if ($english.ContainsKey("check.$id.method")) { $check['Method'] = Get-Text -Id "check.$id.method" -Language $code }
        if ($english.ContainsKey("check.$id.confirm")) { $check['ManualInstruction'] = Get-Text -Id "check.$id.confirm" -Language $code }
        $check
    }
    $data = @{
        Groups        = $groups
        SectionChecks = $script:ChecklistFile.SectionChecks
        Checks        = @($checks)
    }
    $script:ChecklistData[$code] = @{ Table = $table; Data = $data }
    return $data
}

function Get-AutomationLabel {
    # The words for how far a check is automated. The value itself is fixed and
    # is the same in every language.
    param([string]$Automation)

    switch ($Automation) {
        'Automated' { return (Get-Text -Id 'automation.Automated') }
        'Partly automated' { return (Get-Text -Id 'automation.PartlyAutomated') }
        'Manual' { return (Get-Text -Id 'automation.Manual') }
    }
    return $Automation
}

function Get-SnapshotSection {
    # Returns a section of the snapshot. A missing section is returned as unavailable.
    param($Snapshot, [string]$Name)

    $section = $null
    if ($null -ne $Snapshot -and $null -ne $Snapshot.sections) {
        $section = $Snapshot.sections.$Name
    }
    if ($null -eq $section) {
        return [pscustomobject]@{
            status = 'Unavailable'
            reason = (Get-Text -Id 'problem.reason.noSection' -Value $Name -Language 'en')
            data   = $null
            code   = 'NotInSnapshot'
        }
    }
    return $section
}

function Test-SectionOk {
    param($Section)
    return ($null -ne $Section -and $Section.status -eq 'Ok')
}

function ConvertTo-TokenFreeText {
    # Takes out the two shapes that only a real token has: a JSON Web Token, and
    # the word Bearer followed by a long value. The text may be JSON, where a line
    # break is written as a backslash and a letter. What is left is still JSON.
    param([AllowNull()][AllowEmptyString()][string]$Text)

    $clean = $Text -replace 'eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}(\.[A-Za-z0-9_-]*)?', '[removed]'
    return ($clean -replace '(?i)bearer(\s|\\[nrt])+[A-Za-z0-9._~+/=-]{8,}', '[removed]')
}

function ConvertTo-SafeText {
    # For names and facts read from the tenant, such as the name of an application.
    # Removes the two shapes that only a real token has: a JSON Web Token, and the
    # word Bearer followed by a long value. Flattens line breaks.
    #
    # Takes out the characters that are not shown but change how text is shown:
    # the Unicode format characters, such as the marks that turn the direction of
    # text round, the zero width space and the soft hyphen. With them a name could
    # read as one thing and be another. Other control characters go too.
    #
    # Nothing else is changed, so that a reviewer sees the name of the thing under
    # review as it is. An application called 'Password: reset portal' keeps its name.
    #
    # -KeepIsolate is for a whole sentence that the tool has put together in a
    # language that runs right to left. There the tool puts the marks U+2066 and
    # U+2069 round a value that must stay left to right, after cleaning the value.
    # They are kept only when they come in simple pairs, one opening and one
    # closing in turn. In any other shape, and in every other language, they are
    # taken out like the rest.
    param(
        [AllowNull()][AllowEmptyString()][string]$Text,
        [int]$MaxLength = 0,
        [switch]$KeepIsolate
    )

    if ([string]::IsNullOrEmpty($Text)) {
        return ''
    }
    $clean = ConvertTo-TokenFreeText -Text $Text
    $clean = $clean -replace '[\r\n\t\x0B\x0C\x85\u2028\u2029]+', ' '
    # A name from the tenant is put between U+2068 and U+2069, in a language
    # that runs right to left and, when the name holds a right-to-left letter,
    # in any other. That pair is kept by the same rule. U+2066 is kept only in a
    # language that runs right to left, as before.
    $keep = $false
    if ($KeepIsolate) {
        $marks = ($clean -replace '[^\u2066\u2068\u2069]', '')
        if ([string](Get-LanguageInfo).Direction -eq 'rtl') { $keep = ($marks -match '^([\u2066\u2068]\u2069)+$') }
        else { $keep = ($marks -match '^(\u2068\u2069)+$') }
    }
    # The soft hyphen is named, because Windows PowerShell does not count it as a
    # format character.
    if ($keep) {
        $clean = $clean -replace '(?![\u2066\u2068\u2069])[\p{Cf}\p{Cc}\u00AD]', ''
    }
    else {
        $clean = $clean -replace '[\p{Cf}\p{Cc}\u00AD]', ''
    }
    if ($MaxLength -gt 0 -and $clean.Length -gt $MaxLength) {
        $clean = $clean.Substring(0, $MaxLength) + '...'
    }
    return $clean
}

function ConvertTo-SafeMessage {
    # For error text and messages from a service. These are not names that anyone
    # reviews, so the cleaning is wider. As well as the token shapes above, it
    # removes the value after an Authorization header, and the value after a word
    # that usually comes before a secret, such as password= or client_secret:.
    # In an address it removes the value of sig= and of code=.
    param(
        [AllowNull()][AllowEmptyString()][string]$Text,
        [int]$MaxLength = 0
    )

    if ([string]::IsNullOrEmpty($Text)) {
        return ''
    }
    $clean = $Text -replace '(?i)(authorization\s*[:=]\s*)(basic|bearer|negotiate|ntlm|digest)\s+\S+', '$1[removed]'
    $clean = ConvertTo-SafeText -Text $clean
    $clean = $clean -replace '(?i)\b(client_secret|client_assertion|access_token|refresh_token|id_token|password|passwd|pwd|secret|api[_-]?key)\s*[=:]\s*\S+', '$1 [removed]'
    $clean = $clean -replace '(?i)(?<![A-Za-z0-9_])(sig|code)=[^\s&]+', '$1=[removed]'
    if ($MaxLength -gt 0 -and $clean.Length -gt $MaxLength) {
        $clean = $clean.Substring(0, $MaxLength) + '...'
    }
    return $clean
}

function ConvertTo-CleanMessage {
    # A message with every text in it cleaned as ConvertTo-SafeText cleans, so
    # that results.json holds no value that a report would not show. A plain
    # text becomes a message that holds it.
    param([AllowNull()]$Message)

    foreach ($item in @(Get-ItemList $Message)) {
        if ($item -is [string]) {
            if (-not [string]::IsNullOrWhiteSpace($item)) { Get-Message -Id 'text.value' -Value (ConvertTo-SafeText -Text $item) }
            continue
        }
        if (-not (Test-IsMessage -Value $item)) { continue }
        $values = @(foreach ($value in @($item.values)) { , (ConvertTo-CleanValue -Value $value) })
        $clean = [ordered]@{ id = [string]$item.id; values = $values }
        if ($null -ne $item.PSObject.Properties['count']) { $clean['count'] = $item.count }
        [pscustomobject]$clean
    }
}

function ConvertTo-CleanValue {
    # One value of a message, cleaned.
    param([AllowNull()]$Value)

    if ($null -eq $Value) { return '' }
    if ($Value -is [string]) { return (ConvertTo-SafeText -Text $Value) }
    if ($Value -is [ValueType]) { return $Value }
    if (Test-IsMessage -Value $Value) { return @(ConvertTo-CleanMessage -Message $Value)[0] }
    if ($null -ne $Value.PSObject.Properties['ltr']) { return [pscustomobject][ordered]@{ ltr = (ConvertTo-SafeText -Text ([string]$Value.ltr)) } }
    if ($null -ne $Value.PSObject.Properties['name'] -and @($Value.PSObject.Properties).Count -eq 1) { return [pscustomobject][ordered]@{ name = (ConvertTo-SafeText -Text ([string]$Value.name)) } }
    if ($null -ne $Value.PSObject.Properties['date']) { return [pscustomobject][ordered]@{ date = (ConvertTo-SafeText -Text ([string]$Value.date)) } }
    if ($null -ne $Value.PSObject.Properties['list']) {
        $items = @(foreach ($entry in @(Get-ItemList $Value.list)) { , (ConvertTo-CleanValue -Value $entry) })
        return [pscustomobject][ordered]@{ list = $items; join = [string]$Value.join }
    }
    return (ConvertTo-SafeText -Text ([string]$Value))
}

function ConvertTo-CheckResult {
    # Builds the one result object that every check returns.
    # -Detail is what the tool found. -ToConfirm is what a person must still confirm.
    # Each is a message or a list of messages, see Get-Message. A line of
    # -Evidence is one message. -OtherNextStep is a message that takes the place of the
    # next step the check has for its status, for a case where that one is not safe.
    # The result holds the words of each in the
    # language in use, and under Messages the messages themselves, so that the
    # same result can be put into words in another language.
    # The Detail field of the result holds finding and what is to confirm, as it
    # always has. Finding and ToConfirm hold the two parts on their own. Fields
    # are added here, never renamed, so that an older reader of results.json
    # still works.
    param(
        [Parameter(Mandatory = $true)]$Definition,
        [Parameter(Mandatory = $true)][string]$Status,
        [AllowNull()][object[]]$Evidence = @(),
        [AllowNull()]$Detail = $null,
        [AllowNull()]$Licence = $null,
        [AllowNull()]$ToConfirm = $null,
        [AllowNull()]$OtherNextStep = $null,
        [string]$ReasonCode = '',
        $Data = $null
    )

    $validStatuses = @('Pass', 'Fail', 'Warning', 'Manual', 'NotAvailable', 'Error')
    if ($validStatuses -cnotcontains $Status) {
        throw "Unknown status '$Status' for check $($Definition.Id)."
    }

    # A line is never cut short. A cut line can end in the middle of a name.
    $facts = @()
    $factMessages = @()
    foreach ($line in @(ConvertTo-CleanMessage -Message $Evidence)) {
        $text = ConvertTo-SafeText -Text (ConvertTo-MessageText -Message $line) -KeepIsolate
        if ([string]::IsNullOrWhiteSpace($text)) { continue }
        $facts += $text
        $factMessages += $line
    }
    $groupTitle = (Get-ChecklistData).Groups[$Definition.Group]
    $findingMessages = @(ConvertTo-CleanMessage -Message $Detail)
    $confirmMessages = @(ConvertTo-CleanMessage -Message $ToConfirm)
    $licenceMessages = @(ConvertTo-CleanMessage -Message $Licence)
    $finding = ConvertTo-SafeText -Text (ConvertTo-MessageText -Message $findingMessages) -KeepIsolate
    $confirm = ConvertTo-SafeText -Text (ConvertTo-MessageText -Message $confirmMessages) -KeepIsolate

    # A pass on a partly automated check covers only what the tool can measure. Say so.
    $label = Get-StatusLabel -Status $Status
    if ($Status -eq 'Pass' -and [string]$Definition.Automation -eq 'Partly automated') {
        $label = Get-Text -Id 'status.label.PassPartly'
    }
    $labelId = "status.label.$Status"
    if ($Status -eq 'Pass' -and [string]$Definition.Automation -eq 'Partly automated') { $labelId = 'status.label.PassPartly' }
    $nextStep = ''
    $nextMessage = $null
    if ($null -ne $Definition.NextStep -and $Definition.NextStep.ContainsKey($Status)) {
        $nextStep = [string]$Definition.NextStep[$Status]
        $nextMessage = Get-Message -Id "check.$($Definition.Id).next.$Status"
    }
    if ($null -ne $OtherNextStep) {
        $nextStep = ConvertTo-MessageText -Message $OtherNextStep
        $nextMessage = $OtherNextStep
    }

    return [pscustomobject][ordered]@{
        Id           = [string]$Definition.Id
        Number       = [int]$Definition.Number
        Group        = [string]$Definition.Group
        GroupTitle   = [string]$groupTitle
        Title        = [string]$Definition.Title
        Status       = $Status
        Evidence     = $facts
        Detail       = ("$finding $confirm").Trim()
        CisReference = [string]$Definition.CisReference
        Licence      = (ConvertTo-SafeText -Text (ConvertTo-MessageText -Message $licenceMessages) -KeepIsolate)
        Automation   = [string]$Definition.Automation
        DataSource   = [string]$Definition.DataSource
        StatusLabel  = $label
        Finding      = $finding
        ToConfirm    = $confirm
        NextStep     = $nextStep
        ReasonCode   = $ReasonCode
        Data         = $Data
        Messages     = [pscustomobject][ordered]@{
            Title       = (Get-Message -Id "check.$($Definition.Id).title")
            GroupTitle  = (Get-Message -Id "group.$($Definition.Group)")
            StatusLabel = (Get-Message -Id $labelId)
            DataSource  = (Get-Message -Id "check.$($Definition.Id).source")
            NextStep    = $nextMessage
            Finding     = $findingMessages
            ToConfirm   = $confirmMessages
            Evidence    = $factMessages
            Licence     = $licenceMessages
        }
    }
}function Get-SectionProblem {
    # Says in plain words why a section was not read, and what to do about it.
    # The text the service sent stays in the snapshot. It is never returned here,
    # so it cannot reach a result, a report or the app window.
    # Snapshots written before the 'code' field existed are read by their wording.
    # Messages holds the same as messages, for a result.
    param($Section, [string]$Language = $script:Language)

    $reason = ''
    $code = ''
    if ($null -ne $Section) {
        $reason = [string]$Section.reason
        $code = [string]$Section.code
    }
    if ([string]::IsNullOrWhiteSpace($code)) {
        if ($reason -match '(?i)cancell?ed') { $code = 'SignInCancelled' }
        elseif ($reason -match '(?i)\bskipped\b') { $code = 'Skipped' }
        elseif ($reason -match '(?i)licence does not include') { $code = 'Licence' }
        elseif ($reason -match '(?i)Permission was denied') { $code = 'Permission' }
        elseif ([string]::IsNullOrWhiteSpace($reason)) { $code = 'NotRecorded' }
        else { $code = 'Failed' }
    }

    # Older snapshots put the service's text after 'Service message:' or 'Message:'.
    # What is left may still be the words of a service, so it is cleaned as a message.
    $plain = ConvertTo-SafeMessage -Text ([regex]::Replace($reason, '(?s)\s*\b(Service message|Message):.*$', '')).Trim()
    $text = Get-ReasonMessage -Reason $plain
    $remedy = $null
    switch ($code) {
        'SignInCancelled' {
            # The tool cannot know why. Microsoft's sign-in window reports the same
            # thing when the person closes it and when it closes by itself.
            $text = Get-Message -Id 'problem.SignInCancelled.text'
            $remedy = Get-Message -Id 'problem.SignInCancelled.remedy'
        }
        'Skipped' { $remedy = Get-Message -Id 'problem.Skipped.remedy' }
        'ExchangeOtherTenant' {
            $text = Get-Message -Id 'problem.ExchangeOtherTenant.text'
            $remedy = Get-Message -Id 'problem.ExchangeOtherTenant.remedy'
        }
        'ExchangeTenantUnknown' {
            $text = Get-Message -Id 'problem.ExchangeTenantUnknown.text'
            $remedy = Get-Message -Id 'problem.ExchangeTenantUnknown.remedy' -Value (ConvertTo-LtrValue -Text (Get-ModuleInstallCommand -Name Exchange -Beside))
        }
        'Permission' { $remedy = Get-Message -Id 'problem.Permission.remedy' }
        'MissingCommand' { $remedy = Get-Message -Id 'problem.MissingCommand.remedy' }
        'NotRecorded' { $text = Get-Message -Id 'problem.NotRecorded.text' }
        'Failed' { $remedy = Get-Message -Id 'problem.Failed.remedy' }
    }
    if ($null -eq $text) { $text = Get-Message -Id 'problem.reason.failed' }
    $plainText = ConvertTo-MessageText -Message $text -Language $Language
    $remedyText = ConvertTo-MessageText -Message $remedy -Language $Language
    return [pscustomobject]@{
        Code          = $code
        Text          = $plainText
        Remedy        = $remedyText
        Full          = ("$plainText $remedyText").Trim()
        TextMessage   = $text
        RemedyMessage = $remedy
        # Both, as the sentences of a finding, and as one message.
        Messages      = @(Get-ItemList @($text, $remedy))
        Message       = (Get-JoinedMessage -Message @($text, $remedy))
    }
}

# The reasons that the tool itself writes into a snapshot when a part is not
# read. A snapshot is data and keeps them in English. Each has an entry in the
# table of strings under 'problem.reason.', so that a report in another language
# can say the same thing.
$script:KnownReasons = @('failed', 'missingCommand', 'signInCancelled', 'signInNotFinished', 'licence', 'permission', 'exchangeSkipped', 'dnsSkipped', 'defaultsNotSaid', 'bypassNotSaid')

function Get-ReasonMessage {
    # The message for a reason read from a snapshot. A reason in words the tool
    # does not know, as an older version or a failure of the tool's own may have
    # written, is kept as it is. Nothing, for an empty reason.
    param([string]$Reason)

    $text = ([string]$Reason).Trim()
    if ($text -eq '') { return $null }
    foreach ($name in $script:KnownReasons) {
        if ($text -ceq (Get-Text -Id "problem.reason.$name" -Language 'en')) { return (Get-Message -Id "problem.reason.$name") }
    }
    if ($text -cmatch '^The snapshot has no ''([A-Za-z0-9]+)'' section\.$') {
        return (Get-Message -Id 'problem.reason.noSection' -Value (ConvertTo-LtrValue -Text $Matches[1]))
    }
    $lead = (Get-Text -Id 'problem.reason.exchangeNotReached' -Value '' -Language 'en').Trim()
    if ($text.Length -gt ($lead.Length + 1) -and $text.Substring(0, $lead.Length + 1) -ceq "$lead ") {
        $rest = Get-ReasonMessage -Reason $text.Substring($lead.Length + 1)
        if ($null -ne $rest) { return (Get-Message -Id 'problem.reason.exchangeNotReached' -Value $rest) }
    }
    return (Get-Message -Id 'text.value' -Value $text)
}

function Get-NotAvailableResult {
    # Result for a check whose data could not be read.
    param(
        [Parameter(Mandatory = $true)]$Definition,
        $Section,
        # The ID of the whole sentence that says what could not be read.
        [string]$WhatId = 'notAvailable.data',
        [AllowNull()]$Licence = $null
    )

    $problem = Get-SectionProblem -Section $Section
    $detail = @(Get-Message -Id $WhatId) + @($problem.Messages)
    return ConvertTo-CheckResult -Definition $Definition -Status 'NotAvailable' -Detail $detail -Licence $Licence -ReasonCode ([string]$problem.Code)
}
function ConvertTo-UtcDate {
    # Accepts a date or an ISO 8601 string. Returns a UTC date, or null.
    param($Value)

    if ($null -eq $Value) {
        return $null
    }
    if ($Value -is [datetime]) {
        return $Value.ToUniversalTime()
    }
    $text = [string]$Value
    if ([string]::IsNullOrWhiteSpace($text)) {
        return $null
    }
    $parsed = [datetime]::MinValue
    $styles = [System.Globalization.DateTimeStyles]::AssumeUniversal -bor [System.Globalization.DateTimeStyles]::AdjustToUniversal
    if ([datetime]::TryParse($text, [System.Globalization.CultureInfo]::InvariantCulture, $styles, [ref]$parsed)) {
        return $parsed
    }
    return $null
}

function Get-WorstStatus {
    # Combines per-item statuses into one. Fail first, then Warning, NotAvailable, Manual, Pass.
    param([string[]]$Status)

    foreach ($candidate in @('Error', 'Fail', 'Warning', 'NotAvailable', 'Manual', 'Pass')) {
        if (@($Status) -contains $candidate) {
            return $candidate
        }
    }
    return 'NotAvailable'
}

function Get-StatusLabel {
    # The words for a status, the same in the app window and in the reports.
    # The machine values in results.json stay as they are.
    param([string]$Status)

    if (@('Pass', 'Fail', 'Warning', 'Manual', 'NotAvailable', 'Error') -contains $Status) {
        return (Get-Text -Id "status.label.$Status")
    }
    return $Status
}

function Get-ShortId {
    # The first eight characters of an ID. Enough to tell two things with one name apart.
    param([string]$Id)

    $text = ([string]$Id).Trim()
    if ($text.Length -le 8) {
        return $text
    }
    return $text.Substring(0, 8)
}

function Test-IsIdText {
    # True when the text is an ID of the 8-4-4-4-12 kind, not a name.
    param([string]$Text)
    return ([string]$Text -match '^\s*[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\s*$')
}
function Get-DomainFromAddress {
    param([string]$Address)

    if ([string]::IsNullOrWhiteSpace($Address)) {
        return ''
    }
    $index = $Address.LastIndexOf('@')
    if ($index -lt 0) {
        return ''
    }
    return $Address.Substring($index + 1).Trim().TrimEnd('>', ']', '"').ToLowerInvariant()
}

function ConvertTo-IsoText {
    # Writes a date as an ISO 8601 UTC string. Returns null when there is no date.
    param($Value)

    $date = ConvertTo-UtcDate $Value
    if ($null -eq $date) {
        return $null
    }
    return $date.ToString('yyyy-MM-ddTHH:mm:ssZ', [System.Globalization.CultureInfo]::InvariantCulture)
}

function Get-SummarySentence {
    # The results in one sentence, worst first. It never says that a tenant is secure.
    # The app window and the reports both use it, so that the two agree.
    param([object[]]$Result)

    $all = @(Get-ItemList $Result)
    $count = @{}
    foreach ($status in $script:StatusOrder) {
        $count[$status] = @($all | Where-Object { [string]$_.Status -eq $status }).Count
    }
    $fail = [int]$count['Fail']
    # Each part is a whole entry of the table with its plural forms, and the parts
    # are joined as a list in the way of the language.
    $part = New-Object 'System.Collections.Generic.List[string]'
    foreach ($status in @('Fail', 'Warning', 'Error', 'NotAvailable', 'Manual')) {
        $number = [int]$count[$status]
        if ($number -eq 0) { continue }
        $id = "summary.part.$status"
        if ($fail -eq 0 -and $status -eq 'Manual') { $id = 'summary.part.ManualStill' }
        $part.Add((Get-Text -Id $id -Value $number -Count $number))
    }
    if ($part.Count -eq 0) {
        if ($all.Count -eq 0) { return (Get-Text -Id 'summary.none') }
        return (Get-Text -Id 'summary.allPassed' -Value $all.Count)
    }
    $text = Get-TextList -Item $part.ToArray()
    if ($fail -eq 0) {
        return (Get-Text -Id 'summary.sentence.noFail' -Value $text)
    }
    return (Get-Text -Id 'summary.sentence' -Value $text)
}

function ConvertTo-OnOffText {
    # A yes or no value in words, for the report. A raw True or False must never
    # reach a reader, and a value that was not reported is said to be not set.
    param($Value)

    if ($Value -eq $true) { return (Get-Text -Id 'value.on') }
    if ($Value -eq $false) { return (Get-Text -Id 'value.off') }
    return (Get-Text -Id 'value.notSet')
}

function Get-DateText {
    # A date as a person reads it: 30 November 2026. Every date in the text of a
    # report or of the app is written this way. Dates in file names and in the
    # JSON files keep their own fixed forms.
    param([Parameter(Mandatory = $true)][datetime]$Date)

    return (Get-TextDate -Date $Date)
}

function Get-ResultDocument {
    # What results.json holds: the results with the facts of the read around them.
    # It reads nothing and writes nothing.
    param(
        [Parameter(Mandatory = $true)]$Snapshot,
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][object[]]$Result
    )

    return [pscustomobject][ordered]@{
        schemaVersion = $script:SnapshotSchemaVersion
        tool          = [pscustomobject][ordered]@{ name = $script:ToolName; version = $script:ToolVersion }
        # The language of the words in the results. The messages beside the
        # words, and every ID, status and field name, are the same in each.
        language      = [string]$script:Language
        collectedAt   = ConvertTo-IsoText $Snapshot.collectedAt
        tenant        = $Snapshot.tenant
        # The account that made the read, as the report shows it. Empty for a
        # snapshot from before the account was recorded.
        signedInAs    = [string]$Snapshot.signedInAs
        results       = @($Result)
    }
}
