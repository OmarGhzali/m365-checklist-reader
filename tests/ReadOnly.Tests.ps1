# The read-only test. It scans the module source and fails if anything could change a tenant.

BeforeAll {
    . (Join-Path -Path $PSScriptRoot -ChildPath 'TestHelpers.ps1')
    . (Join-Path -Path $PSScriptRoot -ChildPath 'ReadOnlyScan.ps1')
}

Describe 'The module source is read-only' {
    It 'has source files to scan' {
        $files = @(Get-ChildItem -LiteralPath (Get-TestSourceFolder) -Recurse -File | Where-Object { $_.Extension -eq '.ps1' -or $_.Extension -eq '.psm1' })
        $files.Count | Should -BeGreaterThan 10
    }
    It 'calls nothing outside the allowlists' {
        $violations = @(Get-RepositoryReadOnlyViolation -SourceFolder (Get-TestSourceFolder))
        ($violations -join "`n") | Should -BeNullOrEmpty
    }
    It 'calls Microsoft Graph in exactly one place' {
        $hits = @(Get-ChildItem -LiteralPath (Get-TestSourceFolder) -Recurse -File -Include '*.ps1', '*.psm1' | Select-String -Pattern '^\s*[^#\s].*Invoke-MgGraphRequest\s+-' )
        $hits | Should -HaveCount 1
        $hits[0].Line | Should -Match 'Invoke-MgGraphRequest -Method GET '
        $hits[0].Path | Should -Match 'Invoke-GraphGetRequest\.ps1$'
    }
    It 'uses only Get- cmdlets for Exchange Online' {
        $text = Get-Content -LiteralPath (Join-Path -Path (Get-TestSourceFolder) -ChildPath 'Private\Collect\Exchange.ps1') -Raw
        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseInput($text, [ref]$tokens, [ref]$errors)
        $names = @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() })
        $local = @('Invoke-CollectorStep', 'Invoke-StepNote', 'ForEach-Object', 'Where-Object', 'Write-Verbose', 'New-Object')
        $other = @($names | Where-Object { $_ -notmatch '^Get-' -and $local -notcontains $_ })
        ($other -join ', ') | Should -BeNullOrEmpty
    }
}

Describe 'The scanner catches what it should' {
    It 'flags <Name>' -ForEach @(
        @{ Name = 'an Exchange cmdlet that changes a mailbox'; Code = 'Set-Mailbox -Identity a -ForwardingSmtpAddress b' }
        @{ Name = 'an Exchange cmdlet that removes a rule'; Code = 'Remove-InboxRule -Identity a' }
        @{ Name = 'a Graph cmdlet that creates a user'; Code = 'New-MgUser -DisplayName a' }
        @{ Name = 'a Graph cmdlet that updates a policy'; Code = 'Update-MgPolicyAuthorizationPolicy -BodyParameter $b' }
        @{ Name = 'a Graph POST request'; Code = 'Invoke-MgGraphRequest -Method POST -Uri /v1.0/users' }
        @{ Name = 'a Graph PATCH request'; Code = 'Invoke-MgGraphRequest -Method PATCH -Uri /v1.0/users/1' }
        @{ Name = 'a Graph DELETE request'; Code = 'Invoke-MgGraphRequest -Method DELETE -Uri /v1.0/users/1' }
        @{ Name = 'a Graph request with no method'; Code = 'Invoke-MgGraphRequest -Uri /v1.0/users' }
        @{ Name = 'a Graph request whose method is a variable'; Code = 'Invoke-MgGraphRequest -Method $m -Uri /v1.0/users' }
        @{ Name = 'a raw web request'; Code = 'Invoke-RestMethod -Uri https://graph.microsoft.com/v1.0/users -Method Post' }
        @{ Name = 'a command held in a variable'; Code = '& $command -Identity a' }
        @{ Name = 'an expression built from text'; Code = 'Invoke-Expression $text' }
        @{ Name = 'a file written through .NET'; Code = '[System.IO.File]::WriteAllText($p, $t)' }
        @{ Name = 'a file removed'; Code = 'Remove-Item -Path $p' }
        @{ Name = 'a web client object'; Code = 'New-Object System.Net.WebClient' }
        @{ Name = 'an alias'; Code = 'gci | % { $_ }' }
        @{ Name = 'a module function with a changing verb'; Code = 'function Set-Thing { }' }
    ) {
        $violations = @(Get-ReadOnlyViolation -ScriptText $Code -FileName 'Example.ps1')
        $violations.Count | Should -BeGreaterThan 0
    }
    It 'flags a Graph GET request outside the one allowed file' {
        $violations = @(Get-ReadOnlyViolation -ScriptText 'Invoke-MgGraphRequest -Method GET -Uri /v1.0/users' -FileName 'Example.ps1')
        $violations.Count | Should -BeGreaterThan 0
    }
    It 'accepts <Name>' -ForEach @(
        @{ Name = 'an Exchange Get- cmdlet'; Code = 'Get-Mailbox -ResultSize Unlimited | ForEach-Object { $_.Name }' }
        @{ Name = 'a DNS lookup'; Code = 'Resolve-DnsName -Name example.com -Type TXT' }
        @{ Name = 'a local folder'; Code = 'New-Item -ItemType Directory -Path $p | Out-Null' }
    ) {
        $violations = @(Get-ReadOnlyViolation -ScriptText $Code -FileName 'Example.ps1')
        ($violations -join "`n") | Should -BeNullOrEmpty
    }
    It 'accepts the one Graph GET request in its own file' {
        $violations = @(Get-ReadOnlyViolation -ScriptText 'Invoke-MgGraphRequest -Method GET -Uri $Uri' -FileName 'Invoke-GraphGetRequest.ps1')
        ($violations -join "`n") | Should -BeNullOrEmpty
    }
}

Describe 'The Microsoft Graph request helper' {
    BeforeAll {
        function Invoke-MgGraphRequest { param($Method, $Uri, $OutputType) return "sent:$Uri" }
        . (Join-Path -Path $PSScriptRoot -ChildPath '..\src\M365ChecklistReader\Private\Collect\Invoke-GraphGetRequest.ps1')
    }
    It 'accepts <Uri>' -TestCases @(
        @{ Uri = '/v1.0/organization' }
        @{ Uri = '/beta/reports/servicePrincipalSignInActivities' }
        @{ Uri = 'https://graph.microsoft.com/v1.0/users?$skiptoken=abc' }
        @{ Uri = 'https://graph.microsoft.us/beta/users?$skiptoken=abc' }
    ) {
        param($Uri)
        Invoke-GraphGetRequest -Uri $Uri | Should -Be "sent:$Uri"
    }
    It 'refuses <Uri>' -TestCases @(
        @{ Uri = 'https://example.com/v1.0/users' }
        @{ Uri = 'https://graph.microsoft.com.example.com/v1.0/users' }
        @{ Uri = 'http://graph.microsoft.com/v1.0/users' }
        @{ Uri = 'https://graph.microsoft.com/other' }
        @{ Uri = 'users' }
    ) {
        param($Uri)
        { Invoke-GraphGetRequest -Uri $Uri } | Should -Throw
    }
}
