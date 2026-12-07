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
    if ($null -eq $script:ChecklistData) {
        $path = Join-Path -Path $script:ModuleRoot -ChildPath 'Data\Checklist.psd1'
        $script:ChecklistData = Import-PowerShellDataFile -Path $path
    }
    return $script:ChecklistData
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
            reason = "The snapshot has no '$Name' section."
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
    $clean = $Text -replace 'eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}(\.[A-Za-z0-9_-]*)?', '[removed]'
    $clean = $clean -replace '(?i)bearer\s+[A-Za-z0-9._~+/=-]{8,}', '[removed]'
    $clean = $clean -replace '[\r\n\t\x0B\x0C\x85\u2028\u2029]+', ' '
    $keep = $false
    if ($KeepIsolate -and [string](Get-LanguageInfo).Direction -eq 'rtl') {
        $keep = (($clean -replace '[^\u2066\u2069]', '') -match '^(\u2066\u2069)+$')
    }
    # The soft hyphen is named, because Windows PowerShell does not count it as a
    # format character.
    if ($keep) {
        $clean = $clean -replace '(?![\u2066\u2069])[\p{Cf}\p{Cc}\u00AD]', ''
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

function ConvertTo-CheckResult {
    # Builds the one result object that every check returns.
    # -Detail is what the tool found. -ToConfirm is what a person must still confirm.
    # The Detail field of the result holds both, as it always has. Finding and
    # ToConfirm hold the two parts on their own. Fields are added here, never renamed,
    # so that an older reader of results.json still works.
    param(
        [Parameter(Mandatory = $true)]$Definition,
        [Parameter(Mandatory = $true)][string]$Status,
        [string[]]$Evidence = @(),
        [string]$Detail = '',
        [string]$Licence = '',
        [string]$ToConfirm = '',
        [string]$ReasonCode = '',
        $Data = $null
    )

    $validStatuses = @('Pass', 'Fail', 'Warning', 'Manual', 'NotAvailable', 'Error')
    if ($validStatuses -cnotcontains $Status) {
        throw "Unknown status '$Status' for check $($Definition.Id)."
    }

    $facts = @(
        foreach ($line in @($Evidence)) {
            if (-not [string]::IsNullOrWhiteSpace($line)) {
                # A line is never cut short. A cut line can end in the middle of a name.
                ConvertTo-SafeText -Text $line
            }
        }
    )
    $groupTitle = (Get-ChecklistData).Groups[$Definition.Group]
    $finding = ConvertTo-SafeText -Text $Detail
    $confirm = ConvertTo-SafeText -Text $ToConfirm

    # A pass on a partly automated check covers only what the tool can measure. Say so.
    $label = Get-StatusLabel -Status $Status
    if ($Status -eq 'Pass' -and [string]$Definition.Automation -eq 'Partly automated') {
        $label = Get-Text -Id 'status.label.PassPartly'
    }
    $nextStep = ''
    if ($null -ne $Definition.NextStep -and $Definition.NextStep.ContainsKey($Status)) {
        $nextStep = [string]$Definition.NextStep[$Status]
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
        Licence      = (ConvertTo-SafeText -Text $Licence)
        Automation   = [string]$Definition.Automation
        DataSource   = [string]$Definition.DataSource
        StatusLabel  = $label
        Finding      = $finding
        ToConfirm    = $confirm
        NextStep     = $nextStep
        ReasonCode   = $ReasonCode
        Data         = $Data
    }
}
function Get-SectionProblem {
    # Says in plain words why a section was not read, and what to do about it.
    # The text the service sent stays in the snapshot. It is never returned here,
    # so it cannot reach a result, a report or the app window.
    # Snapshots written before the 'code' field existed are read by their wording.
    param($Section)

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
    $remedy = ''
    switch ($code) {
        'SignInCancelled' {
            # The tool cannot know why. Microsoft's sign-in window reports the same
            # thing when the person closes it and when it closes by itself.
            $plain = 'The sign-in to Exchange Online did not finish. Microsoft''s sign-in window reported it as cancelled. That also happens when the window closes by itself, which has been seen with a passkey.'
            $remedy = 'Run the read again. If it happens again, choose another sign-in method at the Exchange Online sign-in, if the account has one. Or try the older sign-in window: tick "Use the older sign-in window for Exchange Online" under Options in the app, or pass -OlderExchangeSignIn. That is something to try. It is not known to help.'
        }
        'Skipped' { $remedy = 'Run the read again without skipping this step.' }
        'ExchangeOtherTenant' {
            $plain = 'The Exchange Online session was for another tenant than the Microsoft Graph session, so nothing was read from it.'
            $remedy = 'Close the app, or the PowerShell window the read ran in, so that the other session ends. On the command line, Disconnect-ExchangeOnline does the same. Then start again, run the read again and make the second sign-in with an account of the tenant that is being read.'
        }
        'ExchangeTenantUnknown' {
            $plain = 'The tool could not tell which tenant the Exchange Online session was for, so nothing was read from it.'
            $remedy = 'Update the ExchangeOnlineManagement module. Then close the app, or the PowerShell window the read ran in, start again and run the read again.'
        }
        'Permission' {
            $remedy = 'Ask an administrator of the tenant to give the account that makes the read the Global Reader role, and to approve the read permissions the tool asks for at sign-in. Then run the read again.'
        }
        'MissingCommand' {
            $remedy = 'Check that the Microsoft modules the tool needs are installed and up to date. Then close the app, or the PowerShell window the read ran in, start again and run the read again.'
        }
        'NotRecorded' { $plain = 'No reason was recorded.' }
        'Failed' { $remedy = 'Run the read again. If it fails again, the snapshot file holds the message from the service.' }
    }
    if ([string]::IsNullOrWhiteSpace($plain)) { $plain = 'The read failed.' }
    return [pscustomobject]@{
        Code   = $code
        Text   = $plain
        Remedy = $remedy
        Full   = ("$plain $remedy").Trim()
    }
}

function Get-SectionReasonText {
    # The plain reason for a section that was not read, with what to do about it.
    param($Section)
    return (Get-SectionProblem -Section $Section).Full
}

function Get-NotAvailableResult {
    # Result for a check whose data could not be read.
    param(
        [Parameter(Mandatory = $true)]$Definition,
        $Section,
        [string]$What = 'The data for this check',
        [string]$Licence = ''
    )

    $problem = Get-SectionProblem -Section $Section
    $detail = "$What could not be read, so this check was not evaluated. $($problem.Full)"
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

function Get-CountText {
    # A count with its noun: '1 user', '2 users'. The two forms are given whole,
    # so that neither is built by adding a letter.
    param(
        [Parameter(Mandatory = $true)][int]$Count,
        [Parameter(Mandatory = $true)][string]$One,
        [Parameter(Mandatory = $true)][string]$Many
    )

    if ($Count -eq 1) { return "1 $One" }
    return "$Count $Many"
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
        collectedAt   = ConvertTo-IsoText $Snapshot.collectedAt
        tenant        = $Snapshot.tenant
        # The account that made the read, as the report shows it. Empty for a
        # snapshot from before the account was recorded.
        signedInAs    = [string]$Snapshot.signedInAs
        results       = @($Result)
    }
}
