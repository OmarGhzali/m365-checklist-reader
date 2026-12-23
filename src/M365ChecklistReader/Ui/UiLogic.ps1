# Logic for the app window that needs no window. Everything here can be tested
# without WPF: colours, paths, prerequisites, options, steps, view rows and messages.

function Get-UiPalette {
    # The colours of the light theme, by brush name. They are kept in Palette.ps1.
    # MainWindow.xaml holds the same values in its palette block, and a test
    # compares the two.
    param()

    return (Get-WindowPalette)
}

function Get-UiHighContrastMap {
    # In high-contrast mode Windows chooses every colour. This says which colour of
    # Windows stands in for each brush. Surfaces use the window colour and text uses
    # the text colour, so that the two can never be the same. Hairlines and borders
    # use the text colour, and a status is told by its shape and its words. The fill
    # of the main action and of a ticked switch uses the highlight colour, with the
    # highlight text colour on it. Text that acts as a link uses the colour of a link.
    param()

    $map = [ordered]@{}
    foreach ($name in (Get-UiPalette).Keys) {
        if ($name -match '^Brush\.(Window|Content|Sidebar|Fill|FillStrong|RowSelected|AccentTint)$') {
            $map[$name] = 'Window'
        }
        elseif ($name -match '^Brush\.(Accent|AccentDeep|MarkCore|MarkCoreLight)$') {
            $map[$name] = 'Highlight'
        }
        elseif ($name -eq 'Brush.OnAccent') {
            $map[$name] = 'HighlightText'
        }
        elseif ($name -eq 'Brush.AccentText') {
            $map[$name] = 'HotTrack'
        }
        elseif ($name -eq 'Brush.DisabledText') {
            $map[$name] = 'GrayText'
        }
        else {
            $map[$name] = 'WindowText'
        }
    }
    return $map
}

function Get-UiFocusRingOpacity {
    # How solid the focus ring is drawn. The ring is in the accent colour and lets
    # a little of what lies behind it through. MainWindow.xaml holds the same
    # number, and a test compares the two.
    param()

    return 0.7
}

function Get-UiChosenRowNoteOpacity {
    # How solid the second line of the chosen check is drawn, on the accent.
    # MainWindow.xaml holds the same number, and a test compares the two.
    param()

    return 0.85
}

function Get-UiBlendedColour {
    # The colour that is seen when one colour is drawn over another and is not
    # fully solid. Both are written as #RRGGBB.
    param(
        [Parameter(Mandatory = $true)][string]$Foreground,
        [Parameter(Mandatory = $true)][string]$Background,
        [double]$Opacity = 1.0
    )

    $part = for ($index = 0; $index -lt 3; $index++) {
        $over = [int]("0x" + $Foreground.Substring(1 + (2 * $index), 2))
        $under = [int]("0x" + $Background.Substring(1 + (2 * $index), 2))
        '{0:X2}' -f [int][System.Math]::Round(($over * $Opacity) + ($under * (1 - $Opacity)))
    }
    return ('#' + ($part -join ''))
}

function Get-UiContrastRatio {
    # The WCAG contrast ratio of two colours written as #RRGGBB.
    param(
        [Parameter(Mandatory = $true)][string]$Foreground,
        [Parameter(Mandatory = $true)][string]$Background
    )

    $light = foreach ($colour in @($Foreground, $Background)) {
        $sum = 0.0
        $weight = @(0.2126, 0.7152, 0.0722)
        for ($index = 0; $index -lt 3; $index++) {
            $value = [int]("0x" + $colour.Substring(1 + (2 * $index), 2)) / 255.0
            if ($value -le 0.03928) { $value = $value / 12.92 } else { $value = [System.Math]::Pow((($value + 0.055) / 1.055), 2.4) }
            $sum += $weight[$index] * $value
        }
        $sum
    }
    $high = [System.Math]::Max($light[0], $light[1])
    $low = [System.Math]::Min($light[0], $light[1])
    return [System.Math]::Round((($high + 0.05) / ($low + 0.05)), 2)
}

function Get-UiPalettePair {
    # Every pair of colours the window puts together, with the least contrast it must
    # have: 4.5 to 1 for text, 3 to 1 for the focus ring, for the shape of a status
    # and for the borders that show where a control is. A test fails when a pair
    # falls short. Opacity is less than 1 for the focus ring, which is not fully
    # solid: its ratio is that of the colour that is seen.
    param()

    $pair = New-Object 'System.Collections.Generic.List[object]'
    # The surfaces that hold text: the window, a group, the sidebar, the fill of a
    # row under the pointer and the fill of the chosen row of the sidebar.
    $surfaces = @('Brush.Window', 'Brush.Content', 'Brush.Sidebar', 'Brush.Fill', 'Brush.RowSelected')
    foreach ($surface in $surfaces) {
        $pair.Add(@('Brush.Label', $surface, 4.5, 'Text', 1.0))
        $pair.Add(@('Brush.Secondary', $surface, 4.5, 'Secondary text', 1.0))
        $pair.Add(@('Brush.AccentText', $surface, 4.5, 'Text that acts as a link', 1.0))
        $pair.Add(@('Brush.ControlBorder', $surface, 3.0, 'Border of a button, a box, a switch or the thumb of a scroll bar', 1.0))
        $pair.Add(@('Brush.Accent', $surface, 3.0, 'Main button, ticked switch, progress bar and the bar of a chosen row', 1.0))
        $pair.Add(@('Brush.Focus', $surface, 3.0, 'Focus ring', (Get-UiFocusRingOpacity)))
    }
    $pair.Add(@('Brush.Label', 'Brush.FillStrong', 4.5, 'Text on a pressed button', 1.0))
    $pair.Add(@('Brush.AccentText', 'Brush.AccentTint', 4.5, 'Text that acts as a link, under the pointer', 1.0))
    $pair.Add(@('Brush.OnAccent', 'Brush.Accent', 4.5, 'Main button text, and the icon on its tile', 1.0))
    $pair.Add(@('Brush.OnAccent', 'Brush.AccentDeep', 4.5, 'Main button text, under the pointer', 1.0))
    # The chosen row of the list of checks is filled with the accent. Its title and
    # the shape of its status are in the colour of text on the accent, its second
    # line lets a little of the fill through, and so does its focus ring.
    $pair.Add(@('Brush.OnAccent', 'Brush.Accent', 4.5, 'Second line of the chosen check', (Get-UiChosenRowNoteOpacity)))
    $pair.Add(@('Brush.OnAccent', 'Brush.Accent', 3.0, 'Shape of a status and focus ring on the chosen check', (Get-UiFocusRingOpacity)))
    # A pressed main button is darkened with the text colour, so its fill lies between these two.
    $pair.Add(@('Brush.OnAccent', 'Brush.Label', 4.5, 'Main button text, pressed', 1.0))
    $pair.Add(@('Brush.DisabledText', 'Brush.Fill', 4.5, 'Disabled button text', 1.0))
    $pair.Add(@('Brush.Content', 'Brush.TileNeutral', 3.0, 'The icon on a grey tile', 1.0))
    foreach ($status in @('Pass', 'Warning', 'Fail', 'Manual', 'NotAvailable', 'Error')) {
        foreach ($surface in $surfaces) {
            $pair.Add(@("Brush.Status.$status", $surface, 3.0, 'Shape of a status', 1.0))
            $pair.Add(@("Brush.StatusText.$status", $surface, 4.5, 'Words of a status', 1.0))
        }
    }
    $pair.Add(@('Brush.Mark', 'Brush.Content', 3.0, 'The letter of the mark', 1.0))
    $pair.Add(@('Brush.Mark', 'Brush.Window', 3.0, 'The letter of the mark, in the toolbar', 1.0))
    $pair.Add(@('Brush.MarkCore', 'Brush.Content', 3.0, 'The core point of the mark', 1.0))
    $pair.Add(@('Brush.MarkCore', 'Brush.Window', 3.0, 'The core point of the mark, in the toolbar', 1.0))
    $pair.Add(@('Brush.Content', 'Brush.Mark', 3.0, 'The letter of the mark on the icon', 1.0))
    $pair.Add(@('Brush.MarkCoreLight', 'Brush.Mark', 3.0, 'The core point of the mark on the icon', 1.0))

    $palette = Get-UiPalette
    foreach ($item in $pair) {
        $seen = Get-UiBlendedColour -Foreground $palette[[string]$item[0]] -Background $palette[[string]$item[1]] -Opacity ([double]$item[4])
        [pscustomobject][ordered]@{
            Foreground = [string]$item[0]
            Background = [string]$item[1]
            Minimum    = [double]$item[2]
            Use        = [string]$item[3]
            Opacity    = [double]$item[4]
            Ratio      = (Get-UiContrastRatio -Foreground $seen -Background $palette[[string]$item[1]])
        }
    }
}
function Get-UiShape {
    # The shapes the window draws, as path data in a box of 16 by 16.
    param([Parameter(Mandatory = $true)][string]$Name)

    return (Get-ShapePath -Name $Name)
}

function Get-UiLayout {
    # How the screens are arranged for a window of the given width. The height
    # changes nothing: the panes scroll by themselves.
    # The results have three panes side by side: the sidebar, the list and the
    # detail. Compact: the window is too narrow for three, so the sidebar gives
    # way to one line above the list, with the way back and a pop-up button that
    # holds what the sidebar listed, and the list is a little narrower.
    # The list and the detail each scroll by themselves at every size, so the
    # screen itself never scrolls.
    # The start screen is one column of a fixed width, which fits the smallest
    # window, so it is arranged the same way at every size.
    param(
        [Parameter(Mandatory = $true)][double]$Width
    )

    $result = 'Wide'
    if ($Width -lt 820) { $result = 'Compact' }
    return [pscustomobject][ordered]@{
        Result = $result
    }
}

function Get-UiMarkup {
    # The text of the window file, ready to load. The window file names how long its
    # two kinds of motion last. When Windows is set to show no animation, both are
    # set to nothing here, so that every change is shown at once.
    param(
        [Parameter(Mandatory = $true)][string]$Markup,
        [bool]$Animate = $true
    )

    if ($Animate) {
        return $Markup
    }
    return [regex]::Replace($Markup, '(<Duration x:Key="Motion\.[A-Za-z]+">)[^<]*(</Duration>)', '${1}0:0:0${2}')
}

function Get-UiAbout {
    # What the About sheet says: whose app this is, its version and its licence.
    # The web address is plain text. The app opens nothing on the web.
    param([string]$Version = [string]$script:ToolVersion)

    # The version and the address run left to right in every language.
    $row = @(
        @{ Label = (Get-UiText -Id 'ui.about.label.version'); Value = (Get-UiText -Id 'text.value' -Value (ConvertTo-LtrValue -Text $Version)) }
        @{ Label = (Get-UiText -Id 'ui.about.label.madeBy'); Value = (Get-UiText -Id 'ui.about.value.owner') }
        @{ Label = (Get-UiText -Id 'ui.about.label.copyright'); Value = (Get-UiText -Id 'ui.about.value.copyright') }
        @{ Label = (Get-UiText -Id 'ui.about.label.licence'); Value = (Get-UiText -Id 'ui.about.value.licence') }
        @{ Label = (Get-UiText -Id 'ui.about.label.website'); Value = (Get-UiText -Id 'text.value' -Value (ConvertTo-LtrValue -Text 'www.nexa-coresolutions.com')) }
    )
    return [pscustomobject][ordered]@{
        Title = [string]$script:ProductName
        Owner = (Get-UiText -Id 'ui.about.owner')
        # First marks the row with no hairline above it.
        Row   = @(foreach ($entry in $row) {
                [pscustomobject][ordered]@{
                    Label          = [string]$entry.Label
                    Value          = [string]$entry.Value
                    AccessibleName = (Get-UiText -Id 'text.label' -Value ([string]$entry.Label), ([string]$entry.Value))
                    First          = ([string]$entry.Label -eq [string]$row[0].Label)
                }
            })
        Note  = (Get-UiText -Id 'ui.about.note')
    }
}

function Get-UiDocumentFolder {
    # The Documents folder of the person who runs the app.
    return [System.Environment]::GetFolderPath('MyDocuments')
}

function Get-UiDefaultOutputRoot {
    # The folder that holds the dated report folders. It is the Documents folder,
    # unless a sync client copies Documents to the cloud. Then it is the profile
    # folder, which stays on this computer.
    param(
        [string]$DocumentFolder = (Get-UiDocumentFolder),
        [string]$UserProfile = [string]$env:USERPROFILE,
        [string[]]$SyncRoot = @($env:OneDrive, $env:OneDriveCommercial, $env:OneDriveConsumer)
    )

    $redirected = (Test-UiSyncedPath -Path $DocumentFolder -SyncRoot $SyncRoot)
    if ([string]::IsNullOrWhiteSpace($DocumentFolder)) { $redirected = $true }
    if ($redirected -and [string]::IsNullOrWhiteSpace($UserProfile)) {
        # There is nowhere better. The window still warns that the folder is synced.
        return [pscustomobject][ordered]@{ Root = $DocumentFolder; Redirected = $false }
    }
    if ($redirected) {
        return [pscustomobject][ordered]@{ Root = $UserProfile; Redirected = $true }
    }
    return [pscustomobject][ordered]@{ Root = $DocumentFolder; Redirected = $false }
}

function Get-UiDefaultOutputPath {
    # A new dated folder, for example Documents\M365 Checklist Reader\2026-12-02 1430.
    # If that folder exists already and holds something, a number is added, so that
    # nothing is replaced. An empty folder, left by a read that did not finish, is used again.
    param(
        [Parameter(Mandatory = $true)][string]$Root,
        [datetime]$Now = (Get-Date)
    )

    return (Get-UiDatedOutputPath -Parent (Join-Path -Path $Root -ChildPath 'M365 Checklist Reader') -Now $Now)
}

function Get-UiDatedOutputPath {
    # A new dated folder inside the given folder. It makes nothing: it only names it.
    param(
        [Parameter(Mandatory = $true)][string]$Parent,
        [datetime]$Now = (Get-Date)
    )

    $stamp = $Now.ToString('yyyy-MM-dd HHmm', [System.Globalization.CultureInfo]::InvariantCulture)
    # Joined as text, so that a drive that is not there at the moment does not matter.
    $first = $Parent.TrimEnd('\') + '\' + $stamp
    $path = $first
    $number = 2
    while ((Test-Path -LiteralPath $path) -and -not (Test-UiEmptyFolder -Path $path)) {
        $path = "$first ($number)"
        $number++
    }
    return $path
}

function Get-UiNextOutputFolder {
    # Which folder the start screen offers when it is shown again.
    # A folder the person typed or chose, and has not used yet, is kept as it is.
    # A folder that has just been used is not offered again, because a read does not
    # write into a folder that holds a report. If the person chose that folder, a
    # new dated folder beside it is offered, so that the place they chose is kept.
    # If it was the app's own suggestion, a new suggestion is made in the same place.
    param(
        [AllowEmptyString()][string]$Current,
        [AllowEmptyString()][string]$Suggested,
        [AllowEmptyString()][string]$Used,
        [AllowEmptyString()][string]$ChosenParent,
        [Parameter(Mandatory = $true)][string]$DefaultRoot,
        [datetime]$Now = (Get-Date)
    )

    $folder = ([string]$Current).Trim()
    $untouched = ($folder -eq '' -or $folder -eq $Suggested)
    $justUsed = ($folder -ne '' -and $folder -eq $Used)
    if (-not $untouched -and -not $justUsed) {
        return [pscustomobject][ordered]@{ Replace = $false; Path = $folder; ChosenParent = [string]$ChosenParent; IsDefault = $false }
    }
    $parent = [string]$ChosenParent
    if ($justUsed -and -not $untouched) {
        # The person chose this folder themselves. Stay beside it.
        $parent = Get-UiParentFolder -Path $folder
    }
    if ([string]::IsNullOrWhiteSpace($parent)) {
        return [pscustomobject][ordered]@{ Replace = $true; Path = (Get-UiDefaultOutputPath -Root $DefaultRoot -Now $Now); ChosenParent = ''; IsDefault = $true }
    }
    return [pscustomobject][ordered]@{ Replace = $true; Path = (Get-UiDatedOutputPath -Parent $parent -Now $Now); ChosenParent = $parent; IsDefault = $false }
}

function Get-UiParentFolder {
    # The folder that holds the given folder, worked out from the text alone, so
    # that a drive that is not there at the moment does not matter. '' when the
    # path has no folder above it.
    param([AllowEmptyString()][string]$Path)

    $text = ([string]$Path).Trim().TrimEnd('\')
    $cut = $text.LastIndexOf('\')
    if ($cut -lt 2) {
        return ''
    }
    $parent = $text.Substring(0, $cut)
    # 'D:' is not a folder. 'D:\' is.
    if ($parent -match '^[A-Za-z]:$') { $parent = "$parent\" }
    return $parent
}

function Get-UiSnapshotStartFolder {
    # Where the picker for a saved snapshot opens: the first of these folders that
    # exists. Reports are kept in dated folders, so the folder that holds them is
    # the place to start. Returns '' when none exists, and the picker then opens
    # where Windows last left it.
    param([string[]]$Candidate)

    foreach ($folder in @($Candidate)) {
        $path = ([string]$folder).Trim()
        if ($path -eq '') { continue }
        if (Test-Path -LiteralPath $path -PathType Container) {
            return $path
        }
    }
    return ''
}

function Get-UiSnapshotFilter {
    # The kinds of file the picker for a saved snapshot shows. The first one shows
    # snapshots only, so that results.json, which is not a snapshot, is not offered.
    # The bar parts the names from the patterns, so a name must not hold one.
    $snapshots = (Get-UiText -Id 'ui.snapshot.filter.snapshots').Replace('|', '')
    $json = (Get-UiText -Id 'ui.snapshot.filter.json').Replace('|', '')
    return ($snapshots + '|snapshot*.json|' + $json + '|*.json')
}

function Get-UiExamplePath {
    # The made-up tenant that 'See an Example' opens. It is the poor example of
    # the tests, in the folder the app was extracted to. Returns '' when it is not
    # there, such as in a copy of the module alone, and it is then not offered.
    param()

    $top = $script:ModuleRoot
    $top = Split-Path -Path $top -Parent
    $top = Split-Path -Path $top -Parent
    if ([string]::IsNullOrWhiteSpace($top)) {
        return ''
    }
    $path = Join-Path -Path $top -ChildPath 'tests\fixtures\poor-tenant.json'
    if (Test-Path -LiteralPath $path -PathType Leaf) {
        return $path
    }
    return ''
}

function Test-UiExample {
    # True when the path is that of the example, however it was opened.
    param([AllowEmptyString()][string]$Path)

    $example = Get-UiExamplePath
    return ($example -ne '' -and $Path -eq $example)
}

function Get-UiSavedText {
    # The line at the foot of the results screen that says where the results are.
    param(
        [AllowEmptyString()][string]$OutputPath,
        [AllowEmptyString()][string]$SnapshotPath
    )

    if (-not [string]::IsNullOrWhiteSpace($OutputPath)) {
        return (Get-UiText -Id 'ui.result.savedTo' -Value (ConvertTo-LtrValue -Text $OutputPath))
    }
    if (Test-UiExample -Path $SnapshotPath) {
        return (Get-UiText -Id 'ui.example.path')
    }
    return (Get-UiText -Id 'ui.result.openedFrom' -Value (ConvertTo-LtrValue -Text $SnapshotPath))
}

function Get-UiSaveTargetText {
    # Says where 'Save a report' would write, before the person presses it.
    param([AllowEmptyString()][string]$Folder)

    return (Get-UiText -Id 'ui.result.saveTarget' -Value (ConvertTo-LtrValue -Text $Folder))
}

function Test-UiReportOffered {
    # Whether the results screen offers "Open the report". Only when this run wrote
    # report.html. A report.html that was in the folder before is from an earlier
    # run, and the person must never be led to it.
    param([string]$OutputPath, [switch]$WroteReport)

    if (-not $WroteReport -or [string]::IsNullOrWhiteSpace($OutputPath)) {
        return $false
    }
    return (Test-Path -LiteralPath (Join-Path -Path $OutputPath -ChildPath 'report.html') -PathType Leaf)
}

function Test-UiEmptyFolder {
    # True when the path is a folder with nothing in it.
    param([Parameter(Mandatory = $true)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Container)) {
        return $false
    }
    return (@(Get-ChildItem -LiteralPath $Path -Force | Select-Object -First 1).Count -eq 0)
}

function Test-UiSyncedPath {
    # True when the path is inside a folder that a sync client copies to the cloud.
    param(
        [AllowEmptyString()][string]$Path,
        [string[]]$SyncRoot = @($env:OneDrive, $env:OneDriveCommercial, $env:OneDriveConsumer)
    )

    if ([string]::IsNullOrWhiteSpace($Path)) {
        return $false
    }
    $candidate = $Path.Trim().TrimEnd('\') + '\'
    foreach ($root in @($SyncRoot)) {
        if ([string]::IsNullOrWhiteSpace($root)) { continue }
        $prefix = $root.Trim().TrimEnd('\') + '\'
        if ($candidate.StartsWith($prefix, [System.StringComparison]::OrdinalIgnoreCase)) {
            return $true
        }
    }
    return $false
}

function Get-UiOutputFolderWarning {
    # What the window says under the chosen folder, when the report would not stay
    # on this computer: the folder is inside OneDrive, or it is a share on another
    # computer. Returns '' when there is nothing to say. A network drive with a
    # letter, such as Z:, is not known here, so nothing is said about it.
    param(
        [AllowEmptyString()][string]$Path,
        [string[]]$SyncRoot = @($env:OneDrive, $env:OneDriveCommercial, $env:OneDriveConsumer)
    )

    $folder = ([string]$Path).Trim()
    if ($folder -match '^\\\\(?!\?\\[A-Za-z]:)') {
        return (Get-UiText -Id 'ui.folder.warning.share')
    }
    if (Test-UiSyncedPath -Path $folder -SyncRoot $SyncRoot) {
        return (Get-UiText -Id 'ui.folder.warning.oneDrive')
    }
    return ''
}

function Get-UiShellName {
    # The name of the PowerShell the app runs in, as shown in the Start menu.
    # A module must be installed from the same one.
    param([string]$Edition = [string]$PSVersionTable.PSEdition)

    if ($Edition -eq 'Core') {
        return 'PowerShell 7'
    }
    return 'Windows PowerShell'
}

function Get-UiPrerequisite {
    # Says whether the two Microsoft modules are installed. The app never installs them.
    # It only shows the command to copy.
    param(
        [object[]]$AvailableModule,
        [string]$Edition = (Get-PowerShellEdition)
    )

    $wanted = @(
        @{ Key = 'Graph'; Name = 'Microsoft.Graph.Authentication'; MinimumVersion = '2.0.0' }
        @{ Key = 'Exchange'; Name = 'ExchangeOnlineManagement'; MinimumVersion = '3.0.0' }
    )
    if (-not $PSBoundParameters.ContainsKey('AvailableModule')) {
        $AvailableModule = @(Get-Module -ListAvailable -Name @($wanted | ForEach-Object { $_.Name }) -ErrorAction SilentlyContinue)
    }

    # The version of each module that a read would use: the tested one when it is
    # installed, see Invoke-TestedModuleImport, and otherwise the newest.
    $used = @{}
    foreach ($entry in $wanted) {
        $newest = $null
        foreach ($module in @(Get-ItemList $AvailableModule)) {
            if ([string]$module.Name -ne $entry.Name) { continue }
            $version = $null
            try { $version = [version]([string]$module.Version) } catch { $version = [version]'0.0' }
            if ([string]$version -eq $script:TestedModule[$entry.Key]) { $newest = $version; break }
            if ($null -eq $newest -or $version -gt $newest) { $newest = $version }
        }
        $used[$entry.Key] = $newest
    }
    $pair = Get-ModulePairState -GraphVersion ([string]$used.Graph) -ExchangeVersion ([string]$used.Exchange) -Edition $Edition

    foreach ($entry in $wanted) {
        $newest = $used[$entry.Key]
        $found = ($null -ne $newest)
        $ready = ($found -and $newest -ge [version]$entry.MinimumVersion)
        # Two versions that fail together. The one that was not tested is to blame.
        $conflict = ($pair -eq 'Fails' -and [string]$newest -ne $script:TestedModule[$entry.Key])
        $command = "Install-Module $($entry.Name) -RequiredVersion $($script:TestedModule[$entry.Key]) -Scope CurrentUser"
        if ($found -and ($conflict -or -not $ready)) {
            # With -Force the version is installed beside the one that is there.
            $command = "$command -Force"
        }

        $version = $(if ($found) { [string]$newest } else { '' })
        $other = @($wanted | Where-Object { $_.Key -ne $entry.Key })[0]
        $otherText = "$($other.Name) $([string]$used[$other.Key])"
        $statusText = Get-UiModuleStatusText -Row ([pscustomobject]@{ Key = [string]$entry.Key; Found = $found; Ready = $ready; Version = $version; MinimumVersion = [string]$entry.MinimumVersion; Conflict = $conflict; Other = $otherText })
        [pscustomobject][ordered]@{
            Key            = [string]$entry.Key
            Name           = [string]$entry.Name
            Found          = $found
            Ready          = $ready
            Version        = $version
            MinimumVersion = [string]$entry.MinimumVersion
            Conflict       = $conflict
            Other          = $otherText
            NotTried       = ($pair -eq 'NotTried')
            StatusText     = $statusText
            InstallCommand = $command
        }
    }
}

function Get-UiMissingPrerequisite {
    # The modules that stop a tenant from being read with the chosen options.
    param(
        [object[]]$Prerequisite,
        [switch]$SkipExchange
    )

    foreach ($row in @(Get-ItemList $Prerequisite)) {
        # Without the mail checks a pair that fails together does no harm.
        if ($row.Ready -and (-not $row.Conflict -or $SkipExchange)) { continue }
        if ($row.Key -eq 'Exchange' -and $SkipExchange) { continue }
        $row
    }
}

function Get-UiReadyState {
    # What the start screen says about the set-up: ready, or what is needed.
    param(
        [object[]]$Prerequisite,
        [switch]$SkipExchange,
        [string]$ShellName = (Get-UiShellName),
        [string]$ShellVersion = [string]$PSVersionTable.PSVersion
    )

    $all = @(Get-ItemList $Prerequisite)
    $missing = @(Get-UiMissingPrerequisite -Prerequisite $all -SkipExchange:$SkipExchange)
    $graphReady = (@($all | Where-Object { $_.Key -eq 'Graph' -and $_.Ready }).Count -gt 0)
    $exchangeReady = (@($all | Where-Object { $_.Key -eq 'Exchange' -and $_.Ready }).Count -gt 0)

    $detail = New-Object 'System.Collections.Generic.List[string]'
    foreach ($row in $all) {
        $name = ConvertTo-LtrValue -Text ([string]$row.Name)
        if ($row.Found) { $detail.Add((Get-UiText -Id 'ui.ready.detail.found' -Value $name, (ConvertTo-LtrValue -Text ([string]$row.Version)))) } else { $detail.Add((Get-UiText -Id 'ui.ready.detail.missing' -Value $name)) }
    }
    $shell = ConvertTo-LtrValue -Text $ShellName
    $detail.Add((Get-UiText -Id 'ui.ready.detail.shell' -Value $shell, (ConvertTo-LtrValue -Text $ShellVersion)))

    $state = 'Ready'
    $text = Get-UiText -Id 'ui.ready.ready'
    $intro = ''
    $offerSkip = $false
    if ($missing.Count -gt 0) {
        $state = 'SetupNeeded'
        $text = Get-UiText -Id 'ui.ready.setup'
        if ($graphReady -and @($missing | Where-Object { $_.Conflict }).Count -gt 0) {
            $intro = Get-UiText -Id 'ui.ready.intro.conflict'
            $offerSkip = $true
        }
        elseif ($graphReady) {
            $intro = Get-UiText -Id 'ui.ready.intro.mail'
            $offerSkip = $true
        }
        elseif ($missing.Count -eq 1) {
            $intro = Get-UiText -Id 'ui.ready.intro.one'
        }
        else {
            $intro = Get-UiText -Id 'ui.ready.intro.two'
        }
        # Then what PowerShell may ask during the install, so that nobody stops at a question.
        $intro = Get-UiText -Id 'text.join2' -Value $intro, (Get-UiText -Id 'ui.ready.prompts')
    }
    elseif ($SkipExchange -and -not $exchangeReady) {
        $text = Get-UiText -Id 'ui.ready.readySkip'
    }
    elseif (-not $SkipExchange -and @($all | Where-Object { $_.NotTried }).Count -gt 0) {
        $text = Get-UiText -Id 'ui.ready.readyNotTried'
        $detail.Add((Get-UiText -Id 'ui.ready.detail.tested' -Value (ConvertTo-LtrValue -Text "Microsoft.Graph.Authentication $($script:TestedModule.Graph)"), (ConvertTo-LtrValue -Text "ExchangeOnlineManagement $($script:TestedModule.Exchange)")))
    }

    return [pscustomobject][ordered]@{
        State       = $state
        Text        = $text
        Intro       = $intro
        OfferSkip   = $offerSkip
        Missing     = @($missing | ForEach-Object { $_.Key })
        InstallHelp = (Get-UiText -Id 'ui.ready.installHelp' -Value $shell)
        Detail      = ($detail.ToArray() -join "`n")
    }
}

function Get-UiMissingModuleMessage {
    # Plain words for the person, when a module is missing.
    param(
        [object[]]$Missing,
        [string]$ShellName = (Get-UiShellName)
    )

    if (@(Get-ItemList $Missing | Where-Object { $_.Conflict }).Count -gt 0 -and @(Get-ItemList $Missing | Where-Object { -not $_.Ready }).Count -eq 0) {
        return (Get-UiNote -Kind MissingModule -Level Warning -Title (Get-Message -Id 'ui.missing.title.conflict') -Advice (Get-Message -Id 'ui.ready.intro.conflict') -Action @('CheckAgain', 'SkipMail'))
    }
    $names = @(Get-ItemList $Missing | ForEach-Object { $_.Name })
    $list = ConvertTo-ListValue -Item @($names | ForEach-Object { ConvertTo-LtrValue -Text ([string]$_) }) -Join comma
    $shell = ConvertTo-LtrValue -Text $ShellName
    $advice = Get-Message -Id 'ui.missing.advice' -Value $list, $shell
    $action = @('CheckAgain')
    if ($names -contains 'ExchangeOnlineManagement' -and $names -notcontains 'Microsoft.Graph.Authentication') {
        $advice = Get-Message -Id 'ui.missing.advice.skip' -Value $list, $shell
        $action = @('CheckAgain', 'SkipMail')
    }
    return (Get-UiNote -Kind MissingModule -Level Warning -Title (Get-Message -Id 'ui.missing.title') -Advice $advice -Action $action)
}

function ConvertTo-UiRunParameter {
    # Checks the options on the start screen and turns them into the parameters of
    # Invoke-M365ChecklistReader. Returns each problem in plain words, with the field
    # it belongs to. It never adds -Force: the app does not replace files.
    param(
        [AllowEmptyString()][string]$OutputPath,
        [AllowEmptyString()][string]$SnapshotPath,
        [AllowEmptyString()][string]$TenantId,
        [AllowEmptyString()][string]$SignInLogDays,
        [AllowEmptyString()][string]$MaxSignIns,
        [AllowEmptyString()][string]$DnsServer,
        [switch]$SkipExchange,
        [switch]$SkipDns,
        [switch]$Html,
        [switch]$OlderExchangeSignIn
    )

    $issue = New-Object 'System.Collections.Generic.List[object]'
    $folder = ([string]$OutputPath).Trim().Trim('"')
    $tenant = ([string]$TenantId).Trim()
    $daysText = ([string]$SignInLogDays).Trim()
    $maxText = ([string]$MaxSignIns).Trim()
    $server = ([string]$DnsServer).Trim()
    $days = 30
    $max = 5000
    $fromSnapshot = -not [string]::IsNullOrWhiteSpace($SnapshotPath)

    if ([string]::IsNullOrWhiteSpace($folder)) {
        $issue.Add([pscustomobject]@{ Field = 'OutputPath'; Message = (Get-Message -Id 'ui.problem.folder.none') })
    }
    elseif ($folder -notmatch '^([A-Za-z]:\\|\\\\[^\\]+\\[^\\]+)' -or $folder -match '[<>"|?*]' -or $folder.Substring(2) -match ':') {
        $issue.Add([pscustomobject]@{ Field = 'OutputPath'; Message = (Get-Message -Id 'ui.problem.folder.path' -Value (ConvertTo-LtrValue -Text 'C:\Users\you\Documents\M365 Checklist Reader'), (ConvertTo-LtrValue -Text '< > " | ? *')) })
    }
    else {
        # Every file the tool can write counts, also one that this run will not
        # write. An older report.html left beside new results would look like part
        # of this run.
        foreach ($name in @('results.json', 'report.md', 'snapshot.json', 'report.html')) {
            if (Test-Path -LiteralPath (Join-Path -Path $folder -ChildPath $name)) {
                $issue.Add([pscustomobject]@{ Field = 'OutputPath'; Message = (Get-Message -Id 'ui.problem.folder.holds' -Value (ConvertTo-LtrValue -Text $name)) })
                break
            }
        }
    }

    if (-not $fromSnapshot) {
        if ($tenant -ne '' -and $tenant -notmatch '^[A-Za-z0-9]([A-Za-z0-9.-]{0,251}[A-Za-z0-9])?$') {
            $issue.Add([pscustomobject]@{ Field = 'TenantId'; Message = (Get-Message -Id 'ui.problem.tenant' -Value (ConvertTo-LtrValue -Text '00000000-0000-0000-0000-000000000000'), (ConvertTo-LtrValue -Text 'example.com')) })
        }
        if ($daysText -eq '') { $daysText = '30' }
        if ($daysText -notmatch '^[0-9]{1,2}$' -or [int]$daysText -lt 1 -or [int]$daysText -gt 30) {
            $issue.Add([pscustomobject]@{ Field = 'SignInLogDays'; Message = (Get-Message -Id 'ui.problem.days') })
        }
        else {
            $days = [int]$daysText
        }
        if ($maxText -eq '') { $maxText = '5000' }
        if ($maxText -notmatch '^[0-9]{1,6}$' -or [int]$maxText -lt 100 -or [int]$maxText -gt 100000) {
            $issue.Add([pscustomobject]@{ Field = 'MaxSignIns'; Message = (Get-Message -Id 'ui.problem.max') })
        }
        else {
            $max = [int]$maxText
        }
        if ($server -ne '' -and -not $SkipDns -and -not (Test-DnsServerName -Name $server)) {
            $issue.Add([pscustomobject]@{ Field = 'DnsServer'; Message = (Get-Message -Id 'ui.problem.dns' -Value (ConvertTo-LtrValue -Text '192.0.2.53'), (ConvertTo-LtrValue -Text 'dns.example.com')) })
        }
    }

    $parameter = @{}
    if ($issue.Count -eq 0) {
        $parameter.OutputPath = $folder
        if ($Html) { $parameter.Html = $true }
        if ($fromSnapshot) {
            $parameter.SnapshotPath = [string]$SnapshotPath
        }
        else {
            if ($SkipExchange) { $parameter.SkipExchange = $true }
            elseif ($OlderExchangeSignIn) { $parameter.OlderExchangeSignIn = $true }
            if ($SkipDns) { $parameter.SkipDns = $true }
            if ($tenant -ne '') { $parameter.TenantId = $tenant }
            $parameter.SignInLogDays = $days
            $parameter.MaxSignIns = $max
            if ($server -ne '' -and -not $SkipDns) { $parameter.DnsServer = $server }
            # The app signs out of the sessions it opened when the read ends.
            $parameter.SignOut = $true
        }
    }

    # Each problem is a message of the table, and its words in the language in use.
    $issues = @(foreach ($one in $issue) {
            [pscustomobject]@{ Field = [string]$one.Field; Problem = (ConvertTo-UiShownText -Text (ConvertTo-MessageText -Message $one.Message)); Message = $one.Message }
        })
    $first = $null
    if ($issues.Count -gt 0) { $first = $issues[0] }
    return [pscustomobject][ordered]@{
        Valid     = ($issues.Count -eq 0)
        Problem   = $(if ($null -ne $first) { [string]$first.Problem } else { '' })
        Field     = $(if ($null -ne $first) { [string]$first.Field } else { '' })
        Issue     = $issues
        Parameter = $parameter
    }
}

function Get-UiOptionSummary {
    # One line that names the options that differ from the defaults. It is shown
    # next to the closed 'Options' heading.
    param(
        [AllowEmptyString()][string]$TenantId,
        [AllowEmptyString()][string]$SignInLogDays,
        [AllowEmptyString()][string]$MaxSignIns,
        [AllowEmptyString()][string]$DnsServer,
        [switch]$SkipExchange,
        [switch]$SkipDns,
        [switch]$Html,
        [switch]$OlderExchangeSignIn,
        [switch]$Remember
    )

    $part = New-Object 'System.Collections.Generic.List[string]'
    if ($SkipExchange) { $part.Add((Get-UiText -Id 'ui.summary.skipExchange')) }
    elseif ($OlderExchangeSignIn) { $part.Add((Get-UiText -Id 'ui.summary.olderSignIn')) }
    if ($SkipDns) { $part.Add((Get-UiText -Id 'ui.summary.skipDns')) }
    if (-not $Html) { $part.Add((Get-UiText -Id 'ui.summary.noHtml')) }
    if (([string]$TenantId).Trim() -ne '') { $part.Add((Get-UiText -Id 'ui.summary.tenant')) }
    if ($Remember) { $part.Add((Get-UiText -Id 'ui.summary.remember')) }
    # What was typed is shown as it is. A whole number chooses the plural form.
    $number = 0
    $days = ([string]$SignInLogDays).Trim()
    if ($days -ne '' -and $days -ne '30') {
        $count = $null
        if ([int]::TryParse($days, [ref]$number)) { $count = $number }
        $part.Add((Get-UiText -Id 'ui.summary.days' -Value $days -Count $count))
    }
    $max = ([string]$MaxSignIns).Trim()
    if ($max -ne '' -and $max -ne '5000') {
        $count = $null
        if ([int]::TryParse($max, [ref]$number)) { $count = $number }
        $part.Add((Get-UiText -Id 'ui.summary.max' -Value $max -Count $count))
    }
    if (([string]$DnsServer).Trim() -ne '' -and -not $SkipDns) { $part.Add((Get-UiText -Id 'ui.summary.dns')) }
    if ($part.Count -eq 0) {
        return (Get-UiText -Id 'ui.summary.standard')
    }
    return (Get-TextJoin -Item $part.ToArray() -Id 'ui.summary.join')
}

function Get-UiCountsCopyText {
    # What 'Copy the Counts' puts on the clipboard: the version of the tool and of
    # PowerShell, the number of checks for each status, and the status of each check.
    # It is made to be sent to someone else. So it takes the number and the status of
    # a result and no other field, and only a status that the tool knows: nothing that
    # was read from the tenant can reach it.
    param(
        [object[]]$Result,
        [switch]$Example
    )

    $known = @(Get-ItemList $Result | Where-Object { $script:StatusOrder -ccontains [string]$_.Status } | Sort-Object -Property { [int]$_.Number })
    $line = New-Object 'System.Collections.Generic.List[string]'
    $line.Add("$($script:ProductName) $($script:ToolVersion)")
    $line.Add("$(Get-UiShellName) $([string]$PSVersionTable.PSVersion)")
    if ($Example) { $line.Add((Get-UiText -Id 'ui.counts.example')) }
    $line.Add('')
    foreach ($status in $script:StatusOrder) {
        $count = @($known | Where-Object { [string]$_.Status -ceq $status }).Count
        if ($count -gt 0) { $line.Add((Get-UiText -Id 'ui.counts.status' -Value (Get-StatusLabel -Status $status), $count)) }
    }
    $line.Add('')
    foreach ($item in $known) {
        $line.Add((Get-UiText -Id 'ui.counts.check' -Value ([int]$item.Number), (Get-StatusLabel -Status ([string]$item.Status))))
    }
    return ($line.ToArray() -join "`r`n")
}

function Get-UiStatusStyle {
    # How one status is shown: words, a shape and a colour. The shape and the words
    # carry the meaning. The colour only repeats it, and comes from the palette.
    param([Parameter(Mandatory = $true)][string]$Status)

    # The words and the shape are the same ones the HTML report uses.
    # MainWindow.xaml holds the data of the shape as its Glyph.* resources and
    # chooses one by the status, and a test compares the two.
    $style = @{ ShapeName = (Get-StatusShapeName -Status $Status); Label = (Get-StatusLabel -Status $Status) }
    $known = $Status
    $palette = Get-UiPalette
    if (-not $palette.Contains("Brush.Status.$known")) { $known = 'NotAvailable' }
    return [pscustomobject][ordered]@{
        Status     = $Status
        Label      = [string]$style.Label
        ShapeName  = [string]$style.ShapeName
        Shape      = (Get-UiShape -Name ([string]$style.ShapeName))
        # The fill of the shape, and the darker colour of the words.
        Brush      = "Brush.Status.$known"
        Colour     = [string]$palette["Brush.Status.$known"]
        TextBrush  = "Brush.StatusText.$known"
        TextColour = [string]$palette["Brush.StatusText.$known"]
    }
}

function ConvertTo-UiResultRow {
    # Turns the results into the rows the results list shows.
    param([object[]]$Result)

    foreach ($item in @(Get-ItemList $Result)) {
        $style = Get-UiStatusStyle -Status ([string]$item.Status)
        # The words of the status are the ones the result carries, as in the report:
        # a pass on a partly automated check says that it covers only what the tool
        # can measure. A result from an older version falls back to the plain words.
        $label = Get-ResultField $item 'StatusLabel'
        $finding = Get-ResultField $item 'Finding'
        if ([string]::IsNullOrWhiteSpace($finding)) { $finding = [string]$item.Detail }
        $nextStep = ''
        if (@('Fail', 'Warning') -contains [string]$item.Status) { $nextStep = ([string]$item.NextStep).Trim() }
        $evidence = @(Get-ItemList $item.Evidence | ForEach-Object { [string]$_ } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
        $cis = ([string]$item.CisReference).Trim()
        if ($cis -match '^(?i)none\.?$') { $cis = '' }
        $licence = ([string]$item.Licence).Trim()
        if ($licence -match '^(?i)none\.?$') { $licence = '' }
        $cis = Get-ReportCisText -Reference $cis
        $automation = Get-AutomationLabel -Automation ([string]$item.Automation)
        $source = [string]$item.DataSource
        # The same extra sentence about the method as the reports give.
        $more = ''
        $definition = @((Get-ChecklistData).Checks | Where-Object { [string]$_.Id -eq [string]$item.Id }) | Select-Object -First 1
        if ($null -ne $definition -and -not [string]::IsNullOrWhiteSpace([string]$definition.Method)) { $more = [string]$definition.Method }
        $hasSource = -not [string]::IsNullOrWhiteSpace($source)
        if ($hasSource -and $more -ne '') { $method = Get-UiText -Id 'ui.result.method.more' -Value $automation, $source, $more }
        elseif ($hasSource) { $method = Get-UiText -Id 'ui.result.method' -Value $automation, $source }
        elseif ($more -ne '') { $method = Get-UiText -Id 'text.join2' -Value $automation, $more }
        else { $method = $automation }
        $listTitle = Get-UiText -Id 'text.numbered' -Value ([string]$item.Number), ([string]$item.Title)

        $row = [ordered]@{
            Id             = [string]$item.Id
            Number         = [int]$item.Number
            Group          = [string]$item.Group
            GroupHeading   = (Get-UiText -Id 'text.numbered' -Value ([string]$item.Group), ([string]$item.GroupTitle))
            Title          = [string]$item.Title
            ListTitle      = $listTitle
            SearchText     = $listTitle
            Status         = [string]$item.Status
            StatusLabel    = $label
            Shape          = $style.Shape
            ShapeName      = $style.ShapeName
            Muted          = $false
            Detail         = [string]$item.Detail
            Finding        = $finding
            NextStep       = $nextStep
            ToConfirm      = ([string]$item.ToConfirm).Trim()
            Evidence       = $evidence
            CisReference   = $cis
            Licence        = $licence
            Method         = $method
            AccessibleName = (Get-UiText -Id 'ui.result.row.name' -Value $listTitle, $label)
        }
        # The marks round a value that stays left to right, as the window knows them.
        foreach ($name in @('GroupHeading', 'Title', 'ListTitle', 'SearchText', 'StatusLabel', 'Detail', 'Finding', 'NextStep', 'ToConfirm', 'CisReference', 'Licence', 'Method')) {
            $row[$name] = ConvertTo-UiShownText -Text ([string]$row[$name])
        }
        $row['Evidence'] = @($evidence | ForEach-Object { ConvertTo-UiShownText -Text $_ })
        [pscustomobject]$row
    }
}

function Get-UiSidebarRow {
    # The rows of the sidebar of the results: the summary, then every check, then
    # the checks of each status with their number. Choosing a row shows the
    # summary, or the list of those checks. A status that no check has stays in
    # the sidebar, muted, and can be chosen: the screen then says that no check
    # has it. Title and CountLine are what the toolbar says while the row is
    # chosen. Name is the row in the pop-up button that stands in for the sidebar
    # in a narrow window.
    param([object[]]$Result)

    $all = @(Get-ItemList $Result)
    $summary = Get-UiText -Id 'ui.result.summary'
    [pscustomobject][ordered]@{
        Status         = 'Summary'
        StatusLabel    = $summary
        Count          = $all.Count
        CountText      = ''
        Muted          = $false
        Section        = ''
        Name           = $summary
        Title          = $summary
        CountLine      = (Get-UiText -Id 'ui.result.count' -Value $all.Count -Count $all.Count)
        AccessibleName = $summary
    }
    $word = Get-UiText -Id 'ui.tile.all'
    [pscustomobject][ordered]@{
        Status         = 'All'
        StatusLabel    = $word
        Count          = $all.Count
        CountText      = [string]$all.Count
        Muted          = $false
        Section        = 'Checks'
        Name           = (Get-UiText -Id 'text.withNote' -Value $word, $all.Count)
        Title          = (Get-UiText -Id 'ui.result.title.all')
        CountLine      = (Get-UiText -Id 'ui.result.count.all' -Value $all.Count -Count $all.Count)
        AccessibleName = (Get-UiText -Id 'ui.tile.all.name' -Value $all.Count)
    }
    foreach ($status in $script:StatusOrder) {
        $style = Get-UiStatusStyle -Status $status
        $count = @($all | Where-Object { [string]$_.Status -eq $status }).Count
        [pscustomobject][ordered]@{
            Status         = $status
            StatusLabel    = $style.Label
            Count          = $count
            CountText      = [string]$count
            Muted          = ($count -eq 0)
            Section        = 'Checks'
            Name           = (Get-UiText -Id 'text.withNote' -Value ([string]$style.Label), $count)
            Title          = [string]$style.Label
            CountLine      = (Get-UiText -Id 'ui.result.count' -Value $count -Count $count)
            AccessibleName = (Get-UiText -Id 'ui.tile.name' -Value ([string]$style.Label), $count -Count $count)
        }
    }
}

function Get-UiListRow {
    # The rows the list of checks shows for one row of the sidebar, in order.
    # 'All' leads with the checks to look at first, in the order of the report and
    # under a heading of their own, and then gives the rest by part of the
    # checklist. A status gives its checks by part of the checklist.
    # Each row is a copy of a row of ConvertTo-UiResultRow with what the window
    # adds. Section is the heading the row stands under. Line is its second line
    # in the list and Context the line above its title in the detail. First says
    # whether it is one to look at first. Last says whether it ends its section,
    # so that no hairline is drawn under it.
    param(
        [object[]]$Row,
        [object[]]$Result,
        [AllowEmptyString()][string]$Status = 'All'
    )

    $rows = @(Get-ItemList $Row)
    $results = @(Get-ItemList $Result)
    $part = @{}
    foreach ($item in $results) {
        $part[[string]$item.Id] = ConvertTo-UiShownText -Text ([string]$item.GroupTitle)
    }
    $firstId = @(Get-AttentionList -Result $results | Select-Object -First $script:FirstLookCount | ForEach-Object { [string]$_.Id })
    $everything = ([string]::IsNullOrWhiteSpace($Status) -or $Status -eq 'All')

    $ordered = New-Object 'System.Collections.Generic.List[object]'
    if ($everything) {
        $heading = Get-UiText -Id 'ui.result.first'
        foreach ($id in $firstId) {
            foreach ($one in @($rows | Where-Object { [string]$_.Id -eq $id })) {
                $ordered.Add(@{ Row = $one; Section = $heading })
            }
        }
    }
    foreach ($one in @(Get-UiFilteredRow -Row $rows -Status $Status)) {
        if ($everything -and $firstId -contains [string]$one.Id) { continue }
        $ordered.Add(@{ Row = $one; Section = [string]$part[[string]$one.Id] })
    }

    for ($index = 0; $index -lt $ordered.Count; $index++) {
        $one = $ordered[$index].Row
        $section = [string]$ordered[$index].Section
        $last = ($index -eq ($ordered.Count - 1))
        if (-not $last) { $last = ([string]$ordered[$index + 1].Section -ne $section) }
        $copy = [ordered]@{}
        foreach ($property in @($one.PSObject.Properties)) { $copy[$property.Name] = $property.Value }
        $copy['Section'] = $section
        $copy['Line'] = Get-UiText -Id 'ui.result.checkLine' -Value ([string]$one.Number), ([string]$one.StatusLabel)
        $copy['Context'] = Get-UiText -Id 'ui.result.checkLine' -Value ([string]$one.Number), ([string]$part[[string]$one.Id])
        $copy['First'] = ($firstId -contains [string]$one.Id)
        $copy['Last'] = $last
        [pscustomobject]$copy
    }
}

function Get-UiSummarySentence {
    # The results in one sentence, worst first. The reports use the same sentence.
    param([object[]]$Result)

    return (Get-SummarySentence -Result $Result)
}
function Get-UiFilteredRow {
    # The rows with the chosen status. 'All', or nothing, gives every row.
    param(
        [object[]]$Row,
        [AllowEmptyString()][string]$Status = 'All'
    )

    foreach ($item in @(Get-ItemList $Row)) {
        if ([string]::IsNullOrWhiteSpace($Status) -or $Status -eq 'All' -or [string]$item.Status -eq $Status) {
            $item
        }
    }
}

function Get-UiEvidenceView {
    # The evidence lines the detail pane shows. A long list is cut to the first
    # lines, and the last line says so. The reports and the Copy button give every line.
    param([string[]]$Evidence, [int]$Max = 40)

    $all = @(Get-ItemList $Evidence)
    if ($all.Count -le $Max) {
        return $all
    }
    $left = $all.Count - $Max
    $note = Get-UiText -Id 'ui.evidence.more' -Value $left -Count $left
    return @($all | Select-Object -First $Max) + $note
}

function Get-UiDetailCopyText {
    # The detail of one check as plain text, for the 'Copy' button. The evidence is
    # copied in full, also when the screen shows only the first lines of a long list.
    param([Parameter(Mandatory = $true)]$Row)

    $line = New-Object 'System.Collections.Generic.List[string]'
    $line.Add([string]$Row.ListTitle)
    $line.Add((Get-UiText -Id 'ui.copy.status' -Value ([string]$Row.StatusLabel)))
    $line.Add('')
    $finding = [string]$Row.Finding
    if ([string]::IsNullOrWhiteSpace($finding)) { $finding = [string]$Row.Detail }
    $line.Add($finding)
    if (-not [string]::IsNullOrWhiteSpace([string]$Row.NextStep)) {
        $line.Add('')
        $line.Add((Get-UiText -Id 'ui.copy.next' -Value ([string]$Row.NextStep)))
    }
    if (-not [string]::IsNullOrWhiteSpace([string]$Row.ToConfirm)) {
        $line.Add('')
        $line.Add((Get-UiText -Id 'ui.copy.confirm' -Value ([string]$Row.ToConfirm)))
    }
    $evidence = @(Get-ItemList $Row.Evidence)
    if ($evidence.Count -gt 0) {
        $line.Add('')
        $line.Add((Get-UiText -Id 'ui.copy.evidence'))
        foreach ($item in $evidence) { $line.Add("- $item") }
    }
    return ($line.ToArray() -join "`r`n")
}

function Get-UiResultDocument {
    # Loads results.json from the output folder the tool has just written.
    param([Parameter(Mandatory = $true)][string]$OutputPath)

    $file = Join-Path -Path $OutputPath -ChildPath 'results.json'
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) {
        throw (Get-ToolFailure -Code ResultsNotFound -Message (Get-UiText -Id 'failure.resultsNotFound' -Value (ConvertTo-LtrValue -Text $file)))
    }
    $document = ConvertFrom-Json -InputObject (Get-Content -LiteralPath $file -Raw -Encoding UTF8)
    if ($null -eq $document -or @(Get-ItemList $document.results).Count -eq 0) {
        throw (Get-ToolFailure -Code ResultsEmpty -Message (Get-UiText -Id 'failure.resultsEmpty' -Value (ConvertTo-LtrValue -Text $file)))
    }
    return $document
}

function Get-UiResultTenant {
    # Which tenant the results are for and when it was read, as the three lines
    # at the top of the sidebar: the name, the domain and the day.
    param($Document)

    $name = ''
    $domain = ''
    $when = Get-UiText -Id 'ui.heading.when.noDate'
    if ($null -ne $Document) {
        if ($null -ne $Document.tenant) {
            $name = ([string]$Document.tenant.displayName).Trim()
            $domain = ([string]$Document.tenant.defaultDomain).Trim()
        }
        $date = ConvertTo-UtcDate $Document.collectedAt
        if ($null -ne $date) {
            $when = Get-UiText -Id 'ui.heading.when' -Value (Get-ReportDateText $date)
        }
    }
    if ($name -eq '') { $name = Get-UiText -Id 'ui.heading.noName' }
    return [pscustomobject][ordered]@{
        # The name of the organisation was typed by a person, and the domain runs
        # left to right in every language.
        Name   = (Get-UiText -Id 'text.value' -Value (ConvertTo-NameValue -Text $name))
        Domain = $(if ($domain -eq '') { '' } else { Get-UiText -Id 'text.value' -Value (ConvertTo-LtrValue -Text $domain) })
        When   = $when
    }
}

function Get-UiResultHeading {
    # One line that says which tenant the results are for, and when it was read.
    # It is shown above the list in a narrow window, where the sidebar gives way.
    param($Document)

    $name = ''
    $domain = ''
    $when = ''
    $date = $null
    if ($null -ne $Document) {
        if ($null -ne $Document.tenant) {
            $name = ([string]$Document.tenant.displayName).Trim()
            $domain = ([string]$Document.tenant.defaultDomain).Trim()
        }
        $date = ConvertTo-UtcDate $Document.collectedAt
        if ($null -ne $date) {
            $when = Get-ReportDateText $date
        }
    }
    if ($name -eq '') { $name = Get-UiText -Id 'ui.heading.noName' }
    $domainValue = ConvertTo-LtrValue -Text $domain
    # The name of the organisation was typed by a person. It is kept apart from
    # the words round it where the direction of the text could move its brackets.
    $nameValue = ConvertTo-NameValue -Text $name
    if ($domain -ne '' -and $null -ne $date) { return (Get-UiText -Id 'ui.heading.full' -Value $nameValue, $domainValue, $when) }
    if ($domain -ne '') { return (Get-UiText -Id 'ui.heading.full.noDate' -Value $nameValue, $domainValue) }
    if ($null -ne $date) { return (Get-UiText -Id 'ui.heading.noDomain' -Value $nameValue, $when) }
    return (Get-UiText -Id 'ui.heading.noDomain.noDate' -Value $nameValue)
}

function Get-UiSignedOutText {
    # Says which sessions the app has ended. Nothing, when it ended none.
    param([string[]]$Service)

    $names = @(@($Service) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    if ($names.Count -eq 0) {
        return ''
    }
    return (Get-UiText -Id 'ui.result.signedOut' -Value (Get-TextList -Item $names))
}

function Get-UiStepRow {
    # The steps of a run as the rows of the list on the running screen.
    # Each row has a solid shape of the window's own, in the manner of the shapes
    # of a status: a disc with a tick for a finished step, a disc with an open ring
    # for the step in progress, which turns when Windows allows animation, a ring
    # for a step to come, a triangle for a step that could not read everything and
    # a disc with a dash for a step that was passed over. Both of the last say so
    # in words as well.
    param(
        [object[]]$Plan,
        [int]$CurrentIndex = -1,
        [hashtable]$Note = @{},
        [int[]]$NotRun = @(),
        [switch]$Finished,
        [switch]$Animate
    )

    $steps = @(Get-ItemList $Plan)
    for ($index = 0; $index -lt $steps.Count; $index++) {
        $text = Get-UiStepText -Step $steps[$index]
        $noteText = ''
        if ($Note.ContainsKey($index)) { $noteText = [string]$Note[$index] }
        $state = 'Pending'
        if ($NotRun -contains $index) { $state = 'NotRun' }
        elseif ($index -lt $CurrentIndex -or $Finished) { $state = 'Done' }
        elseif ($index -eq $CurrentIndex) { $state = 'Current' }
        if ($state -eq 'Done' -and $noteText -ne '') { $state = 'Problem' }
        if ($state -eq 'NotRun' -and $noteText -eq '') { $noteText = Get-UiText -Id 'ui.step.notRead' }

        switch ($state) {
            'Done' { $shape = 'step.done' }
            'Current' { $shape = 'step.current' }
            'Problem' { $shape = 'step.problem' }
            'NotRun' { $shape = 'step.notRun' }
            default { $shape = 'step.pending' }
        }
        $said = Get-UiText -Id "ui.step.state.$state"
        $name = Get-UiText -Id 'ui.step.name' -Value ($index + 1), $steps.Count, $text, $said
        if ($noteText -ne '') { $name = Get-UiText -Id 'ui.step.name.note' -Value ($index + 1), $steps.Count, $text, $said, $noteText }
        [pscustomobject][ordered]@{
            Index          = $index
            Text           = $text
            State          = $state
            Shape          = (Get-UiShape -Name $shape)
            Note           = $noteText
            Animate        = ($state -eq 'Current' -and [bool]$Animate)
            AccessibleName = $name.Trim()
        }
    }
}

function Get-UiRunFit {
    # How the running screen is arranged for the room it has. 'Fit': the screen
    # does not scroll, and the list of steps takes the room that is left and
    # scrolls by itself. 'Page': too little room is left for the list, so the list
    # is shown in full and the screen scrolls instead. Never both, so that no
    # list scrolls inside a page that scrolls.
    # -Viewport is the height the screen has. -Fixed is the height of everything
    # on it apart from the list. -Least is the least height a list that scrolls
    # must have: room for about four steps.
    param(
        [Parameter(Mandatory = $true)][double]$Viewport,
        [Parameter(Mandatory = $true)][double]$Fixed,
        [double]$Least = 132
    )

    if (($Viewport - $Fixed) -ge $Least) {
        return 'Fit'
    }
    return 'Page'
}

function Test-UiSignInExpected {
    # True while the card about the sign-in window should be shown: from the start of
    # a read until the first step that reads data has finished, and again whenever a
    # sign-in step is in progress.
    param(
        [object[]]$Plan,
        [int]$CurrentIndex = -1
    )

    $steps = @(Get-ItemList $Plan)
    if (@($steps | Where-Object { $_.SignIn }).Count -eq 0) {
        return $false
    }
    if ($CurrentIndex -lt 0) {
        return $true
    }
    if ($CurrentIndex -ge $steps.Count) {
        return $false
    }
    if ($steps[$CurrentIndex].SignIn) {
        return $true
    }
    # Still on the first step that reads data: the sign-in may only just have ended.
    $dataBefore = 0
    for ($index = 0; $index -lt $CurrentIndex; $index++) {
        if (-not $steps[$index].SignIn) { $dataBefore++ }
    }
    return ($dataBefore -eq 0)
}

function Test-UiSignInFinished {
    # True when at least one sign-in of the read lies behind the step in progress.
    # From then on, stopping the read throws a sign-in away, so the app asks first.
    param(
        [object[]]$Plan,
        [int]$CurrentIndex = -1
    )

    $steps = @(Get-ItemList $Plan)
    for ($index = 0; $index -lt $CurrentIndex -and $index -lt $steps.Count; $index++) {
        if ($steps[$index].SignIn) { return $true }
    }
    return $false
}

function Get-UiKeyAction {
    # What a key does in the window, by a fixed name. '' leaves the key to the
    # control that has the focus. Escape closes what is open on top first: the
    # About sheet, then a message. Closing a question that way means "keep
    # reading". Only when nothing is open does Escape ask to cancel a read.
    param(
        [string]$Key,
        [bool]$AboutOpen,
        [bool]$MessageOpen,
        [string]$Screen,
        [bool]$Running
    )

    if ($Key -eq 'F1') {
        if ($AboutOpen) { return '' }
        return 'OpenAbout'
    }
    if ($Key -ne 'Escape') {
        return ''
    }
    if ($AboutOpen) { return 'CloseAbout' }
    if ($MessageOpen) { return 'CloseMessage' }
    if ($Screen -eq 'Run' -and $Running) { return 'RequestCancel' }
    return ''
}

function Get-UiMessageButton {
    # The buttons of the sheet that shows a message, from its leading end to its
    # trailing end. The last one is the default: it stands at the trailing edge,
    # it is the filled one and Enter presses it. The safe choice stands before it.
    # A plain message has one button, 'OK', which closes it.
    # A message that offers a way forward has that as its default, with 'Cancel'
    # before it, which closes the sheet and does nothing else.
    # A question about stopping a read is the other way round: stopping throws
    # the sign-in away, so the safe answer, to keep reading, is the default, and
    # the answer that stops stands before it. It has no 'Cancel': Escape gives the
    # safe answer.
    # Name is 'Close' for the button that only closes the sheet, and the name of
    # the action for the others.
    param([string[]]$Action = @())

    $names = @($Action | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    $button = @()
    if ($names -ccontains 'KeepReading') {
        $button = @($names | Where-Object { $_ -cne 'KeepReading' }) + @('KeepReading')
        $labels = @($button | ForEach-Object { Get-UiMessageAction -Name $_ })
    }
    elseif ($names.Count -gt 0) {
        # The first action is the way forward. Any other stands before it.
        $rest = @($names | Select-Object -Skip 1)
        $button = @('Close') + $rest + @($names[0])
        $labels = @(Get-UiText -Id 'ui.message.cancel') + @($rest | ForEach-Object { Get-UiMessageAction -Name $_ }) + @(Get-UiMessageAction -Name $names[0])
    }
    else {
        $button = @('Close')
        $labels = @(Get-UiText -Id 'ui.message.ok')
    }
    for ($index = 0; $index -lt $button.Count; $index++) {
        [pscustomobject][ordered]@{
            Name    = [string]$button[$index]
            Label   = [string]$labels[$index]
            Default = ($index -eq ($button.Count - 1))
        }
    }
}

function Get-UiQuestion {
    # A question the app asks during a read, with its two answers. The first
    # answer stops the read, the second keeps reading. See Get-UiMessageButton
    # for which of the two is the default.
    param([Parameter(Mandatory = $true)][ValidateSet('CancelRead', 'CloseDuringRead')][string]$Kind)

    if ($Kind -eq 'CancelRead') {
        return (Get-UiNote -Kind CancelRead -Level Warning -Title (Get-Message -Id 'ui.question.cancel.title') -Advice (Get-Message -Id 'ui.question.cancel.advice') -Action @('StopRead', 'KeepReading'))
    }
    return (Get-UiNote -Kind CloseDuringRead -Level Warning -Title (Get-Message -Id 'ui.question.close.title') -Advice (Get-Message -Id 'ui.question.close.advice') -Action @('StopAndClose', 'KeepReading'))
}

function Get-UiSignInCardText {
    # The first line of the card about the sign-in window. It says how many
    # sign-ins the read will ask for, so that the second one is not a surprise.
    param([object[]]$Plan)

    $count = @(Get-ItemList $Plan | Where-Object { $_.SignIn }).Count
    if ($count -ge 2) {
        return (Get-UiText -Id 'ui.run.signIn.two')
    }
    return (Get-UiText -Id 'ui.run.signIn.one')
}

function Get-UiRunNotice {
    # The lasting notice on the running screen, for a code that the read sends.
    # The words are fixed. Nothing here comes from a tenant. The tool cannot know
    # why a sign-in did not finish, so the notice never says that the person
    # cancelled it, and it promises nothing about the older sign-in window.
    param([string]$Code)

    # Two sentences are always in view: what will be missing, and the choice the
    # person has. The rest is behind 'More about this', so that the list of steps
    # keeps its room.
    $text = Get-UiText -Id 'ui.notice.text'
    if (@('SignInCancelled', 'ExchangeOtherTenant', 'ExchangeTenantUnknown') -contains $Code) {
        $title = Get-UiText -Id "ui.notice.$Code.title"
        $more = Get-UiText -Id "ui.notice.$Code.more"
    }
    else {
        $title = Get-UiText -Id 'ui.notice.other.title'
        $more = ''
    }
    return [pscustomobject][ordered]@{
        Code  = [string]$Code
        Title = $title
        Text  = $text
        More  = $more
    }
}

function Get-UiResultNotice {
    # A message for the results screen when the sign-in to Exchange Online did not
    # finish. It carries the same next steps as the report. Nothing, otherwise.
    param([object[]]$Result)

    $affected = @(Get-ItemList $Result | Where-Object { [string]$_.ReasonCode -eq 'SignInCancelled' })
    if ($affected.Count -eq 0) {
        return $null
    }
    $problem = Get-SectionProblem -Section ([pscustomobject]@{ reason = ''; code = 'SignInCancelled' })
    return (Get-UiNote -Kind ResultNotice -Level Warning -Title (Get-Message -Id 'ui.result.mailMissing.title') -Advice ([string]$problem.Full))
}

function Get-UiErrorText {
    # Collects the messages of an error and of the errors inside it, without a stack trace.
    param($ErrorObject)

    $messages = New-Object 'System.Collections.Generic.List[string]'
    $exception = $null
    if ($null -ne $ErrorObject) {
        if ($ErrorObject -is [System.Management.Automation.ErrorRecord]) {
            $exception = $ErrorObject.Exception
            if ($null -ne $ErrorObject.ErrorDetails -and -not [string]::IsNullOrWhiteSpace([string]$ErrorObject.ErrorDetails.Message)) {
                $messages.Add([string]$ErrorObject.ErrorDetails.Message)
            }
        }
        elseif ($ErrorObject -is [System.Exception]) {
            $exception = $ErrorObject
        }
        else {
            $messages.Add([string]$ErrorObject)
        }
    }
    $depth = 0
    while ($null -ne $exception -and $depth -lt 8) {
        $text = [string]$exception.Message
        # A wrapper such as 'Exception calling "EndInvoke"' only repeats the message inside it.
        $isWrapper = ($null -ne $exception.InnerException -and $text -match '^Exception calling "')
        if (-not $isWrapper -and -not [string]::IsNullOrWhiteSpace($text) -and -not $messages.Contains($text)) {
            $messages.Add($text)
        }
        $exception = $exception.InnerException
        $depth++
    }
    return ($messages.ToArray() -join ' | ')
}

function ConvertTo-UiErrorMessage {
    # Turns a failure into plain words: what happened and what to do next.
    # The technical message is kept for the Details box, cleaned of anything token-like.
    # Action names the buttons the message offers.
    param(
        [AllowEmptyString()][string]$Message,
        [ValidateSet('Read', 'View', 'Snapshot', 'Open', 'Other')][string]$Context = 'Other',
        # The code of a failure the tool threw itself. See Get-ToolFailure.
        [AllowEmptyString()][string]$Code = '',
        # The .NET names of the failure and of the failures inside it.
        [string[]]$TypeName = @()
    )

    $detail = ConvertTo-SafeMessage -Text $Message -MaxLength 2000
    $action = @()
    # The name of the pair of entries of the table that holds the words.
    $words = 'unknown'
    $values = @()

    # First by code and by the name of the failure. Both are the same in every
    # language. The words of a message are matched only after that, and only for
    # what Microsoft's modules and services say, which carries no code of ours.
    $kind = 'Unknown'
    $ioNames = @('UnauthorizedAccessException', 'DirectoryNotFoundException', 'PathTooLongException', 'DriveNotFoundException', 'IOException', 'NotSupportedException')
    switch -Regex ($Code) {
        '^Snapshot(NotFound|NotJson|NotSnapshot|Schema)$|^Results(NotFound|Empty)$' { $kind = 'SnapshotNotValid' }
        '^SnapshotIsResults$' { $kind = 'SnapshotIsResults' }
        '^FileExists$' { $kind = 'FolderHoldsReport' }
        '^NotFullPath$' { $kind = 'OutputFolder' }
        '^Module(Missing|Version)$' { $kind = 'MissingModule' }
        '^OtherTenant$' { $kind = 'OtherTenant' }
        '^(FolderNotFound|ReportNotFound)$' { $kind = 'OpenFailed' }
        '^String(sNotFound|sNotValid|Missing)$' { $kind = 'AppFiles' }
    }
    if ($kind -eq 'Unknown' -and $Code -eq '') {
        if (@($TypeName | Where-Object { $ioNames -contains $_ }).Count -gt 0) { $kind = 'OutputFolder' }
        elseif (@($TypeName) -contains 'CommandNotFoundException') { $kind = 'MissingModule' }
        elseif ($Message -match '(?i)Access to the path|UnauthorizedAccessException|could not find a part of the path|PathTooLong|path is too long|not enough space|disk is full|illegal characters in path|cannot find drive|drive .* does not exist|network path was not found|read-only') { $kind = 'OutputFolder' }
        elseif ($Message -match '(?i)Connect-MgGraph.* is not recognized|Connect-ExchangeOnline.* is not recognized|could not load file or assembly|module .* could not be loaded|was not loaded because no valid module') { $kind = 'MissingModule' }
    }

    if ($kind -eq 'SnapshotNotValid') {
        $action = @('ChooseFile')
        $words = 'snapshotNotValid'
    }
    elseif ($kind -eq 'SnapshotIsResults') {
        $kind = 'SnapshotNotValid'
        $action = @('ChooseFile')
        $words = 'snapshotIsResults'
    }
    elseif ($kind -eq 'FolderHoldsReport') {
        $kind = 'OutputFolder'
        $action = @('ChangeFolder')
        $words = 'folderHoldsReport'
    }
    elseif ($kind -eq 'OutputFolder') {
        $action = @('ChangeFolder')
        $words = 'outputFolder'
    }
    elseif ($kind -eq 'MissingModule') {
        $action = @('CheckAgain')
        $words = 'missingModule'
    }
    elseif ($kind -eq 'OtherTenant') {
        $words = 'otherTenant'
    }
    elseif ($kind -eq 'AppFiles') {
        $words = 'appFiles'
    }
    elseif ($kind -eq 'OpenFailed') {
        $words = 'openFailed'
    }
    elseif ($Message -match '(?i)AADSTS65001|AADSTS65004|AADSTS90094|AADSTS50105|AADSTS500113|admin approval|admin consent|need[s]? consent|has not consented|Authorization_RequestDenied|Insufficient privileges|Forbidden|AccessDenied|Access is denied|not authorized|isn''t authorized|\b403\b') {
        $kind = 'MissingPermission'
        $words = 'missingPermission'
        # The four scopes are named, so that the administrator knows what to approve.
        $scopes = @(Get-M365ChecklistPermission | ForEach-Object { ConvertTo-LtrValue -Text ([string]$_.Scope) })
        $values = @(, (ConvertTo-ListValue -Item $scopes -Join comma))
    }
    elseif ($Message -match '(?i)authentication_canceled|user cancel{1,2}ed|cancel{1,2}ed by the user|was cancel{1,2}ed|operation was cancel{1,2}ed|task was cancel{1,2}ed|AADSTS50126|InteractiveBrowserCredential authentication failed|authentication failed|window was closed|timed out waiting|pipeline has been stopped') {
        $kind = 'SignInCancelled'
        $words = 'signInCancelled'
    }
    elseif ($Message -match '(?i)No such host|could not be resolved|unable to connect|connection (attempt )?failed|actively refused|network is unreachable|proxy|SSL connection|name resolution') {
        $kind = 'Network'
        $words = 'network'
    }
    elseif ($Context -eq 'Open') {
        $kind = 'OpenFailed'
        $words = 'openFailed'
    }

    return (Get-UiNote -Kind $kind -Level Error -Title (Get-Message -Id "ui.error.$words.title") -Advice (Get-Message -Id "ui.error.$words.advice" -Value $values) -Detail $detail -Action $action)
}

function Get-UiMessageAction {
    # The words on a button that a message offers.
    param([Parameter(Mandatory = $true)][string]$Name)

    if (@('ChooseFile', 'ChangeFolder', 'CheckAgain', 'SkipMail', 'StopAndClose', 'StopRead', 'KeepReading') -cnotcontains $Name) {
        throw "Unknown action '$Name'."
    }
    return (Get-UiText -Id "ui.action.$Name")
}

function Get-UiElapsedText {
    # Time so far, in words.
    param([timespan]$Elapsed)

    $minutes = [int][System.Math]::Floor($Elapsed.TotalMinutes)
    $seconds = $Elapsed.Seconds
    if ($minutes -le 0) {
        return (Get-UiText -Id 'ui.elapsed.seconds' -Value $seconds)
    }
    return (Get-UiText -Id 'ui.elapsed.minutes' -Value $minutes, $seconds)
}

function Get-UiNote {
    # A message for the person: what happened and what to do next. The title and
    # the advice are given as messages of the table. The note holds their words in
    # the language in use, and the messages themselves under Words, so that the
    # window can put an open message into another language. Several messages as
    # the advice are several sentences. Action names the buttons the note offers.
    param(
        [string]$Kind = '',
        [string]$Level = 'Error',
        $Title,
        $Advice,
        [AllowEmptyString()][string]$Detail = '',
        [string[]]$Action = @()
    )

    $note = [ordered]@{}
    if ($Kind -ne '') { $note['Kind'] = $Kind }
    $note['Level'] = $Level
    $note['Title'] = ConvertTo-UiShownText -Text (ConvertTo-MessageText -Message $Title)
    $note['Advice'] = ConvertTo-UiShownText -Text (ConvertTo-MessageText -Message $Advice)
    $note['Detail'] = $Detail
    $note['Action'] = @($Action)
    $note['Words'] = [pscustomobject]@{ Title = $Title; Advice = $Advice }
    return [pscustomobject]$note
}

function Get-UiStepText {
    # The words of one step of a run: from the table, by the key of the step.
    # A step that has no key the table knows keeps the words it came with.
    param($Step, [string]$Language = $script:Language)

    $key = ''
    if ($null -ne $Step.PSObject.Properties['Key']) { $key = [string]$Step.Key }
    if ($key -ne '' -and @($script:StepList | Where-Object { [string]$_.Key -ceq $key }).Count -eq 1) {
        return (Get-UiText -Id "step.$key" -Language $Language)
    }
    return [string]$Step.Text
}

function Get-UiModuleStatusText {
    # What the set-up card says about one of the two modules, in the language in use.
    param([Parameter(Mandatory = $true)]$Row)

    $key = [string]$Row.Key
    if (@('Graph', 'Exchange') -cnotcontains $key) {
        return ''
    }
    $version = ConvertTo-LtrValue -Text ([string]$Row.Version)
    if ($Row.Conflict) {
        return (Get-UiText -Id 'ui.module.conflict' -Value $version, (ConvertTo-LtrValue -Text ([string]$Row.Other)), (ConvertTo-LtrValue -Text ([string]$script:TestedModule[$key])))
    }
    if ($Row.Ready) {
        return (Get-UiText -Id "ui.module.found.$key" -Value $version)
    }
    if ($Row.Found) {
        return (Get-UiText -Id "ui.module.old.$key" -Value $version, (ConvertTo-LtrValue -Text ([string]$Row.MinimumVersion)))
    }
    return (Get-UiText -Id "ui.module.missing.$key")
}

function ConvertTo-UiShownText {
    # Text on its way into the window. In a language that runs right to left the
    # tool puts the marks U+2066 and U+2069 round a value that must stay left to
    # right. The part of Windows that draws the window does not know those two
    # marks, and would let the full stop of a path move to its other end. It does
    # know the older pair, U+202A and U+202C, so each mark is changed for its
    # older one here. Text with no mark is given back as it is.
    param([AllowNull()][AllowEmptyString()][string]$Text)

    if ([string]::IsNullOrEmpty($Text)) {
        return ''
    }
    # A name from the tenant stands between U+2068 and U+2069 and takes the
    # direction of its own first letter. The window does not know that pair
    # either, so the first letter is looked at here, and the name is put between
    # U+202B and U+202C when that letter runs right to left, and between U+202A
    # and U+202C otherwise.
    # The older marks do not keep a value apart from what stands beside it as
    # the newer ones do: two values with only a bracket between them would join,
    # and the closing bracket would move. So a value that runs against the
    # window gets a mark of the window's own direction on each side of it,
    # U+200F in a window that runs right to left and U+200E otherwise.
    # When a line breaks inside such a value, the window lets a bracket at the
    # end of the value fall out of it and turn round. So in a window that runs
    # right to left a left-to-right mark, U+200E, also stands just inside each
    # end of the value, and holds a bracket there in place.
    $rightToLeft = ([string](Get-LanguageInfo).Direction -eq 'rtl')
    $side = ''
    $hold = ''
    if ($rightToLeft) { $side = [string][char]0x200F; $hold = [string][char]0x200E }
    $shown = [regex]::Replace($Text, '\u2068([^\u2066\u2068\u2069]*)\u2069', {
            param($found)
            $name = [string]$found.Groups[1].Value
            $first = ''
            if ($name -match '\p{L}') { $first = [string]$Matches[0] }
            if ($first -match $script:RightToLeftLetter) {
                if ($rightToLeft) { return ([string][char]0x202B + $name + [string][char]0x202C) }
                return ([string][char]0x200E + [string][char]0x202B + $name + [string][char]0x202C + [string][char]0x200E)
            }
            return ($side + [string][char]0x202A + $hold + $name + $hold + [string][char]0x202C + $side)
        })
    $shown = $shown.Replace([string][char]0x2066, $side + [string][char]0x202A + $hold).Replace([string][char]0x2068, '')
    return $shown.Replace([string][char]0x2069, $hold + [string][char]0x202C + $side)
}

function Get-UiText {
    # A text of the table for the window. It takes what Get-Text takes.
    param(
        [Parameter(Mandatory = $true)][string]$Id,
        [object[]]$Value = @(),
        [AllowNull()][object]$Count = $null,
        [string]$Language = $script:Language
    )

    return (ConvertTo-UiShownText -Text (Get-Text -Id $Id -Value $Value -Count $Count -Language $Language))
}
