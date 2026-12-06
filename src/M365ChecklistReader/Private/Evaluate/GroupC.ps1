# Group C. Mail. Checks 13 to 18.

function Get-DnsCheckInput {
    # Returns the DNS section when it can be evaluated, or a NotAvailable result.
    param($Snapshot, $Definition)

    $section = Get-SnapshotSection -Snapshot $Snapshot -Name 'dns'
    if (-not (Test-SectionOk $section)) {
        return [pscustomobject]@{ Domains = @(); Result = (Get-NotAvailableResult -Definition $Definition -Section $section -What 'DNS records') }
    }
    $domains = @(Get-ItemList $section.data)
    if ($domains.Count -eq 0) {
        $result = ConvertTo-CheckResult -Definition $Definition -Status 'NotAvailable' -Detail 'No verified custom domain was found in this tenant, so there was nothing to look up. Domains ending in onmicrosoft.com are skipped.'
        return [pscustomobject]@{ Domains = @(); Result = $result }
    }
    return [pscustomobject]@{ Domains = $domains; Result = $null }
}

function Get-DomainFinding {
    # The main sentence of a DNS check: what was found, and for which domains.
    # The check has the status of its worst domain, so the sentence is chosen by
    # that status and names the domains that have it. {0} in a sentence stands for
    # their names. How the check works is not said here. It is in the checklist
    # data, and the reports show it under 'How it is checked'.
    param(
        [object[]]$Domain,
        [object[]]$PerDomain,
        [Parameter(Mandatory = $true)][string]$Status,
        [Parameter(Mandatory = $true)][hashtable]$Sentence
    )

    $names = @(
        for ($index = 0; $index -lt @($PerDomain).Count; $index++) {
            if ([string]$PerDomain[$index].Status -eq $Status) { [string]$Domain[$index].domain }
        }
    )
    if (-not $Sentence.ContainsKey($Status)) {
        return ''
    }
    return ([string]$Sentence[$Status] -f ($names -join ', '))
}

function Get-SpfDomainResult {
    param($Domain)

    $name = [string]$Domain.domain
    if (-not [string]::IsNullOrWhiteSpace([string]$Domain.spf.error)) {
        return [pscustomobject]@{ Status = 'NotAvailable'; Text = "${name}: the lookup failed. Run the read again, or try another DNS server." }
    }
    $records = @(Get-ItemList $Domain.spf.records | ForEach-Object { ([string]$_).Trim() } | Where-Object { $_ -match '^(?i)v=spf1(\s|$)' })
    if ($records.Count -eq 0) {
        return [pscustomobject]@{ Status = 'Fail'; Text = "${name}: no SPF record." }
    }
    if ($records.Count -gt 1) {
        return [pscustomobject]@{ Status = 'Fail'; Text = "${name}: $($records.Count) SPF records. Receivers treat more than one as an error." }
    }
    $record = $records[0]
    if ($record -match '(?i)\s\+?all\s*$') {
        return [pscustomobject]@{ Status = 'Fail'; Text = "${name}: the record ends in +all, which allows any server. Record: $record" }
    }
    # A receiver stops at the first "all" it meets. One that allows, anywhere in
    # the record, allows any server, whatever comes after it.
    if ($record -match '(?i)\s\+?all\s') {
        return [pscustomobject]@{ Status = 'Fail'; Text = "${name}: the record holds +all before its end, which allows any server. Record: $record" }
    }
    # A range that covers a very large part of the internet allows nearly any
    # server, even when the record ends in -all.
    $wide = @(
        foreach ($term in @($record -split '\s+')) {
            if ($term -match '^(?i)[+]?ip4:[^/]*/(?<bits>\d+)$' -and [int]$Matches['bits'] -lt 8) { $term }
            elseif ($term -match '^(?i)[+]?ip6:[^/]*/(?<bits>\d+)$' -and [int]$Matches['bits'] -lt 16) { $term }
            elseif ($term -match '^(?i)[+]?(a|mx)(:[^/]*)?/(?<bits>\d+)(//\d+)?$' -and [int]$Matches['bits'] -lt 8) { $term }
            elseif ($term -match '^(?i)[+]?(a|mx)(:[^/]*)?(/\d+)?//(?<bits>\d+)$' -and [int]$Matches['bits'] -lt 16) { $term }
        }
    )
    if ($wide.Count -gt 0) {
        return [pscustomobject]@{ Status = 'Warning'; Text = "${name}: the record allows a very large range of addresses ($($wide -join ', ')), so nearly any server may send for the domain. Record: $record" }
    }
    if ($record -match '(?i)\s[-~]all\s*$') {
        return [pscustomobject]@{ Status = 'Pass'; Text = "${name}: $record" }
    }
    if ($record -match '(?i)\sredirect=\S+') {
        # The answer is in the record of the other domain, which was not read.
        return [pscustomobject]@{ Status = 'Manual'; Text = "${name}: the record hands the decision to another domain (redirect), which the tool does not follow. Look at the SPF record of that domain. Record: $record" }
    }
    return [pscustomobject]@{ Status = 'Warning'; Text = "${name}: the record does not end in -all or ~all, so it does not tell receivers to distrust other servers. Record: $record" }
}

function Test-CheckC13 {
    param($Snapshot, $Definition)

    $inputData = Get-DnsCheckInput -Snapshot $Snapshot -Definition $Definition
    if ($null -ne $inputData.Result) {
        return $inputData.Result
    }
    $perDomain = @($inputData.Domains | ForEach-Object { Get-SpfDomainResult $_ })
    $status = Get-WorstStatus -Status @($perDomain | ForEach-Object { $_.Status })
    $evidence = @($perDomain | ForEach-Object { "[$($_.Status)] $($_.Text)" })

    $detail = Get-DomainFinding -Domain $inputData.Domains -PerDomain $perDomain -Status $status -Sentence @{
        Pass         = 'Every domain that was checked has one SPF record, and the record tells receivers to distrust other servers.'
        Fail         = 'SPF is missing, or allows any server, for: {0}.'
        Warning      = 'The SPF record is weaker than it should be for: {0}.'
        Manual       = 'The SPF record hands the decision to another domain, which the tool does not follow, for: {0}.'
        NotAvailable = 'The SPF lookup failed for: {0}. The check is not complete.'
    }
    $confirm = 'The tool cannot tell whether the record lists every service the business uses to send email. SPF alone does not protect the sender address that people see.'
    return ConvertTo-CheckResult -Definition $Definition -Status $status -Evidence $evidence -Detail $detail -ToConfirm $confirm
}

function Get-DkimDomainResult {
    # -ConfigRead says whether the signing configuration of Exchange Online was
    # read. Keys in DNS show that the domain is prepared. Only Exchange Online
    # says whether signing is switched on, so keys alone never give a pass.
    param($Domain, $DkimConfig, [bool]$ConfigRead = $true)

    $name = [string]$Domain.domain
    $selectors = @(Get-ItemList $Domain.dkim)
    $published = @()
    $pointerOnly = @()
    $errors = @()
    foreach ($selector in $selectors) {
        $hasKey = (@(Get-ItemList $selector.records | Where-Object { [string]$_ -match 'p=[A-Za-z0-9+/]{20,}' }).Count -gt 0)
        if ($hasKey) {
            $published += [string]$selector.selector
        }
        elseif (-not [string]::IsNullOrWhiteSpace([string]$selector.error)) {
            $errors += [string]$selector.selector
        }
        elseif (-not [string]::IsNullOrWhiteSpace([string]$selector.cname)) {
            $pointerOnly += [string]$selector.selector
        }
    }

    $config = @(Get-ItemList $DkimConfig | Where-Object { [string]$_.domain -eq $name }) | Select-Object -First 1
    if ($null -ne $config -and $config.enabled -eq $false) {
        return [pscustomobject]@{ Status = 'Fail'; Text = "${name}: DKIM signing is switched off in Exchange Online. Selectors with a key in DNS: $($published.Count)." }
    }
    $signing = ''
    $signingOn = ($null -ne $config -and $config.enabled -eq $true)
    if ($signingOn) {
        $signing = ' Signing is switched on in Exchange Online.'
    }

    if ($published.Count -ge 2) {
        if ($signingOn) {
            return [pscustomobject]@{ Status = 'Pass'; Text = "${name}: selector1 and selector2 each publish a key.$signing" }
        }
        if (-not $ConfigRead) {
            return [pscustomobject]@{ Status = 'Manual'; Text = "${name}: selector1 and selector2 each publish a key. Whether signing is switched on in Exchange Online was not read. Confirm it in the Microsoft Defender portal, under Email authentication settings, DKIM." }
        }
        if ($null -eq $config) {
            return [pscustomobject]@{ Status = 'Warning'; Text = "${name}: selector1 and selector2 each publish a key, but Exchange Online lists no DKIM signing configuration for this domain, so the tool cannot say that mail is signed with them." }
        }
        return [pscustomobject]@{ Status = 'Warning'; Text = "${name}: selector1 and selector2 each publish a key, but the signing configuration in Exchange Online does not say whether signing is switched on." }
    }
    if ($published.Count -eq 1) {
        return [pscustomobject]@{ Status = 'Warning'; Text = "${name}: only $($published[0]) publishes a key. Microsoft 365 uses two selectors so that keys can be changed.$signing" }
    }
    if ($errors.Count -gt 0) {
        return [pscustomobject]@{ Status = 'NotAvailable'; Text = "${name}: the lookup failed for $($errors -join ', ')." }
    }
    if ($pointerOnly.Count -gt 0) {
        return [pscustomobject]@{ Status = 'Fail'; Text = "${name}: a CNAME exists for $($pointerOnly -join ', '), but no key is published behind it. Signing may not be switched on." }
    }
    return [pscustomobject]@{ Status = 'Fail'; Text = "${name}: no Microsoft 365 DKIM selector was found." }
}

function Test-CheckC14 {
    param($Snapshot, $Definition)

    $inputData = Get-DnsCheckInput -Snapshot $Snapshot -Definition $Definition
    if ($null -ne $inputData.Result) {
        return $inputData.Result
    }
    $dkimConfig = @()
    $dkimSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'exoDkim'
    if (Test-SectionOk $dkimSection) {
        $dkimConfig = @(Get-ItemList $dkimSection.data)
    }
    $configRead = Test-SectionOk $dkimSection
    $perDomain = @($inputData.Domains | ForEach-Object { Get-DkimDomainResult -Domain $_ -DkimConfig $dkimConfig -ConfigRead $configRead })
    $status = Get-WorstStatus -Status @($perDomain | ForEach-Object { $_.Status })
    $evidence = @($perDomain | ForEach-Object { "[$($_.Status)] $($_.Text)" })
    if (-not (Test-SectionOk $dkimSection)) {
        $evidence += "The Exchange Online DKIM signing configuration was not read, so only DNS was checked. $(Get-SectionReasonText $dkimSection)"
    }

    $detail = Get-DomainFinding -Domain $inputData.Domains -PerDomain $perDomain -Status $status -Sentence @{
        Pass         = 'Outgoing mail is signed for every domain that was checked: both Microsoft 365 selectors publish a key, and signing is switched on.'
        Fail         = 'DKIM signing is not in place for: {0}.'
        Warning      = 'DKIM signing is only partly in place, or cannot be confirmed, for: {0}.'
        Manual       = 'The keys are published, but whether signing is switched on was not read, for: {0}.'
        NotAvailable = 'The DKIM lookup failed for: {0}. The check is not complete.'
    }
    $confirm = 'A domain that sends through another service may sign with other selectors, which the tool does not see. A signature does not prove that a message is safe.'
    return ConvertTo-CheckResult -Definition $Definition -Status $status -Evidence $evidence -Detail $detail -ToConfirm $confirm
}

function Get-DmarcDomainResult {
    param($Domain)

    $name = [string]$Domain.domain
    if (-not [string]::IsNullOrWhiteSpace([string]$Domain.dmarc.error)) {
        return [pscustomobject]@{ Status = 'NotAvailable'; Text = "${name}: the lookup failed. Run the read again, or try another DNS server." }
    }
    $records = @(Get-ItemList $Domain.dmarc.records | ForEach-Object { ([string]$_).Trim() } | Where-Object { $_ -match '^(?i)v=DMARC1(\s*;|\s*$)' })
    if ($records.Count -eq 0) {
        return [pscustomobject]@{ Status = 'Fail'; Text = "${name}: no DMARC record." }
    }
    if ($records.Count -gt 1) {
        return [pscustomobject]@{ Status = 'Fail'; Text = "${name}: $($records.Count) DMARC records. Receivers ignore DMARC when there is more than one." }
    }

    $record = $records[0]
    $tags = @{}
    foreach ($part in $record.Split(';')) {
        $pair = $part.Split('=', 2)
        if ($pair.Count -eq 2) {
            $tags[$pair[0].Trim().ToLowerInvariant()] = $pair[1].Trim()
        }
    }
    $policy = ([string]$tags['p']).ToLowerInvariant()
    $subPolicy = ([string]$tags['sp']).ToLowerInvariant()
    $percent = 100
    if ($tags.ContainsKey('pct')) {
        $parsedPercent = 0
        if ([int]::TryParse($tags['pct'], [ref]$parsedPercent)) { $percent = $parsedPercent }
    }
    $reports = ''
    if (-not $tags.ContainsKey('rua')) {
        $reports = ' No report address (rua) is set, so no reports are collected.'
    }

    switch ($policy) {
        'reject' {
            if ($percent -lt 100) {
                return [pscustomobject]@{ Status = 'Warning'; Text = "${name}: p=reject applies to $percent percent of mail only.$reports Record: $record" }
            }
            if ($subPolicy -eq 'none' -or $subPolicy -eq 'quarantine') {
                return [pscustomobject]@{ Status = 'Warning'; Text = "${name}: p=reject, but subdomains use sp=$subPolicy.$reports Record: $record" }
            }
            return [pscustomobject]@{ Status = 'Pass'; Text = "${name}: p=reject.$reports Record: $record" }
        }
        'quarantine' {
            return [pscustomobject]@{ Status = 'Warning'; Text = "${name}: p=quarantine. Failures are not rejected yet.$reports Record: $record" }
        }
        'none' {
            return [pscustomobject]@{ Status = 'Warning'; Text = "${name}: p=none. This is the first step, which only collects reports.$reports Record: $record" }
        }
        default {
            return [pscustomobject]@{ Status = 'Fail'; Text = "${name}: the record has no valid policy (p). Record: $record" }
        }
    }
}

function Test-CheckC15 {
    param($Snapshot, $Definition)

    $inputData = Get-DnsCheckInput -Snapshot $Snapshot -Definition $Definition
    if ($null -ne $inputData.Result) {
        return $inputData.Result
    }
    $perDomain = @($inputData.Domains | ForEach-Object { Get-DmarcDomainResult $_ })
    $status = Get-WorstStatus -Status @($perDomain | ForEach-Object { $_.Status })
    $evidence = @($perDomain | ForEach-Object { "[$($_.Status)] $($_.Text)" })

    $detail = Get-DomainFinding -Domain $inputData.Domains -PerDomain $perDomain -Status $status -Sentence @{
        Pass         = 'Every domain that was checked tells receivers to reject fake mail: the DMARC policy is reject for all mail.'
        Fail         = 'There is no usable DMARC record for: {0}.'
        Warning      = 'DMARC is published, but it does not yet tell receivers to reject all fake mail, for: {0}.'
        NotAvailable = 'The DMARC lookup failed for: {0}. The check is not complete.'
    }
    $confirm = 'Fix genuine senders before asking receivers to reject. DMARC does not stop lookalike domains, and each receiver decides how to act on it.'
    return ConvertTo-CheckResult -Definition $Definition -Status $status -Evidence $evidence -Detail $detail -ToConfirm $confirm
}

function Get-MailboxLookup {
    # A lookup of the mailboxes and other recipients that were read, by every name
    # Exchange Online may use for one: address, name, alias, IDs and the older
    # Exchange address. A key that two recipients share is not used, so that
    # nothing is guessed. The display name is left out on purpose: it is not
    # unique, and a contact outside the business can carry the same one.
    # -Recipient takes the mail contacts, mail users and groups, when they were read.
    param([object[]]$Mailbox, [object[]]$Recipient)

    $lookup = @{}
    $entries = New-Object 'System.Collections.Generic.List[object]'
    foreach ($item in @(Get-ItemList $Mailbox)) {
        $entries.Add([pscustomobject]@{
                Kind = 'Mailbox'; Id = "mailbox|$([string]$item.primarySmtpAddress)"; Item = $item
                Keys = @([string]$item.primarySmtpAddress, [string]$item.name, [string]$item.alias, [string]$item.identity, [string]$item.guid, [string]$item.exchangeGuid, [string]$item.externalDirectoryObjectId, [string]$item.legacyExchangeDN)
            })
    }
    foreach ($item in @(Get-ItemList $Recipient)) {
        $entries.Add([pscustomobject]@{
                Kind = 'Recipient'; Id = "recipient|$([string]$item.guid)|$([string]$item.primarySmtpAddress)|$([string]$item.identity)"; Item = $item
                Keys = @([string]$item.primarySmtpAddress, [string]$item.name, [string]$item.identity, [string]$item.guid, [string]$item.externalDirectoryObjectId, [string]$item.legacyExchangeDN)
            })
    }
    foreach ($entry in $entries) {
        foreach ($text in @(Get-ItemList $entry.Keys)) {
            $key = ([string]$text).Trim().ToLowerInvariant()
            if ($key -eq '') { continue }
            if (-not $lookup.ContainsKey($key)) {
                $lookup[$key] = $entry
            }
            elseif ($null -ne $lookup[$key] -and [string]$lookup[$key].Id -ne [string]$entry.Id) {
                $lookup[$key] = $null
            }
        }
    }
    return $lookup
}

function Get-MailboxLabel {
    # A recipient of this tenant, as "Name (address)". -Kind adds what it is,
    # as in "Name (mail contact, address)".
    param($Mailbox, [string]$Address = '', [string]$Kind = '')

    $shown = ([string]$Address).Trim()
    if ($shown -eq '') { $shown = ([string]$Mailbox.primarySmtpAddress).Trim() }
    $name = ([string]$Mailbox.displayName).Trim()
    if ($name -eq '') { $name = ([string]$Mailbox.name).Trim() }
    $inside = @(@($Kind, $shown) | Where-Object { $_ -ne '' }) -join ', '
    if ($name -eq '' -or $name -eq $shown) {
        if ($Kind -eq '') { return $shown }
        $name = $shown
        $inside = $Kind
    }
    if ($inside -eq '') {
        return $name
    }
    return "$name ($inside)"
}

function Get-RecipientPlace {
    # Places an entry of the lookup. A mailbox is inside. A mail contact, a mail
    # user or a guest is placed by the address its mail is sent on to. A group is
    # inside, and is marked as a group, because its members are not read.
    param($Entry, [string[]]$InternalDomain)

    $item = $Entry.Item
    if ($Entry.Kind -eq 'Mailbox') {
        return [pscustomobject]@{ Place = 'Inside'; Text = (Get-MailboxLabel $item); Group = $false }
    }
    $type = ([string]$item.recipientType).Trim().ToLowerInvariant()
    $details = ([string]$item.recipientTypeDetails).Trim().ToLowerInvariant()
    if ($type -eq 'mailcontact' -or $type -eq 'mailuser') {
        $kind = 'mail contact'
        if ($type -eq 'mailuser') { $kind = 'mail user' }
        if ($details -eq 'guestmailuser') { $kind = 'guest' }
        $address = ([string]$item.externalEmailAddress).Trim() -replace '^(?i)smtp:', ''
        if ($address -eq '') { $address = ([string]$item.primarySmtpAddress).Trim() }
        if ($address -notmatch '^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$') {
            return [pscustomobject]@{ Place = 'Unplaced'; Text = (Get-MailboxLabel $item -Address 'address not resolved' -Kind $kind); Group = $false }
        }
        $place = 'Outside'
        if ($InternalDomain -contains (Get-DomainFromAddress $address)) { $place = 'Inside' }
        return [pscustomobject]@{ Place = $place; Text = (Get-MailboxLabel $item -Address $address -Kind $kind); Group = $false }
    }
    if ($type -match 'group$' -or $details -eq 'groupmailbox' -or $details -eq 'roomlist') {
        $kind = 'group'
        if ($details -eq 'groupmailbox') { $kind = 'Microsoft 365 group' }
        return [pscustomobject]@{ Place = 'Inside'; Text = (Get-MailboxLabel $item -Kind $kind); Group = $true }
    }
    # A kind of recipient that the tool does not know how to place.
    return [pscustomobject]@{ Place = 'Unplaced'; Text = (Get-MailboxLabel $item -Address 'address not resolved'); Group = $false }
}

function Get-ForwardTarget {
    # Says where one forwarding target leads: Inside, Outside or Unplaced.
    # Exchange Online gives a target in several shapes: an address, a name, an ID,
    # or a display name with an address of some type in square brackets.
    # A target is inside only when it is an address on a domain of this tenant, a
    # mailbox that was read, a contact whose address is on such a domain, or a
    # group. A target that is none of these is outside when it is an address, and
    # unplaced when the tool cannot tell.
    # The older Exchange address (EX:/o=...) is never shown.
    param([string]$Text, [hashtable]$Lookup, [string[]]$InternalDomain)

    $addressPattern = '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}'
    $value = ([string]$Text).Trim()
    $label = ''
    $kind = ''
    if ($value -match '^"(?<label>[^"]*)"\s*\[(?<kind>[A-Za-z0-9]+):(?<value>.*)\]$') {
        $label = ([string]$Matches['label']).Trim()
        $kind = ([string]$Matches['kind']).ToLowerInvariant()
        $value = ([string]$Matches['value']).Trim()
    }
    elseif ($value -match '^\[?(?<kind>smtp|ex|x500):(?<value>[^\]]*)\]?$') {
        $kind = ([string]$Matches['kind']).ToLowerInvariant()
        $value = ([string]$Matches['value']).Trim()
    }
    if ($label -match '/o=|/cn=|(?i)^ex:' -or $label -eq $value) {
        $label = ''
    }
    $isOldAddress = ($kind -eq 'ex' -or $kind -eq 'x500' -or $value -match '^/o=' -or $value -match '/cn=')

    if (-not $isOldAddress -and ($kind -eq 'smtp' -or $kind -eq '')) {
        $addresses = @([regex]::Matches($value, $addressPattern) | ForEach-Object { $_.Value })
        if ($addresses.Count -gt 0) {
            foreach ($address in $addresses) {
                $entry = $null
                if ($null -ne $Lookup) { $entry = $Lookup[$address.ToLowerInvariant()] }
                if ($null -ne $entry) {
                    Get-RecipientPlace -Entry $entry -InternalDomain $InternalDomain
                    continue
                }
                $shown = $address
                if ($label -ne '' -and $addresses.Count -eq 1) { $shown = "$label ($address)" }
                $place = 'Outside'
                if ($InternalDomain -contains (Get-DomainFromAddress $address)) { $place = 'Inside' }
                [pscustomobject]@{ Place = $place; Text = $shown; Group = $false }
            }
            return
        }
    }

    $entry = $null
    if ($null -ne $Lookup -and $value -ne '') { $entry = $Lookup[$value.ToLowerInvariant()] }
    if ($null -ne $entry) {
        return (Get-RecipientPlace -Entry $entry -InternalDomain $InternalDomain)
    }
    if ($label -ne '') {
        return [pscustomobject]@{ Place = 'Unplaced'; Text = "$label (address not resolved)" }
    }
    if ($isOldAddress -or $kind -ne '' -or $value -eq '') {
        return [pscustomobject]@{ Place = 'Unplaced'; Text = 'a recipient the tool could not name' }
    }
    if ($value -match '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$') {
        return [pscustomobject]@{ Place = 'Unplaced'; Text = "a recipient the tool could not name (ID $(Get-ShortId $value))" }
    }
    return [pscustomobject]@{ Place = 'Unplaced'; Text = "$value (address not resolved)" }
}

function Get-ForwardTargetText {
    # Sorts forwarding targets into three lists of text: outside the business,
    # inside it, and those the tool could not place.
    param([string[]]$Target, [hashtable]$Lookup, [string[]]$InternalDomain)

    $external = @()
    $internal = @()
    $unplaced = @()
    $groups = 0
    foreach ($item in @(Get-ItemList $Target)) {
        foreach ($found in @(Get-ForwardTarget -Text ([string]$item) -Lookup $Lookup -InternalDomain $InternalDomain)) {
            if ($found.Group -eq $true) { $groups++ }
            switch ($found.Place) {
                'Inside' { $internal += [string]$found.Text }
                'Outside' { $external += [string]$found.Text }
                default { $unplaced += [string]$found.Text }
            }
        }
    }
    return [pscustomobject]@{ External = @($external); Internal = @($internal); Unplaced = @($unplaced); Groups = $groups }
}

function Get-AutoForwardingText {
    # One sentence about the forwarding mode of an outbound spam policy. The three
    # modes are worded after Microsoft's description of AutoForwardingMode. The
    # tool promises nothing about what Microsoft does.
    param([string]$Name, [string]$Mode)

    $start = "Outbound spam policy '$Name':"
    switch (([string]$Mode).Trim().ToLowerInvariant()) {
        'automatic' {
            return "$start automatic forwarding to outside addresses is left to Microsoft (mode Automatic). Microsoft documents that this acts as Off, which blocks it, in most tenants, but that it can still act as On in a tenant that already used it before 2021. The tool cannot tell which applies here. Microsoft advises setting On or Off."
        }
        'on' { return "$start automatic forwarding to outside addresses is not blocked by this policy (mode On)." }
        'off' { return "$start automatic forwarding to outside addresses is blocked by this policy (mode Off)." }
        '' { return "$start the mode for automatic forwarding was not reported." }
    }
    return "$start the mode for automatic forwarding is '$Mode', which the tool does not know."
}

function Test-CheckC16 {
    param($Snapshot, $Definition)

    $mailboxSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'exoMailboxes'
    if (-not (Test-SectionOk $mailboxSection)) {
        return Get-NotAvailableResult -Definition $Definition -Section $mailboxSection -What 'Exchange Online mailboxes'
    }

    $internalDomains = @()
    $acceptedSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'exoAcceptedDomains'
    if (Test-SectionOk $acceptedSection) {
        $internalDomains += @(Get-ItemList $acceptedSection.data | ForEach-Object { ([string]$_).ToLowerInvariant() })
    }
    $domainSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'domains'
    if (Test-SectionOk $domainSection) {
        $internalDomains += @(Get-ItemList $domainSection.data | ForEach-Object { ([string]$_.id).ToLowerInvariant() })
    }

    $externalLines = New-Object 'System.Collections.Generic.List[string]'
    $internalLines = New-Object 'System.Collections.Generic.List[string]'
    $unplacedLines = New-Object 'System.Collections.Generic.List[string]'
    $mailboxes = @(Get-ItemList $mailboxSection.data)
    # Mail contacts, mail users and groups. A snapshot from before does not hold
    # them, and a read may fail to get them. Targets that are one of them then
    # stay unplaced, as before.
    $recipientSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'exoRecipients'
    $recipientsRead = Test-SectionOk $recipientSection
    $recipients = @()
    if ($recipientsRead) { $recipients = @(Get-ItemList $recipientSection.data.recipients) }
    $lookup = Get-MailboxLookup -Mailbox $mailboxes -Recipient $recipients
    $groupTargets = 0

    foreach ($mailbox in $mailboxes) {
        $targets = @()
        if (-not [string]::IsNullOrWhiteSpace([string]$mailbox.forwardingSmtpAddress)) { $targets += [string]$mailbox.forwardingSmtpAddress }
        if (-not [string]::IsNullOrWhiteSpace([string]$mailbox.forwardingAddress)) { $targets += [string]$mailbox.forwardingAddress }
        if ($targets.Count -eq 0) { continue }
        $split = Get-ForwardTargetText -Target $targets -Lookup $lookup -InternalDomain $internalDomains
        $groupTargets += [int]$split.Groups
        if ($split.External.Count -gt 0) { $externalLines.Add("Mailbox $($mailbox.primarySmtpAddress) forwards all mail to $($split.External -join ', ').") }
        if ($split.Unplaced.Count -gt 0) { $unplacedLines.Add("Mailbox $($mailbox.primarySmtpAddress) forwards all mail to $($split.Unplaced -join ', ').") }
        if ($split.Internal.Count -gt 0) { $internalLines.Add("Mailbox $($mailbox.primarySmtpAddress) forwards all mail to $($split.Internal -join ', ').") }
    }

    $ruleSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'exoInboxRules'
    $rulesRead = Test-SectionOk $ruleSection
    $ruleFailures = 0
    if ($rulesRead) {
        $ruleFailures = @(Get-ItemList $ruleSection.data.failedMailboxes).Count
        foreach ($rule in @(Get-ItemList $ruleSection.data.rules)) {
            $targets = @(Get-ItemList $rule.forwardTo) + @(Get-ItemList $rule.forwardAsAttachmentTo) + @(Get-ItemList $rule.redirectTo)
            if ($targets.Count -eq 0) { continue }
            $state = ''
            if ($rule.enabled -eq $false) { $state = ' (rule is disabled)' }
            $split = Get-ForwardTargetText -Target $targets -Lookup $lookup -InternalDomain $internalDomains
            $groupTargets += [int]$split.Groups
            if ($split.External.Count -gt 0) { $externalLines.Add("Inbox rule '$($rule.name)' on $($rule.mailbox) sends mail to $($split.External -join ', ')$state.") }
            if ($split.Unplaced.Count -gt 0) { $unplacedLines.Add("Inbox rule '$($rule.name)' on $($rule.mailbox) sends mail to $($split.Unplaced -join ', ')$state.") }
            if ($split.Internal.Count -gt 0) { $internalLines.Add("Inbox rule '$($rule.name)' on $($rule.mailbox) sends mail to $($split.Internal -join ', ')$state.") }
        }
    }

    $transportSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'exoTransportRules'
    $transportRead = Test-SectionOk $transportSection
    if ($transportRead) {
        foreach ($rule in @(Get-ItemList $transportSection.data)) {
            $state = ([string]$rule.state).Trim()
            if ($state -ne '') { $state = " ($state)" }
            $split = Get-ForwardTargetText -Target @(Get-ItemList $rule.targets) -Lookup $lookup -InternalDomain $internalDomains
            $groupTargets += [int]$split.Groups
            if ($split.External.Count -gt 0) { $externalLines.Add("Transport rule '$($rule.name)'$state sends mail to $($split.External -join ', ').") }
            if ($split.Unplaced.Count -gt 0) { $unplacedLines.Add("Transport rule '$($rule.name)'$state sends mail to $($split.Unplaced -join ', ').") }
            if ($split.Internal.Count -gt 0) { $internalLines.Add("Transport rule '$($rule.name)'$state sends mail to $($split.Internal -join ', ').") }
        }
    }

    $evidence = New-Object 'System.Collections.Generic.List[string]'
    $evidence.Add("Mailboxes read: $($mailboxes.Count).")
    $evidence.Add("Forwarding to an address outside the business: $($externalLines.Count).")
    foreach ($line in $externalLines) { $evidence.Add($line) }
    $evidence.Add("Forwarding to a recipient the tool could not place: $($unplacedLines.Count).")
    foreach ($line in $unplacedLines) { $evidence.Add($line) }
    if ($unplacedLines.Count -gt 0) {
        if ($recipientsRead) {
            $evidence.Add('A recipient is placed only when it is an address, or when it matches a mailbox, a mail contact, a mail user or a group that was read. A recipient listed here matched none of them. It may have been deleted.')
        }
        else {
            $evidence.Add('A recipient is placed inside the business only when it is an address on a domain of this tenant, or one of the mailboxes that were read. Mail contacts, mail users and groups were not read, so a recipient that is one of them cannot be placed.')
        }
        if (@($mailboxes | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_.name) }).Count -eq 0) {
            $evidence.Add('This snapshot holds no mailbox names, so a recipient given by name could not be matched to a mailbox. A new read keeps them.')
        }
    }
    $evidence.Add("Forwarding inside the business: $($internalLines.Count).")
    foreach ($line in $internalLines) { $evidence.Add($line) }
    if ($groupTargets -gt 0) {
        $evidence.Add('A group is counted as inside the business. The tool does not read the members of a group, so a member outside the business would not show here.')
    }
    if (-not $recipientsRead -and [string]$recipientSection.code -ne 'NotInSnapshot') {
        $evidence.Add("Mail contacts, mail users and groups were not read. $(Get-SectionReasonText $recipientSection)")
    }
    elseif ($recipientsRead -and $recipientSection.data.microsoft365GroupsRead -eq $false) {
        $evidence.Add('Microsoft 365 groups could not be read, so a recipient that is one of them cannot be placed.')
    }
    if (-not $rulesRead) {
        $evidence.Add("Inbox rules were not read. $(Get-SectionReasonText $ruleSection)")
    }
    elseif ($ruleFailures -gt 0) {
        $evidence.Add("Inbox rules could not be read for $ruleFailures mailboxes.")
    }
    if (-not $transportRead) {
        $evidence.Add("Transport rules were not read. $(Get-SectionReasonText $transportSection)")
    }
    $outboundSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'exoOutboundSpam'
    if (Test-SectionOk $outboundSection) {
        foreach ($policy in @(Get-ItemList $outboundSection.data)) {
            $evidence.Add((Get-AutoForwardingText -Name ([string]$policy.name) -Mode ([string]$policy.autoForwardingMode)))
        }
    }

    $closing = 'Hidden inbox rules are not listed by Exchange Online, so the tool cannot see them. Record a suspicious rule as evidence before removing it.'
    if ($externalLines.Count -gt 0) {
        $detail = 'Mail is forwarded outside the business. Confirm with the owner of each mailbox that the forwarding is wanted.'
        if ($unplacedLines.Count -gt 0) { $detail = "$detail Some mail is also forwarded to a recipient that the tool could not place. Find out where each one leads." }
        return ConvertTo-CheckResult -Definition $Definition -Status 'Warning' -Evidence $evidence.ToArray() -Detail $detail -ToConfirm $closing
    }
    if ($unplacedLines.Count -gt 0) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'Warning' -Evidence $evidence.ToArray() -Detail 'Mail is forwarded to a recipient that the tool could not place inside or outside the business. Find out where each one leads, and treat it as outside until that is known.' -ToConfirm $closing
    }
    if ($internalLines.Count -gt 0) {
        $detail = 'Mail is forwarded inside the business only. Confirm that each rule is wanted.'
        if ($groupTargets -gt 0) { $detail = 'Mail is forwarded inside the business only, as far as the tool can see. Some of it goes to a group, and the tool does not read who is in a group. Confirm that each rule is wanted.' }
        return ConvertTo-CheckResult -Definition $Definition -Status 'Manual' -Evidence $evidence.ToArray() -Detail $detail -ToConfirm $closing
    }
    if (-not $rulesRead -or $ruleFailures -gt 0) {
        $detail = 'No mailbox forwarding was found, but inbox rules could not be read for every mailbox, so the check is not complete.'
        if (-not $transportRead) { $detail = 'No mailbox forwarding was found, but inbox rules could not be read for every mailbox, and transport rules could not be read, so the check is not complete.' }
        return ConvertTo-CheckResult -Definition $Definition -Status 'NotAvailable' -Evidence $evidence.ToArray() -Detail $detail -ToConfirm $closing
    }
    if (-not $transportRead) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'NotAvailable' -Evidence $evidence.ToArray() -Detail 'No forwarding was found in the mailbox settings or inbox rules, but transport rules could not be read, so the check is not complete.' -ToConfirm $closing
    }
    return ConvertTo-CheckResult -Definition $Definition -Status 'Pass' -Evidence $evidence.ToArray() -Detail 'No forwarding was found in the mailbox settings, inbox rules or transport rules that the tool read.' -ToConfirm $closing
}

function Get-SystemMailboxKind {
    # Names the kind of a mailbox that Microsoft 365 makes for itself, or returns
    # nothing for a mailbox of the business. It goes by the type that Exchange
    # Online reports. The fixed start of the address of such a mailbox is used
    # only when the type does not say that the mailbox is a person's or a shared
    # one: anyone who can make a mailbox can give it such an address.
    param($Mailbox)

    $type = ([string]$Mailbox.recipientTypeDetails).Trim().ToLowerInvariant()
    $address = ([string]$Mailbox.primarySmtpAddress).Trim().ToLowerInvariant()
    if ($type -eq 'usermailbox' -or $type -eq 'sharedmailbox') { return '' }
    if ($type -eq 'discoverymailbox' -or $address.StartsWith('discoverysearchmailbox{')) { return 'discovery search mailbox' }
    if ($type -eq 'arbitrationmailbox' -or $address.StartsWith('systemmailbox{')) { return 'system mailbox' }
    if ($type -eq 'auditlogmailbox' -or $type -eq 'auxauditlogmailbox') { return 'audit log mailbox' }
    if ($type -eq 'monitoringmailbox' -or $address.StartsWith('healthmailbox')) { return 'monitoring mailbox' }
    if ($type -eq 'supervisoryreviewpolicymailbox') { return 'supervision mailbox' }
    if ($address.StartsWith('federatedemail.') -or $address.StartsWith('migration.8f3e7716-2011-43e4-96b1-aba62d229136')) { return 'system mailbox' }
    return ''
}

function Test-CheckC17 {
    param($Snapshot, $Definition)

    $licence = 'Which actions are recorded, and for how long, depend on the licence and settings.'
    $orgSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'exoOrganizationConfig'
    if (-not (Test-SectionOk $orgSection)) {
        return Get-NotAvailableResult -Definition $Definition -Section $orgSection -What 'The Exchange Online organisation configuration' -Licence $licence
    }

    # A configuration that does not say whether auditing is off was not read.
    # It must not be taken as "auditing is on".
    if ($null -eq $orgSection.data -or -not ($orgSection.data.auditDisabled -is [bool])) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'NotAvailable' -Licence $licence -Detail 'The Exchange Online organisation configuration was read, but it did not say whether mailbox auditing is switched off for the organisation, so this check was not evaluated. Run the read again.'
    }

    $evidence = New-Object 'System.Collections.Generic.List[string]'
    $auditDisabled = ($orgSection.data.auditDisabled -eq $true)
    if ($auditDisabled) {
        $evidence.Add('Mailbox auditing is switched off for the organisation.')
    }
    else {
        $evidence.Add('Mailbox auditing is on for the organisation.')
    }

    $notAudited = @()
    $systemNotAudited = @()
    $mailboxSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'exoMailboxes'
    if (Test-SectionOk $mailboxSection) {
        $mailboxes = @(Get-ItemList $mailboxSection.data)
        $system = @($mailboxes | Where-Object { (Get-SystemMailboxKind $_) -ne '' })
        $own = @($mailboxes | Where-Object { (Get-SystemMailboxKind $_) -eq '' })
        $notAudited = @($own | Where-Object { $_.auditEnabled -eq $false })
        $systemNotAudited = @($system | Where-Object { $_.auditEnabled -eq $false })
        $evidence.Add("Mailboxes read: $($mailboxes.Count). Mailboxes of the business, such as people's and shared ones: $($own.Count). Mailboxes that Microsoft 365 makes for itself: $($system.Count).")
        $evidence.Add("Mailboxes of the business with auditing switched off on the mailbox: $($notAudited.Count) of $($own.Count).")
        foreach ($line in @($notAudited | ForEach-Object { [string]$_.primarySmtpAddress })) { $evidence.Add($line) }
        if ($notAudited.Count -gt 0 -and -not $auditDisabled) {
            $evidence.Add('Microsoft documents that, while auditing is on for the organisation, it overrides this setting on user and shared mailboxes. Review each one all the same.')
        }
        if ($system.Count -gt 0) {
            $evidence.Add("Mailboxes that Microsoft 365 makes for itself with auditing switched off on the mailbox: $($systemNotAudited.Count) of $($system.Count). These do not count against this check.")
            foreach ($item in $systemNotAudited) { $evidence.Add("$([string]$item.primarySmtpAddress) ($(Get-SystemMailboxKind $item))") }
        }
    }
    else {
        $evidence.Add("Mailboxes were not read. $(Get-SectionReasonText $mailboxSection)")
    }

    $bypass = @()
    $bypassSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'exoAuditBypass'
    $bypassRead = Test-SectionOk $bypassSection
    if ($bypassRead) {
        $bypass = @(Get-ItemList $bypassSection.data)
        $evidence.Add("Accounts whose mailbox access is not recorded (audit bypass): $($bypass.Count).")
        foreach ($line in @($bypass | ForEach-Object { [string]$_ })) { $evidence.Add($line) }
    }
    else {
        $evidence.Add("Audit bypass associations were not read. $(Get-SectionReasonText $bypassSection)")
    }

    if ($auditDisabled) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'Fail' -Evidence $evidence.ToArray() -Licence $licence -Detail 'Mailbox auditing is switched off for the whole organisation. After an incident, there would be no record of what was opened. The logs must be on beforehand.'
    }
    if ($notAudited.Count -gt 0 -or $bypass.Count -gt 0) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'Warning' -Evidence $evidence.ToArray() -Licence $licence -Detail 'Mailbox auditing is on for the organisation, but some mailboxes of the business have it switched off, or some accounts bypass it. Review each one.'
    }
    if (-not (Test-SectionOk $mailboxSection)) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'NotAvailable' -Evidence $evidence.ToArray() -Licence $licence -Detail 'Mailbox auditing is on for the organisation, but the mailboxes could not be read, so the check is not complete.'
    }
    if (-not $bypassRead) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'NotAvailable' -Evidence $evidence.ToArray() -Licence $licence -Detail 'Mailbox auditing is on for the organisation, and no mailbox of the business that the tool read has it switched off. The accounts that bypass auditing could not be read, so the check is not complete.'
    }
    return ConvertTo-CheckResult -Definition $Definition -Status 'Pass' -Evidence $evidence.ToArray() -Licence $licence -Detail 'Mailbox auditing is on for the organisation, no mailbox of the business that the tool read has it switched off, and no account bypasses it.' -ToConfirm 'The tool does not check how long the records are kept.'
}

function Get-AntiPhishPolicyText {
    # One anti-phishing policy in words. A value that was not reported is left out.
    # The policy's own "enabled" field is not shown as on or off: Microsoft
    # documents it as reserved for its own use. Whether a custom policy is applied
    # is kept in its rule, which the tool does not read, and Microsoft documents
    # that the default policy cannot be switched off.
    param($Policy)

    $name = "Anti-phishing policy '$($Policy.name)'"
    if ($Policy.isDefault -eq $true) { $name = "$name (the default policy)" }
    $parts = New-Object 'System.Collections.Generic.List[string]'
    if ($null -ne $Policy.enableSpoofIntelligence) { $parts.Add("spoof intelligence $(ConvertTo-OnOffText $Policy.enableSpoofIntelligence)") }
    if ($null -ne $Policy.enableMailboxIntelligence) { $parts.Add("mailbox intelligence $(ConvertTo-OnOffText $Policy.enableMailboxIntelligence)") }
    $level = ([string]$Policy.phishThresholdLevel).Trim()
    $levelNames = @{ '1' = 'standard'; '2' = 'aggressive'; '3' = 'more aggressive'; '4' = 'most aggressive' }
    if ($levelNames.ContainsKey($level)) {
        $parts.Add("phishing threshold $level ($($levelNames[$level]))")
    }
    elseif ($level -ne '') {
        $parts.Add("phishing threshold $level")
    }
    $text = "$name."
    if ($parts.Count -gt 0) { $text = "${name}: $($parts.ToArray() -join ', ')." }
    if ($Policy.enabled -eq $false) {
        if ($Policy.isDefault -eq $true) {
            $text = "$text Its own 'enabled' field reads off. Microsoft documents that field as reserved for its own use, and that the default policy cannot be switched off, so the tool does not count it as off."
        }
        else {
            $text = "$text Its own 'enabled' field reads off. Microsoft documents that field as reserved for its own use. Whether the policy is applied is kept in its rule, which the tool does not read, so the tool cannot tell."
        }
    }
    return $text
}

function Test-CheckC18 {
    param($Snapshot, $Definition)

    $licence = 'Safe Links and the stronger anti-phishing options need Microsoft Defender for Office 365. The basic anti-phishing policy is part of every Exchange Online licence.'
    $phishSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'exoAntiPhish'
    $linkSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'exoSafeLinks'
    if (-not (Test-SectionOk $phishSection) -and -not (Test-SectionOk $linkSection)) {
        return Get-NotAvailableResult -Definition $Definition -Section $phishSection -What 'Anti-phishing and Safe Links policies' -Licence $licence
    }

    $evidence = New-Object 'System.Collections.Generic.List[string]'
    $weak = New-Object 'System.Collections.Generic.List[string]'

    if (Test-SectionOk $phishSection) {
        $policies = @(Get-ItemList $phishSection.data)
        $evidence.Add("Anti-phishing policies: $($policies.Count).")
        foreach ($policy in $policies) {
            $evidence.Add((Get-AntiPhishPolicyText -Policy $policy))
        }
        if ($policies.Count -gt 0) {
            $evidence.Add('Mailbox intelligence and the phishing threshold are used only with Microsoft Defender for Office 365.')
        }
        $default = @($policies | Where-Object { $_.isDefault -eq $true }) | Select-Object -First 1
        if ($null -ne $default -and $default.enableSpoofIntelligence -eq $false) {
            $weak.Add('Spoof intelligence is off in the default anti-phishing policy.')
        }
    }
    else {
        $evidence.Add("Anti-phishing policies were not read. $(Get-SectionReasonText $phishSection)")
    }

    if (Test-SectionOk $linkSection) {
        if ($linkSection.data.available -eq $true) {
            $linkPolicies = @(Get-ItemList $linkSection.data.policies)
            $evidence.Add("Safe Links policies: $($linkPolicies.Count).")
            foreach ($policy in $linkPolicies) {
                $through = 'opening the original address from the warning page is not reported'
                if ($policy.allowClickThrough -eq $true) { $through = 'people may open the original address from the warning page' }
                elseif ($policy.allowClickThrough -eq $false) { $through = 'people may not open the original address from the warning page' }
                $evidence.Add("Safe Links policy '$($policy.name)': email $(ConvertTo-OnOffText $policy.enableSafeLinksForEmail), Teams $(ConvertTo-OnOffText $policy.enableSafeLinksForTeams), Office apps $(ConvertTo-OnOffText $policy.enableSafeLinksForOffice), $through.")
            }
            $forEmail = @($linkPolicies | Where-Object { $_.enableSafeLinksForEmail -eq $true })
            if ($forEmail.Count -eq 0) {
                $weak.Add('No Safe Links policy covers email.')
            }
        }
        else {
            $evidence.Add('Safe Links commands are not available in this tenant. The licence may not include Microsoft Defender for Office 365.')
        }
    }
    else {
        $evidence.Add("Safe Links policies were not read. $(Get-SectionReasonText $linkSection)")
    }

    $closing = 'A person must review the settings against what the licence offers, and say if something needs a different one. No filter catches everything.'
    if ($weak.Count -gt 0) {
        foreach ($line in $weak) { $evidence.Add($line) }
        # Lead with what was found. Each line is a whole sentence.
        return ConvertTo-CheckResult -Definition $Definition -Status 'Warning' -Evidence $evidence.ToArray() -Licence $licence -Detail ($weak.ToArray() -join ' ') -ToConfirm $closing
    }
    return ConvertTo-CheckResult -Definition $Definition -Status 'Manual' -Evidence $evidence.ToArray() -Licence $licence -Detail 'The two settings that the tool tests are in order, as far as they were read. The other settings are listed for a person to review.' -ToConfirm 'A person must review them against what the licence offers, and say if something needs a different one. No filter catches everything.'
}
