# Each check that can pass, tried from the other side. Every case starts from a
# snapshot that passes, changes one thing that Microsoft or the standard allows, and
# says what the check must then give. A wrong pass is the worst thing this tool can
# say, so a new field or value that matters to a check belongs in this file.
# Made-up data only. Nothing here connects to anything.

BeforeDiscovery {
    $dkimKey = 'MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAexamplekeyone'
    $policyCases = foreach ($check in @(@{ Id = 'A5'; Index = 0 }, @{ Id = 'A7'; Index = 1 })) {
        foreach ($case in @(
                @{ Case = 'a field of users that is not known'; Path = 'conditions.users'; Name = 'excludeSomething'; Value = @('x') }
                @{ Case = 'a field of applications that is not known'; Path = 'conditions.applications'; Name = 'excludeSomething'; Value = @('x') }
                @{ Case = 'user actions in place of applications'; Path = 'conditions.applications'; Name = 'includeUserActions'; Value = @('urn:user:registersecurityinfo') }
                @{ Case = 'an authentication context'; Path = 'conditions.applications'; Name = 'includeAuthenticationContextClassReferences'; Value = @('c1') }
                @{ Case = 'a filter for applications'; Path = 'conditions.applications'; Name = 'applicationFilter'; Value = [pscustomobject]@{ mode = 'include'; rule = 'x' } }
                @{ Case = 'excluded applications'; Path = 'conditions.applications'; Name = 'excludeApplications'; Value = @('00000002-0000-0ff1-ce00-000000000000') }
                @{ Case = 'excluded roles'; Path = 'conditions.users'; Name = 'excludeRoles'; Value = @('62e90394-69f5-4237-9190-012177145e10') }
                @{ Case = 'excluded guests'; Path = 'conditions.users'; Name = 'excludeGuestsOrExternalUsers'; Value = [pscustomobject]@{ guestOrExternalUserTypes = 'b2bCollaborationGuest' } }
                @{ Case = 'three excluded accounts'; Path = 'conditions.users'; Name = 'excludeUsers'; Value = @('a', 'b', 'c') }
                @{ Case = 'an excluded group that was not read'; Path = 'conditions.users'; Name = 'excludeGroups'; Value = @('not-read') }
                @{ Case = 'authentication flows'; Path = 'conditions'; Name = 'authenticationFlows'; Value = [pscustomobject]@{ transferMethods = 'deviceCodeFlow' } }
                @{ Case = 'risk of applications'; Path = 'conditions'; Name = 'servicePrincipalRiskLevels'; Value = @('high') }
                @{ Case = 'insider risk'; Path = 'conditions'; Name = 'insiderRiskLevels'; Value = 'minor' }
                @{ Case = 'client applications'; Path = 'conditions'; Name = 'clientApplications'; Value = [pscustomobject]@{ includeServicePrincipals = @('x') } }
                @{ Case = 'user risk'; Path = 'conditions'; Name = 'userRiskLevels'; Value = @('high') }
                @{ Case = 'sign-in risk'; Path = 'conditions'; Name = 'signInRiskLevels'; Value = @('high') }
                @{ Case = 'platforms'; Path = 'conditions'; Name = 'platforms'; Value = [pscustomobject]@{ includePlatforms = @('iOS') } }
                @{ Case = 'devices'; Path = 'conditions'; Name = 'devices'; Value = [pscustomobject]@{ deviceFilter = 'x' } }
                @{ Case = 'an excluded location'; Path = 'conditions'; Name = 'locations'; Value = [pscustomobject]@{ includeLocations = @('All'); excludeLocations = @('AllTrusted') } }
                @{ Case = 'terms of use with OR'; Path = 'grantControls'; Name = 'termsOfUse'; Value = @('x'); Operator = 'OR' }
                @{ Case = 'terms of use with no operator'; Path = 'grantControls'; Name = 'termsOfUse'; Value = @('x'); Operator = $null }
                @{ Case = 'a custom control with OR'; Path = 'grantControls'; Name = 'customAuthenticationFactors'; Value = @('x'); Operator = 'OR' }
                @{ Case = 'a control that is not known, with OR'; Path = 'grantControls'; Name = 'somethingNew'; Value = @('x'); Operator = 'OR' }
                @{ Case = 'a compliant device with OR'; Path = 'grantControls'; Name = 'builtInControls'; Value = @('KEEP', 'compliantDevice'); Operator = 'OR' }
                @{ Case = 'terms of use with AND'; Path = 'grantControls'; Name = 'termsOfUse'; Value = @('x'); Operator = 'AND'; Status = 'Pass' }
                @{ Case = 'the role of the account that synchronises a directory'; Path = 'conditions.users'; Name = 'excludeRoles'; Value = @('d29b2b05-8046-44ba-8758-1e26182fcf32'); Status = 'Pass' }
                @{ Case = 'that role and another one'; Path = 'conditions.users'; Name = 'excludeRoles'; Value = @('d29b2b05-8046-44ba-8758-1e26182fcf32', '62e90394-69f5-4237-9190-012177145e10') }
                @{ Case = 'a role that only carries its name'; Path = 'conditions.users'; Name = 'excludeRoles'; Value = @('Directory Synchronization Accounts') }
                @{ Case = 'a note of the service about a field'; Path = 'grantControls'; Name = 'somethingNew@odata.context'; Value = 'https://graph.microsoft.com/v1.0/x'; Operator = 'OR'; Status = 'Pass' }
                @{ Case = 'an empty list of terms with OR'; Path = 'grantControls'; Name = 'termsOfUse'; Value = @(); Operator = 'OR'; Status = 'Pass' }
            )) {
            $copy = $case.Clone()
            $copy.Id = $check.Id
            $copy.Index = $check.Index
            if (-not $copy.ContainsKey('Status')) { $copy.Status = 'Warning' }
            if (-not $copy.ContainsKey('Operator')) { $copy.Operator = 'KEEP' }
            $copy
        }
    }
}

BeforeAll {
    . (Join-Path -Path $PSScriptRoot -ChildPath 'TestHelpers.ps1')
    Import-Module (Get-TestModuleManifest) -Force

    function Set-TestField {
        # Gives an object a field, whether it has one of that name or not.
        param($Target, [string]$Name, $Value)
        $Target | Add-Member -NotePropertyName $Name -NotePropertyValue $Value -Force
    }
    function Get-PassingSnapshot {
        # The good example, once it is certain that the check passes with it.
        param([string]$Id)
        $snapshot = Get-TestSnapshot
        (Get-TestResult -Snapshot $snapshot -Id $Id)[0].Status | Should -BeExactly 'Pass' -Because 'the case has to start from a pass'
        return $snapshot
    }
}

Describe 'From a pass: checks 5 and 7, a Conditional Access policy' {
    It 'gives check <Id> as <Status> with <Case>' -ForEach $policyCases {
        $snapshot = Get-PassingSnapshot -Id $Id
        $target = $snapshot.sections.conditionalAccess.data.policies[$Index]
        foreach ($step in $Path.Split('.')) { $target = $target.$step }
        $new = $Value
        if ($Name -eq 'builtInControls') { $new = @(@($target.builtInControls)[0], 'compliantDevice') }
        Set-TestField -Target $target -Name $Name -Value $new
        if ($Operator -ne 'KEEP') { Set-TestField -Target $target -Name 'operator' -Value $Operator }
        (Get-TestResult -Snapshot $snapshot -Id $Id)[0].Status | Should -BeExactly $Status
    }
    It 'names the other control in the evidence of check 5' {
        $snapshot = Get-PassingSnapshot -Id 'A5'
        $controls = (Get-TestMfaPolicy -Snapshot $snapshot).grantControls
        Set-TestField -Target $controls -Name 'termsOfUse' -Value @('x')
        Set-TestField -Target $controls -Name 'operator' -Value 'OR'
        $result = (Get-TestResult -Snapshot $snapshot -Id 'A5')[0]
        ($result.Evidence -join "`n") | Should -Match 'another control.*termsOfUse'
    }
    # The answer in Microsoft's own example, with every field that it sends:
    # https://learn.microsoft.com/en-us/graph/api/conditionalaccessroot-list-policies
    It 'starts from a policy with every field that Microsoft sends' {
        foreach ($policy in (Get-TestSnapshot).sections.conditionalAccess.data.policies) {
            @($policy.conditions.PSObject.Properties.Name | Sort-Object) -join ',' | Should -BeExactly 'applications,clientApplications,clientAppTypes,devices,insiderRiskLevels,locations,platforms,servicePrincipalRiskLevels,signInRiskLevels,userRiskLevels,users'
            @($policy.conditions.users.PSObject.Properties.Name).Count | Should -Be 8
            @($policy.conditions.applications.PSObject.Properties.Name).Count | Should -Be 5
            $policy.grantControls.'authenticationStrength@odata.context' | Should -Match '^https://graph\.microsoft\.com/'
        }
    }
    It 'says in the evidence that the role of the synchronising account is left out' {
        $snapshot = Get-PassingSnapshot -Id 'A5'
        Set-TestField -Target (Get-TestMfaPolicy -Snapshot $snapshot).conditions.users -Name 'excludeRoles' -Value @('d29b2b05-8046-44ba-8758-1e26182fcf32')
        ((Get-TestResult -Snapshot $snapshot -Id 'A5')[0].Evidence -join "`n") | Should -Match 'the Directory Synchronization Accounts role, as Microsoft recommends'
    }
    It 'does not count a weak strength beside multi-factor sign-in when either is enough' {
        $snapshot = Get-PassingSnapshot -Id 'A5'
        $controls = (Get-TestMfaPolicy -Snapshot $snapshot).grantControls
        Set-TestField -Target $controls -Name 'authenticationStrength' -Value ([pscustomobject]@{ id = 'x'; displayName = 'Weak'; allowedCombinations = @('password') })
        Set-TestField -Target $controls -Name 'operator' -Value 'OR'
        (Get-TestResult -Snapshot $snapshot -Id 'A5')[0].Status | Should -BeExactly 'Warning'
    }
}

Describe 'From a pass: check 1, who holds the role' {
    # The tool does not read who owns a group, or who may make themselves a member of
    # it. An owner can add people, and that needs no Microsoft Entra ID P2.
    # https://learn.microsoft.com/en-us/entra/identity/role-based-access-control/groups-concept
    It 'leaves it to a person when someone holds the role through a group' {
        $snapshot = Get-PassingSnapshot -Id 'A1'
        $snapshot.sections.roleAssignments.data.assignments[0].viaGroup = 'Admins'
        $result = (Get-TestResult -Snapshot $snapshot -Id 'A1')[0]
        $result.Status | Should -BeExactly 'Manual'
        $result.Detail | Should -Match 'through a group'
        $result.Detail | Should -Match '(?s)then Owners.*An owner can add people.*If the tenant has Microsoft Entra ID P2.*Eligible assignments'
    }
    It 'leaves it to a person with a group too when the tenant has no licence for eligible members' {
        $snapshot = Get-PassingSnapshot -Id 'A1'
        $data = $snapshot.sections.roleAssignments.data
        $data.assignments[0].viaGroup = 'Admins'
        Set-TestField -Target $data -Name 'eligibleRead' -Value $false
        Set-TestField -Target $data -Name 'eligibleCode' -Value 'Licence'
        (Get-TestResult -Snapshot $snapshot -Id 'A1')[0].Status | Should -BeExactly 'Manual'
    }
    It 'does not take a missing reason for the licence: with <Case>' -ForEach @(
        @{ Case = 'no reason'; Reason = ''; Status = 'NotAvailable' }
        @{ Case = 'the licence as the reason'; Reason = 'The licence does not include this data.'; Status = 'Pass' }
    ) {
        $snapshot = Get-PassingSnapshot -Id 'A1'
        $data = $snapshot.sections.roleAssignments.data
        Set-TestField -Target $data -Name 'eligibleRead' -Value $false
        Set-TestField -Target $data -Name 'eligibleReason' -Value $Reason
        Set-TestField -Target $data -Name 'eligibleCode' -Value ''
        (Get-TestResult -Snapshot $snapshot -Id 'A1')[0].Status | Should -BeExactly $Status
    }
    It 'tells a business that has Conditional Access policies to stay with them, in <_>' -ForEach @('en', 'fr', 'ar') {
        # https://learn.microsoft.com/en-us/entra/fundamentals/security-defaults
        $table = & (Get-Module -Name M365ChecklistReader) { param($code) Get-StringTable -Language $code } $_
        $words = @{ en = 'If you already have Conditional Access policies, stay with Conditional Access: do not switch them off for security defaults.'; fr = [string]::Concat('Si vous avez d', [char]0x00E9, 'j', [char]0x00E0, ' des strat', [char]0x00E9, 'gies'); ar = [string]::Join('', @([char[]]@(0x0625, 0x0630, 0x0627, 0x0020, 0x0643, 0x0627, 0x0646, 0x062A, 0x0020, 0x0644, 0x062F, 0x064A, 0x0643, 0x0645))) }
        [string]$table['check.A5.next.Fail'] | Should -Match ([regex]::Escape($words[$_]))
    }
    It 'does not pass with <Case>' -ForEach @(
        @{ Case = 'a guest'; Name = 'userType'; Value = 'Guest' }
        @{ Case = 'an outside account that was changed to a member'; Name = 'principalUpn'; Value = 'eve_example.net#EXT#@contoso.onmicrosoft.com' }
        @{ Case = 'an account of no known type'; Name = 'userType'; Value = '' }
        @{ Case = 'an account that may or may not sign in'; Name = 'accountEnabled'; Value = $null }
        @{ Case = 'an application'; Name = 'principalType'; Value = 'servicePrincipal' }
        @{ Case = 'a holder of an unknown kind'; Name = 'principalType'; Value = 'somethingNew' }
    ) {
        $snapshot = Get-PassingSnapshot -Id 'A1'
        Set-TestField -Target $snapshot.sections.roleAssignments.data.assignments[0] -Name $Name -Value $Value
        (Get-TestResult -Snapshot $snapshot -Id 'A1')[0].Status | Should -Not -BeExactly 'Pass'
    }
}

Describe 'From a pass: check 6, sign-in methods' {
    It 'does not pass with <Case>' -ForEach @(
        @{ Case = 'text messages on'; Method = 'Sms'; Name = 'state'; Value = 'enabled' }
        @{ Case = 'text messages in a state that is not known'; Method = 'Sms'; Name = 'state'; Value = 'unknownFutureValue' }
        @{ Case = 'voice calls on'; Method = 'Voice'; Name = 'state'; Value = 'enabled' }
        @{ Case = 'voice calls in no state'; Method = 'Voice'; Name = 'state'; Value = $null }
    ) {
        $snapshot = Get-PassingSnapshot -Id 'A6'
        Set-TestField -Target @($snapshot.sections.authenticationMethodsPolicy.data.methods | Where-Object { $_.id -eq $Method })[0] -Name $Name -Value $Value
        (Get-TestResult -Snapshot $snapshot -Id 'A6')[0].Status | Should -Not -BeExactly 'Pass'
    }
    It 'does not pass with the move from the older settings in the state "<_>"' -ForEach @('preMigration', 'migrationInProgress', 'unknownFutureValue', '') {
        $snapshot = Get-PassingSnapshot -Id 'A6'
        $snapshot.sections.authenticationMethodsPolicy.data.policyMigrationState = $_
        (Get-TestResult -Snapshot $snapshot -Id 'A6')[0].Status | Should -Not -BeExactly 'Pass'
    }
}

# https://learn.microsoft.com/en-us/entra/identity/authentication/concept-sms-voice-retirement-experience
# After the change Microsoft keeps text messages switched on, so that people who have
# only a phone number can register a passkey. The date of the read decides, not the
# version of the tool.
Describe 'Check 6 on both sides of 1 February 2027' {
    It 'gives <Status> for text messages alone in a read of <Date>' -ForEach @(
        @{ Date = '2026-12-25T09:00:00Z'; Status = 'Fail' }
        @{ Date = '2027-01-31T23:59:59Z'; Status = 'Fail' }
        @{ Date = '2027-02-01T00:00:00Z'; Status = 'Manual' }
        @{ Date = '2027-08-01T09:00:00Z'; Status = 'Manual' }
        @{ Date = ''; Status = 'Fail' }
    ) {
        $snapshot = Get-PassingSnapshot -Id 'A6'
        $snapshot.collectedAt = $Date
        @($snapshot.sections.authenticationMethodsPolicy.data.methods | Where-Object { $_.id -eq 'Sms' })[0].state = 'enabled'
        $result = (Get-TestResult -Snapshot $snapshot -Id 'A6')[0]
        $result.Status | Should -BeExactly $Status
        # The advice is the same on both sides of the date.
        $result.NextStep | Should -Match 'reset a forgotten password'
        $result.NextStep | Should -Match 'leave the setting on while anyone has only a phone number'
    }
    It 'still warns after the date when <Case>' -ForEach @(
        @{ Case = 'a stronger method is on for some groups only'; Part = $true; Move = 'migrationComplete' }
        @{ Case = 'the move from the older settings is not complete'; Part = $false; Move = 'migrationInProgress' }
    ) {
        $snapshot = Get-PassingSnapshot -Id 'A6'
        $snapshot.collectedAt = '2027-03-01T09:00:00Z'
        $data = $snapshot.sections.authenticationMethodsPolicy.data
        $data.policyMigrationState = $Move
        foreach ($method in $data.methods) {
            if ($method.id -eq 'Voice') { $method.state = 'enabled' }
            if ($Part -and @('Fido2', 'MicrosoftAuthenticator') -contains $method.id) { $method.allUsers = $false; $method.includedGroups = 1 }
        }
        (Get-TestResult -Snapshot $snapshot -Id 'A6')[0].Status | Should -BeExactly 'Warning'
    }
    # Microsoft: "Don't disable methods for your organization if you're using security
    # defaults." So a tenant that does that has nothing to correct.
    It 'gives <Status> with text messages on, security defaults on and the app on for <Reach>' -ForEach @(
        @{ Reach = 'everyone'; Status = 'Manual' }
        @{ Reach = 'some groups'; Status = 'Warning' }
    ) {
        $snapshot = Get-PassingSnapshot -Id 'A6'
        $snapshot.sections.securityDefaults.data.isEnabled = $true
        foreach ($method in $snapshot.sections.authenticationMethodsPolicy.data.methods) {
            if ($method.id -eq 'Sms') { $method.state = 'enabled' }
            if ($method.id -eq 'MicrosoftAuthenticator' -and $Reach -ne 'everyone') { $method.allUsers = $false; $method.includedGroups = 1 }
        }
        $result = (Get-TestResult -Snapshot $snapshot -Id 'A6')[0]
        $result.Status | Should -BeExactly $Status
        $result.NextStep | Should -Match '^Do not switch any sign-in method off while security defaults are on\.'
        if ($Status -eq 'Manual') { $result.Detail | Should -Match 'there is nothing to switch off' }
    }
    It 'still fails after the date when no stronger method is on' {
        $snapshot = Get-PassingSnapshot -Id 'A6'
        $snapshot.collectedAt = '2027-03-01T09:00:00Z'
        foreach ($method in $snapshot.sections.authenticationMethodsPolicy.data.methods) { $method.state = $(if ($method.id -eq 'Sms') { 'enabled' } else { 'disabled' }) }
        (Get-TestResult -Snapshot $snapshot -Id 'A6')[0].Status | Should -BeExactly 'Fail'
    }
}

Describe 'From a pass: check 12, who may approve applications' {
    It 'gives <Status> with the policy <Policy>' -ForEach @(
        @{ Policy = 'ManagePermissionGrantsForSelf.microsoft-user-default-legacy'; Status = 'Fail' }
        @{ Policy = 'ManagePermissionGrantsForSelf.microsoft-user-default-low'; Status = 'Warning' }
        @{ Policy = 'ManagePermissionGrantsForSelf.microsoft-user-default-recommended'; Status = 'Warning' }
        @{ Policy = 'ManagePermissionGrantsForSelf.our-own-policy'; Status = 'Warning' }
        @{ Policy = 'SomethingNew.policy'; Status = 'Warning' }
        @{ Policy = 'ManagePermissionGrantsForOwnedResource.microsoft-dynamically-managed-permissions-for-team'; Status = 'Pass' }
    ) {
        $snapshot = Get-PassingSnapshot -Id 'B12'
        $snapshot.sections.authorizationPolicy.data.permissionGrantPoliciesAssigned = @($Policy)
        (Get-TestResult -Snapshot $snapshot -Id 'B12')[0].Status | Should -BeExactly $Status
    }
    It 'does not say that requests go to an administrator, which a pass does not show' {
        $snapshot = Get-PassingSnapshot -Id 'B12'
        $snapshot.sections.authorizationPolicy.data.adminConsentWorkflowEnabled = $false
        $snapshot.sections.authorizationPolicy.data.permissionGrantPoliciesAssigned = @('ManagePermissionGrantsForOwnedResource.microsoft-dynamically-managed-permissions-for-team')
        $result = (Get-TestResult -Snapshot $snapshot -Id 'B12')[0]
        $result.Detail | Should -Not -Match 'Requests go to an administrator'
        ($result.Evidence -join "`n") | Should -Match 'This check does not cover them'
    }
}

# https://www.rfc-editor.org/rfc/rfc7208.txt, sections 4.6, 4.6.4 and 12
Describe 'From a pass: check 13, the SPF record' {
    It 'gives <Status> for "<Record>"' -ForEach @(
        @{ Status = 'Pass'; Record = 'v=spf1 include:spf.protection.outlook.com -all' }
        @{ Status = 'Pass'; Record = 'v=spf1 ip4:192.0.2.0/24 ip6:2001:db8::/32 a mx a:mail.example.com/28 mx:example.com//64 ~all' }
        @{ Status = 'Pass'; Record = 'V=SPF1 +IP4:192.0.2.1 exists:%{i}._spf.example.com ptr:example.com exp=why.example.com x-note=anything -ALL' }
        @{ Status = 'Pass'; Record = 'v=spf1 include:_spf.example.com include:a_b.example.com. -all' }
        @{ Status = 'Fail'; Record = 'v=spf1 ipv4:192.0.2.1 -all' }
        @{ Status = 'Fail'; Record = 'v=spf1 ip4:192.0.2.999 -all' }
        @{ Status = 'Fail'; Record = 'v=spf1 ip4:192.0.2.0/33 -all' }
        @{ Status = 'Fail'; Record = 'v=spf1 ip4: -all' }
        @{ Status = 'Fail'; Record = 'v=spf1 ip6:192.0.2.1 -all' }
        @{ Status = 'Fail'; Record = 'v=spf1 include: -all' }
        @{ Status = 'Fail'; Record = 'v=spf1 include:localhost -all' }
        @{ Status = 'Fail'; Record = 'v=spf1 include=spf.protection.outlook.com -all' }
        @{ Status = 'Fail'; Record = 'v=spf1 ip4=192.0.2.1 -all' }
        @{ Status = 'Fail'; Record = 'v=spf1 include:example.com A=example.com -all' }
        @{ Status = 'Fail'; Record = 'v=spf1 include:example.com, -all' }
        @{ Status = 'Warning'; Record = 'v=spf1 exists:example.com -all' }
        @{ Status = 'Pass'; Record = 'v=spf1 ip6:2001:db8::/32 ip6:::1 ip6:2001:db8:1:2:3:4:5:6 ip6:::ffff:192.0.2.1 -all' }
        @{ Status = 'Fail'; Record = 'v=spf1 ip6:2001:db8::1::2 -all' }
        @{ Status = 'Fail'; Record = 'v=spf1 ip6:2001:db8:1:2:3:4:5 -all' }
        @{ Status = 'Fail'; Record = 'v=spf1 ip6:1:2:3:4:5:6:7:8:9 -all' }
        @{ Status = 'Fail'; Record = 'v=spf1 ip6:20011:db8:: -all' }
        @{ Status = 'Fail'; Record = 'v=spf1 ip6:::ffff:192.0.2.256 -all' }
        @{ Status = 'Pass'; Record = 'v=spf1 -exists:example.com mx -all' }
        @{ Status = 'Pass'; Record = 'v=spf1 ip4:10.0.0.0/8 -all' }
        @{ Status = 'Warning'; Record = 'v=spf1 ip4:1.0.0.0/8 ip4:2.0.0.0/8 -all' }
        @{ Status = 'Warning'; Record = 'v=spf1 ip6:2001::/16 ip6:2002::/16 -all' }
        @{ Status = 'Fail'; Record = 'v=spf1 192.0.2.1 -all' }
        @{ Status = 'Fail'; Record = 'v=spf1 somethingnew:example.com -all' }
        @{ Status = 'Fail'; Record = 'v=spf1 redirect=a.example redirect=b.example' }
        @{ Status = 'Fail'; Record = 'v=spf1 a -all. ' }
        @{ Status = 'Warning'; Record = 'v=spf1 a mx a:1.example a:2.example a:3.example a:4.example a:5.example a:6.example a:7.example a:8.example a:9.example -all' }
        @{ Status = 'Pass'; Record = 'v=spf1 a mx a:1.example a:2.example a:3.example a:4.example a:5.example a:6.example a:7.example a:8.example -all' }
        @{ Status = 'Warning'; Record = 'v=spf1 ?all -all' }
        @{ Status = 'Fail'; Record = 'v=spf1 +all -all' }
        @{ Status = 'Fail'; Record = 'v=spf1 all -all' }
        @{ Status = 'Warning'; Record = 'v=spf1 ip4:0.0.0.0/1 -all' }
        @{ Status = 'Warning'; Record = 'v=spf1 a' }
        @{ Status = 'Manual'; Record = 'v=spf1 redirect=example.net' }
    ) {
        $snapshot = Get-PassingSnapshot -Id 'C13'
        foreach ($domain in $snapshot.sections.dns.data) { $domain.spf.records = @($Record) }
        (Get-TestResult -Snapshot $snapshot -Id 'C13')[0].Status | Should -BeExactly $Status
    }
}

# https://www.rfc-editor.org/rfc/rfc6376.txt, sections 3.2 and 3.6.1
Describe 'From a pass: check 14, the DKIM keys' {
    It 'gives <Status> for a key with "<Tags>"' -ForEach @(
        @{ Status = 'Pass'; Tags = 'v=DKIM1; k=rsa; p={0}'; Key = $dkimKey }
        @{ Status = 'Pass'; Tags = 'v=DKIM1;k=rsa;p={0};n=2048,1452627113,1468351913'; Key = $dkimKey }
        @{ Status = 'Pass'; Tags = 'p={0}'; Key = $dkimKey }
        @{ Status = 'Pass'; Tags = 'v=DKIM1; t=s; h=sha1:sha256; s=email; p={0};'; Key = $dkimKey }
        @{ Status = 'Pass'; Tags = 'v=DKIM1; s=*; p={0}'; Key = $dkimKey }
        @{ Status = 'Warning'; Tags = 'v=DKIM1; k=rsa; t=y; p={0}'; Key = $dkimKey }
        @{ Status = 'Warning'; Tags = 'v=DKIM1; p={0}; t=s:y'; Key = $dkimKey }
        @{ Status = 'Warning'; Tags = 'v=DKIM2; p={0}'; Key = $dkimKey }
        @{ Status = 'Warning'; Tags = 'v=dkim1; p={0}'; Key = $dkimKey }
        @{ Status = 'Warning'; Tags = 'k=rsa; v=DKIM1; p={0}'; Key = $dkimKey }
        @{ Status = 'Warning'; Tags = 'v=DKIM1; k=foo; p={0}'; Key = $dkimKey }
        @{ Status = 'Warning'; Tags = 'v=DKIM1; h=sha1; p={0}'; Key = $dkimKey }
        @{ Status = 'Warning'; Tags = 'v=DKIM1; s=other; p={0}'; Key = $dkimKey }
        @{ Status = 'Warning'; Tags = 'v=DKIM1; p={0}!!'; Key = $dkimKey }
        @{ Status = 'Warning'; Tags = 'v=DKIM1; p={0}; p={0}'; Key = $dkimKey }
        @{ Status = 'Fail'; Tags = 'v=DKIM1; p='; Key = $dkimKey }
    ) {
        $snapshot = Get-PassingSnapshot -Id 'C14'
        foreach ($domain in $snapshot.sections.dns.data) { foreach ($selector in $domain.dkim) { $selector.records = @($Tags -f $Key); $selector.cname = '' } }
        (Get-TestResult -Snapshot $snapshot -Id 'C14')[0].Status | Should -BeExactly $Status
    }
    It 'names the key in test mode, when only one of the two is' {
        $snapshot = Get-PassingSnapshot -Id 'C14'
        $snapshot.sections.dns.data[0].dkim[1].records = @('v=DKIM1; k=rsa; t=y; p=MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAexamplekeyone')
        $result = (Get-TestResult -Snapshot $snapshot -Id 'C14')[0]
        $result.Status | Should -BeExactly 'Warning'
        ($result.Evidence -join "`n") | Should -Match 'selector2.*test mode'
        $result.NextStep | Should -Match 'test mode'
    }
    It 'warns when a selector has two keys, because the standard does not say which one counts' {
        $snapshot = Get-PassingSnapshot -Id 'C14'
        $selector = $snapshot.sections.dns.data[0].dkim[0]
        $selector.records = @(@($selector.records)[0], 'v=DKIM1; k=rsa; p=MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAexamplekeytwo')
        (Get-TestResult -Snapshot $snapshot -Id 'C14')[0].Status | Should -BeExactly 'Warning'
    }
}

# https://www.rfc-editor.org/rfc/rfc9989.txt, sections 4.7 and 4.10.1. pct is from RFC 7489.
Describe 'From a pass: check 15, the DMARC record' {
    It 'gives <Status> for "<Record>"' -ForEach @(
        @{ Status = 'Pass'; Record = 'v=DMARC1; p=reject; rua=mailto:a@example.com' }
        @{ Status = 'Pass'; Record = 'v=DMARC1;p=reject;sp=reject;np=reject;t=n;pct=100;adkim=s;aspf=r;fo=1;psd=n;x=anything' }
        @{ Status = 'Pass'; Record = 'v = DMARC1 ; p = Reject ;' }
        @{ Status = 'Fail'; Record = 'v=dmarc1; p=reject' }
        @{ Status = 'Fail'; Record = 'V=DMARC1; p=reject' }
        @{ Status = 'Fail'; Record = 'v=DMARC2; p=reject' }
        @{ Status = 'Fail'; Record = 'p=reject; v=DMARC1' }
        @{ Status = 'Fail'; Record = 'v=DMARC1 p=reject' }
        @{ Status = 'Fail'; Record = 'v=DMARC1; p=rejected' }
        @{ Status = 'Fail'; Record = 'v=DMARC1; P=reject' }
        @{ Status = 'Fail'; Record = 'v=DMARC1; p=reject; sp=non' }
        @{ Status = 'Fail'; Record = 'v=DMARC1; p=reject; sp=' }
        @{ Status = 'Fail'; Record = 'v=DMARC1; p=reject; np=non' }
        @{ Status = 'Fail'; Record = 'v=DMARC1; p=reject; p=none' }
        @{ Status = 'Fail'; Record = 'v=DMARC1; p=quarantine; sp=non' }
        @{ Status = 'Warning'; Record = 'v=DMARC1; p=reject; sp=none' }
        @{ Status = 'Warning'; Record = 'v=DMARC1; p=reject; sp=quarantine' }
        @{ Status = 'Warning'; Record = 'v=DMARC1; p=reject; np=none' }
        @{ Status = 'Warning'; Record = 'v=DMARC1; p=reject; sp=reject; np=quarantine' }
        @{ Status = 'Warning'; Record = 'v=DMARC1; p=reject; t=y' }
        @{ Status = 'Warning'; Record = 'v=DMARC1; p=reject; t=maybe' }
        @{ Status = 'Warning'; Record = 'v=DMARC1; p=reject; pct=50' }
        @{ Status = 'Warning'; Record = 'v=DMARC1; p=quarantine' }
        @{ Status = 'Warning'; Record = 'v=DMARC1; p=none' }
    ) {
        $snapshot = Get-PassingSnapshot -Id 'C15'
        foreach ($domain in $snapshot.sections.dns.data) { $domain.dmarc.records = @($Record) }
        (Get-TestResult -Snapshot $snapshot -Id 'C15')[0].Status | Should -BeExactly $Status
    }
    It 'does not tell anyone to publish a second record, or to go back to p=none without a reason: <_>' -ForEach @('v=dmarc1; p=reject', 'v=DMARC1; p=reject; sp=non') {
        $snapshot = Get-PassingSnapshot -Id 'C15'
        foreach ($domain in $snapshot.sections.dns.data) { $domain.dmarc.records = @($_) }
        $result = (Get-TestResult -Snapshot $snapshot -Id 'C15')[0]
        $result.NextStep | Should -Match 'Do not publish a second record'
        $result.NextStep | Should -Match 'unless you know that genuine senders pass'
    }
}

Describe 'Check 13 says what a receiver does with a part that is written wrongly' {
    # https://www.rfc-editor.org/rfc/rfc7208.txt, section 6: "Unrecognized modifiers
    # MUST be ignored". So "include=" is lost, and the rest of the record counts.
    It 'says "<Says>" for <Record>' -ForEach @(
        @{ Record = 'v=spf1 include=spf.protection.outlook.com -all'; Says = 'Receivers ignore that part'; Not = 'ignore the whole record' }
        @{ Record = 'v=spf1 ip4=192.0.2.1 -all'; Says = 'Receivers ignore that part'; Not = 'ignore the whole record' }
        @{ Record = 'v=spf1 ipv4:192.0.2.1 -all'; Says = 'ignore the whole record'; Not = 'ignore that part' }
        @{ Record = 'v=spf1 +include=example.com -all'; Says = 'ignore the whole record'; Not = 'ignore that part' }
    ) {
        $snapshot = Get-PassingSnapshot -Id 'C13'
        $snapshot.sections.dns.data[0].spf.records = @($Record)
        $result = (Get-TestResult -Snapshot $snapshot -Id 'C13')[0]
        $result.Status | Should -BeExactly 'Fail'
        ($result.Evidence -join "`n") | Should -Match $Says
        ($result.Evidence -join "`n") | Should -Not -Match $Not
    }
}

# https://www.rfc-editor.org/rfc/rfc9989.txt, sections 4.10, 4.10.1 and 4.10.2
Describe 'Check 15 for a domain with no record of its own' {
    BeforeAll {
        function Get-SubdomainResult {
            # mail.example.com beside example.com. -Above is what was looked up above
            # it. Without it the snapshot is one from before, which does not say.
            param($Above, [string]$MainRecord = 'v=DMARC1; p=reject; rua=mailto:d@example.com', [string]$Own = '')
            $snapshot = Get-PassingSnapshot -Id 'C15'
            $main = $snapshot.sections.dns.data[0]
            $main.dmarc.records = @($MainRecord)
            $sub = $main | ConvertTo-Json -Depth 9 | ConvertFrom-Json
            $sub.domain = 'mail.example.com'
            $sub.dmarc.records = @($Own | Where-Object { $_ -ne '' })
            if ($null -ne $Above) { Set-TestField -Target $sub.dmarc -Name 'parents' -Value @($Above); $snapshot.sections.dns.data = @($sub) }
            else { $snapshot.sections.dns.data = @($main, $sub) }
            return (Get-TestResult -Snapshot $snapshot -Id 'C15')[0]
        }
    }
    It 'gives <Status> when the main domain has "<Record>"' -ForEach @(
        @{ Status = 'Pass'; Record = 'v=DMARC1; p=reject' }
        @{ Status = 'Pass'; Record = 'v=DMARC1; p=none; sp=reject' }
        @{ Status = 'Pass'; Record = 'v=DMARC1; p=reject; np=none' }
        @{ Status = 'Warning'; Record = 'v=DMARC1; p=reject; sp=none' }
        @{ Status = 'Warning'; Record = 'v=DMARC1; p=quarantine' }
        @{ Status = 'Warning'; Record = 'v=DMARC1; p=reject; pct=50' }
        @{ Status = 'Warning'; Record = 'v=DMARC1; p=reject; t=y' }
        @{ Status = 'Fail'; Record = 'v=DMARC1; p=reject; sp=non' }
        @{ Status = 'Fail'; Record = 'v=DMARC1; p=rejct' }
        @{ Status = 'Fail'; Record = 'v=dmarc1; p=reject' }
        @{ Status = 'Fail'; Record = 'something else' }
    ) {
        $result = Get-SubdomainResult -Above @([pscustomobject]@{ name = 'example.com'; records = @($Record); error = $null }, [pscustomobject]@{ name = 'com'; records = @(); error = $null })
        $result.Status | Should -BeExactly $Status
        if ($Status -ne 'Fail') { ($result.Evidence -join "`n") | Should -Match 'mail\.example\.com: no record of its own, so the record of example\.com applies' }
    }
    It 'says to look at the main domain first when neither has a record, and never to start with a weaker one' {
        $result = Get-SubdomainResult -Above @([pscustomobject]@{ name = 'example.com'; records = @(); error = $null })
        $result.Status | Should -BeExactly 'Fail'
        $result.NextStep | Should -Match '^If this is a subdomain, look first at the DMARC record of the main domain\. It covers the subdomain too, so do not add a weaker record here\.'
    }
    It 'uses the parent in place of a record of its own that receivers ignore' {
        (Get-SubdomainResult -Own 'v=dmarc1; p=none' -Above @([pscustomobject]@{ name = 'example.com'; records = @('v=DMARC1; p=reject'); error = $null })).Status | Should -BeExactly 'Pass'
    }
    It 'keeps to its own record when that is one, however weak' {
        (Get-SubdomainResult -Own 'v=DMARC1; p=none').Status | Should -BeExactly 'Warning'
    }
    It 'does not pass when the lookup of a name above failed' {
        (Get-SubdomainResult -Above @([pscustomobject]@{ name = 'example.com'; records = @(); error = 'timeout' })).Status | Should -BeExactly 'NotAvailable'
    }
    It 'takes the main domain, not the name in between' {
        $above = @([pscustomobject]@{ name = 'b.example.com'; records = @('v=DMARC1; p=reject'); error = $null }, [pscustomobject]@{ name = 'example.com'; records = @('v=DMARC1; p=none'); error = $null })
        (Get-SubdomainResult -Above $above).Status | Should -BeExactly 'Warning'
        $above[0].records = @('v=DMARC1; p=reject; psd=n')
        (Get-SubdomainResult -Above $above).Status | Should -BeExactly 'Pass'
    }
    It 'takes the name just below an ending that others register under' {
        $above = @([pscustomobject]@{ name = 'example.bank'; records = @('v=DMARC1; p=reject'); error = $null }, [pscustomobject]@{ name = 'bank'; records = @('v=DMARC1; p=none; psd=y'); error = $null })
        (Get-SubdomainResult -Above $above).Status | Should -BeExactly 'Pass'
        $above[0].records = @()
        (Get-SubdomainResult -Above $above).Status | Should -BeExactly 'Warning'
    }
    It 'finds the main domain among the domains of a snapshot from before' {
        (Get-SubdomainResult).Status | Should -BeExactly 'Pass'
        (Get-SubdomainResult -MainRecord 'v=DMARC1; p=reject; sp=none').Status | Should -BeExactly 'Warning'
    }
}

Describe 'What the read looks up above a domain, and whom it counts in an excluded group' {
    AfterEach { Uninstall-CollectorStub }
    It 'looks up the names above a domain that has no DMARC record, and no others' {
        . (Join-Path -Path $PSScriptRoot -ChildPath 'CollectorStubs.ps1')
        Install-CollectorStub
        function global:Resolve-DnsName {
            param($Name, $Type, [switch]$DnsOnly, $Server)
            $global:M365StubCalls.Add([pscustomobject]@{ Command = 'Resolve-DnsName'; Name = [string]$Name })
            if (@('_dmarc.example.com', '_dmarc.example.net') -contains $Name) { return [pscustomobject]@{ Type = 'TXT'; Section = 'Answer'; Strings = @('v=DMARC1; p=reject') } }
            throw (New-Object System.ComponentModel.Win32Exception 9003)
        }
        $section = [pscustomobject]@{ status = 'Ok'; data = @([pscustomobject]@{ id = 'mail.example.com' }, [pscustomobject]@{ id = 'example.net' }) }
        $data = @(& (Get-Module -Name M365ChecklistReader) { param($s) (Get-DnsSectionSet -DomainSection $s).dns.data } $section)
        $sub = @($data | Where-Object { $_.domain -eq 'mail.example.com' })[0]
        (@($sub.dmarc.parents | ForEach-Object { $_.name }) -join ',') | Should -BeExactly 'example.com,com'
        @($sub.dmarc.parents)[0].records | Should -BeExactly 'v=DMARC1; p=reject'
        @(@($data | Where-Object { $_.domain -eq 'example.net' })[0].dmarc.parents) | Should -HaveCount 0
        @($global:M365StubCalls | Where-Object { $_.Name -eq '_dmarc.net' }) | Should -HaveCount 0
    }
    It 'counts the people in an excluded group, not the groups inside it' {
        . (Join-Path -Path $PSScriptRoot -ChildPath 'CollectorStubs.ps1')
        Install-CollectorStub
        $global:M365StubPolicy = (Get-TestSnapshot).sections.conditionalAccess.data.policies[0]
        $global:M365StubPolicy.conditions.users.excludeUsers = @()
        $global:M365StubPolicy.conditions.users.excludeGroups = @('emergency')
        $global:M365StubOther = (Get-Command -Name Invoke-MgGraphRequest).ScriptBlock
        function global:Invoke-MgGraphRequest {
            [CmdletBinding()]
            param($Method, $Uri, $OutputType)
            if ($Uri -like '*conditionalAccess/policies*') { return [pscustomobject]@{ value = @($global:M365StubPolicy) } }
            if ($Uri -like '*/groups/emergency`?*') { return [pscustomobject]@{ id = 'emergency'; visibility = $null } }
            if ($Uri -like '*/groups/emergency/transitiveMembers*') {
                return [pscustomobject]@{ value = @(
                        [pscustomobject]@{ '@odata.type' = '#microsoft.graph.group'; id = 'inner' }
                        [pscustomobject]@{ '@odata.type' = '#microsoft.graph.user'; id = '11111111-1111-1111-1111-111111111111' }
                        [pscustomobject]@{ '@odata.type' = '#microsoft.graph.user'; id = '22222222-2222-2222-2222-222222222222' }
                    )
                }
            }
            & $global:M365StubOther @PSBoundParameters
        }
        $data = (& (Get-Module -Name M365ChecklistReader) { Get-GraphSectionSet }).conditionalAccess.data
        (@($data.excludedGroupMembers)[0].memberIds -join ',') | Should -BeExactly '11111111-1111-1111-1111-111111111111,22222222-2222-2222-2222-222222222222'
        # The policy as the read keeps it, with what Microsoft Graph sends beside it.
        $snapshot = Get-TestSnapshot
        $snapshot.sections.conditionalAccess.data = $data | ConvertTo-Json -Depth 30 | ConvertFrom-Json
        (Get-TestResult -Snapshot $snapshot -Id 'A5')[0].Status | Should -BeExactly 'Pass'
        Remove-Variable -Name M365StubPolicy, M365StubOther -Scope Global
    }
}

Describe 'A policy that leaves out a group with hidden members' {
    # A Microsoft 365 group can hide its members. To list them Microsoft Graph asks
    # for Member.Read.Hidden, which the tool does not ask for. Whether the answer is
    # then an error or an empty list is not documented.
    # https://learn.microsoft.com/en-us/graph/api/group-list-transitivemembers
    BeforeAll { . (Join-Path -Path $PSScriptRoot -ChildPath 'CollectorStubs.ps1') }
    BeforeEach { Install-CollectorStub }
    AfterEach {
        Uninstall-CollectorStub
        Remove-Variable -Name PassTestPolicy, PassTestGroup, PassTestMembers, PassTestOther -Scope Global -ErrorAction SilentlyContinue
    }

    It 'gives checks 5 and 7 <Status> when the group <Case>' -ForEach @(
        @{ Case = 'hides its members'; Status = 'Warning'; Group = [pscustomobject]@{ id = 'left-out'; visibility = 'HiddenMembership' } }
        @{ Case = 'did not say whether it hides them'; Status = 'Warning'; Group = [pscustomobject]@{ id = 'left-out' } }
        @{ Case = 'hides its members, although one was named'; Status = 'Warning'; Members = @('one'); Group = [pscustomobject]@{ id = 'left-out'; visibility = 'HiddenMembership' } }
        @{ Case = 'did not say, although one was named'; Status = 'Warning'; Members = @('one'); Group = [pscustomobject]@{ id = 'left-out' } }
        @{ Case = 'is private'; Status = 'Pass'; Group = [pscustomobject]@{ id = 'left-out'; visibility = 'Private' } }
        @{ Case = 'has no visibility set'; Status = 'Pass'; Group = [pscustomobject]@{ id = 'left-out'; visibility = $null } }
    ) {
        $global:PassTestPolicy = @((Get-TestSnapshot).sections.conditionalAccess.data.policies)
        foreach ($policy in $global:PassTestPolicy) { $policy.conditions.users.excludeUsers = @(); $policy.conditions.users.excludeGroups = @('left-out') }
        $global:PassTestGroup = $Group
        $global:PassTestMembers = @($Members | Where-Object { $_ } | ForEach-Object { [pscustomobject]@{ '@odata.type' = '#microsoft.graph.user'; id = $_ } })
        $global:PassTestOther = (Get-Command -Name Invoke-MgGraphRequest).ScriptBlock
        function global:Invoke-MgGraphRequest {
            [CmdletBinding()]
            param($Method, $Uri, $OutputType)
            if ($Uri -like '*conditionalAccess/policies*') { return [pscustomobject]@{ value = $global:PassTestPolicy } }
            if ($Uri -like '*/groups/left-out`?*') { return $global:PassTestGroup }
            if ($Uri -like '*/groups/left-out/transitiveMembers*') { return [pscustomobject]@{ value = $global:PassTestMembers } }
            & $global:PassTestOther @PSBoundParameters
        }
        $data = (& (Get-Module -Name M365ChecklistReader) { Get-GraphSectionSet }).conditionalAccess.data
        $snapshot = Get-TestSnapshot
        $snapshot.sections.conditionalAccess.data = $data | ConvertTo-Json -Depth 30 | ConvertFrom-Json
        foreach ($id in @('A5', 'A7')) { (Get-TestResult -Snapshot $snapshot -Id $id)[0].Status | Should -BeExactly $Status -Because $id }
    }
    It 'gives checks 5 and 7 a Warning for an empty group in a snapshot that does not say' {
        $snapshot = Get-TestSnapshot
        foreach ($policy in $snapshot.sections.conditionalAccess.data.policies) { $policy.conditions.users.excludeUsers = @(); $policy.conditions.users.excludeGroups = @('left-out') }
        $snapshot.sections.conditionalAccess.data.excludedGroupMembers = @([pscustomobject]@{ groupId = 'left-out'; read = $true; memberIds = @() })
        foreach ($id in @('A5', 'A7')) { (Get-TestResult -Snapshot $snapshot -Id $id)[0].Status | Should -BeExactly 'Warning' -Because $id }
    }
}

# The whole answers from Microsoft's own pages, through the read and then the check.
# The addresses are in the file. The example for a list of service principals holds
# four fields and no ID, so it is no use for a test.
Describe 'Checks 6 and 12 on the answers that Microsoft documents' {
    BeforeAll {
        function Get-DocumentedResult {
            param([string]$Id, [string]$Section, $Answer)
            . (Join-Path -Path $PSScriptRoot -ChildPath 'CollectorStubs.ps1')
            Install-CollectorStub
            try {
                $global:M365StubAnswer = @{ Name = $Section; Value = $Answer; Other = (Get-Command -Name Invoke-MgGraphRequest).ScriptBlock }
                function global:Invoke-MgGraphRequest {
                    [CmdletBinding()]
                    param($Method, $Uri, $OutputType)
                    if ($Uri -like "/v1.0/policies/$($global:M365StubAnswer.Name)*") { return $global:M365StubAnswer.Value }
                    & $global:M365StubAnswer.Other @PSBoundParameters
                }
                $data = & (Get-Module -Name M365ChecklistReader) { Get-GraphSectionSet }
            }
            finally { Uninstall-CollectorStub; Remove-Variable -Name M365StubAnswer -Scope Global }
            $snapshot = Get-TestSnapshot
            $snapshot.sections.$Section = $data.$Section | ConvertTo-Json -Depth 30 | ConvertFrom-Json
            return (Get-TestResult -Snapshot $snapshot -Id $Id)[0]
        }
        $path = Join-Path -Path $PSScriptRoot -ChildPath 'fixtures\microsoft-answers.json'
        $answers = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json
    }
    It 'check 6 does not pass the example as it stands: groups are left out, and the move has not begun' {
        (Get-DocumentedResult -Id 'A6' -Section 'authenticationMethodsPolicy' -Answer $answers.authenticationMethodsPolicy).Status | Should -Not -Be 'Pass'
    }
    It 'check 6 passes it once nobody is left out and the move is complete' {
        $policy = $answers.authenticationMethodsPolicy | ConvertTo-Json -Depth 30 | ConvertFrom-Json
        $policy.policyMigrationState = 'migrationComplete'
        foreach ($method in $policy.authenticationMethodConfigurations) { $method.excludeTargets = @() }
        (Get-DocumentedResult -Id 'A6' -Section 'authenticationMethodsPolicy' -Answer $policy).Status | Should -BeExactly 'Pass'
    }
    It 'check 12 does not pass the example as it stands: people may approve applications' {
        (Get-DocumentedResult -Id 'B12' -Section 'authorizationPolicy' -Answer $answers.authorizationPolicy).Status | Should -Not -Be 'Pass'
    }
    It 'check 12 passes it once no consent policy applies to people' {
        $policy = $answers.authorizationPolicy | ConvertTo-Json -Depth 30 | ConvertFrom-Json
        $policy.defaultUserRolePermissions.permissionGrantPoliciesAssigned = @()
        (Get-DocumentedResult -Id 'B12' -Section 'authorizationPolicy' -Answer $policy).Status | Should -BeExactly 'Pass'
    }
}

Describe 'What was not read is said: checks 9, 11 and 18' {
    It 'says that the application permissions of a Microsoft application were not read, not that there are none' {
        $snapshot = Get-TestSnapshot
        $app = $snapshot.sections.servicePrincipals.data.items[0]
        $app.isMicrosoftOwned = $true
        $app.applicationPermissions = @()
        foreach ($id in @('B9', 'B11')) { (Get-TestResult -Snapshot $snapshot -Id $id)[0].ToConfirm | Should -Match "does not read the application permissions of Microsoft's own applications" }
        $results = @(Test-M365Checklist -Snapshot $snapshot)
        (ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result $results -Format Markdown) -join "`n" | Should -Match '\| Not read \|'
        (ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result $results -Format Html) -join "`n" | Should -Match '<td>Not read</td>'
    }
    It 'says in check 18 how many of the two settings were read: <Says>' -ForEach @(
        @{ Says = 'Spoof intelligence is on in the default anti-phishing policy, and at least one Safe Links policy has email on\. This does not show that everybody is covered'; Links = $true; Spoof = $true }
        @{ Says = 'only one could be read'; Links = $false; Spoof = $true }
        @{ Says = 'only one could be read'; Links = $true; Spoof = $null }
        @{ Says = 'Neither of the two settings'; Links = $false; Spoof = $null }
    ) {
        $snapshot = Get-TestSnapshot
        $snapshot.sections.exoSafeLinks.data.available = $Links
        $snapshot.sections.exoAntiPhish.data[0].enableSpoofIntelligence = $Spoof
        $result = (Get-TestResult -Snapshot $snapshot -Id 'C18')[0]
        $result.Status | Should -BeExactly 'Manual'
        $result.Detail | Should -Match $Says
    }
}

Describe 'Check 16 never passes, because hidden inbox rules are not read' {
    It 'is Manual when nothing was found, and says why' {
        $result = (Get-TestResult -Snapshot (Get-TestSnapshot) -Id 'C16')[0]
        $result.Status | Should -BeExactly 'Manual'
        $result.Detail | Should -Match 'No forwarding was found'
        $result.Detail | Should -Match 'hidden'
    }
    It 'is NotAvailable when a <Kind> did not say whether it forwards' -ForEach @(@{ Kind = 'mailbox' }, @{ Kind = 'transport rule' }) {
        $snapshot = Get-TestSnapshot
        if ($Kind -eq 'mailbox') { Set-TestField -Target $snapshot.sections.exoMailboxes.data[0] -Name 'forwardingRead' -Value $false }
        else { $snapshot.sections.exoTransportRules.data = @([pscustomobject]@{ name = 'New'; state = 'Enabled'; targets = @(); targetsRead = $false }) }
        (Get-TestResult -Snapshot $snapshot -Id 'C16')[0].Status | Should -BeExactly 'NotAvailable'
    }
    It 'is NotAvailable when only mailboxes that Microsoft 365 makes came back' {
        $snapshot = Get-TestSnapshot
        $snapshot.sections.exoMailboxes.data = @([pscustomobject]@{ primarySmtpAddress = 'DiscoverySearchMailbox{1}@example.com'; recipientTypeDetails = 'DiscoveryMailbox'; auditEnabled = $true })
        (Get-TestResult -Snapshot $snapshot -Id 'C16')[0].Status | Should -BeExactly 'NotAvailable'
    }
}

Describe 'What the read keeps of a forwarding field that did not come back' {
    BeforeAll { . (Join-Path -Path $PSScriptRoot -ChildPath 'CollectorStubs.ps1') }
    BeforeEach { Install-CollectorStub }
    AfterEach { Uninstall-CollectorStub }

    It 'keeps "not known" for <Case>, and check 16 is NotAvailable' -ForEach @(
        @{ Case = 'a mailbox' }
        @{ Case = 'an inbox rule' }
        @{ Case = 'a transport rule' }
    ) {
        $whole = [pscustomobject]@{ PrimarySmtpAddress = 'ada@example.com'; Name = 'ada'; RecipientTypeDetails = 'UserMailbox'; ForwardingSmtpAddress = $null; ForwardingAddress = $null; AuditEnabled = $true }
        $global:PassTestMailbox = $whole
        if ($Case -eq 'a mailbox') { $global:PassTestMailbox = $whole | Select-Object -Property PrimarySmtpAddress, Name, RecipientTypeDetails, AuditEnabled }
        $global:PassTestRule = [pscustomobject]@{ Name = 'Rule'; Enabled = $true; ForwardTo = $null; ForwardAsAttachmentTo = $null; RedirectTo = $null }
        if ($Case -eq 'an inbox rule') { $global:PassTestRule = [pscustomobject]@{ Name = 'Rule'; Enabled = $true; ForwardTo = $null } }
        $global:PassTestTransport = [pscustomobject]@{ Name = 'Rule'; State = 'Enabled'; RedirectMessageTo = $null; BlindCopyTo = $null; CopyTo = $null; AddToRecipients = $null }
        if ($Case -eq 'a transport rule') { $global:PassTestTransport = [pscustomobject]@{ Name = 'Rule'; State = 'Enabled'; RedirectMessageTo = $null } }
        function global:Get-Mailbox { param($ResultSize) $global:PassTestMailbox }
        function global:Get-InboxRule { param($Mailbox) $global:PassTestRule }
        function global:Get-TransportRule { $global:PassTestTransport }
        try {
            $snapshot = Get-M365ChecklistSnapshot -SkipDns -WarningAction SilentlyContinue
            (Get-TestResult -Snapshot $snapshot -Id 'C16')[0].Status | Should -BeExactly 'NotAvailable'
        }
        finally { Remove-Variable -Name PassTestMailbox, PassTestRule, PassTestTransport -Scope Global -ErrorAction SilentlyContinue }
    }
    It 'takes a field that came back empty as no forwarding' {
        function global:Get-Mailbox { param($ResultSize) [pscustomobject]@{ PrimarySmtpAddress = 'ada@example.com'; Name = 'ada'; RecipientTypeDetails = 'UserMailbox'; ForwardingSmtpAddress = $null; ForwardingAddress = $null; AuditEnabled = $true } }
        function global:Get-InboxRule { param($Mailbox) [pscustomobject]@{ Name = 'Move'; Enabled = $true; ForwardTo = $null; ForwardAsAttachmentTo = $null; RedirectTo = $null } }
        function global:Get-TransportRule { [pscustomobject]@{ Name = 'Rule'; State = 'Enabled'; RedirectMessageTo = $null; BlindCopyTo = $null; CopyTo = $null; AddToRecipients = $null } }
        $snapshot = Get-M365ChecklistSnapshot -SkipDns -WarningAction SilentlyContinue
        (Get-TestResult -Snapshot $snapshot -Id 'C16')[0].Status | Should -BeExactly 'Manual'
    }
}

Describe 'Check 16 with an account that may not read inbox rules' {
    # Microsoft documents that Get-InboxRule does not work with the Global Reader
    # role. It does not say whether the answer is an error or an empty list.
    # https://learn.microsoft.com/en-us/powershell/module/exchangepowershell/get-inboxrule
    BeforeAll { . (Join-Path -Path $PSScriptRoot -ChildPath 'CollectorStubs.ps1') }
    BeforeEach { Install-CollectorStub }
    AfterEach { Uninstall-CollectorStub }

    It 'is <Status> when the answer is <Case>, and never says that there are no rules' -ForEach @(
        @{ Case = 'a refusal'; Status = 'NotAvailable'; Answer = { throw 'Access was denied.' } }
        @{ Case = 'that the command does not exist'; Status = 'NotAvailable'; Answer = { throw (New-Object -TypeName System.Management.Automation.CommandNotFoundException -ArgumentList 'The term is not recognized.') } }
        @{ Case = 'empty, with no error'; Status = 'Manual'; Answer = { } }
    ) {
        $global:PassTestAnswer = $Answer
        function global:Get-Mailbox { param($ResultSize) [pscustomobject]@{ PrimarySmtpAddress = 'ada@example.com'; Name = 'ada'; RecipientTypeDetails = 'UserMailbox'; ForwardingSmtpAddress = $null; ForwardingAddress = $null; AuditEnabled = $true } }
        function global:Get-InboxRule { param($Mailbox) & $global:PassTestAnswer }
        try {
            $snapshot = Get-M365ChecklistSnapshot -SkipDns -WarningAction SilentlyContinue
            $result = (Get-TestResult -Snapshot $snapshot -Id 'C16')[0]
            $result.Status | Should -BeExactly $Status
            $result.ToConfirm | Should -Match 'Global Reader'
            $result.ToConfirm | Should -Match 'an empty answer does not show that there are no rules'
        }
        finally { Remove-Variable -Name PassTestAnswer -Scope Global -ErrorAction SilentlyContinue }
    }
    It 'says in the report how a person can look for hidden rules: <Language>' -ForEach @(@{ Language = 'en' }, @{ Language = 'fr' }, @{ Language = 'ar' }) {
        $text = & (Get-Module -Name M365ChecklistReader) { param($l) Get-Text -Id 'c16.closing' -Language $l } $Language
        $text.Contains('Get-InboxRule -Mailbox person@example.com -IncludeHidden | Format-List Name, Enabled, ForwardTo, ForwardAsAttachmentTo, RedirectTo') | Should -BeTrue
    }
}

Describe 'Checks 5 and 7: older mail programs, and who is left out' {
    # https://learn.microsoft.com/en-us/entra/identity/conditional-access/concept-conditional-access-conditions
    # https://learn.microsoft.com/en-us/entra/identity/role-based-access-control/security-emergency-access
    BeforeAll {
        $modern = @('browser', 'mobileAppsAndDesktopClients')
        $ada = '11111111-1111-1111-1111-111111111111'
        $ben = '33333333-3333-3333-3333-333333333333'
        $scanner = '77777777-7777-7777-7777-777777777777'
        function Get-Two {
            # The policy for multi-factor sign-in and the one that blocks, of the good example.
            param($Snapshot)
            $all = @($Snapshot.sections.conditionalAccess.data.policies)
            return @{ Mfa = $all[0]; Block = $all[1] }
        }
    }
    It 'gives check 5 as <Status> when the policy covers <Case>' -ForEach @(
        @{ Case = 'browsers and modern apps, and nothing blocks the older ones'; Status = 'Warning'; Named = $true; Change = { param($m, $b) $m.conditions.clientAppTypes = $modern; $b.state = 'disabled' } }
        @{ Case = 'browsers and modern apps, and the block is report-only'; Status = 'Warning'; Named = $true; Change = { param($m, $b) $m.conditions.clientAppTypes = $modern; $b.state = 'enabledForReportingButNotEnforced' } }
        @{ Case = 'browsers and modern apps, and the block leaves out Exchange ActiveSync'; Status = 'Warning'; Named = $true; Change = { param($m, $b) $m.conditions.clientAppTypes = $modern; $b.conditions.clientAppTypes = @('other') } }
        @{ Case = 'browsers and modern apps, and the block leaves out an application'; Status = 'Warning'; Named = $true; Change = { param($m, $b) $m.conditions.clientAppTypes = $modern; $b.conditions.applications.excludeApplications = @('x') } }
        @{ Case = 'browsers and modern apps, and the block leaves out a scanner'; Status = 'Warning'; Named = $true; Change = { param($m, $b) $m.conditions.clientAppTypes = $modern; $b.conditions.users.excludeUsers = @($scanner) } }
        @{ Case = 'browsers and modern apps, and a whole policy blocks the older ones'; Status = 'Pass'; Named = $false; Change = { param($m, $b) $m.conditions.clientAppTypes = $modern; $null = $b } }
        @{ Case = 'all types, and nothing blocks the older ones'; Status = 'Pass'; Named = $false; Change = { param($m, $b) $null = $m; $b.state = 'disabled' } }
        @{ Case = 'the four types by name'; Status = 'Pass'; Named = $false; Change = { param($m, $b) $m.conditions.clientAppTypes = $modern + @('exchangeActiveSync', 'other'); $b.state = 'disabled' } }
    ) {
        $snapshot = Get-PassingSnapshot -Id 'A5'
        $two = Get-Two -Snapshot $snapshot
        & $Change $two.Mfa $two.Block
        $result = (Get-TestResult -Snapshot $snapshot -Id 'A5')[0]
        $result.Status | Should -BeExactly $Status
        (($result.Evidence -join "`n") -match 'does not cover older mail programs') | Should -Be $Named
    }
    It 'gives check <Id> as <Status> when the policy leaves out <Case>' -ForEach @(
        foreach ($id in @('A5', 'A7')) {
            @{ Id = $id; Case = 'a scanner that no role names'; Status = 'Warning'; Says = '77777777-7777-7777-7777-777777777777'; Change = { param($s, $u) $null = $s; $u.excludeUsers = @($scanner) } }
            @{ Id = $id; Case = 'a scanner with a mailbox'; Status = 'Warning'; Says = 'scanner@example\.com'; Change = { param($s, $u) $u.excludeUsers = @($scanner.ToUpperInvariant()); $s.sections.exoMailboxes.data[0].externalDirectoryObjectId = $scanner; $s.sections.exoMailboxes.data[0].primarySmtpAddress = 'scanner@example.com' } }
            @{ Id = $id; Case = 'an administrator with a smaller role'; Status = 'Warning'; Says = 'ben@example\.com'; Change = { param($s, $u) $null = $s; $u.excludeUsers = @($ben) } }
            @{ Id = $id; Case = 'a member of a group'; Status = 'Warning'; Says = 'ben@example\.com'; Change = { param($s, $u) $u.excludeUsers = @(); $u.excludeGroups = @('g'); $s.sections.conditionalAccess.data.excludedGroupMembers = @([pscustomobject]@{ groupId = 'g'; read = $true; hidesMembers = $false; memberIds = @($ben) }) } }
            @{ Id = $id; Case = 'an administrator who is only eligible'; Status = 'Warning'; Says = 'ada@example\.com'; Change = { param($s, $u) $u.excludeUsers = @($ada); @($s.sections.roleAssignments.data.assignments)[0].assignmentType = 'Eligible' } }
            @{ Id = $id; Case = 'someone, and the roles were not read'; Status = 'Warning'; Says = 'administrator roles were not read'; Change = { param($s, $u) $u.excludeUsers = @($ada); $s.sections.roleAssignments = [pscustomobject]@{ status = 'failed'; reason = 'x'; code = 'Permission'; data = $null } } }
            @{ Id = $id; Case = 'two Global Administrators'; Status = 'Pass'; Says = ''; Change = { param($s, $u) $null = $s; $u.excludeUsers = @($ada, '22222222-2222-2222-2222-222222222222') } }
            @{ Id = $id; Case = 'the account of the directory synchronisation'; Status = 'Pass'; Says = ''; Change = { param($s, $u) $u.excludeUsers = @($ben); @($s.sections.roleAssignments.data.assignments)[2].roleTemplateId = 'd29b2b05-8046-44ba-8758-1e26182fcf32' } }
            @{ Id = $id; Case = 'nobody'; Status = 'Pass'; Says = ''; Change = { param($s, $u) $null = $s; $u.excludeUsers = @() } }
        }
    ) {
        $snapshot = Get-PassingSnapshot -Id $Id
        $two = Get-Two -Snapshot $snapshot
        & $Change $snapshot $(if ($Id -eq 'A5') { $two.Mfa } else { $two.Block }).conditions.users
        $result = (Get-TestResult -Snapshot $snapshot -Id $Id)[0]
        $result.Status | Should -BeExactly $Status
        if ($Says) { ($result.Evidence -join "`n") | Should -Match $Says }
    }
}

Describe 'From a pass: check 17, mailbox auditing' {
    It 'does not pass with <Case>' -ForEach @(
        @{ Case = 'only a discovery mailbox'; Status = 'NotAvailable'; Change = { param($s) $s.sections.exoMailboxes.data = @([pscustomobject]@{ primarySmtpAddress = 'DiscoverySearchMailbox{1}@example.com'; recipientTypeDetails = 'DiscoveryMailbox'; auditEnabled = $true }) } }
        @{ Case = 'no mailbox'; Status = 'NotAvailable'; Change = { param($s) $s.sections.exoMailboxes.data = @() } }
        @{ Case = 'a mailbox that did not say'; Status = 'NotAvailable'; Change = { param($s) $s.sections.exoMailboxes.data[0].auditEnabled = $null } }
        @{ Case = 'a mailbox of a new kind with auditing off'; Status = 'Warning'; Change = { param($s) $s.sections.exoMailboxes.data[0].recipientTypeDetails = 'SomethingNew'; $s.sections.exoMailboxes.data[0].auditEnabled = $false } }
        @{ Case = 'only room and equipment mailboxes'; Status = 'NotAvailable'; Change = { param($s) $s.sections.exoMailboxes.data = @($s.sections.exoMailboxes.data | Select-Object -First 2); $s.sections.exoMailboxes.data[0].recipientTypeDetails = 'RoomMailbox'; $s.sections.exoMailboxes.data[1].recipientTypeDetails = 'EquipmentMailbox' } }
        @{ Case = 'an account that bypasses auditing'; Status = 'Warning'; Change = { param($s) $s.sections.exoAuditBypass.data = @('svc') } }
        @{ Case = 'an organisation that did not say'; Status = 'NotAvailable'; Change = { param($s) $s.sections.exoOrganizationConfig.data.auditDisabled = $null } }
    ) {
        $snapshot = Get-PassingSnapshot -Id 'C17'
        & $Change $snapshot
        (Get-TestResult -Snapshot $snapshot -Id 'C17')[0].Status | Should -BeExactly $Status
    }
}

Describe 'From a pass: check 10, applications with no recent sign-in' {
    It 'does not pass with <Case>' -ForEach @(
        @{ Case = 'no list of applications'; Change = { param($s) $s.sections.servicePrincipals.data.items = $null } }
        @{ Case = 'an application that never signed in'; Change = { param($s) $s.sections.servicePrincipalSignInActivity.data = @([pscustomobject]@{ appId = '00000003-0000-0000-c000-000000000000'; lastSignInDateTime = '2026-11-29T06:00:00Z' }) } }
        @{ Case = 'an application that did not say whether it is switched on'; Change = { param($s) $s.sections.servicePrincipals.data.items[0].accountEnabled = $null; $s.sections.servicePrincipalSignInActivity.data = @([pscustomobject]@{ appId = '00000003-0000-0000-c000-000000000000'; lastSignInDateTime = '2026-11-29T06:00:00Z' }) } }
        @{ Case = 'a report with no dates'; Change = { param($s) foreach ($entry in $s.sections.servicePrincipalSignInActivity.data) { $entry.lastSignInDateTime = $null } } }
    ) {
        $snapshot = Get-PassingSnapshot -Id 'B10'
        & $Change $snapshot
        (Get-TestResult -Snapshot $snapshot -Id 'B10')[0].Status | Should -Not -BeExactly 'Pass'
    }
}

Describe 'This file covers every check that can pass' {
    It 'has cases for each check that passes with the good example' {
        $passing = @(Test-M365Checklist -Snapshot (Get-TestSnapshot) | Where-Object { $_.Status -eq 'Pass' } | ForEach-Object { [string]$_.Id })
        $text = [System.IO.File]::ReadAllText((Join-Path -Path $PSScriptRoot -ChildPath 'Pass.Tests.ps1'))
        foreach ($id in $passing) { $text | Should -Match "'$id'" -Because "check $id can pass" }
        # A check that starts to pass has to get its cases here first.
        ($passing -join ',') | Should -BeExactly 'A1,A5,A6,A7,B10,B12,C13,C14,C15,C17'
    }
}

Describe 'Next steps that are followed word for word: checks 1 to 3, 5 to 8, 11, 13, 15, 16, 18, 19, 21 and 22' {
    # Small companies: one administrator, a shared mailbox that a program uses, a VPN
    # that asks for a second step, an authenticator app that only the older settings
    # allow. Each text is read from the top, so the order of the words is tested too.
    # https://learn.microsoft.com/en-us/entra/identity/authentication/how-to-authentication-methods-manage
    # https://learn.microsoft.com/en-us/entra/identity/authentication/concept-sms-voice-retirement-experience
    # https://learn.microsoft.com/en-us/defender-office-365/outbound-spam-policies-external-email-forwarding
    BeforeAll {
        $tables = & (Get-Module -Name M365ChecklistReader) { @{ en = (Get-StringTable -Language 'en'); fr = (Get-StringTable -Language 'fr'); ar = (Get-StringTable -Language 'ar') } }
        function Test-Order {
            # Each of the parts stands in the text, one after the other.
            param([string]$Text, [string[]]$Part)
            $from = 0
            foreach ($one in $Part) {
                $at = $Text.IndexOf($one, $from, [System.StringComparison]::Ordinal)
                if ($at -lt 0) { return "Not there, or too early: $one" }
                $from = $at + $one.Length
            }
            return ''
        }
    }
    It '<Id>: <Case>' -ForEach @(
        @{ Id = 'check.A1.next.Fail'; Case = 'what the account is used for comes before the change'; Part = @('set one up first', 'Before you take the role from anyone, find out what the account is used for', 'that both hold the role', 'Then change one account at a time') }
        @{ Id = 'check.A1.next.Warning'; Case = 'who it is comes first, and an administrator stays'; Part = @('before you change anything', 'Before you take the role away, test that another Global Administrator, in the business, can sign in', 'make the same test, then block its sign-in and get help', 'Delete nothing until then') }
        @{ Id = 'check.A5.next.Fail'; Case = 'an emergency account, and programs with a password'; Part = @('If there is no emergency account, set one up first', 'whichever way you choose', 'Then choose one way') }
        @{ Id = 'check.A5.next.Warning'; Case = 'the emergency account works before the policy is changed'; Part = @('Keep the emergency account left out', 'test that it can sign in before you change the policy', 'in report-only mode first') }
        @{ Id = 'check.A7.next.Fail'; Case = 'report-only mode before the policy is on'; Part = @('Look in the sign-in logs', 'Then block the older methods in one of two ways', 'start in report-only mode', 'test that the emergency account can sign in, and only then switch it on', 'follow the steps of check 5 first') }
        @{ Id = 'check.A7.next.Warning'; Case = 'the present policy stays on'; Part = @('keep the emergency account left out, as Microsoft recommends, and test that it can sign in', 'in a copy of the policy in report-only mode first, and leave the present policy on') }
        @{ Id = 'check.B11.next.Warning'; Case = 'the permissions are recorded before one is taken away'; Part = @('First ask the supplier', 'record all the permissions', 'cannot put it back', 'Take away one at a time', 'Do not delete it') }
        @{ Id = 'check.C13.next.Fail'; Case = 'a service that was forgotten'; Part = @('ends in -all or ~all', 'Use ~all until you are sure that no service is missing') }
        @{ Id = 'check.C15.next.Warning'; Case = 'the reports come before each step'; Part = @('Read the DMARC reports first', 'must pass', 'for some weeks at each step', 'go back one step') }
        @{ Id = 'check.A2.next.Warning'; Case = 'what the role is used for comes first'; Part = @('what the role is used for', 'Take a role away only after that, one at a time') }
        @{ Id = 'a2.manual.confirm'; Case = 'the account that synchronises the directory keeps its role'; Part = @('before you know what it does', 'Leave the role Directory Synchronization Accounts alone', 'Then remove the roles that are no longer needed, one at a time') }
        @{ Id = 'check.A3.next.Warning'; Case = 'the business has an administrator of its own'; Part = @('holds a Global Administrator account, and test that this account can sign in', 'what stops when its access ends', 'Only then remove it') }
        @{ Id = 'a8.confirm'; Case = 'the logs are saved before they expire'; Part = @('download the logs the same day', 'after 30 days, or after seven', 'Do not delete the account') }
        @{ Id = 'check.D19.confirm'; Case = 'the maker is asked before a lock is set'; Part = @('If there is no lock yet, ask the maker of the backup product first', 'the next copy finished') }
        @{ Id = 'check.D21.confirm'; Case = 'a key in use keeps its rights'; Part = @('Do not take rights away from a key that is in use before', 'Do not shorten the time', 'before you have restored one mailbox, to a separate place, from a copy that stays', 'the next copy finished') }
        @{ Id = 'check.D22.confirm'; Case = 'a longer time is not shortened'; Part = @('at least as long', 'If they are kept longer than mail, leave that as it is.') }
        @{ Id = 'check.A6.next.Fail'; Case = 'the VPN is tested before text messages go off'; Part = @('for a group that the person is in', 'also the VPN and Remote Desktop, where a passkey may not work', 'Only then switch text-message codes off') }
        @{ Id = 'check.A6.next.Warning'; Case = 'the older methods go off one by one, and the move is finished last'; Part = @("set it to 'in progress'", 'must be on in the new policy too', 'also another authenticator app', 'Then, if security defaults will stay off, switch the older methods off one by one', 'test after each one', 'Only then switch voice calls off and finish the move', "set the move back to 'in progress' and switch the older method on again") }
        @{ Id = 'check.C16.next.Warning'; Case = 'record, block, end the sessions, switch the rule off'; Part = @('or if nobody knows, treat it as a possible break-in', '1. Record the rule', '2. Block sign-in for that account, but first test that a Global Administrator can still sign in without it. If not, see below.', '3. Sign it out of every session', '4. Switch the rule off, but do not delete it', '5. Save the sign-in logs') }
        @{ Id = 'check.C16.next.Warning'; Case = 'the last administrator who can sign in is not blocked'; Part = @('If no Global Administrator can sign in without this account, do not block it', 'first sign in with that one, and then block the other', 'change the password', 'sign the account out of every session, and then switch the rule off', 'A transport rule belongs to no mailbox') }
        @{ Id = 'c16.auto.automatic'; Case = 'what Off does'; Part = @('Microsoft advises setting On or Off', 'back to its sender', 'So first find each mailbox whose forwarding is wanted', 'a policy of their own with On', 'Then set the default policy to Off') }
        @{ Id = 'check.C18.next.Warning'; Case = 'another filter comes first'; Part = @('only the first policy that covers a person counts', 'ask why before you switch it on', 'set up Enhanced Filtering for Connectors first', 'look in the Junk folders', 'nothing to switch on') }
    ) {
        Test-Order -Text ([string]$tables.en[$Id]) -Part $Part | Should -BeExactly ''
    }
    It 'says the same in French and Arabic: <Id>' -ForEach @(
        @{ Id = 'check.A6.next.Fail'; Word = 'VPN' }
        @{ Id = 'check.A6.next.Warning'; Word = 'VPN' }
        @{ Id = 'c16.auto.automatic'; Word = 'On.*Off.*Off.*On.*Off' }
        @{ Id = 'check.C18.next.Warning'; Word = 'Enhanced Filtering for Connectors' }
    ) {
        foreach ($code in @('fr', 'ar')) { [string]$tables[$code][$Id] | Should -Match $Word -Because $code }
    }
    It 'has as many sentences in each language: <_>' -ForEach @('check.A1.next.Fail', 'check.A1.next.Warning', 'check.A2.next.Warning', 'a2.manual.confirm', 'a2.syncRole', 'check.A3.next.Warning', 'check.A5.next.Fail', 'check.A5.next.Warning', 'check.A7.next.Fail', 'a8.confirm', 'check.B11.next.Warning', 'check.C13.next.Fail', 'check.C15.next.Warning', 'check.D19.confirm', 'check.D21.confirm', 'check.D22.confirm', 'check.A6.next.Fail', 'check.A6.next.Warning', 'check.C16.next.Warning', 'check.C18.next.Warning', 'c18.manual.detail', 'c18.manual.one', 'c16.auto.automatic') {
        $id = $_
        $counts = @(foreach ($code in @('en', 'fr', 'ar')) { @([regex]::Matches([string]$tables[$code][$id], '\.(\s|$)')).Count })
        $counts[0] | Should -BeGreaterThan 0
        @($counts | Select-Object -Unique).Count | Should -Be 1 -Because ($counts -join ', ')
    }
    It 'says beside the role of the directory synchronisation that it must stay, and beside no other role' {
        $snapshot = Get-TestSnapshot
        $rows = @($snapshot.sections.roleAssignments.data.assignments)
        $row = $rows[0].PSObject.Copy()
        $row.roleTemplateId = 'd29b2b05-8046-44ba-8758-1e26182fcf32'
        $row.roleName = 'Directory Synchronization Accounts'
        $snapshot.sections.roleAssignments.data.assignments = $rows + @($row)
        $evidence = @((Get-TestResult -Snapshot $snapshot -Id 'A2')[0].Evidence)
        $line = @($evidence | Where-Object { $_ -match 'Do not take this role away' })
        $line | Should -HaveCount 1
        $line[0] | Should -Match '^Directory Synchronization Accounts: '
        @((Get-TestResult -Snapshot (Get-TestSnapshot) -Id 'A2')[0].Evidence | Where-Object { $_ -match 'Do not take this role away' }) | Should -HaveCount 0
    }
    It 'does not call check 18 in order when a policy for the whole company has one of the two settings off: <Case>' -ForEach @(
        @{ Case = 'spoof intelligence'; Change = { param($s) $s.sections.exoAntiPhish.data = @($s.sections.exoAntiPhish.data) + @([pscustomobject]@{ name = 'All staff'; isDefault = $false; enableSpoofIntelligence = $false }) } }
        @{ Case = 'Safe Links for email'; Change = { param($s) $s.sections.exoSafeLinks.data.policies = @($s.sections.exoSafeLinks.data.policies) + @([pscustomobject]@{ name = 'All staff'; enableSafeLinksForEmail = $false }) } }
    ) {
        $snapshot = Get-TestSnapshot
        & $Change $snapshot
        $result = (Get-TestResult -Snapshot $snapshot -Id 'C18')[0]
        $result.Status | Should -BeExactly 'Manual'
        $result.Detail | Should -Not -Match 'in order'
        $result.Detail | Should -Match 'Look at each policy in the list that has one of the two off\.'
        ($result.Evidence -join "`n") | Should -Match 'All staff'
    }
    It 'says "in order" nowhere in check 18' {
        foreach ($id in @($tables.en.Keys | Where-Object { $_ -match '^(c18\.|check\.C18\.)' })) { [string]$tables.en[$id] | Should -Not -Match '\bin order\b' -Because $id }
    }
}

Describe 'No next step tells anyone to switch off, remove or restore without the step that comes first' {
    BeforeAll {
        $table = & (Get-Module -Name M365ChecklistReader) { Get-StringTable -Language 'en' }
        # Every text that says what to do: the next steps, what to confirm on a manual check.
        $steps = @($table.Keys | Where-Object { $_ -match '^check\.\w+\.(next\.|confirm$)|^\w+\.next\.' } | Sort-Object)
        function Get-UnsafeSentence {
            # The sentences that tell a person to take something away, with nothing before
            # them, or in them, that makes it safe. "Do not remove" is not such an order.
            param([string]$Text)
            $before = ''
            foreach ($sentence in @($Text -split '(?<=[.!?])\s+')) {
                $order = $sentence -match '(?i)\b(switch(es)?\b[^.]*\boff|turn\b[^.]*\boff|remove|delete|block|restore|stop users|close (its|the) gaps?)\b'
                $denied = $sentence -match '(?i)\b(do not|never|before you|nothing|has no right)\b'
                if ($order -and -not $denied) {
                    $safe = ($before + ' ' + $sentence) -match '(?i)\b(first|test that|find out|move (what|anyone|people|anything)|only after that|confirm that nothing)\b'
                    # An account that may be broken into is blocked at once. That is the one
                    # case where waiting does the harm. The rule itself is recorded first.
                    if ($sentence -match '^Block sign-in for that account, but first test that a Global Administrator can still sign in without it') { $safe = ($before -match 'treat it as a possible break-in') }
                    if ($sentence -match '^Record the rule or setting.*, and then switch it off') { $safe = $true }
                    if ($sentence -match '(?i)\brestore\b') { $safe = ($Text -match 'to a separate place, never over') }
                    if (-not $safe) { $sentence }
                }
                $before += ' ' + $sentence
            }
        }
    }
    It 'never speaks of an only administrator without asking whether another one can sign in' {
        # A second account that nobody can sign in with does not help. The last one that
        # works is the one that counts, whatever the number of accounts.
        function Get-CountedAdministrator {
            param([string]$Text)
            if ($Text -match '(?i)\b(only|last|second|another|other) ((global )?administrators?|admin)\b' -and $Text -notmatch '(?i)\bcan (still )?sign in\b') { $Text }
        }
        @(Get-CountedAdministrator -Text 'Block it, but not if it is your only administrator account.') | Should -HaveCount 1
        @(Get-CountedAdministrator -Text 'Take the role away if there is a second administrator.') | Should -HaveCount 1
        @(Get-CountedAdministrator -Text 'Block it if another administrator can sign in.') | Should -HaveCount 0
        $found = @(foreach ($id in $steps) { foreach ($value in @($table[$id])) { if (Get-CountedAdministrator -Text ([string]$value)) { $id } } })
        ($found -join ', ') | Should -BeNullOrEmpty
        # Nor in French or Arabic. The Arabic words are written as code points.
        $arabic = -join (@(0x627, 0x644, 0x645, 0x633, 0x624, 0x648, 0x644, 0x20, 0x627, 0x644, 0x648, 0x62D, 0x64A, 0x62F) | ForEach-Object { [char]$_ })
        foreach ($pair in @(@('fr', '(?i)seul (compte )?administrateur'), @('ar', $arabic))) {
            $other = & (Get-Module -Name M365ChecklistReader) { param($code) Get-StringTable -Language $code } $pair[0]
            foreach ($id in $steps) { [string]$other[$id] | Should -Not -Match $pair[1] -Because "$($pair[0]) $id" }
        }
    }
    It 'reads enough texts to mean something' {
        $steps.Count | Should -BeGreaterThan 35
    }
    It 'finds the fault in the texts of 0.2.2, and none in a careful one' {
        @(Get-UnsafeSentence -Text 'Restore one mailbox with the business and record the date.') | Should -HaveCount 1
        @(Get-UnsafeSentence -Text 'Switch text-message codes off.') | Should -HaveCount 1
        @(Get-UnsafeSentence -Text 'Close the gaps in the policy.') | Should -HaveCount 1
        @(Get-UnsafeSentence -Text 'Do not remove the rule yet.') | Should -HaveCount 0
        @(Get-UnsafeSentence -Text 'Test that everyone can sign in. Only then switch the codes off.') | Should -HaveCount 0
    }
    It 'has no such sentence' {
        $found = @(foreach ($id in $steps) {
                foreach ($value in @($table[$id])) { foreach ($sentence in @(Get-UnsafeSentence -Text ([string]$value))) { "$id`: $sentence" } }
            })
        ($found -join "`n") | Should -BeNullOrEmpty
    }
    It 'names a separate place for a restore in <Language>' -ForEach @(
        @{ Language = 'en'; Words = 'to a separate place, never over the live mailbox' }
        @{ Language = 'fr'; Words = [string]::Concat([char]0x00E0, ' un emplacement s', [char]0x00E9, 'par', [char]0x00E9, ', jamais sur la bo') }
        @{ Language = 'ar'; Words = [string]::Join('', @([char[]]@(0x0645, 0x0643, 0x0627, 0x0646, 0x0020, 0x0645, 0x0646, 0x0641, 0x0635, 0x0644))) }
    ) {
        $text = & (Get-Module -Name M365ChecklistReader) { param($code) [string](Get-StringTable -Language $code)['check.D24.confirm'] } $Language
        $text | Should -Match ([regex]::Escape($Words))
    }
}
