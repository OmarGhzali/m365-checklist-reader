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
        $manifest.Version.ToString() | Should -Be '0.2.3'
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

Describe 'Example data uses made-up names only' {
    It 'names no tenant that could be real' {
        # contoso and fabrikam are the made-up names that Microsoft documents. Any other
        # name before .onmicrosoft.com could be the tenant of a real organisation.
        $root = Split-Path -Path $PSScriptRoot -Parent
        $files = @(Get-ChildItem -LiteralPath $root -Recurse -File | Where-Object { $_.FullName -notmatch '[\\/](\.git|output)[\\/]' -and @('.ps1', '.psm1', '.psd1', '.json', '.md', '.xaml', '.cmd', '.yml') -contains $_.Extension })
        $files.Count | Should -BeGreaterThan 40
        foreach ($file in $files) {
            $text = Get-Content -LiteralPath $file.FullName -Raw
            foreach ($match in [regex]::Matches($text, '(?i)([a-z0-9-]+)\.onmicrosoft\.com')) {
                $match.Groups[1].Value | Should -BeIn @('contoso', 'fabrikam') -Because $file.Name
            }
        }
    }
}

Describe 'The local check does not say more than it did' {
    BeforeAll {
        # The two small functions of the script are taken out of it and loaded. The
        # script itself is not run here: it would run these tests again.
        $checkFile = Join-Path -Path (Get-TestRepositoryRoot) -ChildPath 'tools\Invoke-LocalCheck.ps1'
        $checkText = Get-Content -LiteralPath $checkFile -Raw
        $tokens = $null
        $errors = $null
        $checkAst = [System.Management.Automation.Language.Parser]::ParseFile($checkFile, [ref]$tokens, [ref]$errors)
        foreach ($definition in @($checkAst.FindAll({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false))) {
            . ([scriptblock]::Create($definition.Extent.Text))
        }
    }
    It 'says passed only when every part ran' {
        $result = Get-LocalCheckResult -Skipped @()
        $result.Line | Should -BeExactly 'Result: passed.'
        $result.ExitCode | Should -Be 0
    }
    It 'does not say passed when <Count> of the parts was skipped' -ForEach @(
        @{ Count = 1; Skipped = @('PSScriptAnalyzer'); Words = '1 of 3 parts was skipped: PSScriptAnalyzer\.' }
        @{ Count = 2; Skipped = @('PSScriptAnalyzer', 'Pester'); Words = '2 of 3 parts were skipped: PSScriptAnalyzer, Pester\.' }
    ) {
        $result = Get-LocalCheckResult -Skipped $Skipped
        $result.Line | Should -Not -Match 'Result: passed'
        $result.Line | Should -Match '^Result: not complete\.'
        $result.Line | Should -Match $Words
    }
    It 'says failed when a part failed, whatever was skipped' {
        (Get-LocalCheckResult -Failed -Skipped @('Pester')).Line | Should -Match '^Result: failed\. 1 of 3 parts was skipped: Pester\.'
        (Get-LocalCheckResult -Failed -Skipped @('Pester')).ExitCode | Should -Be 1
        (Get-LocalCheckResult -Failed -Skipped @()).Line | Should -BeExactly 'Result: failed.'
    }
    It 'takes Pester <Version> as <Expected>' -ForEach @(
        @{ Version = '5.0.0'; Expected = $true }
        @{ Version = '5.7.1'; Expected = $true }
        @{ Version = '3.4.0'; Expected = $false }
        @{ Version = '4.10.1'; Expected = $false }
        @{ Version = '6.0.0'; Expected = $false }
    ) {
        Test-LocalCheckPesterVersion -Version ([version]$Version) | Should -Be $Expected
    }
    It 'checks the version of the Pester that is loaded, before it runs the tests' {
        $checkText | Should -Match '(?s)Test-LocalCheckPesterVersion -Version \(Get-Module -Name Pester\)\.Version.*Invoke-Pester'
        $checkText | Should -Not -Match "Write-Output 'Result: passed\.'"
    }
}

Describe 'The README says what the launcher does' {
    BeforeAll {
        $readme = (Get-Content -LiteralPath (Join-Path -Path (Get-TestRepositoryRoot) -ChildPath 'README.md') -Raw).Replace("`r`n", "`n")
        $launcher = Get-Content -LiteralPath (Join-Path -Path (Get-TestRepositoryRoot) -ChildPath 'Start-M365ChecklistReader.cmd') -Raw
    }
    It 'names the script policy switch that the launcher passes' {
        $launcher | Should -Match '-ExecutionPolicy Bypass'
        $readme | Should -Match '-ExecutionPolicy Bypass'
        $readme | Should -Match 'for that one run'
        $readme | Should -Match 'It cannot override a policy that your organisation set'
    }
    It 'says once that the tool is not Microsoft''s' {
        @([regex]::Matches($readme, 'not made, endorsed or supported by Microsoft')).Count | Should -Be 1
    }
    It 'says where the output folder may be' {
        $readme | Should -Match 'a folder on another computer'
        $readme | Should -Not -Match 'only to the output folder on your computer'
    }
}

Describe 'The documents link to each other' {
    BeforeAll {
        $root = Get-TestRepositoryRoot
        $files = @('README.md', 'CHANGELOG.md', 'ROADMAP.md') + @(Get-ChildItem -LiteralPath (Join-Path -Path $root -ChildPath 'docs') -Filter '*.md' | ForEach-Object { 'docs/' + $_.Name })
        $anchors = @{}
        $texts = @{}
        foreach ($file in $files) {
            $text = (Get-Content -LiteralPath (Join-Path -Path $root -ChildPath $file) -Raw -Encoding UTF8).Replace("`r`n", "`n")
            $texts[$file] = $text
            # The anchor that GitHub makes of a heading: lower case, no punctuation, hyphens for spaces.
            $anchors[$file] = @([regex]::Matches(($text -replace '(?s)```.*?```', ''), '(?m)^#{1,4} (.+)$') | ForEach-Object {
                    (($_.Groups[1].Value.ToLowerInvariant() -replace '[^a-z0-9 -]', '') -replace ' ', '-')
                })
            # An anchor that the page sets itself, so that a link holds when the heading changes.
            $anchors[$file] += @([regex]::Matches(($text -replace '(?s)```.*?```', ''), '(?m)^(?:- )?<a id="([a-z0-9-]+)"></a>') | ForEach-Object { $_.Groups[1].Value })
        }
    }
    It 'has the product name as the title of the README' {
        $texts['README.md'] | Should -Match '^# Microsoft 365 Checklist Reader\n'
    }
    It 'finds the file and the heading of every link' {
        $checked = 0
        foreach ($file in $files) {
            $folder = ''
            if ($file -like 'docs/*') { $folder = 'docs/' }
            foreach ($match in [regex]::Matches($texts[$file], '\]\((?!https?:)([^)#\s]*)(#([a-z0-9-]+))?\)')) {
                $target = $file
                if ($match.Groups[1].Value -ne '') {
                    $target = ($folder + $match.Groups[1].Value) -replace '^docs/\.\./', ''
                    (Test-Path -LiteralPath (Join-Path -Path $root -ChildPath $target)) | Should -BeTrue -Because "$file links to $target"
                }
                if ($match.Groups[3].Value -ne '' -and $target -like '*.md') {
                    $anchors[$target] | Should -Contain $match.Groups[3].Value -Because "$file links to $target#$($match.Groups[3].Value)"
                }
                $checked++
            }
        }
        $checked | Should -BeGreaterThan 30
    }
    It 'does not promise that a session holds the four permissions only' {
        $texts['docs/read-only.md'] | Should -Match 'the session may hold more than the four, also when the tool opened it\.'
        $texts['docs/threat-model.md'] | Should -Match 'The session may hold more, if more was approved earlier for the same Microsoft application\. If a session is open already, the tool uses it with the scopes that it has, and does not check what kind of session it is\.'
        $texts['docs/threat-model.md'] | Should -Not -Match 'can do no more than those scopes allow'
    }
    It 'says beside the list of users that the list of mailboxes is kept' {
        $line = @($texts['docs/output-and-privacy.md'] -split "`n" | Where-Object { $_ -match '^- .*list of users from Microsoft Entra' })
        $line | Should -HaveCount 1
        $line[0] | Should -Match 'the list of all mailboxes is kept, with names and addresses'
        foreach ($file in $files) { if ($file -ne 'docs/limitations.md' -and $file -ne 'CHANGELOG.md') { $texts[$file] | Should -Not -Match '(?i)the list of all users|no list of all users' -Because $file } }
    }
    It 'gives nothing back in the undo steps that nobody knows' {
        $lines = @(Get-Content -LiteralPath (Join-Path -Path (Get-TestRepositoryRoot) -ChildPath 'docs\limitations.md') -Encoding UTF8)
        # What nobody can explain stands before everything that opens something again.
        ($lines -join "`n") | Should -Match '\n2\. \*\*Something that nobody can explain [^\n]*\n   - \*\*A forwarding:\*\* leave automatic forwarding Off, treat it as a possible break-in and get help the same day\. [^\n]*\n   - \*\*An application or an account:\*\* never give a right back to one that nobody recognises\.[^\n]*\n3\. \*\*Backup and restore '
        $wanted = @($lines | Where-Object { $_ -match '^   - \*\*Forwarding \(check 16\)\.\*\* ' })
        $wanted | Should -HaveCount 1
        $wanted[0] | Should -Match '\*\* If a wanted forwarding stopped, give that mailbox an outbound spam policy of its own with On, and leave the rest Off\. Set the default policy back to what it was only if you know every forwarding and want it:'
        $rights = @($lines | Where-Object { $_ -match '^6\. \*\*A backup or a program stopped' })
        $rights | Should -HaveCount 1
        $rights[0] | Should -Match 'If a backup or a program stopped after you took something away, give that back first, but only if you know what it is and who uses it\.'
        # Copies are lost day by day, so the backup stands before mail and sign-in.
        @($lines | Where-Object { $_ -match '^3\. \*\*Backup and restore ' }) | Should -HaveCount 1
        # The emergency account gets its role back in the first point, before anything is tested.
        $first = @($lines | Where-Object { $_ -match '^1\. \*\*Administrators and the emergency account ' })
        $first | Should -HaveCount 1
        $first[0] | Should -Match 'from your emergency account, give it back now\. If you deleted that account, bring it back first: .* Then test that it can sign in and that it holds the role\.'
        # Microsoft lets nobody switch security defaults on while a policy exists, so whoever
        # has them on may have deleted the policies. That point stands before the one on going back.
        ($lines -join "`n") | Should -Match '\n   - If you deleted your Conditional Access policies [^\n]*leave security defaults on for now\. [^\n]*only 30 days[^\n]*\n   - If you switched your Conditional Access policies off '
        # The other places that bring something back.
        $text = $lines -join "`n"
        $text | Should -Match 'a service that you know stopped, put back that one exception only\. Move the service to a newer sign-in method before you close the gap again\. If nobody can explain the exception, keep the gap closed and \[find out today\]\(#nobody-knows-it\)'
        $text | Should -Match 'Bring back only what you know, .* leave it deleted and \[find out today\]\(#nobody-knows-it\)'
        $text | Should -Match 'Set the default policy back only if you know every forwarding and want it\. If there is one that nobody can explain, leave it Off'
        $page = Get-Content -LiteralPath (Join-Path -Path (Get-TestRepositoryRoot) -ChildPath 'docs\for-the-administrator.md') -Raw -Encoding UTF8
        $page | Should -Match 'a person that you know can no longer sign in, leave the setting on \*\*Yes\*\*, assign that one, .* find out first, and do not assign it until you do'
        $text | Should -Match '<a id="nobody-knows-it"></a>\s+### Nobody knows it: what now\?'
    }
    It 'says in the undo steps, wherever something comes back, that you must know it' {
        $lines = @(Get-Content -LiteralPath (Join-Path -Path (Get-TestRepositoryRoot) -ChildPath 'docs\limitations.md') -Encoding UTF8)
        $from = [array]::IndexOf($lines, '### If you have already followed one of them')
        $to = [array]::IndexOf($lines, '<a id="nobody-knows-it"></a>')
        $from | Should -BeGreaterThan 0
        $to | Should -BeGreaterThan $from
        # These bring back a setting or an account of your own, and nothing that is unknown.
        $exceptions = @('from your emergency account, give it back now', 'Or set the move back to "in progress"', 'the time that copies are kept, set it back today', 'set the record back to the step before', 'whether the earlier state can be brought back')
        $back = @($lines[$from..$to] | Where-Object { $_ -match '\b(give|given|set|put|bring|brought|take|took)\b[^.]*\bback\b' })
        $back.Count | Should -BeGreaterThan 5
        foreach ($line in $back) {
            if (@($exceptions | Where-Object { $line.Contains($_) }).Count -gt 0) { continue }
            $line | Should -Match '\b(know|knows|explain|recognises)\b'
        }
    }
    It 'keeps the heading "<Heading>", because the release pages and the website link to it' -ForEach @(
        @{ Heading = '## Wrong advice and wrong results in versions 0.2.0 to 0.2.2'; Holds = 'Check 13|Check 5|Check 6|Check 24' }
        @{ Heading = '### Do not follow these next steps word for word'; Holds = 'Check 13|Check 5|Check 15|Check 24|Check 6|Check 16|Check 18|Checks 1, 2, 3 and 11|Check 7|Checks 19, 21 and 22' }
        @{ Heading = '### If you have already followed one of them'; Holds = 'checks 5, 6 and 7|check 13|check 24|checks 1 and 10|check 15' }
        @{ Heading = '### A `Pass` that can be wrong'; Holds = 'Check 5|Check 6|Check 10|Check 12|Check 13|Check 14|Check 15|Check 1 |Check 16|Checks 16 and 17|Check 9|Check 11' }
        @{ Heading = '### A token can stay in a saved file'; Holds = 'snapshot\.json' }
    ) {
        $lines = @(Get-Content -LiteralPath (Join-Path -Path (Get-TestRepositoryRoot) -ChildPath 'docs\limitations.md') -Encoding UTF8)
        @($lines | Where-Object { $_ -ceq $Heading }) | Should -HaveCount 1
        # What stands under it, down to the next heading of the same size or larger.
        $level = $Heading.IndexOf(' ')
        $under = @()
        for ($index = [array]::IndexOf($lines, $Heading) + 1; $index -lt $lines.Count -and $lines[$index] -notmatch "^#{1,$level} "; $index++) { $under += $lines[$index] }
        foreach ($name in $Holds.Split('|')) { ($under -join "`n") | Should -Match $name }
        # Each fault says whether this version corrects it.
        foreach ($point in @($under | Where-Object { $_ -match '^- (<a id="[a-z-]+"></a>)?\*\*Check' })) { $point | Should -Match '\*\*In 0\.2\.3:\*\*' }
    }
    It 'does not claim that the report names everything that was not read' {
        # Known gaps says where it does not. The other pages must not say the opposite.
        foreach ($file in $texts.Keys) {
            foreach ($claim in @('The report says what was not read', 'the report says what it could not read', 'and left open are', 'left them open in 0.2.3', 'A step that could not read everything says why', 'complete live read', 'complete read of the live tenant', 'every known limit', 'The full list', 'never sees, asks for or stores your password')) {
                $texts[$file].Contains($claim) | Should -BeFalse -Because "$file must not say: $claim"
            }
        }
    }
    It 'says how to test a sign-in, for every check whose next step asks for that test' {
        $page = $texts['docs/limitations.md']
        $line = [regex]::Match($page, '(?m)^- \*\*Every step that says "test that somebody can sign in" \(checks ([^)]*)\)\.\*\*.*$')
        $line.Success | Should -BeTrue
        $line.Value | Should -Match 'private browser window, and keep the first window open'
        $named = @([regex]::Matches($line.Groups[1].Value, '\d+') | ForEach-Object { [int]$_.Value })
        $strings = ConvertFrom-Json -InputObject (Get-Content -LiteralPath (Join-Path -Path (Get-TestRepositoryRoot) -ChildPath 'src\M365ChecklistReader\Data\Strings\en.json') -Raw -Encoding UTF8)
        $asks = @(foreach ($entry in $strings.PSObject.Properties) {
                if ($entry.Name -match '^check\.[A-D](\d+)\.next\.' -and [string]$entry.Value -match '(?i)\btest(ed)?\b[^.]*\bcan (still )?sign in\b') { [int]([regex]::Match($entry.Name, '\d+').Value) }
            }) | Sort-Object -Unique
        ($named -join ',') | Should -Be ($asks -join ',')
    }
    It 'says first that check 16 gives the steps against a break-in in the wrong order, then that the first page can look calmer, and names no stronger role for the read' {
        $lines = @(Get-Content -LiteralPath (Join-Path -Path (Get-TestRepositoryRoot) -ChildPath 'docs\limitations.md') -Encoding UTF8)
        $gaps = @($lines[([array]::IndexOf($lines, '## Known gaps'))..($lines.Count - 1)] | Where-Object { $_ -match '^- ' })
        $gaps[0] | Should -Match '^- \*\*Check 16, when a forwarding is not wanted: the order is wrong\.\*\*'
        $gaps[0] | Should -Match 'private browser window.*new password.*Sign it out of every session\. Block its sign-in\..*do not block it'
        $gaps[1] | Should -Match '\[find out today\]\(#nobody-knows-it\)'
        $first = $gaps[2]
        $first | Should -Match '^- \*\*The first page can look calmer than the read was\.\*\*'
        $first | Should -Match 'open it in every report\.\*\*.*\[these three commands\]\(#look-at-forwarding\) this week, or today if something already looks wrong'
        $readme = $texts['README.md']
        $readme | Should -Not -Match 'covers everything except the inbox rules'
        $readme | Should -Match '(?s)1\. Changed something because of one\? \[Undo that first\].*\n3\. Then put 0\.2\.3 in a new folder and read the same tenant again, if it belongs to your own business\. Do not read a client''s tenant again for now'
        $readme | Should -Match 'Do not use a stronger role for the read because of that'
        $readme | Should -Match 'Do not give anybody a new role just for this'
        @([regex]::Matches($readme, '\(docs/limitations\.md#look-at-forwarding\)')).Count | Should -Be 2
    }
    It 'names the two results that can leave out what matters most, and leads to three commands that only read' {
        $lines = @(Get-Content -LiteralPath (Join-Path -Path (Get-TestRepositoryRoot) -ChildPath 'docs\limitations.md') -Encoding UTF8)
        $gaps = @($lines[([array]::IndexOf($lines, '## Known gaps'))..($lines.Count - 1)])
        @($gaps | Where-Object { $_ -match '^- \*\*Check 16 \(forwarding\): "inside the business only" can be wrong\.\*\*.*\[the three commands under check 16\]\(#look-at-forwarding\)' }) | Should -HaveCount 1
        @($gaps | Where-Object { $_ -match '^- \*\*Check 8 \(sign-in logs\): rare countries can be missing\.\*\*.*at most 15 countries' }) | Should -HaveCount 1
        $place = @($lines | Where-Object { $_ -match '<a id="look-at-forwarding"></a>' })
        $place | Should -HaveCount 1
        $commands = @([regex]::Matches($place[0], '`([A-Za-z]+-[A-Za-z]+ [^`]*)`') | ForEach-Object { $_.Groups[1].Value })
        $commands | Should -HaveCount 3
        (@($commands | ForEach-Object { $_.Split(' ')[0] }) -join ',') | Should -BeExactly 'Get-InboxRule,Get-Mailbox,Get-TransportRule'
        foreach ($command in $commands) {
            $parts = @($command.Split('|') | ForEach-Object { $_.Trim() })
            $parts | Should -HaveCount 2
            $parts[1] | Should -Match '^Format-List '
            $command | Should -Not -Match '[;&{}$]'
        }
    }
    It 'keeps the old address of the renamed heading on the unsafe next steps' {
        $texts['docs/limitations.md'] | Should -Match '<a id="do-not-follow-four-next-steps-word-for-word"></a>\s+### Do not follow these next steps word for word'
    }
    It 'keeps the long parts out of the README, in files of their own' {
        foreach ($name in @('command-line.md', 'output-and-privacy.md', 'read-only.md', 'limitations.md', 'exchange-sign-in.md', 'development-notes.md')) {
            $files | Should -Contain "docs/$name"
            $texts['README.md'] | Should -Match ([regex]::Escape("docs/$name"))
        }
        @($texts['README.md'] -split "`n").Count | Should -BeLessThan 350
    }
    It 'says what the first read of a tenant needs, and where to report a fault' {
        $readme = $texts['README.md']
        $readme | Should -Match '(?m)^### Step 3\. Before the first read$'
        $readme | Should -Match 'Consent on behalf of your organization'
        $readme | Should -Match 'Later reads work with an account that holds only Global Reader'
        $readme | Should -Match '(?m)^## Getting help and reporting a fault$'
        $readme | Should -Match '/issues>'
        $readme | Should -Match '\*\*What to leave out:\*\*'
        $readme | Should -Not -Match '(?i)please report it'
    }
    It 'has one page for the administrator who approves, which names the application, the permissions, the limit, the removal and the warning' {
        $texts['README.md'] | Should -Match ([regex]::Escape('](docs/for-the-administrator.md)'))
        $page = $texts['docs/for-the-administrator.md']
        $page | Should -Match 'not tried by us'
        $page | Should -Match ([regex]::Escape('"Granting tenant-wide admin consent may revoke permissions that have already been granted tenant-wide for that application."'))
        $page | Should -Match 'Assignment required'
        $page | Should -Match 'Revoke permission'
        $page | Should -Match '\*\*Do not use it for this\.\*\*'
        $page | Should -Not -Match 'approve it again'
        $page | Should -Match 'except a Global Administrator'
        # The page names the four permissions that the code asks for, and no other.
        $data = Get-Content -LiteralPath (Join-Path -Path $root -ChildPath 'src\M365ChecklistReader\Data\GraphScopes.psd1') -Raw
        $scopes = @([regex]::Matches($data, "(?m)^\s*Scope\s*=\s*'([^']+)'") | ForEach-Object { $_.Groups[1].Value })
        $scopes.Count | Should -Be 4
        $named = @([regex]::Matches($page, '`([A-Za-z]+\.(?:Read|ReadWrite)[A-Za-z.]*)`') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique | Sort-Object)
        $named | Should -Be @($scopes | Sort-Object)
    }
    It 'names the version of the module in the README, the check of the download and the threat model' {
        $version = [string](Import-PowerShellDataFile -LiteralPath (Get-TestModuleManifest)).ModuleVersion
        $texts['README.md'] | Should -Match ([regex]::Escape("Status: version $version, "))
        $texts['docs/check-your-download.md'] | Should -Match ([regex]::Escape("m365-checklist-reader-$version.zip"))
        $texts['docs/check-your-download.md'] | Should -Match ([regex]::Escape("verify-tag v$version"))
        $texts['docs/threat-model.md'] | Should -Match ([regex]::Escape("Written for version $version."))
    }
    It 'puts a label on an issue that the repository has: <_>' -ForEach @('fault.md', 'request.md') {
        # The labels of the repository on 23 December 2026. GitHub drops a label that does not exist.
        $known = @('accessibility', 'bug', 'documentation', 'duplicate', 'enhancement', 'good first issue', 'help wanted', 'invalid', 'question', 'wontfix')
        $form = Get-Content -LiteralPath (Join-Path -Path $root -ChildPath ".github\ISSUE_TEMPLATE\$_") -Raw
        $label = [regex]::Match($form, '(?m)^labels: *(.*?)\r?$').Groups[1].Value
        $known | Should -Contain $label
    }
    It 'has a short form for people who tried the app, which keeps tenant details out, and the README links it' {
        # https://docs.github.com/en/communities/using-templates-to-encourage-useful-issues-and-pull-requests/syntax-for-githubs-form-schema
        $form = (Get-Content -LiteralPath (Join-Path -Path $root -ChildPath '.github\ISSUE_TEMPLATE\feedback.yml') -Raw) -replace "`r", ''
        $form | Should -Match '(?m)^name: Tester feedback$'
        # Two minutes: no more than four things to fill in, of which two must be.
        @([regex]::Matches($form, '(?m)^  - type: (input|textarea|dropdown)$')).Count | Should -BeLessOrEqual 4
        @([regex]::Matches($form, '(?m)^      required: true$')).Count | Should -BeLessOrEqual 2
        $form | Should -Match 'two minutes'
        $form | Should -Match 'Copy the Counts'
        # The warning comes before the first field, and a box must be ticked.
        $form | Should -Match '(?s)Issues are public.*names your tenant or a person.*- type: input'
        $form | Should -Match '(?s)- type: checkboxes.*no name, domain, ID, picture or report file.*\n          required: true'
        # A code block takes no attached file.
        $form | Should -Match '(?s)id: counts.*render: text'
        $form | Should -Match 'not a permission'
        $texts['README.md'] | Should -Match ([regex]::Escape('](https://github.com/OmarGhzali/m365-checklist-reader/issues/new?template=feedback.yml)'))
    }
    It 'names the PowerShell Gallery in every command that installs or saves a module' {
        # Without it, a PC with a repository of its own can take the module from there.
        # https://learn.microsoft.com/en-us/powershell/module/powershellget/install-module
        $files = @(Get-ChildItem -LiteralPath $root -Recurse -File -Force -Include '*.md', '*.json', '*.ps1', '*.psm1', '*.psd1', '*.yml', '*.cmd' |
                Where-Object { $_.FullName.Substring($root.Length) -notmatch '^[\\/](tests|\.git)[\\/]' })
        $found = 0
        foreach ($file in $files) {
            foreach ($match in [regex]::Matches((Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8), '(?i)\b(Install|Save|Update)-(Module|PSResource) +[^`"\r\n]+')) {
                $found++
                $match.Value | Should -Match ' -Repository PSGallery( |$)' -Because $file.Name
            }
        }
        $found | Should -BeGreaterThan 7
    }
    It 'says what to do when PowerShell asks about the Gallery, or does not find it, where a command stands' {
        foreach ($name in @('README.md', 'docs/command-line.md', 'docs/exchange-sign-in.md')) {
            $texts[$name] | Should -Match 'PSGallery is untrusted'
            $texts[$name] | Should -Match "cannot find the repository PSGallery.{0,80}``Register-PSRepository -Default``"
        }
    }
    It 'gives the exact versions of the two modules to install, and says how they were tested' {
        # https://github.com/microsoftgraph/msgraph-sdk-powershell/issues/3576
        foreach ($name in @('README.md', 'docs/command-line.md')) {
            $texts[$name] | Should -Match ([regex]::Escape('Install-Module Microsoft.Graph.Authentication -RequiredVersion 2.41.2 -Repository PSGallery -Scope CurrentUser'))
            $texts[$name] | Should -Match ([regex]::Escape('Install-Module ExchangeOnlineManagement -RequiredVersion 3.11.1 -Repository PSGallery -Scope CurrentUser'))
            $texts[$name] | Should -Match 'tested by loading, not by a live sign-in'
            $texts[$name] | Should -Not -Match 'Install-Module [A-Za-z.]+ -Scope'
            # Without -Force the command stops when another version is installed.
            # https://learn.microsoft.com/en-us/powershell/module/powershellget/install-module
            $texts[$name] | Should -Match '(?s)[Ii]f (you have )?another version (is installed )?already.{0,40}`-Force`'
        }
        $texts['README.md'] | Should -Match 'msgraph-sdk-powershell/issues/3576'
        $texts['docs/exchange-sign-in.md'] | Should -Match '(?m)^## If the message says Method not found\r?$'
    }
    It 'shows a check of the download that answers True or False, and says to delete the file of the signer' {
        $text = $texts['docs/check-your-download.md']
        $text | Should -Match "\.Hash -eq '"
        $text | Should -Match 'Remove-Item \.\\nexa-signers'
    }
    It 'names the tools that do more, links each one, and says what this one lacks' {
        $part = [regex]::Match($texts['README.md'], '(?s)\n## Other tools, and when to use them instead\n(.*?)\n## ').Groups[1].Value
        foreach ($address in @('https://github.com/cisagov/ScubaGear', 'https://github.com/Galvnyz/M365-Assess', 'https://maester.dev', 'https://learn.microsoft.com/en-us/defender-xdr/microsoft-secure-score')) {
            $part | Should -Match ([regex]::Escape("]($address"))
        }
        $part | Should -Match 'one live tenant'
        $part | Should -Match 'nobody from outside'
    }
    It 'has one entry in the changelog for each release, with its date, the newest first' {
        $log = $texts['CHANGELOG.md']
        $headings = @([regex]::Matches($log, '(?m)^## (.+)$') | ForEach-Object { $_.Groups[1].Value })
        $headings[0] | Should -Match '^0\.2\.3 \((Not released yet|\d{1,2} [A-Z][a-z]+ 20\d\d)\)$'
        (@($headings | Select-Object -Skip 1) -join '|') | Should -BeExactly '0.2.2 (24 December 2026)|0.2.1 (23 December 2026)|0.2.0 (23 December 2026)'
        # The fault that could lock someone out comes before everything else.
        $log | Should -Match '(?m)^## 0\.2\.1 .*\n\n\*\*If you used 0\.2\.0, read this first\.\*\*'
        $log | Should -Match 'It only reads\.'
        $texts['docs/development-notes.md'] | Should -Match 'After a review of the code before release'
        $texts['docs/development-notes.md'] | Should -Match 'not a review from outside'
    }
    It 'gives the same day for this version in the changelog, the README and the roadmap' {
        $day = [regex]::Match($texts['CHANGELOG.md'], '(?m)^## 0\.2\.3 \((.+)\)').Groups[1].Value
        $day | Should -Not -BeNullOrEmpty
        if ($day -eq 'Not released yet') { $day = 'not released yet' }
        $texts['README.md'] | Should -Match ('(?m)^Status: version 0\.2\.3, ' + [regex]::Escape($day) + '\.')
        $texts['ROADMAP.md'] | Should -Match ('(?m)^- \*\*0\.2\.3\*\*, ' + [regex]::Escape($day) + '\.')
    }
    It 'uses plain characters only' {
        foreach ($file in $files) {
            ($texts[$file] -cmatch '[^\x00-\x7F]') | Should -BeFalse -Because $file
        }
    }
}
