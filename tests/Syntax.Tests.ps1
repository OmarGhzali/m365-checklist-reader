# Every PowerShell file in the repository must parse without errors.

BeforeAll {
    . (Join-Path -Path $PSScriptRoot -ChildPath 'TestHelpers.ps1')
}

Describe 'PowerShell syntax' {
    It 'parses every PowerShell file without errors' {
        $root = Get-TestRepositoryRoot
        $files = @(Get-ChildItem -LiteralPath $root -Recurse -File | Where-Object { $_.FullName -notmatch '[\\/]\.git[\\/]' -and $_.Extension -in @('.ps1', '.psm1', '.psd1') })
        $files.Count | Should -BeGreaterThan 20
        $problems = @(
            foreach ($file in $files) {
                $tokens = $null
                $errors = $null
                [void][System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$tokens, [ref]$errors)
                foreach ($parseError in @($errors)) {
                    "$($file.Name):$($parseError.Extent.StartLineNumber): $($parseError.Message)"
                }
            }
        )
        ($problems -join "`n") | Should -BeNullOrEmpty
    }
    It 'has a valid module manifest that exports the entry command' {
        $manifest = Test-ModuleManifest -Path (Get-TestModuleManifest)
        $manifest.Version.ToString() | Should -Be '0.2.0'
        $manifest.ExportedFunctions.Keys | Should -Contain 'Invoke-M365ChecklistReader'
        $manifest.ExportedFunctions.Keys | Should -Contain 'Test-M365Checklist'
        $manifest.ExportedFunctions.Keys | Should -Contain 'Show-M365ChecklistReader'
    }
    It 'gives every exported command help text' {
        Import-Module (Get-TestModuleManifest) -Force
        foreach ($command in @(Get-Command -Module M365ChecklistReader)) {
            (Get-Help -Name $command.Name).Synopsis | Should -Not -BeNullOrEmpty
            (Get-Help -Name $command.Name).Synopsis | Should -Not -Match ('^\s*' + $command.Name)
        }
    }
}
