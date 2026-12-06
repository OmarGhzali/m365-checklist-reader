# Logic for the app window that needs no window. Everything here can be tested
# without WPF: colours, paths, prerequisites, options, steps, view rows and messages.

function Get-UiPalette {
    # The colours of the light theme, by brush name. They are kept in Palette.ps1,
    # which the HTML report uses too. MainWindow.xaml holds the same values in its
    # palette block, and a test compares the two.
    param()

    return (Get-ColourPalette)
}

function Get-UiHighContrastMap {
    # In high-contrast mode Windows chooses every colour. This says which colour of
    # Windows stands in for each brush. There are no tints: text and backgrounds use
    # the window colours only, borders use the text colour, and a status is told by
    # its shape and its words. The core point of the mark uses the highlight colour,
    # so that it stays in view on the icon.
    param()

    $map = [ordered]@{}
    foreach ($name in (Get-UiPalette).Keys) {
        if ($name -match '^Brush\.(Paper|Raised|Hover|Pressed|Selected|DisabledFill)$' -or $name -like 'Brush.Tint.*') {
            $map[$name] = 'Window'
        }
        elseif ($name -match '^Brush\.(Primary|PrimaryDeep|MarkCore)$') {
            $map[$name] = 'Highlight'
        }
        elseif ($name -eq 'Brush.OnPrimary') {
            $map[$name] = 'HighlightText'
        }
        elseif ($name -eq 'Brush.Accent') {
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
    # have: 4.5 to 1 for text, 3 to 1 for the focus ring and for the borders that show
    # where a control is. A test fails when a pair falls short.
    param()

    $pair = New-Object 'System.Collections.Generic.List[object]'
    foreach ($surface in @('Brush.Paper', 'Brush.Raised', 'Brush.Selected', 'Brush.Pressed')) {
        $pair.Add(@('Brush.Ink', $surface, 4.5, 'Text'))
        $pair.Add(@('Brush.InkMuted', $surface, 4.5, 'Secondary text'))
        $pair.Add(@('Brush.Accent', $surface, 4.5, 'Quiet button text'))
    }
    $pair.Add(@('Brush.OnPrimary', 'Brush.Primary', 4.5, 'Primary button text'))
    $pair.Add(@('Brush.OnPrimary', 'Brush.PrimaryDeep', 4.5, 'Primary button text, under the pointer'))
    # A pressed primary button is darkened with ink, so its fill lies between these two.
    $pair.Add(@('Brush.OnPrimary', 'Brush.Ink', 4.5, 'Primary button text, pressed'))
    $pair.Add(@('Brush.DisabledText', 'Brush.DisabledFill', 4.5, 'Disabled button text'))
    $pair.Add(@('Brush.DisabledText', 'Brush.Paper', 4.5, 'Tile with no checks'))
    foreach ($status in @('Pass', 'Warning', 'Fail', 'Manual', 'NotAvailable', 'Error')) {
        $pair.Add(@("Brush.Status.$status", 'Brush.Raised', 4.5, 'Status words and shape'))
        $pair.Add(@("Brush.Status.$status", 'Brush.Paper', 4.5, 'Status words and shape, row under the pointer'))
        $pair.Add(@("Brush.Status.$status", 'Brush.Selected', 4.5, 'Status words and shape, selected row or tile'))
        $pair.Add(@("Brush.Status.$status", "Brush.Tint.$status", 4.5, 'Status tag'))
    }
    foreach ($surface in @('Brush.Paper', 'Brush.Raised', 'Brush.Selected')) {
        $pair.Add(@('Brush.Focus', $surface, 3.0, 'Focus ring'))
    }
    foreach ($surface in @('Brush.Paper', 'Brush.Raised', 'Brush.Selected')) {
        $pair.Add(@('Brush.ControlBorder', $surface, 3.0, 'Border of a button, a box, a tag or the chosen segment of the filter'))
        $pair.Add(@('Brush.Primary', $surface, 3.0, 'Primary button, progress bar, selected-row bar and the bar of the chosen segment'))
    }
    $pair.Add(@('Brush.Paper', 'Brush.Ink', 3.0, 'The letter of the mark on the icon'))
    $pair.Add(@('Brush.MarkCore', 'Brush.Ink', 3.0, 'The core point of the mark on the icon'))
    foreach ($status in @('Manual', 'Warning')) {
        $pair.Add(@('Brush.Ink', "Brush.Tint.$status", 4.5, 'Text of a notice'))
        $pair.Add(@('Brush.InkMuted', "Brush.Tint.$status", 4.5, 'Secondary text of a notice'))
    }

    $palette = Get-UiPalette
    foreach ($item in $pair) {
        [pscustomobject][ordered]@{
            Foreground = [string]$item[0]
            Background = [string]$item[1]
            Minimum    = [double]$item[2]
            Use        = [string]$item[3]
            Ratio      = (Get-UiContrastRatio -Foreground $palette[[string]$item[0]] -Background $palette[[string]$item[1]])
        }
    }
}
function Get-UiShape {
    # The shapes the window draws, as path data in a box of 16 by 16.
    param([Parameter(Mandatory = $true)][string]$Name)

    return (Get-ShapePath -Name $Name)
}

function Get-UiLayout {
    # How the screens are arranged for a window of the given size.
    # Narrow: the two action cards, and the list and the detail, go one above the other.
    # Short: the start screen is tightened, so that both actions stay in view.
    param(
        [Parameter(Mandatory = $true)][double]$Width,
        [Parameter(Mandatory = $true)][double]$Height
    )

    $short = ($Height -lt 560)
    $start = 'Wide'
    # In a short window the cards stay side by side. One above the other would push
    # the second action out of view.
    if ($Width -lt 720 -and -not $short) { $start = 'Narrow' }
    $result = 'Wide'
    if ($Width -lt 760) { $result = 'Narrow' }
    return [pscustomobject][ordered]@{
        Start  = $start
        Short  = $short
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

    $owner = 'Nexa Core Security'
    $row = [ordered]@{
        'Version'   = $Version
        'Made by'   = $owner
        'Copyright' = "(c) 2026 $owner"
        'Licence'   = 'MIT licence. The full text is in the LICENSE file.'
        'Website'   = 'www.nexa-coresolutions.com'
    }
    return [pscustomobject][ordered]@{
        Title = 'Microsoft 365 Checklist Reader'
        Owner = "Made and owned by $owner."
        Row   = @(foreach ($label in $row.Keys) {
                [pscustomobject][ordered]@{
                    Label          = [string]$label
                    Value          = [string]$row[$label]
                    AccessibleName = "$($label): $($row[$label])"
                }
            })
        Note  = 'This app only reads. It makes no update check and sends no usage data. It is not made, endorsed or supported by Microsoft.'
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
    return 'Saved snapshots (snapshot*.json)|snapshot*.json|All JSON files (*.json)|*.json'
}

function Get-UiSavedText {
    # The line at the foot of the results screen that says where the results are.
    param(
        [AllowEmptyString()][string]$OutputPath,
        [AllowEmptyString()][string]$SnapshotPath
    )

    if (-not [string]::IsNullOrWhiteSpace($OutputPath)) {
        return "Saved to $OutputPath"
    }
    return "Opened from $SnapshotPath. Nothing has been written."
}

function Get-UiSaveTargetText {
    # Says where 'Save a report' would write, before the person presses it.
    param([AllowEmptyString()][string]$Folder)

    return "'Save a report' writes a report of this snapshot to $Folder. To choose another folder, go back to the start."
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
        return 'This folder is on another computer, so the report would be saved there and could be read by others who can open that folder. Choose another folder if it must stay on this computer.'
    }
    if (Test-UiSyncedPath -Path $folder -SyncRoot $SyncRoot) {
        return 'This folder is inside OneDrive, so the report would be copied to OneDrive. Choose another folder if it must stay on this computer.'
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
    param([object[]]$AvailableModule)

    $wanted = @(
        @{ Key = 'Graph'; Name = 'Microsoft.Graph.Authentication'; MinimumVersion = '2.0.0'; Purpose = 'Needed to read a tenant.' }
        @{ Key = 'Exchange'; Name = 'ExchangeOnlineManagement'; MinimumVersion = '3.0.0'; Purpose = 'Needed for the mail checks, 16 to 18.' }
    )
    if (-not $PSBoundParameters.ContainsKey('AvailableModule')) {
        $AvailableModule = @(Get-Module -ListAvailable -Name @($wanted | ForEach-Object { $_.Name }) -ErrorAction SilentlyContinue)
    }

    foreach ($entry in $wanted) {
        $newest = $null
        foreach ($module in @(Get-ItemList $AvailableModule)) {
            if ([string]$module.Name -ne $entry.Name) { continue }
            $version = $null
            try { $version = [version]([string]$module.Version) } catch { $version = [version]'0.0' }
            if ($null -eq $newest -or $version -gt $newest) { $newest = $version }
        }

        $found = ($null -ne $newest)
        $ready = ($found -and $newest -ge [version]$entry.MinimumVersion)
        $command = "Install-Module $($entry.Name) -Scope CurrentUser"
        if ($ready) {
            $statusText = "Found, version $newest. $($entry.Purpose)"
        }
        elseif ($found) {
            $statusText = "Version $newest was found. Version $($entry.MinimumVersion) or later is needed. $($entry.Purpose)"
            $command = "$command -Force"
        }
        else {
            $statusText = "Not found. $($entry.Purpose)"
        }

        [pscustomobject][ordered]@{
            Key            = [string]$entry.Key
            Name           = [string]$entry.Name
            Found          = $found
            Ready          = $ready
            Version        = $(if ($found) { [string]$newest } else { '' })
            MinimumVersion = [string]$entry.MinimumVersion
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
        if ($row.Ready) { continue }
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
        if ($row.Found) { $detail.Add("$($row.Name): version $($row.Version).") } else { $detail.Add("$($row.Name): not found.") }
    }
    $detail.Add("This app is running in $ShellName $ShellVersion.")

    $state = 'Ready'
    $text = 'Ready to read'
    $intro = ''
    # What PowerShell may ask during the install, so that nobody stops at a question.
    $prompts = 'PowerShell may ask to install the NuGet provider, and may say that the repository PSGallery is untrusted. Answer Yes to both: PSGallery is the PowerShell Gallery, where Microsoft publishes these modules.'
    $offerSkip = $false
    if ($missing.Count -gt 0) {
        $state = 'SetupNeeded'
        $text = 'Set-up needed. The steps are below.'
        if ($graphReady) {
            $intro = 'The mail checks, 16 to 18, need one more PowerShell module from Microsoft. Install it, or skip the mail checks and read the rest of the tenant.'
            $offerSkip = $true
        }
        elseif ($missing.Count -eq 1) {
            $intro = 'Reading a tenant needs a PowerShell module from Microsoft. Opening a saved snapshot does not.'
        }
        else {
            $intro = 'Reading a tenant needs two PowerShell modules from Microsoft. Opening a saved snapshot needs neither.'
        }
    }
    elseif ($SkipExchange -and -not $exchangeReady) {
        $text = 'Ready to read. The mail checks, 16 to 18, will be skipped.'
    }

    return [pscustomobject][ordered]@{
        State       = $state
        Text        = $text
        Intro       = $(if ($intro -eq '') { '' } else { "$intro $prompts" })
        OfferSkip   = $offerSkip
        Missing     = @($missing | ForEach-Object { $_.Key })
        InstallHelp = "This app does not install anything. Open $ShellName from the Start menu, paste the command and press Enter. Then choose 'Check again'."
        Detail      = ($detail.ToArray() -join "`n")
    }
}

function Get-UiMissingModuleMessage {
    # Plain words for the person, when a module is missing.
    param(
        [object[]]$Missing,
        [string]$ShellName = (Get-UiShellName)
    )

    $names = @(Get-ItemList $Missing | ForEach-Object { $_.Name })
    $advice = "The app does not install anything. Open $ShellName from the Start menu, paste the command shown under 'Set-up for reading a tenant' and press Enter. Then choose 'Check again'."
    $action = @('CheckAgain')
    if ($names -contains 'ExchangeOnlineManagement' -and $names -notcontains 'Microsoft.Graph.Authentication') {
        $advice = "$advice Or skip the mail checks and read the rest of the tenant."
        $action = @('CheckAgain', 'SkipMail')
    }
    return [pscustomobject][ordered]@{
        Kind   = 'MissingModule'
        Level  = 'Warning'
        Title  = 'A PowerShell module is needed first'
        Advice = "Missing: $($names -join ', '). $advice"
        Detail = ''
        Action = $action
    }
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
        $issue.Add([pscustomobject]@{ Field = 'OutputPath'; Problem = 'Choose a folder to save the report in.' })
    }
    elseif ($folder -notmatch '^([A-Za-z]:\\|\\\\[^\\]+\\[^\\]+)' -or $folder -match '[<>"|?*]' -or $folder.Substring(2) -match ':') {
        $issue.Add([pscustomobject]@{ Field = 'OutputPath'; Problem = 'The folder must be a full path, such as C:\Users\you\Documents\M365 Checklist Reader. It must not hold any of these characters: < > " | ? *' })
    }
    else {
        # Every file the tool can write counts, also one that this run will not
        # write. An older report.html left beside new results would look like part
        # of this run.
        foreach ($name in @('results.json', 'report.md', 'snapshot.json', 'report.html')) {
            if (Test-Path -LiteralPath (Join-Path -Path $folder -ChildPath $name)) {
                $issue.Add([pscustomobject]@{ Field = 'OutputPath'; Problem = "This folder already holds a file named $name. The app does not replace files. Choose a new or empty folder." })
                break
            }
        }
    }

    if (-not $fromSnapshot) {
        if ($tenant -ne '' -and $tenant -notmatch '^[A-Za-z0-9]([A-Za-z0-9.-]{0,251}[A-Za-z0-9])?$') {
            $issue.Add([pscustomobject]@{ Field = 'TenantId'; Problem = 'Type an ID such as 00000000-0000-0000-0000-000000000000, or a domain name such as example.com. Or leave it empty.' })
        }
        if ($daysText -eq '') { $daysText = '30' }
        if ($daysText -notmatch '^[0-9]{1,2}$' -or [int]$daysText -lt 1 -or [int]$daysText -gt 30) {
            $issue.Add([pscustomobject]@{ Field = 'SignInLogDays'; Problem = 'Type a whole number from 1 to 30.' })
        }
        else {
            $days = [int]$daysText
        }
        if ($maxText -eq '') { $maxText = '5000' }
        if ($maxText -notmatch '^[0-9]{1,6}$' -or [int]$maxText -lt 100 -or [int]$maxText -gt 100000) {
            $issue.Add([pscustomobject]@{ Field = 'MaxSignIns'; Problem = 'Type a whole number from 100 to 100000.' })
        }
        else {
            $max = [int]$maxText
        }
        if ($server -ne '' -and -not $SkipDns -and -not (Test-DnsServerName -Name $server)) {
            $issue.Add([pscustomobject]@{ Field = 'DnsServer'; Problem = 'Type an IP address such as 192.0.2.53, or a host name such as dns.example.com. Or leave it empty.' })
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

    $first = $null
    if ($issue.Count -gt 0) { $first = $issue[0] }
    return [pscustomobject][ordered]@{
        Valid     = ($issue.Count -eq 0)
        Problem   = $(if ($null -ne $first) { [string]$first.Problem } else { '' })
        Field     = $(if ($null -ne $first) { [string]$first.Field } else { '' })
        Issue     = $issue.ToArray()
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
    if ($SkipExchange) { $part.Add('Skipping Exchange Online') }
    elseif ($OlderExchangeSignIn) { $part.Add('Older sign-in window for Exchange Online') }
    if ($SkipDns) { $part.Add('Skipping DNS lookups') }
    if (-not $Html) { $part.Add('No HTML report') }
    if (([string]$TenantId).Trim() -ne '') { $part.Add('Tenant chosen') }
    if ($Remember) { $part.Add('Remembering the tenant') }
    $days = ([string]$SignInLogDays).Trim()
    if ($days -ne '' -and $days -ne '30') { $part.Add("$days days of sign-in logs") }
    $max = ([string]$MaxSignIns).Trim()
    if ($max -ne '' -and $max -ne '5000') { $part.Add("At most $max sign-in entries") }
    if (([string]$DnsServer).Trim() -ne '' -and -not $SkipDns) { $part.Add('Own DNS server') }
    if ($part.Count -eq 0) {
        return 'Standard settings'
    }
    return ($part.ToArray() -join '. ')
}

function Get-UiStatusStyle {
    # How one status is shown: words, a shape and a colour. The shape and the words
    # carry the meaning. The colour only repeats it, and comes from the palette.
    param([Parameter(Mandatory = $true)][string]$Status)

    # The words and the shape are the same ones the reports use.
    $style = @{ ShapeName = (Get-StatusShapeName -Status $Status); Label = (Get-StatusLabel -Status $Status) }
    $brush = "Brush.Status.$Status"
    $palette = Get-UiPalette
    if (-not $palette.Contains($brush)) { $brush = 'Brush.Status.NotAvailable' }
    return [pscustomobject][ordered]@{
        Status    = $Status
        Label     = [string]$style.Label
        ShapeName = [string]$style.ShapeName
        Shape     = (Get-UiShape -Name ([string]$style.ShapeName))
        Brush     = $brush
        Colour    = [string]$palette[$brush]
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
        $method = [string]$item.Automation
        if (-not [string]::IsNullOrWhiteSpace([string]$item.DataSource)) {
            $method = "$method. Data source: $($item.DataSource)"
        }
        # The same extra sentence about the method as the reports give.
        $definition = @((Get-ChecklistData).Checks | Where-Object { [string]$_.Id -eq [string]$item.Id }) | Select-Object -First 1
        if ($null -ne $definition -and -not [string]::IsNullOrWhiteSpace([string]$definition.Method)) {
            $method = "$method $($definition.Method)"
        }
        $listTitle = "$($item.Number). $($item.Title)"

        [pscustomobject][ordered]@{
            Id             = [string]$item.Id
            Number         = [int]$item.Number
            Group          = [string]$item.Group
            GroupHeading   = "$($item.Group). $($item.GroupTitle)"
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
            AccessibleName = "Check $listTitle Status: $label."
        }
    }
}

function Get-UiSummaryTile {
    # The tiles above the list. Each one counts the checks with one status and, when
    # chosen, shows only those checks. The first tile shows every check. A tile with
    # no checks cannot be chosen.
    param([object[]]$Result)

    $all = @(Get-ItemList $Result)
    [pscustomobject][ordered]@{
        Status         = 'All'
        StatusLabel    = 'All'
        Shape          = ''
        Count          = $all.Count
        Muted          = $false
        Enabled        = $true
        AccessibleName = "All checks: $($all.Count)"
    }
    foreach ($status in $script:StatusOrder) {
        $style = Get-UiStatusStyle -Status $status
        $count = @($all | Where-Object { [string]$_.Status -eq $status }).Count
        $noun = 'checks'
        if ($count -eq 1) { $noun = 'check' }
        [pscustomobject][ordered]@{
            Status         = $status
            StatusLabel    = $style.Label
            Shape          = $style.Shape
            Count          = $count
            Muted          = ($count -eq 0)
            Enabled        = ($count -gt 0)
            AccessibleName = "$($style.Label): $count $noun"
        }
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
    $note = "$left more lines are not shown here. The report has every line, and Copy copies every line."
    if ($left -eq 1) { $note = '1 more line is not shown here. The report has every line, and Copy copies every line.' }
    return @($all | Select-Object -First $Max) + $note
}

function Get-UiDetailCopyText {
    # The detail of one check as plain text, for the 'Copy' button. The evidence is
    # copied in full, also when the screen shows only the first lines of a long list.
    param([Parameter(Mandatory = $true)]$Row)

    $line = New-Object 'System.Collections.Generic.List[string]'
    $line.Add([string]$Row.ListTitle)
    $line.Add("Status: $($Row.StatusLabel)")
    $line.Add('')
    $finding = [string]$Row.Finding
    if ([string]::IsNullOrWhiteSpace($finding)) { $finding = [string]$Row.Detail }
    $line.Add($finding)
    if (-not [string]::IsNullOrWhiteSpace([string]$Row.NextStep)) {
        $line.Add('')
        $line.Add("Next step: $($Row.NextStep)")
    }
    if (-not [string]::IsNullOrWhiteSpace([string]$Row.ToConfirm)) {
        $line.Add('')
        $line.Add("Still to confirm: $($Row.ToConfirm)")
    }
    $evidence = @(Get-ItemList $Row.Evidence)
    if ($evidence.Count -gt 0) {
        $line.Add('')
        $line.Add('Evidence:')
        foreach ($item in $evidence) { $line.Add("- $item") }
    }
    return ($line.ToArray() -join "`r`n")
}

function Get-UiResultDocument {
    # Loads results.json from the output folder the tool has just written.
    param([Parameter(Mandatory = $true)][string]$OutputPath)

    $file = Join-Path -Path $OutputPath -ChildPath 'results.json'
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) {
        throw (Get-ToolFailure -Code ResultsNotFound -Message "The results file '$file' was not found.")
    }
    $document = ConvertFrom-Json -InputObject (Get-Content -LiteralPath $file -Raw -Encoding UTF8)
    if ($null -eq $document -or @(Get-ItemList $document.results).Count -eq 0) {
        throw (Get-ToolFailure -Code ResultsEmpty -Message "The results file '$file' holds no results.")
    }
    return $document
}

function Get-UiResultHeading {
    # One line that says which tenant the results are for, and when it was read.
    # It is shown at the right of the header.
    param($Document)

    $name = ''
    $domain = ''
    $when = ''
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
    if ($name -eq '') { $name = 'Tenant name not recorded' }
    if ($domain -ne '') { $name = "$name ($domain)" }
    if ($when -eq '') { $when = 'date not recorded' }
    return "$name. Read on $when."
}

function Get-UiSignedOutText {
    # Says which sessions the app has ended. Nothing, when it ended none.
    param([string[]]$Service)

    $names = @(@($Service) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    if ($names.Count -eq 0) {
        return ''
    }
    return "You have been signed out of $($names -join ' and ') in this app."
}

function Get-UiStepRow {
    # The steps of a run as the rows of the list on the running screen.
    # Finished steps have a tick. The step in progress has an open ring, which turns
    # when Windows allows animation. Steps to come are muted. A step that could not
    # read everything, or that was passed over, says so.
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
        $text = [string]$steps[$index].Text
        $noteText = ''
        if ($Note.ContainsKey($index)) { $noteText = [string]$Note[$index] }
        $state = 'Pending'
        if ($NotRun -contains $index) { $state = 'NotRun' }
        elseif ($index -lt $CurrentIndex -or $Finished) { $state = 'Done' }
        elseif ($index -eq $CurrentIndex) { $state = 'Current' }
        if ($state -eq 'Done' -and $noteText -ne '') { $state = 'Problem' }
        if ($state -eq 'NotRun' -and $noteText -eq '') { $noteText = 'Not read.' }

        switch ($state) {
            'Done' { $shape = 'tick'; $said = 'Finished.' }
            'Current' { $shape = 'arc'; $said = 'In progress.' }
            'Problem' { $shape = 'triangle'; $said = 'Finished, with a note.' }
            'NotRun' { $shape = 'dash'; $said = 'Passed over.' }
            default { $shape = 'circle'; $said = 'Not started.' }
        }
        [pscustomobject][ordered]@{
            Index          = $index
            Text           = $text
            State          = $state
            Shape          = (Get-UiShape -Name $shape)
            Note           = $noteText
            Animate        = ($state -eq 'Current' -and [bool]$Animate)
            AccessibleName = ("Step $($index + 1) of $($steps.Count). $text $said $noteText").Trim()
        }
    }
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

function Get-UiQuestion {
    # A question the app asks during a read, with its two answers. The first
    # answer stops the read, the second keeps reading.
    param([Parameter(Mandatory = $true)][ValidateSet('CancelRead', 'CloseDuringRead')][string]$Kind)

    if ($Kind -eq 'CancelRead') {
        return [pscustomobject][ordered]@{
            Kind   = 'CancelRead'
            Level  = 'Warning'
            Title  = 'Stop the read?'
            Advice = 'You have signed in, and nothing has been saved yet. If you stop now, you sign in again for the next read. Stopping changes nothing in the tenant, and this app signs you out.'
            Detail = ''
            Action = @('StopRead', 'KeepReading')
        }
    }
    return [pscustomobject][ordered]@{
        Kind   = 'CloseDuringRead'
        Level  = 'Warning'
        Title  = 'A read is still going. Stop it and close?'
        Advice = 'Nothing has been saved yet. Stopping changes nothing in the tenant. If you have signed in, this app signs you out.'
        Detail = ''
        Action = @('StopAndClose', 'KeepReading')
    }
}

function Get-UiSignInCardText {
    # The first line of the card about the sign-in window. It says how many
    # sign-ins the read will ask for, so that the second one is not a surprise.
    param([object[]]$Plan)

    $count = @(Get-ItemList $Plan | Where-Object { $_.SignIn }).Count
    $where = 'If you cannot see it, look behind this window or on the taskbar.'
    if ($count -ge 2) {
        return "There are two sign-ins, one straight after the other: first Microsoft Graph, then Exchange Online. A Microsoft sign-in window should open for each. $where"
    }
    return "A Microsoft sign-in window should open. $where"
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
    $text = 'The mail checks, 14 and 16 to 18, will be missing or incomplete in this report. You can let the read finish, because every other check is still read, or choose Cancel and read again.'
    switch ($Code) {
        'SignInCancelled' {
            $title = 'The sign-in to Exchange Online did not finish'
            $more = "Microsoft's sign-in window reported the sign-in as cancelled. That also happens when the window closes by itself, which has been seen with a passkey. When you read again, you can choose another sign-in method at the Exchange Online sign-in, or tick 'Use the older sign-in window for Exchange Online' under Options first. That is something to try. It is not known to help."
        }
        'ExchangeOtherTenant' {
            $title = 'Exchange Online is signed in to another tenant'
            $more = 'Nothing is read from Exchange Online, so that the mail of another tenant cannot get into this report. The report will say what to do.'
        }
        'ExchangeTenantUnknown' {
            $title = 'The tenant of the Exchange Online session is not known'
            $more = 'Nothing is read from Exchange Online, because the tool could not tell which tenant its session is for. The report will say what to do.'
        }
        default {
            $title = 'Exchange Online could not be reached'
            $more = ''
        }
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
    return [pscustomobject][ordered]@{
        Level  = 'Warning'
        Title  = 'The mail checks, 14 and 16 to 18, are missing or incomplete'
        Advice = [string]$problem.Full
        Detail = ''
        Action = @()
    }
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
    $title = 'Something went wrong'
    $advice = 'Try again. If it happens again, tell the person who gave you this app. Open Technical details below and copy the text for them, but leave out anything that names your tenant.'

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
        $title = 'That file is not a snapshot this app can read'
        $advice = 'Choose the file named snapshot.json from a folder that this tool saved a report in. A report cannot be opened here. A snapshot from a newer version of the tool needs that version.'
    }
    elseif ($kind -eq 'SnapshotIsResults') {
        $kind = 'SnapshotNotValid'
        $action = @('ChooseFile')
        $title = 'That file holds results, not a snapshot'
        $advice = 'You chose results.json. Choose the file named snapshot.json from the same folder.'
    }
    elseif ($kind -eq 'FolderHoldsReport') {
        $kind = 'OutputFolder'
        $action = @('ChangeFolder')
        $title = 'The folder already holds a report'
        $advice = 'The app does not replace files. Choose a new or empty folder, then try again.'
    }
    elseif ($kind -eq 'OutputFolder') {
        $action = @('ChangeFolder')
        $title = 'The report cannot be saved in that folder'
        $advice = 'Choose another folder, then try again. Check that the folder is not read-only and that the disk is not full. Nothing was read from the tenant.'
    }
    elseif ($kind -eq 'MissingModule') {
        $action = @('CheckAgain')
        $title = 'A PowerShell module is needed first'
        $advice = "Look at 'Set-up for reading a tenant' on the start screen. Install the module with the command shown there, then choose 'Check again'. If the module is installed but will not load, close the app and open it again."
    }
    elseif ($kind -eq 'OtherTenant') {
        $title = 'You are already signed in to another tenant'
        $advice = "Close the app and open it again, then sign in to the tenant you want to read. Or clear 'Tenant ID or domain' under Options to read the tenant you are signed in to."
    }
    elseif ($kind -eq 'AppFiles') {
        $title = 'A file of the app is missing or damaged'
        $advice = 'The app could not read one of its own language files. Download the ZIP again, extract all of it to a new folder, and start the app from there.'
    }
    elseif ($kind -eq 'OpenFailed') {
        $title = 'The file or folder could not be opened'
        $advice = 'Open the folder yourself in File Explorer. Its path is shown at the foot of the results screen.'
    }
    elseif ($Message -match '(?i)AADSTS65001|AADSTS65004|AADSTS90094|AADSTS50105|AADSTS500113|admin approval|admin consent|need[s]? consent|has not consented|Authorization_RequestDenied|Insufficient privileges|Forbidden|AccessDenied|Access is denied|not authorized|isn''t authorized|\b403\b') {
        $kind = 'MissingPermission'
        $title = 'The account does not have permission'
        # The four scopes are named, so that the administrator knows what to approve.
        $scopes = @(Get-M365ChecklistPermission | ForEach-Object { [string]$_.Scope }) -join ', '
        $advice = ('The account you signed in with may not read this data, or an administrator has not yet approved the read permissions. Ask an administrator of the tenant to approve these read permissions for the application "Microsoft Graph Command Line Tools": {0}. Ask them also to give your account the Global Reader role. Then try again. The README says how, under "Before the first read".' -f $scopes)
    }
    elseif ($Message -match '(?i)authentication_canceled|user cancel{1,2}ed|cancel{1,2}ed by the user|was cancel{1,2}ed|operation was cancel{1,2}ed|task was cancel{1,2}ed|AADSTS50126|InteractiveBrowserCredential authentication failed|authentication failed|window was closed|timed out waiting|pipeline has been stopped') {
        $kind = 'SignInCancelled'
        $title = 'Sign-in did not finish'
        $advice = "Microsoft's sign-in window closed, or reported the sign-in as cancelled. That can also happen when the window closes by itself. Nothing was read. Choose 'Read a tenant' to try again. The sign-in window can open behind this window."
    }
    elseif ($Message -match '(?i)No such host|could not be resolved|unable to connect|connection (attempt )?failed|actively refused|network is unreachable|proxy|SSL connection|name resolution') {
        $kind = 'Network'
        $title = 'Microsoft 365 could not be reached'
        $advice = 'Check the internet connection of this computer, then try again. On a business network, a proxy or firewall may block PowerShell.'
    }
    elseif ($Context -eq 'Open') {
        $kind = 'OpenFailed'
        $title = 'The file or folder could not be opened'
        $advice = 'Open the folder yourself in File Explorer. Its path is shown at the foot of the results screen.'
    }

    return [pscustomobject][ordered]@{
        Kind   = $kind
        Level  = 'Error'
        Title  = $title
        Advice = $advice
        Detail = $detail
        Action = $action
    }
}

function Get-UiMessageAction {
    # The words on a button that a message offers.
    param([Parameter(Mandatory = $true)][string]$Name)

    switch ($Name) {
        'ChooseFile' { return 'Choose another file' }
        'ChangeFolder' { return 'Change folder' }
        'CheckAgain' { return 'Check again' }
        'SkipMail' { return 'Skip the mail checks' }
        'StopAndClose' { return 'Stop the read and close' }
        'StopRead' { return 'Stop the read' }
        'KeepReading' { return 'Keep reading' }
        default { throw "Unknown action '$Name'." }
    }
}

function Get-UiElapsedText {
    # Time so far, in words.
    param([timespan]$Elapsed)

    $minutes = [int][System.Math]::Floor($Elapsed.TotalMinutes)
    $seconds = $Elapsed.Seconds
    if ($minutes -le 0) {
        return "Time so far: $seconds s"
    }
    return "Time so far: $minutes min $seconds s"
}
