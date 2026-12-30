# Exchange Online reads. Only Get- cmdlets are used.

function Get-RecipientText {
    # Writes a forwarding target as plain text.
    param($Value)

    foreach ($item in @(Get-ItemList $Value)) {
        $text = [string]$item
        if (-not [string]::IsNullOrWhiteSpace($text)) {
            $text
        }
    }
}

function Get-ExchangeSectionSet {
    # Reads everything the mail checks need from Exchange Online.
    param()

    $sections = [ordered]@{}

    Invoke-StepNote -Step ExchangeSettings
    $sections.exoAcceptedDomains = Invoke-CollectorStep -AsList -ScriptBlock {
        Get-AcceptedDomain -ErrorAction Stop | ForEach-Object { [string]$_.DomainName }
    }

    $sections.exoOrganizationConfig = Invoke-CollectorStep -ScriptBlock {
        $found = @(Get-OrganizationConfig -ErrorAction Stop)
        # Nothing returned, or no yes or no for auditing, is not "auditing is on".
        if ($found.Count -eq 0 -or $null -eq $found[0]) { throw 'Exchange Online returned no organisation configuration.' }
        $config = $found[0]
        $auditText = ([string]$config.AuditDisabled).Trim()
        if ($auditText -notmatch '^(?i)(true|false)$') { throw 'The organisation configuration did not say whether mailbox auditing is switched off.' }
        [pscustomobject][ordered]@{ auditDisabled = ($auditText -match '^(?i)true$') }
    }

    Invoke-StepNote -Step Mailboxes
    $sections.exoMailboxes = Invoke-CollectorStep -AsList -ScriptBlock {
        Get-Mailbox -ResultSize Unlimited -ErrorAction Stop | ForEach-Object {
            # The names and IDs are kept so that a forwarding target, which Exchange
            # Online may give as any of them, can be matched to its mailbox.
            [pscustomobject][ordered]@{
                primarySmtpAddress         = [string]$_.PrimarySmtpAddress
                displayName                = [string]$_.DisplayName
                name                       = [string]$_.Name
                alias                      = [string]$_.Alias
                identity                   = [string]$_.Identity
                guid                       = [string]$_.Guid
                exchangeGuid               = [string]$_.ExchangeGuid
                externalDirectoryObjectId  = [string]$_.ExternalDirectoryObjectId
                legacyExchangeDN           = [string]$_.LegacyExchangeDN
                recipientTypeDetails       = [string]$_.RecipientTypeDetails
                forwardingSmtpAddress      = [string]$_.ForwardingSmtpAddress
                forwardingAddress          = [string]$_.ForwardingAddress
                # False when a field did not come back. That is not "no forwarding".
                forwardingRead             = (Test-HasProperty -InputObject $_ -Name ForwardingSmtpAddress, ForwardingAddress)
                deliverToMailboxAndForward = (Get-YesNoValue $_.DeliverToMailboxAndForward)
                auditEnabled               = (Get-YesNoValue $_.AuditEnabled)
            }
        }
    }

    # The recipients that Get-Mailbox does not return: mail contacts, mail users,
    # guests and groups. A forwarding target may be any of them. Only what is
    # needed to name and place a target is kept. Members of groups are not read.
    # Microsoft 365 groups are asked for by themselves, as Microsoft documents,
    # and a failure there does not lose the rest.
    $sections.exoRecipients = Invoke-CollectorStep -ScriptBlock {
        $found = @(Get-Recipient -RecipientTypeDetails MailContact, MailUser, GuestMailUser, MailUniversalDistributionGroup, MailUniversalSecurityGroup, MailNonUniversalGroup, DynamicDistributionGroup, RoomList -ResultSize Unlimited -ErrorAction Stop)
        $groupsRead = $true
        try {
            $found += @(Get-Recipient -RecipientTypeDetails GroupMailbox -ResultSize Unlimited -ErrorAction Stop)
        }
        catch {
            $groupsRead = $false
        }
        [pscustomobject][ordered]@{
            microsoft365GroupsRead = $groupsRead
            recipients             = @($found | ForEach-Object {
                    [pscustomobject][ordered]@{
                        displayName               = [string]$_.DisplayName
                        name                      = [string]$_.Name
                        identity                  = [string]$_.Identity
                        guid                      = [string]$_.Guid
                        externalDirectoryObjectId = [string]$_.ExternalDirectoryObjectId
                        legacyExchangeDN          = [string]$_.LegacyExchangeDN
                        primarySmtpAddress        = [string]$_.PrimarySmtpAddress
                        externalEmailAddress      = [string]$_.ExternalEmailAddress
                        recipientType             = [string]$_.RecipientType
                        recipientTypeDetails      = [string]$_.RecipientTypeDetails
                    }
                })
        }
    }

    Invoke-StepNote -Step InboxRules
    $sections.exoInboxRules = Invoke-CollectorStep -ScriptBlock {
        if ($sections.exoMailboxes.status -ne 'Ok') { throw 'Mailboxes could not be read, so inbox rules were not read.' }
        $rules = New-Object 'System.Collections.Generic.List[object]'
        $failed = New-Object 'System.Collections.Generic.List[string]'
        foreach ($mailbox in @(Get-ItemList $sections.exoMailboxes.data)) {
            $address = [string]$mailbox.primarySmtpAddress
            try {
                foreach ($rule in @(Get-InboxRule -Mailbox $address -ErrorAction Stop)) {
                    $forwardTo = @(Get-RecipientText $rule.ForwardTo)
                    $forwardAsAttachmentTo = @(Get-RecipientText $rule.ForwardAsAttachmentTo)
                    $redirectTo = @(Get-RecipientText $rule.RedirectTo)
                    if (-not (Test-HasProperty -InputObject $rule -Name ForwardTo, ForwardAsAttachmentTo, RedirectTo) -and -not $failed.Contains($address)) { $failed.Add($address) }
                    if (($forwardTo.Count + $forwardAsAttachmentTo.Count + $redirectTo.Count) -eq 0) { continue }
                    $rules.Add([pscustomobject][ordered]@{
                            mailbox               = $address
                            name                  = [string]$rule.Name
                            enabled               = (Get-YesNoValue $rule.Enabled)
                            forwardTo             = $forwardTo
                            forwardAsAttachmentTo = $forwardAsAttachmentTo
                            redirectTo            = $redirectTo
                        })
                }
            }
            catch {
                if (-not $failed.Contains($address)) { $failed.Add($address) }
            }
        }
        [pscustomobject][ordered]@{
            rules           = @($rules.ToArray())
            failedMailboxes = @($failed.ToArray())
        }
    }

    $sections.exoTransportRules = Invoke-CollectorStep -AsList -ScriptBlock {
        Get-TransportRule -ErrorAction Stop | ForEach-Object {
            $targets = @(Get-RecipientText $_.RedirectMessageTo) + @(Get-RecipientText $_.BlindCopyTo) + @(Get-RecipientText $_.CopyTo) + @(Get-RecipientText $_.AddToRecipients)
            # A rule is kept when it sends mail on, or when it did not say.
            $whole = Test-HasProperty -InputObject $_ -Name RedirectMessageTo, BlindCopyTo, CopyTo, AddToRecipients
            if ($targets.Count -gt 0 -or -not $whole) {
                [pscustomobject][ordered]@{ name = [string]$_.Name; state = [string]$_.State; targets = $targets; targetsRead = $whole }
            }
        }
    }

    $sections.exoOutboundSpam = Invoke-CollectorStep -AsList -ScriptBlock {
        Get-HostedOutboundSpamFilterPolicy -ErrorAction Stop | ForEach-Object {
            [pscustomobject][ordered]@{ name = [string]$_.Name; autoForwardingMode = [string]$_.AutoForwardingMode }
        }
    }

    Invoke-StepNote -Step MailboxAudit
    $sections.exoAuditBypass = Invoke-CollectorStep -AsList -ScriptBlock {
        # Exchange Online lists every account with a yes or a no. No list at all, or
        # an account without either, is not "nobody bypasses auditing".
        $accounts = @(Get-MailboxAuditBypassAssociation -ResultSize Unlimited -ErrorAction Stop)
        if ($accounts.Count -eq 0 -or @($accounts | Where-Object { $null -eq (Get-YesNoValue $_.AuditBypassEnabled) }).Count -gt 0) {
            throw 'Exchange Online did not say for every account whether it bypasses mailbox auditing.'
        }
        $accounts | Where-Object { Get-YesNoValue $_.AuditBypassEnabled } | ForEach-Object { [string]$_.Name }
    }

    Invoke-StepNote -Step MailProtection
    $sections.exoDkim = Invoke-CollectorStep -AsList -ScriptBlock {
        Get-DkimSigningConfig -ErrorAction Stop | ForEach-Object {
            [pscustomobject][ordered]@{ domain = [string]$_.Domain; enabled = (Get-YesNoValue $_.Enabled) }
        }
    }

    $sections.exoAntiPhish = Invoke-CollectorStep -AsList -ScriptBlock {
        Get-AntiPhishPolicy -ErrorAction Stop | ForEach-Object {
            [pscustomobject][ordered]@{
                name                      = [string]$_.Name
                isDefault                 = (Get-YesNoValue $_.IsDefault)
                enabled                   = (Get-YesNoValue $_.Enabled)
                enableSpoofIntelligence   = (Get-YesNoValue $_.EnableSpoofIntelligence)
                enableMailboxIntelligence = (Get-YesNoValue $_.EnableMailboxIntelligence)
                phishThresholdLevel       = [string]$_.PhishThresholdLevel
            }
        }
    }

    $sections.exoSafeLinks = Invoke-CollectorStep -ScriptBlock {
        $command = Get-Command -Name 'Get-SafeLinksPolicy' -ErrorAction SilentlyContinue
        if ($null -eq $command) {
            return [pscustomobject][ordered]@{ available = $false; policies = @() }
        }
        [pscustomobject][ordered]@{
            available = $true
            policies  = @(Get-SafeLinksPolicy -ErrorAction Stop | ForEach-Object {
                    [pscustomobject][ordered]@{
                        name                    = [string]$_.Name
                        enableSafeLinksForEmail = (Get-YesNoValue $_.EnableSafeLinksForEmail)
                        enableSafeLinksForTeams = (Get-YesNoValue $_.EnableSafeLinksForTeams)
                        enableSafeLinksForOffice = (Get-YesNoValue $_.EnableSafeLinksForOffice)
                        allowClickThrough       = (Get-YesNoValue $_.AllowClickThrough)
                    }
                })
        }
    }

    return $sections
}
