@{
    # The 24 checks of the Nexa Core Security Microsoft 365 checklist.
    # Titles follow the published checklist. CIS numbers are related references,
    # not a full mapping. They can change between benchmark versions.
    Groups = @{
        A = 'Accounts and sign-in'
        B = 'Applications'
        C = 'Mail'
        D = 'Backup and recovery'
    }

    # Which checks use each section of the snapshot. When a section could not be
    # read, the reports say near the top which checks that affects.
    SectionChecks = @{
        roleAssignments                = @(1, 2, 3, 4)
        partnerAccess                  = @(3)
        securityDefaults               = @(5, 7)
        conditionalAccess              = @(4, 5, 7)
        authenticationMethodsPolicy    = @(6)
        userRegistrationDetails        = @(6)
        signIns                        = @(7, 8)
        applications                   = @(9, 10)
        servicePrincipals              = @(9, 10, 11)
        servicePrincipalSignInActivity = @(10)
        authorizationPolicy            = @(12)
        dns                            = @(13, 14, 15)
        exoDkim                        = @(14)
        exoAcceptedDomains             = @(16)
        exoMailboxes                   = @(16, 17)
        exoRecipients                  = @(16)
        exoInboxRules                  = @(16)
        exoTransportRules              = @(16)
        exoOutboundSpam                = @(16)
        exoOrganizationConfig          = @(17)
        exoAuditBypass                 = @(17)
        exoAntiPhish                   = @(18)
        exoSafeLinks                   = @(18)
    }

    # NextStep gives the first thing to do when a check fails or warns. The reports
    # list these near the top.
    # Priority is the fixed order in which checks that failed or need a look are
    # listed: 1 comes first. Sign-in and admin checks and outside forwarding lead,
    # because that is where a break-in most often starts or shows.
    # Headline says what is wrong when a check fails or warns. It is read after
    # 'Check 5 failed:' or 'Check 5 needs a look:', so it starts in lower case.
    # Method is an extra sentence about how a check works, for 'How it is checked'.
    Checks = @(
        @{
            Id           = 'A1'
            Priority     = 2
            Headline     = @{ Fail = 'the number of Global Administrators is outside the range the tool uses.'; Warning = 'a guest, an application or an unidentified holder has full admin rights.' }
            Number       = 1
            Group        = 'A'
            Title        = 'Everyone with full admin rights is listed, and cut to the people who should hold them.'
            CisReference = 'CIS 1.1.3'
            Automation   = 'Partly automated'
            DataSource   = 'Microsoft Graph: directory role assignments and eligible assignments.'
            NextStep     = @{ Fail = 'Bring the number of Global Administrators to between 2 and 4.'; Warning = 'Review the guest, application or unidentified holder of Global Administrator.' }
        }
        @{
            Id           = 'A2'
            Priority     = 6
            Headline     = @{ Warning = 'a guest or an unidentified holder has an admin role.' }
            Number       = 2
            Group        = 'A'
            Title        = 'Every other admin role is listed and cut to need.'
            CisReference = ''
            Automation   = 'Partly automated'
            DataSource   = 'Microsoft Graph: directory role assignments and eligible assignments.'
            NextStep     = @{ Warning = 'Review the guest or unidentified holder of an admin role first.' }
        }
        @{
            Id           = 'A3'
            Priority     = 7
            Headline     = @{ Warning = 'there are signs that an IT provider or reseller has standing access.' }
            Number       = 3
            Group        = 'A'
            Title        = 'Standing access held by an IT provider or reseller is listed, and removed where unjustified.'
            CisReference = ''
            Automation   = 'Partly automated'
            DataSource   = 'Microsoft Graph: cross-tenant access policy partners, and role assignments held by principals outside the tenant.'
            NextStep     = @{ Warning = 'Confirm with the business that each sign of provider access is justified.' }
        }
        @{
            Id           = 'A4'
            Priority     = 5
            Headline     = @{ Warning = 'an emergency account could not be confirmed.' }
            Number       = 4
            Group        = 'A'
            Title        = 'An emergency account is created and handed to the business.'
            CisReference = 'CIS 1.1.2'
            Automation   = 'Partly automated'
            DataSource   = 'Microsoft Graph: Global Administrator assignments and Conditional Access exclusions. Inferred only.'
            NextStep     = @{ Warning = 'Confirm by hand that an emergency account exists, and that the business holds it.' }
        }
        @{
            Id           = 'A5'
            Priority     = 1
            Headline     = @{ Fail = 'multi-factor sign-in is not required for everyone.'; Warning = 'multi-factor sign-in is required, but the policy has gaps.' }
            Number       = 5
            Group        = 'A'
            Title        = 'Multi-factor sign-in is required for everyone.'
            CisReference = 'CIS 5.2.2'
            Automation   = 'Automated'
            DataSource   = 'Microsoft Graph: security defaults and Conditional Access policies.'
            NextStep     = @{ Fail = 'Require multi-factor sign-in for everyone, with security defaults or a Conditional Access policy.'; Warning = 'Close the gaps in the policy that requires multi-factor sign-in.' }
        }
        @{
            Id           = 'A6'
            Priority     = 8
            Headline     = @{ Fail = 'text-message codes are still on, or no authenticator app or passkey is on.'; Warning = 'voice calls or the older method settings are still in use.' }
            Number       = 6
            Group        = 'A'
            Title        = 'Text-message codes are off, and an authenticator app or passkey is on.'
            CisReference = 'CIS 5.2.3'
            Automation   = 'Automated'
            DataSource   = 'Microsoft Graph: authentication methods policy and the user registration report.'
            NextStep     = @{ Fail = 'Move people to an authenticator app or a passkey, then switch text-message codes off.'; Warning = 'Switch voice calls off, and finish the move from the older method settings.' }
        }
        @{
            Id           = 'A7'
            Priority     = 3
            Headline     = @{ Fail = 'older sign-in methods that skip multi-factor are not blocked.'; Warning = 'older sign-in methods are blocked with gaps, or something still uses them.' }
            Number       = 7
            Group        = 'A'
            Title        = 'Older sign-in methods that skip multi-factor are blocked.'
            CisReference = 'CIS 5.2.2.3'
            Automation   = 'Automated'
            DataSource   = 'Microsoft Graph: security defaults, Conditional Access policies and sign-in logs.'
            NextStep     = @{ Fail = 'Block older sign-in methods, after checking what still uses them.'; Warning = 'Find what still signs in with an older method, and close the gap in the policy.' }
        }
        @{
            Id           = 'A8'
            Priority     = 18
            Number       = 8
            Group        = 'A'
            Title        = 'Sign-in logs are read for the period the licence covers.'
            CisReference = ''
            Automation   = 'Partly automated'
            DataSource   = 'Microsoft Graph: interactive sign-in logs. Summary only.'
        }
        @{
            Id           = 'B9'
            Priority     = 17
            Number       = 9
            Group        = 'B'
            Title        = 'Every registered application is listed with its permissions.'
            CisReference = 'CIS 5.1.5 (related section, not an exact match)'
            Automation   = 'Partly automated'
            DataSource   = 'Microsoft Graph: app registrations, service principals, application permissions and delegated permission grants.'
        }
        @{
            Id           = 'B10'
            Priority     = 16
            Headline     = @{ Warning = 'some applications have had no sign-in for a long time.' }
            Number       = 10
            Group        = 'B'
            Title        = 'Unused applications are removed.'
            CisReference = 'CIS 5.1.5 (related section, not an exact match)'
            Automation   = 'Partly automated'
            DataSource   = 'Microsoft Graph: service principal sign-in activity (beta endpoint) and app registration credential dates.'
            NextStep     = @{ Warning = 'Confirm that nothing depends on each application with no recent sign-in, then remove it.' }
        }
        @{
            Id           = 'B11'
            Priority     = 10
            Headline     = @{ Warning = 'some applications hold broad permissions.' }
            Number       = 11
            Group        = 'B'
            Title        = 'Permissions are cut to what each app uses.'
            CisReference = 'CIS 5.1.5 (related section, not an exact match)'
            Automation   = 'Partly automated'
            DataSource   = 'Microsoft Graph: application permissions and delegated permission grants.'
            NextStep     = @{ Warning = 'Compare what each application has with what it needs. Start at the top of the application table.' }
        }
        @{
            Id           = 'B12'
            Priority     = 9
            Headline     = @{ Fail = 'users can approve new applications on their own.'; Warning = 'users can approve some applications on their own.' }
            Number       = 12
            Group        = 'B'
            Title        = 'User consent to new apps is restricted.'
            CisReference = 'CIS 5.1.5 (related section, not an exact match)'
            Automation   = 'Automated'
            DataSource   = 'Microsoft Graph: authorization policy and admin consent request policy.'
            NextStep     = @{ Fail = 'Stop users approving applications on their own, and send requests to an administrator.'; Warning = 'Review whether every request to approve an application should go to an administrator.' }
        }
        @{
            Id           = 'C13'
            Priority     = 13
            Headline     = @{ Fail = 'a domain has no usable SPF record.'; Warning = 'an SPF record is weaker than it should be.' }
            Number       = 13
            Group        = 'C'
            Title        = 'The domain lists which servers may send its mail (SPF).'
            CisReference = ''
            Automation   = 'Automated'
            DataSource   = 'DNS: TXT records of each verified domain.'
            Method       = 'The tool checks that each domain has one SPF record that ends in -all or ~all, and that the record does not allow a very large range of addresses.'
            NextStep     = @{ Fail = 'Publish one SPF record for each domain, ending in -all or ~all.'; Warning = 'End the SPF record in -all or ~all.' }
        }
        @{
            Id           = 'C14'
            Priority     = 14
            Headline     = @{ Fail = 'outgoing mail is not signed (DKIM) for a domain.'; Warning = 'DKIM signing is only partly in place.' }
            Number       = 14
            Group        = 'C'
            Title        = 'Outgoing mail is signed (DKIM).'
            CisReference = ''
            Automation   = 'Automated'
            DataSource   = 'DNS: selector1 and selector2 records of each verified domain. Exchange Online: DKIM signing configuration.'
            Method       = 'The tool looks only for the two Microsoft 365 selectors, selector1 and selector2. A domain passes only when both publish a key and Exchange Online says that signing is switched on for it.'
            NextStep     = @{ Fail = 'Switch DKIM signing on for each domain.'; Warning = 'Publish the second DKIM selector.' }
        }
        @{
            Id           = 'C15'
            Priority     = 12
            Headline     = @{ Fail = 'a domain has no usable DMARC record.'; Warning = 'DMARC does not yet tell receivers to reject fake mail.' }
            Number       = 15
            Group        = 'C'
            Title        = 'Fake email in the business''s name is rejected, switched on in two steps (DMARC).'
            CisReference = ''
            Automation   = 'Automated'
            DataSource   = 'DNS: _dmarc TXT record of each verified domain.'
            Method       = 'The check passes only when the policy is reject for all mail. A policy of none or quarantine is a step on the way, so it is reported as a warning.'
            NextStep     = @{ Fail = 'Publish a DMARC record. Start with p=none and a report address.'; Warning = 'Move DMARC on towards p=reject, once genuine senders pass.' }
        }
        @{
            Id           = 'C16'
            Priority     = 4
            Headline     = @{ Warning = 'mail is forwarded outside the business, or to a place the tool could not identify.' }
            Number       = 16
            Group        = 'C'
            Title        = 'Every forwarding rule on every mailbox is listed, and suspicious ones are removed.'
            CisReference = 'CIS 6.2.1'
            Automation   = 'Partly automated'
            DataSource   = 'Exchange Online: mailbox forwarding settings, inbox rules, transport rules and outbound spam policy.'
            NextStep     = @{ Warning = 'Confirm with the owner of each mailbox that the forwarding is wanted.' }
        }
        @{
            Id           = 'C17'
            Priority     = 11
            Headline     = @{ Fail = 'mailbox auditing is switched off for the organisation.'; Warning = 'some mailboxes or accounts are not recorded by mailbox auditing.' }
            Number       = 17
            Group        = 'C'
            Title        = 'A record is kept of who opens each mailbox.'
            CisReference = 'CIS 6.1'
            Automation   = 'Automated'
            DataSource   = 'Exchange Online: organisation configuration, mailbox audit settings and audit bypass associations.'
            NextStep     = @{ Fail = 'Switch mailbox auditing on for the organisation.'; Warning = 'Review each mailbox or account whose access is not recorded.' }
        }
        @{
            Id           = 'C18'
            Priority     = 15
            Headline     = @{ Warning = 'an anti-phishing or link protection setting needs attention.' }
            Number       = 18
            Group        = 'C'
            Title        = 'Anti-phishing and link protection are reviewed.'
            CisReference = 'CIS 2.1'
            Automation   = 'Partly automated'
            DataSource   = 'Exchange Online: anti-phishing policies, Safe Links policies and rules.'
            Method       = 'The tool lists the settings. It tests two of them: whether spoof intelligence is on in the default anti-phishing policy, and whether a Safe Links policy covers email.'
            NextStep     = @{ Warning = 'Review the anti-phishing and link protection settings that the tool points at.' }
        }
        @{
            Id                = 'D19'
            Priority     = 19
            Number            = 19
            Group             = 'D'
            Title             = 'Every mailbox is copied every 15 minutes to locked storage outside Microsoft.'
            CisReference      = ''
            Automation        = 'Manual'
            DataSource        = 'None. The backup is outside the tenant.'
            ManualInstruction = 'In the backup product, confirm that every mailbox is included, that copies run every 15 minutes, that the storage is outside Microsoft, and that a lock period is set on the storage.'
        }
        @{
            Id                = 'D20'
            Priority     = 20
            Number            = 20
            Group             = 'D'
            Title             = 'The storage account is in the business''s name, and its country is written in the scope.'
            CisReference      = ''
            Automation        = 'Manual'
            DataSource        = 'None. The backup is outside the tenant.'
            ManualInstruction = 'Confirm with the storage provider that the account belongs to the business. Confirm that the scope document names the country where the copies are kept.'
        }
        @{
            Id                = 'D21'
            Priority     = 21
            Number            = 21
            Group             = 'D'
            Title             = 'The time that copies are kept is set, and the key that writes them cannot read or delete them.'
            CisReference      = ''
            Automation        = 'Manual'
            DataSource        = 'None. The backup is outside the tenant.'
            ManualInstruction = 'In the storage settings, confirm the time that copies are kept. Confirm that the key used to write copies has no right to read or delete them. Confirm that the storage administrator account has strong sign-in protection.'
        }
        @{
            Id                = 'D22'
            Priority     = 22
            Number            = 22
            Group             = 'D'
            Title             = 'SharePoint and OneDrive are covered the same way.'
            CisReference      = ''
            Automation        = 'Manual'
            DataSource        = 'None. The backup is outside the tenant.'
            ManualInstruction = 'In the backup product, confirm that SharePoint sites and OneDrive accounts are included, with the same storage, lock and retention as mail.'
        }
        @{
            Id                = 'D23'
            Priority     = 23
            Number            = 23
            Group             = 'D'
            Title             = 'A daily signal and any failures are sent to an address outside Microsoft 365.'
            CisReference      = ''
            Automation        = 'Manual'
            DataSource        = 'None. The backup is outside the tenant.'
            ManualInstruction = 'Confirm that the daily signal and failure messages go to an address that is not hosted in this Microsoft 365 tenant. Confirm that someone reads them.'
        }
        @{
            Id                = 'D24'
            Priority     = 24
            Number            = 24
            Group             = 'D'
            Title             = 'One mailbox is restored with the business, and the date is recorded.'
            CisReference      = ''
            Automation        = 'Manual'
            DataSource        = 'None. The backup is outside the tenant.'
            ManualInstruction = 'Restore one mailbox with the business and record the date. A restore test covers that mailbox on that date only, so repeat it.'
        }
    )
}
