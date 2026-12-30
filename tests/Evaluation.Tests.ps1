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
        It 'says once, calmly, when the account that made the read is a Global Administrator' {
            $snapshot = Get-TestSnapshot
            # The case of the letters may differ between the session and the directory.
            $snapshot | Add-Member -NotePropertyName signedInAs -NotePropertyValue 'ADA@example.com' -Force
            $result = Get-TestResult -Snapshot $snapshot -Id 'A1'
            $result[0].Status | Should -Be 'Pass'
            $line = @($result[0].Evidence | Where-Object { $_ -match 'made this read' })
            $line | Should -HaveCount 1
            $line[0] | Should -BeExactly 'The account that made this read, ADA@example.com, is one of these Global Administrators. The read needs only read access. The Global Reader role is enough for everything except the inbox rules of check 16, as Microsoft documents. We have not tested this.'
        }
        It 'says nothing about the reading account when it is <Case>' -ForEach @(
            @{ Case = 'not a Global Administrator'; Reader = 'reader@example.com' }
            @{ Case = 'not recorded'; Reader = '' }
        ) {
            $snapshot = Get-TestSnapshot
            $snapshot | Add-Member -NotePropertyName signedInAs -NotePropertyValue $Reader -Force
            $result = Get-TestResult -Snapshot $snapshot -Id 'A1'
            ($result[0].Evidence -join ' ') | Should -Not -Match 'made this read|Global Reader'
        }
        It 'does not count an eligible assignment as the reading account holding the role' {
            $snapshot = Get-TestSnapshot
            $snapshot | Add-Member -NotePropertyName signedInAs -NotePropertyValue 'ada@example.com' -Force
            foreach ($row in @($snapshot.sections.roleAssignments.data.assignments | Where-Object { $_.principalUpn -eq 'ada@example.com' })) { $row.assignmentType = 'Eligible' }
            $result = Get-TestResult -Snapshot $snapshot -Id 'A1'
            ($result[0].Evidence -join ' ') | Should -Not -Match 'made this read'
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
        It 'says in words when a role has an ID and no name' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot -Name 'poor-tenant') -Id 'A2'
            $text = $result[0].Evidence -join "`n"
            $text | Should -Match 'A role that Microsoft Graph gives no name for \(ID ffffffff\): Example Portal Service \[Microsoft service\]'
            $text | Should -Not -Match 'ffffffff-0000-0000-0000-00000000000f'
        }
        It 'lists a role held by a Microsoft service apart, and does not count it' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot -Name 'poor-tenant') -Id 'A2'
            $result[0].Evidence[0] | Should -Be 'Other admin roles held by people, groups or applications of this tenant: 2. Assignments: 2.'
            ($result[0].Evidence -join "`n") | Should -Match "Roles held by Microsoft's own services: 2\."
            ($result[0].Evidence -join "`n") | Should -Match 'Directory Readers: Example Sync Service \[Microsoft service\]'
        }
        It 'counts a role held by an application that is not Microsoft''s' {
            $snapshot = Get-TestSnapshot -Name 'poor-tenant'
            $row = @($snapshot.sections.roleAssignments.data.assignments | Where-Object { $_.roleName -eq 'Directory Readers' })[0]
            $row.principalId = 'dddddddd-0000-0000-0000-000000000002'
            $row.principalDisplayName = 'Old Mail Migration'
            $result = Get-TestResult -Snapshot $snapshot -Id 'A2'
            $result[0].Evidence[0] | Should -Match 'of this tenant: 3\. Assignments: 3\.'
            ($result[0].Evidence -join "`n") | Should -Match 'Directory Readers: Old Mail Migration \[active, application\]'
        }
        It 'uses what a newer snapshot says about who owns the application' {
            $snapshot = Get-TestSnapshot -Name 'poor-tenant'
            $row = @($snapshot.sections.roleAssignments.data.assignments | Where-Object { $_.roleName -eq 'Directory Readers' })[0]
            $row | Add-Member -NotePropertyName principalIsMicrosoft -NotePropertyValue $false
            $result = Get-TestResult -Snapshot $snapshot -Id 'A2'
            $result[0].Evidence[0] | Should -Match 'of this tenant: 3\. Assignments: 3\.'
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

    Context 'Check 4. The accounts that were counted' {
        It 'lists the cloud-only Global Administrators it counted, and how many are on the onmicrosoft.com domain' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot) -Id 'A4'
            $evidence = @($result[0].Evidence)
            $evidence[0] | Should -Be 'Cloud-only users with an active Global Administrator assignment: 2.'
            $evidence[1] | Should -Be 'Ada Example (ada@example.com) [active]'
            $evidence[2] | Should -Be 'Emergency Access (emergency@contoso.onmicrosoft.com) [active]'
            $evidence[3] | Should -Be "Of these, signing in on the tenant's onmicrosoft.com domain: 1."
        }
        It 'judges nothing from the name of an account' {
            $snapshot = Get-TestSnapshot
            foreach ($row in @($snapshot.sections.roleAssignments.data.assignments | Where-Object { $_.principalUpn -eq 'emergency@contoso.onmicrosoft.com' })) { $row.principalDisplayName = 'Sam Example' }
            $before = Get-TestResult -Snapshot (Get-TestSnapshot) -Id 'A4'
            $after = Get-TestResult -Snapshot $snapshot -Id 'A4'
            $after[0].Status | Should -Be $before[0].Status
            $after[0].Detail | Should -Be $before[0].Detail
            (@($after[0].Evidence) -join ' ') | Should -Not -Match '(?i)break.?glass|looks like an emergency account by name'
        }
        It 'lists the accounts also when no policy could be looked at' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot -Name 'poor-tenant') -Id 'A4'
            $evidence = @($result[0].Evidence)
            $evidence[0] | Should -Match '^Cloud-only users with an active Global Administrator assignment: 1\.'
            $evidence[1] | Should -Match '^Cara Example \(cara@example\.org\) \[active\]$'
            $evidence[2] | Should -Be "Of these, signing in on the tenant's onmicrosoft.com domain: 0."
        }
    }

    Context 'Check 5. Multi-factor sign-in' {
        It 'passes with an enabled policy for all users and all apps' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot) -Id 'A5'
            $result[0].Status | Should -Be 'Pass'
            ($result[0].Evidence -join ' ') | Should -Match 'excludes 1 user(,|\.|\)|$| )'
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
        It 'uses plain names for the methods, and says what the state of the move means' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot -Name 'poor-tenant') -Id 'A6'
            $text = $result[0].Evidence -join "`n"
            $text | Should -Match 'Text-message codes \(SMS\): enabled\.'
            $text | Should -Match 'Passkeys \(FIDO2 security keys\): disabled\.'
            $text | Should -Match 'Move from the older method settings: not started\. The older multi-factor'
            $text | Should -Not -Match '(?m)^(Sms|Fido2|Voice|MicrosoftAuthenticator):'
            $text | Should -Not -Match 'preMigration'
        }
        It 'explains a move that is in progress' {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.authenticationMethodsPolicy.data.policyMigrationState = 'migrationInProgress'
            $result = Get-TestResult -Snapshot $snapshot -Id 'A6'
            $result[0].Status | Should -Be 'Warning'
            ($result[0].Evidence -join "`n") | Should -Match 'in progress\. The older multi-factor and password reset settings still apply'
            ($result[0].Evidence -join "`n") | Should -Not -Match 'migrationInProgress'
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

        # Microsoft: "Don't disable methods for your organization if you're using
        # security defaults. Disabling methods might lead to locking yourself out
        # of your tenant."
        # https://learn.microsoft.com/en-us/entra/fundamentals/security-defaults
        It 'does not say to switch <Weak> off when security defaults are <Defaults>, in <Language>' -ForEach @(
            foreach ($language in @('en', 'fr', 'ar')) {
                foreach ($weak in @('Sms', 'Voice', 'the older settings')) {
                    foreach ($defaults in @('on', 'not read', 'of no known state')) { @{ Weak = $weak; Defaults = $defaults; Language = $language } }
                }
            }
        ) {
            $snapshot = Get-TestSnapshot
            if ($Weak -eq 'the older settings') { $snapshot.sections.authenticationMethodsPolicy.data.policyMigrationState = 'migrationInProgress' }
            else { @($snapshot.sections.authenticationMethodsPolicy.data.methods | Where-Object { $_.id -eq $Weak })[0].state = 'enabled' }
            switch ($Defaults) {
                'on' { $snapshot.sections.securityDefaults.data.isEnabled = $true }
                'not read' { Set-TestSectionUnavailable -Snapshot $snapshot -Name 'securityDefaults' }
                default { $snapshot.sections.securityDefaults.data.isEnabled = $null }
            }
            $result = @(Test-M365Checklist -Snapshot $snapshot -Language $Language | Where-Object { $_.Id -eq 'A6' })[0]
            $id = 'a6.next.defaultsNotRead'
            if ($Defaults -eq 'on') { $id = 'a6.next.defaultsOn' }
            # With security defaults on, and the app on for everyone, all is done that
            # Microsoft asks for. A person then checks who has registered it.
            $result.Status | Should -BeExactly $(if ($Defaults -eq 'on') { 'Manual' } else { 'Warning' })
            $result.Messages.NextStep.Id | Should -BeExactly $id
            $result.NextStep | Should -BeExactly (& (Get-Module -Name M365ChecklistReader) { param($i, $l) Get-Text -Id $i -Language $l } $id $Language)
            @($result.Messages.Finding | ForEach-Object { $_.Id }) | Should -Be @($id.Replace('.next.', $(if ($Defaults -eq 'on') { '.manual.' } else { '.warning.' })))
        }
        It 'says in plain words to leave every method on while security defaults are on' {
            $snapshot = Get-TestSnapshot -Name 'poor-tenant'
            $snapshot.sections.securityDefaults.data.isEnabled = $true
            $result = @(Get-TestResult -Snapshot $snapshot -Id 'A6')[0]
            $result.NextStep | Should -Match '^Do not switch any sign-in method off while security defaults are on\.'
            $result.Finding | Should -Match 'leave every method on while they are\. So there is nothing to switch off'
            $result.Evidence | Should -Contain 'Security defaults are on.'
            "$($result.Finding) $($result.NextStep)" | Should -Not -Match 'then switch'
        }
        It 'moves people and tests the emergency account before anything is switched off, with security defaults off' {
            $result = @(Get-TestResult -Snapshot (Get-TestSnapshot -Name 'poor-tenant') -Id 'A6')[0]
            $result.Status | Should -BeExactly 'Fail'
            $result.Evidence | Should -Contain 'Security defaults are off.'
            foreach ($text in @($result.Finding, $result.NextStep)) {
                $text | Should -Match '(?s)Move people .*emergency account.*[Ss]witch text.*only if security defaults will stay off'
            }
        }
        It 'says to switch a stronger method on first when there is none, whatever the state of security defaults' {
            foreach ($enabled in @($true, $false)) {
                $snapshot = Get-TestSnapshot -Name 'poor-tenant'
                $snapshot.sections.securityDefaults.data.isEnabled = $enabled
                @($snapshot.sections.authenticationMethodsPolicy.data.methods | Where-Object { $_.id -eq 'MicrosoftAuthenticator' })[0].state = 'disabled'
                $result = @(Get-TestResult -Snapshot $snapshot -Id 'A6')[0]
                $result.Status | Should -BeExactly 'Fail'
                $result.NextStep | Should -Match '^Switch the authenticator app or passkeys on\.'
                $result.NextStep | Should -Match 'Switch nothing off\.'
                $result.NextStep | Should -Match 'If security defaults are on, choose the authenticator app'
                "$($result.Finding) $($result.NextStep)" | Should -Not -Match 'until|before any other method is switched off'
            }
        }
        It 'gives the dates on which Microsoft retires its own codes, only where such codes are on' {
            $poor = @(Get-TestResult -Snapshot (Get-TestSnapshot -Name 'poor-tenant') -Id 'A6')[0]
            $poor.ToConfirm | Should -Match '1 February 2027'
            $poor.ToConfirm | Should -Match '1 July 2027 for Global Administrators and external users'
            @(Get-TestResult -Snapshot (Get-TestSnapshot) -Id 'A6')[0].ToConfirm | Should -BeExactly ''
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

    Context 'Check 7. The order of the evidence' {
        It 'puts the fact the status rests on first, and what the logs add last' {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.securityDefaults.data.isEnabled = $true
            $snapshot.sections.signIns = [pscustomobject]@{ status = 'Unavailable'; reason = 'The tenant licence does not include this data. Microsoft Entra ID P1 or P2 is needed.'; data = $null; code = 'Licence' }
            $result = Get-TestResult -Snapshot $snapshot -Id 'A7'
            $result[0].Status | Should -Be 'Pass'
            $evidence = @($result[0].Evidence)
            $evidence[0] | Should -Be 'Security defaults are on.'
            $evidence[-1] | Should -Match '^Sign-in logs were not read, so the tool could not look for sign-ins with an older method\.'
        }
        It 'keeps the same order when the logs were read' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot) -Id 'A7'
            $evidence = @($result[0].Evidence)
            $evidence[0] | Should -Not -Match 'Sign-ins with an older method'
            $evidence[-1] | Should -Match '^Interactive sign-ins with an older method in the logs read: \d+, of which successful: \d+\. Sign-ins that are not interactive are not read\.$'
        }
    }

    Context 'Check 8. Sign-in logs' {
        It 'is Manual with a summary when logs were read' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot) -Id 'A8'
            $result[0].Status | Should -Be 'Manual'
            ($result[0].Evidence -join ' ') | Should -Match 'Interactive sign-ins read: 3\. Ended with an error code: 1\.'
        }
        It 'is NotAvailable with a licence note when logs could not be read' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot -Name 'poor-tenant') -Id 'A8'
            $result[0].Status | Should -Be 'NotAvailable'
            $result[0].Licence | Should -Match 'P1'
        }
    }

    Context 'Checks 6 to 8. What the service said stays out of the results' {
        It 'gives the plain reason only for check <_>, from a snapshot that still holds the raw text' -ForEach @('A6', 'A7', 'A8') {
            # The poor fixture keeps the old shape: the reason ends in what the service sent, cut short.
            $snapshot = Get-TestSnapshot -Name 'poor-tenant'
            $snapshot.sections.signIns.reason | Should -Match 'HTTP/1\.1 403 Forbidden'
            $result = (Get-TestResult -Snapshot $snapshot -Id $_)[0]
            $text = (@($result.Evidence) + $result.Detail) -join "`n"
            $text | Should -Match 'The tenant licence does not include this data\. Microsoft Entra ID P1 or P2 is needed\.'
            $text | Should -Not -Match 'Service message'
            $text | Should -Not -Match 'Response status code'
            $text | Should -Not -Match 'HTTP/1\.1'
            $text | Should -Not -Match 'graph\.microsoft\.com'
            $text | Should -Not -Match '\.\.\.'
        }
        It 'uses the code of a newer snapshot and never its service message' {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.signIns = [pscustomobject]@{ status = 'Unavailable'; reason = 'The read failed.'; data = $null; code = 'Failed'; serviceMessage = 'GET https://graph.example.org/x HTTP/1.1 500' }
            $result = (Get-TestResult -Snapshot $snapshot -Id 'A8')[0]
            $result.Detail | Should -Match 'The read failed\. Run the read again'
            $result.Detail | Should -Not -Match 'HTTP/1\.1'
        }
    }
}

Describe 'Group B. Applications' {

    Context 'Check 9. Applications listed' {
        It 'is Manual and lists each application with its permissions' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot -Name 'poor-tenant') -Id 'B9'
            $result[0].Status | Should -Be 'Manual'
            ($result[0].Evidence -join ' ') | Should -Match 'Old Mail Migration \(ID cccccccc\): application permissions on Microsoft Graph: Mail\.ReadWrite'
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
            ($result[0].Evidence -join ' ') | Should -Match 'Old Mail Migration \(ID cccccccc\): last sign-in 1 February 2023'
            ($result[0].Evidence -join ' ') | Should -Not -Match 'Calendar Helper \(ID \w+\): '
        }
        It 'warns when an old application has no sign-in recorded' {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.servicePrincipalSignInActivity.data = @(Get-TestOtherAppActivity)
            $result = Get-TestResult -Snapshot $snapshot -Id 'B10'
            $result[0].Status | Should -Be 'Warning'
            ($result[0].Evidence -join ' ') | Should -Match 'Invoice Sync \(ID cccccccc\): no sign-in recorded'
        }
        It 'does not flag an application created recently' {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.servicePrincipalSignInActivity.data = @(Get-TestOtherAppActivity)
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

    Context 'Check 10. A sign-in activity report that cannot support the check' {
        It 'does not warn when the whole report is out of date' {
            # The shape of a tenant without Microsoft Entra ID P1: the report is there, but it stopped months ago.
            $snapshot = Get-TestSnapshot -Name 'poor-tenant'
            foreach ($entry in $snapshot.sections.servicePrincipalSignInActivity.data) {
                if ((ConvertTo-TestDate $entry.lastSignInDateTime) -gt (ConvertTo-TestDate '2026-01-13T23:59:00Z')) { $entry.lastSignInDateTime = '2026-01-13T23:59:00Z' }
            }
            $result = Get-TestResult -Snapshot $snapshot -Id 'B10'
            $result[0].Status | Should -Be 'NotAvailable'
            $result[0].Detail | Should -Match 'out of date'
            $result[0].Detail | Should -Match 'cannot tell'
            ($result[0].Evidence -join ' ') | Should -Match 'Newest sign-in in the whole report, for any application: 13 January 2026\. The data was read on \d{1,2} [A-Z][a-z]+ \d{4}\.'
            ($result[0].Evidence -join ' ') | Should -Not -Match 'no sign-in recorded'
            ($result[0].Evidence -join ' ') | Should -Not -Match 'last sign-in 20'
        }
        It 'does not warn when the report is empty' {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.servicePrincipalSignInActivity.data = @()
            $result = Get-TestResult -Snapshot $snapshot -Id 'B10'
            $result[0].Status | Should -Be 'NotAvailable'
            $result[0].Detail | Should -Match 'no sign-in date for any application'
        }
        It 'uses the newest date of every kind of sign-in' {
            $snapshot = Get-TestSnapshot -Name 'poor-tenant'
            $old = @($snapshot.sections.servicePrincipalSignInActivity.data | Where-Object { $_.appId -eq 'cccccccc-0000-0000-0000-000000000002' })[0]
            $old | Add-Member -NotePropertyName applicationResourceSignInDateTime -NotePropertyValue '2026-11-28T06:00:00Z'
            $result = Get-TestResult -Snapshot $snapshot -Id 'B10'
            ($result[0].Evidence -join ' ') | Should -Not -Match 'Old Mail Migration \(ID cccccccc\): last sign-in'
        }
        It 'still counts a report whose newest date is a few weeks old' {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.servicePrincipalSignInActivity.data[0].lastSignInDateTime = '2026-11-05T06:00:00Z'
            $result = Get-TestResult -Snapshot $snapshot -Id 'B10'
            $result[0].Status | Should -Be 'Pass'
        }
    }

    Context 'Checks 9 to 11. Applications are named so that they can be told apart' {
        BeforeAll {
            $poor = Get-TestSnapshot -Name 'poor-tenant'
            $nine = (Get-TestResult -Snapshot $poor -Id 'B9')[0]
            $eleven = (Get-TestResult -Snapshot $poor -Id 'B11')[0]
            $nineText = $nine.Evidence -join "`n"
            $elevenText = $eleven.Evidence -join "`n"
        }

        It 'gives two applications with one name a different short ID' {
            $nineText | Should -Match 'Sales Connector \(ID cccccccc\)'
            $nineText | Should -Match 'Sales Connector \(ID cccc0005\)'
        }
        It 'names a permission once, under the resource it is on' {
            $line = @($nine.Evidence | Where-Object { $_ -like 'Sales Connector (ID cccc0005)*' })[0]
            $line | Should -Match 'application permissions on Microsoft Graph: Mail\.Send, User\.Read\.All;'
            $line | Should -Match 'application permissions on Office 365 Exchange Online: Mail\.Send, full_access_as_app'
            @([regex]::Matches($line, 'User\.Read\.All')).Count | Should -Be 1
        }
        It 'joins the grants of several users into one entry' {
            $line = @($nine.Evidence | Where-Object { $_ -like 'Calendar Helper*' })[0]
            $line | Should -Match 'for 2 users by each of them: Mail\.Read, offline_access\.'
            @([regex]::Matches($line, 'Mail\.Read')).Count | Should -Be 1
        }
        It 'says in words when a permission has an ID and no name' {
            $nineText | Should -Match 'a permission the resource no longer names \(ID eeeeeeee\)'
            $nineText | Should -Not -Match 'eeeeeeee-0000-0000-0000-00000000000e'
        }
        It 'never cuts a line short' {
            foreach ($line in @($nine.Evidence) + @($eleven.Evidence)) {
                $line | Should -Not -Match '\.\.\.$'
            }
            @($nine.Evidence | Where-Object { $_.Length -gt 500 }).Count | Should -BeGreaterThan 0
        }
        It 'puts the applications with no permissions into one line, with a count' {
            $line = @($nine.Evidence | Where-Object { $_ -like 'Applications with no permissions granted:*' })
            $line | Should -HaveCount 1
            $line[0] | Should -Match '^Applications with no permissions granted: 2\. '
            $line[0] | Should -Match 'Old Notes Tool \(ID cccc0006\)'
        }
        It 'marks a Microsoft application by its application ID, never by its name' {
            $elevenText | Should -Match '\[Microsoft application\. This tool signs in through it\.\] Microsoft Graph Command Line Tools \(ID 14d82eec\)'
            $elevenText | Should -Match '\[Microsoft application\] Graph Explorer \(ID de8bc8b5\)'
            # The same name on another application ID is not Microsoft's.
            $elevenText | Should -Match 'Microsoft Graph Explorer Helper \(ID cccc0008\): '
            $elevenText | Should -Not -Match 'Microsoft Graph Explorer Helper \(ID cccc0008\) \[Microsoft'
        }
        It 'still lists a Microsoft application that holds a broad permission for all users' {
            @($eleven.Evidence | Where-Object { $_ -like '*] Microsoft Graph Command Line Tools (ID *' })[0] | Should -Match 'Directory\.ReadWrite\.All'
            $eleven.Evidence[0] | Should -Match "Of these, Microsoft's own: 2\."
        }
        It 'leaves a Microsoft application out of the list of unused applications' {
            $ten = (Get-TestResult -Snapshot $poor -Id 'B10')[0]
            ($ten.Evidence -join ' ') | Should -Not -Match 'Graph Explorer'
        }
        It 'lists every application, however many there are' {
            $snapshot = Get-TestSnapshot -Name 'poor-tenant'
            $extra = foreach ($number in 1..40) {
                [pscustomobject]@{
                    id = "dddd$('{0:d4}' -f $number)-1111-0000-0000-000000000000"; appId = "aaaa$('{0:d4}' -f $number)-1111-0000-0000-000000000000"; displayName = "Made-up App $number"
                    servicePrincipalType = 'Application'; accountEnabled = $true; createdDateTime = '2022-01-01T00:00:00Z'; isMicrosoftOwned = $false
                    applicationPermissions = @([pscustomobject]@{ resource = 'Microsoft Graph'; permission = 'Mail.Read' }); delegatedPermissions = @()
                }
            }
            $snapshot.sections.servicePrincipals.data.items = @($snapshot.sections.servicePrincipals.data.items) + @($extra)
            foreach ($id in @('B9', 'B10', 'B11')) {
                $text = (Get-TestResult -Snapshot $snapshot -Id $id)[0].Evidence -join "`n"
                $text | Should -Match 'Made-up App 40 '
                $text | Should -Match 'Made-up App 1 '
                $text | Should -Not -Match 'more\. See the snapshot'
            }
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
        It 'lists a broad permission that one user gave for themselves apart from the tenant-wide ones' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot -Name 'poor-tenant') -Id 'B11'
            $evidence = @($result[0].Evidence)
            $start = [array]::IndexOf($evidence, @($evidence | Where-Object { $_ -match '^Applications with a broad permission that single users gave for themselves: \d+\.' })[0])
            $start | Should -BeGreaterThan 0
            (@($evidence[0..($start - 1)]) -join ' ') | Should -Not -Match 'Calendar Helper'
            (@($evidence[$start..($evidence.Count - 1)]) -join ' ') | Should -Match 'Calendar Helper'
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
        It 'says in plain words what each policy allows' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot -Name 'poor-tenant') -Id 'B12'
            $text = $result[0].Evidence -join "`n"
            $text | Should -Match 'User consent policies assigned: 3\.'
            $text | Should -Match 'Users may approve any application'
            $text | Should -Match 'A custom policy made in this tenant\. The tool cannot tell what it allows'
            $text | Should -Match "Policy 'example-consent-policy-v1'"
            $text | Should -Match 'A policy that Microsoft ships, which this tool does not know'
            $text | Should -Not -Match 'ManagePermissionGrantsFor'
            $text | Should -Match 'owner of a team or a chat approve an application for it: 1\.'
        }
        It 'warns when the only policy is a custom one it cannot interpret' {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.authorizationPolicy.data.permissionGrantPoliciesAssigned = @('ManagePermissionGrantsForSelf.example-consent-policy-v1')
            $result = Get-TestResult -Snapshot $snapshot -Id 'B12'
            $result[0].Status | Should -Be 'Warning'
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

    Context 'Check 12. The policy that Microsoft manages for mail applications' {
        It 'knows the policy under the spelling <_>' -ForEach @('microsoft-user-default-allow-consent-apps', 'microsoft-user-allow-default-consent-apps', 'microsoft-user-default-consent-apps', 'Microsoft-User-Default-Allow-Consent-Apps') {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.authorizationPolicy.data.permissionGrantPoliciesAssigned = @("ManagePermissionGrantsForSelf.$_")
            $result = Get-TestResult -Snapshot $snapshot -Id 'B12'
            $result[0].Status | Should -Be 'Warning'
            $text = @($result[0].Evidence) -join ' '
            $text | Should -Match 'A built-in policy that Microsoft manages\. Microsoft describes it as letting users approve popular mail applications for mail permissions, under conditions that Microsoft updates\.'
            $text | Should -Match ([regex]::Escape("(Microsoft policy '$_')"))
            $text | Should -Not -Match 'which this tool does not know|custom policy'
        }
        It 'still says so when Microsoft ships a policy that the tool does not know' {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.authorizationPolicy.data.permissionGrantPoliciesAssigned = @('ManagePermissionGrantsForSelf.microsoft-user-something-new')
            $result = Get-TestResult -Snapshot $snapshot -Id 'B12'
            (@($result[0].Evidence) -join ' ') | Should -Match 'which this tool does not know'
        }
    }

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
            @{ Record = 'v=spf1 redirect=_spf.example.net'; Expected = 'Manual' }
            @{ Record = 'v=spf1 ip4:0.0.0.0/0 -all'; Expected = 'Warning' }
            @{ Record = 'v=spf1 ip4:128.0.0.0/1 ip4:0.0.0.0/1 -all'; Expected = 'Warning' }
            @{ Record = 'v=spf1 ip6:::/0 ~all'; Expected = 'Warning' }
            @{ Record = 'v=spf1 a/0 -all'; Expected = 'Warning' }
            @{ Record = 'v=spf1 ip4:192.0.2.0/24 -all'; Expected = 'Pass' }
            @{ Record = 'v=spf1 +all include:spf.protection.outlook.com -all'; Expected = 'Fail' }
            @{ Record = 'v=spf1 all -all'; Expected = 'Fail' }
            @{ Record = 'v=spf1 redirect=_spf.example.net -all'; Expected = 'Pass' }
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
        # A second record makes receivers ignore both, so "publish a record" is
        # right only for a domain that has none.
        It 'says what to do for <Case>' -ForEach @(
            @{ Case = 'no record'; First = @(); Second = $null; Next = 'check.C15.next.Fail' }
            @{ Case = 'two records'; First = @('v=DMARC1; p=reject', 'v=DMARC1; p=none'); Second = $null; Next = 'c15.next.many' }
            @{ Case = 'a record with no policy'; First = @('v=DMARC1; rua=mailto:dmarc@example.com'); Second = $null; Next = 'c15.next.noPolicy' }
            @{ Case = 'two records on one domain and none on another'; First = @('v=DMARC1; p=reject', 'v=DMARC1; p=none'); Second = @(); Next = 'c15.next.mixed' }
            @{ Case = 'two records on one domain and a weak policy on another'; First = @('v=DMARC1; p=reject', 'v=DMARC1; p=none'); Second = @('v=DMARC1; p=none'); Next = 'c15.next.many' }
        ) {
            $snapshot = Get-TestSnapshot
            $domain = $snapshot.sections.dns.data[0]
            $domain.dmarc.records = $First
            if ($null -ne $Second) {
                $other = ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject $domain -Depth 10)
                $other.domain = 'example.org'
                $other.dmarc.records = $Second
                $snapshot.sections.dns.data = @($domain, $other)
            }
            $result = @(Get-TestResult -Snapshot $snapshot -Id 'C15')[0]
            $result.Status | Should -BeExactly 'Fail'
            $result.Messages.NextStep.Id | Should -BeExactly $Next
            if ($Next -ne 'check.C15.next.Fail') { $result.NextStep | Should -Not -Match '^Publish' }
        }
    }

    Context 'Check 16. Forwarding' {
        It 'leaves it to a person when no forwarding is found, because hidden rules are not read' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot) -Id 'C16'
            $result[0].Status | Should -Be 'Manual'
        }
        It 'warns when mail is forwarded outside the business' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot -Name 'poor-tenant') -Id 'C16'
            $result[0].Status | Should -Be 'Warning'
            $evidence = $result[0].Evidence -join ' '
            $evidence | Should -Match 'cara\.private@example\.net'
            $evidence | Should -Match 'collector@example\.net'
            $evidence | Should -Match 'Forwarding to an address outside the business: 3\.'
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
            foreach ($name in @('exoAcceptedDomains', 'exoOrganizationConfig', 'exoMailboxes', 'exoRecipients', 'exoInboxRules', 'exoTransportRules', 'exoOutboundSpam', 'exoAuditBypass', 'exoDkim', 'exoAntiPhish', 'exoSafeLinks')) {
                $snapshot.sections.$name = [pscustomobject]@{ status = 'Skipped'; reason = 'Exchange Online was skipped with -SkipExchange.'; data = $null }
            }
            foreach ($id in @('C16', 'C17', 'C18')) {
                $result = Get-TestResult -Snapshot $snapshot -Id $id
                $result[0].Status | Should -Be 'NotAvailable'
                $result[0].Detail | Should -Match 'SkipExchange'
            }
        }
    }

    Context 'Checks 14 and 16 to 18. A sign-in to Exchange Online that did not finish' {
        It 'says for check <_> that the sign-in did not finish, in the new words, from a snapshot in the old wording' -ForEach @('C16', 'C17', 'C18') {
            $snapshot = Get-TestSnapshot
            foreach ($name in @($snapshot.sections.PSObject.Properties.Name | Where-Object { $_ -like 'exo*' })) {
                $snapshot.sections.$name = [pscustomobject]@{ status = 'Skipped'; reason = 'Exchange Online could not be reached. The read failed. Message: User canceled authentication.'; data = $null }
            }
            $result = (Get-TestResult -Snapshot $snapshot -Id $_)[0]
            $result.Status | Should -Be 'NotAvailable'
            $result.Detail | Should -Match 'The sign-in to Exchange Online did not finish\. Microsoft''s sign-in window reported it as cancelled\.'
            $result.Detail | Should -Match 'Run the read again\. If it happens again, choose another sign-in method'
            $result.Detail | Should -Not -Match 'was cancelled before|finish the second sign-in'
            $result.Detail | Should -Not -Match 'could not be reached'
            $result.Detail | Should -Not -Match 'User canceled'
        }
        It 'says on check 14 why the signing configuration is missing, and what to try' {
            $snapshot = Get-TestSnapshot
            foreach ($name in @($snapshot.sections.PSObject.Properties.Name | Where-Object { $_ -like 'exo*' })) {
                $snapshot.sections.$name = [pscustomobject]@{ status = 'Skipped'; reason = 'The sign-in to Exchange Online did not finish.'; data = $null; code = 'SignInCancelled'; serviceMessage = 'User canceled authentication.' }
            }
            $result = (Get-TestResult -Snapshot $snapshot -Id 'C14')[0]
            $line = @($result.Evidence | Where-Object { $_ -match 'DKIM signing configuration was not read' })
            $line | Should -HaveCount 1
            $line[0] | Should -Match 'so only DNS was checked\. The sign-in to Exchange Online did not finish\. Microsoft''s sign-in window reported it as cancelled\.'
            $line[0] | Should -Match 'choose another sign-in method'
            $line[0] | Should -Not -Match 'User canceled'
        }
        It 'says that the step was skipped when it was skipped by choice' {
            $snapshot = Get-TestSnapshot
            foreach ($name in @($snapshot.sections.PSObject.Properties.Name | Where-Object { $_ -like 'exo*' })) {
                $snapshot.sections.$name = [pscustomobject]@{ status = 'Skipped'; reason = 'Exchange Online was skipped by choice.'; data = $null; code = 'Skipped' }
            }
            $result = (Get-TestResult -Snapshot $snapshot -Id 'C17')[0]
            $result.Detail | Should -Match 'Exchange Online was skipped by choice\. Run the read again without skipping this step\.'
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

Describe 'What the first complete read showed' {
    BeforeAll {
        . (Join-Path -Path $PSScriptRoot -ChildPath 'TestHelpers.ps1')
        Import-Module (Get-TestModuleManifest) -Force
        $module = Get-Module -Name M365ChecklistReader
        $oldAddress = '/o=ExchangeLabs/ou=Exchange Administrative Group (FYDIBOHF23SPDLT)/cn=Recipients/cn='
        function Get-TestForwardTarget {
            # Places one forwarding target against the mailboxes of the poor fixture.
            param([string]$Text, [object[]]$Mailbox = @((Get-TestSnapshot -Name 'poor-tenant').sections.exoMailboxes.data))
            return @(& (Get-Module -Name M365ChecklistReader) {
                    param($Text, $Mailbox)
                    Get-ForwardTarget -Text $Text -Lookup (Get-MailboxLookup -Mailbox $Mailbox) -InternalDomain @('example.org', 'fabrikam.onmicrosoft.com')
                } $Text $Mailbox)
        }
    }

    Context 'Check 16. Where a forwarding target leads' {
        It 'places <Text> as <Place>, shown as <Shown>' -ForEach @(
            @{ Text = 'smtp:cara.private@example.net'; Place = 'Outside'; Shown = 'cara.private@example.net' }
            @{ Text = 'someone@example.org'; Place = 'Inside'; Shown = 'someone@example.org' }
            @{ Text = 'DANA@example.org'; Place = 'Inside'; Shown = 'Dana Example (dana@example.org)' }
            @{ Text = '"Archive" [SMTP:collector@example.net]'; Place = 'Outside'; Shown = 'Archive (collector@example.net)' }
            @{ Text = '"dana@example.org" [SMTP:collector@example.net]'; Place = 'Outside'; Shown = 'dana@example.org (collector@example.net)' }
            @{ Text = 'Dana Forward20250101101010'; Place = 'Inside'; Shown = 'Dana Example (dana@example.org)' }
            @{ Text = 'dana'; Place = 'Inside'; Shown = 'Dana Example (dana@example.org)' }
            @{ Text = 'AAAAAAAA-0000-0000-0000-000000000003'; Place = 'Inside'; Shown = 'Dana Example (dana@example.org)' }
            @{ Text = 'aaaaaaaa-0000-0000-0000-000000000013'; Place = 'Inside'; Shown = 'Dana Example (dana@example.org)' }
            @{ Text = 'aaaaaaaa-0000-0000-0000-000000000023'; Place = 'Inside'; Shown = 'Dana Example (dana@example.org)' }
            @{ Text = '11111111-2222-3333-4444-555555555555'; Place = 'Unplaced'; Shown = 'a recipient the tool could not name (ID 11111111)' }
            @{ Text = 'Erin Contact'; Place = 'Unplaced'; Shown = 'Erin Contact (address not resolved)' }
            # The display name alone is never enough: a contact outside can carry the same one.
            @{ Text = 'Dana Example'; Place = 'Unplaced'; Shown = 'Dana Example (address not resolved)' }
            @{ Text = '"Cara Example" [EX:/o=ExchangeLabs/ou=Exchange Administrative Group (FYDIBOHF23SPDLT)/cn=Recipients/cn=0123456789abcdef0123456789abcdef-01234567-89]'; Place = 'Inside'; Shown = 'Cara Example (cara@example.org)' }
            @{ Text = '"Someone Else" [EX:/o=ExchangeLabs/ou=Exchange Administrative Group (FYDIBOHF23SPDLT)/cn=Recipients/cn=22222222222222222222222222222222-Dana]'; Place = 'Inside'; Shown = 'Dana Example (dana@example.org)' }
            @{ Text = '"Dana Example" [EX:/o=ExchangeLabs/ou=Exchange Administrative Group (FYDIBOHF23SPDLT)/cn=Recipients/cn=fedcba9876543210fedcba9876543210-76543210-98]'; Place = 'Unplaced'; Shown = 'Dana Example (address not resolved)' }
            @{ Text = 'EX:/o=ExchangeLabs/ou=Exchange Administrative Group (FYDIBOHF23SPDLT)/cn=Recipients/cn=fedcba9876543210fedcba9876543210-76543210-98'; Place = 'Unplaced'; Shown = 'a recipient the tool could not name' }
            @{ Text = '/o=ExchangeLabs/ou=Exchange Administrative Group (FYDIBOHF23SPDLT)/cn=Recipients/cn=fedcba9876543210fedcba9876543210-76543210-98'; Place = 'Unplaced'; Shown = 'a recipient the tool could not name' }
            @{ Text = '"/o=ExchangeLabs/cn=Recipients/cn=x" [EX:/o=ExchangeLabs/cn=Recipients/cn=x]'; Place = 'Unplaced'; Shown = 'a recipient the tool could not name' }
            @{ Text = '"Fax" [FAX:+44 20 7946 0000]'; Place = 'Unplaced'; Shown = 'Fax (address not resolved)' }
        ) {
            $found = Get-TestForwardTarget -Text $Text
            $found | Should -HaveCount 1
            $found[0].Place | Should -Be $Place
            $found[0].Text | Should -BeExactly $Shown
            $found[0].Text | Should -Not -Match '/o=|/cn=|EX:'
        }
        It 'does not use a name that two mailboxes share' {
            $mailboxes = @(
                [pscustomobject]@{ primarySmtpAddress = 'one@example.org'; displayName = 'One'; name = 'Shared Name'; alias = 'one' }
                [pscustomobject]@{ primarySmtpAddress = 'two@example.org'; displayName = 'Two'; name = 'Shared Name'; alias = 'two' }
            )
            (Get-TestForwardTarget -Text 'Shared Name' -Mailbox $mailboxes)[0].Place | Should -Be 'Unplaced'
            (Get-TestForwardTarget -Text 'two' -Mailbox $mailboxes)[0].Text | Should -Be 'Two (two@example.org)'
        }
        It 'counts a target that is only a name, an ID or an old address as unplaced, never as inside' {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.exoMailboxes.data[0].forwardingAddress = 'Erin Contact'
            $snapshot.sections.exoMailboxes.data[1].forwardingAddress = '11111111-2222-3333-4444-555555555555'
            $snapshot.sections.exoInboxRules.data.rules = @([pscustomobject]@{ mailbox = 'accounts@example.com'; name = 'Copy'; enabled = $true; forwardTo = @("`"Erin Example`" [EX:${oldAddress}fedcba9876543210fedcba9876543210-76543210-98]"); forwardAsAttachmentTo = @(); redirectTo = @() })
            $result = Get-TestResult -Snapshot $snapshot -Id 'C16'
            $result[0].Status | Should -Be 'Warning'
            $result[0].Finding | Should -Not -Match 'inside the business only'
            $result[0].Finding | Should -Match 'could not place'
            $evidence = $result[0].Evidence -join "`n"
            $evidence | Should -Match 'Forwarding to an address outside the business: 0\.'
            $evidence | Should -Match 'Forwarding to a recipient the tool could not place: 3\.'
            $evidence | Should -Match 'Forwarding inside the business: 0\.'
            $evidence | Should -Match 'Mailbox ada@example\.com forwards all mail to Erin Contact \(address not resolved\)\.'
            $evidence | Should -Match 'forwards all mail to a recipient the tool could not name \(ID 11111111\)\.'
            $evidence | Should -Match "Inbox rule 'Copy' on accounts@example\.com sends mail to Erin Example \(address not resolved\)\."
            $evidence | Should -Not -Match '/o=|EX:'
        }
        It 'resolves a target to its mailbox, and says inside only when every target is placed there' {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.exoMailboxes.data[0].forwardingAddress = 'Ben Example'
            $result = Get-TestResult -Snapshot $snapshot -Id 'C16'
            $result[0].Status | Should -Be 'Manual'
            $result[0].Finding | Should -Match 'inside the business only'
            ($result[0].Evidence -join "`n") | Should -Match 'Mailbox ada@example\.com forwards all mail to Ben Example \(ben@example\.com\)\.'
        }
        It 'says so when a snapshot from before holds no mailbox names' {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.exoMailboxes.data = @(
                [pscustomobject]@{ primarySmtpAddress = 'ada@example.com'; recipientTypeDetails = 'UserMailbox'; forwardingSmtpAddress = ''; forwardingAddress = 'Ben Example'; deliverToMailboxAndForward = $false; auditEnabled = $true }
                [pscustomobject]@{ primarySmtpAddress = 'ben@example.com'; recipientTypeDetails = 'UserMailbox'; forwardingSmtpAddress = ''; forwardingAddress = ''; deliverToMailboxAndForward = $false; auditEnabled = $true }
            )
            $result = Get-TestResult -Snapshot $snapshot -Id 'C16'
            $result[0].Status | Should -Be 'Warning'
            ($result[0].Evidence -join "`n") | Should -Match 'This snapshot holds no mailbox names'
        }
        It 'shows every shape of the poor example without the old Exchange address' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot -Name 'poor-tenant') -Id 'C16'
            $evidence = $result[0].Evidence -join "`n"
            $evidence | Should -Match 'Forwarding to an address outside the business: 3\.'
            $evidence | Should -Match 'Forwarding to a recipient the tool could not place: 1\.'
            $evidence | Should -Match 'Forwarding inside the business: 3\.'
            $evidence | Should -Match 'Mailbox sales@example\.org forwards all mail to Dana Example \(dana@example\.org\)\.'
            $evidence | Should -Match "Inbox rule 'Copy to Cara' on dana@example\.org sends mail to Cara Example \(cara@example\.org\)\."
            $evidence | Should -Match "sends mail to Erin Example \(mail contact, erin@example\.net\) \(rule is disabled\)\."
            $evidence | Should -Match "Inbox rule 'Orders' on cara@example\.org sends mail to Warehouse \(mail contact, warehouse@example\.org\), All Staff \(group, staff@example\.org\)\."
            $evidence | Should -Not -Match '/o=|EX:|FYDIBOHF'
            $evidence | Should -Not -Match 'Dana Forward20250101101010'
        }
        It 'says what the forwarding mode <Mode> means' -ForEach @(
            @{ Mode = 'Automatic'; Expected = 'is left to Microsoft \(mode Automatic\)\. Microsoft documents that .* The tool cannot tell which applies here\.' }
            @{ Mode = 'On'; Expected = 'is not blocked by this policy \(mode On\)\.$' }
            @{ Mode = 'Off'; Expected = 'is blocked by this policy \(mode Off\)\.$' }
            @{ Mode = ''; Expected = 'the mode for automatic forwarding was not reported\.$' }
            @{ Mode = 'Later'; Expected = "is 'Later', which the tool does not know\.$" }
        ) {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.exoOutboundSpam.data = @([pscustomobject]@{ name = 'Default'; autoForwardingMode = $Mode })
            $line = @((Get-TestResult -Snapshot $snapshot -Id 'C16')[0].Evidence | Where-Object { $_ -like 'Outbound spam policy*' })
            $line | Should -HaveCount 1
            $line[0] | Should -Match "^Outbound spam policy 'Default': "
            $line[0] | Should -Match $Expected
            $line[0] | Should -Not -Match 'forwarding mode (Automatic|On|Off)\.'
        }
        It 'keeps a transport rule with no state free of empty brackets' {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.exoTransportRules.data = @([pscustomobject]@{ name = 'Copy all'; state = ''; targets = @('copy@example.net') })
            $result = Get-TestResult -Snapshot $snapshot -Id 'C16'
            ($result[0].Evidence -join "`n") | Should -Match "Transport rule 'Copy all' sends mail to copy@example\.net\."
        }
    }

    Context 'Check 16. Mail contacts, mail users and groups' {
        BeforeAll {
            function Get-TestRecipientTarget {
                # Places one target against the mailboxes and recipients of the poor fixture, plus any given.
                param([string]$Text, [object[]]$Extra = @())
                $poor = Get-TestSnapshot -Name 'poor-tenant'
                $recipients = @($poor.sections.exoRecipients.data.recipients) + @($Extra)
                return @(& (Get-Module -Name M365ChecklistReader) {
                        param($Text, $Mailbox, $Recipient)
                        Get-ForwardTarget -Text $Text -Lookup (Get-MailboxLookup -Mailbox $Mailbox -Recipient $Recipient) -InternalDomain @('example.org', 'fabrikam.onmicrosoft.com')
                    } $Text @($poor.sections.exoMailboxes.data) $recipients)
            }
        }
        It 'places <Text> as <Place>, shown as <Shown>' -ForEach @(
            @{ Text = 'Erin Example'; Place = 'Outside'; Shown = 'Erin Example (mail contact, erin@example.net)' }
            @{ Text = 'aaaaaaaa-0000-0000-0000-000000000031'; Place = 'Outside'; Shown = 'Erin Example (mail contact, erin@example.net)' }
            @{ Text = 'erin@example.net'; Place = 'Outside'; Shown = 'Erin Example (mail contact, erin@example.net)' }
            @{ Text = '"Someone" [EX:/o=ExchangeLabs/ou=Exchange Administrative Group (FYDIBOHF23SPDLT)/cn=Recipients/cn=fedcba9876543210fedcba9876543210-76543210-98]'; Place = 'Outside'; Shown = 'Erin Example (mail contact, erin@example.net)' }
            @{ Text = 'Warehouse'; Place = 'Inside'; Shown = 'Warehouse (mail contact, warehouse@example.org)' }
            @{ Text = 'All Staff'; Place = 'Inside'; Shown = 'All Staff (group, staff@example.org)' }
            @{ Text = 'aaaaaaaa-0000-0000-0000-000000000043'; Place = 'Inside'; Shown = 'All Staff (group, staff@example.org)' }
            @{ Text = 'Guest One'; Place = 'Outside'; Shown = 'Guest One (guest, guest.one@example.net)' }
            @{ Text = 'Sam Hybrid'; Place = 'Inside'; Shown = 'Sam Hybrid (mail user, sam@example.org)' }
            @{ Text = 'Project Team_1a2b3c'; Place = 'Inside'; Shown = 'Project Team (Microsoft 365 group, project@example.org)' }
            @{ Text = 'No Address'; Place = 'Unplaced'; Shown = 'No Address (mail contact, address not resolved)' }
            @{ Text = 'Odd Thing'; Place = 'Unplaced'; Shown = 'Odd Thing (address not resolved)' }
            @{ Text = 'Nobody Known'; Place = 'Unplaced'; Shown = 'Nobody Known (address not resolved)' }
        ) {
            $extra = @(
                [pscustomobject]@{ displayName = 'Guest One'; name = 'Guest One'; identity = 'Guest One'; guid = 'eeeeeeee-0000-0000-0000-000000000001'; primarySmtpAddress = 'guest.one_example.net#EXT#@fabrikam.onmicrosoft.com'; externalEmailAddress = 'SMTP:guest.one@example.net'; recipientType = 'MailUser'; recipientTypeDetails = 'GuestMailUser' }
                [pscustomobject]@{ displayName = 'Sam Hybrid'; name = 'Sam Hybrid'; identity = 'Sam Hybrid'; guid = 'eeeeeeee-0000-0000-0000-000000000002'; primarySmtpAddress = 'sam@example.org'; externalEmailAddress = 'smtp:sam@example.org'; recipientType = 'MailUser'; recipientTypeDetails = 'MailUser' }
                [pscustomobject]@{ displayName = 'Project Team'; name = 'Project Team_1a2b3c'; identity = 'Project Team_1a2b3c'; guid = 'eeeeeeee-0000-0000-0000-000000000003'; primarySmtpAddress = 'project@example.org'; externalEmailAddress = ''; recipientType = 'MailUniversalDistributionGroup'; recipientTypeDetails = 'GroupMailbox' }
                [pscustomobject]@{ displayName = 'No Address'; name = 'No Address'; identity = 'No Address'; guid = 'eeeeeeee-0000-0000-0000-000000000004'; primarySmtpAddress = ''; externalEmailAddress = ''; recipientType = 'MailContact'; recipientTypeDetails = 'MailContact' }
                [pscustomobject]@{ displayName = 'Odd Thing'; name = 'Odd Thing'; identity = 'Odd Thing'; guid = 'eeeeeeee-0000-0000-0000-000000000005'; primarySmtpAddress = 'odd@example.org'; externalEmailAddress = ''; recipientType = 'PublicFolder'; recipientTypeDetails = 'PublicFolder' }
            )
            $found = Get-TestRecipientTarget -Text $Text -Extra $extra
            $found | Should -HaveCount 1
            $found[0].Place | Should -Be $Place
            $found[0].Text | Should -BeExactly $Shown
            $found[0].Text | Should -Not -Match '/o=|/cn=|EX:'
        }
        It 'places a contact by the address its mail goes to, not by the address it has in the tenant' {
            $extra = @([pscustomobject]@{ displayName = 'Looks Inside'; name = 'Looks Inside'; identity = 'Looks Inside'; guid = 'eeeeeeee-0000-0000-0000-000000000006'; primarySmtpAddress = 'looks.inside@example.org'; externalEmailAddress = 'SMTP:away@example.net'; recipientType = 'MailContact'; recipientTypeDetails = 'MailContact' })
            foreach ($text in @('Looks Inside', 'looks.inside@example.org')) {
                $found = Get-TestRecipientTarget -Text $text -Extra $extra
                $found[0].Place | Should -Be 'Outside'
                $found[0].Text | Should -Be 'Looks Inside (mail contact, away@example.net)'
            }
        }
        It 'does not use a name that a mailbox and a contact share' {
            $extra = @([pscustomobject]@{ displayName = 'Cara Example'; name = 'Cara Example'; identity = 'Cara Example'; guid = 'eeeeeeee-0000-0000-0000-000000000007'; primarySmtpAddress = 'cara@example.net'; externalEmailAddress = 'SMTP:cara@example.net'; recipientType = 'MailContact'; recipientTypeDetails = 'MailContact' })
            (Get-TestRecipientTarget -Text 'Cara Example' -Extra $extra)[0].Place | Should -Be 'Unplaced'
        }
        It 'says that a group is inside, and that its members are not read' {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.exoRecipients.data.recipients = @([pscustomobject]@{ displayName = 'All Staff'; name = 'All Staff'; identity = 'All Staff'; guid = 'eeeeeeee-0000-0000-0000-000000000008'; primarySmtpAddress = 'staff@example.com'; externalEmailAddress = ''; recipientType = 'MailUniversalDistributionGroup'; recipientTypeDetails = 'MailUniversalDistributionGroup' })
            $snapshot.sections.exoMailboxes.data[0].forwardingAddress = 'All Staff'
            $result = Get-TestResult -Snapshot $snapshot -Id 'C16'
            $result[0].Status | Should -Be 'Manual'
            $result[0].Finding | Should -Match 'as far as the tool can see\. Some of it goes to a group'
            $evidence = $result[0].Evidence -join "`n"
            $evidence | Should -Match 'Mailbox ada@example\.com forwards all mail to All Staff \(group, staff@example\.com\)\.'
            $evidence | Should -Match 'A group is counted as inside the business\. The tool does not read the members of a group, so a member outside the business would not show here\.'
        }
        It 'warns for a contact outside the business, and says that it is a contact' {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.exoRecipients.data.recipients = @([pscustomobject]@{ displayName = 'Erin Supplier'; name = 'Erin Supplier'; identity = 'Erin Supplier'; guid = 'eeeeeeee-0000-0000-0000-000000000009'; primarySmtpAddress = 'erin@example.net'; externalEmailAddress = 'SMTP:erin@example.net'; recipientType = 'MailContact'; recipientTypeDetails = 'MailContact' })
            $snapshot.sections.exoMailboxes.data[0].forwardingAddress = 'Erin Supplier'
            $result = Get-TestResult -Snapshot $snapshot -Id 'C16'
            $result[0].Status | Should -Be 'Warning'
            ($result[0].Evidence -join "`n") | Should -Match 'Mailbox ada@example\.com forwards all mail to Erin Supplier \(mail contact, erin@example\.net\)\.'
            ($result[0].Evidence -join "`n") | Should -Match 'Forwarding to an address outside the business: 1\.'
        }
        It 'falls back to unplaced when the contacts and groups could not be read, and says why' {
            $snapshot = Get-TestSnapshot -Name 'poor-tenant'
            Set-TestSectionUnavailable -Snapshot $snapshot -Name 'exoRecipients'
            $result = Get-TestResult -Snapshot $snapshot -Id 'C16'
            $result[0].Status | Should -Be 'Warning'
            $evidence = $result[0].Evidence -join "`n"
            $evidence | Should -Match 'Forwarding to a recipient the tool could not place: 3\.'
            $evidence | Should -Match 'Erin Example \(address not resolved\)'
            $evidence | Should -Match 'Mail contacts, mail users and groups were not read\. Permission was denied'
            $evidence | Should -Not -Match '/o=|EX:'
        }
        It 'still evaluates a snapshot from before, which has no such section' {
            $snapshot = Get-TestSnapshot -Name 'poor-tenant'
            $snapshot.sections.PSObject.Properties.Remove('exoRecipients')
            $result = Get-TestResult -Snapshot $snapshot -Id 'C16'
            $result[0].Status | Should -Be 'Warning'
            $evidence = $result[0].Evidence -join "`n"
            $evidence | Should -Match 'Forwarding to a recipient the tool could not place: 3\.'
            $evidence | Should -Match 'Mail contacts, mail users and groups were not read, so a recipient that is one of them cannot be placed\.'
            $evidence | Should -Not -Match 'has no ''exoRecipients'' section'
            @(Test-M365Checklist -Snapshot $snapshot) | Should -HaveCount 24
        }
        It 'says so when only the Microsoft 365 groups could not be read' {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.exoRecipients.data.microsoft365GroupsRead = $false
            ((Get-TestResult -Snapshot $snapshot -Id 'C16')[0].Evidence -join "`n") | Should -Match 'Microsoft 365 groups could not be read, so a recipient that is one of them cannot be placed\.'
        }
        It 'names the missed part near the top of the report' {
            $snapshot = Get-TestSnapshot
            Set-TestSectionUnavailable -Snapshot $snapshot -Name 'exoRecipients'
            $results = @(Test-M365Checklist -Snapshot $snapshot)
            $markdown = ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result $results -Format Markdown
            $markdown | Should -Match 'Not read: Exchange Online settings\.'
            $markdown | Should -Match 'check 16'
        }
    }

    Context 'Check 17. Mailboxes that Microsoft 365 makes for itself' {
        It 'does not warn when only a system mailbox has auditing switched off' {
            $snapshot = Get-TestSnapshot
            @($snapshot.sections.exoMailboxes.data | Where-Object { $_.recipientTypeDetails -eq 'DiscoveryMailbox' -and $_.auditEnabled -eq $false }) | Should -HaveCount 1
            $result = Get-TestResult -Snapshot $snapshot -Id 'C17'
            $result[0].Status | Should -Be 'Pass'
            $evidence = $result[0].Evidence -join "`n"
            $evidence | Should -Match "Mailboxes read: 4\. Mailboxes of the business, such as people's and shared ones: 3\. Mailboxes that Microsoft 365 makes for itself: 1\."
            $evidence | Should -Match 'Mailboxes of the business with auditing switched off on the mailbox: 0 of 3\.'
            $evidence | Should -Match 'makes for itself with auditing switched off on the mailbox: 1 of 1\. These do not count against this check\.'
            $evidence | Should -Match 'DiscoverySearchMailbox\{BBBBBBBB-1111-2222-3333-444444444444\}@contoso\.onmicrosoft\.com \(discovery search mailbox\)'
        }
        It 'knows a discovery search mailbox by its address when the type is not recorded' {
            $snapshot = Get-TestSnapshot
            @($snapshot.sections.exoMailboxes.data | Where-Object { $_.recipientTypeDetails -eq 'DiscoveryMailbox' })[0].recipientTypeDetails = ''
            (Get-TestResult -Snapshot $snapshot -Id 'C17')[0].Status | Should -Be 'Pass'
        }
        It 'still warns for a mailbox of the business, and lists the two kinds apart' {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.exoMailboxes.data[1].auditEnabled = $false
            $result = Get-TestResult -Snapshot $snapshot -Id 'C17'
            $result[0].Status | Should -Be 'Warning'
            $evidence = @($result[0].Evidence)
            ($evidence -join "`n") | Should -Match 'Mailboxes of the business with auditing switched off on the mailbox: 1 of 3\.'
            ($evidence -join "`n") | Should -Match 'Microsoft documents that, while auditing is on for the organisation, it overrides this setting'
            $evidence.IndexOf('ben@example.com') | Should -BeLessThan $evidence.IndexOf(@($evidence | Where-Object { $_ -like 'Mailboxes that Microsoft 365 makes for itself with*' })[0])
        }
        It 'says in a sentence whether auditing is on for the organisation' {
            (Get-TestResult -Snapshot (Get-TestSnapshot) -Id 'C17')[0].Evidence[0] | Should -BeExactly 'Mailbox auditing is on for the organisation.'
            (Get-TestResult -Snapshot (Get-TestSnapshot -Name 'poor-tenant') -Id 'C17')[0].Evidence[0] | Should -BeExactly 'Mailbox auditing is switched off for the organisation.'
        }
    }

    Context 'Check 18. Settings in words' {
        It 'writes the anti-phishing policy of the good example in words' {
            $evidence = @((Get-TestResult -Snapshot (Get-TestSnapshot) -Id 'C18')[0].Evidence)
            $evidence | Should -Contain "Anti-phishing policy 'Office365 AntiPhish Default' (the default policy): spoof intelligence on, mailbox intelligence on, phishing threshold 1 (standard)."
            $evidence | Should -Contain "Safe Links policy 'Built-In Protection Policy': email on, Teams on, Office apps on, people may not open the original address from the warning page."
        }
        It 'leaves out an empty threshold, and does not call the default policy off' {
            $evidence = @((Get-TestResult -Snapshot (Get-TestSnapshot -Name 'poor-tenant') -Id 'C18')[0].Evidence)
            $line = @($evidence | Where-Object { $_ -like "Anti-phishing policy '*" })[0]
            $line | Should -Match '^Anti-phishing policy ''Office365 AntiPhish Default'' \(the default policy\): spoof intelligence off, mailbox intelligence off\. '
            $line | Should -Not -Match 'threshold'
            $line | Should -Match "Its own 'enabled' field reads off\. Microsoft documents that field as reserved for its own use, and that the default policy cannot be switched off, so the tool does not count it as off\.$"
        }
        It 'says that it cannot tell for a custom policy whose field reads off' {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.exoAntiPhish.data = @($snapshot.sections.exoAntiPhish.data) + @([pscustomobject]@{ name = 'Directors'; isDefault = $false; enabled = $false; enableSpoofIntelligence = $true; enableMailboxIntelligence = $true; phishThresholdLevel = '3' })
            $line = @((Get-TestResult -Snapshot $snapshot -Id 'C18')[0].Evidence | Where-Object { $_ -like "Anti-phishing policy 'Directors'*" })[0]
            $line | Should -Match "^Anti-phishing policy 'Directors': spoof intelligence on, mailbox intelligence on, phishing threshold 3 \(more aggressive\)\. "
            $line | Should -Match 'which the tool does not read, so the tool cannot tell\.$'
        }
        It 'copes with a policy that reports nothing but its name' {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.exoAntiPhish.data = @([pscustomobject]@{ name = 'Bare' })
            @((Get-TestResult -Snapshot $snapshot -Id 'C18')[0].Evidence) | Should -Contain "Anti-phishing policy 'Bare'."
        }
        It 'turns a yes or no value into a word' {
            & $module { ConvertTo-OnOffText $true } | Should -BeExactly 'on'
            & $module { ConvertTo-OnOffText $false } | Should -BeExactly 'off'
            & $module { ConvertTo-OnOffText $null } | Should -BeExactly 'not set'
        }
    }

    Context 'No raw value reaches the report' {
        It 'has no True or False standing alone, and no stray punctuation, in the results of the <_> example' -ForEach @('good-tenant', 'poor-tenant') {
            $results = @(Test-M365Checklist -Snapshot (Get-TestSnapshot -Name $_))
            $results | Should -HaveCount 24
            foreach ($result in $results) {
                $texts = @([string]$result.Finding) + @($result.Evidence | ForEach-Object { [string]$_ }) + @([string]$result.ToConfirm) + @([string]$result.NextStep) + @([string]$result.Licence)
                foreach ($text in $texts) {
                    ($text -cmatch '(?<![A-Za-z0-9_.=-])(True|False)(?![A-Za-z0-9_=-])') | Should -BeFalse -Because "check $($result.Number) says: $text"
                    ($text -match '\s[.,;:](\s|$)|,\s*\.|:\s*\.|\(\s*\)|''''|\s{2,}\S') | Should -BeFalse -Because "check $($result.Number) says: $text"
                }
            }
        }
        It 'has none in either report of the <_> example' -ForEach @('good-tenant', 'poor-tenant') {
            $snapshot = Get-TestSnapshot -Name $_
            $results = @(Test-M365Checklist -Snapshot $snapshot)
            $markdown = ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result $results -Format Markdown
            $html = ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result $results -Format Html
            $body = $html -replace '(?s)<style.*?</style>', '' -replace '<[^>]+>', ' '
            foreach ($line in @($markdown -split "`n") + @($body -split "`n")) {
                ($line -cmatch '(?<![A-Za-z0-9_.=-])(True|False)(?![A-Za-z0-9_=-])') | Should -BeFalse -Because "the report says: $line"
            }
            foreach ($line in @($markdown -split "`n")) {
                ($line -match '\S\s[.,;](\s|$)|,\s*\.|\(\s*\)') | Should -BeFalse -Because "the report says: $line"
            }
        }
        It 'would catch the faults that the read showed' {
            foreach ($text in @('Mailbox auditing switched off for the organisation: False.', 'enabled False, spoof intelligence True')) {
                ($text -cmatch '(?<![A-Za-z0-9_.=-])(True|False)(?![A-Za-z0-9_=-])') | Should -BeTrue
            }
            foreach ($text in @('mailbox intelligence False, threshold .', 'a, .', "Transport rule 'x' () sends")) {
                ($text -match '\s[.,;:](\s|$)|,\s*\.|:\s*\.|\(\s*\)|''''|\s{2,}\S') | Should -BeTrue
            }
        }
    }

    Context 'Checks 9 and 11. Broad permissions' {
        It 'counts <_> as broad' -ForEach @(
            'Directory.AccessAsUser.All', 'Directory.ReadWrite.All', 'Application.ReadWrite.All', 'Application.ReadWrite.OwnedBy',
            'AppRoleAssignment.ReadWrite.All', 'DelegatedPermissionGrant.ReadWrite.All', 'RoleManagement.ReadWrite.Directory',
            'RoleManagement.ReadWrite.Exchange', 'PrivilegedAccess.ReadWrite.AzureAD', 'PrivilegedAccess.ReadWrite.AzureADGroup',
            'RoleAssignmentSchedule.ReadWrite.Directory', 'RoleEligibilitySchedule.ReadWrite.Directory',
            'PrivilegedAssignmentSchedule.ReadWrite.AzureADGroup', 'Policy.ReadWrite.ConditionalAccess', 'Policy.ReadWrite.PermissionGrant',
            'Policy.ReadWrite.AuthenticationMethod', 'Mail.ReadWrite', 'Mail.ReadWrite.Shared', 'Mail.Read.Shared', 'Mail.Send.Shared',
            'MailboxItem.Read.All', 'MailboxItem.ImportExport.All', 'full_access_as_app', 'full_access_as_user', 'Exchange.Manage',
            'Exchange.ManageAsApp', 'EWS.AccessAsUser.All', 'EAS.AccessAsUser.All', 'User.ReadWrite.All', 'Group.ReadWrite.All',
            'UserAuthenticationMethod.ReadWrite.All', 'Sites.FullControl.All', 'Files.ReadWrite.All'
        ) {
            & $module { param($n) Test-IsBroadPermission -Name $n } $_ | Should -BeTrue
        }
        It 'does not count <_> as broad' -ForEach @('User.Read', 'openid', 'profile', 'email', 'offline_access', 'Calendars.Read', 'Policy.Read.All', 'RoleManagement.Read.Directory', 'People.Read') {
            & $module { param($n) Test-IsBroadPermission -Name $n } $_ | Should -BeFalse
        }
        It 'names acting as the user across the directory among the broad permissions of check 11' {
            $result = Get-TestResult -Snapshot (Get-TestSnapshot -Name 'poor-tenant') -Id 'B11'
            $line = @($result[0].Evidence | Where-Object { $_ -like '*] Microsoft Graph Command Line Tools (ID *' })[0]
            $line | Should -Match 'Directory\.AccessAsUser\.All, Directory\.ReadWrite\.All'
            $line | Should -Not -Match 'Policy\.Read\.All'
        }
        It 'warns under check 11 for an application whose only broad permission is acting as the user' {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.servicePrincipals.data.items = @($snapshot.sections.servicePrincipals.data.items) + @([pscustomobject]@{
                    id = 'dddd0099-0000-0000-0000-000000000099'; appId = 'cccc0099-0000-0000-0000-000000000099'; displayName = 'Made-up Sync Tool'
                    servicePrincipalType = 'Application'; accountEnabled = $true; createdDateTime = '2024-01-01T00:00:00Z'; isMicrosoftOwned = $false
                    applicationPermissions = @(); delegatedPermissions = @([pscustomobject]@{ resource = 'Microsoft Graph'; scopes = @('User.Read', 'Directory.AccessAsUser.All'); consentType = 'AllPrincipals' })
                })
            $result = Get-TestResult -Snapshot $snapshot -Id 'B11'
            $result[0].Status | Should -Be 'Warning'
            @($result[0].Evidence | Where-Object { $_ -like 'Made-up Sync Tool*' })[0] | Should -Match 'Directory\.AccessAsUser\.All'
        }
    }
}

Describe 'What the audit found: a check must not pass on data that was not read' {

    Context 'Check 16. Transport rules that were not read' {
        It 'is NotAvailable when transport rules could not be read and nothing else was found' {
            $snapshot = Get-TestSnapshot
            Set-TestSectionUnavailable -Snapshot $snapshot -Name 'exoTransportRules'
            $result = (Get-TestResult -Snapshot $snapshot -Id 'C16')[0]
            $result.Status | Should -Be 'NotAvailable'
            $result.Detail | Should -Match 'transport rules could not be read'
        }
        It 'is NotAvailable when the snapshot holds no transport rules section' {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.PSObject.Properties.Remove('exoTransportRules')
            (Get-TestResult -Snapshot $snapshot -Id 'C16')[0].Status | Should -Be 'NotAvailable'
        }
        It 'still warns about forwarding it did find' {
            $snapshot = Get-TestSnapshot -Name 'poor-tenant'
            Set-TestSectionUnavailable -Snapshot $snapshot -Name 'exoTransportRules'
            (Get-TestResult -Snapshot $snapshot -Id 'C16')[0].Status | Should -Be 'Warning'
        }
    }

    Context 'Check 17. Audit bypass and the organisation setting' {
        It 'is NotAvailable when audit bypass could not be read' {
            $snapshot = Get-TestSnapshot
            Set-TestSectionUnavailable -Snapshot $snapshot -Name 'exoAuditBypass'
            $result = (Get-TestResult -Snapshot $snapshot -Id 'C17')[0]
            $result.Status | Should -Be 'NotAvailable'
            $result.Detail | Should -Match 'bypass'
        }
        It 'still fails when auditing is off for the organisation and audit bypass was not read' {
            $snapshot = Get-TestSnapshot -Name 'poor-tenant'
            Set-TestSectionUnavailable -Snapshot $snapshot -Name 'exoAuditBypass'
            (Get-TestResult -Snapshot $snapshot -Id 'C17')[0].Status | Should -Be 'Fail'
        }
        It 'is NotAvailable when the organisation configuration does not say whether auditing is off: <Case>' -ForEach @(
            @{ Case = 'no field'; Data = [pscustomobject]@{} }
            @{ Case = 'empty field'; Data = [pscustomobject]@{ auditDisabled = $null } }
            @{ Case = 'no data'; Data = $null }
        ) {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.exoOrganizationConfig.data = $Data
            $result = (Get-TestResult -Snapshot $snapshot -Id 'C17')[0]
            $result.Status | Should -Be 'NotAvailable'
            (@($result.Evidence) + $result.Detail) -join ' ' | Should -Not -Match 'auditing is on for the organisation'
        }
        It 'counts a user or shared mailbox as one of the business, whatever its address starts with: <Type>' -ForEach @(
            @{ Type = 'UserMailbox'; Address = 'healthmailbox-team@example.com' }
            @{ Type = 'SharedMailbox'; Address = 'systemmailbox{sales}@example.com' }
            @{ Type = 'UserMailbox'; Address = 'federatedemail.partners@example.com' }
            @{ Type = 'SharedMailbox'; Address = 'discoverysearchmailbox{legal}@example.com' }
        ) {
            $snapshot = Get-TestSnapshot
            $mailbox = $snapshot.sections.exoMailboxes.data[1]
            $mailbox.recipientTypeDetails = $Type
            $mailbox.primarySmtpAddress = $Address
            $mailbox.auditEnabled = $false
            $result = (Get-TestResult -Snapshot $snapshot -Id 'C17')[0]
            $result.Status | Should -Be 'Warning'
            ($result.Evidence -join "`n") | Should -Match 'Mailboxes of the business with auditing switched off on the mailbox: 1 of'
        }
        It 'still goes by the start of the address when the snapshot holds no type' {
            $snapshot = Get-TestSnapshot
            $mailbox = $snapshot.sections.exoMailboxes.data[1]
            $mailbox.recipientTypeDetails = ''
            $mailbox.primarySmtpAddress = 'HealthMailbox0123456789abcdef@example.com'
            $mailbox.auditEnabled = $false
            (Get-TestResult -Snapshot $snapshot -Id 'C17')[0].Status | Should -Be 'Pass'
        }
    }

    Context 'Check 14. Keys in DNS do not show that signing is on' {
        It 'is Manual, not Pass, when the signing configuration was not read' {
            $snapshot = Get-TestSnapshot
            Set-TestSectionUnavailable -Snapshot $snapshot -Name 'exoDkim'
            $result = (Get-TestResult -Snapshot $snapshot -Id 'C14')[0]
            $result.Status | Should -Be 'Manual'
            ($result.Evidence -join "`n") | Should -Match '\[Manual\] example\.com: selector1 and selector2 each publish a key\. Whether signing is switched on in Exchange Online was not read\.'
        }
        It 'warns when Exchange Online lists no signing configuration for the domain' {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.exoDkim.data[0].domain = 'example.net'
            $result = (Get-TestResult -Snapshot $snapshot -Id 'C14')[0]
            $result.Status | Should -Be 'Warning'
            ($result.Evidence -join "`n") | Should -Match 'Exchange Online lists no DKIM signing configuration for this domain'
        }
        It 'warns when the signing configuration for the domain does not say whether it is on' {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.exoDkim.data[0].enabled = $null
            (Get-TestResult -Snapshot $snapshot -Id 'C14')[0].Status | Should -Be 'Warning'
        }
        It 'passes when both keys are published and signing is on, whatever the case of the domain' {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.exoDkim.data[0].domain = 'EXAMPLE.COM'
            (Get-TestResult -Snapshot $snapshot -Id 'C14')[0].Status | Should -Be 'Pass'
        }
    }

    Context 'Check 13. A record that the tool cannot judge' {
        It 'says that a redirect is not followed' {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.dns.data[0].spf.records = @('v=spf1 redirect=_spf.example.net')
            $result = (Get-TestResult -Snapshot $snapshot -Id 'C13')[0]
            ($result.Evidence -join "`n") | Should -Match '\[Manual\] example\.com: the record hands the decision to another domain \(redirect\), which the tool does not follow'
        }
        It 'says that a range covers a very large part of the internet' {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.dns.data[0].spf.records = @('v=spf1 ip4:0.0.0.0/0 -all')
            $result = (Get-TestResult -Snapshot $snapshot -Id 'C13')[0]
            ($result.Evidence -join "`n") | Should -Match '\[Warning\] example\.com: the record allows a very large range of addresses \(ip4:0\.0\.0\.0/0\)'
        }
    }

    Context 'Checks 5 and 7. Exclusions and conditions of a policy' {
        It 'passes check 5 with <Users> excluded users and a group of <Members>' -ForEach @(
            @{ Users = 1; Members = 1 }
            @{ Users = 2; Members = 0 }
            @{ Users = 0; Members = 2 }
        ) {
            $snapshot = Get-TestSnapshot
            $policy = Get-TestMfaPolicy -Snapshot $snapshot
            # The two Global Administrators of the good example. Anybody else gives a warning.
            $administrators = @('11111111-1111-1111-1111-111111111111', '22222222-2222-2222-2222-222222222222')
            $policy.conditions.users.excludeUsers = @($administrators | Select-Object -First $Users)
            $policy.conditions.users.excludeGroups = @('99999999-0000-0000-0000-000000000001')
            $snapshot.sections.conditionalAccess.data.excludedGroupMembers = @([pscustomobject]@{ groupId = '99999999-0000-0000-0000-000000000001'; read = $true; hidesMembers = $false; memberIds = @($administrators | Select-Object -Last $Members) })
            (Get-TestResult -Snapshot $snapshot -Id 'A5')[0].Status | Should -Be 'Pass'
        }
        It 'warns on check 5 when more than two accounts are left out by name' {
            $snapshot = Get-TestSnapshot
            (Get-TestMfaPolicy -Snapshot $snapshot).conditions.users.excludeUsers = @('22222222-2222-2222-2222-000000000001', '22222222-2222-2222-2222-000000000002', '22222222-2222-2222-2222-000000000003')
            $result = (Get-TestResult -Snapshot $snapshot -Id 'A5')[0]
            $result.Status | Should -Be 'Warning'
            ($result.Evidence -join "`n") | Should -Match "Accounts left out of 'Require MFA for all users', by name or through a group: 3\. The tool accepts up to 2"
        }
        It 'warns on check 5 when an excluded group brings the accounts left out above two' {
            $snapshot = Get-TestSnapshot
            $policy = Get-TestMfaPolicy -Snapshot $snapshot
            $policy.conditions.users.excludeGroups = @('99999999-0000-0000-0000-000000000001')
            $snapshot.sections.conditionalAccess.data.excludedGroupMembers = @([pscustomobject]@{ groupId = '99999999-0000-0000-0000-000000000001'; read = $true; memberIds = @('33333333-3333-3333-3333-000000000001', '33333333-3333-3333-3333-000000000002') })
            (Get-TestResult -Snapshot $snapshot -Id 'A5')[0].Status | Should -Be 'Warning'
        }
        It 'counts an account once when it is excluded by name and through a group' {
            $snapshot = Get-TestSnapshot
            $policy = Get-TestMfaPolicy -Snapshot $snapshot
            $policy.conditions.users.excludeGroups = @('99999999-0000-0000-0000-000000000001')
            $snapshot.sections.conditionalAccess.data.excludedGroupMembers = @([pscustomobject]@{ groupId = '99999999-0000-0000-0000-000000000001'; read = $true; memberIds = @('22222222-2222-2222-2222-222222222222', '11111111-1111-1111-1111-111111111111') })
            (Get-TestResult -Snapshot $snapshot -Id 'A5')[0].Status | Should -Be 'Pass'
        }
        It 'warns on check 5 when the members of an excluded group were not read: <Case>' -ForEach @(
            @{ Case = 'the read failed'; Members = @([pscustomobject]@{ groupId = '99999999-0000-0000-0000-000000000001'; read = $false; memberIds = @() }) }
            @{ Case = 'the snapshot does not hold them'; Members = @() }
        ) {
            $snapshot = Get-TestSnapshot
            $policy = Get-TestMfaPolicy -Snapshot $snapshot
            $policy.conditions.users.excludeUsers = @()
            $policy.conditions.users.excludeGroups = @('99999999-0000-0000-0000-000000000001')
            $snapshot.sections.conditionalAccess.data.excludedGroupMembers = $Members
            $result = (Get-TestResult -Snapshot $snapshot -Id 'A5')[0]
            $result.Status | Should -Be 'Warning'
            ($result.Evidence -join "`n") | Should -Match 'The members of 1 excluded group were not read'
        }
        It 'treats the guests-or-external-users entry in the list of excluded users as an exclusion of guests' {
            $snapshot = Get-TestSnapshot
            (Get-TestMfaPolicy -Snapshot $snapshot).conditions.users.excludeUsers = @('GuestsOrExternalUsers')
            (Get-TestResult -Snapshot $snapshot -Id 'A5')[0].Status | Should -Be 'Warning'
        }
        It 'warns on check 5 when the policy carries the condition <Name>, which the tool does not know' -ForEach @(
            @{ Name = 'authenticationFlows'; Value = [pscustomobject]@{ transferMethods = 'deviceCodeFlow' } }
            @{ Name = 'clientApplications'; Value = [pscustomobject]@{ includeServicePrincipals = @('ServicePrincipalsInMyTenant') } }
            @{ Name = 'insiderRiskLevels'; Value = 'elevated' }
            @{ Name = 'servicePrincipalRiskLevels'; Value = @('high') }
            @{ Name = 'somethingNew'; Value = [pscustomobject]@{ any = 'thing' } }
        ) {
            $snapshot = Get-TestSnapshot
            (Get-TestMfaPolicy -Snapshot $snapshot).conditions | Add-Member -NotePropertyName $Name -NotePropertyValue $Value -Force
            $result = (Get-TestResult -Snapshot $snapshot -Id 'A5')[0]
            $result.Status | Should -Be 'Warning'
            ($result.Evidence -join "`n") | Should -Match "carries a condition that the tool does not know \($Name\)"
        }
        It 'still passes check 5 when a condition the tool does not know is empty' {
            $snapshot = Get-TestSnapshot
            $conditions = (Get-TestMfaPolicy -Snapshot $snapshot).conditions
            $conditions | Add-Member -NotePropertyName authenticationFlows -NotePropertyValue $null -Force
            $conditions | Add-Member -NotePropertyName servicePrincipalRiskLevels -NotePropertyValue @() -Force
            (Get-TestResult -Snapshot $snapshot -Id 'A5')[0].Status | Should -Be 'Pass'
        }
        It 'warns on check 5 when the policy applies to applications picked by a filter' {
            $snapshot = Get-TestSnapshot
            (Get-TestMfaPolicy -Snapshot $snapshot).conditions.applications | Add-Member -NotePropertyName applicationFilter -NotePropertyValue ([pscustomobject]@{ mode = 'exclude'; rule = 'x' }) -Force
            (Get-TestResult -Snapshot $snapshot -Id 'A5')[0].Status | Should -Be 'Warning'
        }
        It 'warns on check 7 when <Case>' -ForEach @(
            @{ Case = 'more than two accounts are left out'; Users = @('22222222-2222-2222-2222-000000000001', '22222222-2222-2222-2222-000000000002', '22222222-2222-2222-2222-000000000003'); Condition = '' }
            @{ Case = 'the policy carries a condition the tool does not know'; Users = @(); Condition = 'authenticationFlows' }
        ) {
            $snapshot = Get-TestSnapshot
            $policy = Get-TestBlockPolicy -Snapshot $snapshot
            $policy.conditions.users.excludeUsers = $Users
            if ($Condition -ne '') { $policy.conditions | Add-Member -NotePropertyName $Condition -NotePropertyValue ([pscustomobject]@{ transferMethods = 'deviceCodeFlow' }) -Force }
            (Get-TestResult -Snapshot $snapshot -Id 'A7')[0].Status | Should -Be 'Warning'
        }
        It 'still passes check 7 with two accounts left out' {
            $snapshot = Get-TestSnapshot
            (Get-TestBlockPolicy -Snapshot $snapshot).conditions.users.excludeUsers = @('11111111-1111-1111-1111-111111111111', '22222222-2222-2222-2222-222222222222')
            (Get-TestResult -Snapshot $snapshot -Id 'A7')[0].Status | Should -Be 'Pass'
        }
    }

    Context 'Check 5. An authentication strength is not always multi-factor' {
        It 'passes with the built-in strength <Id>' -ForEach @(
            @{ Id = '00000000-0000-0000-0000-000000000002' }
            @{ Id = '00000000-0000-0000-0000-000000000003' }
            @{ Id = '00000000-0000-0000-0000-000000000004' }
        ) {
            $snapshot = Get-TestSnapshot
            $controls = (Get-TestMfaPolicy -Snapshot $snapshot).grantControls
            $controls.builtInControls = @()
            $controls.authenticationStrength = [pscustomobject]@{ id = $Id; displayName = 'Built in'; policyType = 'builtIn' }
            (Get-TestResult -Snapshot $snapshot -Id 'A5')[0].Status | Should -Be 'Pass'
        }
        It 'passes with a custom strength whose every combination has two steps or is a passkey' {
            $snapshot = Get-TestSnapshot
            $controls = (Get-TestMfaPolicy -Snapshot $snapshot).grantControls
            $controls.builtInControls = @()
            $controls.authenticationStrength = [pscustomobject]@{ id = 'bbbbbbbb-0000-0000-0000-000000000001'; displayName = 'Staff'; policyType = 'custom'; allowedCombinations = @('fido2', 'password,microsoftAuthenticatorPush', 'windowsHelloForBusiness') }
            (Get-TestResult -Snapshot $snapshot -Id 'A5')[0].Status | Should -Be 'Pass'
        }
        It 'warns with a custom strength that allows <Combination> alone' -ForEach @(
            @{ Combination = 'x509CertificateSingleFactor' }
            @{ Combination = 'federatedSingleFactor' }
            @{ Combination = 'sms' }
            @{ Combination = 'password' }
            @{ Combination = 'somethingNew' }
        ) {
            $snapshot = Get-TestSnapshot
            $controls = (Get-TestMfaPolicy -Snapshot $snapshot).grantControls
            $controls.builtInControls = @()
            $controls.authenticationStrength = [pscustomobject]@{ id = 'bbbbbbbb-0000-0000-0000-000000000001'; displayName = 'Staff'; policyType = 'custom'; allowedCombinations = @('fido2', $Combination) }
            $result = (Get-TestResult -Snapshot $snapshot -Id 'A5')[0]
            $result.Status | Should -Be 'Warning'
            ($result.Evidence -join "`n") | Should -Match "uses the authentication strength 'Staff', which the tool cannot count as multi-factor"
        }
        It 'warns with a custom strength whose combinations are not in the snapshot' {
            $snapshot = Get-TestSnapshot
            $controls = (Get-TestMfaPolicy -Snapshot $snapshot).grantControls
            $controls.builtInControls = @()
            $controls.authenticationStrength = [pscustomobject]@{ id = 'bbbbbbbb-0000-0000-0000-000000000001'; displayName = 'Staff' }
            (Get-TestResult -Snapshot $snapshot -Id 'A5')[0].Status | Should -Be 'Warning'
        }
    }

    Context 'Check 12. A policy that did not say what users may approve' {
        It 'passes only when the read recorded that the setting was returned' {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.authorizationPolicy.data.defaultUserRolePermissionsRead | Should -BeTrue
            (Get-TestResult -Snapshot $snapshot -Id 'B12')[0].Status | Should -Be 'Pass'
        }
        It 'is NotAvailable when <Case>' -ForEach @(
            @{ Case = 'the setting was not returned'; Read = $false; Keep = $true }
            @{ Case = 'the list is absent'; Read = $true; Keep = $false }
            @{ Case = 'an older snapshot does not say, and the list is empty'; Read = $null; Keep = $true }
        ) {
            $snapshot = Get-TestSnapshot
            $data = $snapshot.sections.authorizationPolicy.data
            if ($null -eq $Read) { $data.PSObject.Properties.Remove('defaultUserRolePermissionsRead') } else { $data.defaultUserRolePermissionsRead = $Read }
            if (-not $Keep) { $data.PSObject.Properties.Remove('permissionGrantPoliciesAssigned') }
            $result = (Get-TestResult -Snapshot $snapshot -Id 'B12')[0]
            $result.Status | Should -Be 'NotAvailable'
            $result.Detail | Should -Match 'did not say which consent policies apply to users'
        }
        It 'still evaluates an older snapshot that lists a policy' {
            $snapshot = Get-TestSnapshot -Name 'poor-tenant'
            $snapshot.sections.authorizationPolicy.data.PSObject.Properties.Remove('defaultUserRolePermissionsRead')
            (Get-TestResult -Snapshot $snapshot -Id 'B12')[0].Status | Should -Be 'Fail'
        }
    }

    Context 'Check 1. Accounts that cannot sign in' {
        It 'fails when only one Global Administrator can sign in' {
            $snapshot = Get-TestSnapshot
            $rows = @($snapshot.sections.roleAssignments.data.assignments | Where-Object { $_.roleTemplateId -eq '62e90394-69f5-4237-9190-012177145e10' })
            $rows[0].accountEnabled = $false
            $result = (Get-TestResult -Snapshot $snapshot -Id 'A1')[0]
            $result.Status | Should -Be 'Fail'
            ($result.Evidence -join "`n") | Should -Match 'Users holding Global Administrator: 2\. Of these, able to sign in: 1\. Sign-in blocked: 1\.'
        }
        It 'warns when enough can sign in and another holder is blocked' {
            $snapshot = Get-TestSnapshot
            $extra = Get-TestAdminRow -Snapshot $snapshot -Id '55555555-0000-0000-0000-000000000001' -Name 'leaver'
            $extra.accountEnabled = $false
            $snapshot.sections.roleAssignments.data.assignments = @($snapshot.sections.roleAssignments.data.assignments) + $extra
            $result = (Get-TestResult -Snapshot $snapshot -Id 'A1')[0]
            $result.Status | Should -Be 'Warning'
            $result.Detail | Should -Match 'blocked from signing in still holds the role'
        }
        It 'still counts a blocked holder towards the upper limit' {
            $snapshot = Get-TestSnapshot
            $extra = @(1..3 | ForEach-Object { $row = Get-TestAdminRow -Snapshot $snapshot -Id "55555555-0000-0000-0000-00000000000$_" -Name "leaver$_"; $row.accountEnabled = $false; $row })
            $snapshot.sections.roleAssignments.data.assignments = @($snapshot.sections.roleAssignments.data.assignments) + $extra
            (Get-TestResult -Snapshot $snapshot -Id 'A1')[0].Status | Should -Be 'Fail'
        }
    }

    Context 'Checks 1 and 2. Why eligible assignments were not read' {
        It 'speaks of the licence only when the licence was the reason' {
            $result = (Get-TestResult -Snapshot (Get-TestSnapshot -Name 'poor-tenant') -Id 'A1')[0]
            $result.Licence | Should -Match 'need Microsoft Entra ID P2'
        }
        It 'gives the real reason for check <Id> when the read failed for another one' -ForEach @(@{ Id = 'A1' }, @{ Id = 'A2' }) {
            $snapshot = Get-TestSnapshot
            $data = $snapshot.sections.roleAssignments.data
            $data.eligibleRead = $false
            $data.eligibleReason = 'Permission was denied. The signed-in account or the granted scopes do not allow this read.'
            $data | Add-Member -NotePropertyName eligibleCode -NotePropertyValue 'Permission' -Force
            $result = (Get-TestResult -Snapshot $snapshot -Id $Id)[0]
            $result.Licence | Should -Not -Match 'P2'
            ($result.Evidence -join "`n") | Should -Match 'Eligible \(just in time\) role assignments were not read, so the list shows active assignments only\. Permission was denied\.'
        }
        It 'reads the reason of an older snapshot, which has no code, by its wording' {
            $snapshot = Get-TestSnapshot
            $data = $snapshot.sections.roleAssignments.data
            $data.eligibleRead = $false
            $data.eligibleReason = 'The read failed. Service message: GET https://graph.example.org/x HTTP/1.1 500'
            $result = (Get-TestResult -Snapshot $snapshot -Id 'A1')[0]
            $result.Licence | Should -Not -Match 'P2'
            $text = $result.Evidence -join "`n"
            $text | Should -Match 'role assignments were not read, so the list shows active assignments only\. The read failed\.'
            $text | Should -Not -Match 'HTTP/1\.1|graph\.example'
        }
    }

    Context 'Check 11. A broad permission that one user gave' {
        It 'warns, in its own line, when a single user approved a broad permission' {
            $snapshot = Get-TestSnapshot
            (Get-TestResult -Snapshot $snapshot -Id 'B11')[0].Status | Should -Be 'Manual'
            $app = @($snapshot.sections.servicePrincipals.data.items | Where-Object { $_.isMicrosoftOwned -ne $true })[0]
            $app.delegatedPermissions = @($app.delegatedPermissions) + [pscustomobject]@{ resource = 'Microsoft Graph'; scopes = @('Mail.ReadWrite', 'openid'); consentType = 'Principal'; principalUpn = 'ben@example.com' }
            $result = (Get-TestResult -Snapshot $snapshot -Id 'B11')[0]
            $result.Status | Should -Be 'Warning'
            $text = $result.Evidence -join "`n"
            $text | Should -Match 'Applications with a broad tenant-wide permission: 0\.'
            $text | Should -Match 'Applications with a broad permission that single users gave for themselves: 1\.'
            $text | Should -Match 'delegated permissions on Microsoft Graph, for 1 user by that user: Mail\.ReadWrite\.'
            $text | Should -Not -Match 'openid'
            $result.Detail | Should -Not -Match 'No permission on the tool''s list'
        }
        It 'does not warn for <Scope>, which reaches only the profile of the user who approved it' -ForEach @(
            @{ Scope = 'User.ReadWrite' }
            @{ Scope = 'UserActivity.ReadWrite.CreatedByApp' }
            @{ Scope = 'Presence.ReadWrite' }
            @{ Scope = 'UserNotification.ReadWrite.CreatedByApp' }
        ) {
            $snapshot = Get-TestSnapshot
            $app = @($snapshot.sections.servicePrincipals.data.items | Where-Object { $_.isMicrosoftOwned -ne $true })[0]
            $app.delegatedPermissions = @($app.delegatedPermissions) + [pscustomobject]@{ resource = 'Microsoft Graph'; scopes = @($Scope, 'openid'); consentType = 'Principal'; principalUpn = 'ben@example.com' }
            $result = (Get-TestResult -Snapshot $snapshot -Id 'B11')[0]
            $result.Status | Should -Be 'Manual'
            ($result.Evidence -join "`n") | Should -Match 'Applications with a broad permission that single users gave for themselves: 0\.'
        }
        It 'still warns for <Scope> that one user approved' -ForEach @(
            @{ Scope = 'Mail.ReadWrite' }
            @{ Scope = 'Mail.Read' }
            @{ Scope = 'Mail.Send' }
            @{ Scope = 'Files.ReadWrite' }
            @{ Scope = 'Files.ReadWrite.All' }
            @{ Scope = 'Calendars.ReadWrite' }
            @{ Scope = 'Contacts.ReadWrite' }
            @{ Scope = 'User.ReadWrite.All' }
        ) {
            $snapshot = Get-TestSnapshot
            $app = @($snapshot.sections.servicePrincipals.data.items | Where-Object { $_.isMicrosoftOwned -ne $true })[0]
            $app.delegatedPermissions = @($app.delegatedPermissions) + [pscustomobject]@{ resource = 'Microsoft Graph'; scopes = @($Scope); consentType = 'Principal'; principalUpn = 'ben@example.com' }
            (Get-TestResult -Snapshot $snapshot -Id 'B11')[0].Status | Should -Be 'Warning'
        }
        It 'still counts User.ReadWrite as broad when it was given for all users' {
            $snapshot = Get-TestSnapshot
            $app = @($snapshot.sections.servicePrincipals.data.items | Where-Object { $_.isMicrosoftOwned -ne $true })[0]
            $app.delegatedPermissions = @($app.delegatedPermissions) + [pscustomobject]@{ resource = 'Microsoft Graph'; scopes = @('User.ReadWrite'); consentType = 'AllPrincipals'; principalUpn = '' }
            (Get-TestResult -Snapshot $snapshot -Id 'B11')[0].Status | Should -Be 'Warning'
        }
    }

    Context 'Check 7. What the sign-in logs cover' {
        It 'says that only interactive sign-ins were read' {
            $result = (Get-TestResult -Snapshot (Get-TestSnapshot) -Id 'A7')[0]
            $result.Evidence[-1] | Should -Match '^Interactive sign-ins with an older method in the logs read: 0, of which successful: 0\. Sign-ins that are not interactive are not read\.$'
        }
        It 'says when the read of the logs stopped at the item limit' {
            $snapshot = Get-TestSnapshot
            $snapshot.sections.signIns.data.truncated = $true
            $result = (Get-TestResult -Snapshot $snapshot -Id 'A7')[0]
            $result.Evidence[-1] | Should -Match 'The read stopped at the item limit, so the period is not complete, and an older sign-in may be missing\.$'
        }
    }
}

Describe 'A snapshot from before the tool kept less still evaluates' {
    It 'counts registered phones from the old list of users' {
        $snapshot = Get-TestSnapshot
        $snapshot.sections.userRegistrationDetails.data = @(
            [pscustomobject]@{ userPrincipalName = 'ada@example.com'; isAdmin = $true; isMfaRegistered = $true; isMfaCapable = $true; methodsRegistered = @('microsoftAuthenticatorPush', 'fido2') }
            [pscustomobject]@{ userPrincipalName = 'ben@example.com'; isAdmin = $false; isMfaRegistered = $true; isMfaCapable = $true; methodsRegistered = @('mobilePhone', 'microsoftAuthenticatorPush') }
        )
        $result = (Get-TestResult -Snapshot $snapshot -Id 'A6')[0]
        ($result.Evidence -join "`n") | Should -Match 'Users with a mobile phone registered as a sign-in method: 1 of 2\.'
    }
    It 'counts them from the old list when it holds one user only' {
        $snapshot = Get-TestSnapshot
        $snapshot.sections.userRegistrationDetails.data = @([pscustomobject]@{ userPrincipalName = 'ben@example.com'; isAdmin = $false; isMfaRegistered = $true; isMfaCapable = $true; methodsRegistered = @('mobilePhone') })
        ((Get-TestResult -Snapshot $snapshot -Id 'A6')[0].Evidence -join "`n") | Should -Match 'registered as a sign-in method: 1 of 1\.'
    }
    It 'reads the counts of a newer snapshot' {
        $snapshot = Get-TestSnapshot
        $snapshot.sections.userRegistrationDetails.data = [pscustomobject]@{ userCount = 7; mobilePhoneCount = 2 }
        ((Get-TestResult -Snapshot $snapshot -Id 'A6')[0].Evidence -join "`n") | Should -Match 'registered as a sign-in method: 2 of 7\.'
    }
    It 'reads sign-ins that still carry the user and the address, and shows neither' {
        $snapshot = Get-TestSnapshot
        $snapshot.sections.signIns.data.items = @(
            [pscustomobject]@{ createdDateTime = '2026-11-29T08:01:00Z'; userPrincipalName = 'ada@example.com'; appDisplayName = 'Office 365 Exchange Online'; clientAppUsed = 'Browser'; ipAddress = '192.0.2.10'; country = 'GB'; errorCode = '0' }
            [pscustomobject]@{ createdDateTime = '2026-11-28T17:12:00Z'; userPrincipalName = 'scanner@example.com'; appDisplayName = 'Office 365 Exchange Online'; clientAppUsed = 'Authenticated SMTP'; ipAddress = '192.0.2.50'; country = 'FR'; errorCode = '50126' }
        )
        $eight = (Get-TestResult -Snapshot $snapshot -Id 'A8')[0]
        $text = $eight.Evidence -join "`n"
        $text | Should -Match 'Interactive sign-ins read: 2\. Ended with an error code: 1\.'
        $text | Should -Match 'Sign-ins with an older method: 1\.'
        $text | Should -Not -Match '192\.0\.2\.|scanner@'
    }
    It 'evaluates a snapshot that still holds the list of all users, and one that does not' {
        $with = Get-TestSnapshot
        $with.sections | Add-Member -NotePropertyName users -NotePropertyValue ([pscustomobject]@{ status = 'Ok'; reason = ''; data = @([pscustomobject]@{ id = '11111111-1111-1111-1111-111111111111'; displayName = 'Ada Example'; userPrincipalName = 'ada@example.com'; userType = 'Member'; accountEnabled = $true; onPremisesSyncEnabled = $null }) }) -Force
        $without = Get-TestSnapshot
        @($without.sections.PSObject.Properties.Name) | Should -Not -Contain 'users'
        $a = @(Test-M365Checklist -Snapshot $with | ForEach-Object { "$($_.Id)=$($_.Status)" }) -join ','
        $b = @(Test-M365Checklist -Snapshot $without | ForEach-Object { "$($_.Id)=$($_.Status)" }) -join ','
        $a | Should -BeExactly $b
    }
    It 'keeps the example data as small as a new read' -ForEach @(@{ Name = 'good-tenant' }, @{ Name = 'poor-tenant' }) {
        $snapshot = Get-TestSnapshot -Name $Name
        @($snapshot.sections.PSObject.Properties.Name) | Should -Not -Contain 'users'
        if ($snapshot.sections.signIns.status -eq 'Ok') {
            foreach ($item in @($snapshot.sections.signIns.data.items)) { (@($item.PSObject.Properties.Name | Sort-Object) -join ',') | Should -BeExactly 'clientAppUsed,country,errorCode' }
        }
        if ($snapshot.sections.userRegistrationDetails.status -eq 'Ok') {
            (@($snapshot.sections.userRegistrationDetails.data.PSObject.Properties.Name | Sort-Object) -join ',') | Should -BeExactly 'mobilePhoneCount,userCount'
        }
    }
}

Describe 'Wording: a next step that is followed word for word cuts nobody off' {
    BeforeAll {
        $module = Get-Module -Name M365ChecklistReader
        $english = & $module { Get-StringTable -Language 'en' }
    }
    It 'gives what must come first in <Id>' -ForEach @(
        # https://learn.microsoft.com/en-us/entra/identity/role-based-access-control/security-emergency-access
        @{ Id = 'check.A5.next.Fail'; Pattern = '(?s)^Before you change anything, test that every administrator, and the emergency account, can sign in with a second step\. If there is no emergency account, set one up first\. Move anything.*Then choose one way.*leave out the emergency account.*report-only mode.*only then switch the policy on' }
        @{ Id = 'check.A5.next.Warning'; Pattern = '(?s)^Find out why.*Keep the emergency account left out.*report-only mode first' }
        @{ Id = 'check.A1.next.Fail'; Pattern = '(?s)between 2 and 4\. Emergency accounts count, and they stay.*Before you take the role from anyone, find out what the account is used for.*Test that you and the emergency account can sign in, and that both hold the role' }
        @{ Id = 'a6.next.defaultsOn'; Pattern = '(?s)authenticator app is switched on for everyone, and that every person, administrators first, has registered it' }
        @{ Id = 'a6.next.defaultsNotRead'; Pattern = '(?s)authenticator app is switched on for everyone, and that every person has registered it' }
        # https://learn.microsoft.com/en-us/entra/identity/conditional-access/policy-block-legacy-authentication
        @{ Id = 'check.A7.next.Fail'; Pattern = '(?s)^Move what still uses.*Then block.*A Conditional Access policy: leave the emergency account out.*only then switch it on' }
        @{ Id = 'c15.next.many'; Pattern = '(?s)starts to count when the others are gone.*Set it to p=none.*first.*Then remove the others' }
        @{ Id = 'c15.next.mixed'; Pattern = '(?s)keep one, set it to p=none first.*then remove the others' }
        @{ Id = 'failure.modulePair'; Pattern = '(?s)if they are not there yet.*close this window, open a new one' }
        @{ Id = 'check.A7.next.Warning'; Pattern = '(?s)move it to a newer one\..*with a Conditional Access policy, find out why each gap is there before you close it, and keep the emergency account left out' }
        # https://learn.microsoft.com/en-us/entra/identity/enterprise-apps/disable-user-sign-in-portal
        @{ Id = 'check.B10.next.Warning'; Pattern = '(?s)nothing depends on.*[Ss]witch its sign-in off first.*wait at least a month.*Then remove it' }
        @{ Id = 'b10.warning.confirm'; Pattern = '(?s)switch its sign-in off first and wait' }
        # https://learn.microsoft.com/en-us/defender-office-365/email-authentication-dmarc-configure
        @{ Id = 'check.C15.next.Warning'; Pattern = '(?s)^Read the DMARC reports first.*p=none to p=quarantine and then to p=reject.*at each step' }
        # https://learn.microsoft.com/en-us/defender-office-365/email-authentication-spf-configure
        @{ Id = 'check.C13.next.Fail'; Pattern = '(?s)^Each domain needs exactly one SPF record\. First list every service that sends mail.*If there is one, change it.*Do not add a second record' }
        @{ Id = 'check.C13.next.Warning'; Pattern = '(?s)^Check that the SPF record names every service.*Then change that record.*Do not add a second one' }
    ) {
        $english[$Id] | Should -Match $Pattern
    }
    It 'says that the tool does not ask for hidden inbox rules, and does not blame Exchange Online' {
        # https://learn.microsoft.com/en-us/powershell/module/exchangepowershell/get-inboxrule
        $english['c16.closing'] | Should -Match '^The tool does not ask Exchange Online for hidden inbox rules'
        $limits = Get-Content -LiteralPath (Join-Path -Path (Get-TestRepositoryRoot) -ChildPath 'docs\limitations.md') -Raw
        $limits | Should -Not -Match 'not listed by Exchange Online'
        $limits | Should -Match 'It does not ask for them'
    }
}

Describe 'A value that was not read is never "off" and never a pass' {
    BeforeAll {
        function Set-TestMethodState {
            param($Snapshot, [string]$Name, $State)
            $policy = $Snapshot.sections.authenticationMethodsPolicy.data
            if ($null -eq $State) { $policy.methods = @($policy.methods | Where-Object { $_.id -ne $Name }) }
            else { @($policy.methods | Where-Object { $_.id -eq $Name })[0].state = $State }
        }
        function Set-TestMethodTarget {
            # -All 'none' takes the three values away, as in a snapshot of 0.2.1.
            param($Snapshot, [string]$Name, $All, $In, $Out)
            $method = @($Snapshot.sections.authenticationMethodsPolicy.data.methods | Where-Object { $_.id -eq $Name })[0]
            foreach ($key in @('allUsers', 'includedGroups', 'excludedGroups')) { $method.PSObject.Properties.Remove($key) }
            if ($All -is [string]) { return }
            $method | Add-Member -NotePropertyMembers @{ allUsers = $All; includedGroups = $In; excludedGroups = $Out }
        }
    }

    It 'does not pass check 6 when <Name> is <Shown>' -ForEach @(
        foreach ($name in @('Sms', 'Voice')) { foreach ($state in @($null, '', 'unknownFutureValue')) { @{ Name = $name; State = $state; Shown = $(if ($null -eq $state) { 'not listed' } elseif ($state -eq '') { 'empty' } else { $state }) } } }
    ) {
        $snapshot = Get-TestSnapshot
        Set-TestMethodState -Snapshot $snapshot -Name $Name -State $State
        $result = @(Get-TestResult -Snapshot $snapshot -Id 'A6')[0]
        $result.Status | Should -BeExactly 'NotAvailable'
        $result.Finding | Should -Match 'Switch nothing off'
    }
    It 'does not fail check 6 for want of a stronger method when the state of <Name> is not known' -ForEach @(@{ Name = 'MicrosoftAuthenticator'; Other = 'Fido2' }, @{ Name = 'Fido2'; Other = 'MicrosoftAuthenticator' }) {
        foreach ($state in @($null, 'unknownFutureValue')) {
            $snapshot = Get-TestSnapshot
            Set-TestMethodState -Snapshot $snapshot -Name $Other -State 'disabled'
            Set-TestMethodState -Snapshot $snapshot -Name $Name -State $state
            @(Get-TestResult -Snapshot $snapshot -Id 'A6')[0].Status | Should -BeExactly 'NotAvailable'
        }
    }
    # A method can be on for some groups only.
    # https://learn.microsoft.com/en-us/graph/api/authenticationmethodspolicy-get
    It 'does not pass check 6 when the stronger methods are <Case>' -ForEach @(
        @{ Case = 'on for some groups only'; All = $false; In = 2; Out = 0; Status = 'Warning'; Finding = 'a6.warning.groups'; Line = 'on for some groups only' }
        @{ Case = 'on for everyone but a group'; All = $true; In = 0; Out = 1; Status = 'Warning'; Finding = 'a6.warning.groups'; Line = 'on for everyone except' }
        @{ Case = 'on, and the groups were not read'; All = $null; In = $null; Out = $null; Status = 'NotAvailable'; Finding = 'a6.groupsNotRead'; Line = 'was not read' }
        @{ Case = 'on, in a snapshot of an earlier version'; All = 'none'; In = 0; Out = 0; Status = 'NotAvailable'; Finding = 'a6.groupsNotRead'; Line = 'was not read' }
    ) {
        $snapshot = Get-TestSnapshot
        foreach ($name in @('MicrosoftAuthenticator', 'Fido2')) { Set-TestMethodTarget -Snapshot $snapshot -Name $name -All $All -In $In -Out $Out }
        $result = @(Get-TestResult -Snapshot $snapshot -Id 'A6')[0]
        $result.Status | Should -BeExactly $Status
        $result.Messages.Finding.Id | Should -Be $Finding
        @($result.Evidence | Where-Object { $_ -match $Line }).Count | Should -Be 2
        $result.NextStep | Should -Not -Match '[Ss]witch (text|voice)'
    }
    It 'passes check 6 when one stronger method is on for everyone, whatever the other one is' {
        foreach ($other in @($false, $null)) {
            $snapshot = Get-TestSnapshot
            Set-TestMethodTarget -Snapshot $snapshot -Name 'Fido2' -All $other -In 1 -Out 0
            @(Get-TestResult -Snapshot $snapshot -Id 'A6')[0].Status | Should -BeExactly 'Pass'
        }
    }
    It 'says to switch a stronger method on for everyone first, before <Weak> is switched off' -ForEach @(@{ Weak = 'Sms'; Status = 'Fail' }, @{ Weak = 'Voice'; Status = 'Warning' }) {
        foreach ($all in @($false, 'none')) {
            $snapshot = Get-TestSnapshot
            Set-TestMethodState -Snapshot $snapshot -Name $Weak -State 'enabled'
            foreach ($name in @('MicrosoftAuthenticator', 'Fido2')) { Set-TestMethodTarget -Snapshot $snapshot -Name $name -All $all -In 1 -Out 0 }
            $result = @(Get-TestResult -Snapshot $snapshot -Id 'A6')[0]
            $result.Status | Should -BeExactly $Status
            $result.Messages.NextStep.Id | Should -BeExactly 'a6.next.groups'
            $result.NextStep | Should -Match 'for everyone'
            $result.NextStep | Should -Match 'Switch nothing off'
        }
    }
    It 'takes a move from the older settings that was not read as not complete' {
        $snapshot = Get-TestSnapshot
        $snapshot.sections.authenticationMethodsPolicy.data.policyMigrationState = ''
        $result = @(Get-TestResult -Snapshot $snapshot -Id 'A6')[0]
        $result.Status | Should -BeExactly 'Warning'
        ($result.Evidence -join ' ') | Should -Match 'does not know the state that was read'
    }
    It 'does not say in check <Id> that security defaults are off when they were <Defaults>' -ForEach @(
        foreach ($id in @('A5', 'A7')) { foreach ($defaults in @('not read', 'of no known state')) { @{ Id = $id; Defaults = $defaults } } }
    ) {
        $snapshot = Get-TestSnapshot -Name 'poor-tenant'
        if ($Defaults -eq 'not read') { Set-TestSectionUnavailable -Snapshot $snapshot -Name 'securityDefaults' } else { $snapshot.sections.securityDefaults.data.isEnabled = $null }
        $result = @(Get-TestResult -Snapshot $snapshot -Id $Id)[0]
        $result.Status | Should -BeExactly 'NotAvailable'
        "$($result.Finding) $($result.Evidence -join ' ')" | Should -Not -Match 'Security defaults are off'
        ($result.Evidence -join ' ') | Should -Match 'Security defaults were not read'
    }
    It 'still passes checks 5 and 7 on a complete policy when security defaults were not read' {
        $snapshot = Get-TestSnapshot
        $snapshot.sections.securityDefaults.data.isEnabled = $null
        foreach ($id in @('A5', 'A7')) { @(Get-TestResult -Snapshot $snapshot -Id $id)[0].Status | Should -BeExactly 'Pass' }
    }
    It 'does not fail check <Id> on a policy that came back with no state' -ForEach @(@{ Id = 'A5' }, @{ Id = 'A7' }) {
        $snapshot = Get-TestSnapshot
        foreach ($policy in $snapshot.sections.conditionalAccess.data.policies) { $policy.state = '' }
        @(Get-TestResult -Snapshot $snapshot -Id $Id)[0].Status | Should -BeExactly 'NotAvailable'
    }
    It 'does not pass check 5 on a policy that came back without <Part>' -ForEach @(@{ Part = 'excludeUsers' }, @{ Part = 'excludeGroups' }, @{ Part = 'excludeRoles' }, @{ Part = 'excludeApplications' }, @{ Part = 'clientAppTypes' }) {
        $snapshot = Get-TestSnapshot
        $policy = Get-TestMfaPolicy -Snapshot $snapshot
        $holder = switch ($Part) { 'excludeApplications' { $policy.conditions.applications } 'clientAppTypes' { $policy.conditions } default { $policy.conditions.users } }
        $holder.$Part = $null
        $result = @(Get-TestResult -Snapshot $snapshot -Id 'A5')[0]
        $result.Status | Should -BeExactly 'Warning'
        ($result.Evidence -join ' ') | Should -Match $Part
    }
    It 'does not pass check 5 when a policy has another control and did not say how the two are joined' {
        $snapshot = Get-TestSnapshot
        $policy = Get-TestMfaPolicy -Snapshot $snapshot
        $policy.grantControls.builtInControls = @('mfa', 'compliantDevice')
        $policy.grantControls.operator = $null
        @(Get-TestResult -Snapshot $snapshot -Id 'A5')[0].Status | Should -BeExactly 'Warning'
    }
    It 'does not pass check 1 when an administrator came back without <Part>' -ForEach @(@{ Part = 'accountEnabled'; Empty = $null }, @{ Part = 'userType'; Empty = '' }) {
        $snapshot = Get-TestSnapshot
        @(Get-TestResult -Snapshot $snapshot -Id 'A1')[0].Status | Should -BeExactly 'Pass'
        $snapshot.sections.roleAssignments.data.assignments[0].$Part = $Empty
        @(Get-TestResult -Snapshot $snapshot -Id 'A1')[0].Status | Should -BeExactly 'NotAvailable'
    }
    It 'passes check 1 without eligible assignments only when the licence does not have them: <Code>' -ForEach @(@{ Code = 'Licence'; Status = 'Pass' }, @{ Code = 'Permission'; Status = 'NotAvailable' }, @{ Code = 'Failed'; Status = 'NotAvailable' }) {
        $snapshot = Get-TestSnapshot
        $data = $snapshot.sections.roleAssignments.data
        $data.eligibleRead = $false
        $data | Add-Member -NotePropertyName eligibleCode -NotePropertyValue $Code -Force
        $data.eligibleReason = 'The read failed.'
        @(Get-TestResult -Snapshot $snapshot -Id 'A1')[0].Status | Should -BeExactly $Status
    }
    It 'does not say that no emergency account is left out when an excluded group was not read' {
        $snapshot = Get-TestSnapshot
        $policy = Get-TestMfaPolicy -Snapshot $snapshot
        $policy.conditions.users.excludeUsers = @()
        $policy.conditions.users.excludeGroups = @('88888888-0000-0000-0000-000000000001')
        $result = @(Get-TestResult -Snapshot $snapshot -Id 'A4')[0]
        $result.Status | Should -BeExactly 'Warning'
        ($result.Evidence -join ' ') | Should -Not -Match 'No cloud-only Global Administrator is excluded'
        ($result.Evidence -join ' ') | Should -Match 'excluded group were not read'
    }
    It 'says apart how many sign-ins did not say whether they succeeded' {
        $snapshot = Get-TestSnapshot
        $snapshot.sections.signIns.data.items = @([pscustomobject]@{ clientAppUsed = 'IMAP4'; country = 'GB'; errorCode = '' })
        foreach ($id in @('A7', 'A8')) { (@(Get-TestResult -Snapshot $snapshot -Id $id)[0].Evidence -join ' ') | Should -Match 'did not say whether they succeeded: 1\.' }
        (@(Get-TestResult -Snapshot $snapshot -Id 'A8')[0].Evidence -join ' ') | Should -Match 'Ended with an error code: 0\.'
    }
    It 'does not match an application with no ID to the sign-ins of another entry with no ID' {
        $snapshot = Get-TestSnapshot
        $snapshot.sections.servicePrincipalSignInActivity.data = @($snapshot.sections.servicePrincipalSignInActivity.data) + [pscustomobject]@{ appId = ''; lastSignInDateTime = $snapshot.collectedAt }
        $data = & (Get-Module -Name M365ChecklistReader) { param($s) Get-AppSignInData -Snapshot $s } $snapshot
        $data.LastSeen.ContainsKey('') | Should -BeFalse
    }
    It 'gives check <Id> as not available when Exchange Online returned no mailbox' -ForEach @(@{ Id = 'C16' }, @{ Id = 'C17' }) {
        $snapshot = Get-TestSnapshot
        $snapshot.sections.exoMailboxes.data = @()
        $snapshot.sections.exoInboxRules.data.rules = @()
        $snapshot.sections.exoTransportRules.data = @()
        @(Get-TestResult -Snapshot $snapshot -Id $Id)[0].Status | Should -BeExactly 'NotAvailable'
    }
    It 'does not pass check 17 when a mailbox did not say whether it is audited, and names how many' {
        $snapshot = Get-TestSnapshot
        $snapshot.sections.exoMailboxes.data[0].auditEnabled = $null
        $result = @(Get-TestResult -Snapshot $snapshot -Id 'C17')[0]
        $result.Status | Should -BeExactly 'NotAvailable'
        $result.Finding | Should -Match '\b1\b'
    }
    It 'does not say that one DKIM selector is missing when its lookup failed' {
        $snapshot = Get-TestSnapshot
        $selector = $snapshot.sections.dns.data[0].dkim[1]
        $selector.records = @()
        $selector.error = 'timeout'
        @(Get-TestResult -Snapshot $snapshot -Id 'C14')[0].Status | Should -BeExactly 'NotAvailable'
    }
    It 'does not say in check <Id> that a record is missing when the domain has no answer for it' -ForEach @(@{ Id = 'C13'; Part = 'spf' }, @{ Id = 'C15'; Part = 'dmarc' }) {
        $snapshot = Get-TestSnapshot
        $snapshot.sections.dns.data[0].$Part = $null
        @(Get-TestResult -Snapshot $snapshot -Id $Id)[0].Status | Should -BeExactly 'NotAvailable'
    }
    It 'does not say that no Safe Links policy covers email when one did not say' {
        $snapshot = Get-TestSnapshot
        $snapshot.sections.exoSafeLinks.data.policies[0].enableSafeLinksForEmail = $null
        @(Get-TestResult -Snapshot $snapshot -Id 'C18')[0].Status | Should -BeExactly 'Manual'
    }
}

Describe 'Wording: next steps that go together' {
    # Check 5 may lead to security defaults being switched on, and Microsoft says
    # to switch no method off while they are on.
    # https://learn.microsoft.com/en-us/entra/fundamentals/security-defaults
    It 'ties every advice of check 6 to switch a method off to security defaults: <Status>' -ForEach @(@{ Status = 'Fail' }, @{ Status = 'Warning' }) {
        $text = & (Get-Module -Name M365ChecklistReader) { param($i) Get-Text -Id $i -Language 'en' } "check.A6.next.$Status"
        $text | Should -Match '(?s)only if security defaults will stay off\..*If you switch security defaults on, leave every method on\.$'
    }
    It 'says in check 5 that security defaults also block older methods' {
        & (Get-Module -Name M365ChecklistReader) { Get-Text -Id 'check.A5.next.Fail' -Language 'en' } | Should -Match 'Security defaults block both\.'
    }
    It 'names the limit of 10 DNS lookups in check 13: <Status>' -ForEach @(@{ Status = 'Fail' }, @{ Status = 'Warning' }) {
        # https://learn.microsoft.com/en-us/defender-office-365/email-authentication-spf-configure
        foreach ($language in @('en', 'fr', 'ar')) {
            & (Get-Module -Name M365ChecklistReader) { param($i, $l) Get-Text -Id $i -Language $l } "check.C13.next.$Status" $language | Should -Match '10'
        }
    }
}

Describe 'Wording: the role for a read' {
    # Microsoft: Get-InboxRule does not work for an account with the Global Reader role.
    # https://learn.microsoft.com/en-us/powershell/module/exchangepowershell/get-inboxrule
    It 'names check 16 wherever it says how far Global Reader goes: <Id>, in <Language>' -ForEach @(
        foreach ($id in @('report.readerNote', 'a1.reader', 'problem.Permission.remedy')) { foreach ($language in @('en', 'fr', 'ar')) { @{ Id = $id; Language = $language } } }
    ) {
        (& (Get-Module -Name M365ChecklistReader) { param($l) Get-StringTable -Language $l } $Language)[$Id] | Should -Match '16'
    }
    It 'says nowhere in the documents that Global Reader is enough for the whole read' {
        $root = Get-TestRepositoryRoot
        foreach ($file in @(Get-Item -LiteralPath (Join-Path -Path $root -ChildPath 'README.md')) + @(Get-ChildItem -LiteralPath (Join-Path -Path $root -ChildPath 'docs') -Filter '*.md')) {
            (Get-Content -LiteralPath $file.FullName -Raw) | Should -Not -Match 'Global Reader (role )?is enough\.' -Because $file.Name
        }
    }
}

Describe 'Wording: counts, dates and next steps for a part that was not read' {
    BeforeAll {
        $module = Get-Module -Name M365ChecklistReader
    }
    It 'says "1 user" and "2 users"' {
        $one = & $module { Get-ExclusionText -Summary ([pscustomobject]@{ ExcludedUsers = 1; ExcludedGroups = 1; ExcludedRoles = 1; ExcludedApps = 1; ExcludesGuests = $false }) }
        $one | Should -BeExactly 'excludes 1 user, 1 group, 1 admin role, 1 application'
        $many = & $module { Get-ExclusionText -Summary ([pscustomobject]@{ ExcludedUsers = 2; ExcludedGroups = 3; ExcludedRoles = 0; ExcludedApps = 0; ExcludesGuests = $true }) }
        $many | Should -BeExactly 'excludes 2 users, 3 groups, guests or external users'
    }
    It 'writes a date for people in one way' {
        (& $module { Get-DateText -Date ([datetime]::new(2026, 11, 30)) }) | Should -BeExactly '30 November 2026'
        (& $module { Get-ReportDateText '2026-11-30T09:00:00Z' }) | Should -BeExactly '30 November 2026, 09:00 UTC'
    }
    It 'has no other date form in the text of a result or a report' {
        foreach ($name in @('good-tenant', 'poor-tenant')) {
            $snapshot = Get-TestSnapshot -Name $name
            $results = @(Test-M365Checklist -Snapshot $snapshot)
            $text = (ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result $results -Format Markdown) + (@($results | ForEach-Object { $_.Detail; $_.Evidence }) -join ' ')
            $text | Should -Not -Match '\b20\d\d-\d\d-\d\d\b'
            $text | Should -Not -Match '\b\d{1,2}/\d{1,2}/20\d\d\b'
        }
    }
    It 'gives a next step for a read that was denied, in words that fit the app and the command line' {
        $problem = & $module { Get-SectionProblem -Section ([pscustomobject]@{ status = 'Unavailable'; reason = 'x'; code = 'Permission' }) }
        $problem.Remedy | Should -Match 'Global Reader role'
        $problem.Remedy | Should -Match 'not enough for the inbox rules of check 16'
        $problem.Remedy | Should -Match 'approve the read permissions'
        $problem.Remedy | Should -Match 'run the read again\.$'
        $problem.Full | Should -Match ([regex]::Escape($problem.Remedy))
    }
    It 'does not tell an app user to close a PowerShell window they never saw: <_>' -ForEach @('ExchangeOtherTenant', 'ExchangeTenantUnknown', 'MissingCommand') {
        $code = $_
        $problem = & $module { param($c) Get-SectionProblem -Section ([pscustomobject]@{ status = 'Unavailable'; reason = 'x'; code = $c }) } $code
        $problem.Remedy | Should -Not -BeNullOrEmpty
        $problem.Remedy | Should -Not -Match 'Close this PowerShell window|start a new PowerShell window'
        $problem.Remedy | Should -Match 'lose the app, or the PowerShell window the read ran in'
    }
    It 'gives the command for the tested version when the tenant of the Exchange Online session is not known: <_>' -ForEach @('en', 'fr', 'ar') {
        $problem = & $module { param($language) Get-SectionProblem -Section ([pscustomobject]@{ status = 'Unavailable'; reason = 'x'; code = 'ExchangeTenantUnknown' }) -Language $language } $_
        ($problem.Remedy -replace '[\u2066\u2069]', '') | Should -Match (': ' + [regex]::Escape('Install-Module ExchangeOnlineManagement -RequiredVersion 3.11.1 -Repository PSGallery -Scope CurrentUser -Force') + '$')
    }
    It 'puts the next step into the result of a check that could not be read for lack of permission' {
        $snapshot = Get-TestSnapshot -Name 'good-tenant'
        $snapshot.sections.conditionalAccess = [pscustomobject]@{ status = 'Unavailable'; reason = 'Permission was denied. The signed-in account or the granted scopes do not allow this read.'; data = $null; code = 'Permission' }
        $snapshot.sections.securityDefaults = [pscustomobject]@{ status = 'Unavailable'; reason = 'Permission was denied. The signed-in account or the granted scopes do not allow this read.'; data = $null; code = 'Permission' }
        $denied = @(Test-M365Checklist -Snapshot $snapshot | Where-Object { $_.Status -eq 'NotAvailable' -and $_.ReasonCode -eq 'Permission' })
        $denied.Count | Should -BeGreaterThan 0
        $denied[0].Detail | Should -Match 'Global Reader role'
    }
}

Describe 'Checks 13, 14, 15 and 18 lead with what was found' {
    BeforeAll {
        $good = @(Test-M365Checklist -Snapshot (Get-TestSnapshot -Name 'good-tenant'))
        $poor = @(Test-M365Checklist -Snapshot (Get-TestSnapshot -Name 'poor-tenant'))
        $poorSnapshot = Get-TestSnapshot -Name 'poor-tenant'
        $markdown = ConvertTo-M365ChecklistReport -Snapshot $poorSnapshot -Result $poor -Format Markdown
        $html = ConvertTo-M365ChecklistReport -Snapshot $poorSnapshot -Result $poor -Format Html
    }
    It 'says something else for a pass than for a fail: check <_>' -ForEach @(13, 14, 15) {
        $number = $_
        $passed = @($good | Where-Object { $_.Number -eq $number })[0]
        $failed = @($poor | Where-Object { $_.Number -eq $number })[0]
        $passed.Status | Should -Be 'Pass'
        $failed.Status | Should -Be 'Fail'
        $passed.Finding | Should -Not -Be $failed.Finding
        # The finding says what was found, and names the domain. It does not describe the method.
        $failed.Finding | Should -Match 'for: example\.org\.'
        $passed.Finding | Should -Match '^(Every domain|Outgoing mail)'
        foreach ($finding in @($passed.Finding, $failed.Finding)) {
            $finding | Should -Not -Match '^The (tool|check) (checks|looks|passes)'
        }
    }
    It 'keeps the sentence about the method, under "How it is checked": check <Number>' -ForEach @(
        @{ Number = 13; Method = 'The tool checks that each domain has one SPF record that ends in -all or' }
        @{ Number = 14; Method = 'The tool looks only for the two Microsoft 365 selectors, selector1 and selector2\.' }
        @{ Number = 15; Method = 'The check passes only when the policy is reject for all mail, for every subdomain, and the record is not in test mode\.' }
        @{ Number = 18; Method = 'The tool lists the settings\. It tests two of them' }
    ) {
        $markdown | Should -Match "(?m)^- How it is checked: [^\n]*$Method"
        $html | Should -Match "<li>How it is checked: [^<]*$Method"
        @([regex]::Matches($markdown, $Method)).Count | Should -Be 1
    }
    It 'names the setting that needs attention in check 18, and says what a pass of the two tests covers' {
        $warned = @($poor | Where-Object { $_.Number -eq 18 })[0]
        $warned.Status | Should -Be 'Warning'
        $warned.Finding | Should -BeExactly 'Spoof intelligence is off in the default anti-phishing policy.'
        $listed = @($good | Where-Object { $_.Number -eq 18 })[0]
        $listed.Status | Should -Be 'Manual'
        $listed.Finding | Should -Match '^Spoof intelligence is on in the default anti-phishing policy, and at least one Safe Links policy has email on\. This does not show that everybody is covered'
    }
    It 'names only the domains with the worst status' {
        $module = Get-Module -Name M365ChecklistReader
        $text = & $module {
            Get-DomainFinding -Domain @([pscustomobject]@{ domain = 'a.example' }, [pscustomobject]@{ domain = 'b.example' }, [pscustomobject]@{ domain = 'c.example' }) -PerDomain @([pscustomobject]@{ Status = 'Fail' }, [pscustomobject]@{ Status = 'Pass' }, [pscustomobject]@{ Status = 'Fail' }) -Status 'Fail' -Prefix 'c13.finding.'
        }
        (& $module { param($Message) ConvertTo-MessageText -Message $Message } $text) | Should -BeExactly 'SPF is missing, holds a mistake, or allows any server, for: a.example, c.example.'
    }
}

Describe 'The short facts of checks 10 and 11 are cleaned like the evidence' {
    It 'takes a token and a mark that is not shown out of Data.Summary of check 10' {
        $token = 'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.c2lnbmF0dXJlLXBhcnQ'
        $snapshot = Get-TestSnapshot -Name 'poor-tenant'
        foreach ($app in $snapshot.sections.applications.data) { $app.displayName = "$($app.displayName) $token" + [char]0x202E }
        $result = Get-TestResult -Snapshot $snapshot -Id 'B10'
        $text = @($result.Data.Summary) -join "`n"
        $text | Should -Match 'expired'
        $text | Should -Not -Match 'eyJ'
        $text | Should -Not -Match ([string][char]0x202E)
        $text | Should -Match '\[removed\]'
    }
}

Describe 'A check must not pass on something that the tool does not know' {
    It 'check 12 does not pass a consent policy of a form that it does not know' {
        $snapshot = Get-TestSnapshot
        $snapshot.sections.authorizationPolicy.data.permissionGrantPoliciesAssigned = @('SomethingNew.example-policy')
        $result = (Get-TestResult -Snapshot $snapshot -Id 'B12')[0]
        $result.Status | Should -Be 'Warning'
        ($result.Evidence -join ' ') | Should -Match 'SomethingNew\.example-policy'
        $snapshot.sections.authorizationPolicy.data.permissionGrantPoliciesAssigned = @('ManagePermissionGrantsForOwnedResource.example-policy')
        (Get-TestResult -Snapshot $snapshot -Id 'B12')[0].Status | Should -Be 'Pass'
    }
    It 'check 10 does not pass when the read brought back no applications at all, not even those of Microsoft' {
        $snapshot = Get-TestSnapshot
        $snapshot.sections.servicePrincipals.data = [pscustomobject]@{ microsoftOwnedCount = 0; items = @() }
        (Get-TestResult -Snapshot $snapshot -Id 'B10')[0].Status | Should -Be 'NotAvailable'
        $snapshot.sections.servicePrincipals.data = [pscustomobject]@{ microsoftOwnedCount = 212 }
        (Get-TestResult -Snapshot $snapshot -Id 'B10')[0].Status | Should -Be 'NotAvailable'
        $snapshot.sections.servicePrincipals.data = $null
        (Get-TestResult -Snapshot $snapshot -Id 'B10')[0].Status | Should -Be 'NotAvailable'
        $snapshot.sections.servicePrincipals.data = [pscustomobject]@{ microsoftOwnedCount = 212; items = @() }
        (Get-TestResult -Snapshot $snapshot -Id 'B10')[0].Status | Should -Be 'Pass'
    }
}

Describe 'Check 13 reads an SPF record from the left, as a receiver does' {
    It 'does not pass a record that holds ?all before its end' {
        $snapshot = Get-TestSnapshot
        foreach ($domain in $snapshot.sections.dns.data) { $domain.spf.records = @('v=spf1 include:spf.protection.outlook.com ?all -all') }
        $result = Get-TestResult -Snapshot $snapshot -Id 'C13'
        $result.Status | Should -Be 'Warning'
        ($result.Evidence -join ' ') | Should -Match 'holds \?all before its end'
        ($result.Evidence -join ' ') | Should -Not -Match 'does not end in'
    }
    It 'does not stop at a range whose size is not a real one' {
        $snapshot = Get-TestSnapshot
        foreach ($domain in $snapshot.sections.dns.data) { $domain.spf.records = @('v=spf1 ip4:192.0.2.1/99999999999 -all') }
        (Get-TestResult -Snapshot $snapshot -Id 'C13').Status | Should -Not -Be 'Error'
    }
}

Describe 'Check 6 does not pass with passkeys alone while security defaults may be on' {
    # Microsoft: "Don't disable methods for your organization if you're using security defaults."
    # https://learn.microsoft.com/en-us/entra/fundamentals/security-defaults
    BeforeAll {
        function Get-PasskeyOnlySnapshot {
            param([string]$Defaults, [string]$App = 'disabled')

            $snapshot = Get-TestSnapshot
            foreach ($method in $snapshot.sections.authenticationMethodsPolicy.data.methods) {
                if ($method.id -eq 'MicrosoftAuthenticator') { $method.state = $App }
            }
            if ($Defaults -eq 'not read') {
                $snapshot.sections.securityDefaults.status = 'Failed'
                $snapshot.sections.securityDefaults.data = $null
            }
            else { $snapshot.sections.securityDefaults.data.isEnabled = ($Defaults -eq 'on') }
            return $snapshot
        }
    }
    It 'gives <Status> when the app is off and security defaults are <Defaults>' -ForEach @(
        @{ Defaults = 'on'; Status = 'Warning'; Says = 'Security defaults are on, and Microsoft warns' }
        @{ Defaults = 'not read'; Status = 'Warning'; Says = 'Whether security defaults are on was not read' }
        @{ Defaults = 'off'; Status = 'Pass'; Says = 'Text-message codes are off' }
    ) {
        $result = @(Get-TestResult -Snapshot (Get-PasskeyOnlySnapshot -Defaults $Defaults) -Id 'A6')[0]
        $result.Status | Should -BeExactly $Status
        $result.Detail | Should -Match $Says
        if ($Status -eq 'Warning') {
            $result.Detail | Should -Match '^Passkeys are on for everyone, but the authenticator app is not\.'
            $result.NextStep | Should -Match '^Do not switch any sign-in method off'
            ($result.Evidence -join "`n") | Should -Match 'ecurity defaults'
        }
    }
    It 'warns as well when the app is on for some groups only and security defaults are on' {
        $snapshot = Get-PasskeyOnlySnapshot -Defaults 'on' -App 'enabled'
        $app = @($snapshot.sections.authenticationMethodsPolicy.data.methods | Where-Object { $_.id -eq 'MicrosoftAuthenticator' })[0]
        $app.allUsers = $false
        $app.includedGroups = 1
        @(Get-TestResult -Snapshot $snapshot -Id 'A6')[0].Status | Should -BeExactly 'Warning'
    }
    It 'does not say for whom the app is on when that was not read' {
        $snapshot = Get-PasskeyOnlySnapshot -Defaults 'on' -App 'enabled'
        $app = @($snapshot.sections.authenticationMethodsPolicy.data.methods | Where-Object { $_.id -eq 'MicrosoftAuthenticator' })[0]
        $app.allUsers = $null
        @(Get-TestResult -Snapshot $snapshot -Id 'A6')[0].Status | Should -BeExactly 'NotAvailable'
    }
    It 'still passes when the app is on for everyone and security defaults are on' {
        @(Get-TestResult -Snapshot (Get-PasskeyOnlySnapshot -Defaults 'on' -App 'enabled') -Id 'A6')[0].Status | Should -BeExactly 'Pass'
    }
}
