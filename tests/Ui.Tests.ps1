# Tests of the app window. Most of them test the logic in UiLogic.ps1, which needs no
# window. The window file itself is checked as XML, and loaded where WPF is available.
# No tenant is contacted and nobody signs in. No test presses 'Read a tenant'.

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

    function Get-TestXamlText {
        return (Get-Content -LiteralPath (Join-Path -Path (Get-TestUiFolder) -ChildPath 'MainWindow.xaml') -Raw -Encoding UTF8)
    }

    function Get-TestXamlRawDocument {
        # The window file as it is written: each text is a resource named by an ID.
        $document = New-Object System.Xml.XmlDocument
        $document.Load((Join-Path -Path (Get-TestUiFolder) -ChildPath 'MainWindow.xaml'))
        return $document
    }

    function Get-TestXamlDocument {
        # The window file as a person sees it in English: each text that the file
        # names by the ID of its entry is put in from the English table.
        $document = Get-TestXamlRawDocument
        $table = ConvertFrom-Json -InputObject ([System.IO.File]::ReadAllText((Join-Path -Path (Get-TestSourceFolder) -ChildPath 'Data\Strings\en.json')))
        foreach ($element in @($document.SelectNodes('//*'))) {
            foreach ($attribute in @($element.Attributes)) {
                $found = [regex]::Match([string]$attribute.Value, '^\{DynamicResource (ui\.[A-Za-z0-9.]+)\}$')
                if ($found.Success -and $null -ne $table.PSObject.Properties[$found.Groups[1].Value]) {
                    $attribute.Value = [string]$table.($found.Groups[1].Value)
                }
            }
        }
        return $document
    }

    function Get-TestXamlName {
        # The x:Name of an element, or an empty string.
        param($Element)
        return [string]$Element.GetAttribute('Name', 'http://schemas.microsoft.com/winfx/2006/xaml')
    }

    function Get-TestXamlPalette {
        # The colours in the palette block of the window file, by brush name.
        $text = Get-TestXamlText
        $block = [regex]::Match($text, '(?s)<!-- Palette: start -->(.*?)<!-- Palette: end -->')
        $palette = [ordered]@{}
        foreach ($match in [regex]::Matches($block.Groups[1].Value, '<SolidColorBrush x:Key="([^"]+)" Color="([^"]+)"/>')) {
            $palette[$match.Groups[1].Value] = $match.Groups[2].Value
        }
        return $palette
    }

    function Get-TestContrastRatio {
        # The WCAG contrast ratio of two colours written as #RRGGBB. It is worked out
        # here a second time, so that the test does not lean on the code it tests.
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
        # A window can wait for something that never comes. After -TimeoutSeconds the
        # test fails and says so, and the other tests go on.
        param([string]$Script, [object[]]$ArgumentList = @(), [int]$TimeoutSeconds = 300)

        $ended = $true
        $runspace = [runspacefactory]::CreateRunspace()
        $runspace.ApartmentState = 'STA'
        $runspace.ThreadOptions = 'ReuseThread'
        $runspace.Open()
        $shell = [powershell]::Create()
        $shell.Runspace = $runspace
        try {
            [void]$shell.AddScript($Script)
            foreach ($argument in $ArgumentList) { [void]$shell.AddArgument($argument) }
            $run = $shell.BeginInvoke()
            $ended = $run.AsyncWaitHandle.WaitOne($TimeoutSeconds * 1000)
            if (-not $ended) {
                throw "The window did not finish within $TimeoutSeconds seconds. Close other windows of the app and other test runs, then try again."
            }
            $output = @($shell.EndInvoke($run))
            if ($shell.Streams.Error.Count -gt 0) {
                throw "The script wrote an error: $($shell.Streams.Error[0])"
            }
            return $output
        }
        finally {
            # Dispose waits for a script that still runs, so it would wait for ever too.
            if ($ended) {
                $shell.Dispose()
                $runspace.Dispose()
            }
            else { [void]$shell.BeginStop($null, $null) }
        }
    }
}

Describe 'App window: the time limit of these tests' {
    It 'fails, and does not wait for ever, when a script on the thread of a window does not end' {
        $watch = [System.Diagnostics.Stopwatch]::StartNew()
        { Invoke-TestStaScript -Script '[System.Threading.Thread]::Sleep(20000)' -TimeoutSeconds 1 } | Should -Throw '*did not finish within 1 seconds*'
        $watch.Elapsed.TotalSeconds | Should -BeLessThan 15
    }
    It 'still gives the output, and the error, of a script that ends' {
        @(Invoke-TestStaScript -Script 'param($Value) $Value; 2' -ArgumentList 1) | Should -Be @(1, 2)
        { Invoke-TestStaScript -Script 'throw "the reason"' } | Should -Throw '*the reason*'
        { Invoke-TestStaScript -Script 'Write-Error "written"' } | Should -Throw '*The script wrote an error: written*'
    }
}

Describe 'App window: colours' {
    BeforeAll {
        $palette = & $module { Get-UiPalette }
        $xamlPalette = Get-TestXamlPalette
        $xamlText = Get-TestXamlText
        $pairs = @(& $module { Get-UiPalettePair })
    }

    It 'holds the same palette in the window file and in the code' {
        $xamlPalette.Count | Should -BeGreaterThan 20
        (@($xamlPalette.Keys) -join ',') | Should -Be (@($palette.Keys) -join ',')
        foreach ($name in $palette.Keys) {
            $xamlPalette[$name] | Should -BeExactly $palette[$name]
            $palette[$name] | Should -Match '^#[0-9A-F]{6}$'
        }
    }
    It 'uses the colours of the design: the window, its surfaces, the label, the accent and the six status colours' {
        $palette['Brush.Window'] | Should -Be '#F5F5F7'
        $palette['Brush.Content'] | Should -Be '#FFFFFF'
        $palette['Brush.Sidebar'] | Should -Be '#EDEDF0'
        $palette['Brush.Label'] | Should -Be '#1D1D1F'
        $palette['Brush.Secondary'] | Should -Be '#636368'
        $palette['Brush.Separator'] | Should -Be '#E3E3E8'
        $palette['Brush.Accent'] | Should -Be '#A3202F'
        $palette['Brush.AccentDeep'] | Should -Be '#861A26'
        $palette['Brush.Focus'] | Should -Be '#A3202F'
        $palette['Brush.Status.Pass'] | Should -Be '#248F42'
        $palette['Brush.Status.Warning'] | Should -Be '#C26A00'
        $palette['Brush.Status.Fail'] | Should -Be '#E0342B'
        $palette['Brush.Status.Manual'] | Should -Be '#0A72E0'
        $palette['Brush.Status.NotAvailable'] | Should -Be '#7C7C82'
        $palette['Brush.Status.Error'] | Should -Be '#3A3A3C'
    }
    It 'has a darker colour for the words of each status than for its shape' {
        foreach ($status in @('Pass', 'Fail', 'Warning', 'Manual', 'NotAvailable', 'Error')) {
            @($palette.Keys) | Should -Contain "Brush.StatusText.$status"
            $shape = Get-TestContrastRatio -First $palette["Brush.Status.$status"] -Second $palette['Brush.Content']
            $words = Get-TestContrastRatio -First $palette["Brush.StatusText.$status"] -Second $palette['Brush.Content']
            $words | Should -Not -BeLessThan $shape
        }
    }
    It 'shares one palette and one set of shapes with the HTML report' {
        # There is no second list of colours and no second shape of a status.
        (& $module { Get-Command -Name 'Get-ColourPalette', 'Get-StatusGlyphName' -ErrorAction SilentlyContinue }) | Should -BeNullOrEmpty
        (& $module { Get-StatusShapeName -Status 'Pass' }) | Should -Be 'status.pass'
        { & $module { Get-UiShape -Name 'tick' } } | Should -Throw
        $private = Get-Content -LiteralPath (Join-Path -Path (Get-TestSourceFolder) -ChildPath 'Private\Report\ReportHtml.ps1') -Raw -Encoding UTF8
        $private | Should -Match '\$p = Get-UiPalette'
        $private | Should -Match 'Get-UiShape -Name \$Name'
        $private | Should -Not -Match '#[0-9A-Fa-f]{6}\b'
    }
    It 'names no colour outside the palette block' {
        $rest = [regex]::Replace($xamlText, '(?s)<!-- Palette: start -->.*?<!-- Palette: end -->', '')
        @([regex]::Matches($rest, '#[0-9A-Fa-f]{3,8}\b') | ForEach-Object { $_.Value }) | Should -HaveCount 0
        $named = [regex]::Matches($rest, '(?i)\b(Background|Foreground|Fill|Stroke|BorderBrush|Color)="(?!\{|Transparent")[^"]*"')
        (@($named | ForEach-Object { $_.Value }) -join ', ') | Should -BeNullOrEmpty
        foreach ($file in @(Get-ChildItem -LiteralPath (Get-TestUiFolder) -File -Filter '*.ps1' | Where-Object { $_.Name -ne 'UiLogic.ps1' })) {
            (Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8) | Should -Not -Match '#[0-9A-Fa-f]{6}\b'
        }
    }
    It 'reaches every brush by name, so that a theme can replace it' {
        $xamlText | Should -Not -Match '\{StaticResource Brush\.'
        $used = @([regex]::Matches($xamlText, '\{DynamicResource (Brush\.[A-Za-z.]+)\}') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique)
        $used.Count | Should -BeGreaterThan 15
        foreach ($name in $used) {
            @($palette.Keys) | Should -Contain $name
        }
        $xamlText | Should -Not -Match 'SystemColors\.'
    }
    It 'works out contrast with a sound sum' {
        (& $module { Get-UiContrastRatio -Foreground '#000000' -Background '#FFFFFF' }) | Should -Be 21
        (& $module { Get-UiContrastRatio -Foreground '#767676' -Background '#FFFFFF' }) | Should -Be 4.54
        [Math]::Round((Get-TestContrastRatio -First '#767676' -Second '#FFFFFF'), 2) | Should -Be 4.54
    }
    It 'lists the pairs of colours the window puts together' {
        $pairs.Count | Should -BeGreaterThan 40
        foreach ($pair in $pairs) {
            @($palette.Keys) | Should -Contain $pair.Foreground
            @($palette.Keys) | Should -Contain $pair.Background
            $pair.Minimum | Should -BeIn @(3.0, 4.5)
            # The ratio in the list is the one this test works out itself. A colour
            # that is not fully solid is first mixed with what lies behind it.
            $front = $palette[$pair.Foreground]
            if ($pair.Opacity -lt 1) {
                $front = '#' + (-join @(foreach ($at in 1, 3, 5) {
                            $over = [Convert]::ToInt32($palette[$pair.Foreground].Substring($at, 2), 16)
                            $under = [Convert]::ToInt32($palette[$pair.Background].Substring($at, 2), 16)
                            ([int][Math]::Round(($over * $pair.Opacity) + ($under * (1 - $pair.Opacity)))).ToString('X2')
                        }))
            }
            [Math]::Abs($pair.Ratio - (Get-TestContrastRatio -First $front -Second $palette[$pair.Background])) | Should -BeLessThan 0.02
        }
        # The focus ring is not fully solid, and the markup draws it as the list says.
        $ring = & $module { Get-UiFocusRingOpacity }
        $ring | Should -BeLessThan 1
        @($pairs | Where-Object { $_.Foreground -eq 'Brush.Focus' -and $_.Opacity -ne $ring }) | Should -HaveCount 0
        $drawn = @([regex]::Matches($xamlText, '<(?:Rectangle|Border)\b[^>]*Brush\.Focus[^>]*>') | ForEach-Object { $_.Value })
        $drawn.Count | Should -BeGreaterThan 3
        foreach ($one in $drawn) { $one | Should -Match ('Opacity="' + [regex]::Escape(([double]$ring).ToString([cultureinfo]::InvariantCulture)) + '"') }
        @($pairs | Where-Object { $_.Foreground -eq 'Brush.Focus' -and $_.Minimum -eq 3.0 }).Count | Should -BeGreaterThan 2
        # Six shapes of a status on five surfaces: the window, a group, the sidebar, the
        # fill of a row under the pointer and the fill of the chosen row of the sidebar.
        @($pairs | Where-Object { $_.Foreground -like 'Brush.Status.*' }).Count | Should -Be 30
        # The chosen check is filled with the accent. Its second line is not fully solid,
        # and the markup draws it as the list says.
        $note = & $module { Get-UiChosenRowNoteOpacity }
        @($pairs | Where-Object { $_.Foreground -eq 'Brush.OnAccent' -and $_.Background -eq 'Brush.Accent' -and $_.Opacity -eq $note -and $_.Minimum -eq 4.5 }) | Should -HaveCount 1
        $xamlText | Should -Match ('<Setter TargetName="Second" Property="Opacity" Value="' + [regex]::Escape(([double]$note).ToString([cultureinfo]::InvariantCulture)) + '"/>')
        @($pairs | Where-Object { $_.Foreground -eq 'Brush.OnAccent' -and $_.Background -eq 'Brush.Accent' -and $_.Opacity -eq $ring -and $_.Minimum -eq 3.0 }) | Should -HaveCount 1
        $xamlText | Should -Match ('(?s)<Style x:Key="FocusRingOnAccent">.*?Opacity="' + [regex]::Escape(([double]$ring).ToString([cultureinfo]::InvariantCulture)) + '"\s+Stroke="\{DynamicResource Brush\.OnAccent\}"')
    }
    It 'gives every pair enough contrast: 4.5 to 1 for text, 3 to 1 for the focus ring and control borders' {
        $short = @($pairs | Where-Object { $_.Ratio -lt $_.Minimum } | ForEach-Object { "$($_.Foreground) on $($_.Background): $($_.Ratio), needs $($_.Minimum)" })
        ($short -join '; ') | Should -BeNullOrEmpty
    }
    It 'has a colour of Windows for every brush in high-contrast mode' {
        $map = & $module { Get-UiHighContrastMap }
        (@($map.Keys) -join ',') | Should -Be (@($palette.Keys) -join ',')
        foreach ($name in $map.Keys) {
            $map[$name] | Should -BeIn @('Window', 'WindowText', 'Highlight', 'HighlightText', 'HotTrack', 'GrayText')
        }
        # Backgrounds use the window colour and text uses the text colour, so that they can never be the same.
        $map['Brush.Window'] | Should -Be 'Window'
        $map['Brush.Content'] | Should -Be 'Window'
        $map['Brush.Sidebar'] | Should -Be 'Window'
        $map['Brush.Fill'] | Should -Be 'Window'
        $map['Brush.Label'] | Should -Be 'WindowText'
        $map['Brush.Focus'] | Should -Be 'WindowText'
        $map['Brush.Accent'] | Should -Be 'Highlight'
        $map['Brush.OnAccent'] | Should -Be 'HighlightText'
        @($map.Keys | Where-Object { $_ -like 'Brush.Status*' -and $map[$_] -ne 'WindowText' }) | Should -HaveCount 0
    }
    It 'shows <_> as words and a shape, not as colour alone' -ForEach @('Pass', 'Fail', 'Warning', 'Manual', 'NotAvailable', 'Error') {
        $style = & $module { param($status) Get-UiStatusStyle -Status $status } $_
        $style.Label | Should -Not -BeNullOrEmpty
        $style.ShapeName | Should -Not -BeNullOrEmpty
        $style.Shape | Should -Match '^(F0 )?M[0-9.,]+ '
        $style.Brush | Should -Be "Brush.Status.$_"
        $style.Colour | Should -Be $palette["Brush.Status.$_"]
        $style.TextBrush | Should -Be "Brush.StatusText.$_"
        $style.TextColour | Should -Be $palette["Brush.StatusText.$_"]
    }
    It 'uses a different shape and different words for each status' {
        $styles = @(foreach ($status in @('Pass', 'Fail', 'Warning', 'Manual', 'NotAvailable', 'Error')) { & $module { param($status) Get-UiStatusStyle -Status $status } $status })
        @($styles | ForEach-Object { $_.Shape } | Select-Object -Unique) | Should -HaveCount 6
        @($styles | ForEach-Object { $_.ShapeName } | Select-Object -Unique) | Should -HaveCount 6
        @($styles | ForEach-Object { $_.Label } | Select-Object -Unique) | Should -HaveCount 6
    }
    It 'draws the shape of <_> in the window from the same data as Get-UiShape' -ForEach @('Pass', 'Fail', 'Warning', 'Manual', 'NotAvailable', 'Error') {
        $style = & $module { param($status) Get-UiStatusStyle -Status $status } $_
        $style.ShapeName | Should -Match '^status\.'
        $style.Shape | Should -Match '^F0 M[0-9.,]+ '
        $inXaml = [regex]::Match($xamlText, '<Geometry x:Key="Glyph\.' + $_ + '">([^<]+)</Geometry>')
        $inXaml.Success | Should -BeTrue
        $inXaml.Groups[1].Value | Should -BeExactly $style.Shape
        # The markup chooses the shape and its colour by the status.
        $xamlText | Should -Match ('(?s)<DataTrigger Binding="\{Binding Status\}" Value="' + $_ + '">\s*<Setter Property="Data" Value="\{StaticResource Glyph\.' + $_ + '\}"/>\s*<Setter Property="Fill" Value="\{DynamicResource Brush\.Status\.' + $_ + '\}"/>')
    }
    It 'uses a different shape in the window for each status, and the same data for a notice' {
        $glyphs = @(foreach ($status in @('Pass', 'Fail', 'Warning', 'Manual', 'NotAvailable', 'Error')) { (& $module { param($status) Get-UiStatusStyle -Status $status } $status).Shape })
        @($glyphs | Select-Object -Unique) | Should -HaveCount 6
        $between = [regex]::Match($xamlText, '(?s)Glyph: start\..*?<!-- Glyph: end -->').Value
        foreach ($one in [regex]::Matches($between, '<Geometry x:Key="Glyph\.([A-Za-z]+)">([^<]+)</Geometry>')) {
            $name = $one.Groups[1].Value
            $name = 'status.' + $name.Substring(0, 1).ToLowerInvariant() + $name.Substring(1)
            $one.Groups[2].Value | Should -BeExactly (& $module { param($n) Get-UiShape -Name $n } $name)
        }
        @([regex]::Matches($between, '<Geometry ')).Count | Should -Be 7
    }
    It 'refuses a shape it does not know' {
        { & $module { Get-UiShape -Name 'star' } } | Should -Throw
    }
}

Describe 'App window: layout' {
    # The start screen is one column that fits the smallest window, so only the
    # results screen has more than one arrangement: with the sidebar at the side,
    # or, in a window too narrow for three panes, with one line in its place.
    It 'arranges the results in a window of <Width> by <Height> as <Result>' -ForEach @(
        @{ Width = 1000; Height = 680; Result = 'Wide' }
        @{ Width = 820; Height = 600; Result = 'Wide' }
        @{ Width = 819; Height = 600; Result = 'Compact' }
        @{ Width = 640; Height = 900; Result = 'Compact' }
        @{ Width = 740; Height = 700; Result = 'Compact' }
        @{ Width = 640; Height = 420; Result = 'Compact' }
    ) {
        $layout = & $module { param($w) Get-UiLayout -Width $w } $Width
        $layout.Result | Should -Be $Result
    }
    It 'lets the sidebar give way to one line with a pop-up button, in the window file' {
        $elements = @((Get-TestXamlDocument).SelectNodes('//*'))
        $sidebar = @($elements | Where-Object { (Get-TestXamlName -Element $_) -eq 'Sidebar' })[0]
        $sidebar.GetAttribute('Tag') | Should -Be 'Wide'
        # Wide: the first column, the full height. Compact: one row under the toolbar.
        $setters = @($sidebar.SelectNodes('*[local-name()="Border.Style"]/*[local-name()="Style"]/*[local-name()="Setter"]') | ForEach-Object { "$($_.GetAttribute('Property'))=$($_.GetAttribute('Value'))" })
        $setters | Should -Contain 'Grid.Column=0'
        $setters | Should -Contain 'Grid.RowSpan=3'
        $setters | Should -Contain 'Width=208'
        $compact = @($sidebar.SelectNodes('*[local-name()="Border.Style"]/*[local-name()="Style"]/*[local-name()="Style.Triggers"]/*[local-name()="Trigger"]'))
        $compact | Should -HaveCount 1
        $compact[0].GetAttribute('Value') | Should -Be 'Compact'
        $moved = @($compact[0].SelectNodes('*[local-name()="Setter"]') | ForEach-Object { "$($_.GetAttribute('Property'))=$($_.GetAttribute('Value'))" })
        $moved | Should -Contain 'Grid.Column=1'
        $moved | Should -Contain 'Grid.Row=1'
        # What each part of the sidebar does in a narrow window.
        foreach ($pair in @(@('SidebarList', 'Collapsed'), @('TenantBlock', 'Collapsed'), @('FilterBox', 'Visible'), @('HeaderContext', 'Visible'))) {
            $part = @($elements | Where-Object { (Get-TestXamlName -Element $_) -eq $pair[0] })[0]
            $trigger = @($part.SelectNodes('.//*[local-name()="DataTrigger"]') | Where-Object { $_.GetAttribute('Binding') -eq '{Binding Tag, ElementName=Sidebar}' -and $_.GetAttribute('Value') -eq 'Compact' })
            $trigger | Should -HaveCount 1
            @($trigger[0].SelectNodes('*[local-name()="Setter"]') | Where-Object { $_.GetAttribute('Property') -eq 'Visibility' })[0].GetAttribute('Value') | Should -Be $pair[1]
        }
        # The way back stays in both.
        @($elements | Where-Object { (Get-TestXamlName -Element $_) -eq 'StartAgainButton' })[0].SelectNodes('ancestor::*[@*[local-name()="Name"]="Sidebar"]').Count | Should -Be 1
        # The pop-up button and the sidebar have the same name for a screen reader.
        @($elements | Where-Object { (Get-TestXamlName -Element $_) -eq 'FilterBox' })[0].GetAttribute('AutomationProperties.Name') | Should -Be 'Summary, and checks by status'
        @($elements | Where-Object { (Get-TestXamlName -Element $_) -eq 'SidebarList' })[0].GetAttribute('AutomationProperties.Name') | Should -Be 'Summary, and checks by status'
        # The old arrangements, one above the other and the page that scrolls, are gone.
        $text = Get-Content -LiteralPath (Join-Path -Path (Get-TestUiFolder) -ChildPath 'MainWindow.xaml') -Raw -Encoding UTF8
        $text | Should -Not -Match 'Value="(Narrow|Long)"'
    }
}

Describe 'App window: output folder' {
    It 'suggests a dated folder under the given folder' {
        $now = [datetime]::new(2026, 12, 2, 14, 30, 0)
        $path = & $module { param($root, $now) Get-UiDefaultOutputPath -Root $root -Now $now } $TestDrive $now
        $path | Should -Be (Join-Path -Path (Join-Path -Path $TestDrive -ChildPath 'M365 Checklist Reader') -ChildPath '2026-12-02 1430')
    }
    It 'does not create the folder it suggests' {
        $now = [datetime]::new(2026, 1, 5, 9, 5, 0)
        $path = & $module { param($root, $now) Get-UiDefaultOutputPath -Root $root -Now $now } $TestDrive $now
        Test-Path -LiteralPath $path | Should -BeFalse
    }
    It 'adds a number when the folder exists already and holds something' {
        $now = [datetime]::new(2026, 12, 3, 8, 0, 0)
        $first = & $module { param($root, $now) Get-UiDefaultOutputPath -Root $root -Now $now } $TestDrive $now
        New-Item -ItemType Directory -Path $first | Out-Null
        Set-Content -LiteralPath (Join-Path -Path $first -ChildPath 'results.json') -Value '{}'
        $second = & $module { param($root, $now) Get-UiDefaultOutputPath -Root $root -Now $now } $TestDrive $now
        $second | Should -Be "$first (2)"
        New-Item -ItemType Directory -Path $second | Out-Null
        Set-Content -LiteralPath (Join-Path -Path $second -ChildPath 'notes.txt') -Value 'x'
        $third = & $module { param($root, $now) Get-UiDefaultOutputPath -Root $root -Now $now } $TestDrive $now
        $third | Should -Be "$first (3)"
    }
    It 'uses an empty folder again, such as one left by a read that did not finish' {
        $now = [datetime]::new(2026, 12, 4, 8, 0, 0)
        $first = & $module { param($root, $now) Get-UiDefaultOutputPath -Root $root -Now $now } $TestDrive $now
        New-Item -ItemType Directory -Path $first | Out-Null
        $second = & $module { param($root, $now) Get-UiDefaultOutputPath -Root $root -Now $now } $TestDrive $now
        $second | Should -Be $first
    }
    It 'uses the Documents folder of the person' {
        $folder = & $module { Get-UiDocumentFolder }
        $folder | Should -Be ([Environment]::GetFolderPath('MyDocuments'))
    }
    It 'saves in Documents when Documents is not synced' {
        $root = & $module { Get-UiDefaultOutputRoot -DocumentFolder 'C:\Users\a\Documents' -UserProfile 'C:\Users\a' -SyncRoot @('C:\Users\a\OneDrive', '', $null) }
        $root.Root | Should -Be 'C:\Users\a\Documents'
        $root.Redirected | Should -BeFalse
    }
    It 'saves in the profile folder when Documents is inside OneDrive' {
        $root = & $module { Get-UiDefaultOutputRoot -DocumentFolder 'C:\Users\a\OneDrive\Documents' -UserProfile 'C:\Users\a' -SyncRoot @('C:\Users\a\OneDrive') }
        $root.Root | Should -Be 'C:\Users\a'
        $root.Redirected | Should -BeTrue
        $path = & $module { param($root) Get-UiDefaultOutputPath -Root $root -Now ([datetime]::new(2026, 12, 2, 14, 30, 0)) } $root.Root
        $path | Should -Be 'C:\Users\a\M365 Checklist Reader\2026-12-02 1430'
        (& $module { param($path) Test-UiSyncedPath -Path $path -SyncRoot @('C:\Users\a\OneDrive') } $path) | Should -BeFalse
    }
    It 'saves in the profile folder when Documents is inside a business OneDrive' {
        $root = & $module { Get-UiDefaultOutputRoot -DocumentFolder 'D:\Sync\OneDrive - Example Ltd\Documents' -UserProfile 'C:\Users\a' -SyncRoot @($null, 'D:\Sync\OneDrive - Example Ltd', '') }
        $root.Root | Should -Be 'C:\Users\a'
        $root.Redirected | Should -BeTrue
    }
    It 'keeps Documents when there is no profile folder to use instead' {
        $root = & $module { Get-UiDefaultOutputRoot -DocumentFolder 'C:\Users\a\OneDrive\Documents' -UserProfile '' -SyncRoot @('C:\Users\a\OneDrive') }
        $root.Root | Should -Be 'C:\Users\a\OneDrive\Documents'
        $root.Redirected | Should -BeFalse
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
    It 'warns that a folder on another computer is not on this computer: <Path>' -ForEach @(
        @{ Path = '\\server\share\Reports' }
        @{ Path = '  \\server\share  ' }
        @{ Path = '\\server.example.net\share\M365 Checklist Reader\2026-12-02 1430' }
        @{ Path = '\\192.0.2.10\c$\Reports' }
        @{ Path = '\\?\UNC\server\share\Reports' }
    ) {
        $warning = & $module { param($path) Get-UiOutputFolderWarning -Path $path -SyncRoot @('C:\Users\a\OneDrive') } $Path
        $warning | Should -Match '^This folder is on another computer'
        $warning | Should -Match 'Choose another folder if it must stay on this computer\.$'
    }
    It 'keeps the OneDrive warning for a folder inside OneDrive' {
        $warning = & $module { Get-UiOutputFolderWarning -Path 'C:\Users\a\OneDrive\Reports' -SyncRoot @('C:\Users\a\OneDrive') }
        $warning | Should -BeExactly 'This folder is inside OneDrive, so the report would be copied to OneDrive. Choose another folder if it must stay on this computer.'
        # The same words as the window markup holds.
        @((Get-TestXamlDocument).SelectNodes('//*') | Where-Object { $_.GetAttribute('Text') -ceq $warning }).Count | Should -Be 1
    }
    It 'gives no warning for <Path>' -ForEach @(
        @{ Path = 'C:\Users\a\Documents\x' }
        @{ Path = 'D:\Reports' }
        @{ Path = '\\?\C:\Reports' }
        @{ Path = '' }
    ) {
        (& $module { param($path) Get-UiOutputFolderWarning -Path $path -SyncRoot @('C:\Users\a\OneDrive') } $Path) | Should -BeNullOrEmpty
    }
    It 'shows the warning of the chosen folder in the window' {
        $text = Get-Content -LiteralPath (Join-Path -Path (Get-TestUiFolder) -ChildPath 'UiWindow.ps1') -Raw -Encoding UTF8
        $text | Should -Match '\$warning = Get-UiOutputFolderWarning -Path \$path'
        $text | Should -Match '\$control\.SyncText\.Text = \$warning'
        $text | Should -Not -Match '\$synced = \(Test-UiSyncedPath'
    }
}

Describe 'App window: prerequisites' {
    BeforeAll {
        $both = @(
            [pscustomobject]@{ Name = 'Microsoft.Graph.Authentication'; Version = [version]'2.41.2' }
            [pscustomobject]@{ Name = 'Microsoft.Graph.Authentication'; Version = [version]'2.3.0' }
            [pscustomobject]@{ Name = 'ExchangeOnlineManagement'; Version = [version]'3.11.1' }
        )
        $graphOnly = @([pscustomobject]@{ Name = 'Microsoft.Graph.Authentication'; Version = [version]'2.41.2' })
        $exchangeOnly = @([pscustomobject]@{ Name = 'ExchangeOnlineManagement'; Version = [version]'3.11.1' })
        $oldGraph = @(
            [pscustomobject]@{ Name = 'Microsoft.Graph.Authentication'; Version = [version]'1.28.0' }
            [pscustomobject]@{ Name = 'ExchangeOnlineManagement'; Version = [version]'3.11.1' }
        )
    }

    It 'reports both modules as ready when both are installed' {
        $rows = @(& $module { param($list) Get-UiPrerequisite -AvailableModule $list } $both)
        $rows | Should -HaveCount 2
        @($rows | Where-Object { $_.Ready }) | Should -HaveCount 2
        $rows[0].Name | Should -Be 'Microsoft.Graph.Authentication'
        $rows[0].Version | Should -Be '2.41.2'
        $rows[0].StatusText | Should -Match '^Found, version 2\.41\.2\.'
        $rows[1].Name | Should -Be 'ExchangeOnlineManagement'
    }
    It 'reports both modules as missing when none is installed' {
        $rows = @(& $module { Get-UiPrerequisite -AvailableModule @() })
        $rows | Should -HaveCount 2
        @($rows | Where-Object { $_.Ready -or $_.Found }) | Should -HaveCount 0
        $rows[0].StatusText | Should -Match '^Not found\.'
    }
    It 'shows the exact install command for <Name>' -ForEach @(
        @{ Name = 'Microsoft.Graph.Authentication'; Version = '2.41.2' }
        @{ Name = 'ExchangeOnlineManagement'; Version = '3.11.1' }
    ) {
        $rows = @(& $module { Get-UiPrerequisite -AvailableModule @() })
        $row = @($rows | Where-Object { $_.Name -eq $Name })[0]
        $row.InstallCommand | Should -BeExactly "Install-Module $Name -RequiredVersion $Version -Repository PSGallery -Scope CurrentUser"
        # The documents and the app give the same command.
        foreach ($file in @('README.md', 'docs\command-line.md')) {
            Get-Content -LiteralPath (Join-Path -Path (Get-TestRepositoryRoot) -ChildPath $file) -Raw | Should -Match ([regex]::Escape($row.InstallCommand))
        }
    }
    It 'names two versions that do not work together, before a read, and offers a way on: <Case>' -ForEach @(
        @{ Case = 'the newest Graph'; Graph = '2.42.0'; Exchange = '3.11.1'; Missing = 'Graph'; Command = 'Install-Module Microsoft.Graph.Authentication -RequiredVersion 2.41.2 -Repository PSGallery -Scope CurrentUser -Force' }
        @{ Case = 'an older Exchange'; Graph = '2.41.2'; Exchange = '3.9.2'; Missing = 'Exchange'; Command = 'Install-Module ExchangeOnlineManagement -RequiredVersion 3.11.1 -Repository PSGallery -Scope CurrentUser -Force' }
    ) {
        $list = @([pscustomobject]@{ Name = 'Microsoft.Graph.Authentication'; Version = [version]$Graph }, [pscustomobject]@{ Name = 'ExchangeOnlineManagement'; Version = [version]$Exchange })
        $rows = @(& $module { param($list) Get-UiPrerequisite -AvailableModule $list -Edition Desktop } $list)
        $row = @($rows | Where-Object { $_.Key -eq $Missing })[0]
        $row.InstallCommand | Should -BeExactly $Command
        $row.StatusText | Should -Match 'does not work with'
        $row.StatusText | Should -Match 'beside it'
        $ready = & $module { param($rows) Get-UiReadyState -Prerequisite $rows } $rows
        $ready.State | Should -Be 'SetupNeeded'
        (@($ready.Missing) -join ',') | Should -Be $Missing
        $ready.OfferSkip | Should -BeTrue
        $ready.Intro | Should -Match 'Nothing is removed'
        $message = & $module { param($rows) Get-UiMissingModuleMessage -Missing @(Get-UiMissingPrerequisite -Prerequisite $rows) } $rows
        # A version that is too old as well is only that: too old.
        $message.Title | Should -Match $(if ($Missing -eq 'Exchange') { 'needed first' } else { 'do not work together' })
        if ($Missing -ne 'Exchange') { $message.Advice | Should -Not -Match '^Missing' }
        (@($message.Action) -join ',') | Should -Be 'CheckAgain,SkipMail'
        # Without the mail checks the pair does no harm.
        (& $module { param($rows) Get-UiReadyState -Prerequisite $rows -SkipExchange } $rows).State | Should -Be 'Ready'
        # In PowerShell 7 the pair is not known to fail. A version that Microsoft
        # stops is too old there too.
        $seven = @(& $module { param($list) Get-UiPrerequisite -AvailableModule $list -Edition Core } $list)
        (& $module { param($rows) Get-UiReadyState -Prerequisite $rows } $seven).State | Should -Be $(if ($Missing -eq 'Exchange') { 'SetupNeeded' } else { 'Ready' })
    }
    It 'is ready when the tested versions are installed beside newer ones' {
        $list = @(foreach ($version in @('2.42.0', '2.41.2')) { [pscustomobject]@{ Name = 'Microsoft.Graph.Authentication'; Version = [version]$version } }) + @([pscustomobject]@{ Name = 'ExchangeOnlineManagement'; Version = [version]'3.11.1' })
        $rows = @(& $module { param($list) Get-UiPrerequisite -AvailableModule $list -Edition Desktop } $list)
        $rows[0].Version | Should -BeExactly '2.41.2'
        (& $module { param($rows) Get-UiReadyState -Prerequisite $rows } $rows).Text | Should -Be 'Ready to read. Both Microsoft modules are installed.'
    }
    It 'goes on with versions that nobody has tried, and says so' {
        $list = @([pscustomobject]@{ Name = 'Microsoft.Graph.Authentication'; Version = [version]'2.43.0' }, [pscustomobject]@{ Name = 'ExchangeOnlineManagement'; Version = [version]'3.12.0' })
        $ready = & $module { param($list) Get-UiReadyState -Prerequisite @(Get-UiPrerequisite -AvailableModule $list -Edition Desktop) } $list
        $ready.State | Should -Be 'Ready'
        $ready.Text | Should -Match '^Ready to read\. Not tried with these versions'
        $ready.Detail | Should -Match '2\.41\.2.*3\.11\.1'
        $ready.Detail | Should -Match 'by loading and not by a live sign-in'
    }
    It 'asks for a newer version when the installed one is too old' {
        $rows = @(& $module { param($list) Get-UiPrerequisite -AvailableModule $list } $oldGraph)
        $rows[0].Found | Should -BeTrue
        $rows[0].Ready | Should -BeFalse
        $rows[0].StatusText | Should -Match 'Version 2\.37\.0 or later is needed'
        $rows[0].InstallCommand | Should -BeExactly 'Install-Module Microsoft.Graph.Authentication -RequiredVersion 2.41.2 -Repository PSGallery -Scope CurrentUser -Force'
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
    It 'says in a few words that it is ready when both modules are installed' {
        $ready = & $module { param($list) Get-UiReadyState -Prerequisite @(Get-UiPrerequisite -AvailableModule $list) -ShellName 'Windows PowerShell' -ShellVersion '5.1' } $both
        $ready.State | Should -Be 'Ready'
        $ready.Text | Should -Be 'Ready to read. Both Microsoft modules are installed.'
        $ready.Intro | Should -BeNullOrEmpty
        $ready.OfferSkip | Should -BeFalse
        @($ready.Missing) | Should -HaveCount 0
    }
    It 'asks for set-up when both modules are missing, and does not offer to skip the mail checks' {
        $ready = & $module { Get-UiReadyState -Prerequisite @(Get-UiPrerequisite -AvailableModule @()) -ShellName 'Windows PowerShell' -ShellVersion '5.1' }
        $ready.State | Should -Be 'SetupNeeded'
        $ready.Text | Should -Be 'Set-up needed. The steps are above.'
        $ready.Intro | Should -Match 'two PowerShell modules'
        $ready.Intro | Should -Match 'saved snapshot'
        $ready.OfferSkip | Should -BeFalse
        (@($ready.Missing) -join ',') | Should -Be 'Graph,Exchange'
    }
    It 'asks for one module when only Microsoft.Graph.Authentication is missing' {
        $ready = & $module { param($list) Get-UiReadyState -Prerequisite @(Get-UiPrerequisite -AvailableModule $list) } $exchangeOnly
        $ready.State | Should -Be 'SetupNeeded'
        $ready.OfferSkip | Should -BeFalse
        (@($ready.Missing) -join ',') | Should -Be 'Graph'
    }
    It 'offers to skip the mail checks when only ExchangeOnlineManagement is missing' {
        $ready = & $module { param($list) Get-UiReadyState -Prerequisite @(Get-UiPrerequisite -AvailableModule $list) } $graphOnly
        $ready.State | Should -Be 'SetupNeeded'
        $ready.OfferSkip | Should -BeTrue
        (@($ready.Missing) -join ',') | Should -Be 'Exchange'
        $skipped = & $module { param($list) Get-UiReadyState -Prerequisite @(Get-UiPrerequisite -AvailableModule $list) -SkipExchange } $graphOnly
        $skipped.State | Should -Be 'Ready'
        $skipped.Text | Should -Match 'mail checks, 16 to 18, will be skipped'
    }
    It 'says which PowerShell the app runs in, and gives the install hint for the same one' {
        foreach ($shell in @('Windows PowerShell', 'PowerShell 7')) {
            $ready = & $module { param($shell) Get-UiReadyState -Prerequisite @(Get-UiPrerequisite -AvailableModule @()) -ShellName $shell -ShellVersion '9.9' } $shell
            $ready.Detail | Should -Match ([regex]::Escape("This app is running in $shell 9.9."))
            $ready.Detail | Should -Match 'Microsoft\.Graph\.Authentication: not found\.'
            $ready.InstallHelp | Should -Match ([regex]::Escape("Open $shell from the Start menu"))
            $ready.InstallHelp | Should -Match 'does not install anything'
        }
    }
    It 'explains a missing module in plain words, and offers to skip the mail checks when that is the only gap' {
        $message = & $module { param($list) $rows = @(Get-UiPrerequisite -AvailableModule $list); Get-UiMissingModuleMessage -Missing @(Get-UiMissingPrerequisite -Prerequisite $rows) -ShellName 'Windows PowerShell' } $graphOnly
        $message.Kind | Should -Be 'MissingModule'
        $message.Level | Should -Be 'Warning'
        $message.Title | Should -Not -BeNullOrEmpty
        $message.Advice | Should -Match 'ExchangeOnlineManagement'
        $message.Advice | Should -Match 'does not install anything'
        $message.Advice | Should -Match 'skip the mail checks'
        $message.Advice | Should -Match 'Windows PowerShell'
        $message.Advice | Should -Match 'Set-up for reading a tenant'
        (@($message.Action) -join ',') | Should -Be 'CheckAgain,SkipMail'
    }
    It 'does not offer to skip the mail checks when Microsoft.Graph.Authentication is missing' {
        $message = & $module { $rows = @(Get-UiPrerequisite -AvailableModule @()); Get-UiMissingModuleMessage -Missing @(Get-UiMissingPrerequisite -Prerequisite $rows) }
        (@($message.Action) -join ',') | Should -Be 'CheckAgain'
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
        $option = & $module { param($folder) ConvertTo-UiRunParameter -OutputPath $folder -TenantId ' example.com ' -SignInLogDays '7' -MaxSignIns '2000' -DnsServer ' 192.0.2.53 ' -SkipExchange -Html } $folder
        $option.Valid | Should -BeTrue
        $option.Problem | Should -BeNullOrEmpty
        @($option.Issue) | Should -HaveCount 0
        $option.Parameter.OutputPath | Should -Be $folder
        $option.Parameter.TenantId | Should -Be 'example.com'
        $option.Parameter.SignInLogDays | Should -Be 7
        $option.Parameter.MaxSignIns | Should -Be 2000
        $option.Parameter.DnsServer | Should -Be '192.0.2.53'
        $option.Parameter.SkipExchange | Should -BeTrue
        $option.Parameter.Html | Should -BeTrue
        $option.Parameter.ContainsKey('SkipDns') | Should -BeFalse
        $option.Parameter.ContainsKey('SnapshotPath') | Should -BeFalse
    }
    It 'uses 30 days, 5000 entries, no tenant ID and no DNS server when those boxes are empty' {
        $option = & $module { param($folder) ConvertTo-UiRunParameter -OutputPath $folder -TenantId '' -SignInLogDays '' -MaxSignIns '' -DnsServer '' } $folder
        $option.Valid | Should -BeTrue
        $option.Parameter.SignInLogDays | Should -Be 30
        $option.Parameter.MaxSignIns | Should -Be 5000
        $option.Parameter.ContainsKey('TenantId') | Should -BeFalse
        $option.Parameter.ContainsKey('DnsServer') | Should -BeFalse
        $option.Parameter.ContainsKey('Html') | Should -BeFalse
    }
    It 'asks the tool to sign out after a read, of the sessions the tool opened' {
        $option = & $module { param($folder) ConvertTo-UiRunParameter -OutputPath $folder } $folder
        $option.Parameter.SignOut | Should -BeTrue
    }
    It 'builds the parameters for a saved snapshot, with nothing that belongs to a live read' {
        $option = & $module { param($folder) ConvertTo-UiRunParameter -OutputPath $folder -SnapshotPath 'C:\data\snapshot.json' -TenantId 'not used' -SignInLogDays 'not used' -MaxSignIns 'not used' -DnsServer 'not used' -SkipExchange -SkipDns -Html } $folder
        $option.Valid | Should -BeTrue
        $option.Parameter.SnapshotPath | Should -Be 'C:\data\snapshot.json'
        $option.Parameter.Html | Should -BeTrue
        (@($option.Parameter.Keys | Sort-Object) -join ',') | Should -Be 'Html,OutputPath,SnapshotPath'
    }
    It 'gives the tool only parameters that the tool has' {
        $option = & $module { param($folder) ConvertTo-UiRunParameter -OutputPath $folder -TenantId 'example.com' -DnsServer '192.0.2.53' -SkipExchange -Html } $folder
        $known = @((Get-Command -Name Invoke-M365ChecklistReader).Parameters.Keys)
        foreach ($key in $option.Parameter.Keys) {
            $known | Should -Contain $key
        }
    }
    It 'asks for the older sign-in window only when its box is ticked and Exchange Online is read' {
        $off = & $module { param($folder) ConvertTo-UiRunParameter -OutputPath $folder } $folder
        $off.Parameter.ContainsKey('OlderExchangeSignIn') | Should -BeFalse
        $on = & $module { param($folder) ConvertTo-UiRunParameter -OutputPath $folder -OlderExchangeSignIn } $folder
        $on.Valid | Should -BeTrue
        $on.Parameter.OlderExchangeSignIn | Should -BeTrue
        $skipped = & $module { param($folder) ConvertTo-UiRunParameter -OutputPath $folder -OlderExchangeSignIn -SkipExchange } $folder
        $skipped.Parameter.ContainsKey('OlderExchangeSignIn') | Should -BeFalse
        $snapshot = & $module { param($folder) ConvertTo-UiRunParameter -OutputPath $folder -SnapshotPath 'C:\data\snapshot.json' -OlderExchangeSignIn } $folder
        $snapshot.Parameter.ContainsKey('OlderExchangeSignIn') | Should -BeFalse
        # Every name the app can pass is a parameter of the command.
        $known = @((Get-Command -Name Invoke-M365ChecklistReader).Parameters.Keys)
        foreach ($name in $on.Parameter.Keys) { $known | Should -Contain $name }
    }
    It 'treats a <Name> left by an earlier run as a clash, whatever this run would write' -ForEach @(
        @{ Name = 'report.html'; Snapshot = '' }
        @{ Name = 'report.html'; Snapshot = 'C:\data\snapshot.json' }
        @{ Name = 'snapshot.json'; Snapshot = 'C:\data\snapshot.json' }
        @{ Name = 'report.md'; Snapshot = '' }
    ) {
        # With the HTML report unticked, an old report.html was once left beside the
        # new results, and the results screen offered to open it.
        $folder = Join-Path -Path $TestDrive -ChildPath ("clash-" + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $folder | Out-Null
        Set-Content -LiteralPath (Join-Path -Path $folder -ChildPath $Name) -Value 'from an earlier run'
        $option = & $module { param($folder, $snapshot) ConvertTo-UiRunParameter -OutputPath $folder -SnapshotPath $snapshot } $folder $Snapshot
        $option.Valid | Should -BeFalse
        $option.Issue[0].Field | Should -Be 'OutputPath'
        $option.Issue[0].Problem | Should -Match "already holds a file named $([regex]::Escape($Name))"
    }
    It 'offers the report only when this run wrote it' {
        $folder = Join-Path -Path $TestDrive -ChildPath 'offer-report'
        New-Item -ItemType Directory -Path $folder | Out-Null
        & $module { param($folder) Test-UiReportOffered -OutputPath $folder -WroteReport } $folder | Should -BeFalse
        Set-Content -LiteralPath (Join-Path -Path $folder -ChildPath 'report.html') -Value '<!DOCTYPE html>'
        # The file is there, but this run did not write it.
        & $module { param($folder) Test-UiReportOffered -OutputPath $folder } $folder | Should -BeFalse
        & $module { param($folder) Test-UiReportOffered -OutputPath $folder -WroteReport } $folder | Should -BeTrue
        $window = Get-Content -LiteralPath (Join-Path -Path (Get-TestUiFolder) -ChildPath 'UiWindow.ps1') -Raw
        $window | Should -Match 'Test-UiReportOffered -OutputPath \$OutputPath -WroteReport:\$WroteReport'
        @([regex]::Matches($window, "'report\.html'")).Count | Should -Be 0
        (Get-Content -LiteralPath (Join-Path -Path (Get-TestUiFolder) -ChildPath 'UiRun.ps1') -Raw) | Should -Match 'Show-UiResult -OutputPath \$outputPath -SignedOut \$signedOut -WroteReport:\$wroteReport'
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
    It 'refuses <Entries> as the most sign-in entries' -ForEach @(
        @{ Entries = '99' }
        @{ Entries = '100001' }
        @{ Entries = '1e3' }
        @{ Entries = 'many' }
        @{ Entries = '-500' }
        @{ Entries = '5000; Remove-Item x' }
    ) {
        $option = & $module { param($folder, $entries) ConvertTo-UiRunParameter -OutputPath $folder -MaxSignIns $entries } $folder $Entries
        $option.Valid | Should -BeFalse
        $option.Field | Should -Be 'MaxSignIns'
        $option.Problem | Should -Match '100 to 100000'
        $option.Parameter.Count | Should -Be 0
    }
    It 'accepts <Entries> as the most sign-in entries' -ForEach @(
        @{ Entries = '100' }
        @{ Entries = '100000' }
    ) {
        $option = & $module { param($folder, $entries) ConvertTo-UiRunParameter -OutputPath $folder -MaxSignIns $entries } $folder $Entries
        $option.Valid | Should -BeTrue
        $option.Parameter.MaxSignIns | Should -Be ([int]$Entries)
    }
    It 'accepts <Server> as a DNS server' -ForEach @(
        @{ Server = '8.8.8.8' }
        @{ Server = '2001:db8::53' }
        @{ Server = 'dns.example.com' }
    ) {
        $option = & $module { param($folder, $server) ConvertTo-UiRunParameter -OutputPath $folder -DnsServer $server } $folder $Server
        $option.Valid | Should -BeTrue
        $option.Parameter.DnsServer | Should -Be $Server
    }
    It 'refuses <Server> as a DNS server' -ForEach @(
        @{ Server = '999.1.1.1' }
        @{ Server = 'a b' }
        @{ Server = '-Server' }
        @{ Server = '8.8.8.8; Remove-Item x' }
        @{ Server = 'dns.example.com/x' }
        @{ Server = '$(whoami)' }
    ) {
        $option = & $module { param($folder, $server) ConvertTo-UiRunParameter -OutputPath $folder -DnsServer $server } $folder $Server
        $option.Valid | Should -BeFalse
        $option.Field | Should -Be 'DnsServer'
        $option.Parameter.Count | Should -Be 0
    }
    It 'does not pass a DNS server on when the DNS lookups are skipped' {
        $option = & $module { param($folder) ConvertTo-UiRunParameter -OutputPath $folder -DnsServer '192.0.2.53' -SkipDns } $folder
        $option.Valid | Should -BeTrue
        $option.Parameter.ContainsKey('DnsServer') | Should -BeFalse
    }
    It 'accepts <Tenant> as a tenant ID' -ForEach @(
        @{ Tenant = '11111111-2222-3333-4444-555555555555' }
        @{ Tenant = 'example.com' }
        @{ Tenant = 'contoso.onmicrosoft.com' }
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
    It 'names every field that has a problem, so that each can be marked' {
        $option = & $module { ConvertTo-UiRunParameter -OutputPath '' -TenantId 'two words' -SignInLogDays '0' -MaxSignIns '1' -DnsServer 'a b' }
        $option.Valid | Should -BeFalse
        (@($option.Issue | ForEach-Object { $_.Field }) -join ',') | Should -Be 'OutputPath,TenantId,SignInLogDays,MaxSignIns,DnsServer'
        $option.Field | Should -Be 'OutputPath'
        foreach ($issue in @($option.Issue)) {
            $issue.Problem | Should -Not -BeNullOrEmpty
        }
    }
    It 'sums up the options in one line' {
        (& $module { Get-UiOptionSummary -SignInLogDays '30' -MaxSignIns '5000' -Html }) | Should -Be 'Standard settings'
        (& $module { Get-UiOptionSummary -SignInLogDays '' -MaxSignIns '' -Html }) | Should -Be 'Standard settings'
        (& $module { Get-UiOptionSummary -SignInLogDays '7' -MaxSignIns '5000' -SkipExchange -Html }) | Should -Be 'Skipping Exchange Online. 7 days of sign-in logs'
        (& $module { Get-UiOptionSummary -Html -OlderExchangeSignIn }) | Should -Be 'Older sign-in window for Exchange Online'
        # With Exchange Online skipped there is no second sign-in to change.
        (& $module { Get-UiOptionSummary -Html -OlderExchangeSignIn -SkipExchange }) | Should -Be 'Skipping Exchange Online'
        (& $module { Get-UiOptionSummary -SignInLogDays '30' -MaxSignIns '200' -TenantId 'example.com' -DnsServer '192.0.2.53' }) | Should -Be 'No HTML report. Tenant chosen. At most 200 sign-in entries. Own DNS server'
        # The line names the kind of setting only. It never repeats what was typed in the tenant box.
        (& $module { Get-UiOptionSummary -TenantId 'example.com' -Html }) | Should -Not -Match 'example'
    }
}

Describe 'App window: steps of a run' {
    BeforeAll {
        $plan = @(& $module { Get-StepPlan })
        $snapshotPlan = @(& $module { Get-StepPlan -FromSnapshot })
    }

    It 'shows every step of the plan before the run starts, none of them started' {
        $rows = @(& $module { param($plan) Get-UiStepRow -Plan $plan } $plan)
        $rows | Should -HaveCount $plan.Count
        @($rows | Where-Object { $_.State -ne 'Pending' }) | Should -HaveCount 0
        $rows[0].Text | Should -Be $plan[0].Text
        $rows[0].AccessibleName | Should -Match "^Step 1 of $($plan.Count)\. "
    }
    It 'marks the steps as finished, in progress and to come' {
        $rows = @(& $module { param($plan) Get-UiStepRow -Plan $plan -CurrentIndex 3 } $plan)
        (@($rows | Select-Object -First 5 | ForEach-Object { $_.State }) -join ',') | Should -Be 'Done,Done,Done,Current,Pending'
        $rows[3].AccessibleName | Should -Match "^Step 4 of $($plan.Count)\. .* In progress\."
        @($rows | ForEach-Object { $_.Shape } | Select-Object -Unique).Count | Should -Be 3
    }
    It 'says so when a step could not read everything, and when a step was passed over' {
        $rows = @(& $module { param($plan) Get-UiStepRow -Plan $plan -CurrentIndex 4 -Note @{ 1 = 'Permission was denied.' } -NotRun @(2) } $plan)
        $rows[1].State | Should -Be 'Problem'
        $rows[1].Note | Should -Be 'Permission was denied.'
        $rows[1].AccessibleName | Should -Match 'Permission was denied\.'
        $rows[2].State | Should -Be 'NotRun'
        $rows[2].Note | Should -Be 'Not read.'
        $rows[3].State | Should -Be 'Done'
        $rows[3].Note | Should -BeNullOrEmpty
        @($rows | ForEach-Object { $_.Shape } | Select-Object -Unique).Count | Should -Be 5
    }
    It 'marks every step as finished at the end, apart from the ones passed over' {
        $rows = @(& $module { param($plan) Get-UiStepRow -Plan $plan -CurrentIndex 99 -NotRun @(5) -Finished } $plan)
        @($rows | Where-Object { $_.State -eq 'Done' }) | Should -HaveCount ($plan.Count - 1)
        $rows[5].State | Should -Be 'NotRun'
    }
    It 'turns the mark of the step in progress only when Windows allows animation' {
        $still = @(& $module { param($plan) Get-UiStepRow -Plan $plan -CurrentIndex 2 } $plan)
        @($still | Where-Object { $_.Animate }) | Should -HaveCount 0
        $moving = @(& $module { param($plan) Get-UiStepRow -Plan $plan -CurrentIndex 2 -Animate } $plan)
        (@($moving | Where-Object { $_.Animate } | ForEach-Object { $_.Index }) -join ',') | Should -Be '2'
    }
    It 'shows the note about the sign-in window only while a sign-in may be open' {
        # The two sign-ins are the first two steps, so the note stays up through both.
        $exchange = [array]::IndexOf(@($plan | ForEach-Object { $_.Key }), 'ExchangeSignIn')
        $exchange | Should -Be 1
        (& $module { param($plan) Test-UiSignInExpected -Plan $plan -CurrentIndex -1 } $plan) | Should -BeTrue
        (& $module { param($plan) Test-UiSignInExpected -Plan $plan -CurrentIndex 0 } $plan) | Should -BeTrue
        (& $module { param($plan) Test-UiSignInExpected -Plan $plan -CurrentIndex 1 } $plan) | Should -BeTrue
        # The first step that reads data: the sign-in may only just have ended.
        (& $module { param($plan) Test-UiSignInExpected -Plan $plan -CurrentIndex 2 } $plan) | Should -BeTrue
        (& $module { param($plan) Test-UiSignInExpected -Plan $plan -CurrentIndex 3 } $plan) | Should -BeFalse
        (& $module { param($plan) Test-UiSignInExpected -Plan $plan -CurrentIndex 99 } $plan) | Should -BeFalse
    }
    It 'says on the sign-in note that there are two sign-ins, unless Exchange Online is skipped' {
        $two = & $module { param($plan) Get-UiSignInCardText -Plan $plan } $plan
        $two | Should -Match '^There are two sign-ins, one straight after the other: first Microsoft Graph, then Exchange Online\.'
        $two | Should -Match 'look behind this window or on the taskbar'
        $one = & $module { Get-UiSignInCardText -Plan @(Get-StepPlan -SkipExchange) }
        $one | Should -Match '^A Microsoft sign-in window should open\.'
        $one | Should -Not -Match 'two'
    }
    It 'has a lasting notice for a sign-in to Exchange Online that did not finish' {
        $notice = & $module { Get-UiRunNotice -Code 'SignInCancelled' }
        $notice.Title | Should -Be 'The sign-in to Exchange Online did not finish'
        # Two sentences stay in view: what will be missing, and the choice.
        $notice.Text | Should -Match '^The mail checks, 14 and 16 to 18, will be missing or incomplete in this report\.'
        $notice.Text | Should -Match 'You can let the read finish, because every other check is still read, or choose Cancel and read again\.$'
        @([regex]::Matches($notice.Text, '\.(\s|$)')).Count | Should -Be 2
        # The rest is behind 'More about this'.
        $notice.More | Should -Match 'reported the sign-in as cancelled\. That also happens when the window closes by itself, which has been seen with a passkey\.'
        $notice.More | Should -Match "tick 'Use the older sign-in window for Exchange Online' under Options"
        # Nothing is promised, and nobody is blamed.
        $notice.More | Should -Match 'It is not known to help\.'
        "$($notice.Title) $($notice.Text) $($notice.More)" | Should -Not -Match '(?i)you cancell?ed|was cancell?ed by|will work|fixes|solves'
    }
    It 'keeps every notice to two sentences in view' -ForEach @('SignInCancelled', 'ExchangeOtherTenant', 'ExchangeTenantUnknown', 'ExchangeNotReached') {
        $code = $_
        $notice = & $module { param($code) Get-UiRunNotice -Code $code } $code
        @([regex]::Matches($notice.Text, '\.(\s|$)')).Count | Should -Be 2
        $notice.Text.Length | Should -BeLessThan 200
    }
    It 'lets the list of steps scroll only on a screen that does not: <Name>' -ForEach @(
        @{ Name = 'plenty of room'; Viewport = 594; Fixed = 400; Expected = 'Fit' }
        @{ Name = 'just enough room for four steps'; Viewport = 532; Fixed = 400; Expected = 'Fit' }
        @{ Name = 'one point too little'; Viewport = 531; Fixed = 400; Expected = 'Page' }
        @{ Name = 'a small window with a notice open'; Viewport = 454; Fixed = 520; Expected = 'Page' }
    ) {
        (& $module { param($v, $f) Get-UiRunFit -Viewport $v -Fixed $f } $Viewport $Fixed) | Should -BeExactly $Expected
    }
    It 'arranges the running screen as one column that fits, or as a page that scrolls with the whole list' {
        $elements = @((Get-TestXamlDocument).SelectNodes('//*'))
        $panel = @($elements | Where-Object { (Get-TestXamlName -Element $_) -eq 'RunPanel' })[0]
        $panel.LocalName | Should -Be 'ScrollViewer'
        $column = @($elements | Where-Object { (Get-TestXamlName -Element $_) -eq 'RunColumn' })[0]
        $column.GetAttribute('Tag') | Should -Be 'Fit'
        # Fit: the column is as high as the screen, so the screen has nothing to scroll.
        $height = @($column.SelectNodes('*[local-name()="Grid.Style"]/*[local-name()="Style"]/*[local-name()="Setter"]') | Where-Object { $_.GetAttribute('Property') -eq 'Height' })
        $height | Should -HaveCount 1
        $height[0].GetAttribute('Value') | Should -Be '{Binding ViewportHeight, ElementName=RunPanel}'
        $long = @($column.SelectNodes('*[local-name()="Grid.Style"]/*[local-name()="Style"]/*[local-name()="Style.Triggers"]/*[local-name()="Trigger"]') | Where-Object { $_.GetAttribute('Property') -eq 'Tag' -and $_.GetAttribute('Value') -eq 'Page' })
        $long | Should -HaveCount 1
        @($long[0].SelectNodes('*[local-name()="Setter"]') | ForEach-Object { "$($_.GetAttribute('Property'))=$($_.GetAttribute('Value'))" }) | Should -Contain 'Height=Auto'
        # Page: the list has no scroll viewer of its own, so the wheel moves the page.
        $list = @($elements | Where-Object { (Get-TestXamlName -Element $_) -eq 'RunStepList' })[0]
        [object]::ReferenceEquals($list.ParentNode, $column) | Should -BeTrue
        $templates = @($list.SelectNodes('.//*[local-name()="ControlTemplate"]') | Where-Object { $_.GetAttribute('TargetType') -eq 'ListBox' })
        $templates | Should -HaveCount 2
        @($templates[0].SelectNodes('.//*[local-name()="ScrollViewer"]')) | Should -HaveCount 1
        @($templates[1].SelectNodes('.//*[local-name()="ScrollViewer"]')) | Should -HaveCount 0
        $swap = @($templates[1].SelectNodes('ancestor::*[local-name()="DataTrigger"]'))
        $swap | Should -HaveCount 1
        $swap[0].GetAttribute('Binding') | Should -Be '{Binding Tag, ElementName=RunColumn}'
        $swap[0].GetAttribute('Value') | Should -Be 'Page'
        # The code chooses between the two, and scrolls the list only where the list scrolls.
        $windowText = Get-Content -LiteralPath (Join-Path -Path (Get-TestUiFolder) -ChildPath 'UiWindow.ps1') -Raw -Encoding UTF8
        $windowText | Should -Match '(?s)function Show-UiRunFit \{.*?Get-UiRunFit -Viewport \$viewport -Fixed \$fixed.*?\$control\.RunColumn\.Tag = \$fit'
        $runText = Get-Content -LiteralPath (Join-Path -Path (Get-TestUiFolder) -ChildPath 'UiRun.ps1') -Raw -Encoding UTF8
        $runText | Should -Match "if \(\[string\]\`$control\.RunColumn\.Tag -ne 'Page'\) \{ \`$control\.RunStepList\.ScrollIntoView"
        @([regex]::Matches($runText, 'Show-UiRunFit')).Count | Should -BeGreaterThan 0
    }
    It 'has one plain Cancel button on the running screen, and a bar with a length whenever the steps are known' {
        $elements = @((Get-TestXamlDocument).SelectNodes('//*'))
        $panel = @($elements | Where-Object { (Get-TestXamlName -Element $_) -eq 'RunPanel' })[0]
        $buttons = @($panel.SelectNodes('.//*[local-name()="Button"]') | Where-Object { @($_.SelectNodes('ancestor::*[local-name()="ControlTemplate" or local-name()="DataTemplate"]')).Count -eq 0 })
        $buttons | Should -HaveCount 1
        (Get-TestXamlName -Element $buttons[0]) | Should -Be 'CancelButton'
        $buttons[0].GetAttribute('Style') | Should -BeNullOrEmpty
        $buttons[0].GetAttribute('IsDefault') | Should -BeNullOrEmpty
        $buttons[0].GetAttribute('IsCancel') | Should -BeNullOrEmpty
        # The sign-in hint and the notice are grouped boxes.
        foreach ($name in @('SignInCard', 'RunNotice')) {
            @($elements | Where-Object { (Get-TestXamlName -Element $_) -eq $name })[0].GetAttribute('Style') | Should -Be '{StaticResource Group}'
        }
        $bar = @($elements | Where-Object { (Get-TestXamlName -Element $_) -eq 'RunProgress' })[0]
        $bar.GetAttribute('IsIndeterminate') | Should -BeNullOrEmpty
        $runText = Get-Content -LiteralPath (Join-Path -Path (Get-TestUiFolder) -ChildPath 'UiRun.ps1') -Raw -Encoding UTF8
        $runText | Should -Match '\$unknown = \(\$plan\.Count -eq 0\)\s+\$control\.RunProgress\.IsIndeterminate = \$unknown'
        # A bar of no length breathes only when Windows allows animation.
        $runText | Should -Match "\`$control\.RunProgress\.Tag = \`$\(if \(\`$unknown -and \[bool\]\[System\.Windows\.SystemParameters\]::ClientAreaAnimation\) \{ 'Pulse' \} else \{ '' \}\)"
    }
    It 'puts the rest of a notice behind an expander' {
        $elements = @((Get-TestXamlDocument).SelectNodes('//*'))
        $more = @($elements | Where-Object { (Get-TestXamlName -Element $_) -eq 'RunNoticeMore' })
        $more | Should -HaveCount 1
        $more[0].LocalName | Should -Be 'Expander'
        $more[0].GetAttribute('IsExpanded') | Should -Not -Be 'True'
        @($more[0].SelectNodes('.//*') | Where-Object { (Get-TestXamlName -Element $_) -eq 'RunNoticeMoreText' }) | Should -HaveCount 1
    }
    It 'shows a problem with a field by a shape as well as by colour' {
        $elements = @((Get-TestXamlDocument).SelectNodes('//*'))
        $errors = @($elements | Where-Object { $_.GetAttribute('Style') -eq '{StaticResource Text.FieldError}' })
        $errors | Should -HaveCount 5
        foreach ($item in $errors) {
            $name = Get-TestXamlName -Element $item
            $row = $item.ParentNode
            $row.GetAttribute('Visibility') | Should -Be "{Binding Visibility, ElementName=$name}"
            $shape = @($row.ChildNodes | Where-Object { $_.LocalName -eq 'Path' })
            $shape | Should -HaveCount 1
            $shape[0].GetAttribute('Data') | Should -Be '{StaticResource Glyph.Warning}'
        }
    }
    It 'draws the track of the progress bar with a border that can be seen' {
        $text = Get-TestXamlText
        $text | Should -Match '(?s)<Border x:Name="PART_Track"[^>]*BorderBrush="\{DynamicResource Brush\.ControlBorder\}"'
        $palette = & $module { Get-UiPalette }
        foreach ($surface in @('Brush.Content', 'Brush.Window')) {
            (& $module { param($a, $b) Get-UiContrastRatio -Foreground $a -Background $b } $palette['Brush.ControlBorder'] $palette[$surface]) | Should -BeGreaterThan 3
        }
    }
    It 'does not let the window get so short that the results cannot be used' {
        [int](Get-TestXamlDocument).DocumentElement.GetAttribute('MinHeight') | Should -BeGreaterThan 519
    }
    It 'has a notice for <_> that says which checks will be missing' -ForEach @('ExchangeOtherTenant', 'ExchangeTenantUnknown', 'ExchangeNotReached') {
        $code = $_
        $notice = & $module { param($code) Get-UiRunNotice -Code $code } $code
        $notice.Title | Should -Not -BeNullOrEmpty
        $notice.Title | Should -Not -Match 'did not finish'
        $notice.Text | Should -Match '14 and 16 to 18'
        $notice.Text | Should -Match 'let the read finish'
        $notice.PSObject.Properties.Name | Should -Contain 'More'
    }
    It 'shows the notice from the tagged message of the read, and nothing from a tenant' {
        $runText = Get-Content -LiteralPath (Join-Path -Path (Get-TestUiFolder) -ChildPath 'UiRun.ps1') -Raw
        $runText | Should -Match '(?s)-contains \$script:StepNoticeTag\) \{\s+Show-UiRunNotice -Code \(\[string\]\$record\.MessageData\)'
        # The notice text is chosen by a code. The message itself is never shown.
        $runText | Should -Match '\$notice = Get-UiRunNotice -Code \$Code'
    }
    It 'carries the next steps of the report on to the results screen' {
        $partial = Get-TestPartialSnapshot
        $partialResult = @(Test-M365Checklist -Snapshot $partial)
        $message = & $module { param($r) Get-UiResultNotice -Result $r } $partialResult
        $message.Level | Should -Be 'Warning'
        $message.Title | Should -Be 'The mail checks, 14 and 16 to 18, are missing or incomplete'
        $message.Advice | Should -Match 'The sign-in to Exchange Online did not finish\.'
        $message.Advice | Should -Match 'Run the read again\. If it happens again, choose another sign-in method'
        $message.Advice | Should -Match 'It is not known to help\.'
        $good = Get-TestSnapshot
        (& $module { param($r) Get-UiResultNotice -Result $r } @(Test-M365Checklist -Snapshot $good)) | Should -BeNullOrEmpty
    }
    It 'never shows the note about the sign-in window for a saved snapshot' {
        foreach ($index in @(-1, 0, 1, 2)) {
            (& $module { param($plan, $index) Test-UiSignInExpected -Plan $plan -CurrentIndex $index } $snapshotPlan $index) | Should -BeFalse
        }
    }
    It 'shows time so far in words' {
        (& $module { Get-UiElapsedText -Elapsed ([timespan]::FromSeconds(42)) }) | Should -Be 'Time so far: 42 s'
        (& $module { Get-UiElapsedText -Elapsed ([timespan]::FromSeconds(135)) }) | Should -Be 'Time so far: 2 min 15 s'
    }
}

Describe 'App window: results as rows' {
    BeforeAll {
        $goodResults = @(Test-M365Checklist -Snapshot (Get-TestSnapshot -Name 'good-tenant'))
        $poorResults = @(Test-M365Checklist -Snapshot (Get-TestSnapshot -Name 'poor-tenant'))
        $goodRows = @(& $module { param($results) ConvertTo-UiResultRow -Result $results } $goodResults)
        $poorRows = @(& $module { param($results) ConvertTo-UiResultRow -Result $results } $poorResults)

        function Get-TestMadeResult {
            # Results made up for a test: one for each status named.
            param([string[]]$Status)
            $number = 0
            foreach ($item in $Status) {
                $number++
                [pscustomobject]@{ Id = "A$number"; Number = $number; Group = 'A'; GroupTitle = 'Accounts'; Title = 'A title.'; Status = $item; Evidence = @(); Detail = 'A detail.'; CisReference = ''; Licence = ''; Automation = 'Manual'; DataSource = '' }
            }
        }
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
    It 'gives every row what the list and the detail view show' {
        foreach ($row in @($goodRows) + @($poorRows)) {
            $row.ListTitle | Should -Match '^\d+\. \S'
            $row.SearchText | Should -Be $row.ListTitle
            $row.StatusLabel | Should -Not -BeNullOrEmpty
            $row.Shape | Should -Not -BeNullOrEmpty
            $row.Detail | Should -Not -BeNullOrEmpty
            $row.Method | Should -Not -BeNullOrEmpty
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
        (@($row.Evidence) -join "`n") | Should -BeExactly (@($result.Evidence) -join "`n")
    }
    It 'leaves a part empty when a result has no evidence, CIS reference or licence note, so that the part is hidden' {
        $bare = @(Get-TestMadeResult -Status 'Manual')[0]
        $row = @(& $module { param($result) ConvertTo-UiResultRow -Result @($result) } $bare)[0]
        @($row.Evidence) | Should -HaveCount 0
        $row.CisReference | Should -BeNullOrEmpty
        $row.Licence | Should -BeNullOrEmpty
        $none = @(Get-TestMadeResult -Status 'Manual')[0]
        $none.CisReference = 'None.'
        $none.Licence = 'none'
        $row = @(& $module { param($result) ConvertTo-UiResultRow -Result @($result) } $none)[0]
        $row.CisReference | Should -BeNullOrEmpty
        $row.Licence | Should -BeNullOrEmpty
    }
    It 'sums up the good example as: <Expected>' -ForEach @(
        @{ Expected = 'No check failed. 14 still need a person to check.' }
    ) {
        (& $module { param($results) Get-UiSummarySentence -Result $results } $goodResults) | Should -BeExactly $Expected
    }
    It 'sums up the poor example worst first' {
        (& $module { param($results) Get-UiSummarySentence -Result $results } $poorResults) | Should -BeExactly '9 checks failed, 6 need a look, 1 could not be read and 8 need a person to check.'
    }
    It 'sums up <Status> as: <Expected>' -ForEach @(
        @{ Status = @('Fail'); Expected = '1 check failed.' }
        @{ Status = @('Fail', 'Warning'); Expected = '1 check failed and 1 needs a look.' }
        @{ Status = @('Fail', 'Fail', 'Manual', 'Pass'); Expected = '2 checks failed and 1 needs a person to check.' }
        @{ Status = @('Warning', 'Warning', 'Pass'); Expected = 'No check failed. 2 need a look.' }
        @{ Status = @('Error', 'NotAvailable', 'Manual'); Expected = 'No check failed. 1 ended in an error, 1 could not be read and 1 still needs a person to check.' }
        @{ Status = @('Pass', 'Pass'); Expected = 'No check failed. All 2 checks passed.' }
        @{ Status = @(); Expected = 'There are no results.' }
    ) {
        $made = @(Get-TestMadeResult -Status $Status)
        (& $module { param($results) Get-UiSummarySentence -Result $results } $made) | Should -BeExactly $Expected
    }
    It 'never says that a tenant is secure' {
        $sentences = @(
            (& $module { param($results) Get-UiSummarySentence -Result $results } $goodResults)
            (& $module { param($results) Get-UiSummarySentence -Result $results } $poorResults)
            (& $module { param($results) Get-UiSummarySentence -Result $results } @(Get-TestMadeResult -Status @('Pass', 'Pass')))
        )
        foreach ($sentence in $sentences) {
            $sentence | Should -Not -Match '(?i)secure|safe|protected|healthy|good|compliant|no problems|nothing to do'
        }
    }
    It 'makes a sidebar row for the summary, for all checks and for each status, worst first' {
        $rows = @(& $module { param($results) Get-UiSidebarRow -Result $results } $poorResults)
        (@($rows | ForEach-Object { "$($_.Status)=$($_.Count)" }) -join ',') | Should -Be 'Summary=24,All=24,Fail=9,Warning=6,Error=0,NotAvailable=1,Manual=8,Pass=0'
        $rows[0].StatusLabel | Should -Be 'Summary'
        $rows[0].AccessibleName | Should -Be 'Summary'
        $rows[0].CountText | Should -Be ''
        $rows[1].StatusLabel | Should -Be 'All'
        $rows[1].AccessibleName | Should -Be 'All checks: 24'
        $rows[2].AccessibleName | Should -Be 'Fail: 9 checks'
        $rows[5].AccessibleName | Should -Be 'Not available: 1 check'
        (@($rows | Select-Object -Skip 2 | ForEach-Object { $_.Count }) | Measure-Object -Sum).Sum | Should -Be 24
        # The summary stands by itself. The rest stand under the heading 'Checks'.
        (@($rows | ForEach-Object { [string]$_.Section }) -join ',') | Should -Be ',Checks,Checks,Checks,Checks,Checks,Checks,Checks'
    }
    It 'says in the toolbar what a sidebar row shows, and how many checks that is' {
        $rows = @(& $module { param($results) Get-UiSidebarRow -Result $results } $poorResults)
        (@($rows | Select-Object -First 3 | ForEach-Object { "$($_.Title)|$($_.CountLine)" }) -join ';') | Should -Be 'Summary|24 checks;All checks|24 checks, most urgent first;Fail|9 checks'
        $rows[5].CountLine | Should -Be '1 check'
        $rows[7].CountLine | Should -Be '0 checks'
        # The same rows are in the pop-up button that stands in for the sidebar in a narrow window.
        (@($rows | Select-Object -First 3 | ForEach-Object { $_.Name }) -join ';') | Should -Be 'Summary;All (24);Fail (9)'
    }
    It 'counts the good example as 10 Pass and 14 Manual' {
        $rows = @(& $module { param($results) Get-UiSidebarRow -Result $results } $goodResults)
        (@($rows | ForEach-Object { "$($_.Status)=$($_.Count)" }) -join ',') | Should -Be 'Summary=24,All=24,Fail=0,Warning=0,Error=0,NotAvailable=0,Manual=14,Pass=10'
    }
    It 'mutes a sidebar row with no checks' {
        $rows = @(& $module { param($results) Get-UiSidebarRow -Result $results } $poorResults)
        foreach ($row in $rows) {
            $row.Muted | Should -Be ($row.Count -eq 0)
        }
        (@($rows | Where-Object { $_.Muted } | ForEach-Object { $_.Status }) -join ',') | Should -Be 'Error,Pass'
    }
    It 'leads the list of all checks with the checks to look at first, then goes by part' {
        $rows = @(& $module { param($results) $r = @(ConvertTo-UiResultRow -Result $results); Get-UiListRow -Row $r -Result $results -Status All } $poorResults)
        $rows.Count | Should -Be 24
        $first = @(& $module { param($results) Get-AttentionList -Result $results | Select-Object -First $script:FirstLookCount | ForEach-Object { [string]$_.Id } } $poorResults)
        (@($rows | Select-Object -First 5 | ForEach-Object { [string]$_.Id }) -join ',') | Should -Be ($first -join ',')
        @($rows | Where-Object { $_.First }).Count | Should -Be 5
        @($rows | Select-Object -First 5 | ForEach-Object { $_.Section } | Select-Object -Unique) | Should -Be @('Look at these first')
        @($rows | ForEach-Object { [string]$_.Id } | Select-Object -Unique).Count | Should -Be 24
        # The rest are in the order of the checklist.
        $rest = @($rows | Select-Object -Skip 5 | ForEach-Object { [int]$_.Number })
        ($rest -join ',') | Should -Be ((@($rest | Sort-Object)) -join ',')
        $rows[0].Line | Should -Be "Check 5 $([char]0xB7) Fail"
        $rows[0].Context | Should -Be "Check 5 $([char]0xB7) Accounts and sign-in"
        # The last row of a section draws no hairline under it.
        $rows[4].Last | Should -BeTrue
        $rows[3].Last | Should -BeFalse
        $rows[23].Last | Should -BeTrue
    }
    It 'lists the checks of one status by part, with nothing ahead of them' {
        $rows = @(& $module { param($results) $r = @(ConvertTo-UiResultRow -Result $results); Get-UiListRow -Row $r -Result $results -Status Warning } $poorResults)
        $rows.Count | Should -Be 6
        @($rows | Where-Object { $_.Status -ne 'Warning' }).Count | Should -Be 0
        @($rows | Where-Object { $_.Section -eq 'Look at these first' }).Count | Should -Be 0
        $numbers = @($rows | ForEach-Object { [int]$_.Number })
        ($numbers -join ',') | Should -Be ((@($numbers | Sort-Object)) -join ',')
        @(& $module { param($results) $r = @(ConvertTo-UiResultRow -Result $results); Get-UiListRow -Row $r -Result $results -Status Pass } $poorResults).Count | Should -Be 0
    }
    It 'keeps every property of a result row in a row of the list' {
        $made = & $module { param($results) $r = @(ConvertTo-UiResultRow -Result $results); [pscustomobject]@{ Row = $r; List = @(Get-UiListRow -Row $r -Result $results -Status All) } } $poorResults
        $row = @($made.Row | Where-Object { $_.Id -eq $made.List[0].Id })[0]
        foreach ($property in @($row.PSObject.Properties)) {
            [string]$made.List[0].($property.Name) | Should -BeExactly ([string]$property.Value)
        }
    }
    It 'says in the sidebar which tenant was read, and when' {
        $fixture = Join-Path -Path (Join-Path -Path $PSScriptRoot -ChildPath 'fixtures') -ChildPath 'poor-tenant.json'
        $document = Invoke-M365ChecklistReader -SnapshotPath $fixture -NoFiles
        $tenant = & $module { param($d) Get-UiResultTenant -Document $d } $document
        $tenant.Name | Should -Be 'Example Supplies Ltd'
        $tenant.Domain | Should -Be 'example.org'
        $tenant.When | Should -Be 'Read on 30 November 2026, 09:00 UTC'
        $none = & $module { Get-UiResultTenant -Document $null }
        $none.Name | Should -Be 'Tenant name not recorded'
        $none.Domain | Should -Be ''
        $none.When | Should -Be 'Date of the read not recorded'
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
    It 'copies the detail of a check as the text that is on the screen' {
        $row = @($poorRows | Where-Object { @($_.Evidence).Count -gt 1 })[0]
        $text = & $module { param($row) Get-UiDetailCopyText -Row $row } $row
        $lines = @($text -split "`r`n")
        $lines[0] | Should -BeExactly $row.ListTitle
        $lines[1] | Should -BeExactly "Status: $($row.StatusLabel)"
        $text | Should -Match ([regex]::Escape($row.Finding))
        foreach ($item in @($row.Evidence)) {
            $lines | Should -Contain "- $item"
        }
        $lines[-1] | Should -BeExactly "- $(@($row.Evidence)[-1])"
    }
    It 'shows a short list of evidence in full' {
        $lines = @(1..40 | ForEach-Object { "Line $_" })
        $view = @(& $module { param($lines) Get-UiEvidenceView -Evidence $lines } $lines)
        $view | Should -HaveCount 40
        $view[39] | Should -BeExactly 'Line 40'
    }
    It 'cuts a long list of evidence, and says how many lines are left out and where they are' {
        $lines = @(1..65 | ForEach-Object { "Line $_" })
        $view = @(& $module { param($lines) Get-UiEvidenceView -Evidence $lines } $lines)
        $view | Should -HaveCount 41
        $view[39] | Should -BeExactly 'Line 40'
        $view[40] | Should -BeExactly '25 more lines are not shown here. The report has every line, and Copy copies every line.'
    }
    It 'uses the same words for a status as the reports' {
        foreach ($status in @('Pass', 'Fail', 'Warning', 'Manual', 'NotAvailable', 'Error')) {
            $label = & $module { param($status) Get-StatusLabel -Status $status } $status
            (& $module { param($status) (Get-UiStatusStyle -Status $status).Label } $status) | Should -BeExactly $label
        }
    }
    It 'says which tenant the results are for and when it was read' {
        $document = [pscustomobject]@{ collectedAt = '2026-11-30T09:00:00Z'; tenant = [pscustomobject]@{ displayName = 'Example Trading Ltd'; defaultDomain = 'example.com' } }
        $heading = & $module { param($document) Get-UiResultHeading -Document $document } $document
        $heading | Should -Be 'Example Trading Ltd (example.com). Read on 30 November 2026, 09:00 UTC.'
    }
    It 'keeps the name of the organisation apart from the heading where the text runs right to left' {
        # The name was typed by a person. Its brackets and full stops must not
        # move to the other side of it.
        $document = [pscustomobject]@{ collectedAt = '2026-11-30T09:00:00Z'; tenant = [pscustomobject]@{ displayName = 'Example Trading (UK) Ltd.'; defaultDomain = 'example.com' } }
        $code = Get-TestNoFileLanguageCode
        & $module { param($c) $script:LanguageByCode[$c] = [pscustomobject]@{ Code = $c; Tag = $c; Direction = 'rtl' } } $code
        try {
            $heading = & $module { param($document, $c) $was = $script:Language; $script:Language = $c; try { Get-UiResultHeading -Document $document } finally { $script:Language = $was } } $document $code
        }
        finally {
            & $module { param($c) $script:LanguageByCode.Remove($c) } $code
        }
        # The window is given the older marks, and a mark of its own direction on
        # each side, so that the bracket between the name and the domain stays put.
        # The marks are compared one code at a time: -eq does not see them.
        $mark = [string][char]0x200F
        # A left-to-right mark stands just inside each end of a value, so that a
        # bracket at its end stays put when a line breaks inside the value.
        $hold = [string][char]0x200E
        $want = $mark + [string][char]0x202A + $hold + 'Example Trading (UK) Ltd.' + $hold + [string][char]0x202C + $mark + ' (' + $mark + [string][char]0x202A + $hold + 'example.com' + $hold + [string][char]0x202C + $mark + ').'
        $heading.StartsWith($want, [System.StringComparison]::Ordinal) | Should -BeTrue
        $english = & $module { param($document) $was = $script:Language; $script:Language = 'en'; try { Get-UiResultHeading -Document $document } finally { $script:Language = $was } } $document
        $english.StartsWith('Example Trading (UK) Ltd. (example.com).', [System.StringComparison]::Ordinal) | Should -BeTrue
    }
    It 'does not fail when the tenant or the date is missing' {
        $heading = & $module { Get-UiResultHeading -Document ([pscustomobject]@{ results = @() }) }
        $heading | Should -Match 'not recorded'
    }
    It 'says which sessions the app has signed out of, and nothing when it signed out of none' {
        (& $module { Get-UiSignedOutText -Service @('Microsoft Graph', 'Exchange Online') }) | Should -BeExactly 'You have been signed out of Microsoft Graph and Exchange Online in this app.'
        (& $module { Get-UiSignedOutText -Service @('Microsoft Graph') }) | Should -BeExactly 'You have been signed out of Microsoft Graph in this app.'
        (& $module { Get-UiSignedOutText -Service @() }) | Should -BeNullOrEmpty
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

Describe 'App window: messages in plain words' {
    It 'explains <Kind> for: <Message>' -ForEach @(
        @{ Code = 'ModuleMissing'; Kind = 'MissingModule'; Message = 'The Microsoft.Graph.Authentication module is needed to read a tenant.' }
        @{ Code = 'ModuleMissing'; Kind = 'MissingModule'; Message = 'The ExchangeOnlineManagement module is needed for the mail checks.' }
        @{ Kind = 'SignInCancelled'; Message = 'InteractiveBrowserCredential authentication failed: User canceled authentication.' }
        @{ Kind = 'SignInCancelled'; Message = 'A task was canceled.' }
        @{ Kind = 'SignInCancelled'; Message = 'authentication_canceled: User cancelled the sign-in.' }
        @{ Kind = 'MissingPermission'; Message = 'AADSTS65001: The user or administrator has not consented to use the application.' }
        @{ Kind = 'MissingPermission'; Message = 'Authorization_RequestDenied: Insufficient privileges to complete the operation.' }
        @{ Kind = 'MissingPermission'; Message = 'AADSTS90094: Admin consent is required.' }
        @{ Kind = 'OutputFolder'; Message = "Access to the path 'C:\Windows\output' is denied." }
        @{ Code = 'FileExists'; Kind = 'OutputFolder'; Message = "The file 'C:\out\results.json' already exists. Choose another output folder, or pass -Force to replace it." }
        @{ Kind = 'OutputFolder'; Message = "Could not find a part of the path 'Q:\none\output'." }
        @{ Code = 'SnapshotNotJson'; Kind = 'SnapshotNotValid'; Message = "The snapshot file 'C:\x\notes.json' is not valid JSON." }
        @{ Code = 'SnapshotNotSnapshot'; Kind = 'SnapshotNotValid'; Message = "The file 'C:\x\results.json' is not a snapshot from this tool. It has no sections." }
        @{ Code = 'SnapshotSchema'; Kind = 'SnapshotNotValid'; Message = "The snapshot uses schema version '9'. This version of the tool reads version 1." }
        @{ Code = 'OtherTenant'; Kind = 'OtherTenant'; Message = 'The current Microsoft Graph session is for tenant aaa, not bbb. Disconnect it first.' }
        @{ Kind = 'Network'; Message = 'No such host is known. (login.microsoftonline.com:443)' }
        @{ Kind = 'Unknown'; Message = 'Object reference not set to an instance of an object.' }
        @{ Kind = 'Unknown'; Message = '' }
    ) {
        $result = & $module { param($message, $code) ConvertTo-UiErrorMessage -Message $message -Context Read -Code ([string]$code) } $Message $Code
        $result.Kind | Should -Be $Kind
        $result.Level | Should -Be 'Error'
        $result.Title | Should -Not -BeNullOrEmpty
        $result.Advice | Should -Not -BeNullOrEmpty
        $result.Title | Should -Not -Match '(?i)exception|stack|0x[0-9a-f]{4}'
        $result.Advice | Should -Not -Match '(?i)exception|stack trace'
    }
    It 'offers <Action> for: <Message>' -ForEach @(
        @{ Code = 'SnapshotNotJson'; Action = 'ChooseFile'; Message = "The snapshot file 'C:\x\notes.json' is not valid JSON." }
        @{ Action = 'ChangeFolder'; Message = "Access to the path 'C:\Windows\output' is denied." }
        @{ Code = 'FileExists'; Action = 'ChangeFolder'; Message = "The file 'C:\out\results.json' already exists. Choose another output folder, or pass -Force to replace it." }
        @{ Code = 'ModuleMissing'; Action = 'CheckAgain'; Message = 'The Microsoft.Graph.Authentication module is needed to read a tenant.' }
        @{ Action = ''; Message = 'A task was canceled.' }
        @{ Action = ''; Message = 'Object reference not set to an instance of an object.' }
    ) {
        $result = & $module { param($message, $code) ConvertTo-UiErrorMessage -Message $message -Context Read -Code ([string]$code) } $Message $Code
        (@($result.Action) -join ',') | Should -Be $Action
    }
    It 'tells the tool''s own failures apart by their code, whatever the words say: <Code>' -ForEach @(
        @{ Code = 'SnapshotNotFound'; Kind = 'SnapshotNotValid'; Action = 'ChooseFile' }
        @{ Code = 'SnapshotNotJson'; Kind = 'SnapshotNotValid'; Action = 'ChooseFile' }
        @{ Code = 'SnapshotNotSnapshot'; Kind = 'SnapshotNotValid'; Action = 'ChooseFile' }
        @{ Code = 'SnapshotIsResults'; Kind = 'SnapshotNotValid'; Action = 'ChooseFile' }
        @{ Code = 'SnapshotSchema'; Kind = 'SnapshotNotValid'; Action = 'ChooseFile' }
        @{ Code = 'ResultsNotFound'; Kind = 'SnapshotNotValid'; Action = 'ChooseFile' }
        @{ Code = 'ResultsEmpty'; Kind = 'SnapshotNotValid'; Action = 'ChooseFile' }
        @{ Code = 'FileExists'; Kind = 'OutputFolder'; Action = 'ChangeFolder' }
        @{ Code = 'NotFullPath'; Kind = 'OutputFolder'; Action = 'ChangeFolder' }
        @{ Code = 'ModuleMissing'; Kind = 'MissingModule'; Action = 'CheckAgain' }
        @{ Code = 'ModuleVersion'; Kind = 'MissingModule'; Action = 'CheckAgain' }
        @{ Code = 'OtherTenant'; Kind = 'OtherTenant'; Action = '' }
        @{ Code = 'FolderNotFound'; Kind = 'OpenFailed'; Action = '' }
        @{ Code = 'ReportNotFound'; Kind = 'OpenFailed'; Action = '' }
    ) {
        # Words in another language, with nothing in them that the old matching knew.
        $result = & $module { param($code) ConvertTo-UiErrorMessage -Message 'Die Datei ist kein Schnappschuss.' -Context Read -Code $code } $Code
        $result.Kind | Should -Be $Kind
        (@($result.Action) -join ',') | Should -Be $Action
    }
    It 'has a place for every code the tool can throw' {
        $codes = @(& $module { $script:ToolFailureCodes })
        $codes.Count | Should -BeGreaterThan 10
        foreach ($code in $codes) {
            if ($code -eq 'DnsServerNotValid') { continue }   # The app checks the DNS server before a read starts.
            (& $module { param($code) ConvertTo-UiErrorMessage -Message 'x' -Code $code } $code).Kind | Should -Not -Be 'Unknown'
        }
    }
    It 'says that the app''s own files are at fault when a language file cannot be read' {
        $shown = & $module { ConvertTo-UiErrorMessage -Message 'x' -Code 'StringsNotValid' }
        $shown.Kind | Should -Be 'AppFiles'
        $shown.Advice | Should -Match 'Download the ZIP again'
    }
    It 'no longer reads the tool''s own words to tell what failed' {
        (& $module { ConvertTo-UiErrorMessage -Message "The snapshot file 'C:\x\notes.json' is not valid JSON." -Context Read }).Kind | Should -Be 'Unknown'
    }
    It 'says that results.json is not a snapshot, and names the file to choose' {
        $result = & $module { ConvertTo-UiErrorMessage -Message 'x' -Code SnapshotIsResults -Context View }
        $result.Title | Should -BeExactly 'That file holds results, not a snapshot'
        $result.Advice | Should -Match 'snapshot\.json from the same folder'
    }
    It 'tells a failure of Windows by its name, not by its words: <Name>' -ForEach @(
        @{ Name = 'UnauthorizedAccessException'; Kind = 'OutputFolder' }
        @{ Name = 'DirectoryNotFoundException'; Kind = 'OutputFolder' }
        @{ Name = 'PathTooLongException'; Kind = 'OutputFolder' }
        @{ Name = 'CommandNotFoundException'; Kind = 'MissingModule' }
    ) {
        (& $module { param($name) ConvertTo-UiErrorMessage -Message 'Der Zugriff auf den Pfad wurde verweigert.' -TypeName @('RuntimeException', $name) } $Name).Kind | Should -Be $Kind
    }
    It 'carries the code of a failure through a throw, and through a failure wrapped round it' {
        $caught = $null
        try { & $module { throw (Get-ToolFailure -Code FileExists -Message 'There is a file.') } } catch { $caught = $_ }
        $caught.Exception.Message | Should -BeExactly 'There is a file.'
        (& $module { param($e) Get-ToolFailureCode -ErrorObject $e } $caught) | Should -BeExactly 'FileExists'
        $wrapped = [System.Exception]::new('outer', $caught.Exception)
        (& $module { param($e) Get-ToolFailureCode -ErrorObject $e } $wrapped) | Should -BeExactly 'FileExists'
        (& $module { param($e) Get-ToolFailureCode -ErrorObject $e } ([System.Exception]::new('plain'))) | Should -BeExactly ''
        (& $module { param($e) @(Get-FailureTypeName -ErrorObject $e) -join ',' } $wrapped) | Should -BeExactly 'Exception,InvalidOperationException'
        { & $module { Get-ToolFailure -Code NoSuchCode -Message 'x' } } | Should -Throw
    }
    It 'gives the code of a snapshot that cannot be read: <Code>' -ForEach @(
        @{ Code = 'SnapshotNotJson'; Text = 'not json at all {' }
        @{ Code = 'SnapshotNotSnapshot'; Text = '{ "hello": "world" }' }
        @{ Code = 'SnapshotIsResults'; Text = '{ "schemaVersion": "1", "results": [ { "Id": "A1" } ] }' }
        @{ Code = 'SnapshotSchema'; Text = '{ "schemaVersion": "999", "sections": { } }' }
    ) {
        $file = Join-Path -Path $TestDrive -ChildPath ("code-$Code.json")
        Set-Content -LiteralPath $file -Value $Text -Encoding UTF8
        $caught = $null
        try { & $module { param($f) Get-SnapshotFromFile -Path $f } $file } catch { $caught = $_ }
        (& $module { param($e) Get-ToolFailureCode -ErrorObject $e } $caught) | Should -BeExactly $Code
    }
    It 'gives the code of a snapshot file that is not there' {
        $caught = $null
        try { & $module { param($f) Get-SnapshotFromFile -Path $f } (Join-Path -Path $TestDrive -ChildPath 'none.json') } catch { $caught = $_ }
        (& $module { param($e) Get-ToolFailureCode -ErrorObject $e } $caught) | Should -BeExactly 'SnapshotNotFound'
    }
    It 'has words for the button <Name>' -ForEach @(
        # A verb, in title case. Three dots only where the button opens a dialog.
        @{ Name = 'ChooseFile'; Words = 'Choose Another File...' }
        @{ Name = 'ChangeFolder'; Words = 'Change Folder...' }
        @{ Name = 'CheckAgain'; Words = 'Check Again' }
        @{ Name = 'SkipMail'; Words = 'Skip the Mail Checks' }
        @{ Name = 'StopAndClose'; Words = 'Stop and Close' }
        @{ Name = 'StopRead'; Words = 'Stop Read' }
        @{ Name = 'KeepReading'; Words = 'Keep Reading' }
    ) {
        (& $module { param($name) Get-UiMessageAction -Name $name } $Name) | Should -BeExactly $Words
    }
    It 'orders the buttons of a sheet, with the default at the far end: <Name>' -ForEach @(
        @{ Name = 'a plain message has OK'; Action = @(); Expected = 'Close:OK'; Default = 'Close' }
        @{ Name = 'a way forward is the default, after Cancel'; Action = @('ChooseFile'); Expected = 'Close:Cancel,ChooseFile:Choose Another File...'; Default = 'ChooseFile' }
        @{ Name = 'a second way stands between'; Action = @('CheckAgain', 'SkipMail'); Expected = 'Close:Cancel,SkipMail:Skip the Mail Checks,CheckAgain:Check Again'; Default = 'CheckAgain' }
        @{ Name = 'stopping a read: the safe answer is the default'; Action = @('StopRead', 'KeepReading'); Expected = 'StopRead:Stop Read,KeepReading:Keep Reading'; Default = 'KeepReading' }
        @{ Name = 'closing during a read: the safe answer is the default'; Action = @('StopAndClose', 'KeepReading'); Expected = 'StopAndClose:Stop and Close,KeepReading:Keep Reading'; Default = 'KeepReading' }
    ) {
        $buttons = @(& $module { param($a) Get-UiMessageButton -Action $a } $Action)
        (@($buttons | ForEach-Object { "$($_.Name):$($_.Label)" }) -join ',') | Should -BeExactly $Expected
        (@($buttons | Where-Object { $_.Default } | ForEach-Object { $_.Name }) -join ',') | Should -BeExactly $Default
        $buttons[-1].Default | Should -BeTrue
        # Never more than the sheet has room for: two actions and the button that closes.
        @($buttons | Where-Object { $_.Name -ne 'Close' }).Count | Should -BeLessThan 3
    }
    It 'refuses a button it does not know' {
        { & $module { Get-UiMessageAction -Name 'DeleteEverything' } } | Should -Throw
    }
    It 'says what to do when a file cannot be opened' {
        $result = & $module { ConvertTo-UiErrorMessage -Message 'The HTML report was not found in C:\out.' -Context Open -Code ReportNotFound }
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
    It 'starts another program in one place only' {
        $files = @(Get-ChildItem -LiteralPath (Get-TestSourceFolder) -Recurse -File | Where-Object { $_.Extension -in @('.ps1', '.psm1') })
        $starts = @($files | Select-String -Pattern '^\s*Start-Process\b')
        $starts | Should -HaveCount 1
        $starts[0].Line.Trim() | Should -BeExactly 'Start-Process -FilePath $target'
        $starts[0].Path | Should -Match 'Open-UiLocalPath\.ps1$'
        @($files | Select-String -Pattern 'Invoke-Item|\bii\b|explorer\.exe|cmd\.exe|ShellExecute|Diagnostics\.Process') | Should -HaveCount 0
    }
    It 'writes to the clipboard in one place only, and never reads it' {
        $files = @(Get-ChildItem -LiteralPath (Get-TestSourceFolder) -Recurse -File | Where-Object { $_.Extension -in @('.ps1', '.psm1') })
        $copies = @($files | Select-String -CaseSensitive -Pattern '\[System\.Windows\.Clipboard\]|\[Windows\.Clipboard\]|Set-Clipboard|Get-Clipboard|clip\.exe')
        $copies | Should -HaveCount 1
        $copies[0].Line.Trim() | Should -BeExactly '[System.Windows.Clipboard]::SetText($Text)'
        $copies[0].Path | Should -Match 'UiWindow\.ps1$'
        # The one line is inside Copy-UiText. Only three functions call that, each for a 'Copy' button.
        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($copies[0].Path, [ref]$tokens, [ref]$errors)
        $functions = @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true))
        (@($functions | Where-Object { $_.Extent.Text -match '\[System\.Windows\.Clipboard\]' } | ForEach-Object { $_.Name }) -join ',') | Should -Be 'Copy-UiText'
        $callers = @($functions | Where-Object { $_.Name -ne 'Copy-UiText' -and $_.Extent.Text -match '\bCopy-UiText\b' } | ForEach-Object { $_.Name } | Sort-Object)
        ($callers -join ',') | Should -Be 'Copy-UiCount,Copy-UiDetail,Copy-UiInstallCommand'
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
        $xamlText = Get-TestXamlText

        function Get-TestScreenText {
            # All the fixed words on one screen.
            param([string]$ScreenName)
            $screen = @($elements | Where-Object { (Get-TestXamlName -Element $_) -eq $ScreenName })[0]
            return (@($screen.SelectNodes('.//*') | ForEach-Object { $_.GetAttribute('Text'); $_.GetAttribute('Content'); $_.GetAttribute('Header') } | Where-Object { $_ -and $_ -notmatch '^\{' }) -join ' ')
        }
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
        $names.Count | Should -BeGreaterThan 60
        # A name inside a template or a row may be used again in another template.
        $outside = @($elements | Where-Object { @($_.SelectNodes('ancestor::*[local-name()="ControlTemplate" or local-name()="DataTemplate"]')).Count -eq 0 } | ForEach-Object { Get-TestXamlName -Element $_ } | Where-Object { $_ })
        @($outside | Group-Object | Where-Object { $_.Count -gt 1 } | ForEach-Object { $_.Name }) | Should -HaveCount 0
    }
    It 'has the controls the app needs' {
        $names = @($elements | ForEach-Object { Get-TestXamlName -Element $_ })
        $needed = @(
            'Toolbar', 'LanguageBox', 'AboutButton'
            'MessagePanel', 'MessageScroll', 'MessageShape', 'MessageTitle', 'MessageAdvice', 'MessageDetailExpander', 'MessageDetailText', 'MessageActionPanel', 'MessageAction1', 'MessageAction2', 'MessageCloseButton'
            'StartPanel', 'ReadButton', 'ReadyShape', 'ReadyText', 'MemoryPanel', 'MemoryText', 'ForgetButton', 'ModuleDetailExpander', 'ModuleDetailText', 'FirstReadNote', 'SetupPanel', 'GraphInstallCommand', 'GraphCopyButton', 'ExchangeInstallCommand', 'ExchangeCopyButton', 'CheckAgainButton', 'SkipExchangeButton'
            'SnapshotButton', 'DefaultFolderNote', 'BrowseButton', 'OutputFolderBox', 'OutputFolderError', 'SyncNote', 'SyncText'
            'OptionsExpander', 'OptionSummaryText', 'SkipExchangeBox', 'OlderSignInBox', 'SkipDnsBox', 'HtmlBox', 'RememberBox', 'MemoryNote', 'TenantIdBox', 'TenantIdError', 'SignInDaysBox', 'SignInDaysError', 'MaxSignInsBox', 'MaxSignInsError', 'DnsServerBox', 'DnsServerError', 'VersionText'
            'RunPanel', 'RunColumn', 'RunTitle', 'RunHelp', 'SignInCard', 'SignInCardText', 'RunNotice', 'RunNoticeTitle', 'RunNoticeText', 'RunNoticeMore', 'CancelNote', 'RunStepCount', 'RunStepText', 'RunProgress', 'RunElapsedText', 'CancelButton', 'RunStepList'
            'Sidebar', 'StartAgainButton', 'TenantName', 'TenantDomain', 'TenantWhen', 'FilterBox', 'HeaderContext', 'SidebarList'
            'ResultTitle', 'ResultCount', 'CopyDetailButton', 'OpenFolderButton', 'OpenReportButton', 'SaveReportButton'
            'ResultPanel', 'SummaryView', 'ResultSummary', 'ResultFirstLook', 'SummaryCounts', 'FirstLookSection', 'FirstLook1', 'FirstLook2', 'FirstLook3', 'FirstLook4', 'FirstLook5', 'CopyCountsButton', 'SaveTargetNote', 'SignedOutNote'
            'ListArea', 'ResultList', 'EmptyListNote', 'DetailScroll', 'DetailPanel', 'DetailContext', 'DetailTitle', 'DetailStatus', 'DetailText', 'DetailNextSection', 'DetailNext', 'DetailConfirmSection', 'DetailConfirm', 'DetailEvidenceSection', 'DetailEvidenceList', 'DetailMethod', 'DetailCis', 'DetailLicence'
            'PathBar', 'PathLock', 'PathFolder', 'OutputPathText', 'CopyDetailNote'
        )
        foreach ($name in $needed) {
            $names | Should -Contain $name
        }
    }
    It 'gives every interactive control an accessible name' {
        $controls.Count | Should -BeGreaterThan 30
        $unnamed = @(
            foreach ($control in $controls) {
                $name = Get-TestXamlName -Element $control
                $hasName = -not [string]::IsNullOrWhiteSpace($control.GetAttribute('AutomationProperties.Name'))
                $hasLabelledBy = -not [string]::IsNullOrWhiteSpace($control.GetAttribute('AutomationProperties.LabeledBy'))
                $text = ''
                if ($control.LocalName -in @('Button', 'ToggleButton', 'RepeatButton', 'CheckBox', 'RadioButton')) { $text = $control.GetAttribute('Content') }
                if ($control.LocalName -eq 'Expander') { $text = $control.GetAttribute('Header') }
                $hasText = (-not [string]::IsNullOrWhiteSpace($text))
                # Words held in an AccessText inside the control, which is how an access key is given to a wrapped label.
                $inner = @($control.SelectNodes('.//*[local-name()="AccessText"]') | Where-Object { -not [string]::IsNullOrWhiteSpace($_.GetAttribute('Text')) })
                if ($inner.Count -gt 0) { $hasText = $true }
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
        $labels.Count | Should -BeGreaterThan 6
        foreach ($label in $labels) {
            $label.GetAttribute('Target') | Should -Match '^\{Binding ElementName=([A-Za-z0-9_]+)\}$'
            $names | Should -Contain ($label.GetAttribute('Target') -replace '^\{Binding ElementName=|\}$', '')
        }
    }
    It 'gives the rows of the lists, of the sidebar and of the summary a name that a screen reader can read' {
        # The rows of the sidebar, of the list of checks and of the list of steps.
        $styles = @($elements | Where-Object { $_.LocalName -eq 'Style' -and @($_.SelectNodes('*[local-name()="Setter"]') | Where-Object { $_.GetAttribute('Property') -eq 'AutomationProperties.Name' -and $_.GetAttribute('Value') -eq '{Binding AccessibleName}' }).Count -eq 1 })
        (@($styles | ForEach-Object { $_.GetAttribute('Key', 'http://schemas.microsoft.com/winfx/2006/xaml') } | Sort-Object) -join ',') | Should -Be 'ListRow,SourceRow,StepRow'
        @($elements | Where-Object { (Get-TestXamlName -Element $_) -eq 'SidebarList' })[0].GetAttribute('ItemContainerStyle') | Should -Be '{StaticResource SourceRow}'
        @($elements | Where-Object { (Get-TestXamlName -Element $_) -eq 'ResultList' })[0].GetAttribute('ItemContainerStyle') | Should -Be '{StaticResource ListRow}'
        $first = @($elements | Where-Object { (Get-TestXamlName -Element $_) -match '^FirstLook\d$' })
        $first | Should -HaveCount 5
        # The rows of 'Look at these first' are buttons, each with the name of its check.
        foreach ($button in $first) {
            $button.GetAttribute('Style') | Should -Be '{StaticResource Button.Row}'
            $button.GetAttribute('AutomationProperties.Name') | Should -Be '{Binding AccessibleName}'
        }
        # The sidebar took the place of the tiles, which were radio buttons.
        @($elements | Where-Object { $_.LocalName -eq 'RadioButton' }) | Should -HaveCount 0
    }
    It 'uses each access key once on the <_>' -ForEach @('StartPanel', 'RunPanel', 'ResultPanel') {
        $screenName = $_
        $screen = @($elements | Where-Object { (Get-TestXamlName -Element $_) -eq $screenName })[0]
        $message = @($elements | Where-Object { (Get-TestXamlName -Element $_) -eq 'MessagePanel' })[0]
        $screen | Should -Not -BeNullOrEmpty
        # The sidebar and the buttons of the toolbar belong to the results screen.
        $around = @()
        if ($screenName -eq 'ResultPanel') {
            $around = @(@($elements | Where-Object { (Get-TestXamlName -Element $_) -eq 'Sidebar' })[0].SelectNodes('.//*')) + @(@($elements | Where-Object { (Get-TestXamlName -Element $_) -eq 'Toolbar' })[0].SelectNodes('.//*'))
            $around.Count | Should -BeGreaterThan 20
        }
        $keys = @(
            foreach ($element in @($screen.SelectNodes('.//*')) + @($message.SelectNodes('.//*')) + $around) {
                $attributeNames = @('Content', 'Header')
                if ($element.LocalName -eq 'AccessText') { $attributeNames = @('Text') }
                foreach ($attributeName in $attributeNames) {
                    $text = [string]$element.GetAttribute($attributeName)
                    $match = [regex]::Match(($text -replace '__', ''), '_(\w)')
                    if ($match.Success) { $match.Groups[1].Value.ToUpperInvariant() }
                }
            }
        )
        $keys.Count | Should -BeGreaterThan 1
        (@($keys | Group-Object | Where-Object { $_.Count -gt 1 } | ForEach-Object { $_.Name }) -join ',') | Should -BeNullOrEmpty
    }
    It 'gives an access key to every button and box on the start screen that is always shown' {
        $text = Get-TestScreenText -ScreenName 'StartPanel'
        foreach ($words in @('_Read', '_Open...', '_Change...', 'Sa_ve the report in', 'Check _Again', 'Tenant _ID or domain', 'Days of sign-in _logs to read', '_Maximum sign-in entries to read', 'DNS _server')) {
            $text | Should -Match ([regex]::Escape($words))
        }
        foreach ($words in @('O_ptions', 'Skip _Exchange Online', 'Use the older sign-in _window for Exchange Online', 'Skip _DNS lookups', 'Also write an _HTML report')) {
            @($elements | Where-Object { $_.LocalName -eq 'AccessText' -and $_.GetAttribute('Text') -eq $words }) | Should -HaveCount 1
        }
    }
    It 'words the box for the older sign-in window as something to try, with no promise' {
        $box = @($elements | Where-Object { (Get-TestXamlName -Element $_) -eq 'OlderSignInBox' })
        $box | Should -HaveCount 1
        $box[0].GetAttribute('IsChecked') | Should -Not -Be 'True'
        $second = @($box[0].SelectNodes('.//*[local-name()="TextBlock"]'))
        $second | Should -HaveCount 1
        $second[0].GetAttribute('Text') | Should -BeExactly 'Something to try if the Exchange Online sign-in window closes by itself. It is not known to help.'
        $box[0].GetAttribute('AutomationProperties.Name') | Should -Match 'It is not known to help\.$'
        # It stands under the box it belongs with.
        $names = @($elements | ForEach-Object { Get-TestXamlName -Element $_ } | Where-Object { $_ -match 'Box$' })
        [array]::IndexOf($names, 'OlderSignInBox') | Should -Be ([array]::IndexOf($names, 'SkipExchangeBox') + 1)
    }
    It 'has a lasting notice on the running screen, hidden until it is needed, that a screen reader hears' {
        $notice = @($elements | Where-Object { (Get-TestXamlName -Element $_) -eq 'RunNotice' })
        $notice | Should -HaveCount 1
        $notice[0].GetAttribute('Visibility') | Should -Be 'Collapsed'
        $title = @($elements | Where-Object { (Get-TestXamlName -Element $_) -eq 'RunNoticeTitle' })
        $title[0].GetAttribute('AutomationProperties.LiveSetting') | Should -Be 'Assertive'
        # Not by colour alone: it has a shape.
        @($notice[0].SelectNodes('.//*[local-name()="Path"]')) | Should -HaveCount 1
    }
    It 'has a default button on the start screen and a cancel button on the running screen' {
        (@($elements | Where-Object { $_.GetAttribute('IsDefault') -eq 'True' } | ForEach-Object { Get-TestXamlName -Element $_ }) -join ',') | Should -Be 'ReadButton'
        # Escape presses no button by itself. The window code decides what Escape does.
        (@($elements | Where-Object { $_.GetAttribute('IsCancel') -eq 'True' } | ForEach-Object { Get-TestXamlName -Element $_ }) -join ',') | Should -Be ''
    }
    It 'has one toolbar at the top of every screen, and says on the start screen that the app only reads' {
        # The toolbar is the first row of the window, above the three screens. The row
        # between is for the line that stands in for the sidebar in a narrow window.
        # A message is a sheet that lies over all of it.
        # All of them are in the second column: the first is the sidebar of the results.
        $toolbar = @($elements | Where-Object { (Get-TestXamlName -Element $_) -eq 'Toolbar' })
        $toolbar | Should -HaveCount 1
        $toolbar[0].GetAttribute('Grid.Row') | Should -Be '0'
        $toolbar[0].GetAttribute('Grid.Column') | Should -Be '1'
        foreach ($sheetName in @('MessagePanel', 'AboutPanel')) {
            $sheet = @($elements | Where-Object { (Get-TestXamlName -Element $_) -eq $sheetName })[0]
            $sheet.GetAttribute('Grid.Row') | Should -Be '0'
            $sheet.GetAttribute('Grid.RowSpan') | Should -Be '3'
            $sheet.GetAttribute('Grid.ColumnSpan') | Should -Be '2'
        }
        foreach ($screenName in @('StartPanel', 'RunPanel', 'ResultPanel')) {
            $screen = @($elements | Where-Object { (Get-TestXamlName -Element $_) -eq $screenName })[0]
            $screen.GetAttribute('Grid.Row') | Should -Be '2'
            $screen.GetAttribute('Grid.Column') | Should -Be '1'
        }
        # It leads with the mark and whose app this is, and ends with the language and the way to About.
        # Between them, on the results screen only: what the list shows, Copy, and the report.
        $inside = @($toolbar[0].SelectNodes('.//*') | ForEach-Object { Get-TestXamlName -Element $_ } | Where-Object { $_ })
        ($inside -join ',') | Should -Be 'ResultTitle,ResultCount,CopyDetailButton,OpenFolderButton,OpenReportButton,SaveReportButton,LanguageBox,AboutButton'
        $toolbar[0].GetAttribute('Tag') | Should -Be 'Start'
        @($toolbar[0].SelectNodes('.//*[local-name()="ContentControl"]')) | Should -HaveCount 1
        @($toolbar[0].SelectNodes('.//*[local-name()="TextBlock"]') | Where-Object { $_.GetAttribute('Text') -ceq 'Nexa Core Security' }) | Should -HaveCount 1
        # The pill that said 'Read-only' is gone. The start screen says it in a sentence.
        @($elements | Where-Object { $_.GetAttribute('Text') -ceq 'Read-only' }) | Should -HaveCount 0
        (Get-TestScreenText -ScreenName 'StartPanel') | Should -Match 'The app only reads\.'
        @($elements | Where-Object { $_.GetAttribute('Text') -ceq 'Microsoft 365 Checklist Reader' }) | Should -HaveCount 1
    }
    It 'tells the person to keep the report private, on the start screen and on the results screen' {
        foreach ($screenName in @('StartPanel', 'ResultPanel')) {
            $text = Get-TestScreenText -ScreenName $screenName
            $text | Should -Match '(The report|It) names administrators, mailboxes and apps'
            $text | Should -Match '(?i)keep it private'
            $text | Should -Match 'A passing report does not mean that (a|the) tenant is secure'
        }
    }
    It 'says that it only reads, that it never sees the password, and that a sign-in window must be closed by the person' {
        $start = Get-TestScreenText -ScreenName 'StartPanel'
        $start | Should -Match 'The app only reads'
        $start | Should -Match 'Nothing in the tenant is created, changed or removed'
        $start | Should -Match 'never sees or stores your password'
        $start | Should -Match 'The report stays on this computer and is sent nowhere'
        $start | Should -Match 'No sign-in, and nothing is written\.'
        $run = Get-TestScreenText -ScreenName 'RunPanel'
        $run | Should -Match 'You sign in to Microsoft, not to this app'
        $run | Should -Match 'look behind this window or on the taskbar'
        $run | Should -Match 'you must close that window yourself'
    }
    It 'shows a message as a sheet over a scrim, with its buttons at the far end' {
        $sheet = @($elements | Where-Object { (Get-TestXamlName -Element $_) -eq 'MessagePanel' })[0]
        $sheet.GetAttribute('Style') | Should -Be '{StaticResource Sheet}'
        $sheet.GetAttribute('Visibility') | Should -Be 'Collapsed'
        # The Tab key stays inside the sheet.
        $sheet.GetAttribute('KeyboardNavigation.TabNavigation') | Should -Be 'Cycle'
        @($sheet.SelectNodes('*[local-name()="Border"]') | Where-Object { $_.GetAttribute('Style') -eq '{StaticResource Scrim}' }) | Should -HaveCount 1
        @($sheet.SelectNodes('.//*[local-name()="Border"]') | Where-Object { $_.GetAttribute('Style') -eq '{StaticResource SheetSurface}' }) | Should -HaveCount 1
        # A long message scrolls inside the sheet. The buttons are outside what scrolls.
        $scroll = @($sheet.SelectNodes('.//*[local-name()="ScrollViewer"]'))
        $scroll | Should -HaveCount 1
        (Get-TestXamlName -Element $scroll[0]) | Should -Be 'MessageScroll'
        $inside = @($scroll[0].SelectNodes('.//*') | ForEach-Object { Get-TestXamlName -Element $_ } | Where-Object { $_ })
        ($inside -join ',') | Should -Be 'MessageShape,MessageTitle,MessageAdvice,MessageDetailExpander,MessageDetailText'
        @($scroll[0].SelectNodes('.//*[local-name()="Button"]')) | Should -HaveCount 0
        # Its only buttons: two for an action and the one that closes it. The first in the
        # file is the default, and the panel runs against the window, so that the default
        # stands at the far edge and a row that breaks starts there too.
        $panel = @($sheet.SelectNodes('.//*[local-name()="WrapPanel"]'))
        $panel | Should -HaveCount 1
        (Get-TestXamlName -Element $panel[0]) | Should -Be 'MessageActionPanel'
        $buttons = @($sheet.SelectNodes('.//*[local-name()="Button"]'))
        (@($buttons | ForEach-Object { Get-TestXamlName -Element $_ }) -join ',') | Should -Be 'MessageAction1,MessageAction2,MessageCloseButton'
        foreach ($button in $buttons) {
            [object]::ReferenceEquals($button.ParentNode, $panel[0]) | Should -BeTrue
            $button.GetAttribute('FlowDirection') | Should -Be '{Binding FlowDirection, ElementName=MessagePanel}'
        }
        $flow = @($panel[0].SelectNodes('*[local-name()="WrapPanel.Style"]/*[local-name()="Style"]/*[local-name()="Setter"]') | Where-Object { $_.GetAttribute('Property') -eq 'FlowDirection' })
        $flow[0].GetAttribute('Value') | Should -Be 'RightToLeft'
        $turned = @($panel[0].SelectNodes('.//*[local-name()="DataTrigger"]'))
        $turned | Should -HaveCount 1
        $turned[0].GetAttribute('Binding') | Should -Be '{Binding FlowDirection, ElementName=MessagePanel}'
        $turned[0].GetAttribute('Value') | Should -Be 'RightToLeft'
        @($turned[0].SelectNodes('*[local-name()="Setter"]'))[0].GetAttribute('Value') | Should -Be 'LeftToRight'
        # The title takes no focus: the focus starts on the default button.
        @($elements | Where-Object { (Get-TestXamlName -Element $_) -eq 'MessageTitle' })[0].GetAttribute('Focusable') | Should -BeNullOrEmpty
    }
    It 'tells a screen reader about a new step, a new message and a field problem' {
        foreach ($name in @('RunStepText', 'ReadyText', 'OutputFolderError', 'TenantIdError', 'SignInDaysError', 'MaxSignInsError', 'DnsServerError')) {
            $element = @($elements | Where-Object { (Get-TestXamlName -Element $_) -eq $name })[0]
            $element.GetAttribute('AutomationProperties.LiveSetting') | Should -Be 'Polite'
        }
        @($elements | Where-Object { (Get-TestXamlName -Element $_) -eq 'MessageTitle' })[0].GetAttribute('AutomationProperties.LiveSetting') | Should -Be 'Assertive'
        # The time so far changes every second. It must not be read out each time.
        @($elements | Where-Object { (Get-TestXamlName -Element $_) -eq 'RunElapsedText' })[0].GetAttribute('AutomationProperties.LiveSetting') | Should -BeNullOrEmpty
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
        $files = @(Get-ChildItem -LiteralPath (Get-TestSourceFolder) -Recurse -File | Where-Object { $_.Extension -in @('.ps1', '.psm1') }) + @(Get-ChildItem -LiteralPath (Join-Path -Path (Get-TestRepositoryRoot) -ChildPath 'tools') -Recurse -File -Filter '*.ps1')
        foreach ($file in $files) {
            Get-TestInstallCall -Path $file.FullName | Should -BeNullOrEmpty -Because $file.FullName
        }
    }
    It 'allows the one script that tests two modules to save them, in two exact calls, and refuses <Case>' -ForEach @(
        @{ Case = 'nothing else in that script'; File = 'tools\Test-ModulePair.ps1'; Name = "'ExchangeOnlineManagement'"; Rest = '-RequiredVersion $exchange -Repository PSGallery -Path $folder'; Refused = 0 }
        @{ Case = 'the same name in the app'; File = 'src\M365ChecklistReader\Private\Test-ModulePair.ps1'; Name = "'ExchangeOnlineManagement'"; Rest = '-RequiredVersion $exchange -Repository PSGallery -Path $folder'; Refused = 1 }
        @{ Case = 'the same name in a folder under tools'; File = 'tools\other\Test-ModulePair.ps1'; Name = "'ExchangeOnlineManagement'"; Rest = '-RequiredVersion $exchange -Repository PSGallery -Path $folder'; Refused = 1 }
        @{ Case = 'the same name in another repository'; File = '..\elsewhere\tools\Test-ModulePair.ps1'; Name = "'ExchangeOnlineManagement'"; Rest = '-RequiredVersion $exchange -Repository PSGallery -Path $folder'; Refused = 1 }
        @{ Case = 'another script in tools'; File = 'tools\Invoke-LocalCheck.ps1'; Name = "'ExchangeOnlineManagement'"; Rest = '-RequiredVersion $exchange -Repository PSGallery -Path $folder'; Refused = 1 }
        @{ Case = 'another module'; File = 'tools\Test-ModulePair.ps1'; Name = "'Another.Module'"; Rest = '-RequiredVersion $exchange -Repository PSGallery -Path $folder'; Refused = 1 }
        @{ Case = 'a module name from a variable'; File = 'tools\Test-ModulePair.ps1'; Name = '$name'; Rest = '-RequiredVersion $exchange -Repository PSGallery -Path $folder'; Refused = 1 }
        @{ Case = 'the version of the other module'; File = 'tools\Test-ModulePair.ps1'; Name = "'ExchangeOnlineManagement'"; Rest = '-RequiredVersion $graph -Repository PSGallery -Path $folder'; Refused = 1 }
        @{ Case = 'another repository of modules'; File = 'tools\Test-ModulePair.ps1'; Name = "'ExchangeOnlineManagement'"; Rest = '-RequiredVersion $exchange -Repository Other -Path $folder'; Refused = 1 }
        @{ Case = 'another path'; File = 'tools\Test-ModulePair.ps1'; Name = "'ExchangeOnlineManagement'"; Rest = '-RequiredVersion $exchange -Repository PSGallery -Path $HOME'; Refused = 1 }
        @{ Case = 'one more switch'; File = 'tools\Test-ModulePair.ps1'; Name = "'ExchangeOnlineManagement'"; Rest = '-RequiredVersion $exchange -Repository PSGallery -Path $folder -Force'; Refused = 1 }
    ) {
        # The text is only read. Nothing here is run or written to the path.
        $path = Join-Path -Path (Get-TestRepositoryRoot) -ChildPath $File
        @(Get-TestInstallCall -Path $path -Text "Save-Module -Name $Name $Rest") | Should -HaveCount $Refused
        foreach ($command in @('Install-Module', 'Update-Module', 'Save-PSResource', 'PowerShellGet\Save-Module', 'inmo', 'Set-ExecutionPolicy', 'Set-PSRepository')) {
            @(Get-TestInstallCall -Path $path -Text "$command -Name $Name $Rest") | Should -HaveCount 1 -Because $command
        }
    }
    It 'signs out only through the tool, never in the window code' {
        foreach ($file in @(Get-ChildItem -LiteralPath (Get-TestUiFolder) -File -Filter '*.ps1')) {
            (Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8) | Should -Not -Match '(?m)^\s*(Disconnect|Connect)-'
        }
    }
    It 'opens a saved snapshot on the summary, lists the 24 results and filters them from the sidebar' -Skip:$NoWpf {
        $output = Join-Path -Path $TestDrive -ChildPath 'window-output'
        # A copy, as a person would have it. The file in the tests folder is the example.
        $fixture = Join-Path -Path $TestDrive -ChildPath 'snapshot.json'
        Copy-Item -LiteralPath (Join-Path -Path $PSScriptRoot -ChildPath 'fixtures\poor-tenant.json') -Destination $fixture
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
                    $suggested = [string]$control.OutputFolderBox.Text
                    $control.OutputFolderBox.Text = $OutputFolder
                    # The same function the 'Open a saved snapshot' button calls, once a file is chosen.
                    Invoke-UiOpenSnapshot -Path $Snapshot
                    $startedOffThread = ($state.Screen -eq 'Run' -and $null -ne $state.Run)
                    $stepsShown = @($control.RunStepList.ItemsSource).Count
                    $signInCard = [string]$control.SignInCard.Visibility
                    $deadline = (Get-Date).AddSeconds(120)
                    while ($state.Screen -ne 'Result' -and $control.MessagePanel.Visibility -ne 'Visible' -and (Get-Date) -lt $deadline) {
                        # Let the window's thread do its work, as it does when the window is open.
                        $frame = [System.Windows.Threading.DispatcherFrame]::new()
                        $stop = [System.Windows.Threading.DispatcherOperationCallback] { param($f) $f.Continue = $false; $null }
                        [void][System.Windows.Threading.Dispatcher]::CurrentDispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::Background, $stop, $frame)
                        [System.Windows.Threading.Dispatcher]::PushFrame($frame)
                        Start-Sleep -Milliseconds 50
                    }
                    # What the screen shows first: the summary, with the focus on its sentence.
                    $window.UpdateLayout()
                    $view = { "$($control.SummaryView.Visibility),$($control.ListArea.Visibility),$($control.DetailScroll.Visibility),$($control.EmptyListNote.Visibility)" }
                    $first = [pscustomobject]@{
                        Filter   = [string]$state.Filter
                        Chosen   = [string]$control.SidebarList.SelectedItem.Status
                        View     = (& $view)
                        Sidebar  = [string]$control.Sidebar.Visibility
                        Toolbar  = [string]$control.Toolbar.Tag
                        Title    = "$($control.ResultTitle.Text)|$($control.ResultCount.Text)"
                        Copy     = [bool]$control.CopyDetailButton.IsEnabled
                        Counts   = (@($control.SummaryCounts.ItemsSource | ForEach-Object { "$($_.Status)=$($_.CountText)" }) -join ',')
                        Looks    = (@(Get-UiFirstLookButton | Where-Object { $_.Visibility -eq 'Visible' } | ForEach-Object { [string]$_.DataContext.Number }) -join ',')
                        LookName = [string][System.Windows.Automation.AutomationProperties]::GetName($control.FirstLook1)
                        Tenant   = "$($control.TenantName.Text)|$($control.TenantDomain.Text)|$($control.TenantWhen.Text)"
                        Default  = (@($control.ReadButton, $control.SaveReportButton, $control.OpenReportButton, $control.OpenFolderButton | Where-Object { $_.IsDefault }).Count)
                        Main     = (@($control.SaveReportButton, $control.OpenReportButton, $control.OpenFolderButton | Where-Object { $_.Visibility -eq 'Visible' -and $_.Style -eq $window.FindResource('Button.Prominent.Small') } | ForEach-Object { $_.Name }) -join ',')
                        Lock     = "$($control.PathLock.Visibility),$($control.PathFolder.Visibility)"
                    }
                    # The second row of the sidebar is every check.
                    $tiles = (@($control.SidebarList.ItemsSource | ForEach-Object { "$($_.Status)=$($_.Count):$([int][bool]$_.Muted)" }) -join ',')
                    $control.SidebarList.SelectedIndex = 1
                    $allRows = $control.ResultList.Items.Count
                    $allView = (& $view)
                    $allTitle = "$($control.ResultTitle.Text)|$($control.ResultCount.Text)"
                    $allFirst = "$($control.ResultList.SelectedIndex):$($control.DetailContext.Text):$($control.DetailTitle.Text)"
                    $allCopy = [bool]$control.CopyDetailButton.IsEnabled
                    $allPopUp = [string]$control.FilterBox.SelectedItem.Name
                    $listName = [string][System.Windows.Automation.AutomationProperties]::GetName($control.ResultList)
                    # The pop-up button of a narrow window chooses as the sidebar does.
                    $control.FilterBox.SelectedIndex = 2
                    $failRows = $control.ResultList.Items.Count
                    $failOnly = (@($control.ResultList.Items | Where-Object { $_.Status -ne 'Fail' }).Count -eq 0)
                    $failSelected = [string]$control.DetailTitle.Text
                    $failSidebar = [string]$control.SidebarList.SelectedItem.Status
                    # A status that no check has can be chosen, and says so in one sentence.
                    Select-UiFilter -Status Pass
                    $emptyView = (& $view)
                    $emptyCopy = [bool]$control.CopyDetailButton.IsEnabled
                    $emptyTitle = "$($control.ResultTitle.Text)|$($control.ResultCount.Text)"
                    # A row of 'Look at these first' shows its check in the list of all checks.
                    Select-UiFilter -Status Summary
                    Show-UiCheck -Id ([string]$control.FirstLook2.DataContext.Id)
                    $window.UpdateLayout()
                    $shown = "$($state.Filter):$($control.ResultList.SelectedIndex):$($control.ResultList.SelectedItem.Id -eq $control.FirstLook2.DataContext.Id):$(& $view)"
                    $control.SidebarList.SelectedIndex = 1
                    [pscustomobject]@{
                        First            = $first
                        AllView          = $allView
                        AllTitle         = $allTitle
                        AllFirst         = $allFirst
                        AllCopy          = $allCopy
                        AllPopUp         = $allPopUp
                        ListName         = $listName
                        FailSidebar      = $failSidebar
                        EmptyView        = $emptyView
                        EmptyCopy        = $emptyCopy
                        EmptyTitle       = $emptyTitle
                        Shown            = $shown
                        Title            = [string]$window.Title
                        DefaultButton    = $startFocus
                        Suggested        = $suggested
                        StartedOffThread = $startedOffThread
                        StepsShown       = $stepsShown
                        SignInCard       = $signInCard
                        Screen           = [string]$state.Screen
                        Message          = "$($control.MessageTitle.Text) $($control.MessageDetailText.Text)"
                        Rows             = $allRows
                        RowsAgain        = $control.ResultList.Items.Count
                        Tiles            = $tiles
                        FailRows         = $failRows
                        FailOnly         = $failOnly
                        FailSelected     = $failSelected
                        Summary          = [string]$control.ResultSummary.Text
                        Selected         = [string]$control.DetailTitle.Text
                        Heading          = [string]$control.HeaderContext.Text
                        ReportButton     = [string]$control.OpenReportButton.Visibility
                        SavedTo          = [string]$control.OutputPathText.Text
                        SignedOutNote    = [string]$control.SignedOutNote.Visibility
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
        $result[0].DefaultButton | Should -BeTrue
        $result[0].Suggested | Should -Match 'M365 Checklist Reader\\\d{4}-\d{2}-\d{2} \d{4}'
        $result[0].StartedOffThread | Should -BeTrue
        # Loading and evaluating. Nothing is written, so there is no third step.
        $result[0].StepsShown | Should -Be 2
        $result[0].SignInCard | Should -Be 'Collapsed'
        $result[0].Screen | Should -Be 'Result'
        $result[0].Rows | Should -Be 24
        $result[0].RowsAgain | Should -Be 24
        # The screen lands on the summary: no list yet, and nothing to copy.
        $first = $result[0].First
        $first.Filter | Should -Be 'Summary'
        $first.Chosen | Should -Be 'Summary'
        $first.View | Should -Be 'Visible,Collapsed,Collapsed,Collapsed'
        $first.Sidebar | Should -Be 'Visible'
        $first.Toolbar | Should -Be 'Result'
        $first.Title | Should -Be 'Summary|24 checks'
        $first.Copy | Should -BeFalse
        $first.Counts | Should -Be 'Fail=9,Warning=6,NotAvailable=1,Manual=8'
        $first.Looks | Should -Be '5,1,7,16,2'
        $first.LookName | Should -Be 'Check 5. Multi-factor sign-in is required for everyone. Status: Fail.'
        $first.Tenant | Should -Match '^.?Example Supplies Ltd.?\|.?example\.org.?\|Read on 30 November 2026'
        # No button of the results screen is pressed by Enter, and one is the main action.
        $first.Default | Should -Be 0
        $first.Main | Should -Be 'SaveReportButton'
        $first.Lock | Should -Be 'Visible,Collapsed'
        # A status with no check is muted, and stays in the sidebar.
        $result[0].Tiles | Should -Be 'Summary=24:0,All=24:0,Fail=9:0,Warning=6:0,Error=0:1,NotAvailable=1:0,Manual=8:0,Pass=0:1'
        $result[0].AllView | Should -Be 'Collapsed,Visible,Visible,Collapsed'
        $result[0].AllTitle | Should -Be 'All checks|24 checks, most urgent first'
        # The first check is chosen, so the detail is never empty.
        $result[0].AllFirst | Should -Be "0:Check 5 $([char]0xB7) Accounts and sign-in:Multi-factor sign-in is required for everyone."
        $result[0].AllCopy | Should -BeTrue
        $result[0].AllPopUp | Should -Be 'All (24)'
        $result[0].ListName | Should -Be 'All checks'
        $result[0].FailRows | Should -Be 9
        $result[0].FailOnly | Should -BeTrue
        $result[0].FailSelected | Should -Not -BeNullOrEmpty
        $result[0].FailSidebar | Should -Be 'Fail'
        $result[0].EmptyView | Should -Be 'Collapsed,Collapsed,Collapsed,Visible'
        $result[0].EmptyCopy | Should -BeFalse
        $result[0].EmptyTitle | Should -Be 'Pass|0 checks'
        $result[0].Shown | Should -Be 'All:1:True:Collapsed,Visible,Visible,Collapsed'
        $result[0].Summary | Should -Be '9 checks failed, 6 need a look, 1 could not be read and 8 need a person to check.'
        # The check that a row of the summary showed stays chosen, and its title has no number.
        $result[0].Selected | Should -Be 'Everyone with full admin rights is listed, and cut to the people who should hold them.'
        $result[0].Heading | Should -Match 'Example Supplies Ltd'
        # Looking at a snapshot writes nothing, so there is no report to open yet.
        $result[0].ReportButton | Should -Be 'Collapsed'
        $result[0].SavedTo | Should -Be "Opened from $fixture. Nothing has been written."
        $result[0].OutputPath | Should -Be ''
        # Nobody signed in, so there is nothing to sign out of.
        $result[0].SignedOutNote | Should -Be 'Collapsed'
        Test-Path -LiteralPath $output | Should -BeFalse
    }
    It 'shows a message with a way forward when the file is not a snapshot, and leaves no folder behind' -Skip:$NoWpf {
        $output = Join-Path -Path $TestDrive -ChildPath 'window-bad-output'
        $bad = Join-Path -Path $TestDrive -ChildPath 'window-not-a-snapshot.json'
        Set-Content -LiteralPath $bad -Value '{ "hello": "world" }' -Encoding UTF8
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
                    $control.OutputFolderBox.Text = $OutputFolder
                    Invoke-UiOpenSnapshot -Path $Snapshot
                    $deadline = (Get-Date).AddSeconds(120)
                    while ($state.Screen -ne 'Result' -and $control.MessagePanel.Visibility -ne 'Visible' -and (Get-Date) -lt $deadline) {
                        $frame = [System.Windows.Threading.DispatcherFrame]::new()
                        $stop = [System.Windows.Threading.DispatcherOperationCallback] { param($f) $f.Continue = $false; $null }
                        [void][System.Windows.Threading.Dispatcher]::CurrentDispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::Background, $stop, $frame)
                        [System.Windows.Threading.Dispatcher]::PushFrame($frame)
                        Start-Sleep -Milliseconds 50
                    }
                    [pscustomobject]@{
                        Screen  = [string]$state.Screen
                        Message = [string]$control.MessagePanel.Visibility
                        Title   = [string]$control.MessageTitle.Text
                        Advice  = [string]$control.MessageAdvice.Text
                        Action  = [string]$control.MessageAction1.Content
                        Close   = [string]$control.MessageCloseButton.Content
                        Default = [string](Get-UiMessageDefaultButton).Tag
                        StartUnder = [bool]$control.StartPanel.IsEnabled
                        Action1 = [string]$control.MessageAction1.Visibility
                        Action2 = [string]$control.MessageAction2.Visibility
                        Detail  = [string]$control.MessageDetailText.Text
                    }
                }
                finally {
                    $window.Close()
                    Close-UiSession
                }
            } $Snapshot $OutputFolder
        }.ToString()

        $result = @(Invoke-TestStaScript -Script $script -ArgumentList @((Get-TestModuleManifest), $bad, $output))
        $result | Should -HaveCount 1
        $result[0].Screen | Should -Be 'Start'
        $result[0].Message | Should -Be 'Visible'
        $result[0].Title | Should -Be 'That file is not a snapshot this app can read'
        $result[0].Advice | Should -Match 'snapshot\.json'
        # The way forward is the default button, at the far end, after Cancel.
        $result[0].Action | Should -Be 'Choose Another File...'
        $result[0].Close | Should -Be 'Cancel'
        $result[0].Default | Should -Be 'ChooseFile'
        $result[0].StartUnder | Should -BeFalse
        $result[0].Action1 | Should -Be 'Visible'
        $result[0].Action2 | Should -Be 'Collapsed'
        $result[0].Detail | Should -Match 'not a snapshot'
        Test-Path -LiteralPath $output | Should -BeFalse
    }
    It 'takes its colours from Windows in high-contrast mode, and puts its own back afterwards' -Skip:$NoWpf {
        $script = {
            param($Manifest)
            $ErrorActionPreference = 'Stop'
            Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml, System.Windows.Forms
            Import-Module $Manifest -Force
            & (Get-Module -Name M365ChecklistReader) {
                $window = Initialize-UiWindow
                try {
                    $resource = $window.Resources
                    Show-UiTheme -HighContrast $true
                    $high = @(
                        foreach ($name in (Get-UiHighContrastMap).Keys) {
                            $wanted = [System.Windows.SystemColors].GetProperty("$((Get-UiHighContrastMap)[$name])Brush").GetValue($null, $null)
                            if (-not [object]::ReferenceEquals($resource[$name], $wanted)) { $name }
                        }
                    )
                    $edgeHigh = [string]$resource['Edge.Chosen']
                    Show-UiTheme -HighContrast $false
                    $light = @(
                        foreach ($name in (Get-UiPalette).Keys) {
                            if ([string]$resource[$name].Color -ne ('#FF' + (Get-UiPalette)[$name].Substring(1))) { $name }
                        }
                    )
                    [pscustomobject]@{ NotFromWindows = ($high -join ','); NotPutBack = ($light -join ','); EdgeHigh = $edgeHigh; EdgeLight = [string]$resource['Edge.Chosen'] }
                }
                finally {
                    $window.Close()
                    Close-UiSession
                }
            }
        }.ToString()

        $result = @(Invoke-TestStaScript -Script $script -ArgumentList @((Get-TestModuleManifest)))
        $result | Should -HaveCount 1
        $result[0].NotFromWindows | Should -BeNullOrEmpty
        $result[0].NotPutBack | Should -BeNullOrEmpty
        # Every surface has the one window colour there, so the chosen row of the
        # sidebar is told by an edge, which goes again in the light theme.
        $result[0].EdgeHigh | Should -Be '2,2,2,2'
        $result[0].EdgeLight | Should -Be '0,0,0,0'
    }
    It 'gives the chosen row of the sidebar an edge that only high-contrast mode draws' {
        $text = Get-TestXamlText
        $text | Should -Match '<Thickness x:Key="Edge\.Chosen">0</Thickness>'
        $text | Should -Match '(?s)<Style x:Key="SourceRow".*?<Trigger Property="IsSelected" Value="True">.*?<Setter TargetName="Back" Property="BorderThickness" Value="\{DynamicResource Edge\.Chosen\}"/>'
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
    It 'uses Windows PowerShell, and PowerShell 7 only when the Microsoft Graph module is found there alone' {
        $default = $launcherText.IndexOf('set "PSEXE=%PS5EXE%"')
        $lookFor7 = $launcherText.IndexOf('if not exist "%PS7EXE%" goto run')
        $checkWindows = $launcherText.IndexOf('"%PS5EXE%" -NoProfile -Command "%FINDGRAPH%"')
        $checkSeven = $launcherText.IndexOf('"%PS7EXE%" -NoProfile -Command "%FINDGRAPH%"')
        $useSeven = $launcherText.IndexOf('set "PSEXE=%PS7EXE%"')
        $run = $launcherText.IndexOf('"%PSEXE%" -NoProfile')
        $default | Should -BeGreaterThan 0
        $lookFor7 | Should -BeGreaterThan $default
        $checkWindows | Should -BeGreaterThan $lookFor7
        $checkSeven | Should -BeGreaterThan $checkWindows
        $useSeven | Should -BeGreaterThan $checkSeven
        $run | Should -BeGreaterThan $useSeven
        ([regex]::Matches($launcherText, 'set "PSEXE=')).Count | Should -Be 2
        # The check only looks for the module. It loads and installs nothing.
        $launcherText | Should -Match 'Get-Module -ListAvailable -Name Microsoft\.Graph\.Authentication'
    }
    It 'starts every program by its full path, never by a bare name' {
        # A bare name is looked for in the current folder first.
        $launcherText | Should -Match 'set "PS5EXE=%SystemRoot%\\System32\\WindowsPowerShell\\v1\.0\\powershell\.exe"'
        $launcherText | Should -Match 'set "PS7EXE=%ProgramFiles%\\PowerShell\\7\\pwsh\.exe"'
        $launcherText | Should -Match 'set "CMDEXE=%SystemRoot%\\System32\\cmd\.exe"'
        $code = @($launcherText -split "\r?\n" | Where-Object { $_ -notmatch '^\s*(rem|echo|set|title|if not exist|if /i|goto|:|setlocal|endlocal|exit|pause|@echo)\b' -and $_.Trim() -ne '' -and $_ -notmatch '^\s*:' })
        foreach ($line in $code) {
            $line | Should -Match '^(if (not )?errorlevel \d+ (if not errorlevel \d+ )?goto \w+|start "[^"]+" (/min )?"%CMDEXE%" |"%(PS5EXE|PS7EXE|PSEXE)%" )'
        }
        $launcherText | Should -Not -Match '(?im)^\s*(powershell|pwsh|where|cmd)(\.exe)?\s'
        $launcherText | Should -Not -Match '(?i)%ComSpec%'
        $launcherText | Should -Not -Match '(?im)^\s*call\b'
    }
    It 'starts its console window minimised, after checking that the app files are there' {
        $check = $launcherText.IndexOf('if not exist "%APPSCRIPT%" goto missing')
        $again = $launcherText.IndexOf('start "Microsoft 365 Checklist Reader console" /min')
        $check | Should -BeGreaterThan 0
        $again | Should -BeGreaterThan $check
        $launcherText | Should -Match 'if /i "%~1"=="/minimised" goto minimised'
        # The path of the launcher is handed on in a variable, not written into the command.
        $launcherText | Should -Match 'set "M365READER_SELF=%~f0"'
        $launcherText | Should -Match '/c ""%%M365READER_SELF%%" /minimised"'
    }
    It 'has no path inside a bracketed block' {
        # A bracket in a folder name ends a block early. "main (1)" is such a name.
        $launcherText | Should -Not -Match '(?m)\($'
        $launcherText | Should -Not -Match '(?m)^\s*\)'
    }
    It 'keeps the console open with the message when the app stops because of a problem' {
        $launcherText | Should -Match '(?s)if not errorlevel 1 goto done.*:told.*The app stopped because of a problem.*pause.*exit /b 1'
        (Get-Content -LiteralPath $startScript -Raw) | Should -Match 'MessageBox'
    }
    It 'opens a console that can be seen when nobody has seen the reason yet' {
        # The first console is minimised. A problem there must not be silent.
        $text = Get-Content -LiteralPath $startScript -Raw
        $text | Should -Match '(?s)MessageBox\]::Show\(.*catch \{.*exit 1\s+\}.*exit 10'
        $skip = $launcherText.IndexOf('if errorlevel 10 if not errorlevel 11 goto told')
        $visible = $launcherText.IndexOf('start "Microsoft 365 Checklist Reader could not start" "%CMDEXE%" /k')
        $told = $launcherText.IndexOf(':told')
        $skip | Should -BeGreaterThan 0
        $visible | Should -BeGreaterThan $skip
        $told | Should -BeGreaterThan $visible
        $launcherText | Should -Not -Match 'start "Microsoft 365 Checklist Reader could not start" /min'
        $launcherText | Should -Match 'It is minimised on the taskbar'
    }
    It 'runs the app script from a folder named <_>' -Skip:($NoWpf -or -not (Test-Path -LiteralPath (Join-Path -Path ([string]$env:SystemRoot) -ChildPath 'System32\cmd.exe'))) -ForEach @(
        'plain', 'with space', 'a & b', 'main (1)', '100% ready!', 'caret ^ here', "it's", 'a,b;c=d'
    ) {
        # A copy of the launcher, with a stand-in for the app script that only writes
        # a marker file. No window opens and nothing is read. The launcher is started
        # the way a double-click starts it.
        $folder = Join-Path -Path $TestDrive -ChildPath $_
        New-Item -ItemType Directory -Path (Join-Path -Path $folder -ChildPath 'tools') -Force | Out-Null
        Copy-Item -LiteralPath $launcher -Destination $folder
        $marker = Join-Path -Path $folder -ChildPath 'started.txt'
        Set-Content -LiteralPath (Join-Path -Path $folder -ChildPath 'tools\Start-M365ChecklistReaderApp.ps1') -Value 'Set-Content -LiteralPath (Join-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -ChildPath ''started.txt'') -Value $PSScriptRoot; exit 0' -Encoding ASCII
        Start-Process -FilePath (Join-Path -Path $folder -ChildPath 'Start-M365ChecklistReader.cmd') -WorkingDirectory $folder -WindowStyle Hidden
        for ($try = 0; $try -lt 240 -and -not (Test-Path -LiteralPath $marker); $try++) { Start-Sleep -Milliseconds 250 }
        Test-Path -LiteralPath $marker | Should -BeTrue
        (Get-Content -LiteralPath $marker -Raw).Trim() | Should -Be (Join-Path -Path $folder -ChildPath 'tools')
    }
    It 'does not start from a folder with square brackets in its name, and loads nothing from a folder beside it' {
        # PowerShell reads such a name as a pattern: 'tool[1]' also means 'tool1'.
        # With -File, Windows PowerShell 5.1 even starts the script of the other
        # folder. So the launcher and the script each say what to do, and stop.
        $place = Join-Path -Path $TestDrive -ChildPath 'launch'
        foreach ($name in @('tool[1]', 'tool1')) {
            [void][System.IO.Directory]::CreateDirectory("$place\$name\tools")
            [void][System.IO.Directory]::CreateDirectory("$place\$name\src\M365ChecklistReader")
            # A stand-in for the module. It opens no window.
            [System.IO.File]::WriteAllText("$place\$name\src\M365ChecklistReader\M365ChecklistReader.psm1", "function Show-M365ChecklistReader { 'opened from $name' }")
            [System.IO.File]::WriteAllText("$place\$name\src\M365ChecklistReader\M365ChecklistReader.psd1", "@{ ModuleVersion = '1.0'; RootModule = 'M365ChecklistReader.psm1'; FunctionsToExport = 'Show-M365ChecklistReader' }")
            # The real script, without the message box, which would wait for a person.
            $text = [System.IO.File]::ReadAllText($startScript)
            $quiet = $text -replace '(?m)^\s*\[void\]\[System\.Windows\.MessageBox\]::Show\(.*\)\s*$', ''
            $quiet | Should -Not -BeExactly $text
            [System.IO.File]::WriteAllText("$place\$name\tools\Start-M365ChecklistReaderApp.ps1", $quiet)
            Copy-Item -LiteralPath $launcher -Destination "$place\$name"
        }
        $program = (Get-Process -Id $PID).Path
        # Windows PowerShell 5.1 takes a path after & as a pattern. PowerShell 7 takes it as it is written.
        $script = "$place\tool[1]\tools\Start-M365ChecklistReaderApp.ps1"
        if ($PSVersionTable.PSVersion.Major -lt 6) { $script = [System.Management.Automation.WildcardPattern]::Escape($script) }
        $said = (& $program -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command "& '$script'; exit `$LASTEXITCODE") -join "`n"
        $LASTEXITCODE | Should -Be 10
        $said | Should -Match 'square bracket'
        $said | Should -Not -Match 'opened from'
        $said = (& $program -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$place\tool1\tools\Start-M365ChecklistReaderApp.ps1") -join "`n"
        $LASTEXITCODE | Should -Be 0
        $said | Should -Match 'opened from tool1'
        # The launcher stops before it starts anything. An empty line answers "pause".
        $said = ('' | & (Join-Path -Path $env:SystemRoot -ChildPath 'System32\cmd.exe') /d /c "$place\tool[1]\Start-M365ChecklistReader.cmd") -join "`n"
        $LASTEXITCODE | Should -Be 1
        $said | Should -Match 'square bracket'
        $said | Should -Match 'Nothing was started'
    }
    It 'changes no setting of the computer or the user' {
        $launcherText | Should -Not -Match '(?i)Set-ExecutionPolicy|reg(\.exe)? add|setx|-Scope\s+(LocalMachine|CurrentUser)|runas|-Verb'
        $launcherText | Should -Not -Match '(?i)https?:|curl|bitsadmin|Invoke-WebRequest|Install-Module|Import-Module'
        $launcherText | Should -Not -Match '[^\x00-\x7F]'
    }
    It 'opens the same window as the module command' {
        $text = Get-Content -LiteralPath $startScript -Raw
        $text | Should -Match '(?m)^\s*Show-M365ChecklistReader\s*$'
        (Get-Command -Module M365ChecklistReader).Name | Should -Contain 'Show-M365ChecklistReader'
    }
    It 'brings the window to the front when it opens, because the console is minimised' {
        $text = Get-Content -LiteralPath (Join-Path -Path (Get-TestUiFolder) -ChildPath 'UiWindow.ps1') -Raw
        $text | Should -Match '\.Activate\(\)'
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

Describe 'App window: a sign-in to Exchange Online that did not finish' {
    It 'shows the notice on the running screen and keeps it there' -Skip:$NoWpf {
        $script = {
            param($Manifest)
            $ErrorActionPreference = 'Stop'
            Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml, System.Windows.Forms
            Import-Module $Manifest -Force
            & (Get-Module -Name M365ChecklistReader) {
                $window = Initialize-UiWindow
                try {
                    $state = $script:UiState
                    $control = $state.Control
                    $before = [string]$control.RunNotice.Visibility
                    # The state of a read that has just made its first sign-in. No read is running.
                    $state.Run = @{ Mode = 'Read'; Plan = @(Get-StepPlan); CurrentIndex = 1; Note = @{}; NotRun = @(); CancelRequested = $false; Notice = '' }
                    $control.SignInCardText.Text = Get-UiSignInCardText -Plan $state.Run.Plan
                    Show-UiRunStep
                    $cardDuringSecond = [string]$control.SignInCard.Visibility
                    Show-UiRunNotice -Code 'SignInCancelled'
                    $title = [string]$control.RunNoticeTitle.Text
                    # A later notice does not replace the first one.
                    Show-UiRunNotice -Code 'ExchangeNotReached'
                    # The read goes on. The notice stays.
                    $state.Run.CurrentIndex = 6
                    Show-UiRunStep
                    [pscustomobject]@{
                        Before     = $before
                        Card       = $cardDuringSecond
                        CardText   = [string]$control.SignInCardText.Text
                        Shown      = [string]$control.RunNotice.Visibility
                        Title      = $title
                        TitleAfter = [string]$control.RunNoticeTitle.Text
                        Text       = [string]$control.RunNoticeText.Text
                        CardLater  = [string]$control.SignInCard.Visibility
                        Cancel     = [bool]$control.CancelButton.IsEnabled
                    }
                }
                finally {
                    $state.Run = $null
                    $window.Close()
                    Close-UiSession
                }
            }
        }.ToString()

        $result = @(Invoke-TestStaScript -Script $script -ArgumentList @((Get-TestModuleManifest)))
        $result | Should -HaveCount 1
        $result[0].Before | Should -Be 'Collapsed'
        $result[0].Card | Should -Be 'Visible'
        $result[0].CardText | Should -Match '^There are two sign-ins'
        $result[0].Shown | Should -Be 'Visible'
        $result[0].Title | Should -Be 'The sign-in to Exchange Online did not finish'
        $result[0].TitleAfter | Should -Be 'The sign-in to Exchange Online did not finish'
        $result[0].Text | Should -Match '14 and 16 to 18'
        $result[0].CardLater | Should -Be 'Collapsed'
        $result[0].Cancel | Should -BeTrue
    }
    It 'shows the next steps on the results screen when such a snapshot is opened' -Skip:$NoWpf {
        $output = Join-Path -Path $TestDrive -ChildPath 'window-unfinished'
        $file = Join-Path -Path $TestDrive -ChildPath 'unfinished-snapshot.json'
        Set-Content -LiteralPath $file -Value (ConvertTo-Json -InputObject (Get-TestPartialSnapshot) -Depth 30) -Encoding UTF8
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
                    $control.OutputFolderBox.Text = $OutputFolder
                    Invoke-UiOpenSnapshot -Path $Snapshot
                    $deadline = (Get-Date).AddSeconds(120)
                    while ($state.Screen -ne 'Result' -and $control.MessagePanel.Visibility -ne 'Visible' -and (Get-Date) -lt $deadline) {
                        $frame = [System.Windows.Threading.DispatcherFrame]::new()
                        $stop = [System.Windows.Threading.DispatcherOperationCallback] { param($f) $f.Continue = $false; $null }
                        [void][System.Windows.Threading.Dispatcher]::CurrentDispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::Background, $stop, $frame)
                        [System.Windows.Threading.Dispatcher]::PushFrame($frame)
                        Start-Sleep -Milliseconds 50
                    }
                    [pscustomobject]@{
                        Screen  = [string]$state.Screen
                        Message = [string]$control.MessagePanel.Visibility
                        Title   = [string]$control.MessageTitle.Text
                        Advice  = [string]$control.MessageAdvice.Text
                        Summary = [string]$control.SummaryView.Visibility
                        # The results open on the summary. The list holds every check once 'All' is chosen.
                        Rows    = $(Select-UiFilter -Status All; $control.ResultList.Items.Count)
                    }
                }
                finally {
                    $window.Close()
                    Close-UiSession
                }
            } $Snapshot $OutputFolder
        }.ToString()

        $result = @(Invoke-TestStaScript -Script $script -ArgumentList @((Get-TestModuleManifest), $file, $output))
        $result | Should -HaveCount 1
        $result[0].Screen | Should -Be 'Result'
        $result[0].Summary | Should -Be 'Visible'
        $result[0].Rows | Should -Be 24
        $result[0].Message | Should -Be 'Visible'
        $result[0].Title | Should -Be 'The mail checks, 14 and 16 to 18, are missing or incomplete'
        $result[0].Advice | Should -Match 'choose another sign-in method'
        $result[0].Advice | Should -Not -Match '(?i)you cancell?ed|User canceled'
    }
}

Describe 'App window: remembering the tenant' {
    BeforeAll {
        $module = Get-Module -Name M365ChecklistReader
        $tenantId = '00000000-0000-0000-0000-00000000bbbb'
        function Get-TestMemoryFolder {
            return (Join-Path -Path $TestDrive -ChildPath ('memory-' + [guid]::NewGuid().ToString('N')))
        }
        function Set-TestMemoryFile {
            param([string]$Folder, [string]$Text)
            New-Item -ItemType Directory -Path $Folder -Force | Out-Null
            Set-Content -LiteralPath (Join-Path -Path $Folder -ChildPath 'remembered-tenant.json') -Value $Text -Encoding UTF8
        }
    }

    It 'keeps its file in a folder of its own under the local application data of the user' {
        $folder = & $module { Get-UiMemoryFolder }
        $folder | Should -Be (Join-Path -Path ([Environment]::GetFolderPath('LocalApplicationData')) -ChildPath 'M365 Checklist Reader')
    }
    It 'remembers nothing when there is no file' {
        $folder = Get-TestMemoryFolder
        (& $module { param($f) Get-UiMemory -Folder $f } $folder) | Should -BeNullOrEmpty
        Test-Path -LiteralPath $folder | Should -BeFalse
    }
    It 'saves the three values and the tick, and loads them again' {
        $folder = Get-TestMemoryFolder
        $saved = & $module { param($f, $id) Save-UiMemory -Folder $f -TenantId $id.ToUpperInvariant() -DefaultDomain 'example.org' -Account 'reader@example.org' } $folder $tenantId
        $saved.Saved | Should -BeTrue
        $file = Join-Path -Path $folder -ChildPath 'remembered-tenant.json'
        $document = Get-Content -LiteralPath $file -Raw | ConvertFrom-Json
        (@($document.PSObject.Properties.Name) -join ',') | Should -Be 'schemaVersion,remember,tenantId,defaultDomain,account'
        $document.remember | Should -BeTrue
        @(Get-ChildItem -LiteralPath $folder) | Should -HaveCount 1
        (Get-Item -LiteralPath $file).Length | Should -BeLessThan 400
        $memory = & $module { param($f) Get-UiMemory -Folder $f } $folder
        $memory.TenantId | Should -Be $tenantId
        $memory.DefaultDomain | Should -Be 'example.org'
        $memory.Account | Should -Be 'reader@example.org'
        (& $module { param($m) Get-UiMemoryLine -Memory $m } $memory) | Should -Be "Last read: example.org (tenant $tenantId), as reader@example.org."
    }
    It 'keeps no password, token or sign-in, whatever the read returned' {
        $text = Get-Content -LiteralPath (Join-Path -Path (Get-TestUiFolder) -ChildPath 'UiMemory.ps1') -Raw
        # The file is built from a fixed list of names.
        $text | Should -Match "\`$values = \[ordered\]@\{ schemaVersion = 1; remember = \`$false; tenantId = ''; defaultDomain = ''; account = '' \}"
        @([regex]::Matches($text, '\$values\.([A-Za-z]+) =') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique) -join ',' | Should -Be 'account,defaultDomain,remember,tenantId'
        $code = (@($text -split "\r?\n" | Where-Object { $_ -notmatch '^\s*#' }) -join "`n")
        $code | Should -Not -Match '(?i)token|password|secret|credential|cookie|Get-MgContext|Connect-'
    }
    It 'does not save without a tenant ID, and leaves out a value that is not in the usual shape' {
        $folder = Get-TestMemoryFolder
        $none = & $module { param($f) Save-UiMemory -Folder $f -TenantId '' -DefaultDomain 'example.org' -Account 'reader@example.org' } $folder
        $none.Saved | Should -BeFalse
        $none.Reason | Should -Be 'NoTenant'
        Test-Path -LiteralPath $folder | Should -BeFalse
        & $module { param($f, $id) Save-UiMemory -Folder $f -TenantId $id -DefaultDomain 'not a domain' -Account 'An app, not a person' } $folder $tenantId | Out-Null
        $memory = & $module { param($f) Get-UiMemory -Folder $f } $folder
        $memory.TenantId | Should -Be $tenantId
        $memory.DefaultDomain | Should -Be ''
        $memory.Account | Should -Be ''
        (& $module { param($m) Get-UiMemoryLine -Memory $m } $memory) | Should -Be "Last read: tenant $tenantId."
    }
    It 'forgets by emptying the values, and deletes nothing' {
        $folder = Get-TestMemoryFolder
        & $module { param($f, $id) Save-UiMemory -Folder $f -TenantId $id -DefaultDomain 'example.org' -Account 'reader@example.org' } $folder $tenantId | Out-Null
        $result = & $module { param($f) Save-UiMemory -Folder $f -Forget } $folder
        $result.Saved | Should -BeTrue
        $file = Join-Path -Path $folder -ChildPath 'remembered-tenant.json'
        Test-Path -LiteralPath $file | Should -BeTrue
        $text = Get-Content -LiteralPath $file -Raw
        $text | Should -Not -Match 'example|bbbb'
        ($text | ConvertFrom-Json).remember | Should -BeFalse
        (& $module { param($f) Get-UiMemory -Folder $f } $folder) | Should -BeNullOrEmpty
        # Forgetting when nothing was ever kept writes nothing.
        $empty = Get-TestMemoryFolder
        (& $module { param($f) Save-UiMemory -Folder $f -Forget } $empty).Saved | Should -BeTrue
        Test-Path -LiteralPath $empty | Should -BeFalse
    }
    It 'ignores a file with <Name>' -ForEach @(
        @{ Name = 'text that is not JSON'; Text = 'remember me' }
        @{ Name = 'a list in place of an object'; Text = '[ { "remember": true, "tenantId": "00000000-0000-0000-0000-00000000bbbb", "defaultDomain": "", "account": "" }, 1 ]' }
        @{ Name = 'the tick missing'; Text = '{ "tenantId": "00000000-0000-0000-0000-00000000bbbb", "defaultDomain": "example.org", "account": "reader@example.org" }' }
        @{ Name = 'the tick as text'; Text = '{ "remember": "true", "tenantId": "00000000-0000-0000-0000-00000000bbbb", "defaultDomain": "example.org", "account": "reader@example.org" }' }
        @{ Name = 'a tenant that is not an ID'; Text = '{ "remember": true, "tenantId": "example.org", "defaultDomain": "example.org", "account": "reader@example.org" }' }
        @{ Name = 'a tenant with a command after it'; Text = '{ "remember": true, "tenantId": "00000000-0000-0000-0000-00000000bbbb; calc", "defaultDomain": "example.org", "account": "reader@example.org" }' }
        @{ Name = 'a tenant that is an object'; Text = '{ "remember": true, "tenantId": { "a": 1 }, "defaultDomain": "example.org", "account": "reader@example.org" }' }
        @{ Name = 'a domain that is a path'; Text = '{ "remember": true, "tenantId": "00000000-0000-0000-0000-00000000bbbb", "defaultDomain": "..\\\\..\\\\x.y", "account": "reader@example.org" }' }
        @{ Name = 'a domain that is a path on another computer'; Text = '{ "remember": true, "tenantId": "00000000-0000-0000-0000-00000000bbbb", "defaultDomain": "\\\\\\\\host\\\\share.x", "account": "reader@example.org" }' }
        @{ Name = 'a domain with markup'; Text = '{ "remember": true, "tenantId": "00000000-0000-0000-0000-00000000bbbb", "defaultDomain": "<Button/>.example.org", "account": "reader@example.org" }' }
        @{ Name = 'an account with markup'; Text = '{ "remember": true, "tenantId": "00000000-0000-0000-0000-00000000bbbb", "defaultDomain": "example.org", "account": "<a>@example.org" }' }
        @{ Name = 'an account with a subexpression'; Text = '{ "remember": true, "tenantId": "00000000-0000-0000-0000-00000000bbbb", "defaultDomain": "example.org", "account": "$(calc)@example.org" }' }
        @{ Name = 'an account with a line break'; Text = '{ "remember": true, "tenantId": "00000000-0000-0000-0000-00000000bbbb", "defaultDomain": "example.org", "account": "reader@example.org\nSigned in as admin" }' }
        @{ Name = 'an account that is not an address'; Text = '{ "remember": true, "tenantId": "00000000-0000-0000-0000-00000000bbbb", "defaultDomain": "example.org", "account": "reader" }' }
        @{ Name = 'an account that is too long'; Text = ('{ "remember": true, "tenantId": "00000000-0000-0000-0000-00000000bbbb", "defaultDomain": "example.org", "account": "' + ('a' * 80) + '@example.org" }') }
        @{ Name = 'a domain that is too long'; Text = ('{ "remember": true, "tenantId": "00000000-0000-0000-0000-00000000bbbb", "defaultDomain": "' + ('a' * 260) + '.org", "account": "" }') }
        @{ Name = 'more text than the app ever writes'; Text = ('{ "remember": true, "tenantId": "00000000-0000-0000-0000-00000000bbbb", "defaultDomain": "example.org", "account": "reader@example.org", "padding": "' + ('x' * 3000) + '" }') }
    ) {
        $folder = Get-TestMemoryFolder
        Set-TestMemoryFile -Folder $folder -Text $Text
        (& $module { param($f) Get-UiMemory -Folder $f } $folder) | Should -BeNullOrEmpty
        (& $module { param($t) ConvertTo-UiMemory -Text $t } $Text) | Should -BeNullOrEmpty
    }
    It 'takes only the values it knows from a file that holds more' {
        $folder = Get-TestMemoryFolder
        Set-TestMemoryFile -Folder $folder -Text '{ "remember": true, "tenantId": "00000000-0000-0000-0000-00000000bbbb", "defaultDomain": "example.org", "account": "reader@example.org", "token": "abc", "outputPath": "C:\\\\x" }'
        $memory = & $module { param($f) Get-UiMemory -Folder $f } $folder
        (@($memory.PSObject.Properties.Name) -join ',') | Should -Be 'TenantId,DefaultDomain,Account'
    }
    It 'carries on, and says so quietly, when its folder cannot be written' {
        # A file stands where the folder would have to be.
        $blocker = Join-Path -Path $TestDrive -ChildPath ('blocker-' + [guid]::NewGuid().ToString('N'))
        Set-Content -LiteralPath $blocker -Value 'a file, not a folder'
        $folder = Join-Path -Path $blocker -ChildPath 'M365 Checklist Reader'
        $result = $null
        { $script:memoryResult = & $module { param($f, $id) Save-UiMemory -Folder $f -TenantId $id -DefaultDomain 'example.org' -Account 'reader@example.org' } $folder $tenantId } | Should -Not -Throw
        $script:memoryResult.Saved | Should -BeFalse
        $script:memoryResult.Reason | Should -Be 'NotWritable'
        (& $module { param($f) Get-UiMemory -Folder $f } $folder) | Should -BeNullOrEmpty
        $note = & $module { param($f) Get-UiMemoryNote -Reason 'NotWritable' -Folder $f } $folder
        $note | Should -Match '^The tenant was not remembered, because the app could not write to '
        $note | Should -Match 'Nothing else is affected\.$'
        (& $module { Get-UiMemoryNote -Reason '' -Folder 'C:\x' }) | Should -Be ''
        (& $module { Get-UiMemoryNote -Reason 'NotWritable' -Forget -Folder 'C:\x' }) | Should -Match 'could not be cleared.*delete the file remembered-tenant\.json'
    }
    It 'writes only its one file, in the folder the window was given, and the module commands never call it' {
        $memoryText = Get-Content -LiteralPath (Join-Path -Path (Get-TestUiFolder) -ChildPath 'UiMemory.ps1') -Raw
        $memoryText | Should -Match '\$memoryFolder = \$Folder\r?\n\s+\$memoryFile = Join-Path -Path \$memoryFolder -ChildPath \$script:UiMemoryFileName'
        @([regex]::Matches($memoryText, '\$memory(File|Folder) =')).Count | Should -Be 2
        $windowText = Get-Content -LiteralPath (Join-Path -Path (Get-TestUiFolder) -ChildPath 'UiWindow.ps1') -Raw
        @([regex]::Matches($windowText, 'Save-UiMemory ')).Count | Should -Be 2
        @([regex]::Matches($windowText, 'Save-UiMemory -Folder \(\[string\]\$state\.MemoryFolder\) ')).Count | Should -Be 2
        $windowText | Should -Match 'param\(\[string\]\$MemoryFolder = \(Get-UiMemoryFolder\), \[string\]\$Language = ''''\)'
        $source = Get-TestSourceFolder
        foreach ($file in @(Get-ChildItem -LiteralPath $source -Recurse -File -Filter '*.ps1' | Where-Object { $_.FullName -notmatch '[\\/]Ui[\\/]' })) {
            (Get-Content -LiteralPath $file.FullName -Raw) | Should -Not -Match 'UiMemory|remembered-tenant'
        }
    }
    It 'names the option beside the Options heading when it is on' {
        (& $module { Get-UiOptionSummary -Html -Remember }) | Should -Be 'Remembering the tenant'
        (& $module { Get-UiOptionSummary -Html }) | Should -Be 'Standard settings'
    }
    It 'is off by default, and its second line says exactly what is kept' {
        $xaml = Get-TestXamlDocument
        $box = @($xaml.SelectNodes('//*[local-name()="CheckBox"]') | Where-Object { $_.GetAttribute('x:Name') -eq 'RememberBox' })
        $box | Should -HaveCount 1
        $box[0].GetAttribute('IsChecked') | Should -Not -Be 'True'
        @($box[0].SelectNodes('.//*[local-name()="AccessText"]'))[0].GetAttribute('Text') | Should -Be 'Remem_ber this tenant on this computer'
        @($box[0].SelectNodes('.//*[local-name()="TextBlock"]'))[0].GetAttribute('Text') | Should -BeExactly 'Keeps the tenant ID, its default domain and the name of the account that read it. No password, token or sign-in is kept. You still sign in each time.'
    }
    It 'starts with nothing remembered, then remembers after a read, fills the start screen and forgets' -Skip:$NoWpf {
        $folder = Get-TestMemoryFolder
        $script = {
            param($Manifest, $Folder)
            $ErrorActionPreference = 'Stop'
            Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml, System.Windows.Forms
            Import-Module $Manifest -Force
            & (Get-Module -Name M365ChecklistReader) {
                param($Folder)
                $out = [ordered]@{}
                $document = [pscustomobject]@{ tenant = [pscustomobject]@{ id = '00000000-0000-0000-0000-00000000bbbb'; displayName = 'Example Supplies Ltd'; defaultDomain = 'example.org' }; signedInAs = 'reader@example.org' }
                $window = Initialize-UiWindow -MemoryFolder $Folder
                try {
                    $state = $script:UiState
                    $control = $state.Control
                    $out.FirstBox = [bool]($control.RememberBox.IsChecked -eq $true)
                    $out.FirstPanel = [string]$control.MemoryPanel.Visibility
                    $out.FirstTenant = [string]$control.TenantIdBox.Text
                    # A read with the box not ticked keeps nothing.
                    $state.Document = $document
                    Invoke-UiRemember
                    $out.KeptUnticked = [bool](Test-Path -LiteralPath $Folder)
                    # A read with the box ticked.
                    $control.RememberBox.IsChecked = $true
                    Invoke-UiRemember
                    $out.KeptTicked = [bool](Test-Path -LiteralPath (Join-Path -Path $Folder -ChildPath 'remembered-tenant.json'))
                }
                finally {
                    $window.Close()
                    Close-UiSession
                }
                # The app is started again.
                $window = Initialize-UiWindow -MemoryFolder $Folder
                try {
                    $state = $script:UiState
                    $control = $state.Control
                    $out.SecondBox = [bool]($control.RememberBox.IsChecked -eq $true)
                    $out.SecondPanel = [string]$control.MemoryPanel.Visibility
                    $out.SecondLine = [string]$control.MemoryText.Text
                    $out.SecondTenant = [string]$control.TenantIdBox.Text
                    $out.SecondSummary = [string]$control.OptionSummaryText.Text
                    $option = Get-UiRunOption
                    $out.TenantParameter = [string]$option.Parameter.TenantId
                    $out.ParameterNames = (@($option.Parameter.Keys | Sort-Object) -join ',')
                    Invoke-UiForget
                    $out.ForgotBox = [bool]($control.RememberBox.IsChecked -eq $true)
                    $out.ForgotPanel = [string]$control.MemoryPanel.Visibility
                    $out.ForgotTenant = [string]$control.TenantIdBox.Text
                    $out.ForgotFile = [string](Get-Content -LiteralPath (Join-Path -Path $Folder -ChildPath 'remembered-tenant.json') -Raw)
                }
                finally {
                    $window.Close()
                    Close-UiSession
                }
                $window = Initialize-UiWindow -MemoryFolder $Folder
                try {
                    $out.ThirdBox = [bool]($script:UiState.Control.RememberBox.IsChecked -eq $true)
                    $out.ThirdTenant = [string]$script:UiState.Control.TenantIdBox.Text
                }
                finally {
                    $window.Close()
                    Close-UiSession
                }
                [pscustomobject]$out
            } $Folder
        }.ToString()

        $result = @(Invoke-TestStaScript -Script $script -ArgumentList @((Get-TestModuleManifest), $folder))
        $result | Should -HaveCount 1
        $result[0].FirstBox | Should -BeFalse
        $result[0].FirstPanel | Should -Be 'Collapsed'
        $result[0].FirstTenant | Should -Be ''
        $result[0].KeptUnticked | Should -BeFalse
        $result[0].KeptTicked | Should -BeTrue
        $result[0].SecondBox | Should -BeTrue
        $result[0].SecondPanel | Should -Be 'Visible'
        $result[0].SecondLine | Should -Be 'Last read: example.org (tenant 00000000-0000-0000-0000-00000000bbbb), as reader@example.org.'
        $result[0].SecondTenant | Should -Be '00000000-0000-0000-0000-00000000bbbb'
        $result[0].SecondSummary | Should -Be 'Tenant chosen. Remembering the tenant'
        # The remembered tenant goes to the sign-in as a typed tenant does. No account is passed.
        $result[0].TenantParameter | Should -Be '00000000-0000-0000-0000-00000000bbbb'
        $result[0].ParameterNames | Should -Be 'Html,MaxSignIns,OutputPath,SignInLogDays,SignOut,TenantId'
        $result[0].ForgotBox | Should -BeFalse
        $result[0].ForgotPanel | Should -Be 'Collapsed'
        $result[0].ForgotTenant | Should -Be ''
        $result[0].ForgotFile | Should -Not -Match 'example|bbbb'
        $result[0].ThirdBox | Should -BeFalse
        $result[0].ThirdTenant | Should -Be ''
    }
    It 'shows nothing from a hostile file, and still opens' -Skip:$NoWpf {
        $folder = Get-TestMemoryFolder
        Set-TestMemoryFile -Folder $folder -Text '{ "remember": true, "tenantId": "00000000-0000-0000-0000-00000000bbbb", "defaultDomain": "example.org", "account": "<Button xmlns=\"x\"/>@example.org" }'
        $blocker = Join-Path -Path $TestDrive -ChildPath ('blocker-' + [guid]::NewGuid().ToString('N'))
        Set-Content -LiteralPath $blocker -Value 'a file, not a folder'
        $script = {
            param($Manifest, $Folder, $Unwritable)
            $ErrorActionPreference = 'Stop'
            Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml, System.Windows.Forms
            Import-Module $Manifest -Force
            & (Get-Module -Name M365ChecklistReader) {
                param($Folder, $Unwritable)
                $out = [ordered]@{}
                $window = Initialize-UiWindow -MemoryFolder $Folder
                try {
                    $control = $script:UiState.Control
                    $out.Box = [bool]($control.RememberBox.IsChecked -eq $true)
                    $out.Panel = [string]$control.MemoryPanel.Visibility
                    $out.Tenant = [string]$control.TenantIdBox.Text
                    $out.Line = [string]$control.MemoryText.Text
                }
                finally {
                    $window.Close()
                    Close-UiSession
                }
                $window = Initialize-UiWindow -MemoryFolder $Unwritable
                try {
                    $state = $script:UiState
                    $control = $state.Control
                    $control.RememberBox.IsChecked = $true
                    $state.Document = [pscustomobject]@{ tenant = [pscustomobject]@{ id = '00000000-0000-0000-0000-00000000bbbb'; defaultDomain = 'example.org' }; signedInAs = 'reader@example.org' }
                    Invoke-UiRemember
                    $out.Note = [string]$control.MemoryNote.Text
                    $out.NoteShown = [string]$control.MemoryNote.Visibility
                    $out.Message = [string]$control.MessagePanel.Visibility
                }
                finally {
                    $window.Close()
                    Close-UiSession
                }
                [pscustomobject]$out
            } $Folder $Unwritable
        }.ToString()

        $result = @(Invoke-TestStaScript -Script $script -ArgumentList @((Get-TestModuleManifest), $folder, (Join-Path -Path $blocker -ChildPath 'sub')))
        $result | Should -HaveCount 1
        $result[0].Box | Should -BeFalse
        $result[0].Panel | Should -Be 'Collapsed'
        $result[0].Tenant | Should -Be ''
        $result[0].Line | Should -Be ''
        $result[0].NoteShown | Should -Be 'Visible'
        $result[0].Note | Should -Match '^The tenant was not remembered'
        # Quietly: no message panel.
        $result[0].Message | Should -Be 'Collapsed'
    }
}

Describe 'App window: the design system, the owner and the About sheet' {
    BeforeAll {
        $document = Get-TestXamlDocument
        $elements = @($document.SelectNodes('//*') | Where-Object { $_.NodeType -eq 'Element' })
        $xamlText = Get-TestXamlText
        $about = & $module { Get-UiAbout }
    }

    It 'names its type, radius, space and motion as resources' {
        foreach ($key in @('Font.Text', 'Font.Display', 'Font.Mono', 'Radius.Field', 'Radius.Control', 'Radius.Row', 'Radius.Group', 'Radius.Sheet', 'Space.Page', 'Space.Group', 'Motion.Fast', 'Motion.Base', 'Motion.Ease')) {
            $xamlText | Should -Match ('x:Key="' + [regex]::Escape($key) + '"')
        }
        # One radius scale: a corner is rounded by a named radius, or is a small fixed part of a shape.
        $loose = @([regex]::Matches($xamlText, 'CornerRadius="(?!\{StaticResource Radius\.)([^"]*)"') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique)
        ($loose | Sort-Object) -join ' | ' | Should -Be '10 | 16 | 3 | 5 | 7 | 9'
    }
    It 'uses fonts that are on Windows, with Segoe UI to fall back on, and none of another maker' {
        foreach ($key in @('Font.Text', 'Font.Display')) {
            $font = @($elements | Where-Object { $_.LocalName -eq 'FontFamily' -and $_.GetAttribute('Key', 'http://schemas.microsoft.com/winfx/2006/xaml') -eq $key })
            $font | Should -HaveCount 1
            $font[0].InnerText | Should -Match '^Segoe UI Variable (Text|Display), Segoe UI$'
        }
        $xamlText | Should -Not -Match '(?i)SF Pro|San Francisco|Helvetica|-apple-system|SF Symbols'
        @([regex]::Matches($xamlText, 'FontFamily="(?!\{)[^"]*"')) | Should -HaveCount 0
    }
    It 'draws every line icon the same way, in a box of 16 by 16' {
        $icons = @($elements | Where-Object { $_.LocalName -eq 'Geometry' -and $_.GetAttribute('Key', 'http://schemas.microsoft.com/winfx/2006/xaml') -like 'Icon.*' })
        $icons.Count | Should -BeGreaterThan 8
        foreach ($icon in $icons) {
            foreach ($number in @([regex]::Matches($icon.InnerText, '\d+(\.\d+)?') | ForEach-Object { [double]$_.Value })) {
                $number | Should -BeLessThan 16.01
            }
        }
        # An icon is drawn through the one Icon style, which sets the stroke. None sets a fill.
        foreach ($path in @($elements | Where-Object { $_.LocalName -eq 'Path' -and $_.GetAttribute('Data') -like '{StaticResource Icon.*' })) {
            $path.GetAttribute('Style') | Should -Be '{StaticResource Icon}'
            # The cloud on its tile is solid: it is filled with the colour of its own stroke.
            if ($path.GetAttribute('Fill') -ne '') { $path.GetAttribute('Fill') | Should -Be $path.GetAttribute('Stroke') }
        }
        @($elements | Where-Object { $_.LocalName -eq 'Path' -and $_.GetAttribute('Data') -like '{StaticResource Icon.*' -and $_.GetAttribute('Fill') -ne '' }) | Should -HaveCount 1
    }
    It 'keeps motion short, and takes it away when Windows shows no animation' {
        $durations = @([regex]::Matches($xamlText, '<Duration x:Key="Motion\.[A-Za-z]+">0:0:0\.(\d+)</Duration>') | ForEach-Object { [double]("0." + $_.Groups[1].Value) })
        $durations | Should -HaveCount 2
        foreach ($seconds in $durations) {
            $seconds | Should -BeGreaterThan 0.149
            $seconds | Should -BeLessThan 0.251
        }
        # Every animation takes its time from a named duration. The two exceptions run
        # for as long as they are shown, and the code switches each off by itself: the
        # bar of a run with no known length, and the turning mark of the step in progress.
        $fixed = @([regex]::Matches($xamlText, ' Duration="(?!\{StaticResource Motion\.)([^"]*)"') | ForEach-Object { $_.Groups[1].Value })
        ($fixed -join ',') | Should -Be '0:0:1.2,0:0:1.2'
        @([regex]::Matches($xamlText, 'RepeatBehavior="Forever"')) | Should -HaveCount 2
        $xamlText | Should -Match '(?s)<Trigger Property="Tag" Value="Pulse">\s*<Trigger\.EnterActions>'
        $still = & $module { param($text) Get-UiMarkup -Markup $text -Animate $false } $xamlText
        @([regex]::Matches($still, '<Duration x:Key="Motion\.[A-Za-z]+">0:0:0</Duration>')) | Should -HaveCount 2
        (& $module { param($text) Get-UiMarkup -Markup $text -Animate $true } $xamlText) | Should -BeExactly $xamlText
        (Get-Content -LiteralPath (Join-Path -Path (Get-TestUiFolder) -ChildPath 'UiWindow.ps1') -Raw -Encoding UTF8) | Should -Match 'Get-UiMarkup -Markup \$markup -Animate \(\[bool\]\[System\.Windows\.SystemParameters\]::ClientAreaAnimation\)'
    }
    It 'draws three shadows and no other effect, and nothing that looks like the window of another system' {
        # Under the tile of the app on the start screen, under a sheet and under an open pop-up.
        $effects = @($elements | Where-Object { $_.LocalName -match 'Effect$' -and $_.LocalName -notmatch '\.' })
        $effects | Should -HaveCount 3
        foreach ($effect in $effects) {
            $effect.LocalName | Should -Be 'DropShadowEffect'
            # The colour of a shadow is not named, so no colour is written outside the palette.
            $effect.GetAttribute('Color') | Should -BeNullOrEmpty
            [double]::Parse($effect.GetAttribute('Opacity'), [cultureinfo]::InvariantCulture) | Should -BeLessThan 0.31
        }
        # A shadow is drawn by a surface that holds no words, so that words stay sharp.
        foreach ($effect in $effects) {
            $owner = $effect.ParentNode.ParentNode
            if ($owner.LocalName -eq 'Setter') { continue }
            @($owner.SelectNodes('.//*[local-name()="TextBlock" or local-name()="TextBox" or local-name()="ItemsPresenter"]')) | Should -HaveCount 0
        }
        $document.DocumentElement.GetAttribute('WindowStyle') | Should -BeIn @('', 'SingleBorderWindow')
        $document.DocumentElement.GetAttribute('AllowsTransparency') | Should -BeIn @('', 'False')
    }
    It 'says in the header whose app this is' {
        $header = @($elements | Where-Object { (Get-TestXamlName -Element $_) -eq 'Toolbar' })[0]
        $header | Should -Not -BeNullOrEmpty
        @($header.SelectNodes('.//*') | Where-Object { $_.GetAttribute('Text') -ceq 'Nexa Core Security' }) | Should -HaveCount 1
        # The mark is drawn from paths. No picture is loaded. It is in the toolbar, on the
        # tile of the start screen and on the About sheet.
        @([regex]::Matches($xamlText, 'Template="\{StaticResource Mark\}"')).Count | Should -Be 3
        $xamlText | Should -Not -Match '(?i)Nexacore|Nexa-Core Security|NexaCore Security'
    }
    It 'says in the About sheet whose app this is, its version and its licence' {
        $about.Title | Should -BeExactly 'Microsoft 365 Checklist Reader'
        $about.Owner | Should -BeExactly 'Made and owned by Nexa Core Security.'
        $rows = @{}
        foreach ($row in $about.Row) { $rows[[string]$row.Label] = [string]$row.Value }
        $rows['Version'] | Should -Be (& $module { $script:ToolVersion })
        $rows['Made by'] | Should -BeExactly 'Nexa Core Security'
        $rows['Copyright'] | Should -BeExactly '(c) 2026 Nexa Core Security'
        $rows['Licence'] | Should -Match '^MIT licence'
        # The web address is words to read. It has no scheme, and nothing opens it.
        $rows['Website'] | Should -BeExactly 'www.nexa-coresolutions.com'
        $about.Note | Should -Match 'not made, endorsed or supported by Microsoft'
        foreach ($row in $about.Row) { $row.AccessibleName | Should -Be "$($row.Label): $($row.Value)" }
    }
    It 'names the same owner in the module manifest' {
        $manifest = Import-PowerShellDataFile -LiteralPath (Get-TestModuleManifest)
        $manifest.Author | Should -BeExactly 'Nexa Core Security'
        $manifest.CompanyName | Should -BeExactly 'Nexa Core Security'
        $manifest.Copyright | Should -Match '^\(c\) 2026 Nexa Core Security'
    }
    It 'gives the About sheet no key of its own that could clash with a screen' {
        $sheet = @($elements | Where-Object { (Get-TestXamlName -Element $_) -eq 'AboutPanel' })[0]
        $sheet.GetAttribute('Visibility') | Should -Be 'Collapsed'
        foreach ($element in @($sheet.SelectNodes('.//*'))) {
            foreach ($attributeName in @('Content', 'Header', 'Text')) {
                ([string]$element.GetAttribute($attributeName) -replace '__', '') | Should -Not -Match '_\w'
            }
        }
        @($elements | Where-Object { (Get-TestXamlName -Element $_) -eq 'AboutButton' })[0].GetAttribute('AutomationProperties.Name') | Should -Be 'About this app'
    }
    It 'opens the About sheet over the window, switches off what it covers and gives the focus back' -Skip:$NoWpf {
        $folder = Join-Path -Path $TestDrive -ChildPath ('about-' + [guid]::NewGuid().ToString('N'))
        $script = {
            param($Manifest, $Folder)
            $ErrorActionPreference = 'Stop'
            Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml, System.Windows.Forms
            Import-Module $Manifest -Force
            & (Get-Module -Name M365ChecklistReader) {
                param($Folder)
                $out = [ordered]@{}
                $window = Initialize-UiWindow -MemoryFolder $Folder
                try {
                    $control = $script:UiState.Control
                    $out.Title = [string]$control.AboutTitle.Text
                    $out.Owner = [string]$control.AboutOwner.Text
                    $out.Rows = @($control.AboutList.ItemsSource).Count
                    $out.Version = [string]$control.VersionText.Text
                    $out.Before = [string]$control.AboutPanel.Visibility
                    # The window is not shown in a test, so lay it out by hand. A control hears
                    # that it is switched off through the tree that the layout builds.
                    $window.Content.Measure([System.Windows.Size]::new(1000, 680))
                    $window.Content.Arrange([System.Windows.Rect]::new(0, 0, 1000, 680))
                    Show-UiAbout
                    $out.Open = [string]$control.AboutPanel.Visibility
                    # A control that is switched off takes no access key, no Enter and no Escape.
                    $out.ReadWhileOpen = [bool]$control.ReadButton.IsEnabled
                    $out.CancelWhileOpen = [bool]$control.RunPanel.IsEnabled
                    $out.TileWhileOpen = [bool]$control.ResultPanel.IsEnabled
                    $out.MessageWhileOpen = [bool]$control.MessageCloseButton.IsEnabled
                    $out.AboutButtonWhileOpen = [bool]$control.AboutButton.IsEnabled
                    $out.CloseWhileOpen = [bool]$control.AboutCloseButton.IsEnabled
                    Show-UiAbout
                    Hide-UiAbout
                    $out.Closed = [string]$control.AboutPanel.Visibility
                    $out.ReadAfter = [bool]$control.ReadButton.IsEnabled
                    $out.CancelAfter = [bool]$control.RunPanel.IsEnabled
                    $out.AboutButtonAfter = [bool]$control.AboutButton.IsEnabled
                    Hide-UiAbout
                    $out.ClosedTwice = [string]$control.AboutPanel.Visibility
                    $out.Screen = [string]$script:UiState.Screen
                }
                finally {
                    $window.Close()
                    Close-UiSession
                }
                [pscustomobject]$out
            } $Folder
        }.ToString()

        $result = @(Invoke-TestStaScript -Script $script -ArgumentList @((Get-TestModuleManifest), $folder))
        $result | Should -HaveCount 1
        $result[0].Title | Should -Be 'Microsoft 365 Checklist Reader'
        $result[0].Owner | Should -Be 'Made and owned by Nexa Core Security.'
        $result[0].Rows | Should -Be 5
        $result[0].Version | Should -Match 'by Nexa Core Security\. This app makes no update check and sends no usage data\.$'
        $result[0].Before | Should -Be 'Collapsed'
        $result[0].Open | Should -Be 'Visible'
        $result[0].ReadWhileOpen | Should -BeFalse
        $result[0].CancelWhileOpen | Should -BeFalse
        $result[0].TileWhileOpen | Should -BeFalse
        $result[0].MessageWhileOpen | Should -BeFalse
        $result[0].AboutButtonWhileOpen | Should -BeFalse
        $result[0].CloseWhileOpen | Should -BeTrue
        $result[0].Closed | Should -Be 'Collapsed'
        $result[0].ReadAfter | Should -BeTrue
        $result[0].CancelAfter | Should -BeTrue
        $result[0].AboutButtonAfter | Should -BeTrue
        $result[0].ClosedTwice | Should -Be 'Collapsed'
        $result[0].Screen | Should -Be 'Start'
    }
    It 'opens the About sheet with F1 and closes it with Escape, and Escape then goes no further' {
        $text = Get-Content -LiteralPath (Join-Path -Path (Get-TestUiFolder) -ChildPath 'UiWindow.ps1') -Raw -Encoding UTF8
        # The window hands every key to one function, and a key that was used up goes no further.
        $text | Should -Match '(?s)\$window\.Add_PreviewKeyDown\(\{.*?if \(Invoke-UiKey -Key \(\[string\]\$args\[1\]\.Key\)\) \{ \$args\[1\]\.Handled = \$true \}'
        $text | Should -Match "(?s)function Invoke-UiKey \{.*?'OpenAbout' \{ Show-UiAbout \}\s+'CloseAbout' \{ Hide-UiAbout \}.*?default \{ return \`$false \}\s+\}\s+return \`$true"
    }
}

Describe 'App window: the way back to the start screen' {
    It 'puts a labelled button at the top of the sidebar of the results, in tab order, with a key and a name' {
        $xaml = Get-TestXamlDocument
        $all = @($xaml.SelectNodes('//*'))
        $names = @($all | ForEach-Object { $_.GetAttribute('x:Name') })
        $button = @($all | Where-Object { $_.GetAttribute('x:Name') -eq 'StartAgainButton' })
        $button | Should -HaveCount 1
        $button[0].GetAttribute('Content') | Should -BeExactly '_Start'
        $button[0].GetAttribute('AutomationProperties.Name') | Should -Be 'Back to start'
        $button[0].GetAttribute('AutomationProperties.HelpText') | Should -Match 'start screen.*report stays saved'
        $button[0].GetAttribute('IsTabStop') | Should -Not -Be 'False'
        $button[0].GetAttribute('Style') | Should -Not -Match 'Quiet'
        # At the top: the first thing in the sidebar, before the source list, the toolbar and the list.
        $names.IndexOf('StartAgainButton') | Should -BeGreaterThan $names.IndexOf('Sidebar')
        $names.IndexOf('StartAgainButton') | Should -BeLessThan $names.IndexOf('SidebarList')
        $names.IndexOf('StartAgainButton') | Should -BeLessThan $names.IndexOf('Toolbar')
        $names.IndexOf('StartAgainButton') | Should -BeLessThan $names.IndexOf('ResultList')
        # Tab goes through the sidebar, the toolbar, the list and the detail, in that order.
        $order = @('Sidebar', 'SidebarList', 'Toolbar', 'CopyDetailButton', 'AboutButton', 'ResultPanel', 'ResultList', 'DetailScroll')
        (@($order | Sort-Object { $names.IndexOf($_) }) -join ',') | Should -Be ($order -join ',')
        @($all | Where-Object { $_.GetAttribute('TabIndex') -ne '' }) | Should -HaveCount 0
    }
    It 'goes back and reads a second time in the same session, keeping the form and deleting nothing' -Skip:$NoWpf {
        $first = Join-Path -Path $TestDrive -ChildPath ('again-1-' + [guid]::NewGuid().ToString('N'))
        $second = Join-Path -Path $TestDrive -ChildPath ('again-2-' + [guid]::NewGuid().ToString('N'))
        $memory = Join-Path -Path $TestDrive -ChildPath ('again-memory-' + [guid]::NewGuid().ToString('N'))
        $fixture = Join-Path -Path (Join-Path -Path $PSScriptRoot -ChildPath 'fixtures') -ChildPath 'poor-tenant.json'
        $script = {
            param($Manifest, $Snapshot, $First, $Second, $Memory)
            $ErrorActionPreference = 'Stop'
            Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml, System.Windows.Forms
            Import-Module $Manifest -Force
            & (Get-Module -Name M365ChecklistReader) {
                param($Snapshot, $First, $Second, $Memory)
                function Wait-TestRun {
                    # Lets the window's thread work until the run has ended.
                    $state = $script:UiState
                    $deadline = (Get-Date).AddSeconds(120)
                    while ($null -ne $state.Run -and (Get-Date) -lt $deadline) {
                        $frame = [System.Windows.Threading.DispatcherFrame]::new()
                        $stop = [System.Windows.Threading.DispatcherOperationCallback] { param($f) $f.Continue = $false; $null }
                        [void][System.Windows.Threading.Dispatcher]::CurrentDispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::Background, $stop, $frame)
                        [System.Windows.Threading.Dispatcher]::PushFrame($frame)
                        Start-Sleep -Milliseconds 50
                    }
                }
                $out = [ordered]@{}
                $window = Initialize-UiWindow -MemoryFolder $Memory
                try {
                    $state = $script:UiState
                    $control = $state.Control
                    # What the person chose on the start screen.
                    $control.TenantIdBox.Text = 'example.org'
                    $control.SkipDnsBox.IsChecked = $true
                    $control.RememberBox.IsChecked = $true
                    $control.OutputFolderBox.Text = $First
                    # A read through the worker, with the saved example in place of a tenant. Nobody signs in.
                    Invoke-UiRun -Mode Read -Parameter @{ OutputPath = $First; SnapshotPath = $Snapshot; Html = $true }
                    $out.FirstRunScreen = [string]$state.Screen
                    Wait-TestRun
                    $out.FirstScreen = [string]$state.Screen
                    # The results open on the summary. The list holds every check once 'All' is chosen.
                    $out.FirstView = "$($state.Filter),$($control.SummaryView.Visibility),$($control.Sidebar.Visibility),$([int]$control.SidebarList.Items.Count)"
                    $out.FirstMain = (@($control.SaveReportButton, $control.OpenReportButton, $control.OpenFolderButton | Where-Object { $_.Visibility -eq 'Visible' -and $_.Style -eq $window.FindResource('Button.Prominent.Small') } | ForEach-Object { $_.Name }) -join ',')
                    $out.FirstPlain = (@($control.SaveReportButton, $control.OpenReportButton, $control.OpenFolderButton | Where-Object { $_.Visibility -eq 'Visible' -and $_.Style -eq $window.FindResource('Button.Plain.Small') } | ForEach-Object { $_.Name }) -join ',')
                    $out.FirstLock = "$($control.PathLock.Visibility),$($control.PathFolder.Visibility)"
                    Select-UiFilter -Status All
                    $out.FirstRows = [int]$control.ResultList.Items.Count
                    $out.FirstHeader = [string]$control.HeaderContext.Text
                    $out.FirstMessage = [string]$control.MessageTitle.Text
                    $out.ButtonShown = [bool]($control.StartAgainButton.Visibility -eq 'Visible' -and $control.StartAgainButton.IsEnabled)

                    Invoke-UiStartAgain
                    $out.BackScreen = [string]$state.Screen
                    $out.BackRows = [int]$control.ResultList.Items.Count
                    $out.BackSidebar = "$($state.Filter),$($control.Sidebar.Visibility),$([int]$control.SidebarList.Items.Count),$([int]$control.FilterBox.Items.Count),$($control.Toolbar.Tag),$($control.TenantName.Text)"
                    $out.BackResult = @($state.Result).Count
                    $out.BackSummary = [string]$control.ResultSummary.Text
                    $out.BackHeader = [string]$control.HeaderContext.Text
                    $out.BackDetail = [string]$control.DetailPanel.Visibility
                    $out.BackMessage = [string]$control.MessagePanel.Visibility
                    $out.BackRun = [bool]($null -eq $state.Run)
                    $out.BackTimer = [bool]$state.Timer.IsEnabled
                    $out.BackSkipDns = [bool]($control.SkipDnsBox.IsChecked -eq $true)
                    $out.BackRemember = [bool]($control.RememberBox.IsChecked -eq $true)
                    $out.BackTenant = [string]$control.TenantIdBox.Text
                    $out.BackMemoryLine = [string]$control.MemoryText.Text
                    $out.BackMemoryShown = [string]$control.MemoryPanel.Visibility
                    $out.BackFolder = [string]$control.OutputFolderBox.Text
                    $out.BackSummaryLine = [string]$control.OptionSummaryText.Text
                    $out.FirstFiles = (@(Get-ChildItem -LiteralPath $First -File | Sort-Object Name | ForEach-Object { $_.Name }) -join ',')

                    # The second read, in the same session.
                    $control.OutputFolderBox.Text = $Second
                    Invoke-UiRun -Mode Read -Parameter @{ OutputPath = $Second; SnapshotPath = $Snapshot; Html = $true }
                    $out.SecondRunScreen = [string]$state.Screen
                    $out.SecondCancel = [bool]$control.CancelButton.IsEnabled
                    Wait-TestRun
                    $out.SecondScreen = [string]$state.Screen
                    $out.SecondView = "$($state.Filter),$($control.SummaryView.Visibility)"
                    Select-UiFilter -Status All
                    $out.SecondRows = [int]$control.ResultList.Items.Count
                    $out.SecondSaved = [string]$control.OutputPathText.Text
                    $out.SecondFiles = (@(Get-ChildItem -LiteralPath $Second -File | Sort-Object Name | ForEach-Object { $_.Name }) -join ',')
                    $out.FirstFilesAfter = (@(Get-ChildItem -LiteralPath $First -File | Sort-Object Name | ForEach-Object { $_.Name }) -join ',')
                    $out.Runspace = [string]$state.Runspace.RunspaceAvailability

                    # And back once more, through the button itself.
                    $control.StartAgainButton.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent))
                    $out.LastScreen = [string]$state.Screen
                    $out.LastRows = [int]$control.ResultList.Items.Count
                }
                finally {
                    $window.Close()
                    Close-UiSession
                }
                [pscustomobject]$out
            } $Snapshot $First $Second $Memory
        }.ToString()

        $result = @(Invoke-TestStaScript -Script $script -ArgumentList @((Get-TestModuleManifest), $fixture, $first, $second, $memory))
        $result | Should -HaveCount 1
        $result[0].FirstRunScreen | Should -Be 'Run'
        $result[0].FirstMessage | Should -Be ''
        $result[0].FirstScreen | Should -Be 'Result'
        $result[0].FirstView | Should -Be 'Summary,Visible,Visible,8'
        # After a read the main action opens the report, and a plain button opens the folder.
        $result[0].FirstMain | Should -Be 'OpenReportButton'
        $result[0].FirstPlain | Should -Be 'OpenFolderButton'
        $result[0].FirstLock | Should -Be 'Collapsed,Visible'
        $result[0].FirstRows | Should -Be 24
        $result[0].FirstHeader | Should -Match 'example\.org'
        $result[0].ButtonShown | Should -BeTrue
        # Back on the start screen, with the results gone from view.
        $result[0].BackScreen | Should -Be 'Start'
        $result[0].BackRows | Should -Be 0
        # The sidebar is gone with the results, and the toolbar is that of the start screen.
        $result[0].BackSidebar | Should -Be 'Summary,Collapsed,0,0,Start,'
        $result[0].BackResult | Should -Be 0
        $result[0].BackSummary | Should -Be ''
        $result[0].BackHeader | Should -Be ''
        $result[0].BackDetail | Should -Be 'Hidden'
        $result[0].BackMessage | Should -Be 'Collapsed'
        # The worker is cleaned up.
        $result[0].BackRun | Should -BeTrue
        $result[0].BackTimer | Should -BeFalse
        # The form is as it was, and the line about the remembered tenant is fresh.
        $result[0].BackSkipDns | Should -BeTrue
        $result[0].BackRemember | Should -BeTrue
        $result[0].BackTenant | Should -Be '00000000-0000-0000-0000-00000000bbbb'
        $result[0].BackMemoryShown | Should -Be 'Visible'
        $result[0].BackMemoryLine | Should -Match '^Last read: example\.org \(tenant 00000000-0000-0000-0000-00000000bbbb\)'
        $result[0].BackSummaryLine | Should -Match 'DNS'
        # A folder that holds a report is not offered again.
        $result[0].BackFolder | Should -Not -Be $first
        $result[0].BackFolder | Should -Not -Be ''
        # Nothing was deleted.
        $result[0].FirstFiles | Should -Be 'report.html,report.md,results.json'
        $result[0].FirstFilesAfter | Should -Be 'report.html,report.md,results.json'
        # The second read works.
        $result[0].SecondRunScreen | Should -Be 'Run'
        $result[0].SecondCancel | Should -BeTrue
        $result[0].SecondScreen | Should -Be 'Result'
        $result[0].SecondView | Should -Be 'Summary,Visible'
        $result[0].SecondRows | Should -Be 24
        $result[0].SecondSaved | Should -Be "Saved to $second"
        $result[0].SecondFiles | Should -Be 'report.html,report.md,results.json'
        $result[0].Runspace | Should -Be 'Available'
        $result[0].LastScreen | Should -Be 'Start'
        $result[0].LastRows | Should -Be 0
    }
    It 'starts the About sheet on its Close button, which reads out the title, and puts no ring on the title' -Skip:$NoWpf {
        $folder = Join-Path -Path $TestDrive -ChildPath ('about-focus-' + [guid]::NewGuid().ToString('N'))
        $script = {
            param($Manifest, $Folder)
            $ErrorActionPreference = 'Stop'
            Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml, System.Windows.Forms
            Import-Module $Manifest -Force
            & (Get-Module -Name M365ChecklistReader) {
                param($Folder)
                $out = [ordered]@{}
                $window = Initialize-UiWindow -MemoryFolder $Folder
                try {
                    $control = $script:UiState.Control
                    $window.Content.Measure([System.Windows.Size]::new(1000, 680))
                    $window.Content.Arrange([System.Windows.Rect]::new(0, 0, 1000, 680))
                    $out.TitleFocusable = [bool]$control.AboutTitle.Focusable
                    $out.CloseFocusable = [bool]($control.AboutCloseButton.Focusable -and $control.AboutCloseButton.IsTabStop)
                    Show-UiAbout
                    $out.CloseName = [string][System.Windows.Automation.AutomationProperties]::GetName($control.AboutCloseButton)
                    $out.Focused = [bool]$control.AboutCloseButton.IsFocused
                    $out.TitleFocused = [bool]$control.AboutTitle.IsFocused
                    Hide-UiAbout
                    $out.Closed = [string]$control.AboutPanel.Visibility
                }
                finally {
                    $window.Close()
                    Close-UiSession
                }
                [pscustomobject]$out
            } $Folder
        }.ToString()

        $result = @(Invoke-TestStaScript -Script $script -ArgumentList @((Get-TestModuleManifest), $folder))
        $result[0].TitleFocusable | Should -BeFalse
        $result[0].CloseFocusable | Should -BeTrue
        $result[0].CloseName | Should -Be 'About Microsoft 365 Checklist Reader. Made and owned by Nexa Core Security. Close'
        $result[0].TitleFocused | Should -BeFalse
        $result[0].Closed | Should -Be 'Collapsed'
    }
}

Describe 'App window: the remembered tenant is written with no byte order mark' {
    BeforeAll {
        $module = Get-Module -Name M365ChecklistReader
    }
    It 'writes the file as UTF-8 with no byte order mark, and reads it back' {
        $folder = Join-Path -Path $TestDrive -ChildPath ('memory-mark-' + [guid]::NewGuid().ToString('N'))
        $saved = & $module { param($f) Save-UiMemory -Folder $f -TenantId '00000000-0000-0000-0000-00000000bbbb' -DefaultDomain 'example.org' -Account 'reader@example.org' } $folder
        $saved.Saved | Should -BeTrue
        $bytes = [System.IO.File]::ReadAllBytes((Join-Path -Path $folder -ChildPath 'remembered-tenant.json'))
        ('{0:X2}{1:X2}{2:X2}' -f $bytes[0], $bytes[1], $bytes[2]) | Should -Not -Be 'EFBBBF'
        [char]$bytes[0] | Should -Be '{'
        (& $module { param($f) Get-UiMemory -Folder $f } $folder).TenantId | Should -Be '00000000-0000-0000-0000-00000000bbbb'
    }
    It 'still reads a file that an earlier version wrote with a byte order mark' {
        $folder = Join-Path -Path $TestDrive -ChildPath ('memory-mark-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $folder | Out-Null
        $json = '{ "schemaVersion": 1, "remember": true, "tenantId": "00000000-0000-0000-0000-00000000bbbb", "defaultDomain": "example.org", "account": "reader@example.org" }'
        [System.IO.File]::WriteAllText((Join-Path -Path $folder -ChildPath 'remembered-tenant.json'), $json, (New-Object System.Text.UTF8Encoding $true))
        $bytes = [System.IO.File]::ReadAllBytes((Join-Path -Path $folder -ChildPath 'remembered-tenant.json'))
        ('{0:X2}{1:X2}{2:X2}' -f $bytes[0], $bytes[1], $bytes[2]) | Should -Be 'EFBBBF'
        (& $module { param($f) Get-UiMemory -Folder $f } $folder).TenantId | Should -Be '00000000-0000-0000-0000-00000000bbbb'
    }
    It 'forgets by writing empty values, also with no byte order mark' {
        $folder = Join-Path -Path $TestDrive -ChildPath ('memory-mark-' + [guid]::NewGuid().ToString('N'))
        & $module { param($f) Save-UiMemory -Folder $f -TenantId '00000000-0000-0000-0000-00000000bbbb' } $folder | Out-Null
        (& $module { param($f) Save-UiMemory -Folder $f -Forget } $folder).Saved | Should -BeTrue
        $bytes = [System.IO.File]::ReadAllBytes((Join-Path -Path $folder -ChildPath 'remembered-tenant.json'))
        [char]$bytes[0] | Should -Be '{'
        (& $module { param($f) Get-UiMemory -Folder $f } $folder) | Should -BeNullOrEmpty
    }
}

Describe 'App window: Escape, Enter and Cancel during a read' {
    BeforeAll {
        $module = Get-Module -Name M365ChecklistReader
        $plan = @(
            [pscustomobject]@{ Key = 'GraphSignIn'; SignIn = $true; Text = 'Signing in to Microsoft Graph.' }
            [pscustomobject]@{ Key = 'ExchangeSignIn'; SignIn = $true; Text = 'Signing in to Exchange Online.' }
            [pscustomobject]@{ Key = 'Users'; SignIn = $false; Text = 'Reading users.' }
            [pscustomobject]@{ Key = 'Dns'; SignIn = $false; Text = 'Looking up DNS records.' }
        )
    }
    It 'has no button that Escape presses by itself' {
        $elements = @((Get-TestXamlDocument).SelectNodes('//*'))
        @($elements | Where-Object { $_.GetAttribute('IsCancel') -ne '' }) | Should -HaveCount 0
    }
    It 'says that a sign-in has finished only when a sign-in step lies behind: step <Index>' -ForEach @(
        @{ Index = -1; Expected = $false }
        @{ Index = 0; Expected = $false }
        @{ Index = 1; Expected = $true }
        @{ Index = 2; Expected = $true }
        @{ Index = 3; Expected = $true }
    ) {
        (& $module { param($p, $i) Test-UiSignInFinished -Plan $p -CurrentIndex $i } $plan $Index) | Should -Be $Expected
    }
    It 'never says so for a plan with no sign-in' {
        $offline = @([pscustomobject]@{ Key = 'LoadSnapshot'; SignIn = $false; Text = 'Loading.' }, [pscustomobject]@{ Key = 'Evaluate'; SignIn = $false; Text = 'Evaluating.' })
        (& $module { param($p) Test-UiSignInFinished -Plan $p -CurrentIndex 1 } $offline) | Should -BeFalse
    }
    It 'decides what a key does: <Name>' -ForEach @(
        @{ Name = 'F1 opens About'; Key = 'F1'; About = $false; Message = $false; Screen = 'Start'; Running = $false; Expected = 'OpenAbout' }
        @{ Name = 'F1 does nothing while About is open'; Key = 'F1'; About = $true; Message = $false; Screen = 'Start'; Running = $false; Expected = '' }
        @{ Name = 'Escape closes About first'; Key = 'Escape'; About = $true; Message = $true; Screen = 'Run'; Running = $true; Expected = 'CloseAbout' }
        @{ Name = 'Escape closes a message before anything else'; Key = 'Escape'; About = $false; Message = $true; Screen = 'Run'; Running = $true; Expected = 'CloseMessage' }
        @{ Name = 'Escape closes a message on the start screen'; Key = 'Escape'; About = $false; Message = $true; Screen = 'Start'; Running = $false; Expected = 'CloseMessage' }
        @{ Name = 'Escape asks to cancel a read when nothing is open'; Key = 'Escape'; About = $false; Message = $false; Screen = 'Run'; Running = $true; Expected = 'RequestCancel' }
        @{ Name = 'Escape does nothing on the start screen'; Key = 'Escape'; About = $false; Message = $false; Screen = 'Start'; Running = $false; Expected = '' }
        @{ Name = 'Escape does nothing on the results screen'; Key = 'Escape'; About = $false; Message = $false; Screen = 'Result'; Running = $false; Expected = '' }
        @{ Name = 'Enter is left to the control with the focus'; Key = 'Return'; About = $false; Message = $false; Screen = 'Run'; Running = $true; Expected = '' }
    ) {
        (& $module { param($k, $a, $m, $s, $r) Get-UiKeyAction -Key $k -AboutOpen $a -MessageOpen $m -Screen $s -Running $r } $Key $About $Message $Screen $Running) | Should -BeExactly $Expected
    }
    It 'gives the two questions a kind, a title and two answers' {
        $cancel = & $module { Get-UiQuestion -Kind CancelRead }
        $cancel.Kind | Should -BeExactly 'CancelRead'
        $cancel.Title | Should -BeExactly 'Stop the read?'
        (@($cancel.Action) -join ',') | Should -BeExactly 'StopRead,KeepReading'
        $cancel.Advice | Should -Match 'signed in'
        $close = & $module { Get-UiQuestion -Kind CloseDuringRead }
        $close.Kind | Should -BeExactly 'CloseDuringRead'
        (@($close.Action) -join ',') | Should -BeExactly 'StopAndClose,KeepReading'
        # Each answer is a verb that says what it does.
        (& $module { Get-UiMessageAction -Name StopRead }) | Should -BeExactly 'Stop Read'
        (& $module { Get-UiMessageAction -Name KeepReading }) | Should -BeExactly 'Keep Reading'
    }
    It 'walks through Escape, Enter and Cancel in the window' -Skip:$NoWpf {
        $folder = Join-Path -Path $TestDrive -ChildPath ('keys-' + [guid]::NewGuid().ToString('N'))
        $script = {
            param($Manifest, $Folder)
            $ErrorActionPreference = 'Stop'
            Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml, System.Windows.Forms
            Import-Module $Manifest -Force
            & (Get-Module -Name M365ChecklistReader) {
                param($Folder)
                function Wait-TestTick {
                    param([int]$Count = 3)
                    for ($index = 0; $index -lt $Count; $index++) {
                        $frame = [System.Windows.Threading.DispatcherFrame]::new()
                        $stop = [System.Windows.Threading.DispatcherOperationCallback] { param($f) $f.Continue = $false; $null }
                        [void][System.Windows.Threading.Dispatcher]::CurrentDispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::Background, $stop, $frame)
                        [System.Windows.Threading.Dispatcher]::PushFrame($frame)
                        Start-Sleep -Milliseconds 120
                    }
                }
                function Send-TestKey {
                    # What the window does with a key, as its own handler does it.
                    param([string]$Name)
                    [void](Invoke-UiKey -Key $Name)
                    Wait-TestTick -Count 1
                }
                # A worker that reads nothing: it says its steps and then waits to be stopped.
                $script:UiWorkerScript = {
                    param([string]$ManifestPath, [hashtable]$Parameter)
                    foreach ($text in @($Parameter.TestSteps)) {
                        Write-Information -MessageData $text -Tags 'M365ChecklistReaderStep'
                        Start-Sleep -Milliseconds 150
                    }
                    Start-Sleep -Seconds 90
                }
                $out = [ordered]@{}
                $window = Initialize-UiWindow -MemoryFolder (Join-Path -Path $Folder -ChildPath 'memory')
                try {
                    # Shown, so that the focus can move, but not brought to the front.
                    $window.ShowActivated = $false
                    $window.Show()
                    Wait-TestTick -Count 2
                    $state = $script:UiState
                    $control = $state.Control
                    $plan = @(Get-StepPlan)
                    $signIn = @($plan | Where-Object { $_.SignIn } | ForEach-Object { [string]$_.Text })
                    $firstData = [string]@($plan | Where-Object { -not $_.SignIn })[0].Text

                    # Run one: still in the first sign-in. Nothing to lose, so no question.
                    Invoke-UiRun -Mode Read -Parameter @{ OutputPath = (Join-Path -Path $Folder -ChildPath 'one'); TestSteps = @($signIn[0]) }
                    Wait-TestTick -Count 6
                    $out.RunFocus = [bool]$control.RunStepText.IsFocused
                    $out.CancelFocus = [bool]$control.CancelButton.IsFocused
                    $out.CancelIsCancel = [bool]($control.CancelButton.IsCancel -or $control.CancelButton.IsDefault)
                    Send-TestKey -Name Return
                    $out.AfterEnterCancelled = [bool]$state.Run.CancelRequested
                    Send-TestKey -Name Escape
                    $out.EarlyEscapeCancelled = [bool]($null -eq $state.Run -or $state.Run.CancelRequested)
                    $out.EarlyEscapeMessage = [string]$control.MessagePanel.Visibility
                    $deadline = (Get-Date).AddSeconds(40)
                    while ($null -ne $state.Run -and (Get-Date) -lt $deadline) { Wait-TestTick -Count 1 }
                    $out.RunOneEnded = [bool]($null -eq $state.Run)
                    Hide-UiMessage -KeepFocus

                    # Run two: both sign-ins are behind. Escape asks first.
                    Invoke-UiRun -Mode Read -Parameter @{ OutputPath = (Join-Path -Path $Folder -ChildPath 'two'); TestSteps = @($signIn + $firstData) }
                    $deadline = (Get-Date).AddSeconds(20)
                    while ([int]$state.Run.CurrentIndex -lt $signIn.Count -and (Get-Date) -lt $deadline) { Wait-TestTick -Count 1 }
                    $out.StepReached = [bool]([int]$state.Run.CurrentIndex -ge $signIn.Count)
                    Send-TestKey -Name Escape
                    $out.AskTitle = [string]$control.MessageTitle.Text
                    $out.AskShown = [string]$control.MessagePanel.Visibility
                    $out.AskCancelled = [bool]$state.Run.CancelRequested
                    # The first button in the window file stands at the far edge and is the default.
                    $out.AskButtons = "$($control.MessageAction1.Tag),$($control.MessageAction2.Tag)"
                    $out.AskDefault = "$($control.MessageAction1.IsDefault),$($control.MessageAction2.IsDefault)"
                    $out.AskFocus = [bool]$control.MessageAction1.IsFocused
                    $out.AskClose = [string]$control.MessageCloseButton.Visibility
                    $out.AskSpoken = [string][System.Windows.Automation.AutomationProperties]::GetName($control.MessageAction1)
                    $out.AskUnder = "$($control.RunPanel.IsEnabled),$($control.Toolbar.IsEnabled)"
                    # Escape again closes the question and keeps reading.
                    Send-TestKey -Name Escape
                    $out.SecondEscapeShown = [string]$control.MessagePanel.Visibility
                    $out.SecondEscapeCancelled = [bool]$state.Run.CancelRequested
                    $out.SecondEscapeUnder = "$($control.RunPanel.IsEnabled),$($control.Toolbar.IsEnabled)"
                    $out.SecondEscapeFocus = [bool]$control.RunStepText.IsFocused
                    # The window is asked to close: a question, and Escape means keep reading.
                    $out.MayClose = [bool](Invoke-UiCloseRequest)
                    $out.CloseTitle = [string]$control.MessageTitle.Text
                    Send-TestKey -Name Escape
                    $out.CloseEscapeShown = [string]$control.MessagePanel.Visibility
                    $out.CloseEscapeCancelled = [bool]$state.Run.CancelRequested
                    $out.CloseEscapeWhenStopped = [bool]$state.CloseWhenStopped
                    # The Cancel button asks too. 'Keep Reading', the default, keeps reading.
                    $control.CancelButton.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent))
                    $out.ButtonAskTitle = [string]$control.MessageTitle.Text
                    $out.ButtonAskCancelled = [bool]$state.Run.CancelRequested
                    $control.MessageAction1.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent))
                    $out.KeepShown = [string]$control.MessagePanel.Visibility
                    $out.KeepCancelled = [bool]$state.Run.CancelRequested
                    # And 'Stop Read' stops.
                    $control.CancelButton.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent))
                    $out.StopLabel = [string]$control.MessageAction2.Content
                    $control.MessageAction2.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent))
                    $out.StopCancelled = [bool]($null -eq $state.Run -or $state.Run.CancelRequested)
                    $deadline = (Get-Date).AddSeconds(40)
                    while ($null -ne $state.Run -and (Get-Date) -lt $deadline) { Wait-TestTick -Count 1 }
                    $out.RunTwoEnded = [bool]($null -eq $state.Run)
                    $out.EndScreen = [string]$state.Screen
                }
                finally {
                    $window.Close()
                    Close-UiSession
                }
                [pscustomobject]$out
            } $Folder
        }.ToString()

        $result = @(Invoke-TestStaScript -Script $script -ArgumentList @((Get-TestModuleManifest), $folder))
        $result | Should -HaveCount 1
        # The focus starts on the words of the step, not on Cancel, so Enter cancels nothing.
        $result[0].RunFocus | Should -BeTrue
        $result[0].CancelFocus | Should -BeFalse
        $result[0].CancelIsCancel | Should -BeFalse
        $result[0].AfterEnterCancelled | Should -BeFalse
        # Before any sign-in has finished there is nothing to lose: Escape cancels at once.
        $result[0].EarlyEscapeCancelled | Should -BeTrue
        $result[0].RunOneEnded | Should -BeTrue
        # After a sign-in, Escape asks.
        $result[0].StepReached | Should -BeTrue
        $result[0].AskShown | Should -Be 'Visible'
        $result[0].AskTitle | Should -Be 'Stop the read?'
        $result[0].AskCancelled | Should -BeFalse
        # The question is a sheet. Stopping loses the sign-in, so the safe answer is the
        # default: it has the focus, and it reads out the question before its own words.
        $result[0].AskButtons | Should -Be 'KeepReading,StopRead'
        $result[0].AskDefault | Should -Be 'True,False'
        $result[0].AskFocus | Should -BeTrue
        $result[0].AskClose | Should -Be 'Collapsed'
        $result[0].AskSpoken | Should -Match '^Stop the read\?\. You have signed in.*\. Keep Reading$'
        # What is under the sheet is switched off, and comes back with the focus.
        $result[0].AskUnder | Should -Be 'False,False'
        $result[0].SecondEscapeUnder | Should -Be 'True,True'
        $result[0].SecondEscapeFocus | Should -BeTrue
        $result[0].SecondEscapeShown | Should -Be 'Collapsed'
        $result[0].SecondEscapeCancelled | Should -BeFalse
        # While the app asks whether to close, Escape keeps reading.
        $result[0].MayClose | Should -BeFalse
        $result[0].CloseTitle | Should -Match 'still going'
        $result[0].CloseEscapeShown | Should -Be 'Collapsed'
        $result[0].CloseEscapeCancelled | Should -BeFalse
        $result[0].CloseEscapeWhenStopped | Should -BeFalse
        $result[0].ButtonAskTitle | Should -Be 'Stop the read?'
        $result[0].ButtonAskCancelled | Should -BeFalse
        $result[0].KeepShown | Should -Be 'Collapsed'
        $result[0].KeepCancelled | Should -BeFalse
        $result[0].StopLabel | Should -Be 'Stop Read'
        $result[0].StopCancelled | Should -BeTrue
        $result[0].RunTwoEnded | Should -BeTrue
        $result[0].EndScreen | Should -Be 'Start'
        # Nothing was written.
        Test-Path -LiteralPath (Join-Path -Path $folder -ChildPath 'one') | Should -BeFalse
        Test-Path -LiteralPath (Join-Path -Path $folder -ChildPath 'two') | Should -BeFalse
    }
}

Describe 'App window: the key for the filter moves the focus to it' {
    It 'gives the heading of the sidebar a key that leads to the source list' {
        $list = @((Get-TestXamlDocument).SelectNodes('//*') | Where-Object { (Get-TestXamlName -Element $_) -eq 'SidebarList' })[0]
        $label = @($list.SelectNodes('.//*[local-name()="Label"]'))
        $label | Should -HaveCount 1
        $label[0].GetAttribute('Target') | Should -Be '{Binding ElementName=SidebarList}'
        $label[0].GetAttribute('Content') | Should -BeExactly '_Checks'
        # The arrow keys and a typed letter are the list's own.
        $list.GetAttribute('TextSearch.TextPath') | Should -Be 'StatusLabel'
        @((Get-TestXamlDocument).SelectNodes('//*') | Where-Object { (Get-TestXamlName -Element $_) -eq 'ResultList' })[0].GetAttribute('TextSearch.TextPath') | Should -Be 'SearchText'
    }
    It 'moves the focus to the chosen row when the key of the heading is used' -Skip:$NoWpf {
        $folder = Join-Path -Path $TestDrive -ChildPath ('filter-key-' + [guid]::NewGuid().ToString('N'))
        $json = ConvertTo-Json -InputObject @(Test-M365Checklist -Snapshot (Get-TestSnapshot -Name 'poor-tenant')) -Depth 6
        $script = {
            param($Manifest, $Folder, $Json)
            $ErrorActionPreference = 'Stop'
            Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml, System.Windows.Forms
            Import-Module $Manifest -Force
            & (Get-Module -Name M365ChecklistReader) {
                param($Folder, $Json)
                $out = [ordered]@{}
                $window = Initialize-UiWindow -MemoryFolder (Join-Path -Path $Folder -ChildPath 'memory')
                try {
                    # Shown, so that the focus can move, but not brought to the front.
                    $window.ShowActivated = $false
                    $window.Show()
                    $state = $script:UiState
                    $control = $state.Control
                    $state.Result = @(ConvertFrom-Json -InputObject $Json)
                    $state.Row = @(ConvertTo-UiResultRow -Result $state.Result)
                    $list = [System.Collections.ArrayList]::new()
                    foreach ($row in @(Get-UiSidebarRow -Result $state.Result)) { [void]$list.Add($row) }
                    $control.SidebarList.ItemsSource = $list
                    Show-UiScreen -Name Result
                    Select-UiFilter -Status Manual
                    $window.UpdateLayout()
                    [void]$control.StartAgainButton.Focus()
                    $out.Before = [bool]$control.StartAgainButton.IsFocused
                    # What the access key of a label does: it gives the focus to the target of the label.
                    [void]$control.SidebarList.Focus()
                    $chosen = $control.SidebarList.ItemContainerGenerator.ContainerFromIndex($control.SidebarList.SelectedIndex)
                    $out.Chosen = [string]$control.SidebarList.SelectedItem.Status
                    $out.After = [bool]$chosen.IsFocused
                    $out.ListKeeps = [bool]$control.SidebarList.IsFocused
                    $out.ListTabStop = [bool][System.Windows.Input.KeyboardNavigation]::GetIsTabStop($control.SidebarList)
                    $out.RowName = [string][System.Windows.Automation.AutomationProperties]::GetName($chosen)
                    # The same for the list of checks, which Show-UiCheck uses.
                    Show-UiCheck -Id ([string]$state.Row[2].Id)
                    $row = $control.ResultList.ItemContainerGenerator.ContainerFromIndex($control.ResultList.SelectedIndex)
                    $out.CheckId = ([string]$control.ResultList.SelectedItem.Id -eq [string]$state.Row[2].Id)
                    $out.CheckFocused = [bool]$row.IsFocused
                }
                finally {
                    $window.Close()
                    Close-UiSession
                }
                [pscustomobject]$out
            } $Folder $Json
        }.ToString()
        $result = @(Invoke-TestStaScript -Script $script -ArgumentList @((Get-TestModuleManifest), $folder, $json))
        $result[0].Before | Should -BeTrue
        $result[0].Chosen | Should -Be 'Manual'
        $result[0].After | Should -BeTrue
        $result[0].ListKeeps | Should -BeFalse
        $result[0].ListTabStop | Should -BeFalse
        # A row of the sidebar says its word and its number.
        $result[0].RowName | Should -Be 'Manual check: 8 checks'
        $result[0].CheckId | Should -BeTrue
        $result[0].CheckFocused | Should -BeTrue
    }
}

Describe 'App window: the detail of a check says what the report says' {
    BeforeAll {
        $module = Get-Module -Name M365ChecklistReader
        $poorResults = @(Test-M365Checklist -Snapshot (Get-TestSnapshot -Name 'poor-tenant'))
        $goodResults = @(Test-M365Checklist -Snapshot (Get-TestSnapshot -Name 'good-tenant'))
        $poorRows = @(& $module { param($r) ConvertTo-UiResultRow -Result $r } $poorResults)
        $goodRows = @(& $module { param($r) ConvertTo-UiResultRow -Result $r } $goodResults)
    }
    It 'uses the status words of the result, so a partly automated pass says what it covers' {
        $partly = @($goodResults | Where-Object { $_.Status -eq 'Pass' -and $_.Automation -eq 'Partly automated' })
        $partly.Count | Should -BeGreaterThan 0
        foreach ($result in $partly) {
            $row = @($goodRows | Where-Object { $_.Id -eq $result.Id })[0]
            $row.StatusLabel | Should -BeExactly 'Pass: the part the tool can measure'
            $row.AccessibleName | Should -Match 'Status: Pass: the part the tool can measure\.$'
        }
        $full = @($goodResults | Where-Object { $_.Status -eq 'Pass' -and $_.Automation -eq 'Automated' })[0]
        @($goodRows | Where-Object { $_.Id -eq $full.Id })[0].StatusLabel | Should -BeExactly 'Pass'
        foreach ($row in @($goodRows) + @($poorRows)) {
            $result = @(@($goodResults) + @($poorResults) | Where-Object { $_.Id -eq $row.Id -and $_.Status -eq $row.Status })[0]
            $row.StatusLabel | Should -BeExactly $result.StatusLabel
        }
    }
    It 'falls back to the plain words for a result from an older version' {
        $old = [pscustomobject]@{ Id = 'A5'; Number = 5; Group = 'A'; GroupTitle = 'Admins'; Title = 'T'; Status = 'Pass'; Evidence = @(); Detail = 'Found. Confirm.'; CisReference = ''; Licence = ''; Automation = 'Automated'; DataSource = '' }
        $row = @(& $module { param($r) ConvertTo-UiResultRow -Result $r } $old)[0]
        $row.StatusLabel | Should -BeExactly 'Pass'
        $row.Finding | Should -BeExactly 'Found. Confirm.'
        $row.NextStep | Should -BeExactly ''
        $row.ToConfirm | Should -BeExactly ''
    }
    It 'carries the finding, the next step and what is still to confirm on their own' {
        foreach ($result in $poorResults) {
            $row = @($poorRows | Where-Object { $_.Id -eq $result.Id })[0]
            $row.Finding | Should -BeExactly $result.Finding
            $row.ToConfirm | Should -BeExactly $result.ToConfirm
            if (@('Fail', 'Warning') -contains $result.Status) { $row.NextStep | Should -BeExactly $result.NextStep }
            else { $row.NextStep | Should -BeExactly '' }
        }
        @($poorRows | Where-Object { $_.NextStep -ne '' }).Count | Should -BeGreaterThan 5
        @($poorRows | Where-Object { $_.ToConfirm -ne '' }).Count | Should -BeGreaterThan 5
    }
    It 'copies the next step and what is still to confirm' {
        $row = @($poorRows | Where-Object { $_.NextStep -ne '' -and $_.ToConfirm -ne '' })[0]
        $row | Should -Not -BeNullOrEmpty
        $lines = @((& $module { param($row) Get-UiDetailCopyText -Row $row } $row) -split "`r`n")
        $lines[3] | Should -BeExactly $row.Finding
        $lines | Should -Contain "Next step: $($row.NextStep)"
        $lines | Should -Contain "Still to confirm: $($row.ToConfirm)"
        # Nothing is said twice.
        @($lines | Where-Object { $_ -eq $row.Detail }) | Should -HaveCount 0
    }
    It 'leaves both parts out of the copy when a check has neither' {
        $row = @($goodRows | Where-Object { $_.NextStep -eq '' -and $_.ToConfirm -eq '' })[0]
        $row | Should -Not -BeNullOrEmpty
        $text = & $module { param($row) Get-UiDetailCopyText -Row $row } $row
        $text | Should -Not -Match 'Next step:'
        $text | Should -Not -Match 'Still to confirm:'
    }
    It 'has a place for both parts in the detail pane, each under a heading' {
        $elements = @((Get-TestXamlDocument).SelectNodes('//*'))
        $names = @($elements | ForEach-Object { Get-TestXamlName -Element $_ })
        foreach ($name in @('DetailNextSection', 'DetailNext', 'DetailConfirmSection', 'DetailConfirm')) { $names | Should -Contain $name }
        $names.IndexOf('DetailText') | Should -BeLessThan $names.IndexOf('DetailNextSection')
        $names.IndexOf('DetailConfirmSection') | Should -BeLessThan $names.IndexOf('DetailEvidenceSection')
        @($elements | Where-Object { $_.GetAttribute('Text') -ceq 'Next step' }) | Should -HaveCount 1
        @($elements | Where-Object { $_.GetAttribute('Text') -ceq 'Still to confirm' }) | Should -HaveCount 1
    }
    It 'fills the detail pane and hides a part with nothing to say' -Skip:$NoWpf {
        $folder = Join-Path -Path $TestDrive -ChildPath ('detail-' + [guid]::NewGuid().ToString('N'))
        $script = {
            param($Manifest, $Folder, $Json)
            $ErrorActionPreference = 'Stop'
            Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml, System.Windows.Forms
            Import-Module $Manifest -Force
            & (Get-Module -Name M365ChecklistReader) {
                param($Folder, $Json)
                $out = [ordered]@{}
                $window = Initialize-UiWindow -MemoryFolder (Join-Path -Path $Folder -ChildPath 'memory')
                try {
                    $window.Content.Measure([System.Windows.Size]::new(1000, 680))
                    $window.Content.Arrange([System.Windows.Rect]::new(0, 0, 1000, 680))
                    $state = $script:UiState
                    $control = $state.Control
                    $rows = @(ConvertTo-UiResultRow -Result @(ConvertFrom-Json -InputObject $Json))
                    $list = [System.Collections.ArrayList]::new()
                    foreach ($row in $rows) { [void]$list.Add($row) }
                    $control.ResultList.ItemsSource = $list
                    $control.ResultList.SelectedIndex = 0
                    Show-UiResultDetail
                    $out.Text1 = [string]$control.DetailText.Text
                    $out.Next1 = [string]$control.DetailNext.Text
                    $out.NextShown1 = [string]$control.DetailNextSection.Visibility
                    $out.Confirm1 = [string]$control.DetailConfirm.Text
                    $out.ConfirmShown1 = [string]$control.DetailConfirmSection.Visibility
                    $control.ResultList.SelectedIndex = 1
                    Show-UiResultDetail
                    $out.Text2 = [string]$control.DetailText.Text
                    $out.NextShown2 = [string]$control.DetailNextSection.Visibility
                    $out.ConfirmShown2 = [string]$control.DetailConfirmSection.Visibility
                }
                finally {
                    $window.Close()
                    Close-UiSession
                }
                [pscustomobject]$out
            } $Folder $Json
        }.ToString()
        $with = @($poorResults | Where-Object { $_.NextStep -ne '' -and $_.ToConfirm -ne '' })[0]
        $without = @($goodResults | Where-Object { $_.Status -eq 'Pass' -and [string]$_.ToConfirm -eq '' })[0]
        $json = ConvertTo-Json -InputObject @($with, $without) -Depth 6
        $result = @(Invoke-TestStaScript -Script $script -ArgumentList @((Get-TestModuleManifest), $folder, $json))
        $result[0].Text1 | Should -BeExactly $with.Finding
        $result[0].Next1 | Should -BeExactly $with.NextStep
        $result[0].NextShown1 | Should -Be 'Visible'
        $result[0].Confirm1 | Should -BeExactly $with.ToConfirm
        $result[0].ConfirmShown1 | Should -Be 'Visible'
        $result[0].Text2 | Should -BeExactly $without.Finding
        $result[0].NextShown2 | Should -Be 'Collapsed'
        $result[0].ConfirmShown2 | Should -Be 'Collapsed'
    }
    It 'says "1 more line" and not "1 more lines"' {
        $lines = @(1..41 | ForEach-Object { "Line $_" })
        $view = @(& $module { param($lines) Get-UiEvidenceView -Evidence $lines } $lines)
        $view[40] | Should -BeExactly '1 more line is not shown here. The report has every line, and Copy copies every line.'
    }
}

Describe 'App window: an earlier read is looked at without writing anything' {
    BeforeAll {
        $module = Get-Module -Name M365ChecklistReader
        # A copy, as a person would have it. The file in the tests folder is the example.
        $fixture = Join-Path -Path $TestDrive -ChildPath 'snapshot.json'
        Copy-Item -LiteralPath (Join-Path -Path $PSScriptRoot -ChildPath 'fixtures\poor-tenant.json') -Destination $fixture
    }
    It 'evaluates a snapshot with -NoFiles and makes no folder and no file' {
        $before = @(Get-ChildItem -LiteralPath $TestDrive -Recurse -Force | ForEach-Object { $_.FullName })
        $document = Invoke-M365ChecklistReader -SnapshotPath $fixture -NoFiles
        @($document.results) | Should -HaveCount 24
        $document.tenant.displayName | Should -Be 'Example Supplies Ltd'
        $document.tool.version | Should -Not -BeNullOrEmpty
        (@($document.PSObject.Properties.Name) -join ',') | Should -Be 'schemaVersion,tool,language,collectedAt,tenant,signedInAs,results'
        $after = @(Get-ChildItem -LiteralPath $TestDrive -Recurse -Force | ForEach-Object { $_.FullName })
        ($after -join '|') | Should -Be ($before -join '|')
    }
    It 'gives the same results as a run that writes results.json' {
        $out = Join-Path -Path $TestDrive -ChildPath ('same-' + [guid]::NewGuid().ToString('N'))
        [void](Invoke-M365ChecklistReader -SnapshotPath $fixture -OutputPath $out)
        $written = ConvertFrom-Json -InputObject (Get-Content -LiteralPath (Join-Path -Path $out -ChildPath 'results.json') -Raw -Encoding UTF8)
        $viewed = ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject (Invoke-M365ChecklistReader -SnapshotPath $fixture -NoFiles) -Depth 30)
        (ConvertTo-Json -InputObject $viewed.results -Depth 30) | Should -BeExactly (ConvertTo-Json -InputObject $written.results -Depth 30)
    }
    It 'does not take -NoFiles without a snapshot, or together with a folder to write to' {
        # Read from the command and not run: in a window that a person opened, PowerShell
        # would ask for the snapshot and the tests would wait for an answer.
        (Get-Command -Name Invoke-M365ChecklistReader).Parameters['SnapshotPath'].ParameterSets['View'].IsMandatory | Should -BeTrue
        { Invoke-M365ChecklistReader -SnapshotPath $fixture -NoFiles -OutputPath (Join-Path -Path $TestDrive -ChildPath 'never') } | Should -Throw
        { Invoke-M365ChecklistReader -SnapshotPath $fixture -NoFiles -Html } | Should -Throw
        Test-Path -LiteralPath (Join-Path -Path $TestDrive -ChildPath 'never') | Should -BeFalse
    }
    It 'returns from -NoFiles before the first line that can write' {
        $text = Get-Content -LiteralPath (Join-Path -Path (Get-TestSourceFolder) -ChildPath 'Public\Invoke-M365ChecklistReader.ps1') -Raw -Encoding UTF8
        $view = $text.IndexOf('if ($NoFiles) {')
        $view | Should -BeGreaterThan 0
        foreach ($word in @('New-Item', 'Save-TextFile -Path', '[System.IO.Directory]::Delete')) {
            $text.IndexOf($word, [System.StringComparison]::Ordinal) | Should -BeGreaterThan $view
        }
        $text.Substring($view, 400) | Should -Match '(?s)^if \(\$NoFiles\) \{.*?return \(Get-ResultDocument -Snapshot \$snapshot -Result \$viewed\)\s+\}'
    }
    It 'plans two steps for looking, and three for a report' {
        (@(& $module { Get-StepPlan -FromSnapshot -NoFiles } | ForEach-Object { $_.Key }) -join ',') | Should -Be 'LoadSnapshot,Evaluate'
        (@(& $module { Get-StepPlan -FromSnapshot } | ForEach-Object { $_.Key }) -join ',') | Should -Be 'LoadSnapshot,Evaluate,WriteReports'
    }
    It 'shows snapshots first in the picker, and does not offer every file' {
        $filter = & $module { Get-UiSnapshotFilter }
        $parts = @($filter -split '\|')
        $parts[1] | Should -BeExactly 'snapshot*.json'
        $parts | Should -Not -Contain '*.*'
        'results.json' -like $parts[1] | Should -BeFalse
        'snapshot.json' -like $parts[1] | Should -BeTrue
    }
    It 'starts the picker in the first folder that exists' {
        $there = Join-Path -Path $TestDrive -ChildPath ('reports-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $there | Out-Null
        $gone = Join-Path -Path $TestDrive -ChildPath 'no-such-folder'
        (& $module { param($c) Get-UiSnapshotStartFolder -Candidate $c } @('', $gone, $there)) | Should -BeExactly $there
        (& $module { param($c) Get-UiSnapshotStartFolder -Candidate $c } @($gone)) | Should -BeExactly ''
        (& $module { Get-UiSnapshotStartFolder -Candidate @() }) | Should -BeExactly ''
        $text = Get-Content -LiteralPath (Join-Path -Path (Get-TestUiFolder) -ChildPath 'UiWindow.ps1') -Raw -Encoding UTF8
        $text | Should -Match '(?s)function Select-UiSnapshotFile \{.*?\$dialog\.Filter = Get-UiSnapshotFilter.*?\$dialog\.InitialDirectory = \$start'
    }
    It 'says where the results are, and where a report would go' {
        (& $module { Get-UiSavedText -OutputPath 'C:\out\a' -SnapshotPath '' }) | Should -BeExactly 'Saved to C:\out\a'
        (& $module { Get-UiSavedText -OutputPath '' -SnapshotPath 'C:\old\snapshot.json' }) | Should -BeExactly 'Opened from C:\old\snapshot.json. Nothing has been written.'
        (& $module { Get-UiSaveTargetText -Folder 'C:\out\b' }) | Should -Match "^'Save a report' writes a report of this snapshot to C:\\out\\b\. "
    }
    It 'opens a snapshot, writes nothing, and writes a report only when asked' -Skip:$NoWpf {
        $folder = Join-Path -Path $TestDrive -ChildPath ('view-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $folder | Out-Null
        $target = Join-Path -Path $folder -ChildPath 'report-folder'
        $script = {
            param($Manifest, $Snapshot, $Folder, $Target)
            $ErrorActionPreference = 'Stop'
            Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml, System.Windows.Forms
            Import-Module $Manifest -Force
            & (Get-Module -Name M365ChecklistReader) {
                param($Snapshot, $Folder, $Target)
                function Wait-TestRun {
                    $state = $script:UiState
                    $deadline = (Get-Date).AddSeconds(120)
                    while ($null -ne $state.Run -and (Get-Date) -lt $deadline) {
                        $frame = [System.Windows.Threading.DispatcherFrame]::new()
                        $stop = [System.Windows.Threading.DispatcherOperationCallback] { param($f) $f.Continue = $false; $null }
                        [void][System.Windows.Threading.Dispatcher]::CurrentDispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::Background, $stop, $frame)
                        [System.Windows.Threading.Dispatcher]::PushFrame($frame)
                        Start-Sleep -Milliseconds 50
                    }
                }
                function Get-TestFileList { (@(Get-ChildItem -LiteralPath $Folder -Recurse -Force | Where-Object { $_.FullName -notlike '*\memory*' } | ForEach-Object { $_.Name }) -join ',') }
                $out = [ordered]@{}
                $window = Initialize-UiWindow -MemoryFolder (Join-Path -Path $Folder -ChildPath 'memory')
                try {
                    $state = $script:UiState
                    $control = $state.Control
                    # A folder that could not be written to does not stand in the way of looking.
                    $control.OutputFolderBox.Text = 'not a path at all'
                    Invoke-UiOpenSnapshot -Path $Snapshot
                    $out.Mode = [string]$state.Run.Mode
                    $out.Steps = @($control.RunStepList.ItemsSource).Count
                    $out.RunHelp = [string]$control.RunHelp.Text
                    Wait-TestRun
                    $out.Screen = [string]$state.Screen
                    $out.Message = [string]$control.MessageTitle.Text
                    # The results open on the summary. The list holds every check once 'All' is chosen.
                    $out.View = "$($state.Filter),$($control.SummaryView.Visibility)"
                    Select-UiFilter -Status All
                    $out.Rows = [int]$control.ResultList.Items.Count
                    $main = { (@($control.SaveReportButton, $control.OpenReportButton, $control.OpenFolderButton | Where-Object { $_.Visibility -eq 'Visible' -and $_.Style -eq $window.FindResource('Button.Prominent.Small') } | ForEach-Object { $_.Name }) -join ',') }
                    $out.Main = (& $main)
                    $out.Default = (@($control.SaveReportButton, $control.OpenReportButton, $control.OpenFolderButton, $control.ReadButton | Where-Object { $_.IsDefault }).Count)
                    $out.TargetShown0 = [string]$control.SaveTargetNote.Visibility
                    $out.Saved = [string]$control.OutputPathText.Text
                    $out.OutputPath = [string]$state.OutputPath
                    $out.Report = [string]$control.OpenReportButton.Visibility
                    $out.OpenFolder = [string]$control.OpenFolderButton.Visibility
                    $out.Save = [string]$control.SaveReportButton.Visibility
                    $out.Target = [string]$control.SaveTargetNote.Text
                    $out.Heading = [string]$control.HeaderContext.Text
                    $out.FilesAfterView = Get-TestFileList

                    # Back, choose a folder, look again, and ask for the report.
                    Invoke-UiStartAgain
                    $control.OutputFolderBox.Text = $Target
                    Invoke-UiOpenSnapshot -Path $Snapshot
                    Wait-TestRun
                    $out.TargetShown = [string]$control.SaveTargetNote.Text
                    $out.FilesBeforeSave = Get-TestFileList
                    $control.SaveReportButton.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent))
                    $out.SaveMode = [string]$state.Run.Mode
                    $out.SaveTitle = [string]$control.RunTitle.Text
                    Wait-TestRun
                    $out.SavedScreen = [string]$state.Screen
                    $out.SavedMessage = [string]$control.MessageTitle.Text
                    $out.SavedText = [string]$control.OutputPathText.Text
                    $out.SaveAfter = [string]$control.SaveReportButton.Visibility
                    $out.OpenFolderAfter = [string]$control.OpenFolderButton.Visibility
                    $out.ReportAfter = [string]$control.OpenReportButton.Visibility
                    $out.MainAfter = (& $main)
                    $out.TargetAfter = [string]$control.SaveTargetNote.Visibility
                    Select-UiFilter -Status All
                    $out.RowsAfter = [int]$control.ResultList.Items.Count
                    $out.FilesAfterSave = (@(Get-ChildItem -LiteralPath $Target -File | Sort-Object Name | ForEach-Object { $_.Name }) -join ',')

                    # Saving again into the same folder is refused, and the results stay on screen.
                    $state.SnapshotPath = $Snapshot
                    $control.OutputFolderBox.Text = $Target
                    Invoke-UiSaveReport
                    Wait-TestRun
                    $out.AgainScreen = [string]$state.Screen
                    $out.AgainTitle = [string]$control.MessageTitle.Text
                    $out.AgainAdvice = [string]$control.MessageAdvice.Text
                    $out.AgainFolder = [string]$control.OutputFolderBox.Text
                    $out.AgainFiles = (@(Get-ChildItem -LiteralPath $Target -File | Sort-Object Name | ForEach-Object { $_.Name }) -join ',')
                }
                finally {
                    $window.Close()
                    Close-UiSession
                }
                [pscustomobject]$out
            } $Snapshot $Folder $Target
        }.ToString()
        $result = @(Invoke-TestStaScript -Script $script -ArgumentList @((Get-TestModuleManifest), $fixture, $folder, $target))
        $result | Should -HaveCount 1
        $result[0].Mode | Should -Be 'View'
        $result[0].Steps | Should -Be 2
        $result[0].RunHelp | Should -Match 'nothing is written'
        $result[0].Message | Should -Be ''
        $result[0].Screen | Should -Be 'Result'
        $result[0].View | Should -Be 'Summary,Visible'
        $result[0].Rows | Should -Be 24
        # The one main action is 'Save a Report...'. Enter presses no button here.
        $result[0].Main | Should -Be 'SaveReportButton'
        $result[0].Default | Should -Be 0
        $result[0].TargetShown0 | Should -Be 'Visible'
        $result[0].Saved | Should -Be "Opened from $fixture. Nothing has been written."
        $result[0].OutputPath | Should -Be ''
        $result[0].Report | Should -Be 'Collapsed'
        $result[0].OpenFolder | Should -Be 'Collapsed'
        $result[0].Save | Should -Be 'Visible'
        $result[0].Heading | Should -Match 'Example Supplies Ltd'
        # Nothing at all was written by looking.
        $result[0].FilesAfterView | Should -Be ''
        $result[0].FilesBeforeSave | Should -Be ''
        $result[0].TargetShown | Should -Match ([regex]::Escape($target))
        # The report is written when the person asks, through the same command as always.
        $result[0].SaveMode | Should -Be 'Snapshot'
        $result[0].SaveTitle | Should -Be 'Saving the report'
        $result[0].SavedMessage | Should -Be ''
        $result[0].SavedScreen | Should -Be 'Result'
        $result[0].SavedText | Should -Be "Saved to $target"
        $result[0].SaveAfter | Should -Be 'Collapsed'
        $result[0].OpenFolderAfter | Should -Be 'Visible'
        $result[0].ReportAfter | Should -Be 'Visible'
        # Once saved, the main action opens the report.
        $result[0].MainAfter | Should -Be 'OpenReportButton'
        $result[0].TargetAfter | Should -Be 'Collapsed'
        $result[0].RowsAfter | Should -Be 24
        $result[0].FilesAfterSave | Should -Be 'report.html,report.md,results.json'
        $result[0].AgainScreen | Should -Be 'Start'
        $result[0].AgainTitle | Should -Be 'The report was not saved'
        $result[0].AgainAdvice | Should -Match 'already holds a file'
        $result[0].AgainFolder | Should -Not -Be $target
        $result[0].AgainFiles | Should -Be 'report.html,report.md,results.json'
    }
}

Describe 'App window: the folder the person chose is kept' {
    BeforeAll {
        $module = Get-Module -Name M365ChecklistReader
        $now = [datetime]::new(2026, 12, 2, 14, 30, 0)
        $root = Join-Path -Path $TestDrive -ChildPath 'documents'
        $suggested = Join-Path -Path (Join-Path -Path $root -ChildPath 'M365 Checklist Reader') -ChildPath '2026-12-02 1400'
        function Get-TestNext {
            param($Current, $Used, $ChosenParent = '')
            & $module { param($c, $s, $u, $p, $r, $n) Get-UiNextOutputFolder -Current $c -Suggested $s -Used $u -ChosenParent $p -DefaultRoot $r -Now $n } $Current $suggested $Used $ChosenParent $root $now
        }
    }
    It 'makes a new suggestion in the usual place when the suggestion was not touched' {
        $next = Get-TestNext -Current $suggested -Used ''
        $next.Replace | Should -BeTrue
        $next.Path | Should -BeExactly (Join-Path -Path (Join-Path -Path $root -ChildPath 'M365 Checklist Reader') -ChildPath '2026-12-02 1430')
        $next.ChosenParent | Should -BeExactly ''
        $next.IsDefault | Should -BeTrue
    }
    It 'does the same after a read into the suggested folder' {
        $next = Get-TestNext -Current $suggested -Used $suggested
        $next.Path | Should -BeExactly (Join-Path -Path (Join-Path -Path $root -ChildPath 'M365 Checklist Reader') -ChildPath '2026-12-02 1430')
        $next.IsDefault | Should -BeTrue
    }
    It 'keeps a folder the person chose and has not used yet' {
        $next = Get-TestNext -Current 'D:\Clients\Example\first' -Used ''
        $next.Replace | Should -BeFalse
        $next.Path | Should -BeExactly 'D:\Clients\Example\first'
    }
    It 'offers a new dated folder beside a chosen folder that has just been used' {
        $next = Get-TestNext -Current 'D:\Clients\Example\first' -Used 'D:\Clients\Example\first'
        $next.Replace | Should -BeTrue
        $next.Path | Should -BeExactly 'D:\Clients\Example\2026-12-02 1430'
        $next.ChosenParent | Should -BeExactly 'D:\Clients\Example'
        $next.IsDefault | Should -BeFalse
        $next.Path | Should -Not -Match 'documents'
    }
    It 'stays in the chosen place for the reads after that' {
        $next = & $module { param($r, $n) Get-UiNextOutputFolder -Current 'D:\Clients\Example\2026-12-02 1400' -Suggested 'D:\Clients\Example\2026-12-02 1400' -Used 'D:\Clients\Example\2026-12-02 1400' -ChosenParent 'D:\Clients\Example' -DefaultRoot $r -Now $n } $root $now
        $next.Path | Should -BeExactly 'D:\Clients\Example\2026-12-02 1430'
        $next.ChosenParent | Should -BeExactly 'D:\Clients\Example'
    }
    It 'finds the folder above a folder from the text alone: <Path>' -ForEach @(
        @{ Path = 'D:\Clients\Example\first'; Parent = 'D:\Clients\Example' }
        @{ Path = 'D:\Clients\Example\first\'; Parent = 'D:\Clients\Example' }
        @{ Path = 'Q:\out'; Parent = 'Q:\' }
        @{ Path = '\\server\share\reports\one'; Parent = '\\server\share\reports' }
        @{ Path = 'Q:\'; Parent = '' }
        @{ Path = ''; Parent = '' }
    ) {
        (& $module { param($p) Get-UiParentFolder -Path $p } $Path) | Should -BeExactly $Parent
    }
    It 'adds a number when the dated folder is there already and holds something' {
        $parent = Join-Path -Path $TestDrive -ChildPath ('chosen-' + [guid]::NewGuid().ToString('N'))
        $taken = Join-Path -Path $parent -ChildPath '2026-12-02 1430'
        New-Item -ItemType Directory -Path $taken -Force | Out-Null
        Set-Content -LiteralPath (Join-Path -Path $taken -ChildPath 'report.md') -Value 'x'
        (& $module { param($p, $n) Get-UiDatedOutputPath -Parent $p -Now $n } $parent $now) | Should -BeExactly "$taken (2)"
    }
    It 'uses this in the window, where the box for typing a path is always shown' {
        $text = Get-Content -LiteralPath (Join-Path -Path (Get-TestUiFolder) -ChildPath 'UiWindow.ps1') -Raw -Encoding UTF8
        $text | Should -Match '(?s)function Show-UiStart \{.*?Get-UiNextOutputFolder -Current .*?\$state\.ChosenParent = \[string\]\$next\.ChosenParent'
        $text | Should -Match '(?s)function Select-UiOutputFolder \{.*?\$box\.Text = \$dialog\.SelectedPath'
        # The path can be typed without opening anything first: the box is a row of the
        # group, under its label, and nothing hides it.
        $text | Should -Not -Match 'EditFolderPanel|EditFolderButton|Show-UiFolderEditor'
        $all = @((Get-TestXamlDocument).SelectNodes('//*'))
        $box = @($all | Where-Object { (Get-TestXamlName -Element $_) -eq 'OutputFolderBox' })
        $box | Should -HaveCount 1
        $box[0].LocalName | Should -Be 'TextBox'
        $box[0].GetAttribute('Visibility') | Should -BeNullOrEmpty
        $box[0].GetAttribute('IsReadOnly') | Should -BeNullOrEmpty
        @($box[0].SelectNodes('ancestor::*') | Where-Object { $_.GetAttribute('Visibility') -ne '' -or $_.LocalName -eq 'Expander' }) | Should -HaveCount 0
        $label = @($all | Where-Object { (Get-TestXamlName -Element $_) -eq 'OutputFolderLabel' })[0]
        $label.GetAttribute('Target') | Should -Be '{Binding ElementName=OutputFolderBox}'
        $label.GetAttribute('Content') | Should -Match '_\w'
    }
}

Describe 'App window: the summary names the checks to look at first, in the order of the report' {
    BeforeAll {
        $module = Get-Module -Name M365ChecklistReader
        $poorResults = @(Test-M365Checklist -Snapshot (Get-TestSnapshot -Name 'poor-tenant'))
        $goodResults = @(Test-M365Checklist -Snapshot (Get-TestSnapshot -Name 'good-tenant'))
    }
    It 'gives the first five in the fixed order' {
        (& $module { param($r) Get-AttentionOrderText -Result $r } $poorResults) | Should -BeExactly 'Look at these first: checks 5, 1, 7, 16 and 2.'
        $order = @(& $module { param($r) Get-AttentionList -Result $r | Select-Object -First 5 | ForEach-Object { [int]$_.Number } } $poorResults)
        ($order -join ',') | Should -Be '5,1,7,16,2'
    }
    It 'says so when nothing failed, and counts what is still to do by hand' {
        (& $module { param($r) Get-AttentionOrderText -Result $r } $goodResults) | Should -BeExactly 'Nothing failed or needs a look. 14 checks are still to do by hand.'
    }
    It 'names one check on its own' {
        $one = @($poorResults | Where-Object { $_.Number -eq 12 })
        (& $module { param($r) Get-AttentionOrderText -Result $r } $one) | Should -BeExactly 'Look at this first: check 12.'
        (& $module { Get-AttentionOrderText -Result @() }) | Should -BeExactly ''
    }
    It 'has rows for them on the summary, each a button that shows its check, and a line for when there are none' {
        $elements = @((Get-TestXamlDocument).SelectNodes('//*'))
        $names = @($elements | ForEach-Object { Get-TestXamlName -Element $_ })
        $names | Should -Contain 'ResultFirstLook'
        $names.IndexOf('ResultFirstLook') | Should -BeGreaterThan $names.IndexOf('ResultSummary')
        $names.IndexOf('ResultFirstLook') | Should -BeLessThan $names.IndexOf('FirstLookSection')
        (@($names | Where-Object { $_ -match '^FirstLook\d$' }) -join ',') | Should -Be 'FirstLook1,FirstLook2,FirstLook3,FirstLook4,FirstLook5'
        & $module { $script:FirstLookCount } | Should -Be 5
        $section = @($elements | Where-Object { (Get-TestXamlName -Element $_) -eq 'FirstLookSection' })[0]
        @($section.SelectNodes('.//*[local-name()="TextBlock"]') | Where-Object { $_.GetAttribute('Text') -ceq 'Look at these first' }) | Should -HaveCount 1
        foreach ($button in @($section.SelectNodes('.//*[local-name()="Button"]'))) {
            $button.GetAttribute('AutomationProperties.Name') | Should -Be '{Binding AccessibleName}'
        }
        $code = Get-Content -LiteralPath (Join-Path -Path (Get-TestUiFolder) -ChildPath 'UiWindow.ps1') -Raw -Encoding UTF8
        $code | Should -Match '(?s)foreach \(\$button in @\(Get-UiFirstLookButton\)\) \{\s+\$button\.Add_Click\(\{ try \{ Show-UiCheck -Id \(\[string\]\$args\[0\]\.DataContext\.Id\) \}'
        # The sentence is shown only when there is no row.
        $code | Should -Match '\$control\.ResultFirstLook\.Visibility = \$\(if \(\$firstLook -eq '''' -or \$firstRow\.Count -gt 0\) \{ ''Collapsed'' \} else \{ ''Visible'' \}\)'
        $text = Get-Content -LiteralPath (Join-Path -Path (Get-TestUiFolder) -ChildPath 'UiWindow.ps1') -Raw -Encoding UTF8
        $text | Should -Match '\$firstLook = ConvertTo-UiShownText -Text \(Get-AttentionOrderText -Result \$state\.Result\)\s+\$control\.ResultFirstLook\.Text = \$firstLook'
    }
    It 'shows the extra sentence about the method of a check, as the reports do' {
        $row = @(& $module { param($r) ConvertTo-UiResultRow -Result $r } $poorResults | Where-Object { $_.Id -eq 'C13' })[0]
        $row.Method | Should -Match 'The tool checks that each domain has one SPF record'
        $row.Finding | Should -Not -Match '^The tool checks'
    }
}

Describe 'App window: what the first read of a tenant needs' {
    BeforeAll { $module = Get-Module -Name M365ChecklistReader }
    It 'names the four read permissions when the account may not read' {
        $shown = & $module { ConvertTo-UiErrorMessage -Message 'AADSTS65001: The user or administrator has not consented to use the application.' -Context Read }
        $shown.Kind | Should -Be 'MissingPermission'
        foreach ($scope in @(Get-M365ChecklistPermission | ForEach-Object { $_.Scope })) {
            $shown.Advice | Should -Match ([regex]::Escape($scope))
        }
        @(Get-M365ChecklistPermission) | Should -HaveCount 4
        $shown.Advice | Should -Match 'Microsoft Graph Command Line Tools'
        $shown.Advice | Should -Match 'Before the first read'
    }
    It 'says on the start screen that an administrator approves the permissions once' {
        $note = @((Get-TestXamlDocument).SelectNodes('//*') | Where-Object { (Get-TestXamlName -Element $_) -eq 'FirstReadNote' })
        $note | Should -HaveCount 1
        $note[0].GetAttribute('Text') | Should -Match 'an administrator approves four read permissions once'
    }
    It 'says in the set-up steps what PowerShell may ask during an install' {
        $missing = & $module { Get-UiReadyState -Prerequisite @(Get-UiPrerequisite -AvailableModule @()) -ShellName 'Windows PowerShell' -ShellVersion '5.1' }
        $missing.Intro | Should -Match 'NuGet provider'
        $missing.Intro | Should -Match 'PSGallery is untrusted'
        $missing.Intro | Should -Match 'Register-PSRepository -Default'
        $missing.Intro | Should -Match 'Answer Yes to both'
    }
}

Describe 'App window: every word comes from the table of strings' {
    BeforeAll {
        $raw = Get-TestXamlRawDocument
        $rawElements = @($raw.SelectNodes('//*'))
        $english = & $module { Get-StringTable -Language 'en' }
        # Where a window file can hold words that a person reads or hears.
        $slotNames = @('Text', 'Content', 'Header', 'ToolTip', 'Title', 'AutomationProperties.Name', 'AutomationProperties.HelpText')
        # The reviewed list of what the window file may hold as it is: names that
        # are the same in every language, and the two numbers in the boxes.
        $fixedText = @('Microsoft 365 Checklist Reader', 'Microsoft.Graph.Authentication', 'ExchangeOnlineManagement', '30', '5000')
        $slots = @(
            foreach ($element in $rawElements) {
                foreach ($slotName in $slotNames) {
                    if ($element.HasAttribute($slotName)) { [pscustomobject]@{ Element = $element.LocalName; Slot = $slotName; Value = [string]$element.GetAttribute($slotName) } }
                }
                if ($element.LocalName -eq 'Setter' -and $slotNames -contains [string]$element.GetAttribute('Property')) {
                    [pscustomobject]@{ Element = 'Setter'; Slot = [string]$element.GetAttribute('Property'); Value = [string]$element.GetAttribute('Value') }
                }
            }
        )
        # Every language that can be chosen, and the pseudo-language of the tests.
        $tables = [ordered]@{ en = $english; pseudo = (Get-TestPseudoTable -English $english) }
        foreach ($file in @(Get-ChildItem -LiteralPath (Join-Path -Path (Get-TestSourceFolder) -ChildPath 'Data\Strings') -File | Where-Object { $_.Extension -eq '.json' -and $_.BaseName -ne 'en' })) {
            $tables[$file.BaseName] = & $module { param($code) Get-StringTable -Language $code } $file.BaseName
        }
    }
    It 'holds no word of its own in the window file, apart from a short list of names' {
        $slots.Count | Should -BeGreaterThan 120
        $left = @($slots | Where-Object { $_.Value -ne '' -and $_.Value -notmatch '^\{(Binding|TemplateBinding|DynamicResource ui\.)' -and $fixedText -cnotcontains $_.Value } | ForEach-Object { "$($_.Element) $($_.Slot)=$($_.Value)" })
        ($left -join "`n") | Should -BeNullOrEmpty
        # No words between the tags of an element either.
        $inner = @($rawElements | Where-Object { @('TextBlock', 'Label', 'Button', 'AccessText', 'CheckBox', 'RadioButton', 'Expander', 'TextBox') -contains $_.LocalName } | Where-Object { @($_.SelectNodes('text()') | Where-Object { -not [string]::IsNullOrWhiteSpace($_.Value) }).Count -gt 0 })
        $inner | Should -HaveCount 0
        # Each name of the list is in the file, so that the list stays short.
        foreach ($name in $fixedText) { @($slots | Where-Object { $_.Value -ceq $name }).Count | Should -BeGreaterThan 0 -Because $name }
    }
    It 'names an entry of the table, with no numbered place, for every text of the window file' {
        $ids = @($slots | ForEach-Object { [regex]::Match($_.Value, '^\{DynamicResource (ui\.[A-Za-z0-9.]+)\}$') } | Where-Object { $_.Success } | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
        $ids.Count | Should -BeGreaterThan 100
        foreach ($id in $ids) {
            $english.ContainsKey($id) | Should -BeTrue -Because $id
            ($english[$id] -is [string]) | Should -BeTrue -Because $id
            $english[$id] | Should -Not -Match '\{\d+\}' -Because $id
        }
        # A text of the table is never a fixed resource: it must change with the language.
        (Get-TestXamlText) | Should -Not -Match '\{StaticResource ui\.'
    }
    It 'fills the resources from the table, in one place, and by the IDs the window file names' {
        $windowText = Get-Content -LiteralPath (Join-Path -Path (Get-TestUiFolder) -ChildPath 'UiWindow.ps1') -Raw -Encoding UTF8
        $windowText | Should -Match '\$resource\[\$id\] = Get-UiText -Id \$id'
        $windowText | Should -Match "WordId\s+= @\(\[regex\]::Matches\(\`$markup, '\\\{DynamicResource \(ui"
    }
    It 'puts no access key on a button of a sheet, and three dots only where a dialog opens, in every language' {
        # A sheet has few buttons: Enter presses the default one and Escape closes it.
        $ids = @($english.Keys | Where-Object { $_ -match '^ui\.(action\.[A-Za-z]+|message\.(ok|cancel)|about\.close)$' })
        $ids.Count | Should -Be 10
        foreach ($code in $tables.Keys) {
            foreach ($id in $ids) {
                $words = [string]$english[$id]
                if ($tables[$code].ContainsKey($id)) { $words = [string]$tables[$code][$id] }
                $words | Should -Not -Match '_' -Because "$id in $code"
                $opensDialog = (@('ui.action.ChooseFile', 'ui.action.ChangeFolder') -contains $id)
                ($words -match '\.\.\.') | Should -Be $opensDialog -Because "$id in $code"
            }
        }
    }
    It 'uses each access key once on the <_>, in every language' -ForEach @('StartPanel', 'RunPanel', 'ResultPanel') {
        $screenName = $_
        $screen = @($rawElements | Where-Object { (Get-TestXamlName -Element $_) -eq $screenName })[0]
        $message = @($rawElements | Where-Object { (Get-TestXamlName -Element $_) -eq 'MessagePanel' })[0]
        $tables.Keys.Count | Should -BeGreaterThan 1
        foreach ($code in $tables.Keys) {
            $table = $tables[$code]
            # The sidebar and the buttons of the toolbar belong to the results screen.
            $around = @()
            if ($screenName -eq 'ResultPanel') {
                $around = @(@($rawElements | Where-Object { (Get-TestXamlName -Element $_) -eq 'Sidebar' })[0].SelectNodes('.//*')) + @(@($rawElements | Where-Object { (Get-TestXamlName -Element $_) -eq 'Toolbar' })[0].SelectNodes('.//*'))
            }
            $keys = @(
                foreach ($element in @($screen.SelectNodes('.//*')) + @($message.SelectNodes('.//*')) + $around) {
                    $attributeNames = @('Content', 'Header')
                    if ($element.LocalName -eq 'AccessText') { $attributeNames = @('Text') }
                    foreach ($attributeName in $attributeNames) {
                        $text = [string]$element.GetAttribute($attributeName)
                        $found = [regex]::Match($text, '^\{DynamicResource (ui\.[A-Za-z0-9.]+)\}$')
                        if ($found.Success) {
                            $text = [string]$english[$found.Groups[1].Value]
                            if ($table.ContainsKey($found.Groups[1].Value)) { $text = [string]$table[$found.Groups[1].Value] }
                        }
                        $match = [regex]::Match(($text -replace '__', ''), '_(\w)')
                        if ($match.Success) { $match.Groups[1].Value.ToUpperInvariant() }
                    }
                }
            )
            $keys.Count | Should -BeGreaterThan 1 -Because $code
            (@($keys | Group-Object | Where-Object { $_.Count -gt 1 } | ForEach-Object { $_.Name }) -join ',') | Should -BeNullOrEmpty -Because "$code, $screenName"
        }
    }
    It 'keeps an access key in every language on each entry that has one in English' {
        $withKey = @($english.Keys | Where-Object { $_.StartsWith('ui.') -and $english[$_] -is [string] -and ($english[$_] -replace '__', '') -match '_\w' })
        $withKey.Count | Should -BeGreaterThan 20
        foreach ($code in $tables.Keys) {
            foreach ($id in $withKey) {
                if (-not $tables[$code].ContainsKey($id)) { continue }
                ([string]$tables[$code][$id] -replace '__', '') | Should -Match '_\w' -Because "$id in $code"
            }
        }
    }
    It 'says 1 day and 2 days in the summary of the options' {
        (& $module { Get-UiOptionSummary -Html -SignInLogDays '1' }) | Should -BeExactly '1 day of sign-in logs'
        (& $module { Get-UiOptionSummary -Html -SignInLogDays '2' }) | Should -BeExactly '2 days of sign-in logs'
        (& $module { Get-UiOptionSummary -Html -SignInLogDays 'x' }) | Should -BeExactly 'x days of sign-in logs'
    }
    It 'keeps the messages of a note, so that an open message can be said again in another language' {
        $pseudo = $tables['pseudo']
        & $module { param($t) $script:StringTableCache['fr'] = $t } $pseudo
        try {
            $note = & $module { Get-UiQuestion -Kind CancelRead }
            $note.Title | Should -BeExactly 'Stop the read?'
            $again = & $module { param($n) $script:Language = 'fr'; try { Get-UiNote -Kind ([string]$n.Kind) -Level ([string]$n.Level) -Title $n.Words.Title -Advice $n.Words.Advice -Action $n.Action } finally { $script:Language = 'en' } } $note
            $again.Title | Should -BeExactly ([string]$pseudo['ui.question.cancel.title'])
            $again.Advice | Should -BeExactly ([string]$pseudo['ui.question.cancel.advice'])
            (@($again.Action) -join ',') | Should -Be 'StopRead,KeepReading'
            $problem = & $module { (ConvertTo-UiRunParameter -OutputPath 'C:\x\y' -TenantId 'not a tenant!' -SignInLogDays '30' -MaxSignIns '5000' -Html).Issue[0] }
            $problem.Problem | Should -BeExactly 'Type an ID such as 00000000-0000-0000-0000-000000000000, or a domain name such as example.com. Or leave it empty.'
            (& $module { param($m) ConvertTo-MessageText -Message $m -Language 'fr' } $problem.Message) | Should -Match '00000000-0000-0000-0000-000000000000'
        }
        finally {
            & $module { $script:Language = 'en'; $script:StringTableCache.Remove('fr') }
        }
    }
    It 'words a step from its key, in the language asked for, and keeps the words of a step it does not know' {
        $pseudo = $tables['pseudo']
        & $module { param($t) $script:StringTableCache['fr'] = $t } $pseudo
        try {
            $plan = @(& $module { Get-StepPlan })
            $plan.Count | Should -BeGreaterThan 10
            (& $module { param($s) Get-UiStepText -Step $s } $plan[0]) | Should -BeExactly ([string]$plan[0].Text)
            (& $module { param($s) Get-UiStepText -Step $s -Language 'fr' } $plan[0]) | Should -BeExactly ([string]$pseudo["step.$($plan[0].Key)"])
            (& $module { Get-UiStepText -Step ([pscustomobject]@{ Key = 'NoSuchStep'; Text = 'Own words' }) -Language 'fr' }) | Should -BeExactly 'Own words'
            (& $module { Get-UiStepText -Step ([pscustomobject]@{ Text = 'Own words' }) }) | Should -BeExactly 'Own words'
        }
        finally {
            & $module { $script:StringTableCache.Remove('fr') }
        }
    }
}

Describe 'App window: the chosen language is kept in a small file of its own' {
    It 'reads back what it wrote: two values, as UTF-8 with no byte order mark' {
        $folder = Join-Path -Path $TestDrive -ChildPath 'settings-good'
        (& $module { param($f) Save-UiSetting -Folder $f -Language 'ar' } $folder) | Should -BeTrue
        $path = Join-Path -Path $folder -ChildPath 'settings.json'
        $bytes = [System.IO.File]::ReadAllBytes($path)
        $bytes[0] | Should -Be 123
        $document = ConvertFrom-Json -InputObject ([System.IO.File]::ReadAllText($path))
        (@($document.PSObject.Properties | ForEach-Object { $_.Name }) -join ',') | Should -BeExactly 'schemaVersion,language'
        $document.schemaVersion | Should -Be 1
        $document.language | Should -BeExactly 'ar'
        (& $module { param($f) (Get-UiSetting -Folder $f).Language } $folder) | Should -BeExactly 'ar'
        @(Get-ChildItem -LiteralPath $folder -Force) | Should -HaveCount 1
        # Choosing again writes the same one file.
        (& $module { param($f) Save-UiSetting -Folder $f -Language 'en' } $folder) | Should -BeTrue
        (& $module { param($f) (Get-UiSetting -Folder $f).Language } $folder) | Should -BeExactly 'en'
        @(Get-ChildItem -LiteralPath $folder -Force) | Should -HaveCount 1
    }
    It 'writes nothing for a language it does not know' {
        $folder = Join-Path -Path $TestDrive -ChildPath 'settings-unknown'
        foreach ($code in @('de', '', 'EN', '..\x')) {
            (& $module { param($f, $c) Save-UiSetting -Folder $f -Language $c } $folder $code) | Should -BeFalse
        }
        (Test-Path -LiteralPath $folder) | Should -BeFalse
    }
    It 'gives nothing when there is no file or no folder, and never fails' {
        $folder = Join-Path -Path $TestDrive -ChildPath 'settings-none'
        (& $module { param($f) Get-UiSetting -Folder $f } $folder) | Should -BeNullOrEmpty
        New-Item -ItemType Directory -Path $folder | Out-Null
        (& $module { param($f) Get-UiSetting -Folder $f } $folder) | Should -BeNullOrEmpty
    }
    It 'ignores the whole file when it holds <Name>' -ForEach @(
        @{ Name = 'nothing'; Text = '' }
        @{ Name = 'text that is not JSON'; Text = 'language=fr' }
        @{ Name = 'a list'; Text = '[]' }
        @{ Name = 'a list of one'; Text = '[{"schemaVersion":1,"language":"en"}]' }
        @{ Name = 'a list of two'; Text = '[{"schemaVersion":1,"language":"en"},{"schemaVersion":1,"language":"fr"}]' }
        @{ Name = 'a text alone'; Text = '"en"' }
        @{ Name = 'no language'; Text = '{"schemaVersion":1}' }
        @{ Name = 'no version'; Text = '{"language":"en"}' }
        @{ Name = 'another version'; Text = '{"schemaVersion":2,"language":"en"}' }
        @{ Name = 'a version that is a text'; Text = '{"schemaVersion":"1","language":"en"}' }
        @{ Name = 'a version that is true'; Text = '{"schemaVersion":true,"language":"en"}' }
        @{ Name = 'a version that is not whole'; Text = '{"schemaVersion":1.5,"language":"en"}' }
        @{ Name = 'a language the tool does not know'; Text = '{"schemaVersion":1,"language":"de"}' }
        @{ Name = 'a code in capitals'; Text = '{"schemaVersion":1,"language":"EN"}' }
        @{ Name = 'a code with a region'; Text = '{"schemaVersion":1,"language":"fr-FR"}' }
        @{ Name = 'a code with a line break'; Text = '{"schemaVersion":1,"language":"en\n"}' }
        @{ Name = 'a language that is a list'; Text = '{"schemaVersion":1,"language":["en"]}' }
        @{ Name = 'a language that is an object'; Text = '{"schemaVersion":1,"language":{"code":"en"}}' }
        @{ Name = 'a language that is a number'; Text = '{"schemaVersion":1,"language":1}' }
        @{ Name = 'a value more than the two'; Text = '{"schemaVersion":1,"language":"en","tenantId":"x"}' }
        @{ Name = 'the same name twice'; Text = '{"schemaVersion":1,"language":"en","Language":"fr"}' }
        @{ Name = 'more than its size allows'; Text = ('{"schemaVersion":1,"language":"en"' + (' ' * 300) + '}') }
    ) {
        (& $module { param($t) ConvertTo-UiSetting -Text $t } $Text) | Should -BeNullOrEmpty
        $folder = Join-Path -Path $TestDrive -ChildPath ('settings-bad-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $folder | Out-Null
        [System.IO.File]::WriteAllText((Join-Path -Path $folder -ChildPath 'settings.json'), $Text)
        (& $module { param($f) Get-UiSetting -Folder $f } $folder) | Should -BeNullOrEmpty
    }
    It 'starts in the chosen language, then in that of Windows, then in English' {
        (& $module { Get-UiStartLanguage -Setting ([pscustomobject]@{ Language = 'ar' }) -Offered @('en', 'fr', 'ar') -WindowsLanguage 'fr-FR' }) | Should -BeExactly 'ar'
        (& $module { Get-UiStartLanguage -Setting ([pscustomobject]@{ Language = 'en' }) -Offered @('en', 'fr', 'ar') -WindowsLanguage 'fr-FR' }) | Should -BeExactly 'en'
        # A language chosen before whose file is no longer there.
        (& $module { Get-UiStartLanguage -Setting ([pscustomobject]@{ Language = 'ar' }) -Offered @('en', 'fr') -WindowsLanguage 'fr-CA' }) | Should -BeExactly 'fr'
        (& $module { Get-UiStartLanguage -Setting $null -Offered @('en', 'fr', 'ar') -WindowsLanguage 'ar-SA' }) | Should -BeExactly 'ar'
        (& $module { Get-UiStartLanguage -Setting $null -Offered @('en', 'fr', 'ar') -WindowsLanguage 'de-DE' }) | Should -BeExactly 'en'
        (& $module { Get-UiStartLanguage -Setting $null -Offered @('en') -WindowsLanguage 'fr-FR' }) | Should -BeExactly 'en'
        (& $module { Get-UiStartLanguage -Setting $null -Offered @('en', 'fr') -WindowsLanguage '' }) | Should -BeExactly 'en'
    }
    It 'offers a language only when its file of strings is there, each in its own name' {
        $files = @(Get-ChildItem -LiteralPath (Join-Path -Path (Get-TestSourceFolder) -ChildPath 'Data\Strings') -File | Where-Object { $_.Extension -eq '.json' } | ForEach-Object { $_.BaseName } | Sort-Object)
        $offered = @(& $module { Get-UiLanguageChoice })
        (@($offered | ForEach-Object { $_.Code } | Sort-Object) -join ',') | Should -Be ($files -join ',')
        @($offered | Where-Object { $_.Code -eq 'en' })[0].Name | Should -BeExactly 'English'
        $table = @{ 'language.name' = 'Name of its own' }
        & $module { param($t) $script:StringTableCache['ar'] = $t } $table
        try {
            $more = @(& $module { Get-UiLanguageChoice })
            $entry = @($more | Where-Object { $_.Code -eq 'ar' })
            $entry | Should -HaveCount 1
            $entry[0].Name | Should -BeExactly 'Name of its own'
            $entry[0].Direction | Should -Be 'rtl'
        }
        finally {
            & $module { $script:StringTableCache.Remove('ar') }
        }
    }
    It 'keeps the file apart from the remembered tenant, and the module commands never call it' {
        $settingsText = Get-Content -LiteralPath (Join-Path -Path (Get-TestUiFolder) -ChildPath 'UiSettings.ps1') -Raw -Encoding UTF8
        $settingsText | Should -Match "\`$script:UiSettingsFileName = 'settings\.json'"
        $settingsText | Should -Not -Match 'remembered-tenant|tenantId|account'
        @([regex]::Matches($settingsText, '\$settings(File|Folder) =')).Count | Should -Be 2
        $windowText = Get-Content -LiteralPath (Join-Path -Path (Get-TestUiFolder) -ChildPath 'UiWindow.ps1') -Raw -Encoding UTF8
        @([regex]::Matches($windowText, 'Save-UiSetting ')).Count | Should -Be 1
        $windowText | Should -Match 'Save-UiSetting -Folder \(\[string\]\$state\.MemoryFolder\) -Language \$Language'
        foreach ($file in @(Get-ChildItem -LiteralPath (Get-TestSourceFolder) -Recurse -File | Where-Object { $_.Extension -eq '.ps1' -and $_.FullName -notmatch '[\\/]Ui[\\/]' })) {
            ([System.IO.File]::ReadAllText($file.FullName)) | Should -Not -Match 'UiSetting|settings\.json'
        }
    }
}

Describe 'App window: direction, and room for longer words' {
    BeforeAll {
        $raw = Get-TestXamlRawDocument
        $rawElements = @($raw.SelectNodes('//*'))
        $rawText = Get-TestXamlText
    }
    It 'has one language control: a pop-up button in the toolbar, hidden until there is a choice' {
        $box = @($rawElements | Where-Object { (Get-TestXamlName -Element $_) -eq 'LanguageBox' })
        $box | Should -HaveCount 1
        $box[0].LocalName | Should -Be 'ComboBox'
        $box[0].GetAttribute('Style') | Should -Be '{StaticResource PopUpButton}'
        $box[0].GetAttribute('Visibility') | Should -Be 'Collapsed'
        # It is in the toolbar, which is above every screen, and nowhere else.
        $toolbar = @($rawElements | Where-Object { (Get-TestXamlName -Element $_) -eq 'Toolbar' })[0]
        @($toolbar.SelectNodes('.//*') | Where-Object { (Get-TestXamlName -Element $_) -eq 'LanguageBox' }) | Should -HaveCount 1
        # The only other pop-up button stands in for the sidebar of the results in a narrow window.
        (@($rawElements | Where-Object { $_.LocalName -eq 'ComboBox' -and @($_.SelectNodes('ancestor::*[local-name()="ControlTemplate" or local-name()="Style"]')).Count -eq 0 } | ForEach-Object { Get-TestXamlName -Element $_ }) -join ',') | Should -Be 'FilterBox,LanguageBox'
        @($rawElements | Where-Object { (Get-TestXamlName -Element $_) -match '^(About)?Language(Picker|Panel|En|Fr|Ar)$' }) | Should -HaveCount 0
        # A screen reader hears what it is, and that a choice works at once. The same
        # sentence is the tip for a pointer.
        $box[0].GetAttribute('AutomationProperties.Name') | Should -Be '{DynamicResource ui.language.name}'
        $box[0].GetAttribute('AutomationProperties.HelpText') | Should -Be '{DynamicResource ui.about.language.note}'
        $box[0].GetAttribute('ToolTip') | Should -Be '{DynamicResource ui.about.language.note}'
        (& $module { Get-Text -Id 'ui.language.name' }) | Should -Not -Match '_'
        (& $module { Get-Text -Id 'ui.about.language.note' }) | Should -Match 'at once'
        # Each language is shown, read out and found by a letter under its own name.
        $box[0].GetAttribute('DisplayMemberPath') | Should -Be 'Name'
        $box[0].GetAttribute('TextSearch.TextPath') | Should -Be 'Name'
        $rawText | Should -Match '(?s)<Style x:Key="PopUpButton\.Item" TargetType="ComboBoxItem">.*?<Setter Property="AutomationProperties\.Name" Value="\{Binding Name\}"/>'
        # The part of the button that is pressed carries the name of the button.
        $rawText | Should -Match '(?s)<ToggleButton Style="\{StaticResource PopUpButton\.Chrome\}"\s+AutomationProperties\.Name="\{Binding Path=\(AutomationProperties\.Name\), RelativeSource=\{RelativeSource TemplatedParent\}\}"'
        # The languages on offer are the ones the tool knows.
        (@(& $module { Get-LanguageList } | ForEach-Object { $_.Code }) -join ',') | Should -Be 'en,fr,ar'
    }
    It 'chooses a language in the code from the thing that is chosen in the pop-up, and saves it as before' {
        $code = Get-Content -LiteralPath (Join-Path -Path (Get-TestUiFolder) -ChildPath 'UiWindow.ps1') -Raw -Encoding UTF8
        $code | Should -Match '(?s)LanguageBox\.Add_SelectionChanged\(\{.*?Invoke-UiLanguageChoice -Language \(\[string\]\$chosen\.Code\)'
        $code | Should -Match '(?s)function Invoke-UiLanguageChoice \{.*?Show-UiLanguage -Language \$Language\s+\[void\]\(Save-UiSetting -Folder \(\[string\]\$state\.MemoryFolder\) -Language \$Language\)'
        $code | Should -Match '(?s)function Show-UiLanguage \{.*?\$box\.Visibility = \$\(if \(\$choice\.Count -gt 1\) \{ ''Visible'' \} else \{ ''Collapsed'' \}\)'
        $code | Should -Not -Match 'Get-UiLanguageSegment'
    }
    It 'does not turn the mark, the icons or the shapes of a status round' {
        $rawText | Should -Match '<ControlTemplate x:Key="Mark" TargetType="ContentControl">\s*<Viewbox FlowDirection="LeftToRight">'
        foreach ($key in @('Icon', 'StatusGlyph')) {
            $style = @($rawElements | Where-Object { $_.LocalName -eq 'Style' -and $_.GetAttribute('Key', 'http://schemas.microsoft.com/winfx/2006/xaml') -eq $key })
            $style | Should -HaveCount 1
            @($style[0].SelectNodes('./*[local-name()="Setter"]') | Where-Object { $_.GetAttribute('Property') -eq 'FlowDirection' -and $_.GetAttribute('Value') -eq 'LeftToRight' }) | Should -HaveCount 1 -Because $key
        }
        # Every shape that is drawn from the data of a row or a message.
        $shapes = @($rawElements | Where-Object { $_.LocalName -eq 'Path' -and $_.GetAttribute('Data') -eq '{Binding Shape}' })
        $shapes.Count | Should -BeGreaterThan 2
        foreach ($shape in $shapes) {
            $style = [string]$shape.GetAttribute('Style')
            ($shape.GetAttribute('FlowDirection') -eq 'LeftToRight' -or $style -eq '{StaticResource StatusGlyph}') | Should -BeTrue
        }
    }
    It 'keeps a path, an ID, a number and a command left to right' {
        foreach ($name in @('OutputFolderBox', 'TenantIdBox', 'SignInDaysBox', 'MaxSignInsBox', 'DnsServerBox', 'GraphInstallCommand', 'ExchangeInstallCommand', 'MessageDetailText')) {
            $box = @($rawElements | Where-Object { (Get-TestXamlName -Element $_) -eq $name })
            $box | Should -HaveCount 1
            $box[0].GetAttribute('FlowDirection') | Should -Be 'LeftToRight' -Because $name
        }
        # The names of the two modules are not words of a language either.
        foreach ($moduleName in @('Microsoft.Graph.Authentication', 'ExchangeOnlineManagement')) {
            @($rawElements | Where-Object { $_.GetAttribute('Text') -ceq $moduleName })[0].GetAttribute('FlowDirection') | Should -Be 'LeftToRight'
        }
    }
    It 'changes the marks round a value for the pair that the window knows, and nothing else' {
        $marked = [string][char]0x2066 + 'a@example.org' + [string][char]0x2069
        $shown = & $module { param($t) ConvertTo-UiShownText -Text "x $t y" } $marked
        # Compared character by character: -BeExactly does not see a mark of direction.
        [string]::CompareOrdinal([string]$shown, ('x ' + [string][char]0x202A + 'a@example.org' + [string][char]0x202C + ' y')) | Should -Be 0
        [string]::CompareOrdinal([string](& $module { ConvertTo-UiShownText -Text 'Plain words.' }), 'Plain words.') | Should -Be 0
        # A name from the tenant takes the direction of its own first letter. The
        # window is given the older mark for that direction.
        $nameStart = [string][char]0x2068
        $nameEnd = [string][char]0x2069
        $arabicName = -join @(0x645, 0x628, 0x64A, 0x639, 0x627, 0x62A | ForEach-Object { [char]$_ })
        # The marks are compared one code at a time: -eq does not see them.
        $inEnglish = { param($t) $was = $script:Language; $script:Language = 'en'; try { ConvertTo-UiShownText -Text $t } finally { $script:Language = $was } }
        [string]::CompareOrdinal((& $module $inEnglish ("x '" + $nameStart + '(1) Block old.' + $nameEnd + "' y")), ("x '" + [string][char]0x202A + '(1) Block old.' + [string][char]0x202C + "' y")) | Should -Be 0
        [string]::CompareOrdinal((& $module $inEnglish ("x '" + $nameStart + "1 $arabicName A" + $nameEnd + "' $marked")), ("x '" + [string][char]0x200E + [string][char]0x202B + "1 $arabicName A" + [string][char]0x202C + [string][char]0x200E + "' " + [string][char]0x202A + 'a@example.org' + [string][char]0x202C)) | Should -Be 0
        (& $module $inEnglish ($nameStart + '12' + $nameEnd)).Contains($nameStart) | Should -BeFalse
        # In a window that runs right to left a value that runs the other way has
        $code = Get-TestNoFileLanguageCode
        $inWindow = & $module { param($t, $c) $was = $script:Language; $script:Language = $c; $script:LanguageByCode[$c] = [pscustomobject]@{ Code = $c; Tag = $c; Direction = 'rtl' }; try { ConvertTo-UiShownText -Text $t } finally { $script:Language = $was; $script:LanguageByCode.Remove($c) } } "x $marked y" $code
        # a mark of the window's direction on each side of it, and a left-to-right
        # mark just inside each end, which holds a bracket there when a line breaks.
        [string]::CompareOrdinal($inWindow, ('x ' + [string][char]0x200F + [string][char]0x202A + [string][char]0x200E + 'a@example.org' + [string][char]0x200E + [string][char]0x202C + [string][char]0x200F + ' y')) | Should -Be 0
        $inWindowName = & $module { param($t, $c) $was = $script:Language; $script:Language = $c; $script:LanguageByCode[$c] = [pscustomobject]@{ Code = $c; Tag = $c; Direction = 'rtl' }; try { ConvertTo-UiShownText -Text $t } finally { $script:Language = $was; $script:LanguageByCode.Remove($c) } } ($nameStart + 'Block old (test)' + $nameEnd) $code
        [string]::CompareOrdinal($inWindowName, ([string][char]0x200F + [string][char]0x202A + [string][char]0x200E + 'Block old (test)' + [string][char]0x200E + [string][char]0x202C + [string][char]0x200F)) | Should -Be 0
        (& $module { ConvertTo-UiShownText -Text '' }) | Should -BeExactly ''
        (& $module { ConvertTo-UiShownText -Text $null }) | Should -BeExactly ''
    }
    It 'leaves the arrow keys of the sidebar and of the list of checks to the lists themselves' {
        # Both are lists that run down the window, so Up and Down mean the same in
        # every direction of writing, and the code turns no arrow round.
        foreach ($name in @('SidebarList', 'ResultList')) {
            @($rawElements | Where-Object { (Get-TestXamlName -Element $_) -eq $name })[0].LocalName | Should -Be 'ListBox'
        }
        $code = Get-Content -LiteralPath (Join-Path -Path (Get-TestUiFolder) -ChildPath 'UiWindow.ps1') -Raw -Encoding UTF8
        $code | Should -Not -Match '(SidebarList|ResultList|FilterBox)\.Add_PreviewKeyDown'
        @(& $module { Get-Command -Name 'Get-UiArrowStep', 'Select-UiTile', 'Get-UiTile' -ErrorAction SilentlyContinue }) | Should -HaveCount 0
    }
    It 'turns the way back and the arrow of a row round with the window, and no other icon' {
        # The two arrows point along the way the window runs, so they follow the control
        # they are in. Every other icon keeps the direction the Icon style gives it.
        $turned = @($rawElements | Where-Object { $_.LocalName -eq 'Path' -and $_.GetAttribute('FlowDirection') -eq '{Binding FlowDirection, RelativeSource={RelativeSource TemplatedParent}}' })
        (@($turned | ForEach-Object { $_.GetAttribute('Data') } | Sort-Object -Unique) -join ',') | Should -Be '{StaticResource Icon.Back},{StaticResource Icon.Disclosure}'
        # The path of the results and the domain of the tenant keep their direction through
        # the marks the code puts round them.
        $code = Get-Content -LiteralPath (Join-Path -Path (Get-TestUiFolder) -ChildPath 'UiLogic.ps1') -Raw -Encoding UTF8
        $code | Should -Match '(?s)function Get-UiResultTenant \{.*?ConvertTo-NameValue -Text \$name.*?ConvertTo-LtrValue -Text \$domain'
    }
    It 'has no fixed width that cuts words short, and no status word that ends in dots' {
        $rawText | Should -Not -Match 'MinWidth" Value="208"'
        $rawText | Should -Not -Match '<ColumnDefinition Width="92"/>'
        # The word of a status wraps in the sidebar, which is where it is chosen.
        $list = @($rawElements | Where-Object { (Get-TestXamlName -Element $_) -eq 'SidebarList' })[0]
        $word = @($list.SelectNodes('.//*[local-name()="TextBlock"]') | Where-Object { (Get-TestXamlName -Element $_) -eq 'Word' })[0]
        $word.GetAttribute('TextWrapping') | Should -Be 'Wrap'
        $word.HasAttribute('TextTrimming') | Should -BeFalse
        # Only three lines may be cut short: the tenant in the line of a narrow window, and
        # the two lines of the toolbar, which repeat what the sidebar says in full and
        # must leave room for the buttons beside them.
        (@($rawElements | Where-Object { $_.HasAttribute('TextTrimming') } | ForEach-Object { Get-TestXamlName -Element $_ }) -join ',') | Should -Be 'HeaderContext,ResultTitle,ResultCount'
    }
    It 'lets the list and the detail scroll by themselves, so that the results screen needs no page that scrolls' {
        $panel = @($rawElements | Where-Object { (Get-TestXamlName -Element $_) -eq 'ResultPanel' })[0]
        $panel.LocalName | Should -Be 'Grid'
        (@($panel.SelectNodes('.//*[local-name()="ScrollViewer"]') | Where-Object { @($_.SelectNodes('ancestor::*[local-name()="ControlTemplate" or local-name()="Style"]')).Count -eq 0 } | ForEach-Object { Get-TestXamlName -Element $_ }) -join ',') | Should -Be 'SummaryView,DetailScroll'
        # The line at the foot is outside both, so it is always in view.
        @($panel.SelectNodes('*') | ForEach-Object { Get-TestXamlName -Element $_ } | Where-Object { $_ })[-1] | Should -Be 'PathBar'
        @(& $module { Get-Command -Name 'Get-UiResultFit', 'Show-UiResultFit' -ErrorAction SilentlyContinue }) | Should -HaveCount 0
    }
    It 'keeps the start screen in one column that fits the smallest window, so that it needs no second arrangement' {
        $column = @($rawElements | Where-Object { (Get-TestXamlName -Element $_) -eq 'StartColumn' })[0]
        $width = [int]$column.GetAttribute('MaxWidth')
        $width | Should -Be 520
        $side = @($column.GetAttribute('Margin').Split(','))
        ($width + [int]$side[0] + [int]$side[2]) | Should -BeLessThan ([int]$raw.DocumentElement.GetAttribute('MinWidth') - 39)
        @(& $module { Get-Command -Name 'Get-UiStartFit' -ErrorAction SilentlyContinue }) | Should -HaveCount 0
    }
}

Describe 'App window: the language changes at once, on every screen' {
    BeforeAll {
        $open = [string][char]0x27E6
        $close = [string][char]0x27E7
        $languageRun = $null
        # WPF exists on Windows only. Asked again here, because what the top of the
        # file found out is known only while the tests are being listed.
        if ($PSVersionTable.PSEdition -eq 'Desktop' -or $IsWindows) {
            $folder = Join-Path -Path $TestDrive -ChildPath 'language-window'
            $fixture = Join-Path -Path (Join-Path -Path $PSScriptRoot -ChildPath 'fixtures') -ChildPath 'poor-tenant.json'
            $script = {
                param($Manifest, $Helpers, $Snapshot, $Folder)
                $ErrorActionPreference = 'Stop'
                Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml, System.Windows.Forms
                . $Helpers
                Import-Module $Manifest -Force
                $module = Get-Module -Name M365ChecklistReader
                $pseudo = Get-TestPseudoTable -English (& $module { Get-StringTable -Language 'en' })
                & $module {
                    param($Pseudo, $Snapshot, $Folder)
                    # The pseudo-language stands in for both other languages, for this window only.
                    $script:StringTableCache['fr'] = $Pseudo
                    $script:StringTableCache['ar'] = $Pseudo
                    $open = [string][char]0x27E6
                    $close = [string][char]0x27E7
                    $out = [ordered]@{ LanguageBefore = [string]$script:Language }
                    $pump = {
                        $frame = [System.Windows.Threading.DispatcherFrame]::new()
                        $stop = [System.Windows.Threading.DispatcherOperationCallback] { param($f) $f.Continue = $false; $null }
                        [void][System.Windows.Threading.Dispatcher]::CurrentDispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::Background, $stop, $frame)
                        [System.Windows.Threading.Dispatcher]::PushFrame($frame)
                        Start-Sleep -Milliseconds 50
                    }
                    # The text of every named control that holds words, where it has no mark.
                    $walk = {
                        param($Control, [string[]]$Allowed)
                        foreach ($name in @($Control.Keys | Sort-Object)) {
                            $one = $Control[$name]
                            $text = ''
                            if ($one -is [System.Windows.Controls.TextBlock]) { $text = [string]$one.Text }
                            elseif ($one -is [System.Windows.Controls.Expander]) { if ($one.Header -is [string]) { $text = [string]$one.Header } }
                            elseif ($one -is [System.Windows.Controls.ContentControl] -and $one.Content -is [string]) { $text = [string]$one.Content }
                            if ([string]::IsNullOrWhiteSpace($text) -or $Allowed -contains $name) { continue }
                            # Only what is on a screen that is shown. Words on the other screens
                            # come from the resources, which are checked one by one.
                            $shown = $true
                            $node = $one
                            while ($null -ne $node) {
                                if ($node -is [System.Windows.UIElement] -and [string]$node.Visibility -ne 'Visible') { $shown = $false; break }
                                $node = [System.Windows.LogicalTreeHelper]::GetParent($node)
                            }
                            if (-not $shown) { continue }
                            if (-not ($text.Contains($open) -and $text.Contains($close))) { "$name=$text" }
                        }
                    }
                    $window = Initialize-UiWindow -MemoryFolder $Folder -Language 'en'
                    try {
                        $state = $script:UiState
                        $control = $state.Control
                        # A folder of the test, so that nothing here can write anywhere else.
                        $control.OutputFolderBox.Text = (Join-Path -Path $Folder -ChildPath 'output')
                        $box = $control.LanguageBox
                        $out.PickerShown = [string]$box.Visibility
                        $out.Segments = (@($box.Items | ForEach-Object { "$($_.Code):$([int]([string]$_.Code -ceq [string]$box.SelectedItem.Code))" }) -join ',')
                        $out.EnglishName = [string]$box.Items[0].Name
                        $out.OtherName = [string]$box.Items[1].Name
                        $out.StartEnglish = [string]$window.Resources['ui.start.lede']
                        $out.FlowEnglish = [string]$window.FlowDirection

                        # The start screen, with a problem under the row of a field. It raises no
                        # sheet: the field gets the problem as its help text, for a screen reader.
                        $control.TenantIdBox.Text = 'not a tenant!'
                        Show-UiOptionProblem -Option (Get-UiRunOption)
                        $out.ProblemEnglish = [string]$control.TenantIdError.Text
                        $out.ProblemSheet = [string]$control.MessagePanel.Visibility
                        $out.ProblemHelp = [string][System.Windows.Automation.AutomationProperties]::GetHelpText($control.TenantIdBox)
                        $out.ProblemOpened = [bool]$control.OptionsExpander.IsExpanded
                        # And a message open, as a sheet.
                        Show-UiMessage -Message (Get-UiMissingModuleMessage -Missing @([pscustomobject]@{ Name = 'ExchangeOnlineManagement' }))
                        $out.MessageEnglish = [string]$control.MessageTitle.Text
                        $out.ButtonsEnglish = "$($control.MessageCloseButton.Content),$($control.MessageAction2.Content),$($control.MessageAction1.Content)"
                        # The person chooses the second language in the pop-up.
                        $box.SelectedIndex = 1
                        $out.LanguageChosen = [string]$state.Language
                        $out.InUse = [string]$script:Language
                        $out.FlowOther = [string]$window.FlowDirection
                        $out.StartOther = [string]$window.Resources['ui.start.lede']
                        $out.ProblemOther = [string]$control.TenantIdError.Text
                        $out.MessageOther = [string]$control.MessageTitle.Text
                        $out.AdviceOther = [string]$control.MessageAdvice.Text
                        $out.ButtonsOther = @($control.MessageCloseButton, $control.MessageAction2, $control.MessageAction1 | ForEach-Object { [string]$_.Content })
                        $out.HelpOther = [string][System.Windows.Automation.AutomationProperties]::GetHelpText($control.TenantIdBox)
                        $out.VersionOther = [string]$control.VersionText.Text
                        $out.ReadyOther = [string]$control.ReadyText.Text
                        $out.Unfilled = (@($state.WordId | Where-Object { [string]$window.Resources[$_] -cne (Get-UiText -Id $_) }) -join ',')
                        $out.WordCount = @($state.WordId).Count
                        $out.UnmarkedStart = (@(& $walk $control @('AboutTitle', 'StartTitle')) -join ' | ')
                        $settings = Join-Path -Path $Folder -ChildPath 'settings.json'
                        $out.SettingsText = [System.IO.File]::ReadAllText($settings)
                        $out.SettingsFirstByte = [int][System.IO.File]::ReadAllBytes($settings)[0]

                        # The About sheet.
                        Show-UiAbout
                        $out.AboutOther = [string]$control.AboutOwner.Text
                        $out.AboutRowOther = [string]@($control.AboutList.ItemsSource)[1].Label
                        $out.UnmarkedAbout = (@(& $walk $control @('AboutTitle', 'StartTitle')) -join ' | ')
                        # The sheet has no language control of its own. The pop-up of the
                        # toolbar is the one control, and it follows the language in use.
                        $out.AboutSegments = [string]$box.SelectedItem.Code
                        Show-UiLanguage -Language 'ar'
                        $out.AboutChosen = [string]$state.Language
                        $out.AboutFlow = [string]$window.FlowDirection
                        $out.AboutBoth = [string]$box.SelectedItem.Code
                        $out.AboutOpenAfterChoice = [string]$control.AboutPanel.Visibility
                        Show-UiLanguage -Language 'en'
                        $out.AboutEnglish = [string]$control.AboutOwner.Text
                        $out.AboutRowEnglish = [string]@($control.AboutList.ItemsSource)[1].Label
                        $out.AboutOpen = [string]$control.AboutPanel.Visibility
                        Hide-UiAbout

                        # A second and a third choice in the pop-up, each kept in the file.
                        $box.SelectedIndex = 2
                        $out.BoxChosen = [string]$state.Language + '/' + [string]$box.SelectedItem.Code
                        $out.BoxKept = [System.IO.File]::ReadAllText($settings)
                        $box.SelectedIndex = 1
                        $out.BoxBack = [string]$state.Language + '/' + [string]$box.SelectedItem.Code
                        $out.BoxBackKept = [System.IO.File]::ReadAllText($settings)

                        # Right to left.
                        Show-UiLanguage -Language 'ar'
                        $out.FlowRtl = [string]$window.FlowDirection
                        $out.CheckedRtl = [string]$box.SelectedItem.Code
                        $out.BoxFlow = (@('OutputFolderBox', 'TenantIdBox', 'SignInDaysBox', 'MaxSignInsBox', 'DnsServerBox', 'GraphInstallCommand', 'ExchangeInstallCommand', 'MessageDetailText', 'ReadyShape', 'MessageShape') | ForEach-Object { [string]$control[$_].FlowDirection } | Sort-Object -Unique) -join ','
                        $out.TitleFlowRtl = [string]$control.StartTitle.FlowDirection
                        # The buttons of a sheet: the panel runs against the window, each button with it.
                        $out.SheetFlowRtl = "$($control.MessageActionPanel.FlowDirection),$($control.MessageAction1.FlowDirection),$($control.MessageCloseButton.FlowDirection)"
                        $out.HelpCleared = [string][System.Windows.Automation.AutomationProperties]::GetHelpText($control.TenantIdBox)
                        $control.TenantIdBox.Text = ''
                        Hide-UiFieldProblem -Field TenantId
                        Hide-UiMessage -KeepFocus

                        # The running screen. A stand-in does the work: it signs in to nothing and reads nothing.
                        $real = $script:UiWorkerScript
                        $plan = @(Get-StepPlan)
                        $list = (@($plan | Select-Object -First 3 | ForEach-Object { "'" + ([string]$_.Text).Replace("'", "''") + "'" }) -join ',')
                        $script:UiWorkerScript = [scriptblock]::Create("param([string]`$ManifestPath, [hashtable]`$Parameter)`nforeach (`$s in @($list)) { Write-Information -MessageData `$s -Tags 'M365ChecklistReaderStep' }`nWrite-Information -MessageData ([string]`$Parameter.Language) -Tags 'TestLanguage'`nStart-Sleep -Seconds 60")
                        Invoke-UiRun -Mode Read -Parameter @{ OutputPath = (Join-Path -Path $Folder -ChildPath 'output') }
                        $deadline = (Get-Date).AddSeconds(30)
                        while ($null -ne $state.Run -and [int]$state.Run.CurrentIndex -lt 2 -and (Get-Date) -lt $deadline) { & $pump }
                        $out.RunIndex = [int]$state.Run.CurrentIndex
                        $out.RunLanguage = (@($state.Run.PowerShell.Streams.Information | Where-Object { @($_.Tags) -contains 'TestLanguage' } | ForEach-Object { [string]$_.MessageData }) -join ',')
                        $out.RunTitleRtl = [string]$control.RunTitle.Text
                        $out.RunStepRtl = [string]$control.RunStepText.Text
                        $out.UnmarkedRun = (@(& $walk $control @('AboutTitle', 'StartTitle')) -join ' | ')
                        Show-UiLanguage -Language 'en'
                        $out.RunTitleEnglish = [string]$control.RunTitle.Text
                        $out.RunStepEnglish = [string]$control.RunStepText.Text
                        $out.RunCountEnglish = [string]$control.RunStepCount.Text
                        $out.RunRowEnglish = [string]@($control.RunStepList.ItemsSource)[0].Text
                        $out.RunIndexAfter = [int]$state.Run.CurrentIndex
                        Invoke-UiCancel
                        $deadline = (Get-Date).AddSeconds(40)
                        while ($null -ne $state.Run -and (Get-Date) -lt $deadline) { & $pump }
                        $out.RunEnded = ($null -eq $state.Run)
                        Hide-UiMessage -KeepFocus
                        $script:UiWorkerScript = $real

                        # The results screen, from the example snapshot. Looking writes nothing.
                        Invoke-UiOpenSnapshot -Path $Snapshot
                        $deadline = (Get-Date).AddSeconds(120)
                        while ($state.Screen -ne 'Result' -and $control.MessagePanel.Visibility -ne 'Visible' -and (Get-Date) -lt $deadline) { & $pump }
                        $out.Screen = [string]$state.Screen
                        Select-UiFilter -Status Fail
                        $control.ResultList.SelectedIndex = 2
                        $out.ChosenId = [string]$control.ResultList.SelectedItem.Id
                        $out.SummaryEnglish = [string]$control.ResultSummary.Text
                        $out.DetailEnglish = [string]$control.DetailTitle.Text
                        $out.RowsEnglish = [int]$control.ResultList.Items.Count
                        Show-UiLanguage -Language 'fr'
                        $out.ChosenIdOther = [string]$control.ResultList.SelectedItem.Id
                        $out.TileOther = ("$($state.Filter),$($control.SidebarList.SelectedItem.Status),$($control.FilterBox.SelectedItem.Status)" -eq 'Fail,Fail,Fail')
                        $out.TitleOther = "$($control.ResultTitle.Text) $($control.ResultCount.Text) $($control.TenantWhen.Text) $($control.DetailContext.Text) $($control.FilterBox.SelectedItem.Name)"
                        $out.RowsOther = [int]$control.ResultList.Items.Count
                        $out.SummaryOther = [string]$control.ResultSummary.Text
                        $out.DetailOther = [string]$control.DetailTitle.Text
                        $out.FindingOther = [string]$control.DetailText.Text
                        $out.TileWordOther = [string]$control.SidebarList.SelectedItem.StatusLabel
                        $out.HeadingOther = [string]$control.HeaderContext.Text
                        $out.SavedOther = [string]$control.OutputPathText.Text
                        $out.RowUnmarked = (@($control.ResultList.Items | ForEach-Object { $_.ListTitle; $_.StatusLabel; $_.AccessibleName; $_.GroupHeading } | Where-Object { -not ([string]$_).Contains($open) }) -join ' | ')
                        $out.UnmarkedResult = (@(& $walk $control @('AboutTitle', 'StartTitle')) -join ' | ')
                        Show-UiLanguage -Language 'en'
                        $out.ChosenIdBack = [string]$control.ResultList.SelectedItem.Id
                        $out.SummaryBack = [string]$control.ResultSummary.Text
                        $out.DetailBack = [string]$control.DetailTitle.Text
                        $out.Files = (@(Get-ChildItem -LiteralPath $Folder -Recurse -Force | ForEach-Object { $_.Name } | Sort-Object) -join ',')
                    }
                    finally {
                        Close-UiSession
                        $out.LanguageAfter = [string]$script:Language
                        $script:StringTableCache.Remove('fr')
                        $script:StringTableCache.Remove('ar')
                    }
                    [pscustomobject]$out
                } $pseudo $Snapshot $Folder
            }
            $languageRun = @(Invoke-TestStaScript -Script $script.ToString() -ArgumentList @((Get-TestModuleManifest), (Join-Path -Path $PSScriptRoot -ChildPath 'TestHelpers.ps1'), $fixture, $folder))[0]
        }
    }
    It 'shows the picker when there is more than one language, each in its own name' -Skip:$NoWpf {
        $languageRun.PickerShown | Should -Be 'Visible'
        $languageRun.Segments | Should -Be 'en:1,fr:0,ar:0'
        $languageRun.EnglishName | Should -BeExactly 'English'
        $languageRun.OtherName.Contains($open) | Should -BeTrue
        $languageRun.FlowEnglish | Should -Be 'LeftToRight'
    }
    It 'puts the start screen into the chosen language, with its open message and the problem next to a field' -Skip:$NoWpf {
        $languageRun.StartEnglish | Should -BeExactly 'Reads the settings of a tenant and checks them against the 24-point checklist.'
        $languageRun.LanguageChosen | Should -Be 'fr'
        $languageRun.InUse | Should -Be 'fr'
        $languageRun.FlowOther | Should -Be 'LeftToRight'
        $languageRun.StartOther.StartsWith($open) | Should -BeTrue
        $languageRun.ProblemEnglish | Should -Match '^Type an ID such as'
        $languageRun.ProblemOther.StartsWith($open) | Should -BeTrue
        $languageRun.ProblemOther | Should -Match '00000000-0000-0000-0000-000000000000'
        $languageRun.ProblemSheet | Should -Be 'Collapsed'
        $languageRun.ProblemHelp | Should -BeExactly $languageRun.ProblemEnglish
        $languageRun.ProblemOpened | Should -BeTrue
        $languageRun.HelpOther | Should -BeExactly $languageRun.ProblemOther
        $languageRun.MessageEnglish | Should -BeExactly 'A PowerShell module is needed first'
        $languageRun.ButtonsEnglish | Should -BeExactly 'Cancel,Skip the Mail Checks,Check Again'
        @($languageRun.ButtonsOther) | Should -HaveCount 3
        foreach ($words in @($languageRun.ButtonsOther)) { ([string]$words).StartsWith($open) | Should -BeTrue }
        $languageRun.MessageOther.StartsWith($open) | Should -BeTrue
        $languageRun.AdviceOther.StartsWith($open) | Should -BeTrue
        $languageRun.VersionOther.StartsWith($open) | Should -BeTrue
        $languageRun.ReadyOther.StartsWith($open) | Should -BeTrue
    }
    It 'fills every text of the window file from the table' -Skip:$NoWpf {
        $languageRun.WordCount | Should -BeGreaterThan 100
        $languageRun.Unfilled | Should -BeNullOrEmpty
    }
    It 'leaves no text without a mark in the pseudo-language, apart from fixed names and values of the tenant' -Skip:$NoWpf {
        $languageRun.UnmarkedStart | Should -BeNullOrEmpty
        $languageRun.UnmarkedAbout | Should -BeNullOrEmpty
        $languageRun.UnmarkedRun | Should -BeNullOrEmpty
        $languageRun.UnmarkedResult | Should -BeNullOrEmpty
        $languageRun.RowUnmarked | Should -BeNullOrEmpty
    }
    It 'keeps the choice in the settings file of the folder it was given, and writes nothing else' -Skip:$NoWpf {
        $languageRun.SettingsFirstByte | Should -Be 123
        $document = ConvertFrom-Json -InputObject $languageRun.SettingsText
        $document.schemaVersion | Should -Be 1
        $document.language | Should -BeExactly 'fr'
        $languageRun.Files | Should -BeExactly 'settings.json'
    }
    It 'puts the About sheet into another language while it is open' -Skip:$NoWpf {
        $languageRun.AboutOther.StartsWith($open) | Should -BeTrue
        $languageRun.AboutRowOther.StartsWith($open) | Should -BeTrue
        $languageRun.AboutEnglish | Should -BeExactly 'Made and owned by Nexa Core Security.'
        $languageRun.AboutRowEnglish | Should -BeExactly 'Made by'
        $languageRun.AboutOpen | Should -Be 'Visible'
    }
    It 'keeps the pop-up on the language in use, also when it changes while the About sheet is open' -Skip:$NoWpf {
        $languageRun.AboutSegments | Should -BeExactly 'fr'
        $languageRun.AboutChosen | Should -BeExactly 'ar'
        $languageRun.AboutFlow | Should -Be 'RightToLeft'
        $languageRun.AboutBoth | Should -BeExactly 'ar'
        $languageRun.AboutOpenAfterChoice | Should -Be 'Visible'
    }
    It 'changes the language with each choice in the pop-up, and keeps each choice' -Skip:$NoWpf {
        $languageRun.BoxChosen | Should -BeExactly 'ar/ar'
        (ConvertFrom-Json -InputObject $languageRun.BoxKept).language | Should -BeExactly 'ar'
        $languageRun.BoxBack | Should -BeExactly 'fr/fr'
        (ConvertFrom-Json -InputObject $languageRun.BoxBackKept).language | Should -BeExactly 'fr'
    }
    It 'turns the window round for a language that runs right to left, and keeps paths, IDs and shapes as they are' -Skip:$NoWpf {
        $languageRun.FlowRtl | Should -Be 'RightToLeft'
        $languageRun.CheckedRtl | Should -Be 'ar'
        $languageRun.BoxFlow | Should -Be 'LeftToRight'
        $languageRun.SheetFlowRtl | Should -Be 'LeftToRight,RightToLeft,RightToLeft'
        $languageRun.TitleFlowRtl | Should -Be 'RightToLeft'
    }
    It 'puts a read that is going into another language, keeps its place, and gives the run the language of the window' -Skip:$NoWpf {
        $languageRun.RunIndex | Should -Be 2
        $languageRun.RunLanguage | Should -Be 'ar'
        $languageRun.RunTitleRtl.StartsWith($open) | Should -BeTrue
        $languageRun.RunStepRtl.StartsWith($open) | Should -BeTrue
        $plan = @(& $module { Get-StepPlan })
        $languageRun.RunTitleEnglish | Should -BeExactly 'Reading the tenant'
        $languageRun.RunStepEnglish | Should -BeExactly ([string]$plan[2].Text)
        $languageRun.RunRowEnglish | Should -BeExactly ([string]$plan[0].Text)
        $languageRun.RunCountEnglish | Should -BeExactly "Step 3 of $($plan.Count)"
        $languageRun.RunIndexAfter | Should -Be 2
        $languageRun.RunEnded | Should -BeTrue
    }
    It 'puts open results into another language from their messages, and keeps the chosen row of the sidebar and the chosen check' -Skip:$NoWpf {
        $languageRun.Screen | Should -Be 'Result'
        $languageRun.ChosenId | Should -Not -BeNullOrEmpty
        $languageRun.ChosenIdOther | Should -BeExactly $languageRun.ChosenId
        $languageRun.TileOther | Should -BeTrue
        $languageRun.RowsOther | Should -Be $languageRun.RowsEnglish
        $languageRun.SummaryOther.StartsWith($open) | Should -BeTrue
        $languageRun.DetailOther.StartsWith($open) | Should -BeTrue
        $languageRun.FindingOther.Contains($open) | Should -BeTrue
        $languageRun.TileWordOther.StartsWith($open) | Should -BeTrue
        @($languageRun.TitleOther.ToCharArray() | Where-Object { [string]$_ -eq $open }).Count | Should -BeGreaterThan 4
        $languageRun.HeadingOther.StartsWith($open) | Should -BeTrue
        $languageRun.SavedOther.StartsWith($open) | Should -BeTrue
        # And back again, word for word.
        $languageRun.ChosenIdBack | Should -BeExactly $languageRun.ChosenId
        $languageRun.SummaryBack | Should -BeExactly $languageRun.SummaryEnglish
        $languageRun.DetailBack | Should -BeExactly $languageRun.DetailEnglish
    }
    It 'gives back the language that was in use when the window closes' -Skip:$NoWpf {
        $languageRun.LanguageAfter | Should -BeExactly $languageRun.LanguageBefore
    }
}

Describe 'App window: the example' {
    BeforeAll {
        $module = Get-Module -Name M365ChecklistReader
        $repository = Get-TestRepositoryRoot
        $raw = Get-TestXamlRawDocument
        $rawElements = @($raw.SelectNodes('//*'))
    }
    It 'is the made-up poor tenant of the tests, in the module folder, which every release holds' {
        $path = & $module { Get-UiExamplePath }
        $path | Should -BeExactly (Join-Path -Path $repository -ChildPath 'src\M365ChecklistReader\Examples\poor-tenant.json')
        Test-Path -LiteralPath $path -PathType Leaf | Should -BeTrue
        # A copy of the test data, byte for byte. Change both together.
        (Get-FileHash -LiteralPath $path).Hash | Should -BeExactly (Get-FileHash -LiteralPath (Join-Path -Path $repository -ChildPath 'tests\fixtures\poor-tenant.json')).Hash
        # Nothing may take it out of the ZIP, and the script that makes the ZIP looks for it there.
        (Get-Content -LiteralPath (Join-Path -Path $repository -ChildPath '.gitattributes') -Raw) | Should -Not -Match 'export-ignore'
        $package = Get-Content -LiteralPath (Join-Path -Path $repository -ChildPath 'tools\New-ReleasePackage.ps1') -Raw
        $package | Should -Match "src/M365ChecklistReader/Examples/poor-tenant\.json"
        $package | Should -Match 'throw "The example is not in the ZIP'
    }
    It 'is told apart from every other snapshot by its path' {
        (& $module { Test-UiExample -Path (Get-UiExamplePath) }) | Should -BeTrue
        foreach ($other in @('', 'C:\old\snapshot.json', (Join-Path -Path $repository -ChildPath 'tests\fixtures\good-tenant.json'))) {
            (& $module { param($p) Test-UiExample -Path $p } $other) | Should -BeFalse
        }
    }
    It 'has a quiet button of its own under the row for a saved snapshot, and no second main action' {
        $button = @($rawElements | Where-Object { (Get-TestXamlName -Element $_) -eq 'ExampleButton' })
        $button | Should -HaveCount 1
        $button[0].GetAttribute('Style') | Should -Be '{StaticResource Button.Link}'
        @($button[0].SelectNodes('ancestor::*') | Where-Object { (Get-TestXamlName -Element $_) -eq 'SnapshotCard' }) | Should -HaveCount 1
        $note = @($rawElements | Where-Object { (Get-TestXamlName -Element $_) -eq 'ExampleNote' })
        $note | Should -HaveCount 1
        $note[0].GetAttribute('Visibility') | Should -Be 'Collapsed'
        # Not by colour alone: the notice has a shape.
        @($note[0].SelectNodes('.//*[local-name()="Path"]')) | Should -HaveCount 1
    }
    It 'opens from its button in three languages with 24 results, says that it is made up, offers no report and writes nothing' -Skip:$NoWpf {
        $folder = Join-Path -Path $TestDrive -ChildPath ('example-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $folder | Out-Null
        $script = {
            param($Manifest, $Folder, $Other)
            $ErrorActionPreference = 'Stop'
            Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml, System.Windows.Forms
            Import-Module $Manifest -Force
            & (Get-Module -Name M365ChecklistReader) {
                param($Folder, $Other)
                function Wait-TestRun {
                    $state = $script:UiState
                    $deadline = (Get-Date).AddSeconds(120)
                    while ($null -ne $state.Run -and (Get-Date) -lt $deadline) {
                        $frame = [System.Windows.Threading.DispatcherFrame]::new()
                        $stop = [System.Windows.Threading.DispatcherOperationCallback] { param($f) $f.Continue = $false; $null }
                        [void][System.Windows.Threading.Dispatcher]::CurrentDispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::Background, $stop, $frame)
                        [System.Windows.Threading.Dispatcher]::PushFrame($frame)
                        Start-Sleep -Milliseconds 50
                    }
                }
                $root = Split-Path -Path (Split-Path -Path $script:ModuleRoot -Parent) -Parent
                $stamp = { (@(Get-ChildItem -LiteralPath (Join-Path -Path $root -ChildPath 'tests\fixtures') -Force | ForEach-Object { "$($_.Name):$($_.Length):$($_.LastWriteTimeUtc.Ticks)" }) -join '|') }
                $before = & $stamp
                foreach ($language in @('en', 'fr', 'ar')) {
                    $window = Initialize-UiWindow -MemoryFolder (Join-Path -Path $Folder -ChildPath 'memory') -Language $language
                    try {
                        $state = $script:UiState
                        $control = $state.Control
                        $control.OutputFolderBox.Text = (Join-Path -Path $Folder -ChildPath 'output')
                        $out = [ordered]@{ Language = [string]$state.Language; Offered = [string]$control.ExamplePanel.Visibility }
                        $control.ExampleButton.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent))
                        $out.Mode = [string]$state.Run.Mode
                        $out.NoFiles = "$($state.Run.OutputPath)|$($state.Run.Html)"
                        Wait-TestRun
                        $out.Screen = [string]$state.Screen
                        $out.Message = [string]$control.MessageTitle.Text
                        $out.Note = [string]$control.ExampleNote.Visibility
                        $out.NoteText = [string]$control.ExampleNoteText.Text
                        $out.Expected = Get-UiText -Id 'ui.example.note'
                        $out.Spoken = [string][System.Windows.Automation.AutomationProperties]::GetName($control.ResultSummary)
                        $out.Foot = [string]$control.OutputPathText.Text
                        $out.FootExpected = Get-UiText -Id 'ui.example.path'
                        $out.Buttons = "$($control.SaveReportButton.Visibility),$($control.OpenReportButton.Visibility),$($control.OpenFolderButton.Visibility)"
                        $out.Notes = "$($control.SaveTargetNote.Visibility),$($control.PrivateNote.Visibility)"
                        Select-UiFilter -Status All
                        $out.Rows = [int]$control.ResultList.Items.Count
                        # The notice follows the language, and the line at the foot stays with the list.
                        Show-UiLanguage -Language 'en'
                        $out.FootAfter = [string]$control.OutputPathText.Text
                        # Another snapshot after it is no example.
                        Invoke-UiStartAgain
                        Invoke-UiOpenSnapshot -Path $Other
                        Wait-TestRun
                        $out.OtherNote = [string]$control.ExampleNote.Visibility
                        $out.OtherSpoken = [string][System.Windows.Automation.AutomationProperties]::GetName($control.ResultSummary)
                        $out.OtherSave = "$($control.SaveReportButton.Visibility),$($control.SaveTargetNote.Visibility),$($control.PrivateNote.Visibility)"
                        $out.Files = (@(Get-ChildItem -LiteralPath $Folder -Recurse -Force | ForEach-Object { $_.Name }) -join ',')
                        $out.Fixtures = ((& $stamp) -ceq $before)
                        [pscustomobject]$out
                    }
                    finally {
                        $window.Close()
                        Close-UiSession
                    }
                }
            } $Folder $Other
        }.ToString()
        $result = @(Invoke-TestStaScript -Script $script -ArgumentList @((Get-TestModuleManifest), $folder, (Join-Path -Path $repository -ChildPath 'tests\fixtures\good-tenant.json')))
        (@($result | ForEach-Object { $_.Language }) -join ',') | Should -Be 'en,fr,ar'
        @($result | ForEach-Object { $_.NoteText } | Sort-Object -Unique) | Should -HaveCount 3
        $result[0].NoteText | Should -BeExactly 'This is an example. The tenant, the people and the results are made up.'
        foreach ($one in $result) {
            $one.Offered | Should -Be 'Visible'
            $one.Mode | Should -Be 'View'
            $one.NoFiles | Should -Be '|False'
            $one.Message | Should -Be ''
            $one.Screen | Should -Be 'Result'
            $one.Rows | Should -Be 24
            $one.Note | Should -Be 'Visible'
            $one.NoteText | Should -BeExactly $one.Expected
            # The focus starts on the summary, so a screen reader hears the notice first.
            $one.Spoken.StartsWith($one.Expected, [System.StringComparison]::Ordinal) | Should -BeTrue
            $one.Foot | Should -BeExactly $one.FootExpected
            $one.FootAfter | Should -BeExactly 'Example with made-up data, not your tenant. Nothing has been written.'
            $one.Buttons | Should -Be 'Collapsed,Collapsed,Collapsed'
            $one.Notes | Should -Be 'Collapsed,Collapsed'
            $one.OtherNote | Should -Be 'Collapsed'
            $one.OtherSpoken | Should -Be ''
            $one.OtherSave | Should -Be 'Visible,Visible,Visible'
            $one.Files | Should -Be ''
            $one.Fixtures | Should -BeTrue
        }
    }
    It 'is offered in a copy of the module alone, and not when its file is not there' -Skip:$NoWpf {
        $script = {
            param($Manifest, $Folder)
            $ErrorActionPreference = 'Stop'
            Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml, System.Windows.Forms
            Import-Module $Manifest -Force
            & (Get-Module -Name M365ChecklistReader) {
                param($Folder)
                $window = Initialize-UiWindow -MemoryFolder $Folder -Language 'en'
                try { [string]$script:UiState.Control.ExamplePanel.Visibility }
                finally { $window.Close(); Close-UiSession }
            } $Folder
        }.ToString()
        $alone = Join-Path -Path $TestDrive -ChildPath ('alone-' + [guid]::NewGuid().ToString('N'))
        Copy-Item -LiteralPath (Get-TestSourceFolder) -Destination (Join-Path -Path $alone -ChildPath 'src\M365ChecklistReader') -Recurse
        $copy = Join-Path -Path $alone -ChildPath 'src\M365ChecklistReader\M365ChecklistReader.psd1'
        $arguments = @($copy, (Join-Path -Path $alone -ChildPath 'memory'))
        @(Invoke-TestStaScript -Script $script -ArgumentList $arguments)[0] | Should -Be 'Visible'
        Remove-Item -LiteralPath (Join-Path -Path $alone -ChildPath 'src\M365ChecklistReader\Examples\poor-tenant.json')
        @(Invoke-TestStaScript -Script $script -ArgumentList $arguments)[0] | Should -Be 'Collapsed'
    }
    It 'keeps both buttons, the example, the folder and Options in view in a window of the usual size, in <_>' -Skip:$NoWpf -ForEach @('en', 'fr', 'ar') {
        $script = {
            param($Manifest, $Folder, $Language)
            $ErrorActionPreference = 'Stop'
            Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml, System.Windows.Forms
            Import-Module $Manifest -Force
            & (Get-Module -Name M365ChecklistReader) {
                param($Folder, $Language)
                $window = Initialize-UiWindow -MemoryFolder $Folder -Language $Language
                try {
                    $control = $script:UiState.Control
                    # As on a PC that is ready to read, with a path of the usual length.
                    $control.SetupPanel.Visibility = 'Collapsed'
                    $control.OutputFolderBox.Text = 'C:\Users\you\Documents\M365 Checklist Reader\2026-12-02 1430'
                    # The room inside a window of 1000 by 680, and inside the smallest, 640 by 540.
                    foreach ($size in @(@(986, 643), @(626, 503))) {
                        $window.Content.Measure([System.Windows.Size]::new($size[0], $size[1]))
                        $window.Content.Arrange([System.Windows.Rect]::new(0, 0, $size[0], $size[1]))
                        $window.Content.UpdateLayout()
                        $edge = { param($e) $e.TransformToAncestor($window.Content).Transform([System.Windows.Point]::new(0, $e.ActualHeight)).Y }
                        [pscustomobject]@{
                            Example = (& $edge $control.ExampleButton)
                            Options = (& $edge $control.OptionsExpander)
                            Room    = [double]$size[1]
                            Wide    = [double]$control.StartPanel.ScrollableWidth
                            Cut     = ([double]$control.ExampleButton.ActualWidth + 0.5 -lt [double]$control.ExampleButton.DesiredSize.Width - 8)
                        }
                    }
                }
                finally { $window.Close(); Close-UiSession }
            } $Folder $Language
        }.ToString()
        $sizes = @(Invoke-TestStaScript -Script $script -ArgumentList @((Get-TestModuleManifest), (Join-Path -Path $TestDrive -ChildPath ('fit-' + $_)), $_))
        $sizes | Should -HaveCount 2
        $sizes[0].Options | Should -BeLessOrEqual $sizes[0].Room
        foreach ($size in $sizes) {
            $size.Example | Should -BeLessOrEqual $size.Room
            $size.Wide | Should -Be 0
            $size.Cut | Should -BeFalse
        }
    }
}

Describe 'App window: the copied counts' {
    BeforeAll {
        $module = Get-Module -Name M365ChecklistReader
        $repository = Get-TestRepositoryRoot
        function Get-TestLeafText {
            # Every piece of text in a snapshot, to look for in what was copied.
            param($Node)

            if ($null -eq $Node) { return }
            if ($Node -is [string]) { $Node; return }
            if ($Node -is [System.Collections.IEnumerable]) { foreach ($item in $Node) { Get-TestLeafText -Node $item }; return }
            if ($Node -is [pscustomobject]) { foreach ($property in $Node.PSObject.Properties) { Get-TestLeafText -Node $property.Value } }
        }
    }
    It 'holds the version, the PowerShell, the counts and the status of each check for <Name>, and nothing else' -ForEach @(
        @{ Name = 'good-tenant' }
        @{ Name = 'poor-tenant' }
    ) {
        $results = @(Test-M365Checklist -Snapshot (Get-TestSnapshot -Name $Name) -Language 'en')
        $text = & $module { param($r) Get-UiCountsCopyText -Result $r } $results
        $lines = @($text -split "`r`n")
        $lines[0] | Should -Match '^Microsoft 365 Checklist Reader \d+\.\d+\.\d+$'
        $lines[1] | Should -BeExactly "$(& $module { Get-UiShellName }) $($PSVersionTable.PSVersion)"
        $label = '(Pass|Fail|Warning|Manual check|Not available|Error)'
        $counts = @($lines | Where-Object { $_ -cmatch "^${label}: \d+$" })
        $checks = @($lines | Where-Object { $_ -cmatch "^Check \d+: $label$" })
        $counts.Count | Should -Be @($results | Group-Object -Property Status).Count
        $checks | Should -HaveCount 24
        # The heading of two lines, two empty lines, the counts and the checks. No other line.
        $lines.Count | Should -Be (4 + $counts.Count + 24)
        (@($counts | ForEach-Object { [int]($_ -split ': ')[1] }) | Measure-Object -Sum).Sum | Should -Be 24
        foreach ($result in $results) { $lines | Should -Contain "Check $($result.Number): $(& $module { param($s) Get-StatusLabel -Status $s } $result.Status)" }
    }
    It 'holds no text of the tenant, in <Language>' -ForEach @(@{ Language = 'en' }, @{ Language = 'fr' }, @{ Language = 'ar' }) {
        foreach ($name in @('good-tenant', 'poor-tenant')) {
            $snapshot = Get-TestSnapshot -Name $name
            $results = @(Test-M365Checklist -Snapshot $snapshot -Language $Language)
            $text = & $module {
                param($r, $l)
                $before = $script:Language
                try { $script:Language = $l; Get-UiCountsCopyText -Result $r } finally { $script:Language = $before }
            } $results $Language
            # Short words such as 'on' or 'None' say nothing about a tenant.
            $values = @(Get-TestLeafText -Node $snapshot | Where-Object { $_.Trim().Length -ge 6 } | Sort-Object -Unique)
            $values.Count | Should -BeGreaterThan 60
            $shell = [string]$PSVersionTable.PSVersion
            foreach ($value in $values) {
                if ($shell.Contains($value)) { continue }
                $text.IndexOf($value, [System.StringComparison]::OrdinalIgnoreCase) | Should -Be -1 -Because "'$value' is from the tenant"
            }
            $text | Should -Not -Match '@'
            $text | Should -Not -Match '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}'
        }
    }
    It 'takes only the number and the status of a result, whatever else it holds' {
        $results = @(Test-M365Checklist -Snapshot (Get-TestSnapshot -Name 'poor-tenant') -Language 'en')
        $clean = & $module { param($r) Get-UiCountsCopyText -Result $r } $results
        foreach ($result in $results) {
            foreach ($name in @($result.PSObject.Properties | ForEach-Object { $_.Name } | Where-Object { @('Number', 'Status') -notcontains $_ })) { $result.$name = 'MARKER contoso.example' }
        }
        (& $module { param($r) Get-UiCountsCopyText -Result $r } $results) | Should -BeExactly $clean
        # A status that the tool does not know could be any text, so it is not copied.
        $results[0].Status = 'MARKER contoso.example'
        (& $module { param($r) Get-UiCountsCopyText -Result $r } $results) | Should -Not -Match 'MARKER|contoso'
    }
    It 'says so when the counts are those of the example' {
        $results = @(Test-M365Checklist -Snapshot (Get-TestSnapshot -Name 'poor-tenant') -Language 'en')
        @((& $module { param($r) Get-UiCountsCopyText -Result $r -Example } $results) -split "`r`n")[2] | Should -BeExactly 'Example with made-up data, not a real tenant.'
    }
    It 'is copied by its button, which says what it copies, and a note says that it was done, in <_>' -Skip:$NoWpf -ForEach @('en', 'fr', 'ar') {
        $script = {
            param($Manifest, $Folder, $Language)
            $ErrorActionPreference = 'Stop'
            Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml, System.Windows.Forms
            Import-Module $Manifest -Force
            & (Get-Module -Name M365ChecklistReader) {
                param($Folder, $Language)
                # The clipboard of the person at this PC is left alone.
                $script:TestCopied = @()
                function script:Copy-UiText { param([string]$Text) $script:TestCopied += $Text }
                $window = Initialize-UiWindow -MemoryFolder $Folder -Language $Language
                try {
                    $state = $script:UiState
                    $control = $state.Control
                    Invoke-UiOpenExample
                    $deadline = (Get-Date).AddSeconds(120)
                    while ($null -ne $state.Run -and (Get-Date) -lt $deadline) {
                        $frame = [System.Windows.Threading.DispatcherFrame]::new()
                        $stop = [System.Windows.Threading.DispatcherOperationCallback] { param($f) $f.Continue = $false; $null }
                        [void][System.Windows.Threading.Dispatcher]::CurrentDispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::Background, $stop, $frame)
                        [System.Windows.Threading.Dispatcher]::PushFrame($frame)
                        Start-Sleep -Milliseconds 50
                    }
                    $before = [string]$control.CopyDetailNote.Visibility
                    $control.CopyCountsButton.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent))
                    [pscustomobject]@{
                        Times    = $script:TestCopied.Count
                        Same     = ($script:TestCopied[0] -ceq (Get-UiCountsCopyText -Result $state.Result -Example))
                        Before   = $before
                        After    = [string]$control.CopyDetailNote.Visibility
                        Note     = [string]$control.CopyCountsNote.Text
                        Expected = (Get-UiText -Id 'ui.counts.note')
                    }
                }
                finally { $window.Close(); Close-UiSession }
            } $Folder $Language
        }.ToString()
        $one = @(Invoke-TestStaScript -Script $script -ArgumentList @((Get-TestModuleManifest), (Join-Path -Path $TestDrive -ChildPath ('counts-' + [guid]::NewGuid().ToString('N'))), $_))[0]
        $one.Times | Should -Be 1
        $one.Same | Should -BeTrue
        $one.Before | Should -Be 'Collapsed'
        $one.After | Should -Be 'Visible'
        $one.Note | Should -BeExactly $one.Expected
    }
}
