# What both reports say, worked out once. The HTML and the Markdown writers lay out
# the same model, so that the two reports hold the same content.

# A plain name for each section of the snapshot, for the note about what was not read.
$script:SectionPlainNames = @{
    roleAssignments                = 'admin role assignments'
    partnerAccess                  = 'partner settings'
    securityDefaults               = 'security defaults'
    conditionalAccess              = 'Conditional Access policies'
    authenticationMethodsPolicy    = 'the authentication methods policy'
    userRegistrationDetails        = 'the report of registered sign-in methods'
    signIns                        = 'sign-in logs'
    applications                   = 'app registrations'
    servicePrincipals              = 'applications and their permissions'
    servicePrincipalSignInActivity = 'application sign-in activity'
    authorizationPolicy            = 'the user consent settings'
    dns                            = 'DNS records'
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
        return 'not recorded'
    }
    return (Get-DateWords -Date $date) + $date.ToString(', HH:mm', [System.Globalization.CultureInfo]::InvariantCulture) + ' UTC'
}

function Get-CheckListText {
    # 'check 10', 'checks 6 and 7' or 'checks 6, 7 and 8'.
    param([int[]]$Number)

    $all = @($Number | Sort-Object -Unique)
    if ($all.Count -eq 0) { return '' }
    if ($all.Count -eq 1) { return "check $($all[0])" }
    $head = @($all | Select-Object -First ($all.Count - 1)) -join ', '
    return "checks $head and $($all[$all.Count - 1])"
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
        $what = [string]$script:SectionPlainNames[$name]
        if ($name -like 'exo*') { $what = 'Exchange Online settings' }
        if ([string]::IsNullOrWhiteSpace($what)) { $what = $name }
        $key = "$($problem.Code)|$($problem.Text)"
        if (-not $groups.Contains($key)) {
            $groups[$key] = @{ What = @(); Checks = @(); Text = [string]$problem.Text; Remedy = [string]$problem.Remedy }
        }
        if ($groups[$key].What -notcontains $what) { $groups[$key].What += $what }
        $groups[$key].Checks += @($map[$name])
    }

    foreach ($key in $groups.Keys) {
        $group = $groups[$key]
        $whatText = [string]$group.What[0]
        if ($group.What.Count -gt 1) {
            $whatText = (@($group.What | Select-Object -First ($group.What.Count - 1)) -join ', ') + ' and ' + $group.What[$group.What.Count - 1]
        }
        [pscustomobject]@{
            What   = "Not read: $whatText."
            Text   = [string]$group.Text
            Remedy = [string]$group.Remedy
            Checks = @($group.Checks | Sort-Object -Unique)
        }
    }

    $roles = Get-SnapshotSection -Snapshot $Snapshot -Name 'roleAssignments'
    if ((Test-SectionOk $roles) -and $roles.data.eligibleRead -ne $true) {
        [pscustomobject]@{
            What   = 'Not read: eligible (just in time) role assignments.'
            Text   = 'They need Microsoft Entra ID P2. The lists show active assignments only.'
            Remedy = ''
            Checks = @(1, 2)
        }
    }
    foreach ($item in @(Get-ItemList $Result | Where-Object { [string]$_.ReasonCode -eq 'StaleData' })) {
        [pscustomobject]@{
            What   = 'Out of date: application sign-in activity.'
            Text   = 'The report that Microsoft keeps is out of date or empty, so it cannot show which applications are unused. This is usual without Microsoft Entra ID P1 or P2.'
            Remedy = ''
            Checks = @([int]$item.Number)
        }
    }
}

function Get-ReportMissedSummary {
    # The short form of what was missed, for 'About this read'. The label is said
    # once by the report, so the 'Not read:' and 'Out of date:' at the start of
    # each entry are taken off here.
    param($Missed)

    $notRead = @()
    $outOfDate = @()
    foreach ($part in @(Get-ItemList $Missed)) {
        $what = ([string]$part.What).Trim()
        if ($what -match '^Out of date:\s*(.+?)\.?$') { $outOfDate += $Matches[1] }
        elseif ($what -match '^Not read:\s*(.+?)\.?$') { $notRead += $Matches[1] }
        elseif ($what -ne '') { $notRead += $what.TrimEnd('.') }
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
        return @('not recorded')
    }
    $lines = @()
    if ($null -ne $options.signInLogDays) {
        $lines += "Sign-in logs: the last $([int]$options.signInLogDays) days, up to $([int]$options.maxSignIns) entries."
    }
    if ($options.skipExchange -eq $true) { $lines += 'Exchange Online: skipped by choice.' } else { $lines += 'Exchange Online: included.' }
    if ($options.olderExchangeSignIn -eq $true -and $options.skipExchange -ne $true) {
        if ($options.olderExchangeSignInAvailable -eq $true) { $lines += 'Exchange Online sign-in: the older sign-in window was asked for.' }
        else { $lines += 'Exchange Online sign-in: the older sign-in window was asked for, but the installed module has no switch for it, so its usual sign-in was used.' }
    }
    if ($options.skipDns -eq $true) { $lines += 'DNS lookups: skipped by choice.' } else { $lines += 'DNS lookups: included.' }
    if (-not [string]::IsNullOrWhiteSpace([string]$options.dnsServer)) { $lines += "DNS server asked: $($options.dnsServer)." }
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
    if ([string]::IsNullOrWhiteSpace($tenantName)) { $tenantName = 'Unknown tenant' }
    $signedInAs = [string]$Snapshot.signedInAs
    if ([string]::IsNullOrWhiteSpace($signedInAs)) { $signedInAs = 'not recorded' }
    $toolVersion = [string]$Snapshot.tool.version
    if ([string]::IsNullOrWhiteSpace($toolVersion)) { $toolVersion = 'not recorded' }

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
        $readerNote = 'This account holds the Global Administrator role. The read needs only read access. The Global Reader role is enough.'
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
        PlainWords    = @(Get-ReportPlainWords -Result $all -Attention $attention -MissedCount $missed.Count)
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
    # Who consented to a group of delegated permissions, to read on after the words
    # 'Consented by'. Results from an older version have the Consent field only.
    param($Entry)

    $text = [string]$Entry.ConsentBy
    if ([string]::IsNullOrWhiteSpace($text)) { $text = [string]$Entry.Consent }
    return $text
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

    return "Made with $($script:ProductName) by Nexa Core Security. Not made or endorsed by Microsoft. The 24-point checklist is by Nexa Core Security."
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
    switch ($status) {
        'Fail' {
            if ($wrong -eq '') { return ('Check {0} failed.' -f $number) }
            return ('Check {0} failed: {1}' -f $number, $wrong)
        }
        'Warning' {
            if ($wrong -eq '') { return ('Check {0} needs a look.' -f $number) }
            return ('Check {0} needs a look: {1}' -f $number, $wrong)
        }
        'Error' { return ('Check {0} could not be evaluated, because of a fault in the tool.' -f $number) }
        'Manual' { return ('Check {0} is for a person to confirm.' -f $number) }
    }
    return ('Check {0}.' -f $number)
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
        if ($manual -eq 1) { return 'Nothing failed or needs a look. 1 check is still to do by hand.' }
        return ('Nothing failed or needs a look. {0} checks are still to do by hand.' -f $manual)
    }
    $numbers = @($attention | Select-Object -First $script:FirstLookCount | ForEach-Object { [int]$_.Number })
    if ($numbers.Count -eq 1) {
        return ('Look at this first: check {0}.' -f $numbers[0])
    }
    $head = @($numbers | Select-Object -First ($numbers.Count - 1)) -join ', '
    return ('Look at these first: checks {0} and {1}.' -f $head, $numbers[$numbers.Count - 1])
}

function Get-ReportPlainWords {
    # The few sentences at the very top of a report, for someone who reads no
    # further: the counts, the first two things to do, and what else to know.
    param([object[]]$Result, [object[]]$Attention, [int]$MissedCount = 0)

    $all = @(Get-ItemList $Result)
    $list = @(Get-ItemList $Attention)
    $lines = New-Object 'System.Collections.Generic.List[string]'
    $lines.Add((Get-SummarySentence -Result $all))
    if ($list.Count -gt 0) {
        $lines.Add(('First, check {0}: {1}' -f [int]$list[0].Number, (Get-ReportNextStep $list[0])))
    }
    if ($list.Count -gt 1) {
        $lines.Add(('Then, check {0}: {1}' -f [int]$list[1].Number, (Get-ReportNextStep $list[1])))
    }
    if ($list.Count -eq 3) {
        $lines.Add('1 more check needs attention. It is listed under "What to look at first".')
    }
    elseif ($list.Count -gt 3) {
        $lines.Add(('{0} more checks need attention. They are listed under "What to look at first".' -f ($list.Count - 2)))
    }
    if ($list.Count -eq 0) {
        $manual = @($all | Where-Object { [string]$_.Status -eq 'Manual' }).Count
        if ($manual -eq 1) { $lines.Add('1 check is for a person to confirm. It is listed under "Still to do by hand".') }
        elseif ($manual -gt 1) { $lines.Add(('{0} checks are for a person to confirm. They are listed under "Still to do by hand".' -f $manual)) }
    }
    if ($MissedCount -gt 0) {
        $lines.Add('Parts of the read were missed, so this report is not complete.')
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

    return ('{0}. Read with version {1}. Evaluated with version {2} on {3}.' -f $script:ProductName, $ReadVersion, $script:ToolVersion, (Get-DateWords -Date $Now))
}

function Get-EvidenceTree {
    # The evidence lines of a check, with the lines that belong to a count put
    # under it. A line such as 'Forwarding inside the business: 3.' is followed by
    # its three items. The count is read from the line, and the items are nested
    # only when at least that many lines follow before the next line with a count.
    # Any other line stands on its own, as before.
    param([string[]]$Evidence)

    $lines = @(Get-ItemList $Evidence | ForEach-Object { [string]$_ })
    $countPattern = '^[^:]{3,}: (?<count>\d+)( of \d+)?\.(\s|$)'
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
    # contrast it must have. A test fails when a pair falls short.
    param()

    $pair = New-Object 'System.Collections.Generic.List[object]'
    foreach ($surface in @('Brush.Paper', 'Brush.Raised')) {
        $pair.Add(@('Brush.Ink', $surface, 4.5, 'Text'))
        $pair.Add(@('Brush.InkMuted', $surface, 4.5, 'Secondary text'))
        $pair.Add(@('Brush.PrimaryDeep', $surface, 4.5, 'Link'))
        $pair.Add(@('Brush.Primary', $surface, 4.5, 'Link under the pointer, the bar of a notice and the core point of the mark'))
        $pair.Add(@('Brush.Focus', $surface, 3.0, 'Focus ring'))
    }
    foreach ($status in $script:StatusOrder) {
        $pair.Add(@("Brush.Status.$status", "Brush.Tint.$status", 4.5, 'Status tag'))
    }
    foreach ($item in $pair) {
        [pscustomobject][ordered]@{
            Foreground = [string]$item[0]
            Background = [string]$item[1]
            Minimum    = [double]$item[2]
            Use        = [string]$item[3]
        }
    }
}
