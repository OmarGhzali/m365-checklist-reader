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
    if ($record -match '(?i)\s[-~]all\s*$') {
        return [pscustomobject]@{ Status = 'Pass'; Text = "${name}: $record" }
    }
    if ($record -match '(?i)\sredirect=\S+') {
        return [pscustomobject]@{ Status = 'Pass'; Text = "${name}: the record redirects to another domain, which the tool does not follow. Record: $record" }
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

    $detail = 'The tool checks that each domain has one SPF record that ends in -all or ~all.'
    $confirm = 'The tool cannot tell whether the record lists every service the business uses to send email. SPF alone does not protect the sender address that people see.'
    return ConvertTo-CheckResult -Definition $Definition -Status $status -Evidence $evidence -Detail $detail -ToConfirm $confirm
}

function Get-DkimDomainResult {
    param($Domain, $DkimConfig)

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
    if ($null -ne $config -and $config.enabled -eq $true) {
        $signing = ' Signing is switched on in Exchange Online.'
    }

    if ($published.Count -ge 2) {
        return [pscustomobject]@{ Status = 'Pass'; Text = "${name}: selector1 and selector2 each publish a key.$signing" }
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
    $perDomain = @($inputData.Domains | ForEach-Object { Get-DkimDomainResult -Domain $_ -DkimConfig $dkimConfig })
    $status = Get-WorstStatus -Status @($perDomain | ForEach-Object { $_.Status })
    $evidence = @($perDomain | ForEach-Object { "[$($_.Status)] $($_.Text)" })
    if (-not (Test-SectionOk $dkimSection)) {
        $evidence += "The Exchange Online DKIM signing configuration was not read, so only DNS was checked. $(Get-SectionReasonText $dkimSection)"
    }

    $detail = 'The tool looks only for the two Microsoft 365 selectors, selector1 and selector2.'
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

    $detail = 'The check passes only when the policy is reject for all mail. A policy of none or quarantine is a step on the way, so it is reported as a warning.'
    $confirm = 'Fix genuine senders before asking receivers to reject. DMARC does not stop lookalike domains, and each receiver decides how to act on it.'
    return ConvertTo-CheckResult -Definition $Definition -Status $status -Evidence $evidence -Detail $detail -ToConfirm $confirm
}

function Get-ForwardTargetText {
    # Splits forwarding targets into external addresses and everything else.
    param([string[]]$Target, [string[]]$InternalDomain)

    $external = @()
    $internal = @()
    foreach ($item in @(Get-ItemList $Target)) {
        $text = ([string]$item) -replace '^(?i)smtp:', ''
        $addresses = @([regex]::Matches($text, '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}') | ForEach-Object { $_.Value })
        if ($addresses.Count -eq 0) {
            $internal += $text
            continue
        }
        foreach ($address in $addresses) {
            if ($InternalDomain -contains (Get-DomainFromAddress $address)) { $internal += $address } else { $external += $address }
        }
    }
    return [pscustomobject]@{ External = @($external); Internal = @($internal) }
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
    $mailboxes = @(Get-ItemList $mailboxSection.data)

    foreach ($mailbox in $mailboxes) {
        $targets = @()
        if (-not [string]::IsNullOrWhiteSpace([string]$mailbox.forwardingSmtpAddress)) { $targets += [string]$mailbox.forwardingSmtpAddress }
        if (-not [string]::IsNullOrWhiteSpace([string]$mailbox.forwardingAddress)) { $targets += [string]$mailbox.forwardingAddress }
        if ($targets.Count -eq 0) { continue }
        $split = Get-ForwardTargetText -Target $targets -InternalDomain $internalDomains
        if ($split.External.Count -gt 0) { $externalLines.Add("Mailbox $($mailbox.primarySmtpAddress) forwards all mail to $($split.External -join ', ').") }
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
            $split = Get-ForwardTargetText -Target $targets -InternalDomain $internalDomains
            if ($split.External.Count -gt 0) { $externalLines.Add("Inbox rule '$($rule.name)' on $($rule.mailbox) sends mail to $($split.External -join ', ')$state.") }
            if ($split.Internal.Count -gt 0) { $internalLines.Add("Inbox rule '$($rule.name)' on $($rule.mailbox) sends mail to $($split.Internal -join ', ')$state.") }
        }
    }

    $transportSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'exoTransportRules'
    if (Test-SectionOk $transportSection) {
        foreach ($rule in @(Get-ItemList $transportSection.data)) {
            $split = Get-ForwardTargetText -Target @(Get-ItemList $rule.targets) -InternalDomain $internalDomains
            if ($split.External.Count -gt 0) { $externalLines.Add("Transport rule '$($rule.name)' ($($rule.state)) sends mail to $($split.External -join ', ').") }
            if ($split.Internal.Count -gt 0) { $internalLines.Add("Transport rule '$($rule.name)' ($($rule.state)) sends mail to $($split.Internal -join ', ').") }
        }
    }

    $evidence = New-Object 'System.Collections.Generic.List[string]'
    $evidence.Add("Mailboxes read: $($mailboxes.Count).")
    $evidence.Add("Forwarding to an address outside the business: $($externalLines.Count).")
    foreach ($line in $externalLines) { $evidence.Add($line) }
    $evidence.Add("Forwarding inside the business: $($internalLines.Count).")
    foreach ($line in $internalLines) { $evidence.Add($line) }
    if (-not $rulesRead) {
        $evidence.Add("Inbox rules were not read. $(Get-SectionReasonText $ruleSection)")
    }
    elseif ($ruleFailures -gt 0) {
        $evidence.Add("Inbox rules could not be read for $ruleFailures mailboxes.")
    }
    if (-not (Test-SectionOk $transportSection)) {
        $evidence.Add("Transport rules were not read. $(Get-SectionReasonText $transportSection)")
    }
    $outboundSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'exoOutboundSpam'
    if (Test-SectionOk $outboundSection) {
        foreach ($policy in @(Get-ItemList $outboundSection.data)) {
            $evidence.Add("Outbound spam policy '$($policy.name)': automatic forwarding mode $($policy.autoForwardingMode).")
        }
    }

    $closing = 'Hidden inbox rules are not listed by Exchange Online, so the tool cannot see them. Record a suspicious rule as evidence before removing it.'
    if ($externalLines.Count -gt 0) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'Warning' -Evidence $evidence.ToArray() -Detail 'Mail is forwarded outside the business. Confirm with the owner of each mailbox that the forwarding is wanted.' -ToConfirm $closing
    }
    if ($internalLines.Count -gt 0) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'Manual' -Evidence $evidence.ToArray() -Detail 'Mail is forwarded inside the business only. Confirm that each rule is wanted.' -ToConfirm $closing
    }
    if (-not $rulesRead -or $ruleFailures -gt 0) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'NotAvailable' -Evidence $evidence.ToArray() -Detail 'No mailbox forwarding was found, but inbox rules could not be read for every mailbox, so the check is not complete.' -ToConfirm $closing
    }
    return ConvertTo-CheckResult -Definition $Definition -Status 'Pass' -Evidence $evidence.ToArray() -Detail 'No forwarding was found in the mailbox settings, inbox rules or transport rules that the tool read.' -ToConfirm $closing
}

function Test-CheckC17 {
    param($Snapshot, $Definition)

    $licence = 'Which actions are recorded, and for how long, depend on the licence and settings.'
    $orgSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'exoOrganizationConfig'
    if (-not (Test-SectionOk $orgSection)) {
        return Get-NotAvailableResult -Definition $Definition -Section $orgSection -What 'The Exchange Online organisation configuration' -Licence $licence
    }

    $evidence = New-Object 'System.Collections.Generic.List[string]'
    $auditDisabled = ($orgSection.data.auditDisabled -eq $true)
    $evidence.Add("Mailbox auditing switched off for the organisation: $auditDisabled.")

    $notAudited = @()
    $mailboxSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'exoMailboxes'
    if (Test-SectionOk $mailboxSection) {
        $mailboxes = @(Get-ItemList $mailboxSection.data)
        $notAudited = @($mailboxes | Where-Object { $_.auditEnabled -eq $false })
        $evidence.Add("Mailboxes with auditing switched off on the mailbox: $($notAudited.Count) of $($mailboxes.Count).")
        foreach ($line in @($notAudited | ForEach-Object { [string]$_.primarySmtpAddress })) { $evidence.Add($line) }
    }
    else {
        $evidence.Add("Mailboxes were not read. $(Get-SectionReasonText $mailboxSection)")
    }

    $bypass = @()
    $bypassSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'exoAuditBypass'
    if (Test-SectionOk $bypassSection) {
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
        return ConvertTo-CheckResult -Definition $Definition -Status 'Warning' -Evidence $evidence.ToArray() -Licence $licence -Detail 'Mailbox auditing is on for the organisation, but some mailboxes have it switched off, or some accounts bypass it. Review each one.'
    }
    if (-not (Test-SectionOk $mailboxSection)) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'NotAvailable' -Evidence $evidence.ToArray() -Licence $licence -Detail 'Mailbox auditing is on for the organisation, but the mailboxes could not be read, so the check is not complete.'
    }
    return ConvertTo-CheckResult -Definition $Definition -Status 'Pass' -Evidence $evidence.ToArray() -Licence $licence -Detail 'Mailbox auditing is on for the organisation, and no mailbox the tool read has it switched off.' -ToConfirm 'The tool does not check how long the records are kept.'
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
            $evidence.Add("Anti-phishing policy '$($policy.name)': enabled $($policy.enabled), spoof intelligence $($policy.enableSpoofIntelligence), mailbox intelligence $($policy.enableMailboxIntelligence), threshold $($policy.phishThresholdLevel).")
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
                $evidence.Add("Safe Links policy '$($policy.name)': email $($policy.enableSafeLinksForEmail), Teams $($policy.enableSafeLinksForTeams), Office apps $($policy.enableSafeLinksForOffice), click-through allowed $($policy.allowClickThrough).")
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

    $closing = 'The tool lists the settings. A person must review them against what the licence offers, and say if something needs a different one. No filter catches everything.'
    if ($weak.Count -gt 0) {
        foreach ($line in $weak) { $evidence.Add($line) }
        return ConvertTo-CheckResult -Definition $Definition -Status 'Warning' -Evidence $evidence.ToArray() -Licence $licence -Detail 'The tool found a setting that needs attention.' -ToConfirm $closing
    }
    return ConvertTo-CheckResult -Definition $Definition -Status 'Manual' -Evidence $evidence.ToArray() -Licence $licence -Detail 'The tool lists the settings.' -ToConfirm 'A person must review them against what the licence offers, and say if something needs a different one. No filter catches everything.'
}
