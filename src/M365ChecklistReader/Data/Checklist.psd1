@{
    # The 24 checks of the Nexa Core Security Microsoft 365 checklist.
    # CIS numbers are related references, not a full mapping. They can change
    # between benchmark versions.
    #
    # This file holds what is the same in every language. The words of a check
    # are in the table of strings, Data\Strings, under these IDs, where A1 is
    # the ID of the check and Fail may also be Warning:
    #   group.A               the title of a group
    #   check.A1.title        the title. Titles follow the published checklist.
    #   check.A1.source       where the data comes from
    #   check.A1.headline.Fail  what is wrong. It is read after 'Check 5 failed:'
    #                         or 'Check 5 needs a look:', so it starts in lower case.
    #   check.A1.next.Fail    the first thing to do. The reports list these near the top.
    #   check.A1.method       an extra sentence about how the check works
    #   check.D19.confirm     what a person confirms for a manual check
    # Get-ChecklistData puts them beside the data below.
    Groups = @('A', 'B', 'C', 'D')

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

    # Priority is the fixed order in which checks that failed or need a look are
    # listed: 1 comes first. Sign-in and admin checks and outside forwarding lead,
    # because that is where a break-in most often starts or shows.
    # Automation is a fixed value, one of Automated, Partly automated and Manual.
    # The words shown for it are in the table of strings.
    Checks = @(
        @{
            Id           = 'A1'
            Priority     = 2
            Number       = 1
            Group        = 'A'
            CisReference = 'CIS 1.1.3'
            Automation   = 'Partly automated'
        }
        @{
            Id           = 'A2'
            Priority     = 6
            Number       = 2
            Group        = 'A'
            CisReference = ''
            Automation   = 'Partly automated'
        }
        @{
            Id           = 'A3'
            Priority     = 7
            Number       = 3
            Group        = 'A'
            CisReference = ''
            Automation   = 'Partly automated'
        }
        @{
            Id           = 'A4'
            Priority     = 5
            Number       = 4
            Group        = 'A'
            CisReference = 'CIS 1.1.2'
            Automation   = 'Partly automated'
        }
        @{
            Id           = 'A5'
            Priority     = 1
            Number       = 5
            Group        = 'A'
            CisReference = 'CIS 5.2.2'
            Automation   = 'Automated'
        }
        @{
            Id           = 'A6'
            Priority     = 8
            Number       = 6
            Group        = 'A'
            CisReference = 'CIS 5.2.3'
            Automation   = 'Automated'
        }
        @{
            Id           = 'A7'
            Priority     = 3
            Number       = 7
            Group        = 'A'
            CisReference = 'CIS 5.2.2.3'
            Automation   = 'Automated'
        }
        @{
            Id           = 'A8'
            Priority     = 18
            Number       = 8
            Group        = 'A'
            CisReference = ''
            Automation   = 'Partly automated'
        }
        @{
            Id           = 'B9'
            Priority     = 17
            Number       = 9
            Group        = 'B'
            CisReference = 'CIS 5.1.5 (related section, not an exact match)'
            Automation   = 'Partly automated'
        }
        @{
            Id           = 'B10'
            Priority     = 16
            Number       = 10
            Group        = 'B'
            CisReference = 'CIS 5.1.5 (related section, not an exact match)'
            Automation   = 'Partly automated'
        }
        @{
            Id           = 'B11'
            Priority     = 10
            Number       = 11
            Group        = 'B'
            CisReference = 'CIS 5.1.5 (related section, not an exact match)'
            Automation   = 'Partly automated'
        }
        @{
            Id           = 'B12'
            Priority     = 9
            Number       = 12
            Group        = 'B'
            CisReference = 'CIS 5.1.5 (related section, not an exact match)'
            Automation   = 'Automated'
        }
        @{
            Id           = 'C13'
            Priority     = 13
            Number       = 13
            Group        = 'C'
            CisReference = ''
            Automation   = 'Automated'
        }
        @{
            Id           = 'C14'
            Priority     = 14
            Number       = 14
            Group        = 'C'
            CisReference = ''
            Automation   = 'Automated'
        }
        @{
            Id           = 'C15'
            Priority     = 12
            Number       = 15
            Group        = 'C'
            CisReference = ''
            Automation   = 'Automated'
        }
        @{
            Id           = 'C16'
            Priority     = 4
            Number       = 16
            Group        = 'C'
            CisReference = 'CIS 6.2.1'
            Automation   = 'Partly automated'
        }
        @{
            Id           = 'C17'
            Priority     = 11
            Number       = 17
            Group        = 'C'
            CisReference = 'CIS 6.1'
            Automation   = 'Automated'
        }
        @{
            Id           = 'C18'
            Priority     = 15
            Number       = 18
            Group        = 'C'
            CisReference = 'CIS 2.1'
            Automation   = 'Partly automated'
        }
        @{
            Id                = 'D19'
            Priority     = 19
            Number            = 19
            Group             = 'D'
            CisReference      = ''
            Automation        = 'Manual'
        }
        @{
            Id                = 'D20'
            Priority     = 20
            Number            = 20
            Group             = 'D'
            CisReference      = ''
            Automation        = 'Manual'
        }
        @{
            Id                = 'D21'
            Priority     = 21
            Number            = 21
            Group             = 'D'
            CisReference      = ''
            Automation        = 'Manual'
        }
        @{
            Id                = 'D22'
            Priority     = 22
            Number            = 22
            Group             = 'D'
            CisReference      = ''
            Automation        = 'Manual'
        }
        @{
            Id                = 'D23'
            Priority     = 23
            Number            = 23
            Group             = 'D'
            CisReference      = ''
            Automation        = 'Manual'
        }
        @{
            Id                = 'D24'
            Priority     = 24
            Number            = 24
            Group             = 'D'
            CisReference      = ''
            Automation        = 'Manual'
        }
    )
}
