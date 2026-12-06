# Language tests: the English output stays what it was, whatever is done to make
# room for other languages.

BeforeAll {
    . (Join-Path -Path $PSScriptRoot -ChildPath 'TestHelpers.ps1')
    Import-Module (Get-TestModuleManifest) -Force
}

Describe 'The English output is unchanged' {
    # The stored copies were made at commit 2d99b85. A deliberate change to the
    # English wording means making them again, and saying so in the changelog.
    It 'gives the same <File> for the <Name> fixture, byte for byte' -ForEach @(
        @{ Name = 'good-tenant'; File = 'report.md' }
        @{ Name = 'good-tenant'; File = 'report.html' }
        @{ Name = 'good-tenant'; File = 'app.txt' }
        @{ Name = 'poor-tenant'; File = 'report.md' }
        @{ Name = 'poor-tenant'; File = 'report.html' }
        @{ Name = 'poor-tenant'; File = 'app.txt' }
    ) {
        $path = Join-Path -Path (Get-TestRepositoryRoot) -ChildPath "tests\baseline\en\$Name\$File"
        $stored = [System.IO.File]::ReadAllText($path, [System.Text.Encoding]::UTF8).Replace("`r`n", "`n")
        $now = (Get-TestBaselineText -Name $Name)[$File]
        $now.Length | Should -Be $stored.Length
        [string]::CompareOrdinal($now, $stored) | Should -Be 0
    }
}