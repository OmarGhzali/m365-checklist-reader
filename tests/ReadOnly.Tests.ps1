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
        $launcherScript = Join-Path -Path (Get-TestRepositoryRoot) -ChildPath 'tools\Start-M365ChecklistReaderApp.ps1'
        $violations = @(Get-RepositoryReadOnlyViolation -SourceFolder (Get-TestSourceFolder) -LauncherScript $launcherScript)
        ($violations -join "`n") | Should -BeNullOrEmpty
    }
    It 'holds the window code to the core rules as well, apart from the listed additions' {
        # Without the additions, the window code must fail the scan. This shows that it is scanned.
        $file = Join-Path -Path (Get-TestSourceFolder) -ChildPath 'Ui\UiWindow.ps1'
        $text = Get-Content -LiteralPath $file -Raw -Encoding UTF8
        @(Get-ReadOnlyViolation -ScriptText $text -FileName 'UiWindow.ps1').Count | Should -BeGreaterThan 0
        $uiFiles = @(Get-ChildItem -LiteralPath (Join-Path -Path (Get-TestSourceFolder) -ChildPath 'Ui') -File -Filter '*.ps1')
        $uiFiles.Count | Should -BeGreaterThan 3
        foreach ($uiFile in $uiFiles) {
            Get-ReadOnlyRuleSet -File $uiFile | Should -Be 'Ui'
        }
        Get-ReadOnlyRuleSet -File (Get-Item -LiteralPath (Join-Path -Path (Get-TestSourceFolder) -ChildPath 'Private\Common.ps1')) | Should -Be 'Core'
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
    It 'flags <Name>' -ForEach @(
        @{ Name = 'a sign-out outside its own file'; File = 'Connect.ps1'; Code = 'Disconnect-MgGraph' }
        @{ Name = 'an Exchange sign-out outside its own file'; File = 'Exchange.ps1'; Code = 'Disconnect-ExchangeOnline -Confirm:$false' }
        @{ Name = 'a sign-out in the command that runs the tool'; File = 'Invoke-M365ChecklistReader.ps1'; Code = 'Disconnect-MgGraph' }
        @{ Name = 'a Graph sign-out with a parameter'; File = 'Invoke-SessionSignOut.ps1'; Code = 'Disconnect-MgGraph -ContextScope CurrentUser' }
        @{ Name = 'an Exchange sign-out that may stop to ask'; File = 'Invoke-SessionSignOut.ps1'; Code = 'Disconnect-ExchangeOnline' }
        @{ Name = 'an Exchange sign-out with another parameter'; File = 'Invoke-SessionSignOut.ps1'; Code = 'Disconnect-ExchangeOnline -Confirm:$false -ConnectionId $id' }
        @{ Name = 'another Disconnect- command in the sign-out file'; File = 'Invoke-SessionSignOut.ps1'; Code = 'Disconnect-AzAccount' }
        @{ Name = 'a command that changes a tenant in the sign-out file'; File = 'Invoke-SessionSignOut.ps1'; Code = 'Remove-MgUser -UserId a' }
    ) {
        $violations = @(Get-ReadOnlyViolation -ScriptText $Code -FileName $File)
        $violations.Count | Should -BeGreaterThan 0
    }
    It 'accepts <Code> in the one file that signs out' -ForEach @(
        @{ Code = 'Disconnect-MgGraph | Out-Null' }
        @{ Code = 'Disconnect-ExchangeOnline -Confirm:$false | Out-Null' }
    ) {
        $violations = @(Get-ReadOnlyViolation -ScriptText $Code -FileName 'Invoke-SessionSignOut.ps1')
        ($violations -join "`n") | Should -BeNullOrEmpty
    }
    It 'signs out in exactly one file, with exactly two commands' {
        $rules = Get-ReadOnlySessionCommandRule
        (@($rules.Keys | Sort-Object) -join ',') | Should -Be 'Disconnect-ExchangeOnline,Disconnect-MgGraph'
        $hits = @(Get-ChildItem -LiteralPath (Get-TestSourceFolder) -Recurse -File -Include '*.ps1', '*.psm1' | Select-String -Pattern '^\s*Disconnect-')
        $hits | Should -HaveCount 2
        @($hits | Where-Object { $_.Path -notmatch 'Invoke-SessionSignOut\.ps1$' }) | Should -HaveCount 0
    }
    It 'accepts the one Graph GET request in its own file' {
        $violations = @(Get-ReadOnlyViolation -ScriptText 'Invoke-MgGraphRequest -Method GET -Uri $Uri' -FileName 'Invoke-GraphGetRequest.ps1')
        ($violations -join "`n") | Should -BeNullOrEmpty
    }
}

Describe 'The scanner holds the window code to its rules' {
    It 'flags <Name>' -ForEach @(
        @{ Name = 'a module being installed'; File = 'UiWindow.ps1'; Code = 'Install-Module Microsoft.Graph.Authentication -Scope CurrentUser' }
        @{ Name = 'a program started outside the one allowed file'; File = 'UiWindow.ps1'; Code = 'Start-Process -FilePath $target' }
        @{ Name = 'a program started with text from a result'; File = 'Open-UiLocalPath.ps1'; Code = 'Start-Process -FilePath $row.Title' }
        @{ Name = 'a program started with arguments'; File = 'Open-UiLocalPath.ps1'; Code = 'Start-Process -FilePath $target -ArgumentList $text' }
        @{ Name = 'a program started as administrator'; File = 'Open-UiLocalPath.ps1'; Code = 'Start-Process -FilePath $target -Verb RunAs' }
        @{ Name = 'a file opened with Invoke-Item'; File = 'Open-UiLocalPath.ps1'; Code = 'Invoke-Item -Path $target' }
        @{ Name = 'compiled source code'; File = 'Show-M365ChecklistReader.ps1'; Code = 'Add-Type -TypeDefinition $code' }
        @{ Name = 'a library loaded from a path'; File = 'Show-M365ChecklistReader.ps1'; Code = 'Add-Type -Path $library' }
        @{ Name = 'a part of Windows that is not on the list'; File = 'Show-M365ChecklistReader.ps1'; Code = 'Add-Type -AssemblyName System.Net.Http' }
        @{ Name = 'a part of Windows loaded outside the allowed files'; File = 'UiWindow.ps1'; Code = 'Add-Type -AssemblyName PresentationFramework' }
        @{ Name = 'another module being loaded'; File = 'UiRun.ps1'; Code = 'Import-Module -Name $other' }
        @{ Name = 'the clipboard cmdlet'; File = 'UiWindow.ps1'; Code = 'Set-Clipboard -Value $text' }
        @{ Name = 'a file written through .NET'; File = 'UiWindow.ps1'; Code = '[System.IO.File]::WriteAllText($p, $t)' }
        @{ Name = 'a file removed'; File = 'UiWindow.ps1'; Code = 'Remove-Item -Path $p' }
        @{ Name = 'a raw web request'; File = 'UiRun.ps1'; Code = 'Invoke-WebRequest -Uri $u' }
        @{ Name = 'a web client'; File = 'UiRun.ps1'; Code = '[System.Net.WebClient]::new()' }
        @{ Name = 'an Exchange cmdlet that changes a mailbox'; File = 'UiRun.ps1'; Code = 'Set-Mailbox -Identity a -ForwardingSmtpAddress b' }
        @{ Name = 'a sign-out'; File = 'UiRun.ps1'; Code = 'Disconnect-MgGraph' }
        @{ Name = 'an Exchange sign-out'; File = 'UiWindow.ps1'; Code = 'Disconnect-ExchangeOnline -Confirm:$false' }
        @{ Name = 'the clipboard being read'; File = 'UiWindow.ps1'; Code = '$text = [System.Windows.Clipboard]::GetText()' }
        @{ Name = 'the clipboard used outside the window file'; File = 'UiRun.ps1'; Code = '[System.Windows.Clipboard]::SetText($Text)' }
        @{ Name = 'a command held in a variable'; File = 'UiWindow.ps1'; Code = '& $command' }
        @{ Name = 'an expression built from text'; File = 'UiWindow.ps1'; Code = 'Invoke-Expression $text' }
        @{ Name = 'a function that is not named Verb-Ui...'; File = 'UiWindow.ps1'; Code = 'function Set-Mailbox { }' }
        @{ Name = 'a Graph request'; File = 'UiRun.ps1'; Code = 'Invoke-MgGraphRequest -Method GET -Uri /v1.0/users' }
    ) {
        $violations = @(Get-ReadOnlyViolation -ScriptText $Code -FileName $File -RuleSet 'Ui')
        $violations.Count | Should -BeGreaterThan 0
    }
    It 'accepts <Name>' -ForEach @(
        @{ Name = 'the one way to open the output'; File = 'Open-UiLocalPath.ps1'; Code = 'Start-Process -FilePath $target' }
        @{ Name = 'the parts of Windows that draw the window'; File = 'Show-M365ChecklistReader.ps1'; Code = 'Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml, System.Windows.Forms' }
        @{ Name = 'this module loaded in the second runspace'; File = 'UiRun.ps1'; Code = 'Import-Module -Name $ManifestPath -ErrorAction Stop' }
        @{ Name = 'this module loaded by the launcher script'; File = 'Start-M365ChecklistReaderApp.ps1'; Code = 'Import-Module -Name $manifest -Force' }
        @{ Name = 'the window file being loaded'; File = 'UiWindow.ps1'; Code = '$window = [System.Windows.Markup.XamlReader]::Parse($markup)' }
        @{ Name = 'a window function'; File = 'UiWindow.ps1'; Code = 'function Show-UiThing { Get-Date }' }
        @{ Name = 'text put on the clipboard'; File = 'UiWindow.ps1'; Code = '[System.Windows.Clipboard]::SetText($Text)' }
    ) {
        $violations = @(Get-ReadOnlyViolation -ScriptText $Code -FileName $File -RuleSet 'Ui')
        ($violations -join "`n") | Should -BeNullOrEmpty
    }
    It 'does not give the additions to the rest of the module' {
        foreach ($code in @('Start-Process -FilePath $target', 'Add-Type -AssemblyName PresentationFramework', 'Import-Module -Name $ManifestPath -ErrorAction Stop', '[System.Windows.Clipboard]::SetText($t)', '[powershell]::Create()')) {
            foreach ($file in @('Open-UiLocalPath.ps1', 'Show-M365ChecklistReader.ps1', 'UiRun.ps1', 'Graph.ps1')) {
                @(Get-ReadOnlyViolation -ScriptText $code -FileName $file).Count | Should -BeGreaterThan 0
            }
        }
    }
    It 'keeps the list of additions short' {
        @((Get-ReadOnlyUiCommandRule).Keys | Sort-Object) -join ',' | Should -Be 'Add-Type,Import-Module,Split-Path,Start-Process,Write-Output'
        @(Get-ReadOnlyUiAllowedType).Count | Should -BeLessThan 25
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
