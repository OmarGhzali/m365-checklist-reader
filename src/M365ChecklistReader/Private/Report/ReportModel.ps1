# What both reports say, worked out once. The HTML and the Markdown writers lay out
# the same model, so that the two reports hold the same content.

# The sections of the snapshot that have a plain name in the table of strings,
# for the note about what was not read.
$script:SectionPlainNames = @(
    'roleAssignments', 'partnerAccess', 'securityDefaults', 'conditionalAccess', 'authenticationMethodsPolicy',
    'userRegistrationDetails', 'signIns', 'applications', 'servicePrincipals', 'servicePrincipalSignInActivity',
    'authorizationPolicy', 'dns'
)

function Get-SectionPlainName {
    # The plain name of a section of the snapshot, such as 'sign-in logs'.
    param([string]$Name)

    if ($Name -like 'exo*') { return (Get-Text -Id 'report.section.exchange') }
    if ($script:SectionPlainNames -contains $Name) { return (Get-Text -Id "report.section.$Name") }
    return $Name
}

function Get-ResultField {
    # A text field of a result. Results made by an older version of the tool do not
    # have the newer fields, so each one has a fallback.
    param($Item, [string]$Name)

    $value = [string]$Item.$Name
    if (-not [string]::IsNullOrWhiteSpace($value)) {
        return $value
    }
    switch ($Name) {
        'StatusLabel' { return (Get-StatusLabel -Status ([string]$Item.Status)) }
        'Finding' { if ($null -eq $Item.PSObject.Properties['Finding']) { return [string]$Item.Detail } }
    }
    return ''
}

function Get-ReportDateText {
    # A date and time that a person can read, with UTC stated.
    param($Value)

    $date = ConvertTo-UtcDate $Value
    if ($null -eq $date) {
        return (Get-Text -Id 'text.notRecorded')
    }
    return (Get-Text -Id 'text.dateTime' -Value (Get-DateText -Date $date), $date.ToString('HH:mm', [System.Globalization.CultureInfo]::InvariantCulture))
}

function Get-ReportMissedPart {
    # The parts of the read that were missed, each with the checks it affects and
    # what to do about it. Sections with the same cause are joined into one entry.
    param($Snapshot, $Result)

    $map = (Get-ChecklistData).SectionChecks
    $groups = [ordered]@{}
    $names = @()
    if ($null -ne $Snapshot -and $null -ne $Snapshot.sections) {
        $names = @($Snapshot.sections.PSObject.Properties | ForEach-Object { $_.Name })
    }
    foreach ($name in $names) {
        if (-not $map.ContainsKey($name)) { continue }
        $section = Get-SnapshotSection -Snapshot $Snapshot -Name $name
        if (Test-SectionOk $section) { continue }
        $problem = Get-SectionProblem -Section $section
        $what = Get-SectionPlainName -Name $name
        $key = "$($problem.Code)|$($problem.Text)"
        if (-not $groups.Contains($key)) {
            $groups[$key] = @{ What = @(); Checks = @(); Text = [string]$problem.Text; Remedy = [string]$problem.Remedy }
        }
        if ($groups[$key].What -notcontains $what) { $groups[$key].What += $what }
        $groups[$key].Checks += @($map[$name])
    }

    foreach ($key in $groups.Keys) {
        $group = $groups[$key]
        $whatText = Get-TextList -Item $group.What
        [pscustomobject]@{
            Kind   = 'NotRead'
            Short  = $whatText
            What   = (Get-Text -Id 'report.missed.notRead' -Value $whatText)
            Text   = [string]$group.Text
            Remedy = [string]$group.Remedy
            Checks = @($group.Checks | Sort-Object -Unique)
        }
    }

    $roles = Get-SnapshotSection -Snapshot $Snapshot -Name 'roleAssignments'
    if ((Test-SectionOk $roles) -and $roles.data.eligibleRead -ne $true) {
        [pscustomobject]@{
            Kind   = 'NotRead'
            Short  = (Get-Text -Id 'report.section.eligible')
            What   = (Get-Text -Id 'report.missed.notRead' -Value (Get-Text -Id 'report.section.eligible'))
            Text   = (Get-Text -Id 'report.missed.eligible')
            Remedy = ''
            Checks = @(1, 2)
        }
    }
    foreach ($item in @(Get-ItemList $Result | Where-Object { [string]$_.ReasonCode -eq 'StaleData' })) {
        [pscustomobject]@{
            Kind   = 'OutOfDate'
            Short  = (Get-SectionPlainName -Name 'servicePrincipalSignInActivity')
            What   = (Get-Text -Id 'report.missed.outOfDate' -Value (Get-SectionPlainName -Name 'servicePrincipalSignInActivity'))
            Text   = (Get-Text -Id 'report.missed.stale')
            Remedy = ''
            Checks = @([int]$item.Number)
        }
    }
}

function Get-ReportMissedSummary {
    # The short form of what was missed, for 'About this read'. The label is said
    # once by the report, so each entry is given without its 'Not read:' or
    # 'Out of date:'.
    param($Missed)

    $notRead = @()
    $outOfDate = @()
    foreach ($part in @(Get-ItemList $Missed)) {
        $short = ([string]$part.Short).Trim()
        if ($short -eq '') { continue }
        if ([string]$part.Kind -eq 'OutOfDate') { $outOfDate += $short } else { $notRead += $short }
    }
    return [pscustomobject]@{
        NotRead   = @($notRead)
        OutOfDate = @($outOfDate)
    }
}

function Get-ReportOptionText {
    # The options the read was made with, one line each.
    param($Snapshot)

    $options = $null
    if ($null -ne $Snapshot) { $options = $Snapshot.options }
    if ($null -eq $options) {
        return @(Get-Text -Id 'text.notRecorded')
    }
    $lines = @()
    if ($null -ne $options.signInLogDays) {
        $days = [int]$options.signInLogDays
        $lines += Get-Text -Id 'report.option.signInLogs' -Value $days, ([int]$options.maxSignIns) -Count $days
    }
    if ($options.skipExchange -eq $true) { $lines += Get-Text -Id 'report.option.exchange.skipped' } else { $lines += Get-Text -Id 'report.option.exchange.included' }
    if ($options.olderExchangeSignIn -eq $true -and $options.skipExchange -ne $true) {
        if ($options.olderExchangeSignInAvailable -eq $true) { $lines += Get-Text -Id 'report.option.exchangeSignIn.older' }
        else { $lines += Get-Text -Id 'report.option.exchangeSignIn.olderMissing' }
    }
    if ($options.skipDns -eq $true) { $lines += Get-Text -Id 'report.option.dns.skipped' } else { $lines += Get-Text -Id 'report.option.dns.included' }
    if (-not [string]::IsNullOrWhiteSpace([string]$options.dnsServer)) { $lines += Get-Text -Id 'report.option.dnsServer' -Value (ConvertTo-LtrValue -Text ([string]$options.dnsServer)) }
    return $lines
}

function Get-ReportModel {
    param($Snapshot, $Result)

    $all = @(Get-ItemList $Result)
    $counts = [ordered]@{}
    foreach ($status in $script:StatusOrder) {
        $counts[$status] = @($all | Where-Object { $_.Status -eq $status }).Count
    }
    $tenantName = [string]$Snapshot.tenant.displayName
    if ([string]::IsNullOrWhiteSpace($tenantName)) { $tenantName = Get-Text -Id 'report.unknownTenant' }
    $signedInAs = [string]$Snapshot.signedInAs
    if ([string]::IsNullOrWhiteSpace($signedInAs)) { $signedInAs = Get-Text -Id 'text.notRecorded' }
    $toolVersion = [string]$Snapshot.tool.version
    if ([string]::IsNullOrWhiteSpace($toolVersion)) { $toolVersion = Get-Text -Id 'text.notRecorded' }

    # What to look at first: the checks that failed, met a fault or need a look,
    # in the fixed order of the checklist data. The first five lead. The rest
    # follow under 'Also needs attention'.
    $attention = @(Get-AttentionList -Result $all)
    $first = @($attention | Select-Object -First $script:FirstLookCount)
    $also = @($attention | Select-Object -Skip $script:FirstLookCount)
    # With nothing to put right, the checks a person must still make are the headline.
    $byHand = @()
    if ($attention.Count -eq 0) {
        $byHand = @($all | Where-Object { [string]$_.Status -eq 'Manual' } | Sort-Object -Property Number)
    }

    $applications = $null
    $tableOwner = @($all | Where-Object { $null -ne $_.Data -and $null -ne $_.Data.Applications }) | Select-Object -First 1
    if ($null -ne $tableOwner) {
        $applications = @(Get-ItemList $tableOwner.Data.Applications)
    }
    # When no application has a known last sign-in, the table leaves the column out
    # and says once why, in place of 'Not known' on every row.
    $signInKnown = (@(Get-ItemList $applications | Where-Object { [string]$_.SignInState -ne 'NotKnown' -and -not [string]::IsNullOrWhiteSpace([string]$_.SignInState) }).Count -gt 0)

    $readerNote = ''
    if (Test-ReaderHoldsGlobalAdmin -Snapshot $Snapshot) {
        $readerNote = Get-Text -Id 'report.readerNote'
    }
    $missed = @(Get-ReportMissedPart -Snapshot $Snapshot -Result $all)

    return [pscustomobject]@{
        TenantName    = $tenantName
        TenantId      = [string]$Snapshot.tenant.id
        DefaultDomain = [string]$Snapshot.tenant.defaultDomain
        ReadAt        = (Get-ReportDateText $Snapshot.collectedAt)
        ReadAtIso     = [string](ConvertTo-IsoText $Snapshot.collectedAt)
        ToolVersion   = $toolVersion
        ToolLine      = (Get-ReportToolLine -ReadVersion $toolVersion)
        PlainWords    = @(Get-ReportPlainText -Result $all -Attention $attention -MissedCount $missed.Count)
        AlsoLook      = $also
        ByHand        = $byHand
        SignedInAs    = $signedInAs
        ReaderNote    = $readerNote
        Options       = @(Get-ReportOptionText -Snapshot $Snapshot)
        Counts        = $counts
        Sentence      = (Get-SummarySentence -Result $all)
        FirstLook     = $first
        Missed        = $missed
        MissedSummary = (Get-ReportMissedSummary -Missed $missed)
        Results       = $all
        Applications  = $applications
        SignInKnown   = $signInKnown
        TableOwner    = $tableOwner
    }
}

function Get-ReportConsentText {
    # Who consented to a group of delegated permissions: 'Consented by an
    # administrator, for all users'. Results from an older version do not have
    # the whole of it in one field, so it is put together from what they have.
    param($Entry)

    $whole = [string]$Entry.ConsentText
    if (-not [string]::IsNullOrWhiteSpace($whole)) { return $whole }
    $text = [string]$Entry.ConsentBy
    if ([string]::IsNullOrWhiteSpace($text)) { $text = [string]$Entry.Consent }
    return (Get-Text -Id 'report.apps.consentedBy' -Value $text)
}

function Get-ReportNextStep {
    # The first thing to do about a failed check or a warning.
    param($Item)

    $next = [string]$Item.NextStep
    if (-not [string]::IsNullOrWhiteSpace($next)) {
        return $next
    }
    return (Get-ResultField $Item 'Finding')
}

function Get-ReportEvidence {
    # The evidence lines a report shows for a check. Where the application table
    # holds the detail, the check shows its short summary only. Check 10 keeps every
    # line, because the table groups the applications with no permissions into one
    # row, and that row has no room for a sign-in date.
    param($Item, $Model)

    if ($null -ne $Model.Applications -and [string]$Item.Id -ne 'B10' -and $null -ne $Item.Data -and @(Get-ItemList $Item.Data.Summary).Count -gt 0) {
        return @(Get-ItemList $Item.Data.Summary | ForEach-Object { [string]$_ })
    }
    return @(Get-ItemList $Item.Evidence | ForEach-Object { [string]$_ })
}

function Test-ReportUsesTable {
    # True when a check points at the application table.
    param($Item, $Model)
    return ($null -ne $Model.Applications -and @('B9', 'B10', 'B11') -contains [string]$Item.Id)
}

function Get-ReportFooterText {
    # The one line at the foot of both reports that says whose tool made them. It
    # makes no claim on the report itself, which belongs to whoever ran the read.
    param()

    return (Get-Text -Id 'report.footer' -Value $script:ProductName)
}

# How many checks 'What to look at first' leads with.
$script:FirstLookCount = 5

function Get-CheckDefinition {
    # The entry of the checklist data for a result, found by its ID. Nothing, for
    # a result whose ID the data does not know.
    param($Item)

    return (@((Get-ChecklistData).Checks | Where-Object { [string]$_.Id -eq [string]$Item.Id }) | Select-Object -First 1)
}

function Get-CheckPriority {
    # The fixed place of a check in 'What to look at first'. 1 comes first.
    param($Item)

    $definition = Get-CheckDefinition -Item $Item
    if ($null -ne $definition -and $null -ne $definition.Priority) {
        return [int]$definition.Priority
    }
    return (100 + [int]$Item.Number)
}

function Get-AttentionList {
    # The checks that failed, met a fault or need a look, in the fixed order of
    # the checklist data. The app window lists them in the same order.
    param([object[]]$Result)

    $items = @(Get-ItemList $Result | Where-Object { @('Fail', 'Error', 'Warning') -contains [string]$_.Status })
    return @($items | Sort-Object -Property @{ Expression = { Get-CheckPriority -Item $_ } }, @{ Expression = { [int]$_.Number } })
}

function Get-AttentionHeadline {
    # One entry of 'What to look at first', worded by the result: 'Check 5 failed:
    # multi-factor sign-in is not required for everyone.' The title of a check is
    # worded as a goal that has been met, so it is not used beside a failure.
    # Each sentence is whole, with {0} for the number and {1} for what is wrong.
    param($Item)

    $number = [int]$Item.Number
    $status = [string]$Item.Status
    $wrong = ''
    $definition = Get-CheckDefinition -Item $Item
    if ($null -ne $definition -and $null -ne $definition.Headline -and $definition.Headline.ContainsKey($status)) {
        $wrong = [string]$definition.Headline[$status]
    }
    if (@('Fail', 'Warning') -contains $status) {
        if ($wrong -eq '') { return (Get-Text -Id "attention.$status" -Value $number) }
        return (Get-Text -Id "attention.$status.with" -Value $number, $wrong)
    }
    if (@('Error', 'Manual') -contains $status) {
        return (Get-Text -Id "attention.$status" -Value $number)
    }
    return (Get-Text -Id 'attention.other' -Value $number)
}

function Get-AttentionOrderText {
    # The same order in one sentence, for the summary of the app window:
    # 'Look at these first: checks 5, 1, 7, 16 and 4.' The numbers keep their order.
    param([object[]]$Result)

    $all = @(Get-ItemList $Result)
    $attention = @(Get-AttentionList -Result $all)
    if ($attention.Count -eq 0) {
        $manual = @($all | Where-Object { [string]$_.Status -eq 'Manual' }).Count
        if ($manual -eq 0) { return '' }
        return (Get-Text -Id 'attention.order.byHand' -Value $manual -Count $manual)
    }
    $numbers = @($attention | Select-Object -First $script:FirstLookCount | ForEach-Object { [int]$_.Number })
    if ($numbers.Count -eq 1) {
        return (Get-Text -Id 'attention.order.one' -Value $numbers[0])
    }
    return (Get-Text -Id 'attention.order.many' -Value (Get-TextList -Item $numbers))
}

function Get-ReportPlainText {
    # The few sentences at the very top of a report, for someone who reads no
    # further: the counts, the first two things to do, and what else to know.
    param([object[]]$Result, [object[]]$Attention, [int]$MissedCount = 0)

    $all = @(Get-ItemList $Result)
    $list = @(Get-ItemList $Attention)
    $lines = New-Object 'System.Collections.Generic.List[string]'
    $lines.Add((Get-SummarySentence -Result $all))
    if ($list.Count -gt 0) {
        $lines.Add((Get-Text -Id 'plain.first' -Value ([int]$list[0].Number), (Get-ReportNextStep $list[0])))
    }
    if ($list.Count -gt 1) {
        $lines.Add((Get-Text -Id 'plain.then' -Value ([int]$list[1].Number), (Get-ReportNextStep $list[1])))
    }
    if ($list.Count -ge 3) {
        $more = $list.Count - 2
        $lines.Add((Get-Text -Id 'plain.more' -Value $more -Count $more))
    }
    if ($list.Count -eq 0) {
        $manual = @($all | Where-Object { [string]$_.Status -eq 'Manual' }).Count
        if ($manual -gt 0) { $lines.Add((Get-Text -Id 'plain.byHand' -Value $manual -Count $manual)) }
    }
    if ($MissedCount -gt 0) {
        $lines.Add((Get-Text -Id 'plain.missed'))
    }
    return $lines.ToArray()
}

function Get-ReportToolLine {
    # Which version read the tenant, and which version worked out the results and
    # when. The two differ when a saved snapshot is evaluated again later.
    param(
        [string]$ReadVersion,
        [datetime]$Now = [datetime]::UtcNow
    )

    return (Get-Text -Id 'report.toolLine' -Value $script:ProductName, $ReadVersion, $script:ToolVersion, (Get-DateText -Date $Now))
}

function Get-EvidenceTree {
    # The evidence lines of a check, with the lines that belong to a count put
    # under it. A line such as 'Forwarding inside the business: 3.' is followed by
    # its three items. The count is read from the line, and the items are nested
    # only when at least that many lines follow before the next line with a count.
    # Any other line stands on its own, as before.
    param([string[]]$Evidence)

    $lines = @(Get-ItemList $Evidence | ForEach-Object { [string]$_ })
    # 'of' in '1 of 3' is one word in whatever language the line is in.
    $countPattern = '^[^:]{3,}: (?<count>\d+)( \S+ \d+)?\.(\s|$)'
    $index = 0
    while ($index -lt $lines.Count) {
        $line = $lines[$index]
        $items = @()
        if ($line -match $countPattern) {
            $wanted = [int]$Matches['count']
            $run = 0
            while (($index + 1 + $run) -lt $lines.Count -and $lines[$index + 1 + $run] -notmatch $countPattern) { $run++ }
            if ($wanted -gt 0 -and $run -ge $wanted) {
                $items = @($lines[($index + 1)..($index + $wanted)])
            }
        }
        [pscustomobject]@{ Text = $line; Items = $items }
        $index += 1 + $items.Count
    }
}

function Get-ReportColourPair {
    # Every pair of colours the HTML report puts together on screen, with the least
    # contrast it must have: 4.5 to 1 for text and 3 to 1 for a shape or the focus
    # ring. The names are those of Get-UiPalette. A test fails when a pair falls short.
    param()

    $pair = New-Object 'System.Collections.Generic.List[object]'
    # The page has the colour of the window, and a group has the colour of content.
    foreach ($surface in @('Brush.Window', 'Brush.Content')) {
        $pair.Add(@('Brush.Label', $surface, 4.5, 'Text'))
        $pair.Add(@('Brush.Secondary', $surface, 4.5, 'Secondary text, and the shape before the privacy notice'))
        $pair.Add(@('Brush.AccentText', $surface, 4.5, 'Link'))
        $pair.Add(@('Brush.AccentDeep', $surface, 4.5, 'Link under the pointer'))
        $pair.Add(@('Brush.Focus', $surface, 3.0, 'Focus ring'))
    }
    foreach ($status in $script:StatusOrder) {
        $pair.Add(@("Brush.Status.$status", 'Brush.Content', 3.0, 'Shape of a status'))
        $pair.Add(@("Brush.StatusText.$status", 'Brush.Content', 4.5, 'Words of a status'))
    }
    $pair.Add(@('Brush.Mark', 'Brush.Window', 3.0, 'The letter of the mark'))
    $pair.Add(@('Brush.MarkCore', 'Brush.Window', 3.0, 'The core point of the mark'))
    foreach ($item in $pair) {
        [pscustomobject][ordered]@{
            Foreground = [string]$item[0]
            Background = [string]$item[1]
            Minimum    = [double]$item[2]
            Use        = [string]$item[3]
        }
    }
}
