# Tests of the checklist as a whole: 24 checks, one result each, honest statuses.

BeforeAll {
    . (Join-Path -Path $PSScriptRoot -ChildPath 'TestHelpers.ps1')
    Import-Module (Get-TestModuleManifest) -Force
}

Describe 'Checklist definition' {
    It 'has 24 checks, numbered 1 to 24' {
        $definitions = @(Get-M365ChecklistDefinition)
        $definitions | Should -HaveCount 24
        (@($definitions | ForEach-Object { $_.Number }) -join ',') | Should -Be ((1..24) -join ',')
        (@($definitions | ForEach-Object { $_.Id }) -join ',') | Should -Be ((Get-TestCheckId) -join ',')
    }
    It 'puts each check in the right group' {
        $definitions = @(Get-M365ChecklistDefinition)
        @($definitions | Where-Object { $_.Group -eq 'A' }) | Should -HaveCount 8
        @($definitions | Where-Object { $_.Group -eq 'B' }) | Should -HaveCount 4
        @($definitions | Where-Object { $_.Group -eq 'C' }) | Should -HaveCount 6
        @($definitions | Where-Object { $_.Group -eq 'D' }) | Should -HaveCount 6
        foreach ($definition in $definitions) {
            $definition.Id | Should -Be ($definition.Group + $definition.Number)
        }
    }
    It 'uses only the CIS references from the published checklist' {
        $allowed = @(
            ''
            'CIS 1.1.3'
            'CIS 1.1.2'
            'CIS 5.2.2'
            'CIS 5.2.3'
            'CIS 5.2.2.3'
            'CIS 5.1.5 (related section, not an exact match)'
            'CIS 6.2.1'
            'CIS 6.1'
            'CIS 2.1'
        )
        foreach ($definition in @(Get-M365ChecklistDefinition)) {
            $definition.CisReference | Should -BeIn $allowed
        }
    }
    It 'gives no CIS reference to the backup checks' {
        foreach ($definition in @(Get-M365ChecklistDefinition | Where-Object { $_.Group -eq 'D' })) {
            $definition.CisReference | Should -BeNullOrEmpty
            $definition.Automation | Should -Be 'Manual'
        }
    }
}

Describe 'One result for each check' {
    BeforeAll {
        $goodResults = @(Test-M365Checklist -Snapshot (Get-TestSnapshot -Name 'good-tenant'))
        $poorResults = @(Test-M365Checklist -Snapshot (Get-TestSnapshot -Name 'poor-tenant'))
        $emptyResults = @(Test-M365Checklist -Snapshot ([pscustomobject]@{ schemaVersion = 1; sections = [pscustomobject]@{} }))
    }

    It 'returns 24 results for every snapshot' {
        $goodResults | Should -HaveCount 24
        $poorResults | Should -HaveCount 24
        $emptyResults | Should -HaveCount 24
    }
    It 'returns exactly one result for check <_>' -ForEach @(
        'A1', 'A2', 'A3', 'A4', 'A5', 'A6', 'A7', 'A8',
        'B9', 'B10', 'B11', 'B12',
        'C13', 'C14', 'C15', 'C16', 'C17', 'C18',
        'D19', 'D20', 'D21', 'D22', 'D23', 'D24'
    ) {
        $id = $_
        @($goodResults | Where-Object { $_.Id -eq $id }) | Should -HaveCount 1
        @($poorResults | Where-Object { $_.Id -eq $id }) | Should -HaveCount 1
        @($emptyResults | Where-Object { $_.Id -eq $id }) | Should -HaveCount 1
    }
    It 'returns results in checklist order' {
        (@($goodResults | ForEach-Object { $_.Id }) -join ',') | Should -Be ((Get-TestCheckId) -join ',')
    }
    It 'gives every result the expected properties and a known status' {
        $statuses = @('Pass', 'Fail', 'Warning', 'Manual', 'NotAvailable', 'Error')
        $properties = @('Id', 'Title', 'Status', 'Evidence', 'Detail', 'CisReference', 'Licence')
        foreach ($result in @($goodResults) + @($poorResults) + @($emptyResults)) {
            foreach ($property in $properties) {
                $result.PSObject.Properties.Name | Should -Contain $property
            }
            $result.Status | Should -BeIn $statuses
            $result.Title | Should -Not -BeNullOrEmpty
            $result.Detail | Should -Not -BeNullOrEmpty
        }
    }
    It 'reports no Error for the fixtures' {
        @(@($goodResults) + @($poorResults) + @($emptyResults) | Where-Object { $_.Status -eq 'Error' }) | Should -HaveCount 0
    }
}

Describe 'Honest statuses' {
    It 'never passes or fails a check when the snapshot has no data' {
        $results = @(Test-M365Checklist -Snapshot ([pscustomobject]@{ schemaVersion = 1; sections = [pscustomobject]@{} }))
        foreach ($result in $results) {
            if ($result.Group -eq 'D') {
                $result.Status | Should -Be 'Manual'
            }
            else {
                $result.Status | Should -Be 'NotAvailable'
                $result.Detail | Should -Match 'The snapshot has no'
            }
        }
    }
    It 'does not crash on a snapshot with no sections at all' {
        $results = @(Test-M365Checklist -Snapshot ([pscustomobject]@{ schemaVersion = 1 }))
        $results | Should -HaveCount 24
        @($results | Where-Object { $_.Status -eq 'Pass' -or $_.Status -eq 'Fail' -or $_.Status -eq 'Error' }) | Should -HaveCount 0
    }
    It 'never passes a backup check, whatever the tenant looks like' {
        $results = @(Test-M365Checklist -Snapshot (Get-TestSnapshot -Name 'good-tenant') | Where-Object { $_.Group -eq 'D' })
        $results | Should -HaveCount 6
        @($results | Where-Object { $_.Status -ne 'Manual' }) | Should -HaveCount 0
    }
    It 'passes only checks that are marked as automated or partly automated' {
        $results = @(Test-M365Checklist -Snapshot (Get-TestSnapshot -Name 'good-tenant') | Where-Object { $_.Status -eq 'Pass' })
        $results.Count | Should -BeGreaterThan 0
        foreach ($result in $results) {
            $result.Automation | Should -BeIn @('Automated', 'Partly automated')
        }
    }
    It 'reports Error, not a crash, when a check throws' {
        # Replace one check inside the module with one that throws, then load the module again.
        $module = Get-Module -Name M365ChecklistReader
        & $module { function script:Test-CheckA1 { throw 'This check is broken.' } }
        try {
            $results = @(Test-M365Checklist -Snapshot (Get-TestSnapshot -Name 'good-tenant'))
        }
        finally {
            Import-Module (Get-TestModuleManifest) -Force
        }
        $results | Should -HaveCount 24
        $first = @($results | Where-Object { $_.Id -eq 'A1' })[0]
        $first.Status | Should -Be 'Error'
        $first.Detail | Should -Match 'could not be evaluated'
        @($results | Where-Object { $_.Status -eq 'Error' }) | Should -HaveCount 1
    }
}

Describe 'Requested permissions' {
    It 'asks for read scopes only' {
        $permissions = @(Get-M365ChecklistPermission)
        $permissions.Count | Should -BeGreaterThan 0
        foreach ($permission in $permissions) {
            $permission.Scope | Should -Match '^[A-Za-z]+\.Read\.(All|Directory)$'
            $permission.Scope | Should -Not -Match 'ReadWrite|FullControl|\.Send|\.Manage'
            $permission.Reason | Should -Not -BeNullOrEmpty
        }
    }
    It 'documents every scope in the README' {
        $readme = Get-Content -LiteralPath (Join-Path -Path (Get-TestRepositoryRoot) -ChildPath 'README.md') -Raw
        foreach ($permission in @(Get-M365ChecklistPermission)) {
            $readme | Should -Match ([regex]::Escape($permission.Scope))
        }
    }
}
