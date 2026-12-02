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

    Checks = @(
        @{
            Id           = 'A1'
            Number       = 1
            Group        = 'A'
            Title        = 'Everyone with full admin rights is listed, and cut to the people who should hold them.'
            CisReference = 'CIS 1.1.3'
            Automation   = 'Partly automated'
            DataSource   = 'Microsoft Graph: directory role assignments and eligible assignments.'
        }
        @{
            Id           = 'A2'
            Number       = 2
            Group        = 'A'
            Title        = 'Every other admin role is listed and cut to need.'
            CisReference = ''
            Automation   = 'Partly automated'
            DataSource   = 'Microsoft Graph: directory role assignments and eligible assignments.'
        }
        @{
            Id           = 'A3'
            Number       = 3
            Group        = 'A'
            Title        = 'Standing access held by an IT provider or reseller is listed, and removed where unjustified.'
            CisReference = ''
            Automation   = 'Partly automated'
            DataSource   = 'Microsoft Graph: cross-tenant access policy partners, and role assignments held by principals outside the tenant.'
        }
        @{
            Id           = 'A4'
            Number       = 4
            Group        = 'A'
            Title        = 'An emergency account is created and handed to the business.'
            CisReference = 'CIS 1.1.2'
            Automation   = 'Partly automated'
            DataSource   = 'Microsoft Graph: Global Administrator assignments and Conditional Access exclusions. Inferred only.'
        }
        @{
            Id           = 'A5'
            Number       = 5
            Group        = 'A'
            Title        = 'Multi-factor sign-in is required for everyone.'
            CisReference = 'CIS 5.2.2'
            Automation   = 'Automated'
            DataSource   = 'Microsoft Graph: security defaults and Conditional Access policies.'
        }
        @{
            Id           = 'A6'
            Number       = 6
            Group        = 'A'
            Title        = 'Text-message codes are off, and an authenticator app or passkey is on.'
            CisReference = 'CIS 5.2.3'
            Automation   = 'Automated'
            DataSource   = 'Microsoft Graph: authentication methods policy and the user registration report.'
        }
        @{
            Id           = 'A7'
            Number       = 7
            Group        = 'A'
            Title        = 'Older sign-in methods that skip multi-factor are blocked.'
            CisReference = 'CIS 5.2.2.3'
            Automation   = 'Automated'
            DataSource   = 'Microsoft Graph: security defaults, Conditional Access policies and sign-in logs.'
        }
        @{
            Id           = 'A8'
            Number       = 8
            Group        = 'A'
            Title        = 'Sign-in logs are read for the period the licence covers.'
            CisReference = ''
            Automation   = 'Partly automated'
            DataSource   = 'Microsoft Graph: interactive sign-in logs. Summary only.'
        }
        @{
            Id           = 'B9'
            Number       = 9
            Group        = 'B'
            Title        = 'Every registered application is listed with its permissions.'
            CisReference = 'CIS 5.1.5 (related section, not an exact match)'
            Automation   = 'Partly automated'
            DataSource   = 'Microsoft Graph: app registrations, service principals, application permissions and delegated permission grants.'
        }
        @{
            Id           = 'B10'
            Number       = 10
            Group        = 'B'
            Title        = 'Unused applications are removed.'
            CisReference = 'CIS 5.1.5 (related section, not an exact match)'
            Automation   = 'Partly automated'
            DataSource   = 'Microsoft Graph: service principal sign-in activity (beta endpoint) and app registration credential dates.'
        }
        @{
            Id           = 'B11'
            Number       = 11
            Group        = 'B'
            Title        = 'Permissions are cut to what each app uses.'
            CisReference = 'CIS 5.1.5 (related section, not an exact match)'
            Automation   = 'Partly automated'
            DataSource   = 'Microsoft Graph: application permissions and delegated permission grants.'
        }
        @{
            Id           = 'B12'
            Number       = 12
            Group        = 'B'
            Title        = 'User consent to new apps is restricted.'
            CisReference = 'CIS 5.1.5 (related section, not an exact match)'
            Automation   = 'Automated'
            DataSource   = 'Microsoft Graph: authorization policy and admin consent request policy.'
        }
        @{
            Id           = 'C13'
            Number       = 13
            Group        = 'C'
            Title        = 'The domain lists which servers may send its mail (SPF).'
            CisReference = ''
            Automation   = 'Automated'
            DataSource   = 'DNS: TXT records of each verified domain.'
        }
        @{
            Id           = 'C14'
            Number       = 14
            Group        = 'C'
            Title        = 'Outgoing mail is signed (DKIM).'
            CisReference = ''
            Automation   = 'Automated'
            DataSource   = 'DNS: selector1 and selector2 records of each verified domain. Exchange Online: DKIM signing configuration.'
        }
        @{
            Id           = 'C15'
            Number       = 15
            Group        = 'C'
            Title        = 'Fake email in the business''s name is rejected, switched on in two steps (DMARC).'
            CisReference = ''
            Automation   = 'Automated'
            DataSource   = 'DNS: _dmarc TXT record of each verified domain.'
        }
        @{
            Id           = 'C16'
            Number       = 16
            Group        = 'C'
            Title        = 'Every forwarding rule on every mailbox is listed, and suspicious ones are removed.'
            CisReference = 'CIS 6.2.1'
            Automation   = 'Partly automated'
            DataSource   = 'Exchange Online: mailbox forwarding settings, inbox rules, transport rules and outbound spam policy.'
        }
        @{
            Id           = 'C17'
            Number       = 17
            Group        = 'C'
            Title        = 'A record is kept of who opens each mailbox.'
            CisReference = 'CIS 6.1'
            Automation   = 'Automated'
            DataSource   = 'Exchange Online: organisation configuration, mailbox audit settings and audit bypass associations.'
        }
        @{
            Id           = 'C18'
            Number       = 18
            Group        = 'C'
            Title        = 'Anti-phishing and link protection are reviewed.'
            CisReference = 'CIS 2.1'
            Automation   = 'Partly automated'
            DataSource   = 'Exchange Online: anti-phishing policies, Safe Links policies and rules.'
        }
        @{
            Id                = 'D19'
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
