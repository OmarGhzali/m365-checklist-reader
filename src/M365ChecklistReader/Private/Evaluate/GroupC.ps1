# Group C. Mail. Checks 13 to 18.
# The checks give messages, see Get-Message. The words are in the table of strings.

function Get-DnsCheckInput {
    # Returns the DNS section when it can be evaluated, or a NotAvailable result.
    param($Snapshot, $Definition)

    $section = Get-SnapshotSection -Snapshot $Snapshot -Name 'dns'
    if (-not (Test-SectionOk $section)) {
        return [pscustomobject]@{ Domains = @(); Result = (Get-NotAvailableResult -Definition $Definition -Section $section -WhatId 'notAvailable.dns') }
    }
    $domains = @(Get-ItemList $section.data)
    if ($domains.Count -eq 0) {
        $result = ConvertTo-CheckResult -Definition $Definition -Status 'NotAvailable' -Detail (Get-Message -Id 'c.noDomain')
        return [pscustomobject]@{ Domains = @(); Result = $result }
    }
    return [pscustomobject]@{ Domains = $domains; Result = $null }
}

function ConvertTo-ValueText {
    # One value of a message in words, in the language in use.
    param([AllowNull()]$Value)

    return (ConvertTo-MessageText -Message (Get-Message -Id 'text.value' -Value $Value))
}

function Get-DomainResult {
    # What was found for one domain: its status, and the message that says it.
    # Text holds the same in words.
    param([string]$Status, $Message)

    return [pscustomobject]@{ Status = $Status; Message = $Message; Text = (ConvertTo-MessageText -Message $Message) }
}

function Get-DomainLine {
    # The line of evidence for one domain: its status in square brackets, then
    # what was found.
    param($Result)

    return (Get-Message -Id 'c.domainLine' -Value (Get-Message -Id ('c.status.' + [string]$Result.Status)), $Result.Message)
}

function Get-DomainFinding {
    # The main sentence of a DNS check: what was found, and for which domains.
    # The check has the status of its worst domain, so the sentence is chosen by
    # that status and names the domains that have it. The sentences of a check
    # are in the table of strings under -Prefix, one for each status, with {0}
    # for the names. How the check works is not said here. It is in the
    # checklist data, and the reports show it under 'How it is checked'.
    param(
        [object[]]$Domain,
        [object[]]$PerDomain,
        [Parameter(Mandatory = $true)][string]$Status,
        [Parameter(Mandatory = $true)][string]$Prefix
    )

    $names = @(
        for ($index = 0; $index -lt @($PerDomain).Count; $index++) {
            if ([string]$PerDomain[$index].Status -eq $Status) { ConvertTo-LtrValue -Text ([string]$Domain[$index].domain) }
        }
    )
    if (-not (Get-StringTable -Language 'en').ContainsKey("$Prefix$Status")) {
        return $null
    }
    return (Get-Message -Id "$Prefix$Status" -Value (ConvertTo-ListValue -Item $names -Join comma))
}

function Test-IsSpfTerm {
    # True when one part of an SPF record is written as the standard asks. A receiver
    # treats a record with any other part as an error, wherever the part stands. A
    # name with an equals sign that is not known is allowed, and is ignored.
    # https://www.rfc-editor.org/rfc/rfc7208.txt, sections 4.6, 5, 6 and 12
    param([string]$Term)

    # A name has a dot in it, or a macro, which starts with a per cent sign.
    $name = '(?=\S*(\.[^\s.,;]|%))[^\s,;]+'
    if ($Term -match '^(?i)(redirect|exp)=') { return ($Term -match "^(?i)(redirect|exp)=$name$") }
    if ($Term -match '^[A-Za-z][A-Za-z0-9._-]*=') { return $true }
    if ($Term -match '^(?i)[-+?~]?all$') { return $true }
    if ($Term -match "^(?i)[-+?~]?(include|exists):$name$") { return $true }
    if ($Term -match "^(?i)[-+?~]?ptr(:$name)?$") { return $true }
    if ($Term -match '^(?i)[-+?~]?(a|mx)(?<name>:[^/]+)?(/(?<four>\d{1,3}))?(//(?<six>\d{1,3}))?$') {
        $four = [string]$Matches['four']; $six = [string]$Matches['six']; $host_ = [string]$Matches['name']
        if ($four -ne '' -and [int]$four -gt 32) { return $false }
        if ($six -ne '' -and [int]$six -gt 128) { return $false }
        return ($host_ -eq '' -or $host_ -match "^:$name$")
    }
    if ($Term -match '^(?i)[-+?~]?ip(?<kind>[46]):(?<address>[0-9A-Fa-f:.]+)(/(?<bits>\d{1,3}))?$') {
        $kind = [string]$Matches['kind']; $address = [string]$Matches['address']; $bits = [string]$Matches['bits']
        if ($kind -eq '4') {
            if ($address -notmatch '^\d{1,3}(\.\d{1,3}){3}$') { return $false }
            if (@($address.Split('.') | Where-Object { [int]$_ -gt 255 }).Count -gt 0) { return $false }
            return ($bits -eq '' -or [int]$bits -le 32)
        }
        # Eight groups, or fewer with one "::". The last two can stand as an IPv4 address.
        if ($address -match '^(?<head>.*:)(?<tail>\d{1,3}(\.\d{1,3}){3})$') {
            $head = [string]$Matches['head']
            if (@(([string]$Matches['tail']).Split('.') | Where-Object { [int]$_ -gt 255 }).Count -gt 0) { return $false }
            $address = $head + '0:0'
        }
        $sides = @($address -split '::')
        if ($sides.Count -gt 2) { return $false }
        foreach ($side in $sides) { if ($side -ne '' -and $side -notmatch '^[0-9A-Fa-f]{1,4}(:[0-9A-Fa-f]{1,4})*$') { return $false } }
        $groups = @($address.Split(':') | Where-Object { $_ -ne '' }).Count
        if (($sides.Count -eq 1 -and $groups -ne 8) -or $groups -gt $(if ($sides.Count -eq 2) { 7 } else { 8 })) { return $false }
        return ($bits -eq '' -or [int]$bits -le 128)
    }
    return $false
}

function Get-SpfDomainResult {
    param($Domain)

    $name = ConvertTo-LtrValue -Text ([string]$Domain.domain)
    if ($null -eq $Domain.spf -or -not [string]::IsNullOrWhiteSpace([string]$Domain.spf.error)) {
        return (Get-DomainResult -Status 'NotAvailable' -Message (Get-Message -Id 'c.lookupFailed' -Value $name))
    }
    $records = @(Get-ItemList $Domain.spf.records | ForEach-Object { ([string]$_).Trim() } | Where-Object { $_ -match '^(?i)v=spf1(\s|$)' })
    if ($records.Count -eq 0) {
        return (Get-DomainResult -Status 'Fail' -Message (Get-Message -Id 'c13.none' -Value $name))
    }
    if ($records.Count -gt 1) {
        return (Get-DomainResult -Status 'Fail' -Message (Get-Message -Id 'c13.many' -Value $name, $records.Count))
    }
    $record = $records[0]
    $shown = ConvertTo-LtrValue -Text $record
    # One part that is written wrongly makes the whole record an error.
    $terms = @($record -split '\s+' | Select-Object -Skip 1 | Where-Object { $_ -ne '' })
    $wrong = @($terms | Where-Object { -not (Test-IsSpfTerm -Term $_) })
    # The name of a real part with = in place of : is no error. Receivers ignore it, so
    # the senders that it was meant to allow are not allowed.
    $ignored = @($terms | Where-Object { $_ -match '^(?i)(include|exists|ptr|ip4|ip6|a|mx|all)=' })
    foreach ($once in @('redirect', 'exp')) {
        $same = @($terms | Where-Object { $_ -match "^(?i)$once=" })
        if ($same.Count -gt 1) { $wrong += $same[1] }
    }
    if ($wrong.Count -gt 0) {
        $list = ConvertTo-ListValue -Item @($wrong | ForEach-Object { ConvertTo-LtrValue -Text $_ }) -Join comma
        return (Get-DomainResult -Status 'Fail' -Message (Get-Message -Id 'c13.mistake' -Value $name, $list, $shown))
    }
    if ($ignored.Count -gt 0) {
        $list = ConvertTo-ListValue -Item @($ignored | ForEach-Object { ConvertTo-LtrValue -Text $_ }) -Join comma
        return (Get-DomainResult -Status 'Fail' -Message (Get-Message -Id 'c13.equals' -Value $name, $list, $shown))
    }
    if ($record -match '(?i)\s\+?all\s*$') {
        return (Get-DomainResult -Status 'Fail' -Message (Get-Message -Id 'c13.plusAll' -Value $name, $shown))
    }
    # A receiver stops at the first "all" it meets. One that allows, anywhere in
    # the record, allows any server, whatever comes after it.
    if ($record -match '(?i)\s\+?all\s') {
        return (Get-DomainResult -Status 'Fail' -Message (Get-Message -Id 'c13.plusAllInside' -Value $name, $shown))
    }
    # A range that covers a very large part of the internet allows nearly any
    # server, even when the record ends in -all.
    $wide = @(
        foreach ($term in @($record -split '\s+')) {
            if ($term -match '^(?i)[+]?ip4:[^/]*/(?<bits>\d{1,3})$' -and [int]$Matches['bits'] -lt 8) { $term }
            elseif ($term -match '^(?i)[+]?ip6:[^/]*/(?<bits>\d{1,3})$' -and [int]$Matches['bits'] -lt 16) { $term }
            elseif ($term -match '^(?i)[+]?(a|mx)(:[^/]*)?/(?<bits>\d{1,3})(//\d+)?$' -and [int]$Matches['bits'] -lt 8) { $term }
            elseif ($term -match '^(?i)[+]?(a|mx)(:[^/]*)?(/\d+)?//(?<bits>\d{1,3})$' -and [int]$Matches['bits'] -lt 16) { $term }
        }
    )
    if ($wide.Count -gt 0) {
        $ranges = ConvertTo-ListValue -Item @($wide | ForEach-Object { ConvertTo-LtrValue -Text $_ }) -Join comma
        return (Get-DomainResult -Status 'Warning' -Message (Get-Message -Id 'c13.wide' -Value $name, $ranges, $shown))
    }
    # Several ranges that are each small enough can cover as much together. IPv4 is
    # counted in networks of the size /24, and IPv6 in networks of the size /40.
    $room4 = 0
    $room6 = 0
    foreach ($term in $terms) {
        if ($term -match '^(?i)[+]?ip4:[^/]*/(?<bits>\d{1,3})$' -and [int]$Matches['bits'] -le 24) { $room4 += 1 -shl (24 - [int]$Matches['bits']) }
        elseif ($term -match '^(?i)[+]?ip6:[^/]*/(?<bits>\d{1,3})$' -and [int]$Matches['bits'] -le 40) { $room6 += 1 -shl (40 - [int]$Matches['bits']) }
    }
    if ($room4 -gt (1 -shl 16) -or $room6 -gt (1 -shl 24)) {
        return (Get-DomainResult -Status 'Warning' -Message (Get-Message -Id 'c13.wideTogether' -Value $name, $shown))
    }
    # "exists" asks whether a name has an address. With no part that changes from one
    # mail to the next, the answer is the same for every server.
    # https://www.rfc-editor.org/rfc/rfc7208.txt, section 5.7
    $always = @($terms | Where-Object { $_ -match '^(?i)[+]?exists:' -and $_ -notmatch '%\{' })
    if ($always.Count -gt 0) {
        $list = ConvertTo-ListValue -Item @($always | ForEach-Object { ConvertTo-LtrValue -Text $_ }) -Join comma
        return (Get-DomainResult -Status 'Warning' -Message (Get-Message -Id 'c13.exists' -Value $name, $list, $shown))
    }
    # The lookups that the record itself asks for. The records that it includes can
    # ask for more, which the tool does not count.
    $lookups = @($terms | Where-Object { $_ -match '^(?i)([-+?~]?(include:|exists:|(a|mx|ptr)([:/]|$))|redirect=)' }).Count
    if ($lookups -gt 10) {
        return (Get-DomainResult -Status 'Warning' -Message (Get-Message -Id 'c13.lookups' -Value $name, $lookups, $shown))
    }
    # The same for ?all, which says nothing about any server that is not listed.
    if ($record -match '(?i)\s\?all\s') {
        return (Get-DomainResult -Status 'Warning' -Message (Get-Message -Id 'c13.neutralInside' -Value $name, $shown))
    }
    if ($record -match '(?i)\s[-~]all\s*$') {
        return (Get-DomainResult -Status 'Pass' -Message (Get-Message -Id 'c13.pass' -Value $name, $shown))
    }
    if ($record -match '(?i)\sredirect=\S+') {
        # The answer is in the record of the other domain, which was not read.
        return (Get-DomainResult -Status 'Manual' -Message (Get-Message -Id 'c13.redirect' -Value $name, $shown))
    }
    return (Get-DomainResult -Status 'Warning' -Message (Get-Message -Id 'c13.weak' -Value $name, $shown))
}

function Test-CheckC13 {
    param($Snapshot, $Definition)

    $inputData = Get-DnsCheckInput -Snapshot $Snapshot -Definition $Definition
    if ($null -ne $inputData.Result) {
        return $inputData.Result
    }
    $perDomain = @($inputData.Domains | ForEach-Object { Get-SpfDomainResult $_ })
    $status = Get-WorstStatus -Status @($perDomain | ForEach-Object { $_.Status })
    $evidence = @($perDomain | ForEach-Object { Get-DomainLine -Result $_ })

    $detail = Get-DomainFinding -Domain $inputData.Domains -PerDomain $perDomain -Status $status -Prefix 'c13.finding.'
    return ConvertTo-CheckResult -Definition $Definition -Status $status -Evidence $evidence -Detail $detail -ToConfirm (Get-Message -Id 'c13.confirm')
}

function Get-TagList {
    # The tags of a DKIM or DMARC record, in order. Names keep their case, because
    # the standard makes it count.
    # https://www.rfc-editor.org/rfc/rfc6376.txt, section 3.2
    param([string]$Record)

    foreach ($part in $Record.Split(';')) {
        if ($part.Trim() -eq '') { continue }
        $pair = $part.Split('=', 2)
        $value = ''
        if ($pair.Count -eq 2) { $value = $pair[1].Trim() }
        [pscustomobject]@{ Name = $pair[0].Trim(); Value = $value }
    }
}

function Test-IsUsedDkimKey {
    # True when a receiver uses the key as it stands. One in test mode does not
    # count: mail signed with it is treated as mail that is not signed.
    # https://www.rfc-editor.org/rfc/rfc6376.txt, section 3.6.1
    param([string]$Record)

    $tags = @(Get-TagList -Record $Record)
    $value = @{}
    foreach ($tag in $tags) {
        if ($value.ContainsKey($tag.Name)) { return $false }
        $value[$tag.Name] = $tag.Value
    }
    if ($value.ContainsKey('v') -and ($tags[0].Name -cne 'v' -or $value['v'] -cne 'DKIM1')) { return $false }
    if ($value.ContainsKey('k') -and @('rsa', 'ed25519') -cnotcontains $value['k']) { return $false }
    $list = @{}
    foreach ($name in @('h', 's', 't')) { $list[$name] = @(([string]$value[$name]).Split(':') | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' }) }
    if ($value.ContainsKey('h') -and $list['h'] -notcontains 'sha256') { return $false }
    if ($value.ContainsKey('s') -and $list['s'] -notcontains '*' -and $list['s'] -notcontains 'email') { return $false }
    if ($list['t'] -contains 'y') { return $false }
    return ((([string]$value['p']) -replace '\s', '') -match '^[A-Za-z0-9+/]+={0,2}$')
}

function Get-DkimDomainResult {
    # -ConfigRead says whether the signing configuration of Exchange Online was
    # read. Keys in DNS show that the domain is prepared. Only Exchange Online
    # says whether signing is switched on, so keys alone never give a pass.
    param($Domain, $DkimConfig, [bool]$ConfigRead = $true)

    $domainName = [string]$Domain.domain
    $name = ConvertTo-LtrValue -Text $domainName
    $selectors = @(Get-ItemList $Domain.dkim)
    $published = @()
    $notUsed = @()
    $pointerOnly = @()
    $errors = @()
    foreach ($selector in $selectors) {
        $keys = @(Get-ItemList $selector.records | Where-Object { [string]$_ -match 'p=[A-Za-z0-9+/]{20,}' })
        if ($keys.Count -gt 0) {
            $published += [string]$selector.selector
            # With two keys at one place the standard does not say which one counts.
            if ($keys.Count -gt 1 -or -not (Test-IsUsedDkimKey -Record ([string]$keys[0]))) { $notUsed += [string]$selector.selector }
        }
        elseif (-not [string]::IsNullOrWhiteSpace([string]$selector.error)) {
            $errors += [string]$selector.selector
        }
        elseif (-not [string]::IsNullOrWhiteSpace([string]$selector.cname)) {
            $pointerOnly += [string]$selector.selector
        }
    }

    $config = @(Get-ItemList $DkimConfig | Where-Object { [string]$_.domain -eq $domainName }) | Select-Object -First 1
    if ($null -ne $config -and $config.enabled -eq $false) {
        return (Get-DomainResult -Status 'Fail' -Message (Get-Message -Id 'c14.off' -Value $name, $published.Count))
    }
    $signingOn = ($null -ne $config -and $config.enabled -eq $true)
    if ($notUsed.Count -gt 0) {
        $list = ConvertTo-ListValue -Item @($notUsed | ForEach-Object { ConvertTo-LtrValue -Text $_ }) -Join comma
        return (Get-DomainResult -Status 'Warning' -Message (Get-Message -Id 'c14.notUsed' -Value $name, $list))
    }

    if ($published.Count -ge 2) {
        if ($signingOn) {
            return (Get-DomainResult -Status 'Pass' -Message (Get-Message -Id 'c14.pass' -Value $name))
        }
        if (-not $ConfigRead) {
            return (Get-DomainResult -Status 'Manual' -Message (Get-Message -Id 'c14.manual' -Value $name))
        }
        if ($null -eq $config) {
            return (Get-DomainResult -Status 'Warning' -Message (Get-Message -Id 'c14.noConfig' -Value $name))
        }
        return (Get-DomainResult -Status 'Warning' -Message (Get-Message -Id 'c14.unknown' -Value $name))
    }
    # With one key found and a failed lookup, the other key is not known to be missing.
    if ($published.Count -eq 1 -and $errors.Count -eq 0) {
        $id = 'c14.one'
        if ($signingOn) { $id = 'c14.one.on' }
        return (Get-DomainResult -Status 'Warning' -Message (Get-Message -Id $id -Value $name, (ConvertTo-LtrValue -Text $published[0])))
    }
    if ($errors.Count -gt 0) {
        $list = ConvertTo-ListValue -Item @($errors | ForEach-Object { ConvertTo-LtrValue -Text $_ }) -Join comma
        return (Get-DomainResult -Status 'NotAvailable' -Message (Get-Message -Id 'c14.lookupFailed' -Value $name, $list))
    }
    if ($pointerOnly.Count -gt 0) {
        $list = ConvertTo-ListValue -Item @($pointerOnly | ForEach-Object { ConvertTo-LtrValue -Text $_ }) -Join comma
        return (Get-DomainResult -Status 'Fail' -Message (Get-Message -Id 'c14.pointerOnly' -Value $name, $list))
    }
    return (Get-DomainResult -Status 'Fail' -Message (Get-Message -Id 'c14.none' -Value $name))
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
    $evidence = @($perDomain | ForEach-Object { Get-DomainLine -Result $_ })
    if (-not (Test-SectionOk $dkimSection)) {
        $evidence += Get-Message -Id 'c14.configNotRead' -Value (Get-SectionProblem -Section $dkimSection).Message
    }

    $detail = Get-DomainFinding -Domain $inputData.Domains -PerDomain $perDomain -Status $status -Prefix 'c14.finding.'
    return ConvertTo-CheckResult -Definition $Definition -Status $status -Evidence $evidence -Detail $detail -ToConfirm (Get-Message -Id 'c14.confirm')
}

function Get-ValidDmarcRecord {
    # The records that a receiver takes for DMARC. It ignores a record that does not
    # start with this, in these letters.
    # https://www.rfc-editor.org/rfc/rfc9989.txt, section 4.7
    param($Record)

    return @(Get-ItemList $Record | ForEach-Object { ([string]$_).Trim() } | Where-Object { $_ -cmatch '^v\s*=\s*DMARC1\s*(;|$)' })
}

function Get-DmarcTagTable {
    # The tags of a record by name, whose case counts. Wrong holds the names that a
    # receiver cannot use: a tag that stands twice, which the standard for this form
    # of record does not allow, and a policy that is not a policy.
    param([string]$Record)

    $tags = @{}
    $seen = @()
    $wrong = @()
    foreach ($tag in @(Get-TagList -Record $Record)) {
        if ($seen -ccontains $tag.Name) { $wrong += $tag.Name }
        $seen += $tag.Name
        # Every tag that counts is in small letters. SP is not sp.
        if ($tag.Name -cnotmatch '[A-Z]') { $tags[$tag.Name] = $tag.Value }
    }
    foreach ($tagName in @('sp', 'np')) {
        if ($tags.ContainsKey($tagName) -and @('reject', 'quarantine', 'none') -notcontains $tags[$tagName]) { $wrong += $tagName }
    }
    $percent = 100
    if ($tags.ContainsKey('pct')) {
        $parsedPercent = 0
        if ([int]::TryParse($tags['pct'], [ref]$parsedPercent)) { $percent = $parsedPercent }
    }
    return [pscustomobject]@{ Tags = $tags; Wrong = @($wrong | Select-Object -Unique); Percent = $percent; TestMode = ($tags.ContainsKey('t') -and [string]$tags['t'] -ne 'n') }
}

function Get-DmarcParentResult {
    # What applies to a domain that has no DMARC record of its own. A receiver then
    # goes up through the names above it and uses the record of the main domain:
    # its sp, or its p when there is no sp. Nothing is returned when there is none.
    # https://www.rfc-editor.org/rfc/rfc9989.txt, sections 4.10, 4.10.1 and 4.10.2
    param($Domain, [object[]]$AllDomain)

    $name = ConvertTo-LtrValue -Text ([string]$Domain.domain)
    $labels = @(([string]$Domain.domain).Split('.'))
    $above = @(
        if ($null -ne $Domain.dmarc.parents) {
            foreach ($entry in @(Get-ItemList $Domain.dmarc.parents)) { [pscustomobject]@{ Name = [string]$entry.name; Records = $entry.records; Problem = [string]$entry.error } }
        }
        else {
            # A snapshot from before does not hold them. A name above may still be
            # one of the domains of the tenant.
            for ($index = 1; $index -lt $labels.Count; $index++) {
                $parentName = $labels[$index..($labels.Count - 1)] -join '.'
                foreach ($entry in @($AllDomain | Where-Object { [string]$_.domain -eq $parentName })) { [pscustomobject]@{ Name = $parentName; Records = $entry.dmarc.records; Problem = [string]$entry.dmarc.error } }
            }
        }
    )
    $chosen = $null
    foreach ($entry in $above) {
        if (-not [string]::IsNullOrWhiteSpace($entry.Problem)) {
            return (Get-DomainResult -Status 'NotAvailable' -Message (Get-Message -Id 'c.lookupFailed' -Value $name))
        }
        # More than one record at a name counts as none there.
        $records = @(Get-ValidDmarcRecord -Record $entry.Records)
        if ($records.Count -ne 1) { continue }
        $read = Get-DmarcTagTable -Record $records[0]
        $here = [pscustomobject]@{ Name = $entry.Name; Record = $records[0]; Read = $read }
        # psd=y marks a name under which others register theirs, such as an ending
        # for banks. The main domain is then the one just below it.
        if ([string]$read.Tags['psd'] -eq 'y') {
            if ($null -eq $chosen -or @($chosen.Name.Split('.')).Count -ne (@($entry.Name.Split('.')).Count + 1)) { $chosen = $here }
            break
        }
        $chosen = $here
        if ([string]$read.Tags['psd'] -eq 'n') { break }
    }
    if ($null -eq $chosen) { return $null }

    $parent = ConvertTo-LtrValue -Text $chosen.Name
    $shown = ConvertTo-LtrValue -Text $chosen.Record
    $policy = [string]$chosen.Read.Tags['p']
    if ($chosen.Read.Wrong.Count -gt 0 -or @('reject', 'quarantine', 'none') -notcontains $policy) {
        return (Get-DomainResult -Status 'Fail' -Message (Get-Message -Id 'c15.parentWrong' -Value $name, $parent, $shown))
    }
    if ($chosen.Read.Tags.ContainsKey('sp')) { $policy = [string]$chosen.Read.Tags['sp'] }
    if ($policy -eq 'reject' -and $chosen.Read.Percent -ge 100 -and -not $chosen.Read.TestMode) {
        return (Get-DomainResult -Status 'Pass' -Message (Get-Message -Id 'c15.parentReject' -Value $name, $parent, $shown))
    }
    return (Get-DomainResult -Status 'Warning' -Message (Get-Message -Id 'c15.parentNotYet' -Value $name, $parent, $shown))
}

function Get-DmarcDomainResult {
    param($Domain, [object[]]$AllDomain)

    $name = ConvertTo-LtrValue -Text ([string]$Domain.domain)
    if ($null -eq $Domain.dmarc -or -not [string]::IsNullOrWhiteSpace([string]$Domain.dmarc.error)) {
        return (Get-DomainResult -Status 'NotAvailable' -Message (Get-Message -Id 'c.lookupFailed' -Value $name))
    }
    $all = @(Get-ItemList $Domain.dmarc.records | ForEach-Object { ([string]$_).Trim() })
    $records = @(Get-ValidDmarcRecord -Record $all)
    if ($records.Count -eq 0) {
        $fromParent = Get-DmarcParentResult -Domain $Domain -AllDomain $AllDomain
        if ($null -ne $fromParent) { return $fromParent }
        $close = @($all | Where-Object { $_ -match '^(?i)v\s*=\s*DMARC' -or $_ -match '(?i)(^|;)\s*v\s*=\s*DMARC1' })
        if ($close.Count -gt 0) {
            return (Get-DomainResult -Status 'Fail' -Message (Get-Message -Id 'c15.version' -Value $name, (ConvertTo-LtrValue -Text $close[0])))
        }
        return (Get-DomainResult -Status 'Fail' -Message (Get-Message -Id 'c15.none' -Value $name))
    }
    if ($records.Count -gt 1) {
        return (Get-DomainResult -Status 'Fail' -Message (Get-Message -Id 'c15.many' -Value $name, $records.Count))
    }

    $record = $records[0]
    $shown = ConvertTo-LtrValue -Text $record
    $read = Get-DmarcTagTable -Record $record
    $tags = $read.Tags
    $wrong = $read.Wrong
    $percent = $read.Percent
    $policy = ([string]$tags['p']).ToLowerInvariant()
    $subPolicy = ([string]$tags['sp']).ToLowerInvariant()
    $missingPolicy = ([string]$tags['np']).ToLowerInvariant()
    if (@('reject', 'quarantine', 'none') -contains $policy -and $wrong.Count -gt 0) {
        $list = ConvertTo-ListValue -Item @($wrong | ForEach-Object { ConvertTo-LtrValue -Text $_ }) -Join comma
        return (Get-DomainResult -Status 'Fail' -Message (Get-Message -Id 'c15.wrongTag' -Value $name, $list, $shown))
    }
    # Each sentence has a second form that says no report address is set.
    $reports = $tags.ContainsKey('rua')

    switch ($policy) {
        'reject' {
            if ($percent -lt 100) {
                if ($reports) { return (Get-DomainResult -Status 'Warning' -Message (Get-Message -Id 'c15.rejectPercent' -Value $name, $percent, $shown)) }
                return (Get-DomainResult -Status 'Warning' -Message (Get-Message -Id 'c15.rejectPercent.noReports' -Value $name, $percent, $shown))
            }
            if ($subPolicy -eq 'none' -or $subPolicy -eq 'quarantine') {
                if ($reports) { return (Get-DomainResult -Status 'Warning' -Message (Get-Message -Id 'c15.rejectSub' -Value $name, (ConvertTo-LtrValue -Text $subPolicy), $shown)) }
                return (Get-DomainResult -Status 'Warning' -Message (Get-Message -Id 'c15.rejectSub.noReports' -Value $name, (ConvertTo-LtrValue -Text $subPolicy), $shown))
            }
            # For names under the domain that do not exist, which fake mail likes to use.
            if ($missingPolicy -eq 'none' -or $missingPolicy -eq 'quarantine') {
                if ($reports) { return (Get-DomainResult -Status 'Warning' -Message (Get-Message -Id 'c15.rejectMissing' -Value $name, (ConvertTo-LtrValue -Text $missingPolicy), $shown)) }
                return (Get-DomainResult -Status 'Warning' -Message (Get-Message -Id 'c15.rejectMissing.noReports' -Value $name, (ConvertTo-LtrValue -Text $missingPolicy), $shown))
            }
            # Test mode asks receivers not to act on the policy.
            if ($read.TestMode) {
                if ($reports) { return (Get-DomainResult -Status 'Warning' -Message (Get-Message -Id 'c15.rejectTest' -Value $name, (ConvertTo-LtrValue -Text ([string]$tags['t'])), $shown)) }
                return (Get-DomainResult -Status 'Warning' -Message (Get-Message -Id 'c15.rejectTest.noReports' -Value $name, (ConvertTo-LtrValue -Text ([string]$tags['t'])), $shown))
            }
            if ($reports) { return (Get-DomainResult -Status 'Pass' -Message (Get-Message -Id 'c15.reject' -Value $name, $shown)) }
            return (Get-DomainResult -Status 'Pass' -Message (Get-Message -Id 'c15.reject.noReports' -Value $name, $shown))
        }
        'quarantine' {
            if ($reports) { return (Get-DomainResult -Status 'Warning' -Message (Get-Message -Id 'c15.quarantine' -Value $name, $shown)) }
            return (Get-DomainResult -Status 'Warning' -Message (Get-Message -Id 'c15.quarantine.noReports' -Value $name, $shown))
        }
        'none' {
            if ($reports) { return (Get-DomainResult -Status 'Warning' -Message (Get-Message -Id 'c15.first' -Value $name, $shown)) }
            return (Get-DomainResult -Status 'Warning' -Message (Get-Message -Id 'c15.first.noReports' -Value $name, $shown))
        }
        default {
            return (Get-DomainResult -Status 'Fail' -Message (Get-Message -Id 'c15.noPolicy' -Value $name, $shown))
        }
    }
}

function Test-CheckC15 {
    param($Snapshot, $Definition)

    $inputData = Get-DnsCheckInput -Snapshot $Snapshot -Definition $Definition
    if ($null -ne $inputData.Result) {
        return $inputData.Result
    }
    $perDomain = @($inputData.Domains | ForEach-Object { Get-DmarcDomainResult -Domain $_ -AllDomain $inputData.Domains })
    $status = Get-WorstStatus -Status @($perDomain | ForEach-Object { $_.Status })
    $evidence = @($perDomain | ForEach-Object { Get-DomainLine -Result $_ })

    $detail = Get-DomainFinding -Domain $inputData.Domains -PerDomain $perDomain -Status $status -Prefix 'c15.finding.'
    # "Publish a record" is right only for a domain that has none. Receivers
    # ignore DMARC when a domain has two records.
    $nextStep = $null
    $failed = @($perDomain | Where-Object { $_.Status -eq 'Fail' } | ForEach-Object { if (@('c15.version', 'c15.parentWrong') -contains [string]$_.Message.Id) { 'c15.wrongTag' } else { [string]$_.Message.Id } } | Select-Object -Unique)
    if ($failed.Count -gt 1) { $nextStep = Get-Message -Id 'c15.next.mixed' }
    elseif ($failed -contains 'c15.many') { $nextStep = Get-Message -Id 'c15.next.many' }
    elseif ($failed -contains 'c15.noPolicy') { $nextStep = Get-Message -Id 'c15.next.noPolicy' }
    elseif ($failed -contains 'c15.wrongTag') { $nextStep = Get-Message -Id 'c15.next.wrongTag' }
    return ConvertTo-CheckResult -Definition $Definition -Status $status -Evidence $evidence -Detail $detail -ToConfirm (Get-Message -Id 'c15.confirm') -OtherNextStep $nextStep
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
    # A recipient of this tenant, as a value for a message: "Name (address)".
    # -Kind adds what it is, as in "Name (mail contact, address)". It is one of
    # contact, user, guest, group and m365Group, the ends of the 'mail.kind.'
    # entries. -Unresolved says that the address could not be worked out, in
    # place of an address.
    param($Mailbox, [string]$Address = '', [string]$Kind = '', [switch]$Unresolved)

    $shown = ([string]$Address).Trim()
    if ($shown -eq '' -and -not $Unresolved) { $shown = ([string]$Mailbox.primarySmtpAddress).Trim() }
    $name = ([string]$Mailbox.displayName).Trim()
    if ($name -eq '') { $name = ([string]$Mailbox.name).Trim() }
    $kindMessage = $null
    if ($Kind -ne '') { $kindMessage = Get-Message -Id "mail.kind.$Kind" }
    $shownValue = ConvertTo-LtrValue -Text $shown
    $nameValue = ConvertTo-NameValue -Text $name

    if ($Unresolved) {
        if ($name -eq '') {
            if ($null -eq $kindMessage) { return (Get-Message -Id 'mail.unresolved') }
            return (Get-Message -Id 'mail.label.unresolvedKind' -Value $kindMessage)
        }
        if ($null -eq $kindMessage) { return (Get-Message -Id 'mail.label.nameUnresolved' -Value $nameValue) }
        return (Get-Message -Id 'mail.label.nameKindUnresolved' -Value $nameValue, $kindMessage)
    }
    if ($name -eq '' -or $name -eq $shown) {
        if ($null -eq $kindMessage) { return $shownValue }
        return (Get-Message -Id 'mail.label.addressKind' -Value $shownValue, $kindMessage)
    }
    if ($shown -eq '') {
        if ($null -eq $kindMessage) { return $nameValue }
        return (Get-Message -Id 'mail.label.nameKind' -Value $nameValue, $kindMessage)
    }
    if ($null -eq $kindMessage) { return (Get-Message -Id 'mail.label.nameAddress' -Value $nameValue, $shownValue) }
    return (Get-Message -Id 'mail.label.nameKindAddress' -Value $nameValue, $kindMessage, $shownValue)
}

function Get-TargetPlace {
    # One forwarding target as the checks use it: where it leads, the value that
    # names it in a message, and the same in words.
    param([string]$Place, $Value, [bool]$Group = $false)

    return [pscustomobject]@{ Place = $Place; Value = $Value; Text = (ConvertTo-ValueText -Value $Value); Group = $Group }
}

function Get-RecipientPlace {
    # Places an entry of the lookup. A mailbox is inside. A mail contact, a mail
    # user or a guest is placed by the address its mail is sent on to. A group is
    # inside, and is marked as a group, because its members are not read.
    param($Entry, [string[]]$InternalDomain)

    $item = $Entry.Item
    if ($Entry.Kind -eq 'Mailbox') {
        return (Get-TargetPlace -Place 'Inside' -Value (Get-MailboxLabel $item))
    }
    $type = ([string]$item.recipientType).Trim().ToLowerInvariant()
    $details = ([string]$item.recipientTypeDetails).Trim().ToLowerInvariant()
    if ($type -eq 'mailcontact' -or $type -eq 'mailuser') {
        $kind = 'contact'
        if ($type -eq 'mailuser') { $kind = 'user' }
        if ($details -eq 'guestmailuser') { $kind = 'guest' }
        $address = ([string]$item.externalEmailAddress).Trim() -replace '^(?i)smtp:', ''
        if ($address -eq '') { $address = ([string]$item.primarySmtpAddress).Trim() }
        if ($address -notmatch '^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$') {
            return (Get-TargetPlace -Place 'Unplaced' -Value (Get-MailboxLabel $item -Kind $kind -Unresolved))
        }
        $place = 'Outside'
        if ($InternalDomain -contains (Get-DomainFromAddress $address)) { $place = 'Inside' }
        return (Get-TargetPlace -Place $place -Value (Get-MailboxLabel $item -Address $address -Kind $kind))
    }
    if ($type -match 'group$' -or $details -eq 'groupmailbox' -or $details -eq 'roomlist') {
        $kind = 'group'
        if ($details -eq 'groupmailbox') { $kind = 'm365Group' }
        return (Get-TargetPlace -Place 'Inside' -Value (Get-MailboxLabel $item -Kind $kind) -Group $true)
    }
    # A kind of recipient that the tool does not know how to place.
    return (Get-TargetPlace -Place 'Unplaced' -Value (Get-MailboxLabel $item -Unresolved))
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
                $shown = ConvertTo-LtrValue -Text $address
                if ($label -ne '' -and $addresses.Count -eq 1) { $shown = Get-Message -Id 'mail.label.nameAddress' -Value (ConvertTo-NameValue -Text $label), (ConvertTo-LtrValue -Text $address) }
                $place = 'Outside'
                if ($InternalDomain -contains (Get-DomainFromAddress $address)) { $place = 'Inside' }
                Get-TargetPlace -Place $place -Value $shown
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
        return (Get-TargetPlace -Place 'Unplaced' -Value (Get-Message -Id 'mail.label.nameUnresolved' -Value (ConvertTo-NameValue -Text $label)))
    }
    if ($isOldAddress -or $kind -ne '' -or $value -eq '') {
        return (Get-TargetPlace -Place 'Unplaced' -Value (Get-Message -Id 'mail.unnamed'))
    }
    if ($value -match '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$') {
        return (Get-TargetPlace -Place 'Unplaced' -Value (Get-Message -Id 'mail.unnamed.id' -Value (ConvertTo-LtrValue -Text (Get-ShortId $value))))
    }
    return (Get-TargetPlace -Place 'Unplaced' -Value (Get-Message -Id 'mail.label.nameUnresolved' -Value (ConvertTo-NameValue -Text $value)))
}

function Get-ForwardTargetList {
    # Sorts forwarding targets into three lists of values for a message: outside
    # the business, inside it, and those the tool could not place.
    param([string[]]$Target, [hashtable]$Lookup, [string[]]$InternalDomain)

    $external = @()
    $internal = @()
    $unplaced = @()
    $groups = 0
    foreach ($item in @(Get-ItemList $Target)) {
        foreach ($found in @(Get-ForwardTarget -Text ([string]$item) -Lookup $Lookup -InternalDomain $InternalDomain)) {
            if ($found.Group -eq $true) { $groups++ }
            switch ($found.Place) {
                'Inside' { $internal += , $found.Value }
                'Outside' { $external += , $found.Value }
                default { $unplaced += , $found.Value }
            }
        }
    }
    return [pscustomobject]@{ External = @($external); Internal = @($internal); Unplaced = @($unplaced); Groups = $groups }
}

function Get-AutoForwardingMessage {
    # One sentence about the forwarding mode of an outbound spam policy. The three
    # modes are worded after Microsoft's description of AutoForwardingMode. The
    # tool promises nothing about what Microsoft does.
    param([string]$Name, [string]$Mode)

    $shown = ConvertTo-NameValue -Text $Name
    switch (([string]$Mode).Trim().ToLowerInvariant()) {
        'automatic' { return (Get-Message -Id 'c16.auto.automatic' -Value $shown) }
        'on' { return (Get-Message -Id 'c16.auto.on' -Value $shown) }
        'off' { return (Get-Message -Id 'c16.auto.off' -Value $shown) }
        '' { return (Get-Message -Id 'c16.auto.notReported' -Value $shown) }
    }
    return (Get-Message -Id 'c16.auto.unknown' -Value $shown, (ConvertTo-LtrValue -Text $Mode))
}

function Test-CheckC16 {
    param($Snapshot, $Definition)

    $mailboxSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'exoMailboxes'
    if (-not (Test-SectionOk $mailboxSection)) {
        return Get-NotAvailableResult -Definition $Definition -Section $mailboxSection -WhatId 'notAvailable.mailboxes'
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

    $externalLines = @()
    $internalLines = @()
    $unplacedLines = @()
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

    # Mailboxes that came back without a forwarding field. That is not "no
    # forwarding". A snapshot from before does not say, and counts as read.
    $notSaid = @($mailboxes | Where-Object { $_.forwardingRead -eq $false }).Count

    foreach ($mailbox in $mailboxes) {
        $targets = @()
        if (-not [string]::IsNullOrWhiteSpace([string]$mailbox.forwardingSmtpAddress)) { $targets += [string]$mailbox.forwardingSmtpAddress }
        if (-not [string]::IsNullOrWhiteSpace([string]$mailbox.forwardingAddress)) { $targets += [string]$mailbox.forwardingAddress }
        if ($targets.Count -eq 0) { continue }
        $split = Get-ForwardTargetList -Target $targets -Lookup $lookup -InternalDomain $internalDomains
        $groupTargets += [int]$split.Groups
        $from = ConvertTo-LtrValue -Text ([string]$mailbox.primarySmtpAddress)
        if ($split.External.Count -gt 0) { $externalLines += Get-Message -Id 'c16.mailbox' -Value $from, (ConvertTo-ListValue -Item $split.External -Join comma) }
        if ($split.Unplaced.Count -gt 0) { $unplacedLines += Get-Message -Id 'c16.mailbox' -Value $from, (ConvertTo-ListValue -Item $split.Unplaced -Join comma) }
        if ($split.Internal.Count -gt 0) { $internalLines += Get-Message -Id 'c16.mailbox' -Value $from, (ConvertTo-ListValue -Item $split.Internal -Join comma) }
    }

    $ruleSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'exoInboxRules'
    $rulesRead = Test-SectionOk $ruleSection
    $ruleFailures = 0
    if ($rulesRead) {
        $ruleFailures = @(Get-ItemList $ruleSection.data.failedMailboxes).Count
        foreach ($rule in @(Get-ItemList $ruleSection.data.rules)) {
            $targets = @(Get-ItemList $rule.forwardTo) + @(Get-ItemList $rule.forwardAsAttachmentTo) + @(Get-ItemList $rule.redirectTo)
            if ($targets.Count -eq 0) { continue }
            $id = 'c16.inboxRule'
            if ($rule.enabled -eq $false) { $id = 'c16.inboxRule.disabled' }
            $split = Get-ForwardTargetList -Target $targets -Lookup $lookup -InternalDomain $internalDomains
            $groupTargets += [int]$split.Groups
            $ruleName = ConvertTo-NameValue -Text ([string]$rule.name)
            $on = ConvertTo-LtrValue -Text ([string]$rule.mailbox)
            if ($split.External.Count -gt 0) { $externalLines += Get-Message -Id $id -Value $ruleName, $on, (ConvertTo-ListValue -Item $split.External -Join comma) }
            if ($split.Unplaced.Count -gt 0) { $unplacedLines += Get-Message -Id $id -Value $ruleName, $on, (ConvertTo-ListValue -Item $split.Unplaced -Join comma) }
            if ($split.Internal.Count -gt 0) { $internalLines += Get-Message -Id $id -Value $ruleName, $on, (ConvertTo-ListValue -Item $split.Internal -Join comma) }
        }
    }

    $transportSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'exoTransportRules'
    $transportRead = Test-SectionOk $transportSection
    $transportWhole = $transportRead
    if ($transportRead) {
        foreach ($rule in @(Get-ItemList $transportSection.data)) {
            if ($rule.targetsRead -eq $false) { $transportWhole = $false }
            # The state is Microsoft's own word for it, as Exchange Online gives it.
            $state = ConvertTo-LtrValue -Text ([string]$rule.state).Trim()
            $id = 'c16.transport.state'
            if (([string]$rule.state).Trim() -eq '') { $id = 'c16.transport' }
            $split = Get-ForwardTargetList -Target @(Get-ItemList $rule.targets) -Lookup $lookup -InternalDomain $internalDomains
            $groupTargets += [int]$split.Groups
            $ruleName = ConvertTo-NameValue -Text ([string]$rule.name)
            if ($split.External.Count -gt 0) { $externalLines += Get-Message -Id $id -Value $ruleName, (ConvertTo-ListValue -Item $split.External -Join comma), $state }
            if ($split.Unplaced.Count -gt 0) { $unplacedLines += Get-Message -Id $id -Value $ruleName, (ConvertTo-ListValue -Item $split.Unplaced -Join comma), $state }
            if ($split.Internal.Count -gt 0) { $internalLines += Get-Message -Id $id -Value $ruleName, (ConvertTo-ListValue -Item $split.Internal -Join comma), $state }
        }
    }

    $evidence = @()
    $evidence += Get-Message -Id 'c16.read' -Value $mailboxes.Count
    $evidence += Get-Message -Id 'c16.external' -Value $externalLines.Count
    $evidence += $externalLines
    $evidence += Get-Message -Id 'c16.unplaced' -Value $unplacedLines.Count
    $evidence += $unplacedLines
    if ($unplacedLines.Count -gt 0) {
        if ($recipientsRead) {
            $evidence += Get-Message -Id 'c16.placed.recipientsRead'
        }
        else {
            $evidence += Get-Message -Id 'c16.placed.recipientsNotRead'
        }
        if (@($mailboxes | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_.name) }).Count -eq 0) {
            $evidence += Get-Message -Id 'c16.noNames'
        }
    }
    $evidence += Get-Message -Id 'c16.internal' -Value $internalLines.Count
    $evidence += $internalLines
    if ($groupTargets -gt 0) {
        $evidence += Get-Message -Id 'c16.groupNote'
    }
    if (-not $recipientsRead -and [string]$recipientSection.code -ne 'NotInSnapshot') {
        $evidence += Get-Message -Id 'c16.recipientsNotRead' -Value (Get-SectionProblem -Section $recipientSection).Message
    }
    elseif ($recipientsRead -and $recipientSection.data.microsoft365GroupsRead -eq $false) {
        $evidence += Get-Message -Id 'c16.groupsNotRead'
    }
    if (-not $rulesRead) {
        $evidence += Get-Message -Id 'c16.rulesNotRead' -Value (Get-SectionProblem -Section $ruleSection).Message
    }
    elseif ($ruleFailures -gt 0) {
        $evidence += Get-Message -Id 'c16.ruleFailures' -Value $ruleFailures -Count $ruleFailures
    }
    if (-not $transportRead) {
        $evidence += Get-Message -Id 'c16.transportNotRead' -Value (Get-SectionProblem -Section $transportSection).Message
    }
    $outboundSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'exoOutboundSpam'
    if (Test-SectionOk $outboundSection) {
        foreach ($policy in @(Get-ItemList $outboundSection.data)) {
            $evidence += Get-AutoForwardingMessage -Name ([string]$policy.name) -Mode ([string]$policy.autoForwardingMode)
        }
    }

    $closing = Get-Message -Id 'c16.closing'
    if ($externalLines.Count -gt 0) {
        $detail = Get-Message -Id 'c16.warning.external'
        if ($unplacedLines.Count -gt 0) { $detail = Get-Message -Id 'c16.warning.externalUnplaced' }
        return ConvertTo-CheckResult -Definition $Definition -Status 'Warning' -Evidence $evidence -Detail $detail -ToConfirm $closing
    }
    if ($unplacedLines.Count -gt 0) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'Warning' -Evidence $evidence -Detail (Get-Message -Id 'c16.warning.unplaced') -ToConfirm $closing
    }
    if ($internalLines.Count -gt 0) {
        $detail = Get-Message -Id 'c16.manual.internal'
        if ($groupTargets -gt 0) { $detail = Get-Message -Id 'c16.manual.internalGroup' }
        return ConvertTo-CheckResult -Definition $Definition -Status 'Manual' -Evidence $evidence -Detail $detail -ToConfirm $closing
    }
    if (-not $rulesRead -or $ruleFailures -gt 0) {
        $detail = Get-Message -Id 'c16.notComplete.rules'
        if (-not $transportWhole) { $detail = Get-Message -Id 'c16.notComplete.rulesTransport' }
        return ConvertTo-CheckResult -Definition $Definition -Status 'NotAvailable' -Evidence $evidence -Detail $detail -ToConfirm $closing
    }
    if (-not $transportWhole) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'NotAvailable' -Evidence $evidence -Detail (Get-Message -Id 'c16.notComplete.transport') -ToConfirm $closing
    }
    if ($notSaid -gt 0) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'NotAvailable' -Evidence $evidence -Detail (Get-Message -Id 'c16.notComplete.notSaid' -Value $notSaid) -ToConfirm $closing
    }
    if (@($mailboxes | Where-Object { (Get-SystemMailboxKind $_) -eq '' }).Count -eq 0) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'NotAvailable' -Evidence $evidence -Detail (Get-Message -Id 'c.noMailbox') -ToConfirm $closing
    }
    # Nothing was found, but hidden inbox rules were not read, so this is never a pass.
    return ConvertTo-CheckResult -Definition $Definition -Status 'Manual' -Evidence $evidence -Detail (Get-Message -Id 'c16.manual.none') -ToConfirm $closing
}

function Get-SystemMailboxKind {
    # Names the kind of a mailbox that Microsoft 365 makes for itself, or returns
    # nothing for a mailbox of the business. The name is the end of an entry of
    # the table of strings under 'c17.kind.'. It goes by the type that Exchange
    # Online reports. The fixed start of the address of such a mailbox is used
    # only when the type does not say that the mailbox is a person's or a shared
    # one: anyone who can make a mailbox can give it such an address.
    param($Mailbox)

    $type = ([string]$Mailbox.recipientTypeDetails).Trim().ToLowerInvariant()
    $address = ([string]$Mailbox.primarySmtpAddress).Trim().ToLowerInvariant()
    if ($type -eq 'usermailbox' -or $type -eq 'sharedmailbox') { return '' }
    if ($type -eq 'discoverymailbox' -or $address.StartsWith('discoverysearchmailbox{')) { return 'discovery' }
    if ($type -eq 'arbitrationmailbox' -or $address.StartsWith('systemmailbox{')) { return 'system' }
    if ($type -eq 'auditlogmailbox' -or $type -eq 'auxauditlogmailbox') { return 'auditLog' }
    if ($type -eq 'monitoringmailbox' -or $address.StartsWith('healthmailbox')) { return 'monitoring' }
    if ($type -eq 'supervisoryreviewpolicymailbox') { return 'supervision' }
    if ($address.StartsWith('federatedemail.') -or $address.StartsWith('migration.8f3e7716-2011-43e4-96b1-aba62d229136')) { return 'system' }
    return ''
}

function Test-CheckC17 {
    param($Snapshot, $Definition)

    $licence = Get-Message -Id 'c17.licence'
    $orgSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'exoOrganizationConfig'
    if (-not (Test-SectionOk $orgSection)) {
        return Get-NotAvailableResult -Definition $Definition -Section $orgSection -WhatId 'notAvailable.organisationConfig' -Licence $licence
    }

    # A configuration that does not say whether auditing is off was not read.
    # It must not be taken as "auditing is on".
    if ($null -eq $orgSection.data -or -not ($orgSection.data.auditDisabled -is [bool])) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'NotAvailable' -Licence $licence -Detail (Get-Message -Id 'c17.notSaid')
    }

    $evidence = @()
    $auditDisabled = ($orgSection.data.auditDisabled -eq $true)
    if ($auditDisabled) {
        $evidence += Get-Message -Id 'c17.orgOff'
    }
    else {
        $evidence += Get-Message -Id 'c17.orgOn'
    }

    $notAudited = @()
    $notSaid = @()
    $own = @()
    $systemNotAudited = @()
    $mailboxSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'exoMailboxes'
    if (Test-SectionOk $mailboxSection) {
        $mailboxes = @(Get-ItemList $mailboxSection.data)
        $system = @($mailboxes | Where-Object { (Get-SystemMailboxKind $_) -ne '' })
        $own = @($mailboxes | Where-Object { (Get-SystemMailboxKind $_) -eq '' })
        $notAudited = @($own | Where-Object { $_.auditEnabled -eq $false })
        $notSaid = @($own | Where-Object { $_.auditEnabled -isnot [bool] })
        $systemNotAudited = @($system | Where-Object { $_.auditEnabled -eq $false })
        $evidence += Get-Message -Id 'c17.read' -Value $mailboxes.Count, $own.Count, $system.Count
        $evidence += Get-Message -Id 'c17.off' -Value $notAudited.Count, $own.Count
        foreach ($item in $notAudited) { $evidence += Get-Message -Id 'text.value' -Value (ConvertTo-LtrValue -Text ([string]$item.primarySmtpAddress)) }
        if ($notAudited.Count -gt 0 -and -not $auditDisabled) {
            $evidence += Get-Message -Id 'c17.override'
        }
        if ($system.Count -gt 0) {
            $evidence += Get-Message -Id 'c17.systemOff' -Value $systemNotAudited.Count, $system.Count
            foreach ($item in $systemNotAudited) {
                $evidence += Get-Message -Id 'c17.systemItem' -Value (ConvertTo-LtrValue -Text ([string]$item.primarySmtpAddress)), (Get-Message -Id "c17.kind.$(Get-SystemMailboxKind $item)")
            }
        }
    }
    else {
        $evidence += Get-Message -Id 'c17.mailboxesNotRead' -Value (Get-SectionProblem -Section $mailboxSection).Message
    }

    $bypass = @()
    $bypassSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'exoAuditBypass'
    $bypassRead = Test-SectionOk $bypassSection
    if ($bypassRead) {
        $bypass = @(Get-ItemList $bypassSection.data)
        $evidence += Get-Message -Id 'c17.bypass' -Value $bypass.Count
        foreach ($item in $bypass) { $evidence += Get-Message -Id 'text.value' -Value (ConvertTo-LtrValue -Text ([string]$item)) }
    }
    else {
        $evidence += Get-Message -Id 'c17.bypassNotRead' -Value (Get-SectionProblem -Section $bypassSection).Message
    }

    if ($auditDisabled) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'Fail' -Evidence $evidence -Licence $licence -Detail (Get-Message -Id 'c17.fail')
    }
    if ($notAudited.Count -gt 0 -or $bypass.Count -gt 0) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'Warning' -Evidence $evidence -Licence $licence -Detail (Get-Message -Id 'c17.warning')
    }
    if (-not (Test-SectionOk $mailboxSection)) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'NotAvailable' -Evidence $evidence -Licence $licence -Detail (Get-Message -Id 'c17.notComplete.mailboxes')
    }
    if (-not $bypassRead) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'NotAvailable' -Evidence $evidence -Licence $licence -Detail (Get-Message -Id 'c17.notComplete.bypass')
    }
    if ($own.Count -eq 0) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'NotAvailable' -Evidence $evidence -Licence $licence -Detail (Get-Message -Id 'c.noMailbox')
    }
    # Rooms and equipment only: nothing that Microsoft records was looked at.
    # https://learn.microsoft.com/en-us/purview/audit-mailboxes
    if (@($own | Where-Object { @('RoomMailbox', 'EquipmentMailbox') -notcontains [string]$_.recipientTypeDetails }).Count -eq 0) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'NotAvailable' -Evidence $evidence -Licence $licence -Detail (Get-Message -Id 'c17.notComplete.roomsOnly')
    }
    if ($notSaid.Count -gt 0) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'NotAvailable' -Evidence $evidence -Licence $licence -Detail (Get-Message -Id 'c17.notComplete.notSaid' -Value $notSaid.Count)
    }
    return ConvertTo-CheckResult -Definition $Definition -Status 'Pass' -Evidence $evidence -Licence $licence -Detail (Get-Message -Id 'c17.pass') -ToConfirm (Get-Message -Id 'c17.pass.confirm')
}

function Get-SwitchName {
    # The end of an entry for a setting that is on, off or not set.
    param($Value)

    if ($Value -eq $true) { return 'on' }
    if ($Value -eq $false) { return 'off' }
    return 'notSet'
}

function Get-AntiPhishPolicyMessage {
    # One anti-phishing policy as a message. Each setting is an entry of its own,
    # and the settings are joined as a list. A value that was not reported is
    # left out. The policy's own "enabled" field is not shown as on or off:
    # Microsoft documents it as reserved for its own use. Whether a custom policy
    # is applied is kept in its rule, which the tool does not read, and Microsoft
    # documents that the default policy cannot be switched off.
    param($Policy)

    $parts = @()
    if ($null -ne $Policy.enableSpoofIntelligence) { $parts += Get-Message -Id "c18.part.spoof.$(Get-SwitchName $Policy.enableSpoofIntelligence)" }
    if ($null -ne $Policy.enableMailboxIntelligence) { $parts += Get-Message -Id "c18.part.mailbox.$(Get-SwitchName $Policy.enableMailboxIntelligence)" }
    $level = ([string]$Policy.phishThresholdLevel).Trim()
    if (@('1', '2', '3', '4') -contains $level) {
        $parts += Get-Message -Id "c18.part.threshold.$level"
    }
    elseif ($level -ne '') {
        $parts += Get-Message -Id 'c18.part.threshold.other' -Value (ConvertTo-LtrValue -Text $level)
    }
    $name = ConvertTo-NameValue -Text ([string]$Policy.name)
    $isDefault = ($Policy.isDefault -eq $true)
    if ($parts.Count -gt 0) {
        $id = 'c18.policy.parts'
        if ($isDefault) { $id = 'c18.policy.default.parts' }
        $message = Get-Message -Id $id -Value $name, (ConvertTo-ListValue -Item $parts -Join comma)
    }
    else {
        $id = 'c18.policy'
        if ($isDefault) { $id = 'c18.policy.default' }
        $message = Get-Message -Id $id -Value $name
    }
    if ($Policy.enabled -eq $false) {
        if ($isDefault) { return (Get-JoinedMessage -Message @($message, (Get-Message -Id 'c18.enabledOff.default'))) }
        return (Get-JoinedMessage -Message @($message, (Get-Message -Id 'c18.enabledOff.custom')))
    }
    return $message
}

function Test-CheckC18 {
    param($Snapshot, $Definition)

    $licence = Get-Message -Id 'c18.licence'
    $phishSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'exoAntiPhish'
    $linkSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'exoSafeLinks'
    if (-not (Test-SectionOk $phishSection) -and -not (Test-SectionOk $linkSection)) {
        return Get-NotAvailableResult -Definition $Definition -Section $phishSection -WhatId 'notAvailable.antiPhish' -Licence $licence
    }

    $evidence = @()
    $weak = @()
    # How many of the two settings that the tool tests came back with an answer.
    $tested = 0

    if (Test-SectionOk $phishSection) {
        $policies = @(Get-ItemList $phishSection.data)
        $evidence += Get-Message -Id 'c18.count' -Value $policies.Count
        foreach ($policy in $policies) {
            $evidence += Get-AntiPhishPolicyMessage -Policy $policy
        }
        if ($policies.Count -gt 0) {
            $evidence += Get-Message -Id 'c18.defenderNote'
        }
        $default = @($policies | Where-Object { $_.isDefault -eq $true }) | Select-Object -First 1
        if ($default.enableSpoofIntelligence -is [bool]) { $tested++ }
        if ($null -ne $default -and $default.enableSpoofIntelligence -eq $false) {
            $weak += Get-Message -Id 'c18.weak.spoof'
        }
    }
    else {
        $evidence += Get-Message -Id 'c18.phishNotRead' -Value (Get-SectionProblem -Section $phishSection).Message
    }

    if (Test-SectionOk $linkSection) {
        if ($linkSection.data.available -eq $true) {
            $linkPolicies = @(Get-ItemList $linkSection.data.policies)
            $evidence += Get-Message -Id 'c18.links' -Value $linkPolicies.Count
            foreach ($policy in $linkPolicies) {
                $through = 'notReported'
                if ($policy.allowClickThrough -eq $true) { $through = 'yes' }
                elseif ($policy.allowClickThrough -eq $false) { $through = 'no' }
                $parts = @(
                    Get-Message -Id "c18.link.email.$(Get-SwitchName $policy.enableSafeLinksForEmail)"
                    Get-Message -Id "c18.link.teams.$(Get-SwitchName $policy.enableSafeLinksForTeams)"
                    Get-Message -Id "c18.link.office.$(Get-SwitchName $policy.enableSafeLinksForOffice)"
                    Get-Message -Id "c18.link.through.$through"
                )
                $evidence += Get-Message -Id 'c18.link' -Value (ConvertTo-NameValue -Text ([string]$policy.name)), (ConvertTo-ListValue -Item $parts -Join comma)
            }
            $forEmail = @($linkPolicies | Where-Object { $_.enableSafeLinksForEmail -eq $true })
            $emailNotSaid = @($linkPolicies | Where-Object { $_.enableSafeLinksForEmail -isnot [bool] })
            if ($forEmail.Count -gt 0 -or $emailNotSaid.Count -eq 0) { $tested++ }
            if ($forEmail.Count -eq 0 -and $emailNotSaid.Count -eq 0) {
                $weak += Get-Message -Id 'c18.weak.links'
            }
        }
        else {
            $evidence += Get-Message -Id 'c18.linksNotAvailable'
        }
    }
    else {
        $evidence += Get-Message -Id 'c18.linksNotRead' -Value (Get-SectionProblem -Section $linkSection).Message
    }

    if ($weak.Count -gt 0) {
        $evidence += $weak
        # Lead with what was found. Each message is a whole sentence.
        return ConvertTo-CheckResult -Definition $Definition -Status 'Warning' -Evidence $evidence -Licence $licence -Detail $weak -ToConfirm (Get-Message -Id 'c18.closing')
    }
    return ConvertTo-CheckResult -Definition $Definition -Status 'Manual' -Evidence $evidence -Licence $licence -Detail (Get-Message -Id $(if ($tested -eq 2) { 'c18.manual.detail' } elseif ($tested -eq 1) { 'c18.manual.one' } else { 'c18.manual.neither' })) -ToConfirm (Get-Message -Id 'c18.manual.confirm')
}
