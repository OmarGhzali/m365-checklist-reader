# The app window: loading it, moving between its screens and showing data.
# All of this runs on the window's own thread. The slow work runs elsewhere. See UiRun.ps1.
# The logic that needs no window is in UiLogic.ps1.

$script:UiState = $null

function Initialize-UiWindow {
    # Loads the window from MainWindow.xaml, connects the buttons and returns the window.
    # It does not show it.
    param()

    $path = Join-Path -Path $script:ModuleRoot -ChildPath 'Ui\MainWindow.xaml'
    $markup = Get-Content -LiteralPath $path -Raw -Encoding UTF8
    $window = [System.Windows.Markup.XamlReader]::Parse($markup)

    $control = @{}
    foreach ($match in [regex]::Matches($markup, 'x:Name="([A-Za-z0-9_]+)"')) {
        $name = $match.Groups[1].Value
        $found = $window.FindName($name)
        if ($null -ne $found) {
            $control[$name] = $found
        }
    }

    $script:UiState = @{
        Window            = $window
        Control           = $control
        Screen            = 'Start'
        Prerequisite      = @()
        DefaultOutputPath = ''
        OutputPath        = ''
        Row               = @()
        Result            = @()
        Run               = $null
        Runspace          = $null
        Timer             = $null
    }

    # Keep the window inside the screen. At 200% scaling a small screen has less room than the window asks for.
    $area = [System.Windows.SystemParameters]::WorkArea
    if ($window.Width -gt $area.Width) { $window.Width = [System.Math]::Max($window.MinWidth, $area.Width) }
    if ($window.Height -gt $area.Height) { $window.Height = [System.Math]::Max($window.MinHeight, $area.Height) }

    $control.VersionText.Text = "Version $($script:ToolVersion). This app makes no update check and sends no usage data."
    $control.InstallHelp.Text = "This app does not install anything. To install a module, open $(Get-UiShellName) from the Start menu, paste the command and press Enter. Then choose 'Check again'."

    Add-UiHandler
    Show-UiPrerequisite
    Show-UiStart
    return $window
}

function Add-UiHandler {
    # Connects each control to the function that does its work. Every handler catches
    # its own errors, so that a fault is shown in plain words and the window stays open.
    param()

    $control = $script:UiState.Control

    $control.ReadButton.Add_Click({ try { Invoke-UiReadTenant } catch { Show-UiError -ErrorObject $_ -Context Read } })
    $control.SnapshotButton.Add_Click({ try { Invoke-UiOpenSnapshot } catch { Show-UiError -ErrorObject $_ -Context Snapshot } })
    $control.CheckAgainButton.Add_Click({ try { Show-UiPrerequisite } catch { Show-UiError -ErrorObject $_ } })
    $control.GraphCopyButton.Add_Click({ try { Copy-UiInstallCommand -Key Graph } catch { Show-UiError -ErrorObject $_ } })
    $control.ExchangeCopyButton.Add_Click({ try { Copy-UiInstallCommand -Key Exchange } catch { Show-UiError -ErrorObject $_ } })
    $control.BrowseButton.Add_Click({ try { Select-UiOutputFolder } catch { Show-UiError -ErrorObject $_ } })
    $control.OutputFolderBox.Add_TextChanged({ try { Show-UiSyncNote } catch { Show-UiError -ErrorObject $_ } })
    $control.MessageCloseButton.Add_Click({ try { Hide-UiMessage } catch { Show-UiError -ErrorObject $_ } })
    $control.CancelButton.Add_Click({ try { Invoke-UiCancel } catch { Show-UiError -ErrorObject $_ } })
    $control.FilterBox.Add_SelectionChanged({ try { Show-UiResultList } catch { Show-UiError -ErrorObject $_ } })
    $control.ResultList.Add_SelectionChanged({ try { Show-UiResultDetail } catch { Show-UiError -ErrorObject $_ } })
    $control.OpenReportButton.Add_Click({ try { Open-UiLocalPath -OutputFolder $script:UiState.OutputPath -Item HtmlReport } catch { Show-UiError -ErrorObject $_ -Context Open } })
    $control.OpenFolderButton.Add_Click({ try { Open-UiLocalPath -OutputFolder $script:UiState.OutputPath -Item Folder } catch { Show-UiError -ErrorObject $_ -Context Open } })
    $control.StartAgainButton.Add_Click({ try { Show-UiStart } catch { Show-UiError -ErrorObject $_ } })

    $timer = [System.Windows.Threading.DispatcherTimer]::new()
    $timer.Interval = [timespan]::FromMilliseconds(200)
    $timer.Add_Tick({ try { Invoke-UiRunTick } catch { Close-UiRun; Show-UiScreen -Name Start; Show-UiError -ErrorObject $_ } })
    $script:UiState.Timer = $timer

    $script:UiState.Window.Add_Loaded({ try { Show-UiScreen -Name $script:UiState.Screen } catch { Show-UiError -ErrorObject $_ } })
    $script:UiState.Window.Add_Closed({ Close-UiSession })
}

function Show-UiScreen {
    # Shows one of the three screens and puts the keyboard focus on a sensible control.
    param([Parameter(Mandatory = $true)][ValidateSet('Start', 'Run', 'Result')][string]$Name)

    $control = $script:UiState.Control
    $map = @{ Start = $control.StartPanel; Run = $control.RunPanel; Result = $control.ResultPanel }
    foreach ($key in $map.Keys) {
        if ($key -eq $Name) { $map[$key].Visibility = 'Visible' } else { $map[$key].Visibility = 'Collapsed' }
    }
    $script:UiState.Screen = $Name

    $focus = @{ Start = $control.ReadButton; Run = $control.CancelButton; Result = $control.ResultList }
    [void]$focus[$Name].Focus()
}

function Show-UiStart {
    # Goes to the start screen. A new dated output folder is suggested, unless the
    # person has typed a folder of their own that has not been used yet.
    param()

    $state = $script:UiState
    $box = $state.Control.OutputFolderBox
    $current = ([string]$box.Text).Trim()
    if ($current -eq '' -or $current -eq $state.DefaultOutputPath -or $current -eq $state.OutputPath) {
        $state.DefaultOutputPath = Get-UiDefaultOutputPath -Root (Get-UiDocumentFolder)
        $box.Text = $state.DefaultOutputPath
    }
    $state.Control.CopyNote.Visibility = 'Collapsed'
    Show-UiSyncNote
    Show-UiScreen -Name Start
}

function Show-UiSyncNote {
    # Warns when the chosen folder is copied to OneDrive.
    param()

    $control = $script:UiState.Control
    if (Test-UiSyncedPath -Path ([string]$control.OutputFolderBox.Text)) {
        $control.SyncNote.Visibility = 'Visible'
    }
    else {
        $control.SyncNote.Visibility = 'Collapsed'
    }
}

function Show-UiPrerequisite {
    # Looks for the two Microsoft modules and shows what was found.
    param()

    $state = $script:UiState
    $control = $state.Control
    $state.Prerequisite = @(Get-UiPrerequisite)
    foreach ($row in $state.Prerequisite) {
        $control["$($row.Key)ModuleStatus"].Text = $row.StatusText
        $control["$($row.Key)InstallCommand"].Text = $row.InstallCommand
        if ($row.Ready) {
            $control["$($row.Key)InstallPanel"].Visibility = 'Collapsed'
        }
        else {
            $control["$($row.Key)InstallPanel"].Visibility = 'Visible'
        }
    }
    if (@($state.Prerequisite | Where-Object { -not $_.Ready }).Count -eq 0) {
        $control.InstallHelp.Visibility = 'Collapsed'
    }
    else {
        $control.InstallHelp.Visibility = 'Visible'
    }
    $control.CopyNote.Visibility = 'Collapsed'
}

function Copy-UiInstallCommand {
    # Puts the install command of one module on the clipboard. The text is fixed by
    # the app. Nothing that was read from a tenant is ever copied here.
    param([Parameter(Mandatory = $true)][ValidateSet('Graph', 'Exchange')][string]$Key)

    $row = @($script:UiState.Prerequisite | Where-Object { $_.Key -eq $Key })[0]
    if ($null -eq $row) {
        return
    }
    [System.Windows.Clipboard]::SetText([string]$row.InstallCommand)
    $note = $script:UiState.Control.CopyNote
    $note.Text = "Copied the command for $($row.Name). Paste it into $(Get-UiShellName) and press Enter."
    $note.Visibility = 'Visible'
    Send-UiLiveNote -Element $note
}

function Select-UiOutputFolder {
    # Lets the person choose the output folder.
    param()

    $box = $script:UiState.Control.OutputFolderBox
    $dialog = [System.Windows.Forms.FolderBrowserDialog]::new()
    try {
        $dialog.Description = 'Choose the folder to save the output in. It will hold details of the tenant.'
        $dialog.ShowNewFolderButton = $true
        $start = ([string]$box.Text).Trim()
        while ($start -ne '' -and -not (Test-Path -LiteralPath $start -PathType Container)) {
            $start = [string](Split-Path -Path $start -Parent)
        }
        if ($start -ne '') { $dialog.SelectedPath = $start }
        if ([string]$dialog.ShowDialog() -eq 'OK') {
            $box.Text = $dialog.SelectedPath
        }
    }
    finally {
        $dialog.Dispose()
    }
}

function Select-UiSnapshotFile {
    # Lets the person choose a saved snapshot. Returns the path, or nothing.
    param()

    $dialog = [Microsoft.Win32.OpenFileDialog]::new()
    $dialog.Title = 'Open a saved snapshot'
    $dialog.Filter = 'Snapshot files (*.json)|*.json|All files (*.*)|*.*'
    $dialog.CheckFileExists = $true
    if ($dialog.ShowDialog($script:UiState.Window) -eq $true) {
        return [string]$dialog.FileName
    }
}

function Show-UiMessage {
    # Shows a message at the top of the window: what happened and what to do next.
    param(
        [Parameter(Mandatory = $true)]$Message
    )

    $control = $script:UiState.Control
    $control.MessageTitle.Text = [string]$Message.Title
    $control.MessageAdvice.Text = [string]$Message.Advice
    $control.MessageDetailText.Text = [string]$Message.Detail
    $control.MessageDetailExpander.IsExpanded = $false
    if ([string]::IsNullOrWhiteSpace([string]$Message.Detail)) {
        $control.MessageDetailExpander.Visibility = 'Collapsed'
    }
    else {
        $control.MessageDetailExpander.Visibility = 'Visible'
    }
    $control.MessagePanel.Visibility = 'Visible'
    # A screen reader reads the title and the advice together.
    [System.Windows.Automation.AutomationProperties]::SetName($control.MessageTitle, "$($Message.Title). $($Message.Advice)")
    Send-UiLiveNote -Element $control.MessageTitle
    [void]$control.MessageTitle.Focus()
}

function Send-UiLiveNote {
    # Tells a screen reader that the text of an element has changed.
    param([Parameter(Mandatory = $true)]$Element)

    try {
        $peer = [System.Windows.Automation.Peers.UIElementAutomationPeer]::CreatePeerForElement($Element)
        if ($null -ne $peer) {
            $peer.RaiseAutomationEvent('LiveRegionChanged')
        }
    }
    catch {
        Write-Verbose "The screen reader could not be told about a change. $($_.Exception.Message)"
    }
}

function Hide-UiMessage {
    param()

    $control = $script:UiState.Control
    $wasOpen = ($control.MessagePanel.Visibility -eq 'Visible')
    $control.MessagePanel.Visibility = 'Collapsed'
    if ($wasOpen) {
        Show-UiScreen -Name $script:UiState.Screen
    }
}

function Show-UiError {
    # Shows a failure in plain words. The technical text goes into the Details box,
    # cleaned of anything token-like. No stack trace is shown.
    param(
        $ErrorObject,
        [ValidateSet('Read', 'Snapshot', 'Open', 'Other')][string]$Context = 'Other'
    )

    $text = Get-UiErrorText -ErrorObject $ErrorObject
    Show-UiMessage -Message (ConvertTo-UiErrorMessage -Message $text -Context $Context)
}

function Get-UiRunOption {
    # Reads the options on the start screen.
    param([string]$SnapshotPath = '')

    $control = $script:UiState.Control
    $option = @{
        OutputPath    = [string]$control.OutputFolderBox.Text
        SnapshotPath  = $SnapshotPath
        TenantId      = [string]$control.TenantIdBox.Text
        SignInLogDays = [string]$control.SignInDaysBox.Text
        SkipExchange  = ($control.SkipExchangeBox.IsChecked -eq $true)
        SkipDns       = ($control.SkipDnsBox.IsChecked -eq $true)
        Html          = ($control.HtmlBox.IsChecked -eq $true)
    }
    return ConvertTo-UiRunParameter @option
}

function Show-UiOptionProblem {
    # Says which option is wrong and puts the focus on it.
    param([Parameter(Mandatory = $true)]$Option)

    Show-UiMessage -Message ([pscustomobject]@{ Title = 'Check the options'; Advice = [string]$Option.Problem; Detail = '' })
    $control = $script:UiState.Control
    $map = @{ OutputPath = $control.OutputFolderBox; TenantId = $control.TenantIdBox; SignInLogDays = $control.SignInDaysBox }
    if ($map.ContainsKey([string]$Option.Field)) {
        [void]$map[[string]$Option.Field].Focus()
    }
}

function Invoke-UiReadTenant {
    # The 'Read a tenant' button. Checks the modules and the options, then starts the read.
    param()

    Hide-UiMessage
    Show-UiPrerequisite
    $skipExchange = ($script:UiState.Control.SkipExchangeBox.IsChecked -eq $true)
    $missing = @(Get-UiMissingPrerequisite -Prerequisite $script:UiState.Prerequisite -SkipExchange:$skipExchange)
    if ($missing.Count -gt 0) {
        Show-UiMessage -Message (Get-UiMissingModuleMessage -Missing $missing)
        $script:UiState.Control.PrerequisiteIntro.BringIntoView()
        return
    }

    $option = Get-UiRunOption
    if (-not $option.Valid) {
        Show-UiOptionProblem -Option $option
        return
    }
    Invoke-UiRun -Mode Read -Parameter $option.Parameter
}

function Invoke-UiOpenSnapshot {
    # The 'Open a saved snapshot' button. Works offline. Nobody signs in.
    param([string]$Path = '')

    Hide-UiMessage
    if ([string]::IsNullOrWhiteSpace($Path)) {
        $Path = [string](Select-UiSnapshotFile)
    }
    if ([string]::IsNullOrWhiteSpace($Path)) {
        return
    }
    $option = Get-UiRunOption -SnapshotPath $Path
    if (-not $option.Valid) {
        Show-UiOptionProblem -Option $option
        return
    }
    Invoke-UiRun -Mode Snapshot -Parameter $option.Parameter
}

function Show-UiResult {
    # Loads the results the tool has just written and shows the results screen.
    param([Parameter(Mandatory = $true)][string]$OutputPath)

    $state = $script:UiState
    $control = $state.Control
    $document = Get-UiResultDocument -OutputPath $OutputPath
    $highContrast = [bool][System.Windows.SystemParameters]::HighContrast

    $state.OutputPath = $OutputPath
    $state.Result = @(Get-ItemList $document.results)
    $state.Row = @(ConvertTo-UiResultRow -Result $state.Result -HighContrast:$highContrast)

    $control.ResultHeading.Text = Get-UiResultHeading -Document $document
    $control.SummaryList.ItemsSource = @(Get-UiSummaryCount -Result $state.Result -HighContrast:$highContrast)
    $control.OutputPathText.Text = "Output folder: $OutputPath"
    $control.OpenReportButton.IsEnabled = (Test-Path -LiteralPath (Join-Path -Path $OutputPath -ChildPath 'report.html') -PathType Leaf)

    $control.FilterBox.ItemsSource = @(Get-UiFilterOption -Result $state.Result)
    $control.FilterBox.SelectedIndex = 0
    Show-UiResultList
    Show-UiScreen -Name Result
}

function Show-UiResultList {
    # Fills the list with the checks that match the status filter, in groups A to D.
    param()

    $state = $script:UiState
    $control = $state.Control
    $status = 'All'
    if ($null -ne $control.FilterBox.SelectedItem) {
        $status = [string]$control.FilterBox.SelectedItem.Status
    }
    $rows = @(Get-UiFilteredRow -Row $state.Row -Status $status)

    $list = [System.Collections.ArrayList]::new()
    foreach ($row in $rows) { [void]$list.Add($row) }
    $control.ResultList.ItemsSource = $list
    $view = [System.Windows.Data.CollectionViewSource]::GetDefaultView($list)
    $view.GroupDescriptions.Clear()
    $view.GroupDescriptions.Add([System.Windows.Data.PropertyGroupDescription]::new('GroupHeading'))

    if ($rows.Count -eq 0) {
        $control.EmptyListNote.Visibility = 'Visible'
    }
    else {
        $control.EmptyListNote.Visibility = 'Collapsed'
        $control.ResultList.SelectedIndex = 0
    }
    Show-UiResultDetail
}

function Show-UiResultDetail {
    # Shows the check that is selected in the list.
    param()

    $control = $script:UiState.Control
    $row = $control.ResultList.SelectedItem
    if ($null -eq $row) {
        $control.DetailPanel.Visibility = 'Hidden'
        return
    }
    $control.DetailPanel.Visibility = 'Visible'
    $control.DetailTitle.Text = [string]$row.ListTitle
    $control.DetailStatus.Content = $row
    $control.DetailText.Text = [string]$row.Detail
    $control.DetailEvidence.Text = [string]$row.EvidenceText
    $control.DetailCis.Text = [string]$row.CisReference
    $control.DetailLicence.Text = [string]$row.Licence
    $method = [string]$row.Automation
    if (-not [string]::IsNullOrWhiteSpace([string]$row.DataSource)) {
        $method = "$method. Data source: $($row.DataSource)"
    }
    $control.DetailMethod.Text = $method
    $control.DetailScroll.ScrollToTop()
}

function Close-UiSession {
    # Runs when the window closes. Stops the timer and any read that is still going.
    param()

    $state = $script:UiState
    if ($null -eq $state) {
        return
    }
    if ($null -ne $state.Timer) {
        $state.Timer.Stop()
    }
    if ($null -ne $state.Run) {
        # A read is still going. Ask it to stop, and do not wait for it.
        [void]$state.Run.PowerShell.BeginStop($null, $null)
    }
    elseif ($null -ne $state.Runspace) {
        $state.Runspace.Dispose()
    }
    $script:UiState = $null
}
