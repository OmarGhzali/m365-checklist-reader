# Translation tests: the tool is ready for another language. Results hold
# messages, the command line takes a language, no sentence is left in the code,
# and a pseudo-language shows that every word of a report comes from the table.

BeforeAll {
    . (Join-Path -Path $PSScriptRoot -ChildPath 'TestHelpers.ps1')
    Import-Module (Get-TestModuleManifest) -Force

    function Get-TestSourceAst {
        # The parsed form of one source file.
        param([string]$Path)

        $tokens = $null
        $errors = $null
        return [System.Management.Automation.Language.Parser]::ParseFile($Path, [ref]$tokens, [ref]$errors)
    }

    function Get-TestMessageField {
        # The fields of a result that hold words, each with its messages.
        param($Item)

        foreach ($name in @('Title', 'GroupTitle', 'StatusLabel', 'DataSource', 'NextStep', 'Finding', 'ToConfirm', 'Licence')) {
            [pscustomobject]@{ Name = $name; Text = [string]$Item.$name; Message = $Item.Messages.$name }
        }
    }
}

Describe 'A language on the command line' {
    BeforeAll {
        $module = Get-Module -Name M365ChecklistReader
        $fixture = Join-Path -Path (Get-TestRepositoryRoot) -ChildPath 'tests\fixtures\good-tenant.json'
        $codes = @(& $module { Get-LanguageList } | ForEach-Object { [string]$_.Code })
    }
    It 'takes the known languages, and no other, on <_>' -ForEach @('Invoke-M365ChecklistReader', 'Test-M365Checklist', 'ConvertTo-M365ChecklistReport') {
        $parameter = (Get-Command -Name $_).Parameters['Language']
        $parameter | Should -Not -BeNullOrEmpty
        $set = @($parameter.Attributes | Where-Object { $_ -is [System.Management.Automation.ValidateSetAttribute] })[0]
        (@($set.ValidValues) -join ',') | Should -Be ($codes -join ',')
        { & $_ -Language 'xx' -Snapshot 1 -Result 1 -SnapshotPath $fixture -NoFiles } | Should -Throw
    }
    It 'has a file of strings only for a known language' {
        $names = @(Get-ChildItem -LiteralPath (Join-Path -Path (Get-TestSourceFolder) -ChildPath 'Data\Strings') | ForEach-Object { $_.Name })
        $names | Should -Contain 'en.json'
        foreach ($name in $names) { ($codes | ForEach-Object { "$_.json" }) | Should -Contain $name }
    }
    It 'gives English for a language that has no file yet, and says so in the results' {
        $english = Invoke-M365ChecklistReader -SnapshotPath $fixture -NoFiles
        $english.language | Should -BeExactly 'en'
        # A language that the tool knows and that has no file is made for this test
        # only, under a code that is never offered and that no command takes. So
        # the test does not depend on which of the real languages has been written.
        $code = Get-TestNoFileLanguageCode
        $codes | Should -Not -Contain $code
        (Test-Path -LiteralPath (Join-Path -Path (Get-TestSourceFolder) -ChildPath "Data\Strings\$code.json")) | Should -BeFalse
        $snapshot = Get-TestSnapshot -Name 'good-tenant'
        & $module { param($c) $script:LanguageByCode[$c] = [pscustomobject]@{ Code = $c; Tag = $c; Direction = 'rtl' } } $code
        try {
            (& $module { param($c) [string](Get-LanguageInfo -Language $c).Code } $code) | Should -BeExactly $code
            (& $module { param($c) Get-LanguageInUse -Language $c } $code) | Should -BeExactly 'en'
            # What each command does with the language it is given: it asks which
            # language is in use, and works in that one.
            $run = & $module {
                param($c, $s)
                $before = $script:Language
                $script:Language = Get-LanguageInUse -Language $c
                try {
                    $results = @(Test-M365Checklist -Snapshot $s)
                    [pscustomobject]@{
                        Language = [string](Get-ResultDocument -Snapshot $s -Result $results).language
                        Results  = $results
                        Html     = (ConvertTo-M365ChecklistReport -Snapshot $s -Result $results -Format Html)
                    }
                }
                finally { $script:Language = $before }
            } $code $snapshot
            $run.Language | Should -BeExactly 'en'
            (ConvertTo-Json -InputObject $run.Results -Depth 30) | Should -BeExactly (ConvertTo-Json -InputObject $english.results -Depth 30)
            $run.Html | Should -Match '<html lang="en-GB" dir="ltr">'
        }
        finally {
            & $module { param($c) $script:LanguageByCode.Remove($c); $script:StringTableCache.Remove($c) } $code
        }
        foreach ($name in @('Invoke-M365ChecklistReader', 'Test-M365Checklist', 'ConvertTo-M365ChecklistReport')) {
            $text = [System.IO.File]::ReadAllText((Join-Path -Path (Get-TestSourceFolder) -ChildPath "Public\$name.ps1"))
            $text | Should -Match '\$script:Language = Get-LanguageInUse -Language \$Language' -Because $name
        }
    }
    It 'leaves the language of the session as it was, also after a failure' {
        (& $module { $script:Language }) | Should -BeExactly 'en'
        { Invoke-M365ChecklistReader -SnapshotPath (Join-Path -Path $TestDrive -ChildPath 'none.json') -NoFiles -Language ar } | Should -Throw
        $null = Test-M365Checklist -Snapshot (Get-TestSnapshot) -Language fr
        (& $module { $script:Language }) | Should -BeExactly 'en'
    }
}

Describe 'A result holds its messages beside its words' {
    BeforeAll {
        $module = Get-Module -Name M365ChecklistReader
        $english = & $module { Get-StringTable -Language 'en' }
        $sets = @{
            good    = @(Test-M365Checklist -Snapshot (Get-TestSnapshot -Name 'good-tenant'))
            poor    = @(Test-M365Checklist -Snapshot (Get-TestSnapshot -Name 'poor-tenant'))
            partial = @(Test-M365Checklist -Snapshot (Get-TestPartialSnapshot))
            empty   = @(Test-M365Checklist -Snapshot ([pscustomobject]@{ schemaVersion = 1; sections = [pscustomobject]@{} }))
        }
    }
    It 'gives every text field of every result as messages that say the same: <_>' -ForEach @('good', 'poor', 'partial', 'empty') {
        foreach ($item in $sets[$_]) {
            $item.Messages | Should -Not -BeNullOrEmpty
            foreach ($field in @(Get-TestMessageField -Item $item)) {
                $text = & $module { param($m) ConvertTo-MessageText -Message $m } $field.Message
                $text | Should -BeExactly $field.Text -Because "$($item.Id) $($field.Name)"
            }
            ("$($item.Finding) $($item.ToConfirm)").Trim() | Should -BeExactly $item.Detail
            @($item.Messages.Evidence).Count | Should -Be @($item.Evidence).Count
            for ($index = 0; $index -lt @($item.Evidence).Count; $index++) {
                $line = & $module { param($m) ConvertTo-MessageText -Message $m } @($item.Messages.Evidence)[$index]
                $line | Should -BeExactly @($item.Evidence)[$index] -Because "$($item.Id) evidence $index"
            }
        }
    }
    It 'uses only IDs that the table has, and never a bare text in place of a message' {
        foreach ($name in $sets.Keys) {
            foreach ($item in $sets[$name]) {
                $all = @($item.Messages.Finding) + @($item.Messages.ToConfirm) + @($item.Messages.Evidence) + @($item.Messages.Licence)
                foreach ($message in @($all | Where-Object { $null -ne $_ })) {
                    (& $module { param($m) Test-IsMessage -Value $m } $message) | Should -BeTrue
                    # A whole line that is one bare value would be a sentence made in code,
                    # unless the value is an address or a name that runs left to right.
                    if ([string]$message.id -eq 'text.value' -and $null -eq @($message.values)[0].ltr) { [string]$item.Status | Should -BeIn @('NotAvailable', 'Error') -Because "$($item.Id) gives a bare text" }
                    foreach ($id in @(& $module { param($m) Get-MessageId -Message $m } $message)) {
                        $english.ContainsKey($id) | Should -BeTrue -Because $id
                    }
                }
            }
        }
    }
    It 'keeps the messages whole in results.json, and words them the same when they are read back' {
        $snapshot = Get-TestSnapshot -Name 'poor-tenant'
        $document = & $module { param($s, $r) Get-ResultDocument -Snapshot $s -Result $r } $snapshot $sets['poor']
        $depth = & $module { $script:ResultJsonDepth }
        $json = ConvertTo-Json -InputObject $document -Depth $depth
        $json | Should -Not -Match 'System\.(Object|Collections|Management)'
        $json | Should -Not -Match '"@\{'
        foreach ($pattern in (Get-TestTokenPattern)) { $json | Should -Not -Match $pattern }
        $back = ConvertFrom-Json -InputObject $json
        $back.language | Should -BeExactly 'en'
        foreach ($item in $back.results) {
            $item.Status | Should -BeIn @('Pass', 'Fail', 'Warning', 'Manual', 'NotAvailable', 'Error')
            for ($index = 0; $index -lt @($item.Evidence).Count; $index++) {
                $line = & $module { param($m) ConvertTo-MessageText -Message $m } @($item.Messages.Evidence)[$index]
                $line | Should -BeExactly @($item.Evidence)[$index]
            }
            (& $module { param($m) ConvertTo-MessageText -Message $m } $item.Messages.Finding) | Should -BeExactly ([string]$item.Finding)
        }
        $markdown = ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result $back.results -Format Markdown
        $markdown | Should -BeExactly (ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result $sets['poor'] -Format Markdown)
    }
    It 'cleans a value from the tenant in the message as it does in the words' {
        $definition = & $module { (Get-ChecklistData).Checks[0] }
        $token = 'eyJ' + ('a' * 12) + '.' + ('b' * 12) + '.' + ('c' * 6)
        $mark = [string][char]0x202E
        $result = & $module { param($d, $v) ConvertTo-CheckResult -Definition $d -Status 'Manual' -Evidence @(Get-Message -Id 'text.value' -Value $v) -Detail (Get-Message -Id 'text.value' -Value (ConvertTo-LtrValue -Text $v)) } $definition "name $token$mark end"
        $json = ConvertTo-Json -InputObject $result -Depth 30
        $json | Should -Not -Match 'eyJ'
        $json.Contains($mark) | Should -BeFalse
        $json | Should -Not -Match '\\u202[eE]'
        $result.Evidence[0] | Should -BeExactly 'name [removed] end'
    }
    It 'still makes both reports from results that an older version wrote' {
        # An older results.json has no messages and none of the newer fields of
        # an application row.
        $snapshot = Get-TestSnapshot -Name 'poor-tenant'
        $old = ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject $sets['poor'] -Depth 30)
        foreach ($item in $old) {
            $item.PSObject.Properties.Remove('Messages')
            if ($null -ne $item.Data -and $null -ne $item.Data.Applications) {
                foreach ($row in $item.Data.Applications) {
                    $row.PSObject.Properties.Remove('NoteShort')
                    foreach ($group in @($row.DelegatedPermissions)) { if ($null -ne $group) { $group.PSObject.Properties.Remove('ConsentText') } }
                }
            }
        }
        foreach ($format in @('Markdown', 'Html')) {
            $report = ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result $old -Format $format
            $report | Should -BeExactly (ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result $sets['poor'] -Format $format)
        }
    }
}

Describe 'No sentence is made in the code' {
    BeforeAll {
        $module = Get-Module -Name M365ChecklistReader
        $english = & $module { Get-StringTable -Language 'en' }
        $source = Get-TestSourceFolder
    }
    It 'passes as many values to a text as the text has numbered places' {
        # These IDs are given their values as one variable that holds a list. Reviewed by hand.
        $listVariable = @('a1.fail.few', 'a1.fail.fewUsable', 'a1.fail.many', 'a1.warning.others', 'a1.warning.blocked', 'a1.manual.group', 'a1.pass')
        $checked = 0
        foreach ($file in @(Get-ChildItem -LiteralPath $source -Recurse -Filter '*.ps1')) {
            $ast = Get-TestSourceAst -Path $file.FullName
            foreach ($command in @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true))) {
                if (@('Get-Text', 'Get-Message', 'Get-UiText') -notcontains $command.GetCommandName()) { continue }
                $elements = $command.CommandElements
                $id = $null
                $count = 0
                for ($index = 1; $index -lt $elements.Count - 1; $index++) {
                    if ($elements[$index] -isnot [System.Management.Automation.Language.CommandParameterAst]) { continue }
                    $next = $elements[$index + 1]
                    if ($elements[$index].ParameterName -eq 'Id' -and $next -is [System.Management.Automation.Language.StringConstantExpressionAst]) { $id = [string]$next.Value }
                    if ($elements[$index].ParameterName -eq 'Value') {
                        $count = 1
                        if ($next -is [System.Management.Automation.Language.ArrayLiteralAst]) { $count = $next.Elements.Count }
                    }
                }
                if ($null -eq $id -or $listVariable -contains $id) { continue }
                $english.ContainsKey($id) | Should -BeTrue -Because "$id in $($file.Name)"
                $forms = @($english[$id])
                if ($english[$id] -is [hashtable]) { $forms = @($english[$id].Values) }
                $places = 0
                foreach ($form in $forms) {
                    foreach ($match in [regex]::Matches(($form -replace '\{\{|\}\}', ''), '\{(\d+)\}')) { $places = [Math]::Max($places, 1 + [int]$match.Groups[1].Value) }
                }
                $count | Should -Be $places -Because "$id at $($file.Name):$($command.Extent.StartLineNumber)"
                $checked++
            }
        }
        $checked | Should -BeGreaterThan 300
    }
    It 'uses every numbered place of an entry, with none left out in between' {
        foreach ($id in $english.Keys) {
            $forms = @($english[$id])
            if ($english[$id] -is [hashtable]) { $forms = @($english[$id].Values) }
            foreach ($form in $forms) {
                $numbers = @([regex]::Matches(($form -replace '\{\{|\}\}', ''), '\{(\d+)\}') | ForEach-Object { [int]$_.Groups[1].Value } | Sort-Object -Unique)
                ($numbers -join ',') | Should -Be ((0..($numbers.Count - 1) | Where-Object { $numbers.Count -gt 0 }) -join ',') -Because $id
                ($form -replace '\{\{|\}\}|\{\d+\}', '') | Should -Not -Match '[{}]' -Because $id
            }
        }
    }
    It 'has no sentence as a literal in the files that give words to a person' {
        # Values that are data, not words: Microsoft Graph gives them or the
        # checklist file holds them, and the code compares with them.
        $data = @('Mobile Apps and Desktop clients', 'Global Administrator', 'Partly automated')
        $files = @(Get-ChildItem -LiteralPath (Join-Path -Path $source -ChildPath 'Private\Report') -Filter '*.ps1') +
            @(Get-ChildItem -LiteralPath (Join-Path -Path $source -ChildPath 'Private\Evaluate') -Filter '*.ps1') +
            @(Get-Item -LiteralPath (Join-Path -Path $source -ChildPath 'Private\Common.ps1')) +
            @(Get-Item -LiteralPath (Join-Path -Path $source -ChildPath 'Public\Test-M365Checklist.ps1')) +
            @(Get-Item -LiteralPath (Join-Path -Path $source -ChildPath 'Private\Invoke-StepNote.ps1')) +
            @(Get-ChildItem -LiteralPath (Join-Path -Path $source -ChildPath 'Ui') -File | Where-Object { $_.Extension -eq '.ps1' })
        $files.Count | Should -BeGreaterThan 15
        # The same for the window code: names that are the same in every language.
        # The folder of the app, the name of the shell and an example of a path.
        $data += @('M365 Checklist Reader', 'Windows PowerShell', 'C:\Users\you\Documents\M365 Checklist Reader')
        $found = New-Object 'System.Collections.Generic.List[string]'
        foreach ($file in $files) {
            $ast = Get-TestSourceAst -Path $file.FullName
            $nodes = @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.StringConstantExpressionAst] -or $node -is [System.Management.Automation.Language.ExpandableStringExpressionAst] }, $true))
            foreach ($node in $nodes) {
                # What is left of the text without markup and without what the code puts in.
                $value = [string]$node.Value
                $value = [regex]::Replace($value, '<[^>]*>', ' ')
                $value = [regex]::Replace($value, '\$\((?>[^()]+|\((?<open>)|\)(?<-open>))*(?(open)(?!))\)', ' ')
                $value = [regex]::Replace($value, '\$[A-Za-z_][A-Za-z0-9_.:]*', ' ')
                if ($value -notmatch '[A-Za-z]{3,} [a-z]{2,}' -or $data -contains $value) { continue }
                $skip = $false
                $parent = $node.Parent
                while ($null -ne $parent) {
                    # A failure for a developer, a pattern, or the style sheet and its notes.
                    if ($parent -is [System.Management.Automation.Language.ThrowStatementAst]) { $skip = $true }
                    if ($parent -is [System.Management.Automation.Language.BinaryExpressionAst] -and [string]$parent.Operator -match 'match|replace|like|split') { $skip = $true }
                    if ($parent -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and $parent.Expression.Extent.Text -eq '[regex]') { $skip = $true }
                    if ($parent -is [System.Management.Automation.Language.FunctionDefinitionAst] -and @('Get-ReportStyleSheet', 'Get-ReportColourPair', 'Get-UiPalettePair') -contains $parent.Name) { $skip = $true }
                    # In the window code, a note for a developer who asks for verbose output.
                    if ($file.Directory.Name -eq 'Ui' -and $parent -is [System.Management.Automation.Language.CommandAst] -and $parent.GetCommandName() -eq 'Write-Verbose') { $skip = $true }
                    $parent = $parent.Parent
                }
                if (-not $skip) { $found.Add("$($file.Name):$($node.Extent.StartLineNumber): $value") }
            }
        }
        ($found.ToArray() -join "`n") | Should -BeNullOrEmpty
    }
    It 'never tells people to install or update a module without the exact command, or where it stands: <Code>' -ForEach @(
        # What tells people to install or update, and the name of the group that shows the commands.
        @{ Code = 'en'; Pattern = '(?i)(^|[.:,] )(install|update) (?!command)|to (install|update) (it|one|them|the module)\b|up to date|needs are installed'; Below = 'the command below'; Old = @('Update the ExchangeOnlineManagement module.', 'A module is needed. Install it, or pass -SkipExchange.', 'Check that the modules are installed and up to date.') }
        @{ Code = 'fr'; Pattern = '(?i)\binstallez|mettez[^.]{0,12} \u00e0 jour|pour (en |l.)?installer|install\u00e9s et \u00e0 jour|besoin sont install\u00e9s'; Below = 'la commande ci-dessous'; Old = @("Mettez \u00e0 jour le module.", "Le module est n\u00e9cessaire. Installez-le.", "V\u00e9rifiez que les modules sont install\u00e9s et \u00e0 jour.") }
        @{ Code = 'ar'; Pattern = '\u062b\u0628\u0651\u062a\u0648\u0627|\u062b\u0628\u0651\u062a\u0648\u0647|\u062d\u062f\u0651\u062b\u0648|\u0644\u062a\u062b\u0628\u064a\u062a|\u0648\u0645\u062d\u062f\u0651\u062b\u0629|\u0627\u0644\u0623\u062f\u0627\u0629 \u0645\u062b\u0628\u062a\u0629'; Below = '\u0628\u0627\u0644\u0623\u0645\u0631 \u0623\u062f\u0646\u0627\u0647'; Old = @("\u062d\u062f\u0651\u062b\u0648\u0627 \u0627\u0644\u0648\u062d\u062f\u0629.", "\u062b\u0628\u0651\u062a\u0648\u0647\u0627.", "\u0645\u062b\u0628\u062a\u0629 \u0648\u0645\u062d\u062f\u0651\u062b\u0629.") }
    ) {
        # The sentences that take the command itself, and the number of its place.
        # The tests of the collector and of the results read them with the command in them.
        $commandPlace = @{ 'failure.moduleVersion' = 3; 'failure.graphModuleMissing' = 0; 'failure.exchangeModuleMissing' = 0; 'problem.ExchangeTenantUnknown.remedy' = 0 }
        $module = Get-Module -Name M365ChecklistReader
        $table = & $module { param($language) Get-StringTable -Language $language } $Code
        # The pattern finds the words of 0.2.2.
        foreach ($sentence in $Old) { [regex]::Unescape($sentence) | Should -Match $Pattern }
        $group = [regex]::Escape([string]$table['ui.setup.title'])
        $found = New-Object 'System.Collections.Generic.List[string]'
        $wrong = New-Object 'System.Collections.Generic.List[string]'
        foreach ($id in @($table.Keys)) {
            $forms = $(if ($table[$id] -is [hashtable]) { @($table[$id].Values) } else { @($table[$id]) })
            foreach ($form in $forms) {
                if ([string]$form -notmatch $Pattern) { continue }
                $found.Add($id)
                if ($commandPlace.ContainsKey($id)) {
                    if ([string]$form -notmatch "\{$($commandPlace[$id])\}$") { $wrong.Add($id) }
                    continue
                }
                # This one stands in the row of its command and names the version.
                if ($id -eq 'ui.module.conflict' -and [string]$form -match '\{2\}') { continue }
                if ([string]$form -notmatch "README|$group|$Below") { $wrong.Add($id) }
            }
        }
        foreach ($id in @($commandPlace.Keys) + @('failure.modulePair', 'problem.MissingCommand.remedy', 'ui.ready.intro.mail', 'ui.ready.intro.conflict')) { $found.ToArray() | Should -Contain $id }
        ($wrong.ToArray() -join ', ') | Should -BeNullOrEmpty
    }
    It 'no longer has the helpers that made English by hand' {
        $code = (@(Get-ChildItem -LiteralPath $source -Recurse -Filter '*.ps1' | ForEach-Object { Get-Content -LiteralPath $_.FullName -Raw -Encoding UTF8 }) -join "`n")
        $code | Should -Not -Match 'function Get-CountText'
        $code | Should -Not -Match 'function Get-CheckListText'
        $code | Should -Not -Match 'function Get-SectionReasonText'
    }
}

Describe 'The pseudo-language' {
    # Every sentence of the table made longer, in other letters and marked at
    # both ends, put in the place of French for these tests only. What a report
    # then still shows in plain letters did not come from the table.
    BeforeAll {
        $module = Get-Module -Name M365ChecklistReader
        $english = & $module { Get-StringTable -Language 'en' }
        $pseudo = Get-TestPseudoTable -English $english
        $open = [string][char]0x27E6
        $close = [string][char]0x27E7
        # Words that the code passes as values and that are the same in every
        # language: the name of the tool, and the body that publishes the benchmark.
        $fixed = @('Microsoft', 'Checklist', 'Reader', 'CIS')
        & $module { param($t) $script:StringTableCache['fr'] = $t; $script:StringTableCache['ar'] = $t } $pseudo
        $runs = @{}
        foreach ($name in @('good-tenant', 'poor-tenant')) {
            $snapshot = Get-TestSnapshot -Name $name
            $results = @(Test-M365Checklist -Snapshot $snapshot -Language fr)
            $rightToLeft = @(Test-M365Checklist -Snapshot $snapshot -Language ar)
            $runs[$name] = @{
                Snapshot = $snapshot
                Results  = $results
                Markdown = (ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result $results -Format Markdown -Language fr)
                Html     = (ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result $results -Format Html -Language fr)
                Arabic   = $rightToLeft
                ArabicMd = (ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result $rightToLeft -Format Markdown -Language ar)
                ArabicHtml = (ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result $rightToLeft -Format Html -Language ar)
                Allowed  = @(@(Get-TestTenantWord -InputObject $snapshot) + $fixed | Sort-Object -Unique -CaseSensitive)
            }
        }
        & $module { $script:StringTableCache.Remove('fr'); $script:StringTableCache.Remove('ar') }
    }
    AfterAll {
        & (Get-Module -Name M365ChecklistReader) { $script:StringTableCache.Remove('fr'); $script:StringTableCache.Remove('ar') }
    }
    It 'makes every sentence about 40 percent longer and marks both ends' {
        foreach ($id in $english.Keys) {
            if ($english[$id] -is [hashtable]) { continue }
            $text = [string]$pseudo[$id]
            $text.StartsWith($open) | Should -BeTrue
            $text.EndsWith($close) | Should -BeTrue
            $letters = @([regex]::Matches(($english[$id] -replace '\{\d+\}', ''), '[A-Za-z]')).Count
            if ($letters -ge 10) { $text.Length | Should -BeGreaterThan ([int]($english[$id].Length * 1.25)) -Because $id }
            (@([regex]::Matches($text, '\{\d+\}') | ForEach-Object { $_.Value } | Sort-Object) -join '') | Should -Be (@([regex]::Matches($english[$id], '\{\d+\}') | ForEach-Object { $_.Value } | Sort-Object) -join '')
        }
    }
    It 'leaves no plain word in report.md but values from the tenant, for the <_> fixture' -ForEach @('good-tenant', 'poor-tenant') {
        $run = $runs[$_]
        $left = @(Get-TestPlainWord -Text $run.Markdown | Where-Object { $run.Allowed -cnotcontains $_ })
        ($left -join ' ') | Should -BeNullOrEmpty
        $run.Markdown.Contains($open) | Should -BeTrue
    }
    It 'leaves no plain word in report.html but values from the tenant, for the <_> fixture' -ForEach @('good-tenant', 'poor-tenant') {
        $run = $runs[$_]
        $left = @(Get-TestPlainWord -Text $run.Html -Html | Where-Object { $run.Allowed -cnotcontains $_ })
        ($left -join ' ') | Should -BeNullOrEmpty
        $run.Html | Should -Match '<html lang="fr" dir="ltr">'
        # The words that only a screen reader says come from the table as well.
        foreach ($label in [regex]::Matches($run.Html, 'aria-label="([^"]*)"')) { $label.Groups[1].Value.StartsWith($open) | Should -BeTrue }
    }
    It 'keeps every status, ID and number as it is in English' {
        foreach ($name in $runs.Keys) {
            $plain = @(Test-M365Checklist -Snapshot $runs[$name].Snapshot)
            (@($runs[$name].Results | ForEach-Object { "$($_.Id)=$($_.Status)=$($_.ReasonCode)=$($_.Automation)=$($_.CisReference)" }) -join ' ') | Should -BeExactly (@($plain | ForEach-Object { "$($_.Id)=$($_.Status)=$($_.ReasonCode)=$($_.Automation)=$($_.CisReference)" }) -join ' ')
            (ConvertTo-Json -InputObject @($runs[$name].Results | ForEach-Object { $_.Messages }) -Depth 30) | Should -BeExactly (ConvertTo-Json -InputObject @($plain | ForEach-Object { $_.Messages }) -Depth 30)
            foreach ($item in $runs[$name].Results) { $item.Title.StartsWith($open) | Should -BeTrue }
        }
    }
    It 'nests the lines under a count as the English report does' {
        $run = $runs['poor-tenant']
        $englishHtml = ConvertTo-M365ChecklistReport -Snapshot $run.Snapshot -Result @(Test-M365Checklist -Snapshot $run.Snapshot) -Format Html
        @([regex]::Matches($run.Html, '<ul><li>')).Count | Should -Be @([regex]::Matches($englishHtml, '<ul><li>')).Count
        @([regex]::Matches($run.Html, '<li>')).Count | Should -Be @([regex]::Matches($englishHtml, '<li>')).Count
    }
    It 'puts results that were made in English into the words of the language of a report' {
        $run = $runs['poor-tenant']
        $plain = @(Test-M365Checklist -Snapshot $run.Snapshot)
        & $module { param($t) $script:StringTableCache['fr'] = $t } $pseudo
        try {
            $markdown = ConvertTo-M365ChecklistReport -Snapshot $run.Snapshot -Result $plain -Format Markdown -Language fr
        }
        finally {
            & $module { $script:StringTableCache.Remove('fr') }
        }
        $finding = [string]@($run.Results | Where-Object { $_.Id -eq 'A5' })[0].Finding
        $finding.StartsWith($open) | Should -BeTrue
        $markdown.Contains($finding) | Should -BeTrue
        $markdown.Contains([string]@($plain | Where-Object { $_.Id -eq 'A5' })[0].Finding) | Should -BeFalse
    }
    It 'runs a right-to-left report the other way and keeps addresses and names of records left to right' {
        $start = [string][char]0x2066
        $end = [string][char]0x2069
        foreach ($name in $runs.Keys) {
            $run = $runs[$name]
            $run.ArabicHtml | Should -Match '<html lang="ar" dir="rtl">'
            $run.ArabicHtml.Contains($start) | Should -BeFalse
            $run.ArabicHtml.Contains($end) | Should -BeFalse
            $domain = [string]$run.Snapshot.tenant.defaultDomain
            $run.ArabicHtml.Contains("<bdi dir=""ltr"">$domain</bdi>") | Should -BeTrue
            $run.ArabicMd.Contains("$start$domain$end") | Should -BeTrue
            @([regex]::Matches($run.ArabicMd, '[\u2066\u2068]')).Count | Should -Be @([regex]::Matches($run.ArabicMd, $end)).Count
            @([regex]::Matches($run.ArabicHtml, '<bdi( dir="ltr")?>')).Count | Should -Be @([regex]::Matches($run.ArabicHtml, '</bdi>')).Count
            # The same report, left to right, has none of the marks.
            $run.Markdown.Contains($start) | Should -BeFalse
            $run.Html | Should -Not -Match '<bdi'
        }
        # A mark that came from the tenant is taken out. Only the tool's own stay.
        $definition = & $module { (Get-ChecklistData).Checks[0] }
        $result = & $module {
            param($d, $v)
            $before = $script:Language
            $script:Language = 'ar'
            try { ConvertTo-CheckResult -Definition $d -Status 'Manual' -Evidence @(Get-Message -Id 'text.value' -Value $v), @(Get-Message -Id 'text.value' -Value (ConvertTo-LtrValue -Text $v)) }
            finally { $script:Language = $before }
        } $definition "a${start}b${end}c@example.org"
        $result.Evidence[0] | Should -BeExactly 'abc@example.org'
        $result.Evidence[1] | Should -BeExactly "${start}abc@example.org${end}"
    }
    It 'puts the rows of the application table, made in English, into the words of the language of a report' {
        # The rows hold words of the tool: the publisher, who consented, the note
        # and the last sign-in. They go through results.json and back first.
        $run = $runs['poor-tenant']
        $plain = @(Test-M365Checklist -Snapshot $run.Snapshot)
        $back = @((ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject ([pscustomobject]@{ results = $plain }) -Depth 30)).results)
        $old = @((ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject ([pscustomobject]@{ results = $plain }) -Depth 30)).results)
        foreach ($item in $old) {
            if ($null -eq $item.Data) { continue }
            $item.Data.PSObject.Properties.Remove('SummaryMessages')
            foreach ($row in @($item.Data.Applications)) {
                if ($null -eq $row) { continue }
                $row.PSObject.Properties.Remove('Messages')
                foreach ($group in @($row.ApplicationPermissions) + @($row.DelegatedPermissions)) { if ($null -ne $group) { $group.PSObject.Properties.Remove('Messages') } }
            }
        }
        & $module { param($t) $script:StringTableCache['fr'] = $t } $pseudo
        try {
            $markdown = ConvertTo-M365ChecklistReport -Snapshot $run.Snapshot -Result $back -Format Markdown -Language fr
            $html = ConvertTo-M365ChecklistReport -Snapshot $run.Snapshot -Result $back -Format Html -Language fr
            $oldMarkdown = ConvertTo-M365ChecklistReport -Snapshot $run.Snapshot -Result $old -Format Markdown -Language fr
        }
        finally {
            & $module { $script:StringTableCache.Remove('fr') }
        }
        (@(Get-TestPlainWord -Text $markdown | Where-Object { $run.Allowed -cnotcontains $_ }) -join ' ') | Should -BeNullOrEmpty
        (@(Get-TestPlainWord -Text $html -Html | Where-Object { $run.Allowed -cnotcontains $_ }) -join ' ') | Should -BeNullOrEmpty
        foreach ($id in @('app.publisher.other', 'app.consented.admin')) { $markdown.Contains([string]$pseudo[$id]) | Should -BeTrue -Because $id }
        $markdown.Contains('Another organisation') | Should -BeFalse
        # Rows that an older version wrote hold no messages. They keep their words.
        $oldMarkdown.Contains('Another organisation') | Should -BeTrue
        $oldMarkdown.Contains([string]$pseudo['report.apps.heading']) | Should -BeTrue
    }
    It 'gives every text of a row of the application table as a message that says the same' {
        $rows = @(@(Test-M365Checklist -Snapshot $runs['poor-tenant'].Snapshot) | Where-Object { $null -ne $_.Data -and $null -ne $_.Data.Applications } | Select-Object -First 1).Data.Applications
        $rows.Count | Should -BeGreaterThan 3
        $checked = 0
        foreach ($row in $rows) {
            foreach ($name in @('Publisher', 'Note', 'NoteShort', 'LastSignIn', 'SignInText')) {
                if ([string]$row.$name -eq '') { continue }
                (& $module { param($m) ConvertTo-MessageText -Message $m } $row.Messages.$name) | Should -BeExactly ([string]$row.$name) -Because "$($row.Name) $name"
                $checked++
            }
            foreach ($group in @($row.DelegatedPermissions)) {
                foreach ($name in @('Consent', 'ConsentBy', 'ConsentText')) {
                    (& $module { param($m) ConvertTo-MessageText -Message $m } $group.Messages.$name) | Should -BeExactly ([string]$group.$name) -Because "$($row.Name) $name"
                    $checked++
                }
            }
        }
        $checked | Should -BeGreaterThan 20
    }
    It 'keeps a name from the tenant apart from the sentence round it, without forcing its direction' {
        $nameStart = [string][char]0x2068
        $start = [string][char]0x2066
        $end = [string][char]0x2069
        $arabicName = -join @(0x645, 0x628, 0x64A, 0x639, 0x627, 0x62A | ForEach-Object { [char]$_ })
        $table = @{ 'z' = 'Policy "{0}".' }
        & $module { param($t) $script:StringTableCache['en'] = $t } $table
        try {
            [string]::CompareOrdinal((& $module { Get-Text -Id 'z' -Value (ConvertTo-NameValue -Text 'Block (old).') }), 'Policy "Block (old).".') | Should -Be 0
            [string]::CompareOrdinal((& $module { Get-Text -Id 'z' -Value (ConvertTo-NameValue -Text 'Block (old).') -Language 'ar' }), ('Policy "' + $nameStart + 'Block (old).' + $end + '".')) | Should -Be 0
            $inEnglish = & $module { param($n) Get-Text -Id 'z' -Value (ConvertTo-NameValue -Text $n) } "$arabicName (1)"
            [string]::CompareOrdinal($inEnglish, ('Policy "' + $nameStart + "$arabicName (1)" + $end + '".')) | Should -Be 0
            [string]::CompareOrdinal((& $module { param($h) ConvertTo-HtmlIsolate -Html $h } $inEnglish), ('Policy "<bdi>' + "$arabicName (1)" + '</bdi>".')) | Should -Be 0
            [string]::CompareOrdinal((& $module { Get-Text -Id 'z' -Value (ConvertTo-NameValue -Text '') -Language 'ar' }), 'Policy "".') | Should -Be 0
            # A mark inside the name is taken out before the pair is put round it.
            [string]::CompareOrdinal((& $module { param($n) Get-Text -Id 'z' -Value (ConvertTo-NameValue -Text $n) -Language 'ar' } ('a' + [char]0x202E + $start + 'b')), ('Policy "' + $nameStart + 'ab' + $end + '".')) | Should -Be 0
        }
        finally {
            & $module { $script:StringTableCache.Remove('en') }
        }
        # In a right-to-left report the name of a policy is kept apart in both reports.
        $run = $runs['poor-tenant']
        $policy = 'MFA for everyone (testing)'
        (ConvertTo-Json -InputObject $run.Snapshot.sections.conditionalAccess -Depth 12).Contains($policy) | Should -BeTrue
        $run.ArabicMd.Contains($nameStart + $policy + $end) | Should -BeTrue
        $run.ArabicHtml.Contains('<bdi>' + [System.Net.WebUtility]::HtmlEncode($policy) + '</bdi>') | Should -BeTrue
        $run.ArabicHtml.Contains($nameStart) | Should -BeFalse
        @([regex]::Matches($run.ArabicMd, '[\u2066\u2068]')).Count | Should -Be @([regex]::Matches($run.ArabicMd, $end)).Count
        (@([regex]::Matches($run.ArabicHtml, '<bdi( dir="ltr")?>')).Count) | Should -Be @([regex]::Matches($run.ArabicHtml, '</bdi>')).Count
        # The message of the result holds the name as a name, for another language later.
        $messages = ConvertTo-Json -InputObject @($run.Arabic | ForEach-Object { $_.Messages.Evidence }) -Depth 30 -Compress
        $messages.Contains('{"name":' + (ConvertTo-Json -InputObject $policy) + '}') | Should -BeTrue
        # In a left-to-right report only a name with right-to-left letters is kept apart.
        $snapshot = Get-TestSnapshot -Name 'poor-tenant'
        $application = @($snapshot.sections.servicePrincipals.data.items | Where-Object { @($_.applicationPermissions).Count -gt 0 -and -not [string]::IsNullOrWhiteSpace([string]$_.displayName) })[0]
        $application.displayName = "$arabicName (1)"
        $results = @(Test-M365Checklist -Snapshot $snapshot)
        $markdown = ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result $results -Format Markdown
        $html = ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result $results -Format Html
        $markdown.Contains($nameStart + "$arabicName (1)" + $end) | Should -BeTrue
        $html.Contains('<bdi>' + "$arabicName (1)" + '</bdi>') | Should -BeTrue
        @([regex]::Matches($html, '<bdi>')).Count | Should -Be @([regex]::Matches($html, '</bdi>')).Count
        $html | Should -Not -Match '<bdi dir='
        @([regex]::Matches($markdown, $nameStart)).Count | Should -Be @([regex]::Matches($markdown, $end)).Count
    }
    It 'is not in the list of languages' {
        (@(& $module { Get-LanguageList } | ForEach-Object { $_.Code }) -join ',') | Should -Be 'en,fr,ar'
    }
    It 'is not left in the place of French or Arabic after these tests' {
        # A language with a file has its own words again. One with no file yet has none.
        foreach ($code in @('fr', 'ar')) {
            $name = [string](& $module { param($c) (Get-StringTable -Language $c)['language.name'] } $code)
            $name.StartsWith($open) | Should -BeFalse -Because $code
        }
    }
    It 'is not named anywhere in the module' {
        $wanted = @('.ps1', '.psm1', '.psd1', '.json', '.xaml')
        $files = @(Get-ChildItem -LiteralPath (Get-TestSourceFolder) -Recurse -File | Where-Object { $wanted -contains $_.Extension })
        $files.Count | Should -BeGreaterThan 20
        $named = @($files | Where-Object { [System.IO.File]::ReadAllText($_.FullName) -match '(?i)pseudo' } | ForEach-Object { $_.Name })
        # On a build server the names go to the summary of the run as well.
        if ($named.Count -gt 0 -and $env:GITHUB_ACTIONS) { Write-Host "::error::The pseudo-language is named in: $($named -join ', ')" }
        ($named -join ', ') | Should -BeExactly ''
    }
}
