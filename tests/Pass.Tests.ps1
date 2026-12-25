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
    It 'does not count a weak strength beside multi-factor sign-in when either is enough' {
        $snapshot = Get-PassingSnapshot -Id 'A5'
        $controls = (Get-TestMfaPolicy -Snapshot $snapshot).grantControls
        Set-TestField -Target $controls -Name 'authenticationStrength' -Value ([pscustomobject]@{ id = 'x'; displayName = 'Weak'; allowedCombinations = @('password') })
        Set-TestField -Target $controls -Name 'operator' -Value 'OR'
        (Get-TestResult -Snapshot $snapshot -Id 'A5')[0].Status | Should -BeExactly 'Warning'
    }
}

Describe 'From a pass: check 1, who holds the role' {
    # The tool does not read who may make themselves a member of a group. That needs a
    # permission that it does not ask for.
    It 'leaves it to a person when someone holds the role through a group' {
        $snapshot = Get-PassingSnapshot -Id 'A1'
        $snapshot.sections.roleAssignments.data.assignments[0].viaGroup = 'Admins'
        $result = (Get-TestResult -Snapshot $snapshot -Id 'A1')[0]
        $result.Status | Should -BeExactly 'Manual'
        $result.Detail | Should -Match 'through a group'
        $result.Detail | Should -Match 'Eligible assignments'
    }
    It 'still passes with a group when the tenant has no licence for eligible members' {
        $snapshot = Get-PassingSnapshot -Id 'A1'
        $data = $snapshot.sections.roleAssignments.data
        $data.assignments[0].viaGroup = 'Admins'
        Set-TestField -Target $data -Name 'eligibleRead' -Value $false
        Set-TestField -Target $data -Name 'eligibleCode' -Value 'Licence'
        (Get-TestResult -Snapshot $snapshot -Id 'A1')[0].Status | Should -BeExactly 'Pass'
    }
    It 'does not pass with <Case>' -ForEach @(
        @{ Case = 'a guest'; Name = 'userType'; Value = 'Guest' }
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
        @{ Date = '2027-02-01T00:00:00Z'; Status = 'Warning' }
        @{ Date = '2027-08-01T09:00:00Z'; Status = 'Warning' }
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
        @{ Status = 'Fail'; Record = 'v=spf1 include=example.com include:example.com, -all' }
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

Describe 'From a pass: check 17, mailbox auditing' {
    It 'does not pass with <Case>' -ForEach @(
        @{ Case = 'only a discovery mailbox'; Status = 'NotAvailable'; Change = { param($s) $s.sections.exoMailboxes.data = @([pscustomobject]@{ primarySmtpAddress = 'DiscoverySearchMailbox{1}@example.com'; recipientTypeDetails = 'DiscoveryMailbox'; auditEnabled = $true }) } }
        @{ Case = 'no mailbox'; Status = 'NotAvailable'; Change = { param($s) $s.sections.exoMailboxes.data = @() } }
        @{ Case = 'a mailbox that did not say'; Status = 'NotAvailable'; Change = { param($s) $s.sections.exoMailboxes.data[0].auditEnabled = $null } }
        @{ Case = 'a mailbox of a new kind with auditing off'; Status = 'Warning'; Change = { param($s) $s.sections.exoMailboxes.data[0].recipientTypeDetails = 'SomethingNew'; $s.sections.exoMailboxes.data[0].auditEnabled = $false } }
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
                    if ($sentence -match '(?i)\brestore\b') { $safe = ($Text -match 'to a separate place, never over') }
                    if (-not $safe) { $sentence }
                }
                $before += ' ' + $sentence
            }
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
