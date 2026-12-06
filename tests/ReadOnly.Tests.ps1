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
        @{ Name = 'an Exchange Get- cmdlet'; File = 'Exchange.ps1'; Code = 'Get-Mailbox -ResultSize Unlimited | ForEach-Object { $_.Name }' }
        @{ Name = 'the DNS lookup'; File = 'Dns.ps1'; Code = 'Resolve-DnsName @parameters' }
        @{ Name = 'a local folder'; File = 'Invoke-M365ChecklistReader.ps1'; Code = 'New-Item -ItemType Directory -Path $OutputPath | Out-Null' }
        @{ Name = 'the empty folder of this run taken away'; File = 'Invoke-M365ChecklistReader.ps1'; Code = '[System.IO.Directory]::Delete($createdFolder)' }
        @{ Name = 'a list'; File = 'Example.ps1'; Code = "`$list = New-Object 'System.Collections.Generic.List[string]'; `$list.Add('a')" }
        @{ Name = 'text work on data already read'; File = 'Example.ps1'; Code = 'if ([string]::IsNullOrWhiteSpace($a)) { $b = [regex]::Replace($a.Trim(), "x", "y") }' }
        @{ Name = 'a field chosen by name'; File = 'Example.ps1'; Code = '$value = [string]$entry.$field' }
    ) {
        $violations = @(Get-ReadOnlyViolation -ScriptText $Code -FileName $File)
        ($violations -join "`n") | Should -BeNullOrEmpty
    }
    It 'flags a way round the lists: <Name>' -ForEach @(
        # Each of these got past an earlier version of the scan.
        @{ Name = 'text run through $ExecutionContext'; Code = '$ExecutionContext.InvokeCommand.InvokeScript($text)' }
        @{ Name = 'a script block made from text'; Code = '$block = $ExecutionContext.InvokeCommand.NewScriptBlock($text)' }
        @{ Name = 'a script block made from text by its type'; Code = '$block = [scriptblock]::Create($text)' }
        @{ Name = 'a script block run by its method'; Code = '$block.Invoke()' }
        @{ Name = 'a method that loads from an address'; Code = '([xml]''<a/>'').Load(''https://example.com/a'')' }
        @{ Name = 'a method that loads from an address, on a variable'; Code = '$document.Load($address)' }
        @{ Name = 'a type reached through text'; Code = '([type]''System.Net.Sockets.TcpClient'')::new()' }
        @{ Name = 'a type reached with -as'; Code = '$t = ''System.Net.Sockets.TcpClient'' -as [type]' }
        @{ Name = 'a type made from a hashtable'; Code = '$client = [System.Net.Mail.SmtpClient]@{ Host = ''a'' }' }
        @{ Name = 'a type as the type of a variable'; Code = '[System.Net.Sockets.TcpClient]$client = $null' }
        @{ Name = 'a type as the type of a parameter'; Code = 'function Get-Thing { param([System.Xml.XmlDocument]$Document) $Document }' }
        @{ Name = 'a member of an allowed type that is not listed'; Code = '$j = [string]::Join(",", $a)' }
        @{ Name = 'output sent to a file'; Code = '$data > $path' }
        @{ Name = 'output sent to a share on another computer'; Code = '$data > \\host\share\x' }
        @{ Name = 'output added to a file'; Code = 'Get-MgContext >> out.txt' }
        @{ Name = 'a file read from a share on another computer'; Code = 'Get-Content -LiteralPath ''\\host\share\x''' }
        @{ Name = 'a file read outside the one allowed file'; Code = 'Get-Content -LiteralPath $Path -Raw -Encoding UTF8' }
        @{ Name = 'the clipboard read by a Get- command'; Code = 'Get-Clipboard' }
        @{ Name = 'a password asked for'; Code = 'Get-Credential' }
        @{ Name = 'a Graph cmdlet that reads, outside the one request helper'; Code = 'Get-MgUser -All' }
        @{ Name = 'a Get- command that is not listed'; Code = 'Get-Process' }
        @{ Name = 'a DNS lookup with its own arguments'; Code = 'Resolve-DnsName -Name example.com -Type TXT' }
        @{ Name = 'a DNS lookup outside its file'; File = 'Graph.ps1'; Code = 'Resolve-DnsName @parameters' }
        @{ Name = 'a web client hidden after the list type'; Code = 'New-Object ''System.Collections.Generic.List[string]'' | Out-Null; New-Object Net.Sockets.TcpClient' }
        @{ Name = 'an object made with arguments after the list type'; Code = 'New-Object ''System.Collections.Generic.List[string]'' -ArgumentList $a' }
        @{ Name = 'an object whose type is named after a comment'; Code = 'New-Object System.Xml.XmlDocument # ''System.Collections.Generic.List[string]''' }
        @{ Name = 'a method whose name is held in a variable'; Code = '$o.$m()' }
        @{ Name = 'a static method whose name is held in a variable'; Code = '[string]::$m($a)' }
        @{ Name = 'a method reached through ForEach-Object'; Code = '$a | ForEach-Object -MemberName Load -ArgumentList $u' }
        @{ Name = 'a method reached through ForEach-Object by position'; Code = '$a | ForEach-Object Delete' }
        @{ Name = 'a folder made on another computer'; Code = 'New-Item -ItemType Directory -Path \\host\share\x' }
        @{ Name = 'a folder made outside the one allowed form'; File = 'Invoke-M365ChecklistReader.ps1'; Code = 'New-Item -ItemType Directory -Path $OutputPath -Force' }
        @{ Name = 'a folder removed with everything in it'; File = 'Invoke-M365ChecklistReader.ps1'; Code = '[System.IO.Directory]::Delete($createdFolder, $true)' }
        @{ Name = 'another folder removed'; File = 'Invoke-M365ChecklistReader.ps1'; Code = '[System.IO.Directory]::Delete($OutputPath)' }
        @{ Name = 'a folder removed in another file'; File = 'Save-TextFile.ps1'; Code = '[System.IO.Directory]::Delete($createdFolder)' }
        @{ Name = 'a file removed through .NET'; File = 'Invoke-M365ChecklistReader.ps1'; Code = '[System.IO.File]::Delete($createdFolder)' }
        @{ Name = 'a folder removed with a command'; File = 'Invoke-M365ChecklistReader.ps1'; Code = 'Remove-Item -LiteralPath $createdFolder' }
        @{ Name = 'a file written to another computer'; File = 'Save-TextFile.ps1'; Code = 'Set-Content -LiteralPath ''\\host\share\x'' -Value $Text -Encoding UTF8' }
        @{ Name = 'a file written in another form'; File = 'Save-TextFile.ps1'; Code = 'Set-Content -LiteralPath $Path -Value $Text -Encoding UTF8 -Stream Zone.Identifier' }
        @{ Name = 'a path on another computer in a string'; Code = '$p = "\\host\share\x"' }
        @{ Name = 'a command replaced through the function drive'; Code = '${function:Get-Mailbox} = { }' }
        @{ Name = 'the environment being read by the module'; Code = '$a = $env:USERPROFILE' }
        @{ Name = 'a class'; Code = 'class Thing { [void] Run() { } }' }
    ) {
        $name = 'Example.ps1'
        if ($File) { $name = $File }
        $violations = @(Get-ReadOnlyViolation -ScriptText $Code -FileName $name)
        $violations.Count | Should -BeGreaterThan 0
    }
    It 'flags a Graph request that is not in the one exact form: <Code>' -ForEach @(
        @{ Code = 'Invoke-MgGraphRequest -Method:POST GET -Uri $Uri -OutputType PSObject -ErrorAction Stop' }
        @{ Code = 'Invoke-MgGraphRequest -Method GET @extra' }
        @{ Code = 'Invoke-MgGraphRequest -Method GET -Uri $Uri -OutputType PSObject -ErrorAction Stop @extra' }
        @{ Code = 'Invoke-MgGraphRequest -Method GET -Uri $Uri -OutputFilePath $p' }
        @{ Code = 'Invoke-MgGraphRequest -Method GET -Uri $Uri -OutputType PSObject -ErrorAction Stop -Body $b' }
        @{ Code = 'Invoke-MgGraphRequest -Method GET -Uri $other -OutputType PSObject -ErrorAction Stop' }
        @{ Code = 'Invoke-MgGraphRequest -Method GET -Uri $Uri' }
        @{ Code = 'Invoke-MgGraphRequest -Uri $Uri -Method GET -OutputType PSObject -ErrorAction Stop -Method POST' }
    ) {
        # In the file that may call Microsoft Graph, so that only the form is at fault.
        $violations = @(Get-ReadOnlyViolation -ScriptText $Code -FileName 'Invoke-GraphGetRequest.ps1')
        $violations.Count | Should -BeGreaterThan 0
    }
    It 'holds the read of mail contacts and groups to its two exact forms, in the one file' {
        $first = 'Get-Recipient -RecipientTypeDetails MailContact, MailUser, GuestMailUser, MailUniversalDistributionGroup, MailUniversalSecurityGroup, MailNonUniversalGroup, DynamicDistributionGroup, RoomList -ResultSize Unlimited -ErrorAction Stop'
        $second = 'Get-Recipient -RecipientTypeDetails GroupMailbox -ResultSize Unlimited -ErrorAction Stop'
        foreach ($code in @($first, $second)) {
            (@(Get-ReadOnlyViolation -ScriptText $code -FileName 'Exchange.ps1') -join "`n") | Should -BeNullOrEmpty
            @(Get-ReadOnlyViolation -ScriptText $code -FileName 'Graph.ps1').Count | Should -BeGreaterThan 0
            @(Get-ReadOnlyViolation -ScriptText $code -FileName 'GroupC.ps1').Count | Should -BeGreaterThan 0
        }
        foreach ($code in @(
                'Get-Recipient -ResultSize Unlimited -ErrorAction Stop'
                'Get-Recipient -Identity $target -ErrorAction Stop'
                'Get-Recipient -RecipientTypeDetails $kinds -ResultSize Unlimited -ErrorAction Stop'
                'Get-Recipient -RecipientTypeDetails UserMailbox -ResultSize Unlimited -ErrorAction Stop'
                'Get-Recipient -RecipientTypeDetails GroupMailbox -ResultSize Unlimited -ErrorAction Stop -Filter $filter'
                'Get-Recipient -RecipientTypeDetails GroupMailbox -ResultSize Unlimited -ErrorAction Stop -IncludeSoftDeletedRecipients'
                'Get-Recipient @parameters'
                'Get-EXORecipient -ResultSize Unlimited'
                'Get-DistributionGroupMember -Identity $group'
                'Set-MailContact -Identity $target -ExternalEmailAddress $address'
            )) {
            @(Get-ReadOnlyViolation -ScriptText $code -FileName 'Exchange.ps1').Count | Should -BeGreaterThan 0
        }
    }
    It 'has no rule for a whole family of command names' {
        $rules = Get-ReadOnlyCommandRule
        foreach ($name in $rules.Keys) { $name | Should -Match '^[A-Za-z]+-[A-Za-z]+$' }
        $rules.ContainsKey('Get-Mailbox') | Should -BeTrue
        @($rules.Keys | Where-Object { $_ -match '^(Set|New|Remove|Update|Add|Enable|Disable|Start|Stop|Send|Invoke)-' } | Sort-Object) -join ',' | Should -Be 'Invoke-MgGraphRequest,New-Item,New-Object,Set-Content'
        foreach ($name in @('Invoke-MgGraphRequest', 'New-Item', 'New-Object', 'Set-Content', 'Resolve-DnsName', 'Connect-MgGraph', 'Connect-ExchangeOnline', 'Get-Content', 'Get-ChildItem', 'Get-Command')) {
            $rules[$name].Pattern | Should -Match '^\^.*\$$'
        }
    }
    It 'lists every command that the source calls, and no other' {
        # A rule for a command that is no longer used would be a door left open.
        $functionNames = @()
        $used = @{}
        $files = @(Get-ChildItem -LiteralPath (Get-TestSourceFolder) -Recurse -File | Where-Object { $_.Extension -eq '.ps1' -or $_.Extension -eq '.psm1' })
        $files += Get-Item -LiteralPath (Join-Path -Path (Get-TestRepositoryRoot) -ChildPath 'tools\Start-M365ChecklistReaderApp.ps1')
        foreach ($file in $files) { $functionNames += @(Get-SourceFunctionName -ScriptText (Get-Content -LiteralPath $file.FullName -Raw)) }
        foreach ($file in $files) {
            $tokens = $null
            $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$tokens, [ref]$errors)
            foreach ($command in @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true))) {
                $name = $command.GetCommandName()
                if ($name -and $functionNames -notcontains $name) { $used[$name] = $true }
            }
        }
        $listed = @((Get-ReadOnlyCommandRule).Keys) + @((Get-ReadOnlyUiCommandRule).Keys) + @((Get-ReadOnlySessionCommandRule).Keys) | Sort-Object -Unique
        (@($listed | Where-Object { -not $used.ContainsKey($_) }) -join ', ') | Should -BeNullOrEmpty
        (@($used.Keys | Where-Object { $listed -notcontains $_ }) -join ', ') | Should -BeNullOrEmpty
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
        $violations = @(Get-ReadOnlyViolation -ScriptText 'return Invoke-MgGraphRequest -Method GET -Uri $Uri -OutputType PSObject -ErrorAction Stop' -FileName 'Invoke-GraphGetRequest.ps1')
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
        # Each of the next ones got past an earlier version of the scan.
        @{ Name = 'text run in a new runspace'; File = 'UiRun.ps1'; Code = '[powershell]::Create().AddScript($t)' }
        @{ Name = 'text run in the second runspace'; File = 'UiRun.ps1'; Code = '$shell.AddScript($t)' }
        @{ Name = 'a command added to the second runspace'; File = 'UiRun.ps1'; Code = '$shell.AddCommand(''Set-Mailbox'')' }
        @{ Name = 'a command added to a new runspace'; File = 'UiRun.ps1'; Code = '[powershell]::Create().AddCommand(''Set-Mailbox'')' }
        @{ Name = 'a runspace made outside its file'; File = 'UiWindow.ps1'; Code = '$shell = [powershell]::Create()' }
        @{ Name = 'a runspace made with arguments'; File = 'UiRun.ps1'; Code = '$shell = [powershell]::Create($state)' }
        @{ Name = 'the fixed worker script added outside its file'; File = 'UiWindow.ps1'; Code = '$shell.AddScript($script:UiWorkerScript.ToString())' }
        @{ Name = 'window markup from another source'; File = 'UiWindow.ps1'; Code = '$window = [System.Windows.Markup.XamlReader]::Parse($other)' }
        @{ Name = 'window markup loaded from a stream'; File = 'UiWindow.ps1'; Code = '$window = [System.Windows.Markup.XamlReader]::Load($stream)' }
        @{ Name = 'window markup parsed outside the window file'; File = 'UiLogic.ps1'; Code = '$window = [System.Windows.Markup.XamlReader]::Parse($markup)' }
        @{ Name = 'an environment variable set through .NET'; File = 'UiLogic.ps1'; Code = '[System.Environment]::SetEnvironmentVariable(''PATH'', $p)' }
        @{ Name = 'an environment variable set'; File = 'UiLogic.ps1'; Code = '$env:PSModulePath = $p' }
        @{ Name = 'the program ended through .NET'; File = 'UiLogic.ps1'; Code = '[System.Environment]::Exit(1)' }
        @{ Name = 'a file read in another form'; File = 'UiLogic.ps1'; Code = 'Get-Content -Path $anything' }
        @{ Name = 'a folder listed in another form'; File = 'UiLogic.ps1'; Code = 'Get-ChildItem -Path $anything -Recurse' }
        @{ Name = 'a module looked for by a name from outside'; File = 'UiLogic.ps1'; Code = 'Get-Module -Name $name' }
        @{ Name = 'a method that is not listed'; File = 'UiWindow.ps1'; Code = '$control.Navigate($address)' }
        @{ Name = 'output sent to a file'; File = 'UiWindow.ps1'; Code = '$text > $path' }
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
        @{ Name = 'the second runspace in its exact form'; File = 'UiRun.ps1'; Code = '$runspace = [runspacefactory]::CreateRunspace(); $runspace.Open(); $shell = [powershell]::Create(); [void]$shell.AddScript($script:UiWorkerScript.ToString()).AddArgument($manifest).AddArgument($Parameter); $handle = $shell.BeginInvoke()' }
        @{ Name = 'the environment being read'; File = 'UiLogic.ps1'; Code = '$a = [string]$env:USERPROFILE; $b = [System.Environment]::GetFolderPath(''MyDocuments'')' }
    ) {
        $violations = @(Get-ReadOnlyViolation -ScriptText $Code -FileName $File -RuleSet 'Ui')
        ($violations -join "`n") | Should -BeNullOrEmpty
    }
    It 'holds the one write of the app outside the output folder to one file and one form: <Name>' -ForEach @(
        @{ Name = 'the file written from another window file'; File = 'UiWindow.ps1'; Code = 'Set-Content -LiteralPath $memoryFile -Value $json -Encoding UTF8 -ErrorAction Stop' }
        @{ Name = 'another file written'; File = 'UiMemory.ps1'; Code = 'Set-Content -LiteralPath $path -Value $json -Encoding UTF8 -ErrorAction Stop' }
        @{ Name = 'a fixed path written'; File = 'UiMemory.ps1'; Code = 'Set-Content -LiteralPath ''C:\Windows\x.json'' -Value $json -Encoding UTF8 -ErrorAction Stop' }
        @{ Name = 'other text written'; File = 'UiMemory.ps1'; Code = 'Set-Content -LiteralPath $memoryFile -Value $snapshot -Encoding UTF8 -ErrorAction Stop' }
        @{ Name = 'a stream of the file written'; File = 'UiMemory.ps1'; Code = 'Set-Content -LiteralPath $memoryFile -Value $json -Encoding UTF8 -ErrorAction Stop -Stream Zone.Identifier' }
        @{ Name = 'the file added to'; File = 'UiMemory.ps1'; Code = 'Add-Content -LiteralPath $memoryFile -Value $json' }
        @{ Name = 'the file written with Out-File'; File = 'UiMemory.ps1'; Code = '$json | Out-File -LiteralPath $memoryFile' }
        @{ Name = 'the file written by redirection'; File = 'UiMemory.ps1'; Code = '$json > $memoryFile' }
        @{ Name = 'the file written through .NET'; File = 'UiMemory.ps1'; Code = '[System.IO.File]::WriteAllText($memoryFile, $json)' }
        @{ Name = 'the file removed'; File = 'UiMemory.ps1'; Code = 'Remove-Item -LiteralPath $memoryFile' }
        @{ Name = 'the folder removed'; File = 'UiMemory.ps1'; Code = '[System.IO.Directory]::Delete($memoryFolder)' }
        @{ Name = 'another folder made'; File = 'UiMemory.ps1'; Code = 'New-Item -ItemType Directory -Path $Folder -ErrorAction Stop' }
        @{ Name = 'a file made with New-Item'; File = 'UiMemory.ps1'; Code = 'New-Item -ItemType File -Path $memoryFolder -ErrorAction Stop' }
        @{ Name = 'the folder made with -Force'; File = 'UiMemory.ps1'; Code = 'New-Item -ItemType Directory -Path $memoryFolder -Force' }
        @{ Name = 'the folder made from another window file'; File = 'UiLogic.ps1'; Code = 'New-Item -ItemType Directory -Path $memoryFolder -ErrorAction Stop' }
        @{ Name = 'the output folder made by the window code'; File = 'UiWindow.ps1'; Code = 'New-Item -ItemType Directory -Path $OutputPath' }
        @{ Name = 'a registry value set'; File = 'UiMemory.ps1'; Code = 'Set-ItemProperty -Path HKCU:\Software\X -Name Tenant -Value $json' }
    ) {
        @(Get-ReadOnlyViolation -ScriptText $Code -FileName $File -RuleSet Ui).Count | Should -BeGreaterThan 0
    }
    It 'accepts the two exact forms in the one file, and not in the rest of the module' {
        foreach ($code in @('Set-Content -LiteralPath $memoryFile -Value $json -Encoding UTF8 -ErrorAction Stop', 'New-Item -ItemType Directory -Path $memoryFolder -ErrorAction Stop | Out-Null')) {
            (@(Get-ReadOnlyViolation -ScriptText $code -FileName 'UiMemory.ps1' -RuleSet Ui) -join "`n") | Should -BeNullOrEmpty
            # A core file named the same gets no such rule.
            @(Get-ReadOnlyViolation -ScriptText $code -FileName 'UiMemory.ps1').Count | Should -BeGreaterThan 0
            @(Get-ReadOnlyViolation -ScriptText $code -FileName 'Graph.ps1').Count | Should -BeGreaterThan 0
        }
    }
    It 'does not give the additions to the rest of the module' {
        foreach ($code in @('Start-Process -FilePath $target', 'Add-Type -AssemblyName PresentationFramework', 'Import-Module -Name $ManifestPath -ErrorAction Stop', '[System.Windows.Clipboard]::SetText($t)', '[powershell]::Create()')) {
            foreach ($file in @('Open-UiLocalPath.ps1', 'Show-M365ChecklistReader.ps1', 'UiRun.ps1', 'Graph.ps1')) {
                @(Get-ReadOnlyViolation -ScriptText $code -FileName $file).Count | Should -BeGreaterThan 0
            }
        }
    }
    It 'keeps the list of additions short' {
        @((Get-ReadOnlyUiCommandRule).Keys | Sort-Object) -join ',' | Should -Be 'Add-Type,Get-ChildItem,Get-Content,Get-Date,Get-Module,Import-Module,New-Item,Set-Content,Split-Path,Start-Process,Write-Output'
        @((Get-ReadOnlyUiStaticRule).Keys).Count | Should -BeLessThan 25
    }
}

Describe 'The Microsoft Graph request helper' {
    BeforeAll {
        function Invoke-MgGraphRequest { param($Method, $Uri, $OutputType) return "sent:$Uri" }
        . (Join-Path -Path $PSScriptRoot -ChildPath '..\src\M365ChecklistReader\Private\Collect\Invoke-GraphGetRequest.ps1')
        . (Join-Path -Path $PSScriptRoot -ChildPath '..\src\M365ChecklistReader\Private\Collect\Connect.ps1')
    }
    BeforeEach {
        $script:GraphHost = 'graph.microsoft.com'
    }
    It 'accepts <Uri>' -TestCases @(
        @{ Uri = '/v1.0/organization' }
        @{ Uri = '/beta/reports/servicePrincipalSignInActivities' }
        @{ Uri = 'https://graph.microsoft.com/v1.0/users?$skiptoken=abc' }
        @{ Uri = 'https://graph.microsoft.com/beta/users?$skiptoken=a..b/../c' }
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
        # A next-page link to the Microsoft Graph of another cloud than the session's.
        @{ Uri = 'https://graph.microsoft.us/beta/users?$skiptoken=abc' }
        @{ Uri = 'https://microsoftgraph.chinacloudapi.cn/v1.0/users' }
        @{ Uri = 'https://GRAPH.MICROSOFT.COM@example.com/v1.0/users' }
        @{ Uri = 'https://graph.microsoft.com:8443/v1.0/users' }
        # A '..' part that leads out of the path that was asked for.
        @{ Uri = '/v1.0/../beta/users' }
        @{ Uri = '/v1.0/users/../../other' }
        @{ Uri = 'https://graph.microsoft.com/v1.0/../other' }
        @{ Uri = 'https://graph.microsoft.com/v1.0/users/..' }
        @{ Uri = '/v1.0/%2e%2e/beta/users' }
        @{ Uri = '/v1.0/.%2E/beta/users' }
        @{ Uri = '/v1.0/..\beta/users' }
    ) {
        param($Uri)
        { Invoke-GraphGetRequest -Uri $Uri } | Should -Throw
    }
    It 'follows a next-page link on the host of the session cloud <Environment>, and on no other' -TestCases @(
        @{ Environment = 'Global'; HostName = 'graph.microsoft.com' }
        @{ Environment = 'USGov'; HostName = 'graph.microsoft.us' }
        @{ Environment = 'USGovDoD'; HostName = 'dod-graph.microsoft.us' }
        @{ Environment = 'China'; HostName = 'microsoftgraph.chinacloudapi.cn' }
        @{ Environment = 'SomethingNew'; HostName = 'graph.microsoft.com' }
        @{ Environment = ''; HostName = 'graph.microsoft.com' }
    ) {
        param($Environment, $HostName)
        Get-GraphHostName -Environment $Environment | Should -Be $HostName
        $script:GraphHost = Get-GraphHostName -Environment $Environment
        Invoke-GraphGetRequest -Uri "https://$HostName/v1.0/users?`$skiptoken=abc" | Should -Be "sent:https://$HostName/v1.0/users?`$skiptoken=abc"
        foreach ($other in @('graph.microsoft.com', 'graph.microsoft.us', 'dod-graph.microsoft.us', 'microsoftgraph.chinacloudapi.cn') | Where-Object { $_ -ne $HostName }) {
            { Invoke-GraphGetRequest -Uri "https://$other/v1.0/users" } | Should -Throw
        }
    }
    It 'sets the host from the session when it signs in' {
        (Get-Content -LiteralPath (Join-Path -Path (Get-TestSourceFolder) -ChildPath 'Private\Collect\Connect.ps1') -Raw) | Should -Match '\$script:GraphHost = Get-GraphHostName -Environment \(\[string\]\$context\.Environment\)'
    }
}

Describe 'The arguments of the two sign-ins' {
    # The scan holds each sign-in to the form "Connect-... @parameters". This test
    # holds what may be put into those parameters, so that a new argument to a
    # sign-in is a visible change.
    BeforeAll {
        $connectText = Get-Content -LiteralPath (Join-Path -Path (Get-TestSourceFolder) -ChildPath 'Private\Collect\Connect.ps1') -Raw
    }
    It 'builds the parameters in two places only, with these names' {
        $literal = @([regex]::Matches($connectText, '(?m)^\s*\$parameters = @\{(.*)\}\s*$') | ForEach-Object { (@([regex]::Matches($_.Groups[1].Value, '([A-Za-z]+) =') | ForEach-Object { $_.Groups[1].Value }) -join ',') })
        ($literal -join '|') | Should -Be 'Scopes,NoWelcome,ContextScope,ErrorAction|ShowBanner,ErrorAction'
        @([regex]::Matches($connectText, '\$parameters\s*=')).Count | Should -Be 2
    }
    It 'adds only the tenant to the first sign-in and only DisableWAM to the second' {
        $added = @([regex]::Matches($connectText, '\$parameters\.([A-Za-z]+)\s*=\s*(\S+)') | ForEach-Object { "$($_.Groups[1].Value)=$($_.Groups[2].Value)" })
        ($added -join '|') | Should -Be 'TenantId=$TenantId|DisableWAM=$true'
        $connectText | Should -Not -Match '\$parameters\[|\$parameters\.Add\(|UserPrincipalName|Credential|AccessToken|Certificate|AppId|Organization'
    }
    It 'asks whether the module has the switch before it passes it' {
        $connectText | Should -Match '(?s)if \(\$OlderSignIn\) \{\s+if \(Test-ExchangeOlderSignIn\) \{\s+\$parameters\.DisableWAM = \$true'
    }
}
