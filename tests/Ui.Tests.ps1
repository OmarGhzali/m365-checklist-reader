# Tests of the app window. Most of them test the logic in UiLogic.ps1, which needs no
# window. The window file itself is checked as XML, and loaded where WPF is available.
# No tenant is contacted and nobody signs in.

BeforeDiscovery {
    # WPF exists on Windows only. $IsWindows does not exist in Windows PowerShell 5.1.
    $NoWpf = -not ($PSVersionTable.PSEdition -eq 'Desktop' -or $IsWindows)
}

BeforeAll {
    . (Join-Path -Path $PSScriptRoot -ChildPath 'TestHelpers.ps1')
    Import-Module (Get-TestModuleManifest) -Force
    $module = Get-Module -Name M365ChecklistReader

    function Get-TestUiFolder {
        return (Join-Path -Path (Get-TestSourceFolder) -ChildPath 'Ui')
    }

    function Get-TestXamlFile {
        return @(Get-ChildItem -LiteralPath (Get-TestRepositoryRoot) -Recurse -File -Filter '*.xaml' | Where-Object { $_.FullName -notmatch '[\\/]\.git[\\/]' })
    }

    function Get-TestXamlDocument {
        $document = New-Object System.Xml.XmlDocument
        $document.Load((Join-Path -Path (Get-TestUiFolder) -ChildPath 'MainWindow.xaml'))
        return $document
    }

    function Get-TestXamlName {
        # The x:Name of an element, or an empty string.
        param($Element)
        return [string]$Element.GetAttribute('Name', 'http://schemas.microsoft.com/winfx/2006/xaml')
    }

    function Get-TestContrastRatio {
        # The WCAG contrast ratio of two colours written as #RRGGBB.
        param([string]$First, [string]$Second)

        $luminance = foreach ($colour in @($First, $Second)) {
            $channels = foreach ($offset in 1, 3, 5) {
                $value = [Convert]::ToInt32($colour.Substring($offset, 2), 16) / 255
                if ($value -le 0.03928) { $value / 12.92 } else { [Math]::Pow(($value + 0.055) / 1.055, 2.4) }
            }
            (0.2126 * $channels[0]) + (0.7152 * $channels[1]) + (0.0722 * $channels[2])
        }
        $lighter = [Math]::Max($luminance[0], $luminance[1])
        $darker = [Math]::Min($luminance[0], $luminance[1])
        return (($lighter + 0.05) / ($darker + 0.05))
    }

    function Invoke-TestStaScript {
        # Runs a script on a single-threaded thread of its own, which WPF needs,
        # whatever kind of thread the tests run on.
        param([string]$Script, [object[]]$ArgumentList = @())

        $runspace = [runspacefactory]::CreateRunspace()
        $runspace.ApartmentState = 'STA'
        $runspace.ThreadOptions = 'ReuseThread'
        $runspace.Open()
        $shell = [powershell]::Create()
        $shell.Runspace = $runspace
        try {
            [void]$shell.AddScript($Script)
            foreach ($argument in $ArgumentList) { [void]$shell.AddArgument($argument) }
            $output = @($shell.Invoke())
            if ($shell.Streams.Error.Count -gt 0) {
                throw "The script wrote an error: $($shell.Streams.Error[0])"
            }
            return $output
        }
        finally {
            $shell.Dispose()
            $runspace.Dispose()
        }
    }
}

Describe 'App window: output folder' {
    It 'suggests a dated folder under the given Documents folder' {
        $now = [datetime]::new(2026, 12, 2, 14, 30, 0)
        $path = & $module { param($root, $now) Get-UiDefaultOutputPath -Root $root -Now $now } $TestDrive $now
        $path | Should -Be (Join-Path -Path (Join-Path -Path $TestDrive -ChildPath 'M365 Checklist Reader') -ChildPath '2026-12-02 1430')
    }
    It 'does not create the folder it suggests' {
        $now = [datetime]::new(2026, 1, 5, 9, 5, 0)
        $path = & $module { param($root, $now) Get-UiDefaultOutputPath -Root $root -Now $now } $TestDrive $now
        Test-Path -LiteralPath $path | Should -BeFalse
    }
    It 'adds a number when the folder exists already' {
        $now = [datetime]::new(2026, 12, 3, 8, 0, 0)
        $first = & $module { param($root, $now) Get-UiDefaultOutputPath -Root $root -Now $now } $TestDrive $now
        New-Item -ItemType Directory -Path $first | Out-Null
        $second = & $module { param($root, $now) Get-UiDefaultOutputPath -Root $root -Now $now } $TestDrive $now
        $second | Should -Be "$first (2)"
        New-Item -ItemType Directory -Path $second | Out-Null
        $third = & $module { param($root, $now) Get-UiDefaultOutputPath -Root $root -Now $now } $TestDrive $now
        $third | Should -Be "$first (3)"
    }
    It 'uses the Documents folder of the person' {
        $folder = & $module { Get-UiDocumentFolder }
        $folder | Should -Be ([Environment]::GetFolderPath('MyDocuments'))
    }
    It 'says <Expected> for the synced-folder question on <Path>' -ForEach @(
        @{ Path = 'C:\Users\a\OneDrive\Documents\M365 Checklist Reader\x'; Expected = $true }
        @{ Path = 'C:\Users\a\OneDrive'; Expected = $true }
        @{ Path = 'c:\users\a\onedrive\x'; Expected = $true }
        @{ Path = 'C:\Users\a\OneDriveOther\x'; Expected = $false }
        @{ Path = 'C:\Users\a\Documents\x'; Expected = $false }
        @{ Path = ''; Expected = $false }
    ) {
        $answer = & $module { param($path) Test-UiSyncedPath -Path $path -SyncRoot @('C:\Users\a\OneDrive', '', $null) } $Path
        $answer | Should -Be $Expected
    }
}

Describe 'App window: prerequisites' {
    BeforeAll {
        $both = @(
            [pscustomobject]@{ Name = 'Microsoft.Graph.Authentication'; Version = [version]'2.25.0' }
            [pscustomobject]@{ Name = 'Microsoft.Graph.Authentication'; Version = [version]'2.3.0' }
            [pscustomobject]@{ Name = 'ExchangeOnlineManagement'; Version = [version]'3.6.0' }
        )
        $graphOnly = @([pscustomobject]@{ Name = 'Microsoft.Graph.Authentication'; Version = [version]'2.25.0' })
        $oldGraph = @(
            [pscustomobject]@{ Name = 'Microsoft.Graph.Authentication'; Version = [version]'1.28.0' }
            [pscustomobject]@{ Name = 'ExchangeOnlineManagement'; Version = [version]'3.6.0' }
        )
    }

    It 'reports both modules as ready when both are installed' {
        $rows = @(& $module { param($list) Get-UiPrerequisite -AvailableModule $list } $both)
        $rows | Should -HaveCount 2
        @($rows | Where-Object { $_.Ready }) | Should -HaveCount 2
        $rows[0].Name | Should -Be 'Microsoft.Graph.Authentication'
        $rows[0].Version | Should -Be '2.25.0'
        $rows[0].StatusText | Should -Match '^Found, version 2\.25\.0\.'
        $rows[1].Name | Should -Be 'ExchangeOnlineManagement'
    }
    It 'reports both modules as missing when none is installed' {
        $rows = @(& $module { Get-UiPrerequisite -AvailableModule @() })
        $rows | Should -HaveCount 2
        @($rows | Where-Object { $_.Ready -or $_.Found }) | Should -HaveCount 0
        $rows[0].StatusText | Should -Match '^Not found\.'
    }
    It 'shows the exact install command for <Name>' -ForEach @(
        @{ Name = 'Microsoft.Graph.Authentication' }
        @{ Name = 'ExchangeOnlineManagement' }
    ) {
        $rows = @(& $module { Get-UiPrerequisite -AvailableModule @() })
        $row = @($rows | Where-Object { $_.Name -eq $Name })[0]
        $row.InstallCommand | Should -BeExactly "Install-Module $Name -Scope CurrentUser"
    }
    It 'asks for a newer version when the installed one is too old' {
        $rows = @(& $module { param($list) Get-UiPrerequisite -AvailableModule $list } $oldGraph)
        $rows[0].Found | Should -BeTrue
        $rows[0].Ready | Should -BeFalse
        $rows[0].StatusText | Should -Match 'Version 2\.0\.0 or later is needed'
        $rows[0].InstallCommand | Should -BeExactly 'Install-Module Microsoft.Graph.Authentication -Scope CurrentUser -Force'
        $rows[1].Ready | Should -BeTrue
    }
    It 'stops a read when Microsoft.Graph.Authentication is missing, even if Exchange Online is skipped' {
        $missing = @(& $module { $rows = @(Get-UiPrerequisite -AvailableModule @()); Get-UiMissingPrerequisite -Prerequisite $rows -SkipExchange })
        $missing | Should -HaveCount 1
        $missing[0].Name | Should -Be 'Microsoft.Graph.Authentication'
    }
    It 'stops a read when ExchangeOnlineManagement is missing and Exchange Online is not skipped' {
        $missing = @(& $module { param($list) $rows = @(Get-UiPrerequisite -AvailableModule $list); Get-UiMissingPrerequisite -Prerequisite $rows } $graphOnly)
        $missing | Should -HaveCount 1
        $missing[0].Name | Should -Be 'ExchangeOnlineManagement'
    }
    It 'lets a read go ahead without ExchangeOnlineManagement when Exchange Online is skipped' {
        $missing = @(& $module { param($list) $rows = @(Get-UiPrerequisite -AvailableModule $list); Get-UiMissingPrerequisite -Prerequisite $rows -SkipExchange } $graphOnly)
        $missing | Should -HaveCount 0
    }
    It 'explains a missing module in plain words, and offers to skip Exchange Online when that is the only gap' {
        $message = & $module { param($list) $rows = @(Get-UiPrerequisite -AvailableModule $list); Get-UiMissingModuleMessage -Missing @(Get-UiMissingPrerequisite -Prerequisite $rows) -ShellName 'Windows PowerShell' } $graphOnly
        $message.Kind | Should -Be 'MissingModule'
        $message.Title | Should -Not -BeNullOrEmpty
        $message.Advice | Should -Match 'ExchangeOnlineManagement'
        $message.Advice | Should -Match 'does not install anything'
        $message.Advice | Should -Match 'Skip Exchange Online'
        $message.Advice | Should -Match 'Windows PowerShell'
    }
    It 'names the PowerShell that the module must be installed from' {
        (& $module { Get-UiShellName -Edition 'Core' }) | Should -Be 'PowerShell 7'
        (& $module { Get-UiShellName -Edition 'Desktop' }) | Should -Be 'Windows PowerShell'
    }
    It 'looks the modules up without error when no list is given' {
        $rows = @(& $module { Get-UiPrerequisite })
        $rows | Should -HaveCount 2
    }
}

Describe 'App window: options' {
    BeforeAll {
        $folder = Join-Path -Path $TestDrive -ChildPath 'options-output'
    }

    It 'builds the parameters for reading a tenant' {
        $option = & $module { param($folder) ConvertTo-UiRunParameter -OutputPath $folder -TenantId ' example.com ' -SignInLogDays '7' -SkipExchange -Html } $folder
        $option.Valid | Should -BeTrue
        $option.Problem | Should -BeNullOrEmpty
        $option.Parameter.OutputPath | Should -Be $folder
        $option.Parameter.TenantId | Should -Be 'example.com'
        $option.Parameter.SignInLogDays | Should -Be 7
        $option.Parameter.SkipExchange | Should -BeTrue
        $option.Parameter.Html | Should -BeTrue
        $option.Parameter.ContainsKey('SkipDns') | Should -BeFalse
        $option.Parameter.ContainsKey('SnapshotPath') | Should -BeFalse
    }
    It 'uses 30 days and no tenant ID when those boxes are empty' {
        $option = & $module { param($folder) ConvertTo-UiRunParameter -OutputPath $folder -TenantId '' -SignInLogDays '' } $folder
        $option.Valid | Should -BeTrue
        $option.Parameter.SignInLogDays | Should -Be 30
        $option.Parameter.ContainsKey('TenantId') | Should -BeFalse
        $option.Parameter.ContainsKey('Html') | Should -BeFalse
    }
    It 'builds the parameters for a saved snapshot, with nothing that belongs to a live read' {
        $option = & $module { param($folder) ConvertTo-UiRunParameter -OutputPath $folder -SnapshotPath 'C:\data\snapshot.json' -TenantId 'not used' -SignInLogDays 'not used' -SkipExchange -SkipDns -Html } $folder
        $option.Valid | Should -BeTrue
        $option.Parameter.SnapshotPath | Should -Be 'C:\data\snapshot.json'
        $option.Parameter.Html | Should -BeTrue
        (@($option.Parameter.Keys | Sort-Object) -join ',') | Should -Be 'Html,OutputPath,SnapshotPath'
    }
    It 'never asks the tool to replace files' {
        $option = & $module { param($folder) ConvertTo-UiRunParameter -OutputPath $folder -Html } $folder
        $option.Parameter.ContainsKey('Force') | Should -BeFalse
    }
    It 'refuses <Days> as days of sign-in logs' -ForEach @(
        @{ Days = '0' }
        @{ Days = '31' }
        @{ Days = '-1' }
        @{ Days = '2.5' }
        @{ Days = 'ten' }
        @{ Days = '999' }
    ) {
        $option = & $module { param($folder, $days) ConvertTo-UiRunParameter -OutputPath $folder -SignInLogDays $days } $folder $Days
        $option.Valid | Should -BeFalse
        $option.Field | Should -Be 'SignInLogDays'
        $option.Problem | Should -Match '1 to 30'
        $option.Parameter.Count | Should -Be 0
    }
    It 'accepts <Tenant> as a tenant ID' -ForEach @(
        @{ Tenant = '11111111-2222-3333-4444-555555555555' }
        @{ Tenant = 'example.com' }
        @{ Tenant = 'example.onmicrosoft.com' }
    ) {
        $option = & $module { param($folder, $tenant) ConvertTo-UiRunParameter -OutputPath $folder -TenantId $tenant -SignInLogDays '30' } $folder $Tenant
        $option.Valid | Should -BeTrue
        $option.Parameter.TenantId | Should -Be $Tenant
    }
    It 'refuses <Tenant> as a tenant ID' -ForEach @(
        @{ Tenant = 'example.com; Remove-Item x' }
        @{ Tenant = 'two words' }
        @{ Tenant = '-TenantId' }
        @{ Tenant = 'a/b' }
    ) {
        $option = & $module { param($folder, $tenant) ConvertTo-UiRunParameter -OutputPath $folder -TenantId $tenant -SignInLogDays '30' } $folder $Tenant
        $option.Valid | Should -BeFalse
        $option.Field | Should -Be 'TenantId'
    }
    It 'refuses <Folder> as an output folder' -ForEach @(
        @{ Folder = '' }
        @{ Folder = '   ' }
        @{ Folder = 'output\here' }
        @{ Folder = '.\output' }
        @{ Folder = 'C:\out<put' }
        @{ Folder = 'C:\output\a:b' }
    ) {
        $option = & $module { param($folder) ConvertTo-UiRunParameter -OutputPath $folder -SignInLogDays '30' } $Folder
        $option.Valid | Should -BeFalse
        $option.Field | Should -Be 'OutputPath'
        $option.Problem | Should -Not -BeNullOrEmpty
    }
    It 'refuses a folder that already holds output files' {
        $used = Join-Path -Path $TestDrive -ChildPath 'used-output'
        New-Item -ItemType Directory -Path $used | Out-Null
        Set-Content -LiteralPath (Join-Path -Path $used -ChildPath 'results.json') -Value '{}'
        $option = & $module { param($folder) ConvertTo-UiRunParameter -OutputPath $folder -SignInLogDays '30' } $used
        $option.Valid | Should -BeFalse
        $option.Field | Should -Be 'OutputPath'
        $option.Problem | Should -Match 'does not replace files'
    }
    It 'accepts an existing folder that holds other files only' {
        $other = Join-Path -Path $TestDrive -ChildPath 'other-output'
        New-Item -ItemType Directory -Path $other | Out-Null
        Set-Content -LiteralPath (Join-Path -Path $other -ChildPath 'notes.txt') -Value 'x'
        $option = & $module { param($folder) ConvertTo-UiRunParameter -OutputPath $folder -SignInLogDays '30' } $other
        $option.Valid | Should -BeTrue
    }
}

Describe 'App window: results as rows' {
    BeforeAll {
        $goodResults = @(Test-M365Checklist -Snapshot (Get-TestSnapshot -Name 'good-tenant'))
        $poorResults = @(Test-M365Checklist -Snapshot (Get-TestSnapshot -Name 'poor-tenant'))
        $goodRows = @(& $module { param($results) ConvertTo-UiResultRow -Result $results } $goodResults)
        $poorRows = @(& $module { param($results) ConvertTo-UiResultRow -Result $results } $poorResults)
        $statuses = @('Pass', 'Fail', 'Warning', 'Manual', 'NotAvailable', 'Error')
    }

    It 'makes one row for each of the 24 checks, in checklist order' {
        $goodRows | Should -HaveCount 24
        $poorRows | Should -HaveCount 24
        (@($poorRows | ForEach-Object { $_.Id }) -join ',') | Should -Be ((Get-TestCheckId) -join ',')
    }
    It 'puts the rows in four groups, A to D' {
        $groups = @($goodRows | ForEach-Object { $_.GroupHeading } | Select-Object -Unique)
        $groups | Should -HaveCount 4
        $groups[0] | Should -Match '^A\. \S'
        $groups[1] | Should -Match '^B\. \S'
        $groups[2] | Should -Match '^C\. \S'
        $groups[3] | Should -Match '^D\. \S'
        @($goodRows | Where-Object { $_.Group -eq 'A' }) | Should -HaveCount 8
        @($goodRows | Where-Object { $_.Group -eq 'D' }) | Should -HaveCount 6
    }
    It 'gives every row what the detail view shows' {
        foreach ($row in @($goodRows) + @($poorRows)) {
            $row.ListTitle | Should -Match '^\d+\. \S'
            $row.StatusLabel | Should -Not -BeNullOrEmpty
            $row.Shape | Should -Not -BeNullOrEmpty
            $row.Detail | Should -Not -BeNullOrEmpty
            $row.EvidenceText | Should -Not -BeNullOrEmpty
            $row.CisReference | Should -Not -BeNullOrEmpty
            $row.Licence | Should -Not -BeNullOrEmpty
            $row.AccessibleName | Should -Match ([regex]::Escape($row.StatusLabel))
            $row.AccessibleName | Should -Match ([regex]::Escape($row.Title))
        }
    }
    It 'keeps the text of the result unchanged' {
        $result = @($poorResults | Where-Object { $_.Id -eq 'A5' })[0]
        $row = @($poorRows | Where-Object { $_.Id -eq 'A5' })[0]
        $row.Title | Should -BeExactly $result.Title
        $row.Detail | Should -BeExactly $result.Detail
        $row.Status | Should -BeExactly $result.Status
        foreach ($line in @($result.Evidence)) {
            $row.EvidenceText | Should -Match ([regex]::Escape($line))
        }
    }
    It 'says so when a result has no evidence, CIS reference or licence note' {
        $bare = [pscustomobject]@{ Id = 'A1'; Number = 1; Group = 'A'; GroupTitle = 'Accounts'; Title = 'A title.'; Status = 'Manual'; Evidence = @(); Detail = 'A detail.'; CisReference = ''; Licence = ''; Automation = 'Manual'; DataSource = '' }
        $row = @(& $module { param($result) ConvertTo-UiResultRow -Result @($result) } $bare)[0]
        $row.EvidenceText | Should -Be 'None recorded.'
        $row.CisReference | Should -Be 'None.'
        $row.Licence | Should -Be 'None.'
    }
    It 'counts the good example as 11 Pass and 13 Manual' {
        $summary = @(& $module { param($results) Get-UiSummaryCount -Result $results } $goodResults)
        $summary | Should -HaveCount 6
        (@($summary | ForEach-Object { "$($_.Status)=$($_.Count)" }) -join ',') | Should -Be 'Fail=0,Warning=0,Error=0,NotAvailable=0,Manual=13,Pass=11'
    }
    It 'counts the poor example as 9 Fail, 6 Warning, 8 Manual and 1 NotAvailable' {
        $summary = @(& $module { param($results) Get-UiSummaryCount -Result $results } $poorResults)
        (@($summary | ForEach-Object { "$($_.Status)=$($_.Count)" }) -join ',') | Should -Be 'Fail=9,Warning=6,Error=0,NotAvailable=1,Manual=8,Pass=0'
        (@($summary | ForEach-Object { $_.Count }) | Measure-Object -Sum).Sum | Should -Be 24
    }
    It 'gives every summary row words and a number for a screen reader' {
        $summary = @(& $module { param($results) Get-UiSummaryCount -Result $results } $poorResults)
        foreach ($row in $summary) {
            $row.AccessibleName | Should -Be "$($row.StatusLabel): $($row.Count)"
        }
    }
    It 'filters the rows by <Status>' -ForEach @(
        @{ Status = 'Fail'; Count = 9 }
        @{ Status = 'Warning'; Count = 6 }
        @{ Status = 'Manual'; Count = 8 }
        @{ Status = 'NotAvailable'; Count = 1 }
        @{ Status = 'Pass'; Count = 0 }
        @{ Status = 'Error'; Count = 0 }
        @{ Status = 'All'; Count = 24 }
        @{ Status = ''; Count = 24 }
    ) {
        $rows = @(& $module { param($rows, $status) Get-UiFilteredRow -Row $rows -Status $status } $poorRows $Status)
        $rows | Should -HaveCount $Count
        if ($Status -ne 'All' -and $Status -ne '') {
            @($rows | Where-Object { $_.Status -ne $Status }) | Should -HaveCount 0
        }
    }
    It 'keeps checklist order after filtering' {
        $rows = @(& $module { param($rows) Get-UiFilteredRow -Row $rows -Status 'Fail' } $poorRows)
        $numbers = @($rows | ForEach-Object { $_.Number })
        ($numbers -join ',') | Should -Be (@($numbers | Sort-Object) -join ',')
    }
    It 'offers a filter choice for all checks and for each status, with counts' {
        $options = @(& $module { param($results) Get-UiFilterOption -Result $results } $poorResults)
        $options | Should -HaveCount 7
        $options[0].Status | Should -Be 'All'
        $options[0].Label | Should -Be 'All statuses (24)'
        @($options | Where-Object { $_.Status -eq 'Fail' })[0].Label | Should -Be 'Fail (9)'
    }
    It 'shows <_> as words and a shape, not as colour alone' -ForEach @('Pass', 'Fail', 'Warning', 'Manual', 'NotAvailable', 'Error') {
        $style = & $module { param($status) Get-UiStatusStyle -Status $status } $_
        $style.Label | Should -Not -BeNullOrEmpty
        $style.ShapeName | Should -Not -BeNullOrEmpty
        $style.Shape | Should -Match '^(F0 )?M[0-9.,]+ '
        $style.Colour | Should -Match '^#[0-9A-F]{6}$'
    }
    It 'uses a different shape and different words for each status' {
        $styles = @(foreach ($status in $statuses) { & $module { param($status) Get-UiStatusStyle -Status $status } $status })
        @($styles | ForEach-Object { $_.Shape } | Select-Object -Unique) | Should -HaveCount 6
        @($styles | ForEach-Object { $_.ShapeName } | Select-Object -Unique) | Should -HaveCount 6
        @($styles | ForEach-Object { $_.Label } | Select-Object -Unique) | Should -HaveCount 6
    }
    It 'uses status colours with a contrast of at least 4.5 to 1 on white' {
        foreach ($status in $statuses) {
            $style = & $module { param($status) Get-UiStatusStyle -Status $status } $status
            Get-TestContrastRatio -First $style.Colour -Second '#FFFFFF' | Should -BeGreaterThan 4.5
        }
    }
    It 'checks contrast with a sound sum' {
        [Math]::Round((Get-TestContrastRatio -First '#000000' -Second '#FFFFFF'), 1) | Should -Be 21
        [Math]::Round((Get-TestContrastRatio -First '#767676' -Second '#FFFFFF'), 2) | Should -Be 4.54
    }
    It 'uses no colour of its own in high-contrast mode' {
        $rows = @(& $module { param($results) ConvertTo-UiResultRow -Result $results -HighContrast } $poorResults)
        @($rows | Where-Object { $_.UseColour }) | Should -HaveCount 0
        @($poorRows | Where-Object { -not $_.UseColour }) | Should -HaveCount 0
        $summary = @(& $module { param($results) Get-UiSummaryCount -Result $results -HighContrast } $poorResults)
        @($summary | Where-Object { $_.UseColour }) | Should -HaveCount 0
    }
    It 'says which tenant the results are for and when it was read' {
        $document = [pscustomobject]@{ collectedAt = '2026-11-30T09:00:00Z'; tenant = [pscustomobject]@{ displayName = 'Example Trading Ltd'; defaultDomain = 'example.com' } }
        $heading = & $module { param($document) Get-UiResultHeading -Document $document } $document
        $heading | Should -Be 'Example Trading Ltd (example.com). Read on 30 November 2026, 09:00 UTC.'
    }
    It 'does not fail when the tenant or the date is missing' {
        $heading = & $module { Get-UiResultHeading -Document ([pscustomobject]@{ results = @() }) }
        $heading | Should -Match 'not recorded'
    }
    It 'loads the results file that the tool wrote' {
        $folder = Join-Path -Path $TestDrive -ChildPath 'rows-output'
        $fixture = Join-Path -Path (Join-Path -Path $PSScriptRoot -ChildPath 'fixtures') -ChildPath 'poor-tenant.json'
        Invoke-M365ChecklistReader -OutputPath $folder -SnapshotPath $fixture | Out-Null
        $document = & $module { param($folder) Get-UiResultDocument -OutputPath $folder } $folder
        @($document.results) | Should -HaveCount 24
        $document.tenant.displayName | Should -Be 'Example Supplies Ltd'
        $rows = @(& $module { param($results) ConvertTo-UiResultRow -Result $results } @($document.results))
        @($rows | Where-Object { $_.Status -eq 'Fail' }) | Should -HaveCount 9
    }
    It 'says so when the results file is missing' {
        $empty = Join-Path -Path $TestDrive -ChildPath 'empty-output'
        New-Item -ItemType Directory -Path $empty | Out-Null
        { & $module { param($folder) Get-UiResultDocument -OutputPath $folder } $empty } | Should -Throw
    }
}

Describe 'App window: errors in plain words' {
    It 'explains <Kind> for: <Message>' -ForEach @(
        @{ Kind = 'MissingModule'; Message = 'The Microsoft.Graph.Authentication module is needed to read a tenant. Install it, or pass -SnapshotPath to evaluate a saved snapshot.' }
        @{ Kind = 'MissingModule'; Message = 'The ExchangeOnlineManagement module is needed for the mail checks. Install it, or pass -SkipExchange.' }
        @{ Kind = 'SignInCancelled'; Message = 'InteractiveBrowserCredential authentication failed: User canceled authentication.' }
        @{ Kind = 'SignInCancelled'; Message = 'A task was canceled.' }
        @{ Kind = 'SignInCancelled'; Message = 'authentication_canceled: User cancelled the sign-in.' }
        @{ Kind = 'MissingPermission'; Message = 'AADSTS65001: The user or administrator has not consented to use the application.' }
        @{ Kind = 'MissingPermission'; Message = 'Authorization_RequestDenied: Insufficient privileges to complete the operation.' }
        @{ Kind = 'MissingPermission'; Message = 'AADSTS90094: Admin consent is required.' }
        @{ Kind = 'OutputFolder'; Message = "Access to the path 'C:\Windows\output' is denied." }
        @{ Kind = 'OutputFolder'; Message = "The file 'C:\out\results.json' already exists. Choose another output folder, or pass -Force to replace it." }
        @{ Kind = 'OutputFolder'; Message = "Could not find a part of the path 'Q:\none\output'." }
        @{ Kind = 'SnapshotNotValid'; Message = "The snapshot file 'C:\x\notes.json' is not valid JSON." }
        @{ Kind = 'SnapshotNotValid'; Message = "The file 'C:\x\results.json' is not a snapshot from this tool. It has no sections." }
        @{ Kind = 'SnapshotNotValid'; Message = "The snapshot uses schema version '9'. This version of the tool reads version 1." }
        @{ Kind = 'OtherTenant'; Message = 'The current Microsoft Graph session is for tenant aaa, not bbb. Disconnect it first.' }
        @{ Kind = 'Network'; Message = 'No such host is known. (login.microsoftonline.com:443)' }
        @{ Kind = 'Unknown'; Message = 'Object reference not set to an instance of an object.' }
        @{ Kind = 'Unknown'; Message = '' }
    ) {
        $result = & $module { param($message) ConvertTo-UiErrorMessage -Message $message -Context Read } $Message
        $result.Kind | Should -Be $Kind
        $result.Title | Should -Not -BeNullOrEmpty
        $result.Advice | Should -Not -BeNullOrEmpty
        $result.Title | Should -Not -Match '(?i)exception|stack|0x[0-9a-f]{4}'
        $result.Advice | Should -Not -Match '(?i)exception|stack trace'
    }
    It 'says what to do when a file cannot be opened' {
        $result = & $module { ConvertTo-UiErrorMessage -Message 'The HTML report was not found in C:\out.' -Context Open }
        $result.Kind | Should -Be 'OpenFailed'
        $result.Advice | Should -Match 'File Explorer'
    }
    It 'cleans the technical details of anything token-like' {
        $token = 'eyJhbGciOiJSUzI1NiIsInR5cCI6IkpXVCJ9.eyJhdWQiOiJodHRwczovL2dyYXBoLm1pY3Jvc29mdC5jb20ifQ.c2lnbmF0dXJlLXBhcnQtb2YtYS1mYWtlLXRva2Vu'
        $text = "Request failed. Authorization: Bearer $token`r`naccess_token=$token client_secret: abcDEF123456~secret-value"
        $result = & $module { param($message) ConvertTo-UiErrorMessage -Message $message } $text
        foreach ($pattern in (Get-TestTokenPattern)) {
            $result.Detail | Should -Not -Match $pattern
            $result.Title | Should -Not -Match $pattern
            $result.Advice | Should -Not -Match $pattern
        }
        $result.Detail | Should -Not -Match 'abcDEF123456'
        $result.Detail | Should -Match '\[removed\]'
        $result.Detail | Should -Match 'Request failed'
    }
    It 'keeps the technical details to one line of limited length' {
        $result = & $module { param($message) ConvertTo-UiErrorMessage -Message $message } ("line one`r`nline two " + ('x' * 5000))
        $result.Detail | Should -Not -Match '[\r\n]'
        $result.Detail.Length | Should -BeLessThan 2100
    }
    It 'takes the message out of an error, without the stack trace' {
        $record = $null
        try { throw 'The snapshot file is not valid JSON.' } catch { $record = $_ }
        $text = & $module { param($record) Get-UiErrorText -ErrorObject $record } $record
        $text | Should -Be 'The snapshot file is not valid JSON.'
        $text | Should -Not -Match '(?m)^\s*at '
    }
    It 'reads the message inside a wrapped error' {
        $inner = New-Object System.InvalidOperationException 'The real reason.'
        $outer = New-Object System.Exception 'Exception calling "EndInvoke" with "1" argument(s): "The real reason."', $inner
        $text = & $module { param($exception) Get-UiErrorText -ErrorObject $exception } $outer
        $text | Should -Be 'The real reason.'
    }
    It 'shows time so far in words' {
        (& $module { Get-UiElapsedText -Elapsed ([timespan]::FromSeconds(42)) }) | Should -Be 'Time so far: 42 s'
        (& $module { Get-UiElapsedText -Elapsed ([timespan]::FromSeconds(135)) }) | Should -Be 'Time so far: 2 min 15 s'
    }
}

Describe 'App window: opening the output' {
    BeforeAll {
        $openFolder = Join-Path -Path $TestDrive -ChildPath 'open-output'
        New-Item -ItemType Directory -Path $openFolder | Out-Null
        Set-Content -LiteralPath (Join-Path -Path $openFolder -ChildPath 'report.html') -Value '<!DOCTYPE html>'
        $bareFolder = Join-Path -Path $TestDrive -ChildPath 'bare-output'
        New-Item -ItemType Directory -Path $bareFolder | Out-Null
    }

    It 'opens the output folder itself' {
        $target = & $module { param($folder) Get-UiOpenTarget -OutputFolder $folder -Item Folder } $openFolder
        $target | Should -Be (Resolve-Path -LiteralPath $openFolder).ProviderPath
    }
    It 'opens only the file named report.html in that folder' {
        $target = & $module { param($folder) Get-UiOpenTarget -OutputFolder $folder -Item HtmlReport } $openFolder
        $target | Should -Be (Join-Path -Path (Resolve-Path -LiteralPath $openFolder).ProviderPath -ChildPath 'report.html')
    }
    It 'refuses when the report was not written' {
        { & $module { param($folder) Get-UiOpenTarget -OutputFolder $folder -Item HtmlReport } $bareFolder } | Should -Throw
    }
    It 'refuses a folder that does not exist, or no folder' {
        { & $module { Get-UiOpenTarget -OutputFolder 'C:\this\folder\does\not\exist' -Item Folder } } | Should -Throw
        { & $module { Get-UiOpenTarget -OutputFolder '' -Item Folder } } | Should -Throw
    }
    It 'refuses to open <_>' -ForEach @('https://example.com', 'results.json', 'calc.exe', '..\other') {
        $item = $_
        { & $module { param($folder, $item) Get-UiOpenTarget -OutputFolder $folder -Item $item } $openFolder $item } | Should -Throw
        { & $module { param($folder, $item) Open-UiLocalPath -OutputFolder $folder -Item $item } $openFolder $item } | Should -Throw
    }
    It 'starts another program in one place only, and copies to the clipboard in one place only' {
        $files = @(Get-ChildItem -LiteralPath (Get-TestSourceFolder) -Recurse -File | Where-Object { $_.Extension -in @('.ps1', '.psm1') })
        $starts = @($files | Select-String -Pattern '^\s*Start-Process\b')
        $starts | Should -HaveCount 1
        $starts[0].Line.Trim() | Should -BeExactly 'Start-Process -FilePath $target'
        $starts[0].Path | Should -Match 'Open-UiLocalPath\.ps1$'
        @($files | Select-String -Pattern 'Invoke-Item|\bii\b|explorer\.exe|cmd\.exe|ShellExecute|Diagnostics\.Process') | Should -HaveCount 0
        $copies = @($files | Select-String -CaseSensitive -Pattern '\[System\.Windows\.Clipboard\]|Set-Clipboard|clip\.exe')
        $copies | Should -HaveCount 1
        $copies[0].Line.Trim() | Should -BeExactly '[System.Windows.Clipboard]::SetText([string]$row.InstallCommand)'
    }
}

Describe 'App window: the window file' {
    BeforeAll {
        $document = Get-TestXamlDocument
        $elements = @($document.SelectNodes('//*') | Where-Object { $_.NodeType -eq 'Element' })
        $presentation = 'http://schemas.microsoft.com/winfx/2006/xaml/presentation'
        $interactive = @('Button', 'ToggleButton', 'RepeatButton', 'CheckBox', 'RadioButton', 'TextBox', 'PasswordBox', 'RichTextBox', 'ComboBox', 'ListBox', 'ListView', 'TreeView', 'DataGrid', 'TabControl', 'Expander', 'Slider', 'ProgressBar', 'DatePicker', 'Hyperlink', 'Menu', 'MenuItem')
        $controls = @($elements | Where-Object { $interactive -contains $_.LocalName })
        $labels = @($elements | Where-Object { $_.LocalName -eq 'Label' })
        $xamlText = Get-Content -LiteralPath (Join-Path -Path (Get-TestUiFolder) -ChildPath 'MainWindow.xaml') -Raw -Encoding UTF8
    }

    It 'has at least one window file, and every one parses as XML' {
        $files = @(Get-TestXamlFile)
        $files.Count | Should -BeGreaterThan 0
        foreach ($file in $files) {
            $xml = New-Object System.Xml.XmlDocument
            { $xml.Load($file.FullName) } | Should -Not -Throw
            $xml.DocumentElement | Should -Not -BeNullOrEmpty
        }
    }
    It 'loads every window file with XamlReader' -Skip:$NoWpf {
        $script = {
            param($Path)
            Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml
            $loaded = [System.Windows.Markup.XamlReader]::Parse((Get-Content -LiteralPath $Path -Raw -Encoding UTF8))
            [pscustomobject]@{ Type = $loaded.GetType().FullName; Title = [string]$loaded.Title; MinWidth = [double]$loaded.MinWidth; MinHeight = [double]$loaded.MinHeight; ResizeMode = [string]$loaded.ResizeMode }
        }.ToString()
        foreach ($file in @(Get-TestXamlFile)) {
            $result = @(Invoke-TestStaScript -Script $script -ArgumentList @($file.FullName))
            $result | Should -HaveCount 1
            $result[0].Type | Should -Be 'System.Windows.Window'
            $result[0].Title | Should -Be 'Microsoft 365 Checklist Reader'
            $result[0].ResizeMode | Should -Be 'CanResize'
            $result[0].MinWidth | Should -BeGreaterThan 399
            $result[0].MinHeight | Should -BeGreaterThan 299
        }
    }
    It 'is named Microsoft 365 Checklist Reader and fits a 1024 by 700 screen' {
        $window = $document.DocumentElement
        $window.LocalName | Should -Be 'Window'
        $window.GetAttribute('Title') | Should -BeExactly 'Microsoft 365 Checklist Reader'
        [int]$window.GetAttribute('Width') | Should -BeLessThan 1025
        [int]$window.GetAttribute('Height') | Should -BeLessThan 701
        [int]$window.GetAttribute('MinWidth') | Should -BeLessThan 801
        [int]$window.GetAttribute('MinHeight') | Should -BeLessThan 601
        $window.GetAttribute('ResizeMode') | Should -BeIn @('', 'CanResize', 'CanResizeWithGrip')
        $window.GetAttribute('SizeToContent') | Should -BeIn @('', 'Manual')
    }
    It 'holds no code, no handlers and nothing from outside the file' {
        $document.DocumentElement.GetAttribute('Class', 'http://schemas.microsoft.com/winfx/2006/xaml') | Should -BeNullOrEmpty
        @($elements | Where-Object { $_.LocalName -eq 'Code' }) | Should -HaveCount 0
        foreach ($element in $elements) {
            foreach ($attribute in @($element.Attributes)) {
                $attribute.LocalName | Should -Not -Match '^(Click|Loaded|Checked|Unchecked|SelectionChanged|TextChanged|KeyDown|KeyUp|MouseDown|MouseUp|Closing|Closed|Source|NavigateUri)$'
                if ($attribute.Prefix -ne 'xmlns' -and $attribute.Name -ne 'xmlns') {
                    $attribute.Value | Should -Not -Match '(?i)https?:|file:|pack:|\.dll|clr-namespace'
                }
            }
        }
        @($elements | Where-Object { $_.LocalName -in @('Image', 'MediaElement', 'WebBrowser', 'Frame', 'Hyperlink') }) | Should -HaveCount 0
        @($elements | Where-Object { $_.NamespaceURI -ne $presentation -and $_.NamespaceURI -ne 'http://schemas.microsoft.com/winfx/2006/xaml' }) | Should -HaveCount 0
    }
    It 'never asks for a password' {
        @($elements | Where-Object { $_.LocalName -eq 'PasswordBox' }) | Should -HaveCount 0
        @($elements | Where-Object { (Get-TestXamlName -Element $_) -match '(?i)password|secret|token|credential' }) | Should -HaveCount 0
    }
    It 'gives every named control a different name' {
        $names = @($elements | ForEach-Object { Get-TestXamlName -Element $_ } | Where-Object { $_ })
        $names.Count | Should -BeGreaterThan 30
        @($names | Group-Object | Where-Object { $_.Count -gt 1 } | ForEach-Object { $_.Name }) | Should -HaveCount 0
    }
    It 'has the controls the app needs' {
        $names = @($elements | ForEach-Object { Get-TestXamlName -Element $_ })
        foreach ($name in @('ReadButton', 'SnapshotButton', 'CheckAgainButton', 'GraphCopyButton', 'ExchangeCopyButton', 'SkipExchangeBox', 'SkipDnsBox', 'HtmlBox', 'TenantIdBox', 'SignInDaysBox', 'OutputFolderBox', 'BrowseButton', 'CancelButton', 'RunStepText', 'RunLogList', 'SummaryList', 'FilterBox', 'ResultList', 'DetailText', 'DetailEvidence', 'DetailCis', 'DetailLicence', 'OpenReportButton', 'OpenFolderButton', 'StartAgainButton', 'MessageTitle', 'MessageAdvice', 'MessageDetailExpander', 'MessageDetailText')) {
            $names | Should -Contain $name
        }
    }
    It 'gives every interactive control an accessible name' {
        $controls.Count | Should -BeGreaterThan 20
        $unnamed = @(
            foreach ($control in $controls) {
                $name = Get-TestXamlName -Element $control
                $hasName = -not [string]::IsNullOrWhiteSpace($control.GetAttribute('AutomationProperties.Name'))
                $hasLabelledBy = -not [string]::IsNullOrWhiteSpace($control.GetAttribute('AutomationProperties.LabeledBy'))
                $text = ''
                if ($control.LocalName -in @('Button', 'ToggleButton', 'RepeatButton', 'CheckBox', 'RadioButton')) { $text = $control.GetAttribute('Content') }
                if ($control.LocalName -eq 'Expander') { $text = $control.GetAttribute('Header') }
                $hasText = (-not [string]::IsNullOrWhiteSpace($text) -and $text -notmatch '^\{')
                $hasLabel = $false
                if ($name) {
                    $target = "{Binding ElementName=$name}"
                    $hasLabel = @($labels | Where-Object { $_.GetAttribute('Target') -eq $target -and -not [string]::IsNullOrWhiteSpace($_.GetAttribute('Content')) }).Count -gt 0
                }
                if (-not ($hasName -or $hasLabelledBy -or $hasText -or $hasLabel)) {
                    "$($control.LocalName) '$name'"
                }
            }
        )
        ($unnamed -join ', ') | Should -BeNullOrEmpty
    }
    It 'points every label at a control that exists' {
        $names = @($elements | ForEach-Object { Get-TestXamlName -Element $_ } | Where-Object { $_ })
        $labels.Count | Should -BeGreaterThan 5
        foreach ($label in $labels) {
            $label.GetAttribute('Target') | Should -Match '^\{Binding ElementName=([A-Za-z0-9_]+)\}$'
            $names | Should -Contain ($label.GetAttribute('Target') -replace '^\{Binding ElementName=|\}$', '')
        }
    }
    It 'gives the results list a name for each row that a screen reader can read' {
        $xamlText | Should -Match '<Setter Property="AutomationProperties.Name" Value="\{Binding AccessibleName\}"/>'
    }
    It 'uses each access key once on the <_>' -ForEach @('StartPanel', 'RunPanel', 'ResultPanel') {
        $screenName = $_
        $screen = @($elements | Where-Object { (Get-TestXamlName -Element $_) -eq $screenName })[0]
        $message = @($elements | Where-Object { (Get-TestXamlName -Element $_) -eq 'MessagePanel' })[0]
        $screen | Should -Not -BeNullOrEmpty
        $keys = @(
            foreach ($element in @($screen.SelectNodes('.//*')) + @($message.SelectNodes('.//*'))) {
                foreach ($attributeName in @('Content', 'Header')) {
                    $text = [string]$element.GetAttribute($attributeName)
                    $match = [regex]::Match(($text -replace '__', ''), '_(\w)')
                    if ($match.Success) { $match.Groups[1].Value.ToUpperInvariant() }
                }
            }
        )
        $keys.Count | Should -BeGreaterThan 1
        @($keys | Group-Object | Where-Object { $_.Count -gt 1 } | ForEach-Object { $_.Name }) | Should -HaveCount 0
    }
    It 'has a default button on the start screen and a cancel button on the running screen' {
        (@($elements | Where-Object { $_.GetAttribute('IsDefault') -eq 'True' } | ForEach-Object { Get-TestXamlName -Element $_ }) -join ',') | Should -Be 'ReadButton'
        (@($elements | Where-Object { $_.GetAttribute('IsCancel') -eq 'True' } | ForEach-Object { Get-TestXamlName -Element $_ }) -join ',') | Should -Be 'CancelButton'
    }
    It 'takes its colours from Windows, apart from the white behind a status' {
        $fixed = @([regex]::Matches($xamlText, '(?i)"#[0-9a-f]{3,8}"') | ForEach-Object { $_.Value })
        ($fixed -join ',') | Should -Be '"#FFFFFF"'
        $named = [regex]::Matches($xamlText, '(?i)(Background|Foreground|Fill|Stroke|BorderBrush)="(?!\{|Transparent")[^"]*"')
        @($named | ForEach-Object { $_.Value }) | Should -HaveCount 0
        $xamlText | Should -Match 'SystemColors\.WindowBrushKey'
        $xamlText | Should -Match 'SystemColors\.WindowTextBrushKey'
    }
    It 'tells the person that the output holds tenant details, on the start screen and on the results screen' {
        foreach ($screenName in @('StartPanel', 'ResultPanel')) {
            $screen = @($elements | Where-Object { (Get-TestXamlName -Element $_) -eq $screenName })[0]
            $texts = @($screen.SelectNodes('.//*') | ForEach-Object { $_.GetAttribute('Text') }) -join ' '
            $texts | Should -Match 'The output holds details of the tenant'
            $texts | Should -Match 'Store it privately'
        }
    }
    It 'says that it only reads, and that a sign-in window must be closed by the person' {
        $texts = @($elements | ForEach-Object { $_.GetAttribute('Text') }) -join ' '
        $texts | Should -Match 'It only reads'
        $texts | Should -Match 'never sees, asks for or stores your password'
        $texts | Should -Match 'you must close that window yourself'
    }
    It 'uses plain words: no long dashes, no promises' {
        $xamlText | Should -Not -Match '[^\x00-\x7F]'
        $xamlText | Should -Not -Match '&#'
        $xamlText | Should -Not -Match '(?i)\b(compliant|compliance|certified|guarantee[sd]?|bulletproof|military.grade|fully secure|100%)\b'
    }
}

Describe 'App window: the window code' {
    It 'makes no network call, update check or usage report of its own' {
        $files = @(Get-ChildItem -LiteralPath (Get-TestUiFolder) -File) + @(Get-Item -LiteralPath (Join-Path -Path (Get-TestRepositoryRoot) -ChildPath 'tools\Start-M365ChecklistReaderApp.ps1'))
        $files.Count | Should -BeGreaterThan 5
        foreach ($file in $files) {
            $text = Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8
            $text = $text -replace 'http://schemas\.microsoft\.com/winfx/2006/xaml(/presentation)?', ''
            $text | Should -Not -Match '(?i)https?://|ftp://|\bNet\.(Http|Sockets|WebRequest)|WebClient|HttpClient|Invoke-WebRequest|Invoke-RestMethod|Start-BitsTransfer|telemetry|Send-MailMessage'
        }
    }
    It 'never installs a module, and never changes the script setting of the computer' {
        $files = @(Get-ChildItem -LiteralPath (Get-TestSourceFolder) -Recurse -File | Where-Object { $_.Extension -in @('.ps1', '.psm1') }) + @(Get-ChildItem -LiteralPath (Join-Path -Path (Get-TestRepositoryRoot) -ChildPath 'tools') -File -Filter '*.ps1')
        foreach ($file in $files) {
            $tokens = $null
            $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$tokens, [ref]$errors)
            $names = @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() })
            @($names | Where-Object { $_ -match '^(Install|Update|Save|Uninstall)-(Module|Script|Package|PSResource)$|^Set-ExecutionPolicy$|^Set-PSRepository$' }) | Should -HaveCount 0
        }
    }
    It 'opens a saved snapshot and lists the 24 results' -Skip:$NoWpf {
        $output = Join-Path -Path $TestDrive -ChildPath 'window-output'
        $fixture = Join-Path -Path (Join-Path -Path $PSScriptRoot -ChildPath 'fixtures') -ChildPath 'poor-tenant.json'
        $script = {
            param($Manifest, $Snapshot, $OutputFolder)
            $ErrorActionPreference = 'Stop'
            Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml, System.Windows.Forms
            Import-Module $Manifest -Force
            & (Get-Module -Name M365ChecklistReader) {
                param($Snapshot, $OutputFolder)
                $window = Initialize-UiWindow
                try {
                    $state = $script:UiState
                    $control = $state.Control
                    $startFocus = [bool]$control.ReadButton.IsDefault
                    $control.OutputFolderBox.Text = $OutputFolder
                    # The same function the 'Open a saved snapshot' button calls, once a file is chosen.
                    Invoke-UiOpenSnapshot -Path $Snapshot
                    $startedOffThread = ($state.Screen -eq 'Run' -and $null -ne $state.Run)
                    $deadline = (Get-Date).AddSeconds(120)
                    while ($state.Screen -ne 'Result' -and $control.MessagePanel.Visibility -ne 'Visible' -and (Get-Date) -lt $deadline) {
                        # Let the window's thread do its work, as it does when the window is open.
                        $frame = [System.Windows.Threading.DispatcherFrame]::new()
                        $stop = [System.Windows.Threading.DispatcherOperationCallback] { param($f) $f.Continue = $false; $null }
                        [void][System.Windows.Threading.Dispatcher]::CurrentDispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::Background, $stop, $frame)
                        [System.Windows.Threading.Dispatcher]::PushFrame($frame)
                        Start-Sleep -Milliseconds 50
                    }
                    $control.FilterBox.SelectedIndex = 1
                    $filtered = $control.ResultList.Items.Count
                    $control.FilterBox.SelectedIndex = 0
                    [pscustomobject]@{
                        Title            = [string]$window.Title
                        DefaultButton    = $startFocus
                        StartedOffThread = $startedOffThread
                        Screen           = [string]$state.Screen
                        Message          = "$($control.MessageTitle.Text) $($control.MessageDetailText.Text)"
                        Rows             = $control.ResultList.Items.Count
                        FilteredRows     = $filtered
                        Summary          = (@($control.SummaryList.ItemsSource | ForEach-Object { "$($_.Status)=$($_.Count)" }) -join ',')
                        Selected         = [string]$control.DetailTitle.Text
                        Heading          = [string]$control.ResultHeading.Text
                        ReportButton     = [bool]$control.OpenReportButton.IsEnabled
                        OutputPath       = [string]$state.OutputPath
                    }
                }
                finally {
                    $window.Close()
                    Close-UiSession
                }
            } $Snapshot $OutputFolder
        }.ToString()

        $result = @(Invoke-TestStaScript -Script $script -ArgumentList @((Get-TestModuleManifest), $fixture, $output))
        $result | Should -HaveCount 1
        $result[0].Message.Trim() | Should -BeNullOrEmpty
        $result[0].Title | Should -Be 'Microsoft 365 Checklist Reader'
        $result[0].StartedOffThread | Should -BeTrue
        $result[0].Screen | Should -Be 'Result'
        $result[0].Rows | Should -Be 24
        $result[0].FilteredRows | Should -Be 9
        $result[0].Summary | Should -Be 'Fail=9,Warning=6,Error=0,NotAvailable=1,Manual=8,Pass=0'
        $result[0].Selected | Should -Match '^1\. '
        $result[0].Heading | Should -Match 'Example Supplies Ltd'
        $result[0].ReportButton | Should -BeTrue
        foreach ($name in @('results.json', 'report.md', 'report.html')) {
            Test-Path -LiteralPath (Join-Path -Path $output -ChildPath $name) | Should -BeTrue
        }
        Test-Path -LiteralPath (Join-Path -Path $output -ChildPath 'snapshot.json') | Should -BeFalse
    }
}

Describe 'App window: the launcher' {
    BeforeAll {
        $root = Get-TestRepositoryRoot
        $launcher = Join-Path -Path $root -ChildPath 'Start-M365ChecklistReader.cmd'
        $launcherText = Get-Content -LiteralPath $launcher -Raw
        $startScript = Join-Path -Path $root -ChildPath 'tools\Start-M365ChecklistReaderApp.ps1'
    }

    It 'starts PowerShell for this run only, on a single thread, with no profile' {
        $launcherText | Should -Match '-NoProfile -ExecutionPolicy Bypass -STA -File "%APPSCRIPT%"'
        $launcherText | Should -Match 'tools\\Start-M365ChecklistReaderApp\.ps1'
        Test-Path -LiteralPath $startScript -PathType Leaf | Should -BeTrue
    }
    It 'uses PowerShell 7 if it is there, and Windows PowerShell if not' {
        $launcherText | Should -Match 'set "PSEXE=powershell\.exe"'
        $launcherText | Should -Match 'where pwsh\.exe'
        $launcherText | Should -Match 'set "PSEXE=pwsh\.exe"'
    }
    It 'changes no setting of the computer or the user' {
        $launcherText | Should -Not -Match '(?i)Set-ExecutionPolicy|reg(\.exe)? add|setx|-Scope\s+(LocalMachine|CurrentUser)|runas|-Verb'
        $launcherText | Should -Not -Match '(?i)https?:|curl|bitsadmin|Invoke-WebRequest|Install-Module'
        $launcherText | Should -Not -Match '[^\x00-\x7F]'
    }
    It 'opens the same window as the module command' {
        $text = Get-Content -LiteralPath $startScript -Raw
        $text | Should -Match '(?m)^\s*Show-M365ChecklistReader\s*$'
        (Get-Command -Module M365ChecklistReader).Name | Should -Contain 'Show-M365ChecklistReader'
    }
    It 'refuses to open the window on a thread that WPF cannot use' -Skip:$NoWpf {
        $shell = [powershell]::Create()
        $runspace = [runspacefactory]::CreateRunspace()
        $runspace.ApartmentState = 'MTA'
        $runspace.Open()
        $shell.Runspace = $runspace
        try {
            [void]$shell.AddScript('param($Manifest) Import-Module $Manifest -Force; Show-M365ChecklistReader').AddArgument((Get-TestModuleManifest))
            { $shell.Invoke() } | Should -Throw
        }
        finally {
            $shell.Dispose()
            $runspace.Dispose()
        }
    }
}
