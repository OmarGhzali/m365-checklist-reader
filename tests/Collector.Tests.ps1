# Collector tests. Microsoft Graph, Exchange Online and DNS are replaced by stand-ins.
# No tenant is contacted and nobody signs in.

BeforeAll {
    . (Join-Path -Path $PSScriptRoot -ChildPath 'TestHelpers.ps1')
    . (Join-Path -Path $PSScriptRoot -ChildPath 'CollectorStubs.ps1')
    Import-Module (Get-TestModuleManifest) -Force
}

Describe 'Reading a tenant through stand-ins' {
    BeforeAll {
        Install-CollectorStub
        $outputFolder = Join-Path -Path $TestDrive -ChildPath 'run-one'
        $summary = Invoke-M365ChecklistReader -OutputPath $outputFolder -Html -WarningAction SilentlyContinue
        $calls = @($global:M365StubCalls.ToArray())
        $snapshotText = Get-Content -LiteralPath (Join-Path -Path $outputFolder -ChildPath 'snapshot.json') -Raw
        $snapshot = $snapshotText | ConvertFrom-Json
        $resultDocument = Get-Content -LiteralPath (Join-Path -Path $outputFolder -ChildPath 'results.json') -Raw | ConvertFrom-Json
    }
    AfterAll {
        Uninstall-CollectorStub
    }

    It 'sends only GET requests to Microsoft Graph' {
        $graphCalls = @($calls | Where-Object { $_.Command -eq 'Invoke-MgGraphRequest' })
        $graphCalls.Count | Should -BeGreaterThan 15
        @($graphCalls | Where-Object { $_.Method -cne 'GET' }) | Should -HaveCount 0
    }
    It 'neither signs in nor signs out when a session is open already' {
        @($calls | Where-Object { $_.Command -match '^(Connect|Disconnect)-' }) | Should -HaveCount 0
        @($summary.SignedOut) | Should -HaveCount 0
    }
    It 'calls only Get- commands and the DNS lookup besides Microsoft Graph' {
        $others = @($calls | Where-Object { $_.Command -ne 'Invoke-MgGraphRequest' } | ForEach-Object { $_.Command } | Sort-Object -Unique)
        @($others | Where-Object { $_ -notmatch '^Get-' -and $_ -ne 'Resolve-DnsName' }) | Should -HaveCount 0
    }
    It 'writes the snapshot, the results and both reports' {
        foreach ($name in @('snapshot.json', 'results.json', 'report.md', 'report.html')) {
            Test-Path -LiteralPath (Join-Path -Path $outputFolder -ChildPath $name) | Should -BeTrue
        }
        $summary.OutputPath | Should -Not -BeNullOrEmpty
    }
    It 'returns one result for each of the 24 checks' {
        @($resultDocument.results) | Should -HaveCount 24
        @($resultDocument.results | Where-Object { $_.Status -eq 'Error' }) | Should -HaveCount 0
    }
    It 'records the tenant in the snapshot' {
        $snapshot.schemaVersion | Should -Be 1
        $snapshot.tenant.displayName | Should -Be 'Example Trading Ltd'
        $snapshot.tenant.defaultDomain | Should -Be 'example.com'
    }
    It 'follows next-page links' {
        $snapshot.sections.signIns.status | Should -Be 'Ok'
        @($snapshot.sections.signIns.data.items) | Should -HaveCount 3
    }
    It 'expands a role held through a group, and keeps a principal it cannot identify' {
        $rows = @($snapshot.sections.roleAssignments.data.assignments)
        $rows | Should -HaveCount 4
        $viaGroup = @($rows | Where-Object { $_.viaGroup -eq 'Tenant admins' })
        $viaGroup | Should -HaveCount 1
        $viaGroup[0].principalUpn | Should -Be 'ben@example.com'
        @($rows | Where-Object { $_.principalType -eq 'unknown' }) | Should -HaveCount 1
    }
    It 'keeps the ID of a group that came back without a name: <Case>' -ForEach @(
        @{ Case = 'with a member'; Member = 'user-1' }
        @{ Case = 'with no member'; Member = '' }
    ) {
        $rows = @(& (Get-Module -Name M365ChecklistReader) {
                param($Member)
                function Get-GraphObject { param($Uri) $null = $Uri; [pscustomobject]@{ id = 'group-1'; displayName = $null } }
                function Get-GraphCollection { param($Uri) $null = $Uri; if ($Member -ne '') { [pscustomobject]@{ id = $Member } } }
                $user = [pscustomobject]@{ displayName = 'Ben'; userPrincipalName = 'ben@example.com'; userType = 'Member'; accountEnabled = $true; onPremisesSyncEnabled = $null }
                $assignment = [pscustomobject]@{ principalId = 'group-1'; roleDefinitionId = 'role-1'; directoryScopeId = '/' }
                Get-RoleAssignmentRow -Assignment $assignment -AssignmentType 'active' -RoleMap @{} -UserMap @{ 'user-1' = $user } -ServicePrincipalMap @{} -GroupCache @{}
            } $Member)
        $rows | Should -HaveCount 1
        if ($Member -ne '') { $rows[0].viaGroup | Should -BeExactly 'group-1' }
        else {
            $rows[0].principalType | Should -BeExactly 'group'
            $rows[0].principalDisplayName | Should -BeExactly 'group-1'
        }
    }
    It 'turns a missing licence into a reason, not a crash' {
        $snapshot.sections.roleAssignments.status | Should -Be 'Ok'
        $snapshot.sections.roleAssignments.data.eligibleRead | Should -Be $false
        $snapshot.sections.roleAssignments.data.eligibleReason | Should -Match 'licence does not include'
    }
    It 'turns a refused read into an unavailable section' {
        $snapshot.sections.conditionalAccess.status | Should -Be 'Unavailable'
        $snapshot.sections.conditionalAccess.reason | Should -Match 'Permission was denied'
    }
    It 'keeps no token from an error message' {
        $snapshot.sections.userRegistrationDetails.status | Should -Be 'Unavailable'
        $snapshot.sections.userRegistrationDetails.serviceMessage | Should -Match '\[removed\]'
        foreach ($pattern in (Get-TestTokenPattern)) {
            $snapshot.sections.userRegistrationDetails.serviceMessage | Should -Not -Match $pattern
        }
    }
    It 'keeps what the service said apart from the plain reason' {
        $section = $snapshot.sections.conditionalAccess
        $section.code | Should -Be 'Permission'
        $section.reason | Should -Be 'Permission was denied. The signed-in account or the granted scopes do not allow this read.'
        $section.serviceMessage | Should -Match 'Authorization_RequestDenied'
        $snapshot.sections.userRegistrationDetails.reason | Should -Be 'The read failed.'
    }
    It 'puts none of what the service said into the results or the reports' {
        foreach ($name in @('results.json', 'report.md', 'report.html')) {
            $text = Get-Content -LiteralPath (Join-Path -Path $outputFolder -ChildPath $name) -Raw
            $text | Should -Not -Match 'Response status code'
            $text | Should -Not -Match 'Authorization_RequestDenied'
            $text | Should -Not -Match 'AadPremiumLicenseRequired'
            $text | Should -Not -Match 'Service message'
        }
    }
    It 'leaves a role without a name when Microsoft Graph gives none' {
        $row = @($snapshot.sections.roleAssignments.data.assignments | Where-Object { $_.roleDefinitionId -eq 'role-not-in-the-list' })
        $row | Should -HaveCount 1
        $row[0].roleName | Should -Be ''
        $row[0].principalType | Should -Be 'servicePrincipal'
        $row[0].principalIsMicrosoft | Should -Be $true
    }
    It 'keeps the ID of a permission that the resource no longer names' {
        $app = @($snapshot.sections.servicePrincipals.data.items | Where-Object { $_.appId -eq 'app-invoice' })[0]
        @($app.applicationPermissions | Where-Object { $_.permissionId -eq 'eeeeeeee-0000-0000-0000-00000000000e' }) | Should -HaveCount 1
        $app.appOwnerOrganizationId | Should -Be '00000000-0000-0000-0000-00000000aaaa'
    }
    It 'says which user gave a delegated permission for themselves' {
        $app = @($snapshot.sections.servicePrincipals.data.items | Where-Object { $_.appId -eq 'app-invoice' })[0]
        $own = @($app.delegatedPermissions | Where-Object { $_.consentType -eq 'Principal' })
        $own | Should -HaveCount 1
        $own[0].principalUpn | Should -Be 'ben@example.com'
    }
    It 'records the account that made the read, and the reports name it' {
        $snapshot.signedInAs | Should -Be 'reader@example.com'
        (Get-Content -LiteralPath (Join-Path -Path $outputFolder -ChildPath 'report.md') -Raw) | Should -Match 'Read by: reader@example\.com'
        (Get-Content -LiteralPath (Join-Path -Path $outputFolder -ChildPath 'report.html') -Raw) | Should -Match '<dt>Read by</dt><dd>reader@example\.com</dd>'
    }
    It 'stores a date for each kind of application sign-in' {
        # PowerShell 7 turns a date in JSON into a date object, so each value is written back as text first.
        $asText = {
            param($Value)
            if ($Value -is [datetime]) { return $Value.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ', [System.Globalization.CultureInfo]::InvariantCulture) }
            return [string]$Value
        }
        $entry = @($snapshot.sections.servicePrincipalSignInActivity.data)[0]
        (& $asText $entry.lastSignInDateTime) | Should -Be '2026-11-25T06:00:00Z'
        (& $asText $entry.delegatedClientSignInDateTime) | Should -Be '2026-11-20T06:00:00Z'
        (& $asText $entry.applicationClientSignInDateTime) | Should -Be '2026-11-25T06:00:00Z'
        $entry.applicationResourceSignInDateTime | Should -BeNullOrEmpty
    }
    It 'stores no secret, hint or token in any output file' {
        foreach ($name in @('snapshot.json', 'results.json', 'report.md', 'report.html')) {
            $text = Get-Content -LiteralPath (Join-Path -Path $outputFolder -ChildPath $name) -Raw
            foreach ($pattern in (Get-TestTokenPattern)) {
                $text | Should -Not -Match $pattern
            }
            $text | Should -Not -Match 'Zx9'
            $text | Should -Not -Match '(?i)"hint"'
        }
    }
    It 'reads application permissions and delegated grants' {
        $items = @($snapshot.sections.servicePrincipals.data.items)
        $items | Should -HaveCount 1
        $items[0].displayName | Should -Be 'Invoice Sync'
        $items[0].applicationPermissions[0].permission | Should -Be 'Mail.Read'
        (@($items[0].delegatedPermissions[0].scopes) -join ',') | Should -Be 'User.Read,openid'
        $snapshot.sections.servicePrincipals.data.microsoftOwnedCount | Should -Be 1
    }
    It 'skips onmicrosoft.com and joins split DNS strings' {
        $domains = @($snapshot.sections.dns.data)
        $domains | Should -HaveCount 1
        $domains[0].domain | Should -Be 'example.com'
        @($domains[0].dmarc.records)[0] | Should -Be 'v=DMARC1; p=quarantine; rua=mailto:dmarc@example.com'
        $domains[0].dkim[0].cname | Should -Match 'onmicrosoft\.com$'
        @($domains[0].dkim[1].records) | Should -HaveCount 0
        $domains[0].dkim[1].error | Should -BeNullOrEmpty
    }
    It 'keeps only inbox rules that forward mail' {
        $rules = @($snapshot.sections.exoInboxRules.data.rules)
        $rules | Should -HaveCount 1
        $rules[0].name | Should -Be 'Copy to accounts'
    }
    It 'keeps the names and IDs of each mailbox, so that a forwarding target can be matched to it' {
        $mailboxes = @($snapshot.sections.exoMailboxes.data)
        $mailboxes | Should -HaveCount 2
        (@($mailboxes[0].PSObject.Properties.Name) -join ',') | Should -Be 'primarySmtpAddress,displayName,name,alias,identity,guid,exchangeGuid,externalDirectoryObjectId,legacyExchangeDN,recipientTypeDetails,forwardingSmtpAddress,forwardingAddress,forwardingRead,deliverToMailboxAndForward,auditEnabled'
        $mailboxes[0].displayName | Should -Be 'Ada Example'
        $mailboxes[0].name | Should -Be 'Ada Example20250101101010'
        $mailboxes[0].guid | Should -Be 'cccccccc-0000-0000-0000-000000000001'
        $mailboxes[0].legacyExchangeDN | Should -Match '^/o=ExchangeLabs/'
        $mailboxes[1].forwardingAddress | Should -Be 'Ada Example20250101101010'
        # Every value is plain text, whatever type Exchange Online returned.
        foreach ($name in @('displayName', 'name', 'alias', 'identity', 'guid', 'exchangeGuid', 'externalDirectoryObjectId', 'legacyExchangeDN')) {
            ($mailboxes[0].$name -is [string]) | Should -BeTrue
        }
    }
    It 'shows a forwarding target that Exchange Online gave as a name with the address of its mailbox' {
        $sixteen = @($resultDocument.results | Where-Object { $_.Id -eq 'C16' })[0]
        ($sixteen.Evidence -join "`n") | Should -Match 'Mailbox ben@example\.com forwards all mail to Ada Example \(ada@example\.com\)\.'
        ($sixteen.Evidence -join "`n") | Should -Not -Match 'Ada Example20250101101010'
    }
    It 'evaluates the data it read' {
        $status = @{}
        foreach ($result in @($resultDocument.results)) { $status[$result.Id] = $result.Status }
        # The role is held through a group, and the licence has no eligible assignments.
        $status['A1'] | Should -Be 'Manual'
        $status['A3'] | Should -Be 'Warning'
        $status['A5'] | Should -Be 'Pass'
        $status['A6'] | Should -Be 'Pass'
        $status['B11'] | Should -Be 'Warning'
        $status['C13'] | Should -Be 'Pass'
        $status['C14'] | Should -Be 'Warning'
        $status['C15'] | Should -Be 'Warning'
        $status['C16'] | Should -Be 'Warning'
        $status['C17'] | Should -Be 'Pass'
        $status['D19'] | Should -Be 'Manual'
    }
    It 'refuses to replace output files without -Force' {
        { Invoke-M365ChecklistReader -OutputPath $outputFolder -SnapshotPath (Join-Path -Path $outputFolder -ChildPath 'snapshot.json') } | Should -Throw
    }
    It 'names the account that made the read in results.json, as the report does' {
        $resultDocument.signedInAs | Should -Be 'reader@example.com'
        (@($resultDocument.PSObject.Properties.Name) -join ',') | Should -Be 'schemaVersion,tool,language,collectedAt,tenant,signedInAs,results'
    }
    It 'never leaves a report from an earlier run beside new results' {
        # An earlier run wrote report.html. This run is asked for no HTML report.
        $folder = Join-Path -Path $TestDrive -ChildPath 'old-report'
        $source = Join-Path -Path $outputFolder -ChildPath 'snapshot.json'
        Invoke-M365ChecklistReader -OutputPath $folder -SnapshotPath $source -Html
        $old = Join-Path -Path $folder -ChildPath 'report.html'
        Set-Content -LiteralPath $old -Value 'the report of an earlier run' -Encoding UTF8
        $resultsBefore = Get-Content -LiteralPath (Join-Path -Path $folder -ChildPath 'results.json') -Raw

        { Invoke-M365ChecklistReader -OutputPath $folder -SnapshotPath $source } | Should -Throw -ExpectedMessage '*report.html*from an earlier run*'
        # -Force replaces files. It must not write new results beside the old report.
        { Invoke-M365ChecklistReader -OutputPath $folder -SnapshotPath $source -Force } | Should -Throw -ExpectedMessage '*report.html*from an earlier run*Choose another output folder*'
        Get-Content -LiteralPath (Join-Path -Path $folder -ChildPath 'results.json') -Raw | Should -BeExactly $resultsBefore
        # The tool removes nothing.
        (Get-Content -LiteralPath $old -Raw).Trim() | Should -Be 'the report of an earlier run'

        # With -Html and -Force the report is written again, so it belongs to this run.
        Invoke-M365ChecklistReader -OutputPath $folder -SnapshotPath $source -Html -Force
        Get-Content -LiteralPath $old -Raw | Should -Match '<!DOCTYPE html>'
    }
    It 'evaluates a snapshot again in its own folder, but not beside another snapshot' {
        $folder = Join-Path -Path $TestDrive -ChildPath 'own-folder'
        New-Item -ItemType Directory -Path $folder | Out-Null
        $own = Join-Path -Path $folder -ChildPath 'snapshot.json'
        Copy-Item -LiteralPath (Join-Path -Path $outputFolder -ChildPath 'snapshot.json') -Destination $own
        Invoke-M365ChecklistReader -OutputPath $folder -SnapshotPath $own
        Test-Path -LiteralPath (Join-Path -Path $folder -ChildPath 'results.json') | Should -BeTrue
        Invoke-M365ChecklistReader -OutputPath $folder -SnapshotPath $own -Force

        # A snapshot from somewhere else must not be evaluated into this folder: the
        # snapshot.json already here would look like the source of the new results.
        $other = Join-Path -Path $TestDrive -ChildPath 'other-snapshot.json'
        Copy-Item -LiteralPath $own -Destination $other
        { Invoke-M365ChecklistReader -OutputPath $folder -SnapshotPath $other -Force } | Should -Throw -ExpectedMessage '*snapshot.json*from an earlier run*'
    }
    It 'gives the same results offline from the saved snapshot' {
        $before = $global:M365StubCalls.Count
        $second = Join-Path -Path $TestDrive -ChildPath 'run-two'
        $offline = @(Invoke-M365ChecklistReader -OutputPath $second -SnapshotPath (Join-Path -Path $outputFolder -ChildPath 'snapshot.json') -PassThru)
        $global:M365StubCalls.Count | Should -Be $before
        $offline | Should -HaveCount 24
        (@($offline | ForEach-Object { "$($_.Id)=$($_.Status)" }) -join ';') | Should -Be (@($resultDocument.results | ForEach-Object { "$($_.Id)=$($_.Status)" }) -join ';')
        Test-Path -LiteralPath (Join-Path -Path $second -ChildPath 'snapshot.json') | Should -BeFalse
    }
    It 'says which step has started, on the information stream and nowhere else' {
        $stepFolder = Join-Path -Path $TestDrive -ChildPath 'run-steps'
        $notes = $null
        $shown = @(Invoke-M365ChecklistReader -OutputPath $stepFolder -WarningAction SilentlyContinue -InformationVariable notes)
        # The command still returns its one summary object, as before.
        $shown | Should -HaveCount 1
        $steps = @($notes | Where-Object { $_.Tags -contains 'M365ChecklistReaderStep' } | ForEach-Object { [string]$_.MessageData })
        $steps.Count | Should -BeGreaterThan 10
        $steps[0] | Should -Match '^Signing in to Microsoft Graph'
        # Both sign-ins come before anything is read.
        $steps[1] | Should -Match '^Signing in to Exchange Online'
        $steps | Should -Contain 'Reading users.'
        $steps | Should -Contain 'Reading mailboxes.'
        $steps | Should -Contain 'Looking up DNS records.'
        $steps | Should -Contain 'Evaluating the 24 checks.'
        # Step names are fixed text. They hold nothing that was read from the tenant.
        ($steps -join ' ') | Should -Not -Match '(?i)example\.(com|org|net)|@'
        # The steps are the ones the plan names, in the same order.
        $plan = @(& (Get-Module -Name M365ChecklistReader) { Get-StepPlan } | ForEach-Object { [string]$_.Text })
        ($steps -join '|') | Should -Be ($plan -join '|')
    }
    It 'says on the information stream when part of a step could not be read' {
        $notes = $null
        Get-M365ChecklistSnapshot -SkipDns -WarningAction SilentlyContinue -InformationVariable notes | Out-Null
        $problems = @($notes | Where-Object { $_.Tags -contains 'M365ChecklistReaderStepProblem' } | ForEach-Object { [string]$_.MessageData })
        $problems.Count | Should -BeGreaterThan 0
        ($problems -join ' ') | Should -Match 'Permission was denied'
        foreach ($pattern in (Get-TestTokenPattern)) {
            ($problems -join ' ') | Should -Not -Match $pattern
        }
    }
    It 'refuses <Server> as a DNS server before anything is read' -ForEach @(
        @{ Server = '8.8.8.8; Remove-Item x' }
        @{ Server = 'two words' }
        @{ Server = '-Server' }
        @{ Server = '999.1.1.1' }
    ) {
        $before = $global:M365StubCalls.Count
        { Get-M365ChecklistSnapshot -DnsServer $Server -WarningAction SilentlyContinue } | Should -Throw
        $global:M365StubCalls.Count | Should -Be $before
    }
    It 'accepts <Server> as a DNS server' -ForEach @(
        @{ Server = '192.0.2.53' }
        @{ Server = '2001:db8::53' }
        @{ Server = 'dns.example.com' }
    ) {
        (& (Get-Module -Name M365ChecklistReader) { param($name) Test-DnsServerName -Name $name } $Server) | Should -BeTrue
    }
    It 'leaves a session alone when it was open already, even with -SignOut' {
        $folder = Join-Path -Path $TestDrive -ChildPath 'run-keep-session'
        $kept = Invoke-M365ChecklistReader -OutputPath $folder -SignOut -WarningAction SilentlyContinue
        @($kept.SignedOut) | Should -HaveCount 0
        @($global:M365StubCalls.ToArray() | Where-Object { $_.Command -match '^Disconnect-' }) | Should -HaveCount 0
    }
    It 'marks Exchange Online and DNS as skipped when asked' {
        $skipped = Get-M365ChecklistSnapshot -SkipExchange -SkipDns -WarningAction SilentlyContinue
        $skipped.sections.exoMailboxes.status | Should -Be 'Skipped'
        $skipped.sections.dns.status | Should -Be 'Skipped'
        $results = @(Test-M365Checklist -Snapshot $skipped)
        foreach ($id in @('C13', 'C14', 'C15', 'C16', 'C17', 'C18')) {
            @($results | Where-Object { $_.Id -eq $id })[0].Status | Should -Be 'NotAvailable'
        }
    }
}

Describe 'Signing out of the sessions the tool opened' {
    BeforeEach {
        Install-CollectorStub -NotConnected
    }
    AfterEach {
        # Clear what the module remembers about sessions, so that each test starts clean.
        & (Get-Module -Name M365ChecklistReader) { $script:SessionOpened.Graph = $false; $script:SessionOpened.Exchange = $false; $script:SessionOpened.GraphStarted = $false; $script:SessionOpened.ExchangeStarted = $false }
        Uninstall-CollectorStub
    }

    It 'signs out of both services when it connected and -SignOut is given' {
        $folder = Join-Path -Path $TestDrive -ChildPath 'sign-out-both'
        $summary = Invoke-M365ChecklistReader -OutputPath $folder -SignOut -WarningAction SilentlyContinue
        $commands = @($global:M365StubCalls.ToArray() | Where-Object { $_.Command -match '^(Connect|Disconnect)-' } | ForEach-Object { $_.Command })
        ($commands -join ',') | Should -Be 'Connect-MgGraph,Connect-ExchangeOnline,Disconnect-MgGraph,Disconnect-ExchangeOnline'
        (@($summary.SignedOut) -join ',') | Should -Be 'Microsoft Graph,Exchange Online'
        # Disconnect-ExchangeOnline must not stop to ask.
        @($global:M365StubCalls.ToArray() | Where-Object { $_.Command -eq 'Disconnect-ExchangeOnline' })[0].Confirm | Should -BeFalse
        Test-Path -LiteralPath (Join-Path -Path $folder -ChildPath 'results.json') | Should -BeTrue
    }
    It 'asks for read scopes only when it signs in' {
        Get-M365ChecklistSnapshot -SkipExchange -SkipDns -WarningAction SilentlyContinue | Out-Null
        $connect = @($global:M365StubCalls.ToArray() | Where-Object { $_.Command -eq 'Connect-MgGraph' })
        $connect | Should -HaveCount 1
        @($connect[0].Scopes).Count | Should -BeGreaterThan 0
        @($connect[0].Scopes | Where-Object { $_ -notmatch '\.Read(\.|$)' }) | Should -HaveCount 0
    }
    It 'gives the two sign-ins exactly the fixed arguments, with their values' {
        Get-M365ChecklistSnapshot -SkipDns -WarningAction SilentlyContinue | Out-Null
        $graph = @($global:M365StubCalls.ToArray() | Where-Object { $_.Command -eq 'Connect-MgGraph' })
        $graph | Should -HaveCount 1
        $graph[0].Bound | Should -BeExactly 'ContextScope=Process;ErrorAction=Stop;NoWelcome=True;Scopes=Directory.Read.All,Policy.Read.All,RoleManagement.Read.Directory,AuditLog.Read.All'
        $exchange = @($global:M365StubCalls.ToArray() | Where-Object { $_.Command -eq 'Connect-ExchangeOnline' })
        $exchange | Should -HaveCount 1
        $exchange[0].Bound | Should -BeExactly 'ErrorAction=Stop;ShowBanner=False'
    }
    It 'adds only the tenant, and only DisableWAM, when the person asks for them' {
        Get-M365ChecklistSnapshot -SkipDns -TenantId '00000000-0000-0000-0000-00000000aaaa' -OlderExchangeSignIn -WarningAction SilentlyContinue | Out-Null
        @($global:M365StubCalls.ToArray() | Where-Object { $_.Command -eq 'Connect-MgGraph' })[0].Bound | Should -BeExactly 'ContextScope=Process;ErrorAction=Stop;NoWelcome=True;Scopes=Directory.Read.All,Policy.Read.All,RoleManagement.Read.Directory,AuditLog.Read.All;TenantId=00000000-0000-0000-0000-00000000aaaa'
        @($global:M365StubCalls.ToArray() | Where-Object { $_.Command -eq 'Connect-ExchangeOnline' })[0].Bound | Should -BeExactly 'DisableWAM=True;ErrorAction=Stop;ShowBanner=False'
    }
    It 'stays signed in without -SignOut, as on the command line before' {
        $folder = Join-Path -Path $TestDrive -ChildPath 'sign-out-none'
        $summary = Invoke-M365ChecklistReader -OutputPath $folder -WarningAction SilentlyContinue
        @($summary.SignedOut) | Should -HaveCount 0
        @($global:M365StubCalls.ToArray() | Where-Object { $_.Command -match '^Disconnect-' }) | Should -HaveCount 0
    }
    It 'signs out of Microsoft Graph only when Exchange Online was skipped' {
        $folder = Join-Path -Path $TestDrive -ChildPath 'sign-out-graph'
        $summary = Invoke-M365ChecklistReader -OutputPath $folder -SkipExchange -SignOut -WarningAction SilentlyContinue
        (@($summary.SignedOut) -join ',') | Should -Be 'Microsoft Graph'
        @($global:M365StubCalls.ToArray() | Where-Object { $_.Command -eq 'Disconnect-ExchangeOnline' }) | Should -HaveCount 0
    }
    It 'signs out when the read fails after the sign-in' {
        # The stand-in fails as soon as the session is open, as a stopped read would.
        function global:Get-MgContext {
            if ($global:M365StubSession.Graph) { throw 'The read was stopped.' }
            return $null
        }
        $folder = Join-Path -Path $TestDrive -ChildPath 'sign-out-failed'
        { Invoke-M365ChecklistReader -OutputPath $folder -SkipDns -SignOut -WarningAction SilentlyContinue } | Should -Throw
        $commands = @($global:M365StubCalls.ToArray() | Where-Object { $_.Command -match '^(Connect|Disconnect)-' } | ForEach-Object { $_.Command })
        ($commands -join ',') | Should -Be 'Connect-MgGraph,Disconnect-MgGraph'
        Test-Path -LiteralPath (Join-Path -Path $folder -ChildPath 'results.json') | Should -BeFalse
    }
    It 'signs out of a Microsoft Graph session that opened although its sign-in did not return cleanly' {
        # A read that is stopped during the sign-in never reaches the line after it.
        # If the sign-in then completes, there is a session that nothing recorded.
        Uninstall-CollectorStub
        Install-CollectorStub -NotConnected -OpenThenFail Graph
        $folder = Join-Path -Path $TestDrive -ChildPath 'sign-out-late-graph'
        { Invoke-M365ChecklistReader -OutputPath $folder -SkipDns -SignOut -WarningAction SilentlyContinue } | Should -Throw
        $commands = @($global:M365StubCalls.ToArray() | Where-Object { $_.Command -match '^(Connect|Disconnect)-' } | ForEach-Object { $_.Command })
        ($commands -join ',') | Should -Be 'Connect-MgGraph,Disconnect-MgGraph'
        $global:M365StubSession.Graph | Should -BeFalse
    }
    It 'signs out of an Exchange Online session that opened although its sign-in did not return cleanly' {
        Uninstall-CollectorStub
        Install-CollectorStub -NotConnected -OpenThenFail Exchange
        $folder = Join-Path -Path $TestDrive -ChildPath 'sign-out-late-exchange'
        $summary = Invoke-M365ChecklistReader -OutputPath $folder -SkipDns -SignOut -WarningAction SilentlyContinue
        $commands = @($global:M365StubCalls.ToArray() | Where-Object { $_.Command -match '^(Connect|Disconnect)-' } | ForEach-Object { $_.Command })
        ($commands -join ',') | Should -Be 'Connect-MgGraph,Connect-ExchangeOnline,Disconnect-MgGraph,Disconnect-ExchangeOnline'
        (@($summary.SignedOut) -join ',') | Should -Be 'Microsoft Graph,Exchange Online'
        $global:M365StubSession.Exchange | Should -BeFalse
        # Nothing was read through the session that the tool did not check.
        @($global:M365StubCalls.ToArray() | Where-Object { $_.Command -eq 'Get-Mailbox' }) | Should -HaveCount 0
    }
    It 'signs out of a session that appeared only after its sign-in was left behind' {
        Uninstall-CollectorStub
        Install-CollectorStub -NotConnected
        $module = Get-Module -Name M365ChecklistReader
        # The sign-ins were started and nothing was recorded as opened.
        & $module { $script:SessionOpened.GraphStarted = $true; $script:SessionOpened.ExchangeStarted = $true }
        (@(& $module { Invoke-SessionSignOut }) -join ',') | Should -Be ''
        # Started again, and this time the sessions exist when the sign-out looks.
        & $module { $script:SessionOpened.GraphStarted = $true; $script:SessionOpened.ExchangeStarted = $true }
        $global:M365StubSession.Graph = $true
        $global:M365StubSession.Exchange = $true
        (@(& $module { Invoke-SessionSignOut }) -join ',') | Should -Be 'Microsoft Graph,Exchange Online'
        # A sign-in that was not started in this run is not followed.
        $global:M365StubSession.Graph = $true
        $global:M365StubSession.Exchange = $true
        (@(& $module { Invoke-SessionSignOut }) -join ',') | Should -Be ''
    }
    It 'does not sign out a session that failed to open' {
        Uninstall-CollectorStub
        Install-CollectorStub -NotConnected -CancelExchange
        $folder = Join-Path -Path $TestDrive -ChildPath 'sign-out-not-opened'
        $summary = Invoke-M365ChecklistReader -OutputPath $folder -SkipDns -SignOut -WarningAction SilentlyContinue
        (@($summary.SignedOut) -join ',') | Should -Be 'Microsoft Graph'
        @($global:M365StubCalls.ToArray() | Where-Object { $_.Command -eq 'Disconnect-ExchangeOnline' }) | Should -HaveCount 0
    }
    It 'does not take a session that a person opened later for one of its own' {
        # Run one: the sign-in fails and no session opens. No -SignOut.
        Uninstall-CollectorStub
        Install-CollectorStub -NotConnected -CancelExchange
        Invoke-M365ChecklistReader -OutputPath (Join-Path -Path $TestDrive -ChildPath 'sign-out-own-1') -SkipDns -WarningAction SilentlyContinue | Out-Null
        # The person signs out of Microsoft Graph, then opens both sessions by hand.
        & (Get-Module -Name M365ChecklistReader) { $script:SessionOpened.Graph = $false }
        $global:M365StubSession.Graph = $true
        $global:M365StubSession.Exchange = $true
        $global:M365StubSession.CancelExchange = $false
        $global:M365StubCalls.Clear()
        # Run two, with -SignOut: both sessions were there before it started.
        $summary = Invoke-M365ChecklistReader -OutputPath (Join-Path -Path $TestDrive -ChildPath 'sign-out-own-2') -SkipDns -SignOut -WarningAction SilentlyContinue
        @($summary.SignedOut) | Should -HaveCount 0
        @($global:M365StubCalls.ToArray() | Where-Object { $_.Command -match '^(Connect|Disconnect)-' }) | Should -HaveCount 0
    }
    It 'signs out once only' {
        $folder = Join-Path -Path $TestDrive -ChildPath 'sign-out-once'
        Invoke-M365ChecklistReader -OutputPath $folder -SkipExchange -SkipDns -SignOut -WarningAction SilentlyContinue | Out-Null
        $again = @(& (Get-Module -Name M365ChecklistReader) { Invoke-SessionSignOut })
        $again | Should -HaveCount 0
        @($global:M365StubCalls.ToArray() | Where-Object { $_.Command -eq 'Disconnect-MgGraph' }) | Should -HaveCount 1
    }
}

Describe 'A sign-in to Exchange Online that does not finish' {
    BeforeAll {
        Install-CollectorStub -NotConnected -CancelExchange
        $notes = $null
        $cancelled = Get-M365ChecklistSnapshot -SkipDns -WarningAction SilentlyContinue -InformationVariable notes
        $cancelled = ConvertTo-Json -InputObject $cancelled -Depth 30 | ConvertFrom-Json
        $cancelledResults = @(Test-M365Checklist -Snapshot $cancelled)
    }
    AfterAll {
        Uninstall-CollectorStub
    }

    It 'records that the sign-in did not finish, not that the service could not be reached' {
        $section = $cancelled.sections.exoMailboxes
        $section.status | Should -Be 'Skipped'
        $section.code | Should -Be 'SignInCancelled'
        $section.reason | Should -BeExactly 'The sign-in to Exchange Online did not finish.'
        $section.serviceMessage | Should -Be 'User canceled authentication.'
    }
    It 'says so while the read is running, at once and before anything else is read' {
        $problems = @($notes | Where-Object { $_.Tags -contains 'M365ChecklistReaderStepProblem' } | ForEach-Object { [string]$_.MessageData })
        $problems[0] | Should -BeExactly 'The sign-in to Exchange Online did not finish, so the mail checks will not be read.'
        $notice = @($notes | Where-Object { $_.Tags -contains 'M365ChecklistReaderStepNotice' } | ForEach-Object { [string]$_.MessageData })
        ($notice -join ',') | Should -Be 'SignInCancelled'
        # The notice comes before the first step that reads data.
        $order = @($notes | ForEach-Object { if ($_.Tags -contains 'M365ChecklistReaderStepNotice') { 'NOTICE' } elseif ($_.Tags -contains 'M365ChecklistReaderStep') { [string]$_.MessageData } })
        [array]::IndexOf($order, 'NOTICE') | Should -BeLessThan ([array]::IndexOf($order, 'Reading the organisation and its domains.'))
        [array]::IndexOf($order, 'NOTICE') | Should -BeGreaterThan -1
    }
    It 'never says that the person cancelled' {
        $all = @($notes | ForEach-Object { [string]$_.MessageData }) + @($cancelledResults | ForEach-Object { [string]$_.Detail })
        foreach ($format in @('Markdown', 'Html')) { $all += ConvertTo-M365ChecklistReport -Snapshot $cancelled -Result $cancelledResults -Format $format }
        foreach ($text in $all) {
            $text | Should -Not -Match '(?i)you cancell?ed|was cancell?ed|were cancell?ed|User canceled|finish the second sign-in'
        }
    }
    It 'tells the reader of check <_> what happened and what to try, in order' -ForEach @('C16', 'C17', 'C18') {
        $id = $_
        $result = @($cancelledResults | Where-Object { $_.Id -eq $id })[0]
        $result.Status | Should -Be 'NotAvailable'
        $result.ReasonCode | Should -Be 'SignInCancelled'
        $result.Detail | Should -Match 'The sign-in to Exchange Online did not finish\. Microsoft''s sign-in window reported it as cancelled\. That also happens when the window closes by itself, which has been seen with a passkey\.'
        $again = $result.Detail.IndexOf('Run the read again.')
        $method = $result.Detail.IndexOf('choose another sign-in method')
        $older = $result.Detail.IndexOf('try the older sign-in window')
        $again | Should -BeGreaterThan 0
        $method | Should -BeGreaterThan $again
        $older | Should -BeGreaterThan $method
        $result.Detail | Should -Match '-OlderExchangeSignIn'
        # Nothing is promised.
        $result.Detail | Should -Match 'It is not known to help\.'
    }
    It 'says the same in both reports, with the checks it affects' {
        foreach ($format in @('Markdown', 'Html')) {
            $report = ConvertTo-M365ChecklistReport -Snapshot $cancelled -Result $cancelledResults -Format $format
            $report | Should -Match 'Parts of the read that were missed'
            $report | Should -Match 'reported it as cancelled'
            $report | Should -Match 'choose another sign-in method'
        }
        (ConvertTo-M365ChecklistReport -Snapshot $cancelled -Result $cancelledResults -Format Markdown) | Should -Match 'This affects checks 14, 16, 17 and 18\.'
    }
    It 'still reads the rest of the tenant' {
        $cancelled.sections.roleAssignments.status | Should -Be 'Ok'
        @($cancelledResults) | Should -HaveCount 24
    }
}

Describe 'Exchange Online is read from the same tenant as Microsoft Graph' {
    BeforeAll {
        $otherTenant = '00000000-0000-0000-0000-00000000cccc'
        function Get-TestExchangeCommand {
            # The names of the Exchange Online commands that the stand-ins saw.
            return @($global:M365StubCalls.ToArray() | Where-Object { $_.Command -match '^Get-(Mailbox|InboxRule|TransportRule|AcceptedDomain|OrganizationConfig|DkimSigningConfig|AntiPhishPolicy|HostedOutboundSpamFilterPolicy|MailboxAuditBypassAssociation)$' } | ForEach-Object { $_.Command })
        }
    }
    AfterEach {
        & (Get-Module -Name M365ChecklistReader) { $script:SessionOpened.Graph = $false; $script:SessionOpened.Exchange = $false; $script:SessionOpened.GraphStarted = $false; $script:SessionOpened.ExchangeStarted = $false }
        Uninstall-CollectorStub
    }

    It 'reuses a session that is open for the same tenant' {
        Install-CollectorStub
        $snapshot = Get-M365ChecklistSnapshot -SkipDns -WarningAction SilentlyContinue
        $snapshot.sections.exoMailboxes.status | Should -Be 'Ok'
        @(Get-TestExchangeCommand).Count | Should -BeGreaterThan 0
        @($global:M365StubCalls.ToArray() | Where-Object { $_.Command -match '^(Connect|Disconnect)-' }) | Should -HaveCount 0
    }
    It 'refuses a session that is open for another tenant, and reads nothing through it' {
        Install-CollectorStub -ExchangeTenant $otherTenant
        $notes = $null
        $snapshot = Get-M365ChecklistSnapshot -SkipDns -WarningAction SilentlyContinue -InformationVariable notes
        $snapshot = ConvertTo-Json -InputObject $snapshot -Depth 30 | ConvertFrom-Json
        @(Get-TestExchangeCommand) | Should -HaveCount 0
        foreach ($name in @($snapshot.sections.PSObject.Properties.Name | Where-Object { $_ -like 'exo*' })) {
            $snapshot.sections.$name.status | Should -Be 'Skipped'
            $snapshot.sections.$name.code | Should -Be 'ExchangeOtherTenant'
            $snapshot.sections.$name.data | Should -BeNullOrEmpty
        }
        @($snapshot.sections.PSObject.Properties.Name | Where-Object { $_ -like 'exo*' }).Count | Should -Be 11
        # The session was there before the tool ran, so the tool leaves it open.
        @($global:M365StubCalls.ToArray() | Where-Object { $_.Command -match '^(Connect|Disconnect)-' }) | Should -HaveCount 0
        $snapshot.sections.roleAssignments.status | Should -Be 'Ok'
        $problems = @($notes | Where-Object { $_.Tags -contains 'M365ChecklistReaderStepProblem' } | ForEach-Object { [string]$_.MessageData })
        ($problems -join ' ') | Should -Match 'not for the tenant that is being read'

        $results = @(Test-M365Checklist -Snapshot $snapshot)
        foreach ($id in @('C16', 'C17', 'C18')) {
            $result = @($results | Where-Object { $_.Id -eq $id })[0]
            $result.Status | Should -Be 'NotAvailable'
            $result.ReasonCode | Should -Be 'ExchangeOtherTenant'
            $result.Detail | Should -Match 'for another tenant than the Microsoft Graph session'
            $result.Detail | Should -Match 'Disconnect-ExchangeOnline'
        }
        foreach ($format in @('Markdown', 'Html')) {
            $report = ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result $results -Format $format
            $report | Should -Match 'Parts of the read that were missed'
            $report | Should -Match 'Not read: Exchange Online settings\.'
            $report | Should -Match 'for another tenant than the Microsoft Graph session'
            $report | Should -Match 'with an account of the tenant that is being read'
        }
    }
    It 'refuses a new sign-in that lands in another tenant, and ends that session' {
        Install-CollectorStub -NotConnected -ConnectTenant $otherTenant
        $folder = Join-Path -Path $TestDrive -ChildPath 'other-tenant-new'
        $summary = Invoke-M365ChecklistReader -OutputPath $folder -SkipDns -WarningAction SilentlyContinue
        @(Get-TestExchangeCommand) | Should -HaveCount 0
        # The tool opened this session itself, so it ends it, even without -SignOut.
        $commands = @($global:M365StubCalls.ToArray() | Where-Object { $_.Command -match '^(Connect|Disconnect)-' } | ForEach-Object { $_.Command })
        ($commands -join ',') | Should -Be 'Connect-MgGraph,Connect-ExchangeOnline,Disconnect-ExchangeOnline'
        # The session was ended before anything was read from Microsoft Graph.
        $all = @($global:M365StubCalls.ToArray() | ForEach-Object { $_.Command })
        [array]::IndexOf($all, 'Disconnect-ExchangeOnline') | Should -BeLessThan ([array]::IndexOf($all, 'Invoke-MgGraphRequest'))
        $global:M365StubSession.Graph | Should -BeTrue
        @($summary.SignedOut) | Should -HaveCount 0
        $snapshot = Get-Content -LiteralPath (Join-Path -Path $folder -ChildPath 'snapshot.json') -Raw | ConvertFrom-Json
        $snapshot.sections.exoMailboxes.code | Should -Be 'ExchangeOtherTenant'
        $snapshot.sections.exoInboxRules.data | Should -BeNullOrEmpty
    }
    It 'names no account for the second sign-in, and passes nothing but the fixed arguments' {
        Install-CollectorStub -NotConnected
        Get-M365ChecklistSnapshot -SkipDns -WarningAction SilentlyContinue | Out-Null
        $call = @($global:M365StubCalls.ToArray() | Where-Object { $_.Command -eq 'Connect-ExchangeOnline' })
        $call | Should -HaveCount 1
        (@($call[0].Given) -join ',') | Should -Be 'ShowBanner'
    }
    It 'makes both sign-ins before it reads anything, and reads Exchange Online after the tenant was checked' {
        Install-CollectorStub -NotConnected
        Get-M365ChecklistSnapshot -SkipDns -WarningAction SilentlyContinue | Out-Null
        $all = @($global:M365StubCalls.ToArray() | ForEach-Object { $_.Command })
        ($all[0..1] -join ',') | Should -Be 'Connect-MgGraph,Connect-ExchangeOnline'
        [array]::IndexOf($all, 'Connect-ExchangeOnline') | Should -BeLessThan ([array]::IndexOf($all, 'Invoke-MgGraphRequest'))
        @(Get-TestExchangeCommand).Count | Should -BeGreaterThan 0
    }
    It 'refuses a session for another tenant with the new order too, before anything is read' {
        Install-CollectorStub -ExchangeTenant $otherTenant
        $notes = $null
        Get-M365ChecklistSnapshot -SkipDns -WarningAction SilentlyContinue -InformationVariable notes | Out-Null
        @(Get-TestExchangeCommand) | Should -HaveCount 0
        $order = @($notes | ForEach-Object { if ($_.Tags -contains 'M365ChecklistReaderStepNotice') { "NOTICE:$($_.MessageData)" } elseif ($_.Tags -contains 'M365ChecklistReaderStep') { [string]$_.MessageData } })
        [array]::IndexOf($order, 'NOTICE:ExchangeOtherTenant') | Should -Be 2
        ($order -join '|') | Should -Not -Match 'Reading mailboxes'
    }
    It 'does not read when a session does not say which tenant it is for' {
        Install-CollectorStub -ExchangeTenant ''
        $snapshot = Get-M365ChecklistSnapshot -SkipDns -WarningAction SilentlyContinue
        @(Get-TestExchangeCommand) | Should -HaveCount 0
        $snapshot.sections.exoMailboxes.code | Should -Be 'ExchangeTenantUnknown'
        $snapshot.sections.exoMailboxes.reason | Should -Match 'could not tell which tenant'
    }
}

Describe 'The older sign-in window for Exchange Online' {
    AfterEach {
        & (Get-Module -Name M365ChecklistReader) { $script:SessionOpened.Graph = $false; $script:SessionOpened.Exchange = $false; $script:SessionOpened.GraphStarted = $false; $script:SessionOpened.ExchangeStarted = $false }
        Uninstall-CollectorStub
    }

    It 'is not asked for unless the switch is given' {
        Install-CollectorStub -NotConnected
        $snapshot = Get-M365ChecklistSnapshot -SkipDns -WarningAction SilentlyContinue
        @($global:M365StubCalls.ToArray() | Where-Object { $_.Command -eq 'Connect-ExchangeOnline' })[0].DisableWAM | Should -BeFalse
        $snapshot.options.olderExchangeSignIn | Should -BeFalse
        $results = @(Test-M365Checklist -Snapshot $snapshot)
        (ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result $results -Format Markdown) | Should -Not -Match 'older sign-in window'
    }
    It 'passes DisableWAM when the switch is given and the module has it, and records the choice' {
        Install-CollectorStub -NotConnected
        $folder = Join-Path -Path $TestDrive -ChildPath 'older-sign-in'
        Invoke-M365ChecklistReader -OutputPath $folder -SkipDns -OlderExchangeSignIn -Html -WarningAction SilentlyContinue | Out-Null
        $call = @($global:M365StubCalls.ToArray() | Where-Object { $_.Command -eq 'Connect-ExchangeOnline' })[0]
        $call.DisableWAM | Should -BeTrue
        (@($call.Given) -join ',') | Should -Be 'DisableWAM,ShowBanner'
        $snapshot = Get-Content -LiteralPath (Join-Path -Path $folder -ChildPath 'snapshot.json') -Raw | ConvertFrom-Json
        $snapshot.options.olderExchangeSignIn | Should -BeTrue
        $snapshot.options.olderExchangeSignInAvailable | Should -BeTrue
        $snapshot.sections.exoMailboxes.status | Should -Be 'Ok'
        foreach ($name in @('report.md', 'report.html')) {
            (Get-Content -LiteralPath (Join-Path -Path $folder -ChildPath $name) -Raw) | Should -Match 'Exchange Online sign-in: the older sign-in window was asked for\.'
        }
    }
    It 'carries on and says so when the module has no such switch' {
        Install-CollectorStub -NotConnected -NoOlderSignIn
        $warnings = $null
        $snapshot = Get-M365ChecklistSnapshot -SkipDns -OlderExchangeSignIn -WarningVariable warnings -WarningAction SilentlyContinue
        $call = @($global:M365StubCalls.ToArray() | Where-Object { $_.Command -eq 'Connect-ExchangeOnline' })
        $call | Should -HaveCount 1
        (@($call[0].Given) -join ',') | Should -Be 'ShowBanner'
        (@($warnings | ForEach-Object { [string]$_ }) -join ' ') | Should -Match 'has no switch for the older sign-in window, so its usual sign-in is used'
        $snapshot.sections.exoMailboxes.status | Should -Be 'Ok'
        $snapshot.options.olderExchangeSignIn | Should -BeTrue
        $snapshot.options.olderExchangeSignInAvailable | Should -BeFalse
        $snapshot = ConvertTo-Json -InputObject $snapshot -Depth 30 | ConvertFrom-Json
        $results = @(Test-M365Checklist -Snapshot $snapshot)
        (ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result $results -Format Markdown) | Should -Match 'the installed module has no switch for it, so its usual sign-in was used'
    }
    It 'does not sign in at all when a session for the tenant is open already' {
        Install-CollectorStub
        $snapshot = Get-M365ChecklistSnapshot -SkipDns -OlderExchangeSignIn -WarningAction SilentlyContinue
        @($global:M365StubCalls.ToArray() | Where-Object { $_.Command -match '^Connect-' }) | Should -HaveCount 0
        $snapshot.sections.exoMailboxes.status | Should -Be 'Ok'
    }
}

Describe 'An output folder that a failed run would leave empty' {
    BeforeAll {
        $notSnapshot = Join-Path -Path $TestDrive -ChildPath 'not-a-snapshot.json'
        Set-Content -LiteralPath $notSnapshot -Value '{ "schemaVersion": 1, "sections": { } }' -Encoding UTF8
    }
    AfterEach {
        Uninstall-CollectorStub
    }

    It 'takes away the folder it made when the read fails before anything is written' {
        # The stand-ins have no session and refuse a sign-in, so the read fails at its start.
        Install-CollectorStub
        $global:M365StubSession.Graph = $false
        $folder = Join-Path -Path $TestDrive -ChildPath 'left-empty\2026-12-03 0900'
        { Invoke-M365ChecklistReader -OutputPath $folder -SkipExchange -SkipDns -WarningAction SilentlyContinue } | Should -Throw
        Test-Path -LiteralPath $folder | Should -BeFalse
        # Only the folder itself. A parent folder that was made on the way stays.
        Test-Path -LiteralPath (Split-Path -Path $folder -Parent) | Should -BeTrue
    }
    It 'leaves a folder that was there before, even when it is empty' {
        Install-CollectorStub
        $global:M365StubSession.Graph = $false
        $folder = Join-Path -Path $TestDrive -ChildPath 'was-there'
        New-Item -ItemType Directory -Path $folder | Out-Null
        { Invoke-M365ChecklistReader -OutputPath $folder -SkipExchange -SkipDns -WarningAction SilentlyContinue } | Should -Throw
        Test-Path -LiteralPath $folder -PathType Container | Should -BeTrue
    }
    It 'leaves the folder when it holds anything, and removes no file' {
        Install-CollectorStub
        $folder = Join-Path -Path $TestDrive -ChildPath 'holds-snapshot'
        # The read works and the snapshot is saved. Then the evaluation fails.
        $module = Get-Module -Name M365ChecklistReader
        & $module { function script:Test-M365Checklist { throw 'The evaluation failed in this test.' } }
        try {
            { Invoke-M365ChecklistReader -OutputPath $folder -SkipDns -WarningAction SilentlyContinue } | Should -Throw
        }
        finally {
            Import-Module (Get-TestModuleManifest) -Force
        }
        Test-Path -LiteralPath (Join-Path -Path $folder -ChildPath 'snapshot.json') | Should -BeTrue
    }
    It 'keeps the folder of a run that finished' {
        Install-CollectorStub
        $folder = Join-Path -Path $TestDrive -ChildPath 'finished'
        Invoke-M365ChecklistReader -OutputPath $folder -SkipDns -WarningAction SilentlyContinue | Out-Null
        @(Get-ChildItem -LiteralPath $folder).Count | Should -Be 3
    }
    It 'removes a folder in one place only, by a call that cannot remove a folder that holds anything' {
        $source = Get-TestSourceFolder
        $hits = @(Get-ChildItem -LiteralPath $source -Recurse -File -Include '*.ps1', '*.psm1' | Select-String -Pattern 'Remove-Item|::Delete\(|\.Delete\(|rmdir|\bdel\b' )
        $hits | Should -HaveCount 1
        $hits[0].Line.Trim() | Should -BeExactly '[System.IO.Directory]::Delete($createdFolder)'
        $hits[0].Path | Should -Match 'Invoke-M365ChecklistReader\.ps1$'
    }
}

Describe 'The plan of steps' {
    BeforeAll {
        $module = Get-Module -Name M365ChecklistReader
    }

    It 'names 19 steps for a full read, and gives every step a different key and text' {
        $plan = @(& $module { Get-StepPlan })
        $plan | Should -HaveCount 19
        @($plan | ForEach-Object { $_.Key } | Select-Object -Unique) | Should -HaveCount 19
        @($plan | ForEach-Object { $_.Text } | Select-Object -Unique) | Should -HaveCount 19
        (@($plan | Where-Object { $_.SignIn } | ForEach-Object { $_.Key }) -join ',') | Should -Be 'GraphSignIn,ExchangeSignIn'
        # Both sign-ins come first, so that one that does not finish is known early.
        (@($plan[0..2] | ForEach-Object { $_.Key }) -join ',') | Should -Be 'GraphSignIn,ExchangeSignIn,Organisation'
        $plan[-1].Key | Should -Be 'WriteReports'
    }
    It 'leaves out the steps of a part that is skipped' {
        $plan = @(& $module { Get-StepPlan -SkipExchange -SkipDns })
        @($plan | Where-Object { $_.Key -match 'Exchange|Mail|Inbox|Dns' }) | Should -HaveCount 0
        @($plan | Where-Object { $_.SignIn }) | Should -HaveCount 1
    }
    It 'names three steps for a saved snapshot, and no sign-in' {
        $plan = @(& $module { Get-StepPlan -FromSnapshot })
        (@($plan | ForEach-Object { $_.Key }) -join ',') | Should -Be 'LoadSnapshot,Evaluate,WriteReports'
        @($plan | Where-Object { $_.SignIn }) | Should -HaveCount 0
    }
    It 'refuses a step that is not in the list' {
        { & $module { Invoke-StepNote -Step 'NoSuchStep' } } | Should -Throw
    }
}

Describe 'Loading a snapshot file' {
    It 'rejects a file that is not a snapshot, and leaves no output folder behind' {
        $path = Join-Path -Path $TestDrive -ChildPath 'not-a-snapshot.json'
        Set-Content -LiteralPath $path -Value '{ "hello": "world" }' -Encoding UTF8
        $folder = Join-Path -Path $TestDrive -ChildPath 'run-bad'
        { Invoke-M365ChecklistReader -OutputPath $folder -SnapshotPath $path } | Should -Throw
        Test-Path -LiteralPath $folder | Should -BeFalse
    }
    It 'rejects a snapshot from another schema version' {
        $path = Join-Path -Path $TestDrive -ChildPath 'future.json'
        Set-Content -LiteralPath $path -Value '{ "schemaVersion": 99, "sections": {} }' -Encoding UTF8
        { Invoke-M365ChecklistReader -OutputPath (Join-Path -Path $TestDrive -ChildPath 'run-future') -SnapshotPath $path } | Should -Throw
    }
    It 'evaluates the good fixture offline and writes no snapshot copy' {
        $folder = Join-Path -Path $TestDrive -ChildPath 'run-fixture'
        $fixture = Join-Path -Path (Join-Path -Path $PSScriptRoot -ChildPath 'fixtures') -ChildPath 'good-tenant.json'
        $results = @(Invoke-M365ChecklistReader -OutputPath $folder -SnapshotPath $fixture -PassThru)
        $results | Should -HaveCount 24
        Test-Path -LiteralPath (Join-Path -Path $folder -ChildPath 'report.md') | Should -BeTrue
        Test-Path -LiteralPath (Join-Path -Path $folder -ChildPath 'snapshot.json') | Should -BeFalse
        Test-Path -LiteralPath (Join-Path -Path $folder -ChildPath 'report.html') | Should -BeFalse
    }
}

Describe 'Reading mail contacts, mail users and groups' {
    AfterEach {
        Uninstall-CollectorStub
    }

    It 'asks for the kinds that the mailbox read does not cover, in two fixed calls, and keeps only what is needed' {
        Install-CollectorStub
        $snapshot = Get-M365ChecklistSnapshot -SkipDns -WarningAction SilentlyContinue
        $calls = @($global:M365StubCalls | Where-Object { $_.Command -eq 'Get-Recipient' })
        $calls | Should -HaveCount 2
        $calls[0].Given | Should -Be 'MailContact,MailUser,GuestMailUser,MailUniversalDistributionGroup,MailUniversalSecurityGroup,MailNonUniversalGroup,DynamicDistributionGroup,RoomList'
        $calls[1].Given | Should -Be 'GroupMailbox'
        $section = $snapshot.sections.exoRecipients
        $section.status | Should -Be 'Ok'
        $section.data.microsoft365GroupsRead | Should -BeTrue
        $recipients = @($section.data.recipients)
        $recipients | Should -HaveCount 3
        foreach ($recipient in $recipients) {
            (@($recipient.PSObject.Properties.Name) -join ',') | Should -Be 'displayName,name,identity,guid,externalDirectoryObjectId,legacyExchangeDN,primarySmtpAddress,externalEmailAddress,recipientType,recipientTypeDetails'
            foreach ($property in $recipient.PSObject.Properties) { ($property.Value -is [string]) | Should -BeTrue }
        }
        $recipients[0].externalEmailAddress | Should -Be 'SMTP:erin@example.net'
        $recipients[0].guid | Should -Be 'dddddddd-0000-0000-0000-000000000001'
        $recipients[2].recipientTypeDetails | Should -Be 'GroupMailbox'
        (ConvertTo-Json -InputObject $snapshot -Depth 12) | Should -Not -Match 'must not be kept'
    }
    It 'carries on when the read fails, and records it as a part that was missed' {
        Install-CollectorStub -NoRecipients
        $snapshot = Get-M365ChecklistSnapshot -SkipDns -WarningAction SilentlyContinue
        $snapshot.sections.exoRecipients.status | Should -Be 'Unavailable'
        $snapshot.sections.exoRecipients.data | Should -BeNullOrEmpty
        foreach ($name in @('exoMailboxes', 'exoInboxRules', 'exoTransportRules', 'exoAntiPhish')) {
            $snapshot.sections.$name.status | Should -Be 'Ok'
        }
        $results = @(Test-M365Checklist -Snapshot $snapshot)
        $results | Should -HaveCount 24
        $sixteen = @($results | Where-Object { $_.Id -eq 'C16' })[0]
        ($sixteen.Evidence -join "`n") | Should -Match 'Mail contacts, mail users and groups were not read\.'
        $markdown = ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result $results -Format Markdown
        $markdown | Should -Match 'Not read: [^.]*Exchange Online settings'
    }
    It 'keeps the rest when only the Microsoft 365 groups cannot be read' {
        Install-CollectorStub -NoGroups
        $snapshot = Get-M365ChecklistSnapshot -SkipDns -WarningAction SilentlyContinue
        $snapshot.sections.exoRecipients.status | Should -Be 'Ok'
        $snapshot.sections.exoRecipients.data.microsoft365GroupsRead | Should -BeFalse
        @($snapshot.sections.exoRecipients.data.recipients) | Should -HaveCount 2
    }
    It 'marks the section as skipped with the rest of Exchange Online' {
        Install-CollectorStub
        $snapshot = Get-M365ChecklistSnapshot -SkipExchange -SkipDns -WarningAction SilentlyContinue
        $snapshot.sections.exoRecipients.status | Should -Be 'Skipped'
        @($global:M365StubCalls | Where-Object { $_.Command -eq 'Get-Recipient' }) | Should -HaveCount 0
    }
}

Describe 'A read that was only partly made must not look complete' {
    AfterEach {
        Uninstall-CollectorStub
    }

    It 'does not name admins as unknown when <What> could not be read' -ForEach @(
        @{ What = 'users'; FailUri = '/v1.0/users`?*'; Words = 'Permission was denied' }
        @{ What = 'applications'; FailUri = '/v1.0/servicePrincipals`?*'; Words = 'Permission was denied' }
    ) {
        Install-CollectorStub -FailUri $FailUri
        $folder = Join-Path -Path $TestDrive -ChildPath "partial-$What"
        Invoke-M365ChecklistReader -OutputPath $folder -SkipExchange -SkipDns -WarningAction SilentlyContinue | Out-Null
        $snapshot = Get-Content -LiteralPath (Join-Path -Path $folder -ChildPath 'snapshot.json') -Raw | ConvertFrom-Json
        $section = $snapshot.sections.roleAssignments
        $section.status | Should -Be 'Unavailable'
        $section.code | Should -Be 'Permission'
        $section.reason | Should -Match $Words
        $results = @((Get-Content -LiteralPath (Join-Path -Path $folder -ChildPath 'results.json') -Raw | ConvertFrom-Json).results)
        foreach ($id in @('A1', 'A2', 'A4')) {
            @($results | Where-Object { $_.Id -eq $id })[0].Status | Should -Be 'NotAvailable'
        }
        $three = @($results | Where-Object { $_.Id -eq 'A3' })[0]
        ($three.Evidence -join ' ') | Should -Not -Match 'held by a principal that is not in this tenant: [1-9]'
    }
    It 'keeps the code of a failed read of eligible assignments: <Code>' -ForEach @(
        @{ Code = 'Licence'; FailUri = '' }
        @{ Code = 'Permission'; FailUri = '/v1.0/roleManagement/directory/roleEligibilityScheduleInstances*' }
    ) {
        Install-CollectorStub -FailUri $FailUri
        $folder = Join-Path -Path $TestDrive -ChildPath "eligible-$Code"
        Invoke-M365ChecklistReader -OutputPath $folder -SkipExchange -SkipDns -WarningAction SilentlyContinue | Out-Null
        $snapshot = Get-Content -LiteralPath (Join-Path -Path $folder -ChildPath 'snapshot.json') -Raw | ConvertFrom-Json
        $snapshot.sections.roleAssignments.data.eligibleRead | Should -Be $false
        $snapshot.sections.roleAssignments.data.eligibleCode | Should -Be $Code
        $one = @((Get-Content -LiteralPath (Join-Path -Path $folder -ChildPath 'results.json') -Raw | ConvertFrom-Json).results | Where-Object { $_.Id -eq 'A1' })[0]
        if ($Code -eq 'Licence') { $one.Licence | Should -Match 'P2' } else { $one.Licence | Should -Not -Match 'P2' }
    }
    It 'records whether Microsoft Graph said what users may approve' {
        Install-CollectorStub
        $folder = Join-Path -Path $TestDrive -ChildPath 'consent-yes'
        Invoke-M365ChecklistReader -OutputPath $folder -SkipExchange -SkipDns -WarningAction SilentlyContinue | Out-Null
        $snapshot = Get-Content -LiteralPath (Join-Path -Path $folder -ChildPath 'snapshot.json') -Raw | ConvertFrom-Json
        $snapshot.sections.authorizationPolicy.data.defaultUserRolePermissionsRead | Should -Be $true
        @((Get-Content -LiteralPath (Join-Path -Path $folder -ChildPath 'results.json') -Raw | ConvertFrom-Json).results | Where-Object { $_.Id -eq 'B12' })[0].Status | Should -Be 'Pass'
    }
    It 'does not pass check 12 when Microsoft Graph did not say what users may approve' {
        Install-CollectorStub -NoConsentSetting
        $folder = Join-Path -Path $TestDrive -ChildPath 'consent-no'
        Invoke-M365ChecklistReader -OutputPath $folder -SkipExchange -SkipDns -WarningAction SilentlyContinue | Out-Null
        $snapshot = Get-Content -LiteralPath (Join-Path -Path $folder -ChildPath 'snapshot.json') -Raw | ConvertFrom-Json
        $snapshot.sections.authorizationPolicy.data.defaultUserRolePermissionsRead | Should -Be $false
        @((Get-Content -LiteralPath (Join-Path -Path $folder -ChildPath 'results.json') -Raw | ConvertFrom-Json).results | Where-Object { $_.Id -eq 'B12' })[0].Status | Should -Be 'NotAvailable'
    }
    It 'does not take an organisation configuration that was not returned as "auditing is on"' {
        Install-CollectorStub -NoOrganizationConfig
        $folder = Join-Path -Path $TestDrive -ChildPath 'no-org-config'
        Invoke-M365ChecklistReader -OutputPath $folder -SkipDns -WarningAction SilentlyContinue | Out-Null
        $snapshot = Get-Content -LiteralPath (Join-Path -Path $folder -ChildPath 'snapshot.json') -Raw | ConvertFrom-Json
        $snapshot.sections.exoOrganizationConfig.status | Should -Be 'Unavailable'
        @((Get-Content -LiteralPath (Join-Path -Path $folder -ChildPath 'results.json') -Raw | ConvertFrom-Json).results | Where-Object { $_.Id -eq 'C17' })[0].Status | Should -Be 'NotAvailable'
    }
}

Describe 'A yes or no that the service left out is not stored as no' {
    BeforeAll {
        # The snapshot and the results of a read in which one value was left out.
        function Get-TestReadWithout {
            param([string]$What)
            Install-CollectorStub -NotSaid $What
            $folder = Join-Path -Path $TestDrive -ChildPath "without-$What"
            Invoke-M365ChecklistReader -OutputPath $folder -SkipDns -WarningAction SilentlyContinue | Out-Null
            return [pscustomobject]@{
                Sections = (Get-Content -LiteralPath (Join-Path -Path $folder -ChildPath 'snapshot.json') -Raw | ConvertFrom-Json).sections
                Results  = @((Get-Content -LiteralPath (Join-Path -Path $folder -ChildPath 'results.json') -Raw | ConvertFrom-Json).results)
            }
        }
    }
    AfterEach {
        Uninstall-CollectorStub
    }

    It 'takes security defaults as not read, and checks 5, 6 and 7 do not call them off' {
        $read = Get-TestReadWithout -What 'SecurityDefaults'
        $read.Sections.securityDefaults.status | Should -BeExactly 'Unavailable'
        $read.Sections.securityDefaults.reason | Should -BeExactly 'Security defaults were read, but the answer did not say whether they are on.'
        foreach ($id in @('A5', 'A6', 'A7')) {
            $result = @($read.Results | Where-Object { $_.Id -eq $id })[0]
            "$($result.Finding) $($result.Evidence -join ' ')" | Should -Not -Match 'Security defaults are off'
        }
        foreach ($id in @('A5', 'A7')) { @($read.Results | Where-Object { $_.Id -eq $id })[0].Status | Should -BeExactly 'NotAvailable' }
    }
    It 'takes the audit bypass list as not read when <What>' -ForEach @(@{ What = 'Bypass' }, @{ What = 'NoBypassRow' }) {
        $read = Get-TestReadWithout -What $What
        $read.Sections.exoAuditBypass.status | Should -BeExactly 'Unavailable'
        @($read.Results | Where-Object { $_.Id -eq 'C17' })[0].Status | Should -BeExactly 'NotAvailable'
    }
    It 'does not pass check 17 when a mailbox did not say whether it is audited' {
        $read = Get-TestReadWithout -What 'MailboxAudit'
        $read.Sections.exoMailboxes.data[0].auditEnabled | Should -BeNullOrEmpty
        $read.Sections.exoMailboxes.data[0].auditEnabled | Should -Not -BeOfType [bool]
        $read.Sections.exoMailboxes.data[1].auditEnabled | Should -BeExactly $true
        @($read.Results | Where-Object { $_.Id -eq 'C17' })[0].Status | Should -BeExactly 'NotAvailable'
    }
    It 'stores nothing in place of no for <What>' -ForEach @(
        @{ What = 'ConsentWorkflow'; Value = { param($s) $s.authorizationPolicy.data.adminConsentWorkflowEnabled } }
        @{ What = 'InboxRule'; Value = { param($s) $s.exoInboxRules.data.rules[0].enabled } }
        @{ What = 'Dkim'; Value = { param($s) $s.exoDkim.data[0].enabled } }
        @{ What = 'Spoof'; Value = { param($s) $s.exoAntiPhish.data[0].enableSpoofIntelligence } }
    ) {
        $value = & $Value (Get-TestReadWithout -What $What).Sections
        ($null -eq $value) | Should -BeTrue
    }
    It 'has no comparison with $true or $false that stores its answer in a snapshot' {
        # "-eq $true" turns a value that is missing into no. Get-YesNoValue keeps the difference.
        foreach ($name in @('Exchange.ps1', 'Graph.ps1')) {
            $text = Get-Content -LiteralPath (Join-Path -Path (Get-TestSourceFolder) -ChildPath "Private\Collect\$name") -Raw
            @([regex]::Matches($text, '(?m)=\s*\(\$[^()]*-(eq|ne) \$(true|false)\)') | ForEach-Object { $_.Value }) | Should -BeNullOrEmpty
        }
    }
}

Describe 'The snapshot keeps only what the checks use' {
    BeforeAll {
        Install-CollectorStub -WithRegistration
        $privacyFolder = Join-Path -Path $TestDrive -ChildPath 'privacy'
        Invoke-M365ChecklistReader -OutputPath $privacyFolder -SkipExchange -SkipDns -Html -WarningAction SilentlyContinue | Out-Null
        $privacySnapshot = Get-Content -LiteralPath (Join-Path -Path $privacyFolder -ChildPath 'snapshot.json') -Raw | ConvertFrom-Json
        $privacyResults = @((Get-Content -LiteralPath (Join-Path -Path $privacyFolder -ChildPath 'results.json') -Raw | ConvertFrom-Json).results)
    }
    AfterAll {
        Uninstall-CollectorStub
    }

    It 'keeps no list of every user' {
        @($privacySnapshot.sections.PSObject.Properties.Name) | Should -Not -Contain 'users'
        # The users are still read, to name the holders of roles.
        @($global:M365StubCalls.ToArray() | Where-Object { $_.Command -eq 'Invoke-MgGraphRequest' -and $_.Uri -like '/v1.0/users`?*' }) | Should -HaveCount 1
        @($privacySnapshot.sections.roleAssignments.data.assignments | Where-Object { $_.principalUpn -eq 'ada@example.com' }).Count | Should -BeGreaterThan 0
    }
    It 'keeps of each sign-in only the kind of client, the country and the error code' {
        $items = @($privacySnapshot.sections.signIns.data.items)
        $items | Should -HaveCount 3
        foreach ($item in $items) {
            (@($item.PSObject.Properties.Name | Sort-Object) -join ',') | Should -BeExactly 'clientAppUsed,country,errorCode'
        }
        $text = ConvertTo-Json -InputObject $privacySnapshot.sections.signIns -Depth 8
        $text | Should -Not -Match '192\.0\.2\.'
        $text | Should -Not -Match '@example\.com'
        $text | Should -Not -Match 'Microsoft Teams'
    }
    It 'keeps of the registered methods only two counts' {
        $section = $privacySnapshot.sections.userRegistrationDetails
        $section.status | Should -Be 'Ok'
        (@($section.data.PSObject.Properties.Name | Sort-Object) -join ',') | Should -BeExactly 'mobilePhoneCount,userCount'
        $section.data.userCount | Should -Be 3
        $section.data.mobilePhoneCount | Should -Be 1
        (ConvertTo-Json -InputObject $section -Depth 8) | Should -Not -Match '@example\.com|fido2|isAdmin'
    }
    It 'keeps for each sign-in method whether it is on for everyone and how many groups, not which' {
        $methods = @($privacySnapshot.sections.authenticationMethodsPolicy.data.methods)
        foreach ($method in $methods) { (@($method.PSObject.Properties.Name) -join ',') | Should -BeExactly 'id,state,allUsers,includedGroups,excludedGroups' }
        $shown = @($methods | ForEach-Object { "$($_.id):$($_.allUsers):$($_.includedGroups):$($_.excludedGroups)" }) -join ' '
        # Voice came back without its targets, which is not the same as "no groups".
        $shown | Should -BeExactly 'Sms:False:0:0 Voice::: MicrosoftAuthenticator:True:0:0 Fido2:False:2:1'
        (ConvertTo-Json -InputObject $methods -Depth 8) | Should -Not -Match 'group-'
    }
    It 'gives the same evidence from the smaller snapshot' {
        $six = @($privacyResults | Where-Object { $_.Id -eq 'A6' })[0]
        ($six.Evidence -join "`n") | Should -Match 'Users with a mobile phone registered as a sign-in method: 1 of 3\.'
        $eight = @($privacyResults | Where-Object { $_.Id -eq 'A8' })[0]
        ($eight.Evidence -join "`n") | Should -Match 'Interactive sign-ins read: 3\. Ended with an error code: 1\.'
        ($eight.Evidence -join "`n") | Should -Match 'Countries seen: GB \(3\)\.'
    }
    It 'names no address of a sign-in anywhere in the output files' {
        foreach ($name in @('snapshot.json', 'results.json', 'report.md', 'report.html')) {
            (Get-Content -LiteralPath (Join-Path -Path $privacyFolder -ChildPath $name) -Raw) | Should -Not -Match '192\.0\.2\.'
        }
    }
}

Describe 'The files are written as UTF-8 with no byte order mark' {
    BeforeAll {
        # A saved snapshot with a name that is not ASCII, written by the test itself.
        $markFolder = Join-Path -Path $TestDrive -ChildPath 'no-mark'
        $markName = 'Caf' + [string][char]0x00E9 + ' Trading'
        $source = Get-TestSnapshot
        $source.tenant.displayName = $markName
        $sourceFile = Join-Path -Path $TestDrive -ChildPath 'no-mark-source.json'
        [System.IO.File]::WriteAllText($sourceFile, (ConvertTo-Json -InputObject $source -Depth 30), (New-Object System.Text.UTF8Encoding $false))
        Invoke-M365ChecklistReader -OutputPath $markFolder -SnapshotPath $sourceFile -Html | Out-Null
    }
    It 'starts <_> with no byte order mark' -ForEach @('results.json', 'report.md', 'report.html') {
        $bytes = [System.IO.File]::ReadAllBytes((Join-Path -Path $markFolder -ChildPath $_))
        $bytes.Length | Should -BeGreaterThan 3
        ('{0:X2}{1:X2}{2:X2}' -f $bytes[0], $bytes[1], $bytes[2]) | Should -Not -Be 'EFBBBF'
    }
    It 'writes <_> as UTF-8, with one line break at the end' -ForEach @('report.md', 'report.html') {
        # The second argument makes the read fail on bytes that are not UTF-8.
        $text = [System.IO.File]::ReadAllText((Join-Path -Path $markFolder -ChildPath $_), (New-Object System.Text.UTF8Encoding $false, $true))
        # The HTML report writes a letter that is not ASCII as a number.
        ($text.Contains($markName) -or $text.Contains('Caf&#233; Trading')) | Should -BeTrue
        $text.EndsWith([Environment]::NewLine) | Should -BeTrue
        $text.EndsWith([Environment]::NewLine + [Environment]::NewLine) | Should -BeFalse
    }
    It 'writes a snapshot with no byte order mark, and reads it back' {
        Install-CollectorStub
        try {
            $folder = Join-Path -Path $TestDrive -ChildPath 'no-mark-read'
            Invoke-M365ChecklistReader -OutputPath $folder -SkipExchange -SkipDns -WarningAction SilentlyContinue | Out-Null
        }
        finally {
            Uninstall-CollectorStub
        }
        $file = Join-Path -Path $folder -ChildPath 'snapshot.json'
        $bytes = [System.IO.File]::ReadAllBytes($file)
        ('{0:X2}{1:X2}{2:X2}' -f $bytes[0], $bytes[1], $bytes[2]) | Should -Not -Be 'EFBBBF'
        $again = @(Invoke-M365ChecklistReader -OutputPath (Join-Path -Path $TestDrive -ChildPath 'no-mark-again') -SnapshotPath $file -PassThru)
        @($again | Where-Object { $_.PSObject.Properties['Id'] }).Count | Should -BeGreaterThan 0
    }
    It 'refuses a path that is not a full path' {
        # The test stands in a folder of its own first. If the function ever wrote
        # to a path like this one, the file would land there and nowhere else.
        $module = Get-Module -Name M365ChecklistReader
        $stand = Join-Path -Path $TestDrive -ChildPath 'no-mark-stand'
        New-Item -ItemType Directory -Path $stand | Out-Null
        Push-Location -LiteralPath $stand
        try {
            { & $module { Save-TextFile -Path 'report.md' -Text 'x' } } | Should -Throw '*full path*'
        }
        finally {
            Pop-Location
        }
        @(Get-ChildItem -LiteralPath $stand) | Should -HaveCount 0
    }
}

Describe 'The versions of the two Microsoft modules' {
    BeforeEach {
        $module = Get-Module -Name M365ChecklistReader
    }
    It 'accepts <Name> <Version>' -ForEach @(
        @{ Name = 'Microsoft.Graph.Authentication'; Version = '2.37.0' }
        @{ Name = 'Microsoft.Graph.Authentication'; Version = '2.41.2' }
        @{ Name = 'ExchangeOnlineManagement'; Version = '3.10.1' }
        @{ Name = 'ExchangeOnlineManagement'; Version = '3.11.1' }
        @{ Name = 'ExchangeOnlineManagement'; Version = '4.0.0' }
    ) {
        & $module { param($n, $v) Get-ModuleVersionProblem -ModuleName $n -Version $v } $Name ([version]$Version) | Should -BeNullOrEmpty
    }
    It 'refuses <Name> <Version> in plain words' -ForEach @(
        @{ Name = 'Microsoft.Graph.Authentication'; Version = '1.28.0'; Minimum = '2.37.0'; Tested = '2.41.2' }
        @{ Name = 'Microsoft.Graph.Authentication'; Version = '2.36.1'; Minimum = '2.37.0'; Tested = '2.41.2' }
        @{ Name = 'ExchangeOnlineManagement'; Version = '2.0.5'; Minimum = '3.10.1'; Tested = '3.11.1' }
        @{ Name = 'ExchangeOnlineManagement'; Version = '3.10.0'; Minimum = '3.10.1'; Tested = '3.11.1' }
    ) {
        $problem = & $module { param($n, $v) Get-ModuleVersionProblem -ModuleName $n -Version $v } $Name ([version]$Version)
        $problem | Should -Match ([regex]::Escape("The $Name module is version $Version."))
        $problem | Should -Match "This tool needs version $([regex]::Escape($Minimum)) or later"
        # A window that has loaded the old module keeps it.
        $problem | Should -Match 'open a new PowerShell window'
        $problem | Should -Match (': ' + [regex]::Escape("Install-Module $Name -RequiredVersion $Tested -Repository PSGallery -Scope CurrentUser -Force") + '$')
    }
    It 'gives the command for the tested version when a module is missing: <Name>, <Language>' -ForEach @(
        foreach ($code in @('en', 'fr', 'ar')) {
            @{ Language = $code; Name = 'Microsoft.Graph.Authentication'; Step = 'Connect-GraphReadOnly'; Gone = 'Invoke-MgGraphRequest'; Tested = '2.41.2'; Other = '-SnapshotPath' }
            @{ Language = $code; Name = 'ExchangeOnlineManagement'; Step = 'Connect-ExchangeReadOnly'; Gone = 'Connect-ExchangeOnline'; Tested = '3.11.1'; Other = '-SkipExchange' }
        }
    ) {
        $message = & $module {
            param($step, $gone, $code)
            # Only inside this block: one command is not there, and nothing is loaded.
            function Get-Command { param($Name, [switch]$ListImported, $ErrorAction) if ($Name -ne $gone) { [pscustomobject]@{ Name = $Name; Version = [version]'9.0' } } }
            function Invoke-TestedModuleImport { param($Name) }
            $before = $script:Language
            $script:Language = $code
            try { & $step | Out-Null; '' } catch { [string]$_.Exception.Message } finally { $script:Language = $before }
        } $Step $Gone $Language
        $message | Should -Match ([regex]::Escape($Other))
        $plain = $message -replace '[\u2066\u2069]', ''
        $plain | Should -Match (': ' + [regex]::Escape("Install-Module $Name -RequiredVersion $Tested -Repository PSGallery -Scope CurrentUser") + '$')
    }
    It 'does not refuse a version that is not known' {
        & $module { Get-ModuleVersionProblem -ModuleName 'ExchangeOnlineManagement' -Version $null } | Should -BeNullOrEmpty
        & $module { Get-ModuleVersionProblem -ModuleName 'ExchangeOnlineManagement' -Version ([version]'0.0') } | Should -BeNullOrEmpty
    }
    It 'stops before the sign-in when the Microsoft Graph module is too old' {
        Install-CollectorStub -NotConnected
        try {
            & (Get-Module -Name M365ChecklistReader) { function script:Get-CommandVersion { param($Command) if ([string]$Command.Name -eq 'Connect-MgGraph') { return [version]'1.28.0' } } }
            { Get-M365ChecklistSnapshot -SkipDns -SkipExchange -WarningAction SilentlyContinue } | Should -Throw '*Microsoft.Graph.Authentication module is version 1.28.0*'
            @($global:M365StubCalls.ToArray() | Where-Object { $_.Command -eq 'Connect-MgGraph' }) | Should -HaveCount 0
        }
        finally {
            # Loading the module again puts its own function back.
            Uninstall-CollectorStub
            Import-Module (Get-TestModuleManifest) -Force
        }
    }
    It 'skips the mail checks, with the reason, when the Exchange Online module is too old' {
        Install-CollectorStub -NotConnected
        try {
            & (Get-Module -Name M365ChecklistReader) { function script:Get-CommandVersion { param($Command) if ([string]$Command.Name -eq 'Connect-ExchangeOnline') { return [version]'2.0.5' } } }
            $snapshot = Get-M365ChecklistSnapshot -SkipDns -WarningAction SilentlyContinue
            @($global:M365StubCalls.ToArray() | Where-Object { $_.Command -eq 'Connect-ExchangeOnline' }) | Should -HaveCount 0
            $snapshot.sections.exoMailboxes.status | Should -Not -Be 'Ok'
            $snapshot.sections.exoMailboxes.reason | Should -Match 'ExchangeOnlineManagement module is version 2\.0\.5'
        }
        finally {
            # Loading the module again puts its own function back.
            Uninstall-CollectorStub
            Import-Module (Get-TestModuleManifest) -Force
        }
    }
}

# https://github.com/microsoftgraph/msgraph-sdk-powershell/issues/3576
Describe 'Two Microsoft modules that do not work together' {
    BeforeEach {
        $module = Get-Module -Name M365ChecklistReader
    }
    It 'says <State> for Graph <Graph> with Exchange <Exchange> in <Edition>' -ForEach @(
        @{ Graph = '2.41.2'; Exchange = '3.11.1'; Edition = 'Desktop'; State = 'Tested' }
        @{ Graph = '2.41.2'; Exchange = '3.11.1'; Edition = 'Core'; State = 'Tested' }
        @{ Graph = '2.42.0'; Exchange = '3.11.1'; Edition = 'Desktop'; State = 'Fails' }
        @{ Graph = '2.40.0'; Exchange = '3.11.1'; Edition = 'Desktop'; State = 'Fails' }
        @{ Graph = '2.36.1'; Exchange = '3.11.1'; Edition = 'Desktop'; State = 'Fails' }
        @{ Graph = '2.38.0'; Exchange = '3.11.1'; Edition = 'Desktop'; State = 'Fails' }
        @{ Graph = '2.38.0'; Exchange = '3.11.1'; Edition = 'Core'; State = 'NotTried' }
        @{ Graph = '2.41.2'; Exchange = '3.9.2'; Edition = 'Desktop'; State = 'Fails' }
        @{ Graph = '2.42.0'; Exchange = '3.11.1'; Edition = 'Core'; State = 'NotTried' }
        @{ Graph = '2.43.0'; Exchange = '3.11.1'; Edition = 'Desktop'; State = 'NotTried' }
        @{ Graph = '3.0.0'; Exchange = '4.0.0'; Edition = 'Desktop'; State = 'NotTried' }
        @{ Graph = ''; Exchange = '3.11.1'; Edition = 'Desktop'; State = '' }
        @{ Graph = '0.0'; Exchange = '0.0'; Edition = 'Desktop'; State = '' }
    ) {
        & $module { param($g, $e, $d) Get-ModulePairState -GraphVersion $g -ExchangeVersion $e -Edition $d } $Graph $Exchange $Edition | Should -BeExactly $State
    }
    It 'asks for no Exchange Online sign-in with a pair that fails, and goes on with one that nobody tried' -ForEach @(
        @{ Graph = '2.42.0'; Edition = 'Desktop'; SignIns = 0 }
        @{ Graph = '99.0.0'; Edition = 'Desktop'; SignIns = 1 }
    ) {
        Install-CollectorStub -NotConnected
        try {
            & $module { param($g) $script:PairTestGraph = $g; function script:Get-CommandVersion { param($Command) if ([string]$Command.Name -eq 'Connect-MgGraph') { return [version]$script:PairTestGraph }; return [version]'3.11.1' }; function script:Get-PowerShellEdition { 'Desktop' } } $Graph
            $snapshot = Get-M365ChecklistSnapshot -SkipDns -WarningAction SilentlyContinue -WarningVariable said
            @($global:M365StubCalls.ToArray() | Where-Object { $_.Command -eq 'Connect-ExchangeOnline' }) | Should -HaveCount $SignIns
            if ($SignIns -eq 0) {
                $snapshot.sections.exoMailboxes.status | Should -Not -Be 'Ok'
                $snapshot.sections.exoMailboxes.reason | Should -Match '2\.42\.0.*3\.11\.1.*do not work together'
                $snapshot.sections.exoMailboxes.reason | Should -Match 'Nothing has to be removed'
            }
            else {
                $snapshot.sections.exoMailboxes.status | Should -Be 'Ok'
                (@($said) -join ' ') | Should -Match 'not tried with'
            }
        }
        finally {
            # Loading the module again puts its own functions back.
            Uninstall-CollectorStub
            Import-Module (Get-TestModuleManifest) -Force
        }
    }
    It '<Case>' -ForEach @(
        @{ Case = 'loads the tested versions when newer ones are installed beside them'; Graph = @('2.41.2', '9.9.9'); Exchange = @('3.11.1', '9.9.9'); Loaded = $false; Expected = '2.41.2|3.11.1' }
        @{ Case = 'takes the versions that are there when the tested ones are not'; Graph = @('9.9.9'); Exchange = @('9.9.8'); Loaded = $false; Expected = '9.9.9|9.9.8' }
        @{ Case = 'leaves a module alone that this PowerShell has loaded already'; Graph = @('2.41.2', '9.9.9'); Exchange = @('3.11.1'); Loaded = $true; Expected = '9.9.9|3.11.1' }
    ) {
        # In a PowerShell of its own, with made-up modules that only carry the names.
        $folder = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N'))
        foreach ($kind in @(@{ Name = 'Microsoft.Graph.Authentication'; Versions = $Graph; Command = 'Connect-MgGraph' }, @{ Name = 'ExchangeOnlineManagement'; Versions = $Exchange; Command = 'Connect-ExchangeOnline' })) {
            foreach ($version in $kind.Versions) {
                $place = (New-Item -ItemType Directory -Force -Path (Join-Path -Path $folder -ChildPath "$($kind.Name)\$version")).FullName
                Set-Content -LiteralPath "$place\$($kind.Name).psm1" -Value "function $($kind.Command) { throw 'This test never signs in.' }" -Encoding ASCII
                New-ModuleManifest -Path "$place\$($kind.Name).psd1" -RootModule "$($kind.Name).psm1" -ModuleVersion $version -FunctionsToExport $kind.Command
            }
        }
        $script = Join-Path -Path $folder -ChildPath 'run.ps1'
        Set-Content -LiteralPath $script -Encoding ASCII -Value @'
param($Folder, $Manifest, $Loaded)
$env:PSModulePath = "$Folder;$PSHOME\Modules"
if ($Loaded -eq 'True') { Import-Module -Name Microsoft.Graph.Authentication -RequiredVersion 9.9.9 }
Import-Module -Name $Manifest
& (Get-Module -Name M365ChecklistReader) { Invoke-TestedModuleImport -Name Graph; Invoke-TestedModuleImport -Name Exchange }
"$((Get-Command -Name Connect-MgGraph).Version)|$((Get-Command -Name Connect-ExchangeOnline).Version)"
'@
        $shell = (Get-Process -Id $PID).Path
        $answer = @(& $shell -NoProfile -ExecutionPolicy Bypass -File $script $folder (Get-TestModuleManifest) ([string]$Loaded))
        $answer[-1] | Should -BeExactly $Expected
    }
}

Describe 'A tenant that is given by its domain name' {
    BeforeAll {
        Install-CollectorStub
    }
    AfterAll {
        Uninstall-CollectorStub
    }
    It 'refuses a session for another tenant when the tenant is given as an ID' {
        { Get-M365ChecklistSnapshot -SkipDns -SkipExchange -TenantId '00000000-0000-0000-0000-00000000bbbb' -WarningAction SilentlyContinue } | Should -Throw '*is for tenant 00000000-0000-0000-0000-00000000aaaa*'
    }
    It 'accepts the ID of the session in capitals or in curly brackets' {
        { Get-M365ChecklistSnapshot -SkipDns -SkipExchange -TenantId '00000000-0000-0000-0000-00000000AAAA' -WarningAction SilentlyContinue } | Should -Not -Throw
        { Get-M365ChecklistSnapshot -SkipDns -SkipExchange -TenantId ' {00000000-0000-0000-0000-00000000aaaa} ' -WarningAction SilentlyContinue } | Should -Not -Throw
    }
    It 'does not compare a domain name with the ID of the session, and says that it cannot' {
        $warnings = @()
        { Get-M365ChecklistSnapshot -SkipDns -SkipExchange -TenantId 'example.com' -WarningVariable warnings -WarningAction SilentlyContinue | Out-Null } | Should -Not -Throw
        Get-M365ChecklistSnapshot -SkipDns -SkipExchange -TenantId 'example.com' -WarningVariable warnings -WarningAction SilentlyContinue | Out-Null
        (@($warnings) -join "`n") | Should -Match 'cannot tell whether that is example\.com'
        (@($warnings) -join "`n") | Should -Match '00000000-0000-0000-0000-00000000aaaa'
    }
}

Describe 'Collector: a failed read is told apart by a name or a code, not by English words' {
    BeforeAll {
        $module = Get-Module -Name M365ChecklistReader
    }
    It 'knows a missing command by the name of the failure' {
        $section = & $module { Invoke-CollectorStep -ScriptBlock { Get-NoSuchCommandOfThisTool-12345 } }
        $section.status | Should -Be 'Unavailable'
        $section.code | Should -Be 'MissingCommand'
        $source = Get-Content -LiteralPath (Join-Path -Path (Get-TestSourceFolder) -ChildPath 'Private\Collect\CollectorCommon.ps1') -Raw -Encoding UTF8
        $source | Should -Match "if \(\`$types -contains 'CommandNotFoundException'\) \{\s+\`$code = 'MissingCommand'"
    }
    It 'keeps the plain words of a failure of the tool''s own that carries a code' {
        $section = & $module { Invoke-CollectorStep -ScriptBlock { throw (Get-ToolFailure -Code ModuleMissing -Message 'The module is needed.') } }
        $section.code | Should -Be 'Dependent'
        $section.reason | Should -Be 'The module is needed.'
    }
    It 'still keeps the plain words of a failure that the tool threw as text' {
        Install-CollectorStub -NoOrganizationConfig
        try {
            $sections = (Get-M365ChecklistSnapshot -SkipDns -WarningAction SilentlyContinue).sections
        }
        finally { Uninstall-CollectorStub }
        $sections.exoOrganizationConfig.code | Should -Be 'Dependent'
        $sections.exoOrganizationConfig.reason | Should -Be 'Exchange Online returned no organisation configuration.'
    }
    It 'does not take text that a Microsoft module threw for its own words' {
        # This text is thrown from a test file, so it is not from a file of the tool.
        $section = & $module { param($step) Invoke-CollectorStep -ScriptBlock $step } { throw 'The mailbox ann@example.com is in ring 7.' }
        $section.code | Should -Be 'Failed'
        $section.reason | Should -Be 'The read failed.'
        $section.serviceMessage | Should -Be 'The mailbox ann@example.com is in ring 7.'
        (& $module { param($s) Get-SectionProblem -Section $s } $section).Full | Should -Not -Match 'ring 7'
    }
    It 'does not put the address of a refused request into the reason' {
        $section = & $module { Invoke-CollectorStep -ScriptBlock { Invoke-GraphGetRequest -Uri 'https://other.example/v1.0/users' } }
        $section.status | Should -Be 'Unavailable'
        $section.reason | Should -Match '^Refusing'
        $section.reason | Should -Not -Match 'other\.example'
    }
}

Describe 'A Microsoft Graph session that may do more than read' {
    BeforeAll {
        Install-CollectorStub
        $module = Get-Module -Name M365ChecklistReader
        function Get-TestScopeWarning {
            # What the tool warns of when the open session holds one more scope.
            param([string]$Scope)

            $global:M365TestExtraScope = $Scope
            function global:Get-MgContext {
                return [pscustomobject]@{
                    TenantId = '00000000-0000-0000-0000-00000000aaaa'
                    Account  = 'reader@example.com'
                    Scopes   = @('Directory.Read.All', 'Policy.Read.All', 'RoleManagement.Read.Directory', 'AuditLog.Read.All', $global:M365TestExtraScope)
                }
            }
            $found = @()
            & $module { Connect-GraphReadOnly } -WarningAction SilentlyContinue 3>&1 | ForEach-Object { $found += [string]$_ }
            return ($found -join "`n")
        }
    }
    AfterAll {
        Remove-Variable -Name M365TestExtraScope -Scope Global -ErrorAction SilentlyContinue
        Uninstall-CollectorStub
    }
    It 'warns of <_>' -ForEach @(
        'Directory.ReadWrite.All', 'Sites.FullControl.All', 'Mail.Send', 'Exchange.Manage'
        'Directory.AccessAsUser.All', 'User.Invite.All', 'User.EnableDisableAccount.All', 'User.RevokeSessions.All', 'Group.Create'
        'EWS.AccessAsUser.All', 'A.Scope.Nobody.Knows'
    ) {
        Get-TestScopeWarning -Scope $_ | Should -Match ('more than read.*' + [regex]::Escape($_))
    }
    It 'does not warn of <_>' -ForEach @('Files.Read.All', 'User.Read', 'User.ReadBasic.All', 'Policy.Read.PermissionGrant', 'openid', 'profile', 'email', 'offline_access') {
        Get-TestScopeWarning -Scope $_ | Should -BeExactly ''
    }
}

Describe 'The saved snapshot holds no token that stands in a name' {
    It 'takes a token out of the text before it is saved, and leaves the rest of the name' {
        $module = Get-Module -Name M365ChecklistReader
        $token = 'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.c2lnbmF0dXJlLXBhcnQ'
        $made = [pscustomobject]@{ schemaVersion = 1; tool = 'x'; sections = [pscustomobject]@{ servicePrincipals = [pscustomobject]@{ status = 'Ok'; data = @(
                        [pscustomobject]@{ displayName = "Sync $token tool" }
                        [pscustomobject]@{ displayName = 'Job Bearer abcdefghijkl0123456789' }
                        [pscustomobject]@{ displayName = "Two lines Bearer`r`nabcdefghijkl0123456789" }
                        [pscustomobject]@{ displayName = 'Password: reset portal' }
                    ) } } }
        $global:M365TestSnapshot = $made
        $folder = Join-Path -Path $TestDrive -ChildPath 'token-in-name'
        try {
            Mock -ModuleName M365ChecklistReader Get-M365ChecklistSnapshot { return $global:M365TestSnapshot }
            Invoke-M365ChecklistReader -OutputPath $folder | Out-Null
        }
        finally { Remove-Variable -Name M365TestSnapshot -Scope Global }
        $text = [System.IO.File]::ReadAllText((Join-Path -Path $folder -ChildPath 'snapshot.json'))
        $text | Should -Not -Match 'eyJ'
        $text | Should -Not -Match 'abcdefghijkl'
        $names = @((ConvertFrom-Json -InputObject $text).sections.servicePrincipals.data | ForEach-Object { $_.displayName })
        $names[0] | Should -BeExactly 'Sync [removed] tool'
        $names[1] | Should -BeExactly 'Job [removed]'
        $names[2] | Should -BeExactly 'Two lines [removed]'
        $names[3] | Should -BeExactly 'Password: reset portal'
    }
}
