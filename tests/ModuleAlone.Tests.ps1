# The module folder on its own, as the PowerShell Gallery would give it: without the
# README, the tests and the launcher.

BeforeAll {
    . (Join-Path -Path $PSScriptRoot -ChildPath 'TestHelpers.ps1')
    $manifest = Import-PowerShellDataFile -Path (Get-TestModuleManifest)
    $alone = Join-Path -Path $TestDrive -ChildPath "M365ChecklistReader\$($manifest.ModuleVersion)"
    New-Item -ItemType Directory -Path (Split-Path -Path $alone -Parent) -Force | Out-Null
    Copy-Item -LiteralPath (Get-TestSourceFolder) -Destination $alone -Recurse
}

Describe 'The module folder alone' {
    It 'offers the example and evaluates it, with nothing else from the download' {
        # In a new PowerShell, so that the module of the other tests stays as it is.
        $file = Join-Path -Path $TestDrive -ChildPath 'alone.ps1'
        Set-Content -LiteralPath $file -Encoding ASCII -Value @'
param($Folder, $Name)
$ErrorActionPreference = 'Stop'
$env:PSModulePath = "$Folder;$PSHOME\Modules"
Import-Module -Name $Name
$path = & (Get-Module -Name $Name) { Get-UiExamplePath }
$document = Invoke-M365ChecklistReader -SnapshotPath $path -NoFiles
"ANSWER $((Get-Module -Name $Name).ModuleBase)|$path|$(@($document.results).Count)"
'@
        $output = @(& (Get-Process -Id $PID).Path -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $file -Folder (Get-Item -LiteralPath $TestDrive).FullName -Name 'M365ChecklistReader')
        $answer = @($output | Where-Object { [string]$_ -like 'ANSWER *' })
        $answer | Should -HaveCount 1
        $parts = ([string]$answer[0]).Substring(7).Split('|')
        $parts[1] | Should -BeExactly (Join-Path -Path $parts[0] -ChildPath 'Examples\poor-tenant.json')
        $parts[0] | Should -Match "M365ChecklistReader\\$([regex]::Escape($manifest.ModuleVersion))$"
        $parts[2] | Should -Be 24
    }
    It 'carries the licence, the same as the one of the repository' {
        (Get-FileHash -LiteralPath (Join-Path -Path $alone -ChildPath 'LICENSE')).Hash | Should -BeExactly (Get-FileHash -LiteralPath (Join-Path -Path (Get-TestRepositoryRoot) -ChildPath 'LICENSE')).Hash
    }
    It 'says in its description what a person must know before they install it' {
        $text = [string]$manifest.Description
        $text | Should -Match 'It only reads'
        $text | Should -Match 'one live tenant'
        $text | Should -Match 'Nobody from outside Nexa Core Security has reviewed'
        $text | Should -Match 'not a Microsoft product'
        # The versions are those the tool itself names.
        . (Join-Path -Path (Get-TestSourceFolder) -ChildPath 'Private\Collect\Connect.ps1')
        $text | Should -Match ([regex]::Escape("Microsoft.Graph.Authentication $($script:TestedModule.Graph) and ExchangeOnlineManagement $($script:TestedModule.Exchange)"))
    }
    It 'has what the PowerShell Gallery asks for or recommends' {
        # https://learn.microsoft.com/en-us/powershell/gallery/concepts/publishing-guidelines
        (@($manifest.CompatiblePSEditions) -join ',') | Should -BeExactly 'Desktop,Core'
        foreach ($name in @('LicenseUri', 'ProjectUri', 'ReleaseNotes')) { [string]$manifest.PrivateData.PSData[$name] | Should -Match '^https://github\.com/OmarGhzali/m365-checklist-reader' }
        foreach ($tag in @($manifest.PrivateData.PSData.Tags)) { $tag | Should -Match '^[A-Za-z0-9]+$' }
        Test-ModuleManifest -Path (Get-TestModuleManifest) | Should -Not -BeNullOrEmpty
    }
}
