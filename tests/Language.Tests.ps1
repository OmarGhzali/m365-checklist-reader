# Language tests: the English output stays what it was, whatever is done to make
# room for other languages.

BeforeAll {
    . (Join-Path -Path $PSScriptRoot -ChildPath 'TestHelpers.ps1')
    Import-Module (Get-TestModuleManifest) -Force
}

Describe 'The English output is unchanged' {
    # The stored copies were first made at commit 2d99b85. A deliberate change to
    # the English output means making them again, and saying so in the changelog.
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

Describe 'The table of strings' {
    BeforeAll {
        $module = Get-Module -Name M365ChecklistReader
        $source = Get-TestSourceFolder
        $english = & $module { Get-StringTable -Language 'en' }
    }
    It 'reads the English file, which is JSON in plain characters' {
        $english.Count | Should -BeGreaterThan 10
        $english['language.name'] | Should -BeExactly 'English'
        $text = [System.IO.File]::ReadAllText((Join-Path -Path $source -ChildPath 'Data\Strings\en.json'))
        ($text -cmatch '[^\x00-\x7F]') | Should -BeFalse
    }
    It 'reads a file with a byte order mark and letters outside ASCII the same way in both editions' {
        $folder = Join-Path -Path $TestDrive -ChildPath 'strings'
        $null = New-Item -ItemType Directory -Path $folder -Force
        $file = Join-Path -Path $folder -ChildPath 'x.json'
        $word = 'Fran' + [char]0xE7 + 'ais ' + [char]0x0627 + [char]0x0644
        foreach ($mark in @($true, $false)) {
            [System.IO.File]::WriteAllText($file, ('{ "language.name": "' + $word + '" }'), (New-Object System.Text.UTF8Encoding($mark)))
            $table = & $module { param($f) ConvertTo-StringTable -Text ([string](Get-Content -LiteralPath $f -Raw -Encoding UTF8)) -Name 'x.json' } $file
            $table['language.name'] | Should -BeExactly $word
        }
    }
    It 'refuses a file that is not a table of sentences: <Name>' -ForEach @(
        @{ Name = 'not JSON'; Text = 'Write-Output 1' }
        @{ Name = 'a list'; Text = '["a", "b"]' }
        @{ Name = 'a number as a value'; Text = '{ "a": 1 }' }
        @{ Name = 'a plural with no other'; Text = '{ "a": { "one": "x" } }' }
        @{ Name = 'a plural with an unknown form'; Text = '{ "a": { "other": "x", "lots": "y" } }' }
        @{ Name = 'a nested table'; Text = '{ "a": { "other": { "b": "c" } } }' }
    ) {
        { & $module { param($t) ConvertTo-StringTable -Text $t -Name 'x.json' } $Text } | Should -Throw
    }
    It 'never runs what a language file holds' {
        $loader = Get-Content -LiteralPath (Join-Path -Path $source -ChildPath 'Private\Strings.ps1') -Raw -Encoding UTF8
        $loader | Should -Not -Match 'Invoke-Expression|Import-PowerShellDataFile|\[scriptblock\]|ExpandString|\. \$|& \$'
        @([regex]::Matches($loader, 'Get-Content ')).Count | Should -Be 1
        $loader | Should -Match 'Data\\Strings\\\$code\.json'
    }
    It 'falls back to English for a language with no file yet, and fails for an ID that English lacks' {
        # A language that the tool knows and that has no file is made for this test
        # only, under a code that is never offered, so that the test does not
        # depend on which of the real languages has been written.
        $code = Get-TestNoFileLanguageCode
        (Test-Path -LiteralPath (Join-Path -Path $source -ChildPath "Data\Strings\$code.json")) | Should -BeFalse
        & $module { param($c) $script:LanguageByCode[$c] = [pscustomobject]@{ Code = $c; Tag = $c; Direction = 'ltr' } } $code
        try {
            (& $module { param($c) [string](Get-LanguageInfo -Language $c).Code } $code) | Should -BeExactly $code
            (& $module { param($c) (Get-StringTable -Language $c).Count } $code) | Should -Be 0
            (& $module { param($c) Get-Text -Id 'date.month.3' -Language $c } $code) | Should -BeExactly 'March'
        }
        finally {
            & $module { param($c) $script:LanguageByCode.Remove($c); $script:StringTableCache.Remove($c) } $code
        }
        (@(& $module { Get-LanguageList } | ForEach-Object { [string]$_.Code }) -contains $code) | Should -BeFalse
        (& $module { Get-Text -Id 'date.month.3' -Language 'xx' }) | Should -BeExactly 'March'
        { & $module { Get-Text -Id 'no.such.text' } } | Should -Throw
    }
    It 'has every ID that the code asks for by name' {
        $ids = New-Object 'System.Collections.Generic.List[string]'
        foreach ($file in @(Get-ChildItem -LiteralPath $source -Recurse -Filter '*.ps1')) {
            $text = Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8
            foreach ($match in [regex]::Matches($text, "-Id '([a-z][A-Za-z0-9]*(\.[A-Za-z0-9]+)+)'")) { $ids.Add($match.Groups[1].Value) }
        }
        $ids.Count | Should -BeGreaterThan 3
        foreach ($id in $ids) { $english.ContainsKey($id) | Should -BeTrue -Because $id }
    }
    It 'uses every ID of the table, by name or through one of the reviewed families' {
        # A family is a set of IDs that the code builds from a fixed start and a
        # value from a fixed list, such as a status or the number of a month.
        $families = @('language.', 'list.', 'date.month.', 'status.label.', 'status.meaning.', 'summary.part.', 'attention.', 'report.section.', 'problem.reason.', 'notAvailable.', 'group.', 'check.', 'text.join', 'app.note.', 'app.noteShort.', 'b12.policy.', 'a6.method.', 'a6.who.', 'c.status.', 'c13.finding.', 'c14.finding.', 'c15.finding.', 'mail.kind.', 'c17.kind.', 'c18.part.', 'c18.link.', 'step.', 'ui.run.title.', 'ui.run.help.', 'ui.run.cancelNote.', 'ui.step.state.', 'ui.notice.', 'ui.action.', 'ui.module.', 'ui.error.')
        $code = (@(Get-ChildItem -LiteralPath $source -Recurse -Filter '*.ps1' | ForEach-Object { Get-Content -LiteralPath $_.FullName -Raw -Encoding UTF8 }) -join "`n")
        $window = [System.IO.File]::ReadAllText((Join-Path -Path $source -ChildPath 'Ui\MainWindow.xaml'))
        foreach ($id in $english.Keys) {
            $inFamily = (@($families | Where-Object { $id.StartsWith($_) }).Count -gt 0)
            # The window file names a text by its ID, as a resource.
            ($inFamily -or $code.Contains("'$id'") -or $window.Contains("{DynamicResource $id}")) | Should -BeTrue -Because "$id is in the table"
        }
        foreach ($family in $families) { ($code.Contains("'$family") -or $code.Contains("""$family") -or $family -eq 'language.') | Should -BeTrue -Because $family }
    }
    It 'has the entries of each family that is built from a status' {
        foreach ($status in @('Pass', 'Fail', 'Warning', 'Manual', 'NotAvailable', 'Error')) { $english.ContainsKey("status.label.$status") | Should -BeTrue }
        foreach ($status in @('Fail', 'Warning', 'Error', 'NotAvailable', 'Manual', 'ManualStill')) { $english["summary.part.$status"].ContainsKey('other') | Should -BeTrue }
        foreach ($id in @('attention.Fail', 'attention.Fail.with', 'attention.Warning', 'attention.Warning.with', 'attention.Error', 'attention.Manual', 'attention.other')) { $english.ContainsKey($id) | Should -BeTrue }
    }
    It 'has the same numbered places in every plural form of an entry' {
        foreach ($id in $english.Keys) {
            if ($english[$id] -isnot [hashtable]) { continue }
            $places = @($english[$id].Values | ForEach-Object { (@([regex]::Matches($_, '\{(\d+)\}') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique) -join ',') } | Sort-Object -Unique)
            $places | Should -HaveCount 1 -Because $id
        }
    }
    It 'chooses the plural form by the number, and puts values in their places' {
        $table = @{ 'x' = @{ one = '{0} line'; other = '{0} lines' }; 'y' = 'A {1} and a {0}, with {{braces}}.' }
        & $module { param($t) $script:StringTableCache['en'] = $t } $table
        try {
            (& $module { Get-Text -Id 'x' -Value 1 -Count 1 }) | Should -BeExactly '1 line'
            (& $module { Get-Text -Id 'x' -Value 5 -Count 5 }) | Should -BeExactly '5 lines'
            (& $module { Get-Text -Id 'x' -Value 0 -Count 0 -Language 'fr' }) | Should -BeExactly '0 line'
            (& $module { Get-Text -Id 'x' -Value 3 -Count 3 -Language 'ar' }) | Should -BeExactly '3 lines'
            (& $module { Get-Text -Id 'y' -Value 'b', 'a' }) | Should -BeExactly 'A a and a b, with {braces}.'
        }
        finally {
            & $module { $script:StringTableCache.Clear() }
        }
    }
}

Describe 'Plurals, lists, dates and values that keep their direction' {
    BeforeAll { $module = Get-Module -Name M365ChecklistReader }
    It 'gives <Language> <Count> the category <Expected>' -ForEach @(
        @{ Language = 'en'; Count = 0; Expected = 'other' }
        @{ Language = 'en'; Count = 1; Expected = 'one' }
        @{ Language = 'en'; Count = 2; Expected = 'other' }
        @{ Language = 'fr'; Count = 0; Expected = 'one' }
        @{ Language = 'fr'; Count = 1; Expected = 'one' }
        @{ Language = 'fr'; Count = 2; Expected = 'other' }
        @{ Language = 'ar'; Count = 0; Expected = 'zero' }
        @{ Language = 'ar'; Count = 1; Expected = 'one' }
        @{ Language = 'ar'; Count = 2; Expected = 'two' }
        @{ Language = 'ar'; Count = 3; Expected = 'few' }
        @{ Language = 'ar'; Count = 10; Expected = 'few' }
        @{ Language = 'ar'; Count = 11; Expected = 'many' }
        @{ Language = 'ar'; Count = 99; Expected = 'many' }
        @{ Language = 'ar'; Count = 100; Expected = 'other' }
        @{ Language = 'ar'; Count = 102; Expected = 'other' }
        @{ Language = 'ar'; Count = 103; Expected = 'few' }
        @{ Language = 'ar'; Count = 111; Expected = 'many' }
    ) {
        (& $module { param($c, $l) Get-PluralCategory -Count $c -Language $l } $Count $Language) | Should -BeExactly $Expected
    }
    It 'joins a list as English does' {
        (& $module { Get-TextList -Item @() }) | Should -BeExactly ''
        (& $module { Get-TextList -Item 'a' }) | Should -BeExactly 'a'
        (& $module { Get-TextList -Item 'a', 'b' }) | Should -BeExactly 'a and b'
        (& $module { Get-TextList -Item 'a', 'b', 'c' }) | Should -BeExactly 'a, b and c'
        (& $module { Get-TextList -Item 5, 1, 7, 16, 2 }) | Should -BeExactly '5, 1, 7, 16 and 2'
    }
    It 'writes a date in words, as the reports already do' {
        $date = [datetime]::new(2026, 12, 6)
        (& $module { param($d) Get-TextDate -Date $d } $date) | Should -BeExactly '6 December 2026'
        (& $module { param($d) Get-TextDate -Date $d } $date) | Should -BeExactly (& $module { param($d) Get-DateText -Date $d } $date)
    }
    It 'leaves a marked value as it is in a left-to-right language, and isolates it in a right-to-left one' {
        $table = @{ 'z' = 'Mail goes to {0}.' }
        & $module { param($t) $script:StringTableCache['en'] = $t } $table
        try {
            # Compared character by character. -BeExactly does not see a mark of
            # direction, so it would pass with a mark too many or too few.
            [string]::CompareOrdinal([string](& $module { Get-Text -Id 'z' -Value (ConvertTo-LtrValue -Text 'a@example.org') }), 'Mail goes to a@example.org.') | Should -Be 0
            $arabic = [string](& $module { Get-Text -Id 'z' -Value (ConvertTo-LtrValue -Text 'a@example.org') -Language 'ar' })
            [string]::CompareOrdinal($arabic, ('Mail goes to ' + [char]0x2066 + 'a@example.org' + [char]0x2069 + '.')) | Should -Be 0
            [string]::CompareOrdinal([string](& $module { param($h) ConvertTo-HtmlIsolate -Html $h } $arabic), 'Mail goes to <bdi dir="ltr">a@example.org</bdi>.') | Should -Be 0
            [string]::CompareOrdinal([string](& $module { Get-Text -Id 'z' -Value (ConvertTo-LtrValue -Text '') -Language 'ar' }), 'Mail goes to .') | Should -Be 0
        }
        finally {
            & $module { $script:StringTableCache.Clear() }
        }
    }
    It 'knows three languages, their tags and their direction' {
        $list = @(& $module { Get-LanguageList })
        (@($list | ForEach-Object { "$($_.Code)=$($_.Tag)=$($_.Direction)" }) -join ' ') | Should -Be 'en=en-GB=ltr fr=fr=ltr ar=ar=rtl'
    }
}

Describe 'A language file other than English' {
    # A translated file must be a whole one: the same entries, the same numbered
    # places, the plural forms its language needs and the same keys for the keyboard.
    BeforeAll {
        $module = Get-Module -Name M365ChecklistReader
        $english = & $module { Get-StringTable -Language 'en' }
        function Get-TestPlaceSet {
            param([string]$Text)
            $plain = $Text.Replace('{{', '').Replace('}}', '')
            return (@([regex]::Matches($plain, '\{(\d+)') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique) -join ',')
        }
    }
    It 'has every entry of the English file and no other, in <Code>' -ForEach @(
        @{ Code = 'fr' }
        @{ Code = 'ar' }
    ) {
        $table = & $module { param($c) Get-StringTable -Language $c } $Code
        $missing = @($english.Keys | Where-Object { -not $table.ContainsKey($_) })
        $extra = @($table.Keys | Where-Object { -not $english.ContainsKey($_) })
        ($missing -join ', ') | Should -BeExactly ''
        ($extra -join ', ') | Should -BeExactly ''
    }
    It 'keeps the numbered places of every sentence, in <Code>' -ForEach @(
        @{ Code = 'fr' }
        @{ Code = 'ar' }
    ) {
        $table = & $module { param($c) Get-StringTable -Language $c } $Code
        $wrong = New-Object System.Collections.Generic.List[string]
        foreach ($id in $english.Keys) {
            $from = $english[$id]
            $to = $table[$id]
            if ($from -is [hashtable]) {
                if ($to -isnot [hashtable]) { $wrong.Add($id); continue }
                # The form for many things names every place. A form for one or for
                # two things may leave the number out, and may not add a place.
                $all = Get-TestPlaceSet -Text ([string]$from['other'])
                if ((Get-TestPlaceSet -Text ([string]$to['other'])) -ne $all) { $wrong.Add($id); continue }
                $allowed = @($all -split ',')
                foreach ($form in $to.Keys) {
                    $places = @((Get-TestPlaceSet -Text ([string]$to[$form])) -split ',' | Where-Object { $_ -ne '' })
                    if (@($places | Where-Object { $allowed -notcontains $_ }).Count -gt 0) { $wrong.Add("$id.$form") }
                }
            }
            elseif ($to -is [hashtable]) { $wrong.Add($id) }
            elseif ((Get-TestPlaceSet -Text ([string]$to)) -ne (Get-TestPlaceSet -Text ([string]$from))) { $wrong.Add($id) }
        }
        ($wrong -join ', ') | Should -BeExactly ''
    }
    It 'gives every plural the forms that <Code> needs' -ForEach @(
        @{ Code = 'fr'; Forms = @('one', 'other') }
        @{ Code = 'ar'; Forms = @('zero', 'one', 'two', 'few', 'many', 'other') }
    ) {
        $table = & $module { param($c) Get-StringTable -Language $c } $Code
        $wrong = New-Object System.Collections.Generic.List[string]
        foreach ($id in $table.Keys) {
            if ($table[$id] -isnot [hashtable]) { continue }
            foreach ($form in $Forms) {
                if ([string]::IsNullOrWhiteSpace([string]$table[$id][$form])) { $wrong.Add("$id.$form") }
            }
        }
        ($wrong -join ', ') | Should -BeExactly ''
    }
    It 'keeps one key for the keyboard where English has one, in <Code>' -ForEach @(
        @{ Code = 'fr' }
        @{ Code = 'ar' }
    ) {
        $table = & $module { param($c) Get-StringTable -Language $c } $Code
        $wrong = New-Object System.Collections.Generic.List[string]
        foreach ($id in $english.Keys) {
            if (-not $id.StartsWith('ui.', [System.StringComparison]::Ordinal)) { continue }
            if ($english[$id] -is [hashtable] -or $table[$id] -is [hashtable]) { continue }
            $from = @(([string]$english[$id]).ToCharArray() | Where-Object { $_ -eq [char]'_' }).Count
            $to = @(([string]$table[$id]).ToCharArray() | Where-Object { $_ -eq [char]'_' }).Count
            if ($from -ne $to) { $wrong.Add($id) }
        }
        ($wrong -join ', ') | Should -BeExactly ''
    }
}
