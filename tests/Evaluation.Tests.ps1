# Evaluator tests. They run offline from the fixture snapshots and never need a tenant.

BeforeAll {
    . (Join-Path -Path $PSScriptRoot -ChildPath 'TestHelpers.ps1')
    Import-Module (Get-TestModuleManifest) -Force
}

Describe 'Group A. Accounts and sign-in' {

    Context 'Check 1. Global Administrators' {
        It 'passes with two Global Administrators' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot) -Id 'A1'
            $result[0].Status | Should -Be 'Pass'
            $result[0].CisReference | Should -Be 'CIS 1.1.3'
        }
        It 'fails with one Global Administrator' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot -Name 'poor-tenant') -Id 'A1'
            $result[0].Status | Should -Be 'Fail'
        }
        It 'fails with five Global Administrators' {
            $snapshot = Get-TestSnapshot
            $extra = @(
                Get-TestAdminRow -Snapshot $snapshot -Id '55555555-0000-0000-0000-000000000001' -Name 'extra1'
                Get-TestAdminRow -Snapshot $snapshot -Id '55555555-0000-0000-0000-000000000002' -Name 'extra2'
                Get-TestAdminRow -Snapshot $snapshot -Id '55555555-0000-0000-0000-000000000003' -Name 'extra3'
            )
            $snapshot.sections.roleAssignments.data.assignments = @($snapshot.sections.roleAssignments.data.assignments) + $extra
            $result = Get-TestResult -Snapshot $snapshot -Id 'A1'
            $result[0].Status | Should -Be 'Fail'
        }
        It 'counts a person once when they are both active and eligible' {
            $snapshot = Get-TestSnapshot
            $again = Get-TestAdminRow -Snapshot $snapshot -Id '11111111-1111-1111-1111-111111111111' -Name 'ada'
            $again.assignmentType = 'Eligible'
            $snapshot.sections.roleAssignments.data.assignments = @($snapshot.sections.roleAssignments.data.assignments) + $again
            $result = Get-TestResult -Snapshot $snapshot -Id 'A1'
            $result[0].Status | Should -Be 'Pass'
            $result[0].Evidence[0] | Should -Match 'Users holding Global Administrator: 2\.'
        }
        It 'warns when an application holds Global Administrator' {
            $snapshot = Get-TestSnapshot
            $app = Get-TestAdminRow -Snapshot $snapshot -Id '66666666-0000-0000-0000-000000000001' -Name 'automation'
            $app.principalType = 'servicePrincipal'
            $snapshot.sections.roleAssignments.data.assignments = @($snapshot.sections.roleAssignments.data.assignments) + $app
            $result = Get-TestResult -Snapshot $snapshot -Id 'A1'
            $result[0].Status | Should -Be 'Warning'
        }
        It 'adds a licence note when eligible assignments were not read' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot -Name 'poor-tenant') -Id 'A1'
            $result[0].Licence | Should -Match 'P2'
        }
        It 'is NotAvailable when role assignments could not be read' {
            $snapshot = Get-TestSnapshot
            Set-TestSectionUnavailable -Snapshot $snapshot -Name 'roleAssignments'
            $result = Get-TestResult -Snapshot $snapshot -Id 'A1'
            $result[0].Status | Should -Be 'NotAvailable'
            $result[0].Detail | Should -Match 'Permission was denied'
        }
    }

    Context 'Check 2. Other admin roles' {
        It 'is Manual when roles are listed and nothing stands out' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot) -Id 'A2'
            $result[0].Status | Should -Be 'Manual'
            ($result[0].Evidence -join ' ') | Should -Match 'Exchange Administrator'
        }
        It 'warns when a guest holds an admin role' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot -Name 'poor-tenant') -Id 'A2'
            $result[0].Status | Should -Be 'Warning'
        }
        It 'never passes' {
            foreach ($name in @('good-tenant', 'poor-tenant')) {
                $result = Get-TestResult -Snapshot (Get-TestSnapshot -Name $name) -Id 'A2'
                $result[0].Status | Should -Not -Be 'Pass'
            }
        }
    }

    Context 'Check 3. Provider access' {
        It 'is Manual when no sign of provider access is found' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot) -Id 'A3'
            $result[0].Status | Should -Be 'Manual'
            $result[0].Detail | Should -Match 'Partner relationships'
        }
        It 'warns when a service provider partner is found' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot -Name 'poor-tenant') -Id 'A3'
            $result[0].Status | Should -Be 'Warning'
        }
        It 'is NotAvailable when neither source could be read' {
            $snapshot = Get-TestSnapshot
            Set-TestSectionUnavailable -Snapshot $snapshot -Name 'partnerAccess', 'roleAssignments'
            $result = Get-TestResult -Snapshot $snapshot -Id 'A3'
            $result[0].Status | Should -Be 'NotAvailable'
        }
    }

    Context 'Check 4. Emergency account' {
        It 'is Manual and names the likely account when one is excluded from the policy' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot) -Id 'A4'
            $result[0].Status | Should -Be 'Manual'
            ($result[0].Evidence -join ' ') | Should -Match 'Emergency Access'
            $result[0].Detail | Should -Match 'inference, not proof'
        }
        It 'finds an account that is excluded through a group' {
            $snapshot = Get-TestSnapshot
            $policy = Get-TestMfaPolicy -Snapshot $snapshot
            $policy.conditions.users.excludeUsers = @()
            $policy.conditions.users.excludeGroups = @('77777777-0000-0000-0000-000000000001')
            $snapshot.sections.conditionalAccess.data.excludedGroupMembers = @(
                [pscustomobject]@{ groupId = '77777777-0000-0000-0000-000000000001'; read = $true; memberIds = @('22222222-2222-2222-2222-222222222222') }
            )
            $result = Get-TestResult -Snapshot $snapshot -Id 'A4'
            $result[0].Status | Should -Be 'Manual'
            ($result[0].Evidence -join ' ') | Should -Match 'Possible emergency accounts: 1'
        }
        It 'warns when no account looks like an emergency account' {
            $snapshot = Get-TestSnapshot
            (Get-TestMfaPolicy -Snapshot $snapshot).conditions.users.excludeUsers = @()
            $result = Get-TestResult -Snapshot $snapshot -Id 'A4'
            $result[0].Status | Should -Be 'Warning'
        }
        It 'is Manual when there is no policy to infer from' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot -Name 'poor-tenant') -Id 'A4'
            $result[0].Status | Should -Be 'Manual'
        }
        It 'never passes' {
            foreach ($name in @('good-tenant', 'poor-tenant')) {
                $result = Get-TestResult -Snapshot (Get-TestSnapshot -Name $name) -Id 'A4'
                $result[0].Status | Should -Not -Be 'Pass'
            }
        }
    }

    Context 'Check 5. Multi-factor sign-in' {
        It 'passes with an enabled policy for all users and all apps' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot) -Id 'A5'
            $result[0].Status | Should -Be 'Pass'
            ($result[0].Evidence -join ' ') | Should -Match 'excludes 1 users'
        }
        It 'passes when security defaults are on' {
            $snapshot = Get-TestSnapshot -Name 'poor-tenant'
            $snapshot.sections.securityDefaults.data.isEnabled = $true
            $result = Get-TestResult -Snapshot $snapshot -Id 'A5'
            $result[0].Status | Should -Be 'Pass'
        }
        It 'fails when the only policy is report-only' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot -Name 'poor-tenant') -Id 'A5'
            $result[0].Status | Should -Be 'Fail'
            ($result[0].Evidence -join ' ') | Should -Match 'Report-only'
        }
        It 'fails when the policy covers only some users' {
            $snapshot = Get-TestSnapshot
            $policy = Get-TestMfaPolicy -Snapshot $snapshot
            $policy.conditions.users.includeUsers = @()
            $policy.conditions.users.includeRoles = @('62e90394-69f5-4237-9190-012177145e10')
            $result = Get-TestResult -Snapshot $snapshot -Id 'A5'
            $result[0].Status | Should -Be 'Fail'
        }
        It 'warns when the policy excludes an admin role' {
            $snapshot = Get-TestSnapshot
            (Get-TestMfaPolicy -Snapshot $snapshot).conditions.users.excludeRoles = @('62e90394-69f5-4237-9190-012177145e10')
            $result = Get-TestResult -Snapshot $snapshot -Id 'A5'
            $result[0].Status | Should -Be 'Warning'
        }
        It 'warns when the policy skips trusted locations' {
            $snapshot = Get-TestSnapshot
            (Get-TestMfaPolicy -Snapshot $snapshot).conditions.locations = [pscustomobject]@{ includeLocations = @('All'); excludeLocations = @('AllTrusted') }
            $result = Get-TestResult -Snapshot $snapshot -Id 'A5'
            $result[0].Status | Should -Be 'Warning'
        }
        It 'warns when another control is accepted in place of multi-factor sign-in' {
            $snapshot = Get-TestSnapshot
            (Get-TestMfaPolicy -Snapshot $snapshot).grantControls.builtInControls = @('mfa', 'compliantDevice')
            $result = Get-TestResult -Snapshot $snapshot -Id 'A5'
            $result[0].Status | Should -Be 'Warning'
        }
        It 'is NotAvailable when Conditional Access could not be read and security defaults are off' {
            $snapshot = Get-TestSnapshot
            Set-TestSectionUnavailable -Snapshot $snapshot -Name 'conditionalAccess'
            $result = Get-TestResult -Snapshot $snapshot -Id 'A5'
            $result[0].Status | Should -Be 'NotAvailable'
        }
    }

    Context 'Check 6. Text-message codes' {
        It 'passes when text messages are off and a stronger method is on' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot) -Id 'A6'
            $result[0].Status | Should -Be 'Pass'
        }
        It 'fails when text messages are enabled' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot -Name 'poor-tenant') -Id 'A6'
            $result[0].Status | Should -Be 'Fail'
        }
        It 'fails when no stronger method is enabled' {
            $snapshot = Get-TestSnapshot
            foreach ($method in $snapshot.sections.authenticationMethodsPolicy.data.methods) {
                if ($method.id -eq 'Fido2' -or $method.id -eq 'MicrosoftAuthenticator') { $method.state = 'disabled' }
            }
            $result = Get-TestResult -Snapshot $snapshot -Id 'A6'
            $result[0].Status | Should -Be 'Fail'
        }
        It 'warns when voice calls are still enabled' {
            $snapshot = Get-TestSnapshot
            foreach ($method in $snapshot.sections.authenticationMethodsPolicy.data.methods) {
                if ($method.id -eq 'Voice') { $method.state = 'enabled' }
            }
            $result = Get-TestResult -Snapshot $snapshot -Id 'A6'
            $result[0].Status | Should -Be 'Warning'
        }
        It 'still evaluates when the registration report needs a licence' {
            $snapshot = Get-TestSnapshot
            Set-TestSectionUnavailable -Snapshot $snapshot -Name 'userRegistrationDetails' -Reason 'The tenant licence does not include this data.'
            $result = Get-TestResult -Snapshot $snapshot -Id 'A6'
            $result[0].Status | Should -Be 'Pass'
            $result[0].Licence | Should -Match 'P1'
        }
    }

    Context 'Check 7. Older sign-in methods' {
        It 'passes with an enabled blocking policy' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot) -Id 'A7'
            $result[0].Status | Should -Be 'Pass'
            $result[0].CisReference | Should -Be 'CIS 5.2.2.3'
        }
        It 'fails with no blocking policy' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot -Name 'poor-tenant') -Id 'A7'
            $result[0].Status | Should -Be 'Fail'
        }
        It 'fails when only one kind of older client is blocked' {
            $snapshot = Get-TestSnapshot
            (Get-TestBlockPolicy -Snapshot $snapshot).conditions.clientAppTypes = @('exchangeActiveSync')
            $result = Get-TestResult -Snapshot $snapshot -Id 'A7'
            $result[0].Status | Should -Be 'Fail'
        }
        It 'passes when security defaults are on' {
            $snapshot = Get-TestSnapshot -Name 'poor-tenant'
            $snapshot.sections.securityDefaults.data.isEnabled = $true
            $result = Get-TestResult -Snapshot $snapshot -Id 'A7'
            $result[0].Status | Should -Be 'Pass'
        }
        It 'warns when the logs still show a successful sign-in with an older method' {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.signIns.data.items = @($snapshot.sections.signIns.data.items) + [pscustomobject]@{
                createdDateTime = '2026-11-27T10:00:00Z'; userPrincipalName = 'scanner@example.com'; appDisplayName = 'Office 365 Exchange Online'
                clientAppUsed = 'Authenticated SMTP'; ipAddress = '192.0.2.50'; country = 'GB'; errorCode = '0'
            }
            $result = Get-TestResult -Snapshot $snapshot -Id 'A7'
            $result[0].Status | Should -Be 'Warning'
        }
    }

    Context 'Check 8. Sign-in logs' {
        It 'is Manual with a summary when logs were read' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot) -Id 'A8'
            $result[0].Status | Should -Be 'Manual'
            ($result[0].Evidence -join ' ') | Should -Match 'Interactive sign-ins read: 3\. Failed: 1\.'
        }
        It 'is NotAvailable with a licence note when logs could not be read' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot -Name 'poor-tenant') -Id 'A8'
            $result[0].Status | Should -Be 'NotAvailable'
            $result[0].Licence | Should -Match 'P1'
        }
    }
}

Describe 'Group B. Applications' {

    Context 'Check 9. Applications listed' {
        It 'is Manual and lists each application with its permissions' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot -Name 'poor-tenant') -Id 'B9'
            $result[0].Status | Should -Be 'Manual'
            ($result[0].Evidence -join ' ') | Should -Match 'Old Mail Migration: application permissions: Mail\.ReadWrite'
        }
        It 'is NotAvailable when applications could not be read' {
            $snapshot = Get-TestSnapshot
            Set-TestSectionUnavailable -Snapshot $snapshot -Name 'applications', 'servicePrincipals'
            $result = Get-TestResult -Snapshot $snapshot -Id 'B9'
            $result[0].Status | Should -Be 'NotAvailable'
        }
    }

    Context 'Check 10. Unused applications' {
        It 'passes when every application signed in recently' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot) -Id 'B10'
            $result[0].Status | Should -Be 'Pass'
        }
        It 'warns when an application has not signed in for a long time' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot -Name 'poor-tenant') -Id 'B10'
            $result[0].Status | Should -Be 'Warning'
            ($result[0].Evidence -join ' ') | Should -Match 'Old Mail Migration: last sign-in 2023-02-01'
            ($result[0].Evidence -join ' ') | Should -Not -Match 'Calendar Helper: '
        }
        It 'warns when an old application has no sign-in recorded' {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.servicePrincipalSignInActivity.data = @()
            $result = Get-TestResult -Snapshot $snapshot -Id 'B10'
            $result[0].Status | Should -Be 'Warning'
        }
        It 'does not flag an application created recently' {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.servicePrincipalSignInActivity.data = @()
            $snapshot.sections.servicePrincipals.data.items[0].createdDateTime = '2026-11-01T00:00:00Z'
            $result = Get-TestResult -Snapshot $snapshot -Id 'B10'
            $result[0].Status | Should -Be 'Pass'
        }
        It 'is NotAvailable with a licence note when activity could not be read' {
            $snapshot = Get-TestSnapshot
            Set-TestSectionUnavailable -Snapshot $snapshot -Name 'servicePrincipalSignInActivity' -Reason 'The tenant licence does not include this data.'
            $result = Get-TestResult -Snapshot $snapshot -Id 'B10'
            $result[0].Status | Should -Be 'NotAvailable'
            $result[0].Licence | Should -Match 'P1'
        }
    }

    Context 'Check 11. Application permissions' {
        It 'is Manual when no broad permission is found' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot) -Id 'B11'
            $result[0].Status | Should -Be 'Manual'
        }
        It 'warns when an application holds a broad permission' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot -Name 'poor-tenant') -Id 'B11'
            $result[0].Status | Should -Be 'Warning'
            ($result[0].Evidence -join ' ') | Should -Match 'full_access_as_app'
        }
        It 'does not flag a broad permission that one user gave for themselves' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot -Name 'poor-tenant') -Id 'B11'
            ($result[0].Evidence -join ' ') | Should -Not -Match 'Calendar Helper'
        }
    }

    Context 'Check 12. User consent' {
        It 'passes when users cannot consent' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot) -Id 'B12'
            $result[0].Status | Should -Be 'Pass'
        }
        It 'fails when users can consent to any application' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot -Name 'poor-tenant') -Id 'B12'
            $result[0].Status | Should -Be 'Fail'
        }
        It 'warns when users can consent to some applications' {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.authorizationPolicy.data.permissionGrantPoliciesAssigned = @('ManagePermissionGrantsForSelf.microsoft-user-default-low')
            $result = Get-TestResult -Snapshot $snapshot -Id 'B12'
            $result[0].Status | Should -Be 'Warning'
        }
    }
}

Describe 'Group C. Mail' {

    Context 'Check 13. SPF' {
        It 'passes with one record ending in -all' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot) -Id 'C13'
            $result[0].Status | Should -Be 'Pass'
        }
        It 'fails with no SPF record' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot -Name 'poor-tenant') -Id 'C13'
            $result[0].Status | Should -Be 'Fail'
        }
        It 'gives <Expected> for the record <Record>' -ForEach @(
            @{ Record = 'v=spf1 include:spf.protection.outlook.com ~all'; Expected = 'Pass' }
            @{ Record = 'v=spf1 include:spf.protection.outlook.com ?all'; Expected = 'Warning' }
            @{ Record = 'v=spf1 include:spf.protection.outlook.com'; Expected = 'Warning' }
            @{ Record = 'v=spf1 +all'; Expected = 'Fail' }
            @{ Record = 'v=spf1 all'; Expected = 'Fail' }
            @{ Record = 'v=spf1 redirect=_spf.example.net'; Expected = 'Pass' }
        ) {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.dns.data[0].spf.records = @($Record)
            $result = Get-TestResult -Snapshot $snapshot -Id 'C13'
            $result[0].Status | Should -Be $Expected
        }
        It 'fails with two SPF records' {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.dns.data[0].spf.records = @('v=spf1 -all', 'v=spf1 include:spf.protection.outlook.com -all')
            $result = Get-TestResult -Snapshot $snapshot -Id 'C13'
            $result[0].Status | Should -Be 'Fail'
        }
        It 'is NotAvailable when DNS was skipped' {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.dns = [pscustomobject]@{ status = 'Skipped'; reason = 'DNS lookups were skipped with -SkipDns.'; data = $null }
            foreach ($id in @('C13', 'C14', 'C15')) {
                $result = Get-TestResult -Snapshot $snapshot -Id $id
                $result[0].Status | Should -Be 'NotAvailable'
                $result[0].Detail | Should -Match 'SkipDns'
            }
        }
        It 'is NotAvailable when the lookup failed' {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.dns.data[0].spf.records = @()
            $snapshot.sections.dns.data[0].spf.error = 'The DNS server did not answer.'
            $result = Get-TestResult -Snapshot $snapshot -Id 'C13'
            $result[0].Status | Should -Be 'NotAvailable'
        }
        It 'reports the worst domain when there is more than one' {
            $snapshot = Get-TestSnapshot
            $second = $snapshot.sections.dns.data[0] | ConvertTo-Json -Depth 6 | ConvertFrom-Json
            $second.domain = 'example.net'
            $second.spf.records = @()
            $snapshot.sections.dns.data = @($snapshot.sections.dns.data) + $second
            $result = Get-TestResult -Snapshot $snapshot -Id 'C13'
            $result[0].Status | Should -Be 'Fail'
            $result[0].Evidence | Should -HaveCount 2
        }
    }

    Context 'Check 14. DKIM' {
        It 'passes when both selectors publish a key' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot) -Id 'C14'
            $result[0].Status | Should -Be 'Pass'
        }
        It 'fails when no selector is found' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot -Name 'poor-tenant') -Id 'C14'
            $result[0].Status | Should -Be 'Fail'
        }
        It 'warns when only one selector publishes a key' {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.dns.data[0].dkim[1].records = @()
            $snapshot.sections.dns.data[0].dkim[1].cname = ''
            $result = Get-TestResult -Snapshot $snapshot -Id 'C14'
            $result[0].Status | Should -Be 'Warning'
        }
        It 'fails when signing is switched off in Exchange Online' {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.exoDkim.data[0].enabled = $false
            $result = Get-TestResult -Snapshot $snapshot -Id 'C14'
            $result[0].Status | Should -Be 'Fail'
        }
        It 'fails when a CNAME exists but no key is behind it' {
            $snapshot = Get-TestSnapshot
            foreach ($selector in $snapshot.sections.dns.data[0].dkim) { $selector.records = @() }
            Set-TestSectionUnavailable -Snapshot $snapshot -Name 'exoDkim'
            $result = Get-TestResult -Snapshot $snapshot -Id 'C14'
            $result[0].Status | Should -Be 'Fail'
            ($result[0].Evidence -join ' ') | Should -Match 'no key is published'
        }
    }

    Context 'Check 15. DMARC' {
        It 'passes with p=reject' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot) -Id 'C15'
            $result[0].Status | Should -Be 'Pass'
        }
        It 'fails with no DMARC record' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot -Name 'poor-tenant') -Id 'C15'
            $result[0].Status | Should -Be 'Fail'
        }
        It 'gives <Expected> for the record <Record>' -ForEach @(
            @{ Record = 'v=DMARC1; p=none; rua=mailto:dmarc@example.com'; Expected = 'Warning' }
            @{ Record = 'v=DMARC1; p=quarantine; rua=mailto:dmarc@example.com'; Expected = 'Warning' }
            @{ Record = 'v=DMARC1; p=reject; pct=50; rua=mailto:dmarc@example.com'; Expected = 'Warning' }
            @{ Record = 'v=DMARC1; p=reject; sp=none; rua=mailto:dmarc@example.com'; Expected = 'Warning' }
            @{ Record = 'v=DMARC1;p=REJECT'; Expected = 'Pass' }
            @{ Record = 'v=DMARC1; rua=mailto:dmarc@example.com'; Expected = 'Fail' }
        ) {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.dns.data[0].dmarc.records = @($Record)
            $result = Get-TestResult -Snapshot $snapshot -Id 'C15'
            $result[0].Status | Should -Be $Expected
        }
        It 'fails with two DMARC records' {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.dns.data[0].dmarc.records = @('v=DMARC1; p=reject', 'v=DMARC1; p=none')
            $result = Get-TestResult -Snapshot $snapshot -Id 'C15'
            $result[0].Status | Should -Be 'Fail'
        }
    }

    Context 'Check 16. Forwarding' {
        It 'passes when no forwarding is found' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot) -Id 'C16'
            $result[0].Status | Should -Be 'Pass'
        }
        It 'warns when mail is forwarded outside the business' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot -Name 'poor-tenant') -Id 'C16'
            $result[0].Status | Should -Be 'Warning'
            $evidence = $result[0].Evidence -join ' '
            $evidence | Should -Match 'cara\.private@example\.net'
            $evidence | Should -Match 'collector@example\.net'
            $evidence | Should -Match 'Forwarding to an address outside the business: 2\.'
        }
        It 'is Manual when mail is forwarded inside the business only' {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.exoMailboxes.data[0].forwardingSmtpAddress = 'smtp:ben@example.com'
            $result = Get-TestResult -Snapshot $snapshot -Id 'C16'
            $result[0].Status | Should -Be 'Manual'
        }
        It 'warns when a transport rule copies mail outside the business' {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.exoTransportRules.data = @([pscustomobject]@{ name = 'Copy all'; state = 'Enabled'; targets = @('copy@example.net') })
            $result = Get-TestResult -Snapshot $snapshot -Id 'C16'
            $result[0].Status | Should -Be 'Warning'
        }
        It 'is NotAvailable when inbox rules could not be read and nothing else was found' {
            $snapshot = Get-TestSnapshot
            Set-TestSectionUnavailable -Snapshot $snapshot -Name 'exoInboxRules'
            $result = Get-TestResult -Snapshot $snapshot -Id 'C16'
            $result[0].Status | Should -Be 'NotAvailable'
        }
        It 'is NotAvailable when Exchange Online was skipped' {
            $snapshot = Get-TestSnapshot
            foreach ($name in @('exoAcceptedDomains', 'exoOrganizationConfig', 'exoMailboxes', 'exoInboxRules', 'exoTransportRules', 'exoOutboundSpam', 'exoAuditBypass', 'exoDkim', 'exoAntiPhish', 'exoSafeLinks')) {
                $snapshot.sections.$name = [pscustomobject]@{ status = 'Skipped'; reason = 'Exchange Online was skipped with -SkipExchange.'; data = $null }
            }
            foreach ($id in @('C16', 'C17', 'C18')) {
                $result = Get-TestResult -Snapshot $snapshot -Id $id
                $result[0].Status | Should -Be 'NotAvailable'
                $result[0].Detail | Should -Match 'SkipExchange'
            }
        }
    }

    Context 'Check 17. Mailbox auditing' {
        It 'passes when auditing is on' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot) -Id 'C17'
            $result[0].Status | Should -Be 'Pass'
        }
        It 'fails when auditing is switched off for the organisation' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot -Name 'poor-tenant') -Id 'C17'
            $result[0].Status | Should -Be 'Fail'
        }
        It 'warns when one mailbox has auditing switched off' {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.exoMailboxes.data[1].auditEnabled = $false
            $result = Get-TestResult -Snapshot $snapshot -Id 'C17'
            $result[0].Status | Should -Be 'Warning'
        }
        It 'warns when an account bypasses auditing' {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.exoAuditBypass.data = @('svc-archive')
            $result = Get-TestResult -Snapshot $snapshot -Id 'C17'
            $result[0].Status | Should -Be 'Warning'
        }
    }

    Context 'Check 18. Anti-phishing and link protection' {
        It 'is Manual when the settings are listed and nothing stands out' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot) -Id 'C18'
            $result[0].Status | Should -Be 'Manual'
            $result[0].CisReference | Should -Be 'CIS 2.1'
        }
        It 'warns when spoof intelligence is off' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot -Name 'poor-tenant') -Id 'C18'
            $result[0].Status | Should -Be 'Warning'
            $result[0].Licence | Should -Match 'Defender for Office 365'
        }
        It 'warns when Safe Links is available but covers no email' {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.exoSafeLinks.data.policies = @()
            $result = Get-TestResult -Snapshot $snapshot -Id 'C18'
            $result[0].Status | Should -Be 'Warning'
        }
        It 'never passes' {
            foreach ($name in @('good-tenant', 'poor-tenant')) {
                $result = Get-TestResult -Snapshot (Get-TestSnapshot -Name $name) -Id 'C18'
                $result[0].Status | Should -Not -Be 'Pass'
            }
        }
    }
}

Describe 'Group D. Backup and recovery' {
    It 'reports check <_> as Manual with what to verify' -ForEach @('D19', 'D20', 'D21', 'D22', 'D23', 'D24') {
        foreach ($name in @('good-tenant', 'poor-tenant')) {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot -Name $name) -Id $_
            $result[0].Status | Should -Be 'Manual'
            $result[0].Detail | Should -Match 'The tool cannot check this\. \S+'
            $result[0].CisReference | Should -BeNullOrEmpty
        }
    }
}
