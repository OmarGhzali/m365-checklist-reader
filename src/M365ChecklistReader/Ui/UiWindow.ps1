# The app window: loading it, moving between its screens and showing data.
# All of this runs on the window's own thread. The slow work runs elsewhere. See UiRun.ps1.
# The logic that needs no window is in UiLogic.ps1.

$script:UiState = $null

function Initialize-UiWindow {
    # Loads the window from MainWindow.xaml, connects the buttons and returns the window.
    # It does not show it.
    # -MemoryFolder is where the remembered tenant and the chosen language are
    # kept. It is the app's own folder unless a test names another one.
    # -Language starts the window in that language, when it is on offer. Without
    # it the window starts in the language chosen before, or that of Windows.
    param([string]$MemoryFolder = (Get-UiMemoryFolder), [string]$Language = '')

    $path = Join-Path -Path $script:ModuleRoot -ChildPath 'Ui\MainWindow.xaml'
    $markup = Get-Content -LiteralPath $path -Raw -Encoding UTF8
    # No motion when Windows is set to show none.
    $markup = Get-UiMarkup -Markup $markup -Animate ([bool][System.Windows.SystemParameters]::ClientAreaAnimation)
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
        DefaultRedirected = $false
        OutputPath        = ''
        # The saved snapshot that is on screen, when it was opened to look at.
        SnapshotPath      = ''
        # The folder the person keeps reports in, once they have chosen one of their own.
        ChosenParent      = ''
        Row               = @()
        Result            = @()
        Run               = $null
        Runspace          = $null
        Timer             = $null
        ThemeHandler      = $null
        HighContrast      = $false
        ReturnFocus       = $null
        AboutReturnFocus  = $null
        CloseWhenStopped  = $false
        # The results document of the last run, and the remembered tenant, if any.
        Document          = $null
        MemoryFolder      = $MemoryFolder
        Memory            = $null
        # The language of the window, and the one that was in use before it opened.
        Language          = 'en'
        LanguageBefore    = [string]$script:Language
        # Every text of MainWindow.xaml, by the ID of its entry in the table.
        WordId            = @([regex]::Matches($markup, '\{DynamicResource (ui\.[A-Za-z0-9.]+)\}') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
        # What is needed to say the same things again in another language: the
        # results as they were read, the message that is open, the problems shown
        # next to fields, and what the small notes are about.
        Raw               = @()
        SignedOut         = @()
        Message           = $null
        Issue             = @()
        Copied            = ''
        MemoryNote        = $null
        # The row of the sidebar that is chosen on the results screen: 'Summary',
        # 'All' or a status. Choosing is true while the code itself moves the choice.
        Filter            = 'Summary'
        Choosing          = $false
    }

    # Keep the window inside the screen. At 200% scaling a small screen has less room than the window asks for.
    $area = [System.Windows.SystemParameters]::WorkArea
    if ($window.Width -gt $area.Width) { $window.Width = [System.Math]::Max($window.MinWidth, $area.Width) }
    if ($window.Height -gt $area.Height) { $window.Height = [System.Math]::Max($window.MinHeight, $area.Height) }

    $offered = @(Get-UiLanguageChoice | ForEach-Object { [string]$_.Code })
    $start = $Language
    if ($offered -cnotcontains $start) {
        $start = Get-UiStartLanguage -Setting (Get-UiSetting -Folder $MemoryFolder) -Offered $offered
    }

    Add-UiHandler
    Show-UiTheme
    Show-UiLayout
    Show-UiPrerequisite
    Show-UiMemory
    Show-UiLanguage -Language $start
    Show-UiStart
    return $window
}

function Add-UiHandler {
    # Connects each control to the function that does its work. Every handler catches
    # its own errors, so that a fault is shown in plain words and the window stays open.
    param()

    $state = $script:UiState
    $control = $state.Control

    $control.ReadButton.Add_Click({ try { Invoke-UiReadTenant } catch { Show-UiError -ErrorObject $_ -Context Read } })
    $control.SnapshotButton.Add_Click({ try { Invoke-UiOpenSnapshot } catch { Show-UiError -ErrorObject $_ -Context Snapshot } })
    $control.ExampleButton.Add_Click({ try { Invoke-UiOpenExample } catch { Show-UiError -ErrorObject $_ -Context Snapshot } })
    $control.CheckAgainButton.Add_Click({ try { Show-UiPrerequisite -Announce } catch { Show-UiError -ErrorObject $_ } })
    $control.SkipExchangeButton.Add_Click({ try { Invoke-UiMessageAction -Name SkipMail } catch { Show-UiError -ErrorObject $_ } })
    $control.GraphCopyButton.Add_Click({ try { Copy-UiInstallCommand -Key Graph } catch { Show-UiError -ErrorObject $_ } })
    $control.ExchangeCopyButton.Add_Click({ try { Copy-UiInstallCommand -Key Exchange } catch { Show-UiError -ErrorObject $_ } })
    $control.BrowseButton.Add_Click({ try { Select-UiOutputFolder } catch { Show-UiError -ErrorObject $_ } })

    $control.OutputFolderBox.Add_TextChanged({ try { Show-UiOutputFolder } catch { Show-UiError -ErrorObject $_ } })

    $control.SkipExchangeBox.Add_Click({ try { Show-UiOptionSummary; Show-UiReadyState } catch { Show-UiError -ErrorObject $_ } })
    $control.SkipDnsBox.Add_Click({ try { Show-UiOptionSummary; Hide-UiFieldProblem -Field DnsServer } catch { Show-UiError -ErrorObject $_ } })
    $control.HtmlBox.Add_Click({ try { Show-UiOptionSummary } catch { Show-UiError -ErrorObject $_ } })
    $control.OlderSignInBox.Add_Click({ try { Show-UiOptionSummary } catch { Show-UiError -ErrorObject $_ } })
    # Unticking the box forgets. Ticking it keeps nothing until a read has finished.
    $control.RememberBox.Add_Click({ try { if ($script:UiState.Control.RememberBox.IsChecked -ne $true) { Invoke-UiForget }; Show-UiOptionSummary } catch { Show-UiError -ErrorObject $_ } })
    $control.ForgetButton.Add_Click({ try { Invoke-UiForget; Show-UiOptionSummary } catch { Show-UiError -ErrorObject $_ } })
    $control.TenantIdBox.Add_TextChanged({ try { Show-UiOptionSummary; Hide-UiFieldProblem -Field TenantId } catch { Show-UiError -ErrorObject $_ } })
    $control.SignInDaysBox.Add_TextChanged({ try { Show-UiOptionSummary; Hide-UiFieldProblem -Field SignInLogDays } catch { Show-UiError -ErrorObject $_ } })
    $control.MaxSignInsBox.Add_TextChanged({ try { Show-UiOptionSummary; Hide-UiFieldProblem -Field MaxSignIns } catch { Show-UiError -ErrorObject $_ } })
    $control.DnsServerBox.Add_TextChanged({ try { Show-UiOptionSummary; Hide-UiFieldProblem -Field DnsServer } catch { Show-UiError -ErrorObject $_ } })

    $control.AboutButton.Add_Click({ try { Show-UiAbout } catch { Show-UiError -ErrorObject $_ } })
    $control.AboutCloseButton.Add_Click({ try { Hide-UiAbout } catch { Show-UiError -ErrorObject $_ } })
    $control.MessageCloseButton.Add_Click({ try { Hide-UiMessage } catch { Show-UiError -ErrorObject $_ } })
    $control.MessageAction1.Add_Click({ try { Invoke-UiMessageAction -Name ([string]$script:UiState.Control.MessageAction1.Tag) } catch { Show-UiError -ErrorObject $_ } })
    $control.MessageAction2.Add_Click({ try { Invoke-UiMessageAction -Name ([string]$script:UiState.Control.MessageAction2.Tag) } catch { Show-UiError -ErrorObject $_ } })
    $control.CancelButton.Add_Click({ try { Invoke-UiCancelRequest } catch { Show-UiError -ErrorObject $_ } })

    # The language pop-up in the toolbar. Choosing a language puts the whole window into it at once.
    $control.LanguageBox.Add_SelectionChanged({
            try {
                $chosen = $script:UiState.Control.LanguageBox.SelectedItem
                if ($null -ne $chosen) { Invoke-UiLanguageChoice -Language ([string]$chosen.Code) }
            }
            catch { Show-UiError -ErrorObject $_ }
        })

    # The sidebar of the results, and the pop-up button that stands in for it in a
    # narrow window. Choosing a row shows the summary or the checks of that row.
    # The list itself answers the arrow keys and a typed letter.
    $control.SidebarList.Add_SelectionChanged({ try { Invoke-UiFilterChoice -Index ([int]$script:UiState.Control.SidebarList.SelectedIndex) } catch { Show-UiError -ErrorObject $_ } })
    $control.FilterBox.Add_SelectionChanged({ try { Invoke-UiFilterChoice -Index ([int]$script:UiState.Control.FilterBox.SelectedIndex) } catch { Show-UiError -ErrorObject $_ } })
    # The key of the heading 'Checks' gives the focus to the list. It goes on to the chosen row.
    $control.SidebarList.Add_GotFocus({ try { Show-UiFocusedRow -List $script:UiState.Control.SidebarList } catch { Show-UiError -ErrorObject $_ } })
    # A check to look at first, on the summary. Pressing it shows that check.
    foreach ($button in @(Get-UiFirstLookButton)) {
        $button.Add_Click({ try { Show-UiCheck -Id ([string]$args[0].DataContext.Id) } catch { Show-UiError -ErrorObject $_ } })
    }
    $control.ResultList.Add_SelectionChanged({ try { Show-UiResultDetail } catch { Show-UiError -ErrorObject $_ } })
    $control.CopyCountsButton.Add_Click({ try { Copy-UiCount } catch { Show-UiError -ErrorObject $_ } })
    $control.CopyDetailButton.Add_Click({ try { Copy-UiDetail } catch { Show-UiError -ErrorObject $_ } })
    $control.OpenReportButton.Add_Click({ try { Open-UiLocalPath -OutputFolder $script:UiState.OutputPath -Item HtmlReport } catch { Show-UiError -ErrorObject $_ -Context Open } })
    $control.OpenFolderButton.Add_Click({ try { Open-UiLocalPath -OutputFolder $script:UiState.OutputPath -Item Folder } catch { Show-UiError -ErrorObject $_ -Context Open } })
    $control.SaveReportButton.Add_Click({ try { Invoke-UiSaveReport } catch { Show-UiError -ErrorObject $_ } })
    $control.StartAgainButton.Add_Click({ try { Invoke-UiStartAgain } catch { Show-UiError -ErrorObject $_ } })

    $timer = [System.Windows.Threading.DispatcherTimer]::new()
    $timer.Interval = [timespan]::FromMilliseconds(200)
    $timer.Add_Tick({ try { Invoke-UiRunTick } catch { Close-UiRun; Show-UiScreen -Name Start; Show-UiError -ErrorObject $_ } })
    $state.Timer = $timer

    $window = $state.Window
    $window.Add_Loaded({
            try {
                Show-UiLayout
                Show-UiScreen -Name $script:UiState.Screen
                # The launcher's console is minimised, so the app window must come to the front itself.
                $script:UiState.Window.Topmost = $true
                [void]$script:UiState.Window.Activate()
                $script:UiState.Window.Topmost = $false
            }
            catch { Show-UiError -ErrorObject $_ }
        })
    $window.Add_SizeChanged({ try { Show-UiLayout } catch { Show-UiError -ErrorObject $_ } })
    # F1 opens the About sheet. Escape closes what is open on top, and only then
    # asks to cancel a read. See Get-UiKeyAction.
    $window.Add_PreviewKeyDown({
            try {
                if (Invoke-UiKey -Key ([string]$args[1].Key)) { $args[1].Handled = $true }
            }
            catch { Show-UiError -ErrorObject $_ }
        })
    # Closing the window during a read asks first, in the window itself.
    $window.Add_Closing({
            try {
                if (-not (Invoke-UiCloseRequest)) { $args[1].Cancel = $true }
            }
            catch { Show-UiError -ErrorObject $_ }
        })
    $window.Add_Closed({ Close-UiSession })

    # Windows says when high-contrast mode is switched on or off.
    $state.ThemeHandler = [System.ComponentModel.PropertyChangedEventHandler] {
        try {
            if ($null -ne $script:UiState -and [string]$args[1].PropertyName -eq 'HighContrast') { Show-UiTheme }
        }
        catch { Write-Verbose "The colours could not be changed. $($_.Exception.Message)" }
    }
    [System.Windows.SystemParameters]::add_StaticPropertyChanged($state.ThemeHandler)
}

function Invoke-UiKey {
    # Does what a key does in the window. Returns true when the key was used up
    # here, so that it goes no further.
    param([Parameter(Mandatory = $true)][AllowEmptyString()][string]$Key)

    $state = $script:UiState
    $control = $state.Control
    $action = Get-UiKeyAction -Key $Key -AboutOpen ($control.AboutPanel.Visibility -eq 'Visible') -MessageOpen ($control.MessagePanel.Visibility -eq 'Visible') -Screen ([string]$state.Screen) -Running ($null -ne $state.Run)
    switch ($action) {
        'OpenAbout' { Show-UiAbout }
        'CloseAbout' { Hide-UiAbout }
        'CloseMessage' { Hide-UiMessage }
        'RequestCancel' { Invoke-UiCancelRequest }
        default { return $false }
    }
    return $true
}

function Show-UiTheme {
    # Applies the colours. The light palette is in MainWindow.xaml. In high-contrast
    # mode every brush is replaced with a colour that Windows chooses, so that the
    # theme of the person is respected. -HighContrast forces one or the other.
    param([bool]$HighContrast = [bool][System.Windows.SystemParameters]::HighContrast)

    $state = $script:UiState
    $resource = $state.Window.Resources
    $map = Get-UiHighContrastMap
    $system = @{
        Window        = [System.Windows.SystemColors]::WindowBrush
        WindowText    = [System.Windows.SystemColors]::WindowTextBrush
        Highlight     = [System.Windows.SystemColors]::HighlightBrush
        HighlightText = [System.Windows.SystemColors]::HighlightTextBrush
        HotTrack      = [System.Windows.SystemColors]::HotTrackBrush
        GrayText      = [System.Windows.SystemColors]::GrayTextBrush
    }
    $light = $state.LightBrush
    if ($null -eq $light) {
        # Keep the brushes of the light palette, to put them back later.
        $light = @{}
        foreach ($name in $map.Keys) { $light[$name] = $resource[$name] }
        $state.LightBrush = $light
    }
    foreach ($name in $map.Keys) {
        if ($HighContrast) {
            $resource[$name] = $system[[string]$map[$name]]
        }
        else {
            $resource[$name] = $light[$name]
        }
    }
    # The fill of the chosen row of the sidebar cannot be told from the sidebar in
    # high-contrast mode, so the row gets an edge there. See MainWindow.xaml.
    $resource['Edge.Chosen'] = $resource[$(if ($HighContrast) { 'Edge.HighContrast' } else { 'Edge.None' })]
    $state.HighContrast = $HighContrast
}

function Show-UiLayout {
    # Arranges the screens for the size of the window. See Get-UiLayout.
    param()

    $state = $script:UiState
    $control = $state.Control
    $window = $state.Window
    $width = $window.ActualWidth
    if ($width -le 0) { $width = $window.Width }
    $layout = Get-UiLayout -Width $width

    # The start screen is one column that fits the smallest window, so only the
    # results screen has more than one arrangement: with the sidebar at the side,
    # or, in a narrow window, with one line above the list in its place.
    if ([string]$control.Sidebar.Tag -ne [string]$layout.Result) {
        $control.Sidebar.Tag = [string]$layout.Result
    }
    Show-UiRunFit
}

function Show-UiRunFit {
    # Arranges the running screen for the room it has. See Get-UiRunFit. It is
    # called when the size of the window changes and, during a run, with every
    # tick of the timer, because a notice that opens or closes changes the room.
    param()

    $state = $script:UiState
    $control = $state.Control
    if ([string]$state.Screen -ne 'Run' -or $control.RunPanel.Visibility -ne 'Visible') {
        return
    }
    $viewport = [double]$control.RunPanel.ViewportHeight
    if ($viewport -le 0) {
        return
    }
    # Everything on the screen apart from the list, with the space round the list.
    $fixed = [double]$control.RunColumn.ActualHeight - [double]$control.RunStepList.ActualHeight
    $fit = Get-UiRunFit -Viewport $viewport -Fixed $fixed
    if ([string]$control.RunColumn.Tag -ne $fit) {
        $control.RunColumn.Tag = $fit
        $state.Window.UpdateLayout()
        # In a screen that fits, the list scrolls to the step in progress again.
        if ($fit -eq 'Fit' -and $null -ne $state.Run) { Show-UiRunStep }
    }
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
    if ($Name -ne 'Result') {
        $control.HeaderContext.Text = ''
    }
    # The sidebar belongs to the results. The toolbar shows what the screen needs.
    $control.Sidebar.Visibility = $(if ($Name -eq 'Result') { 'Visible' } else { 'Collapsed' })
    $control.Toolbar.Tag = $Name

    # A screen that has just been shown must be laid out before it can take the focus.
    $script:UiState.Window.UpdateLayout()
    if ($Name -eq 'Run') { Show-UiRunFit }
    # A sheet that is open keeps the focus. The screen gets it when the sheet closes.
    if ($control.MessagePanel.Visibility -eq 'Visible' -or $control.AboutPanel.Visibility -eq 'Visible') {
        return
    }
    # On the results screen the focus starts on the summary, so that a screen reader
    # reads it. With a list of checks on screen it starts on the chosen check.
    # On the running screen the focus starts on the words of the step, not on
    # Cancel, so that Enter or Space cannot stop a read by accident. Enter presses
    # 'Read a tenant' on the start screen only. The results screen has no button
    # that Enter presses: Enter in a list must not write a report or open one.
    $control.ReadButton.IsDefault = ($Name -eq 'Start')
    if ($Name -eq 'Result' -and $control.SummaryView.Visibility -ne 'Visible') {
        if ($control.ListArea.Visibility -eq 'Visible') { Show-UiFocusedRow -List $control.ResultList -Always }
        else { [void]$control.SidebarList.Focus() }
        return
    }
    $focus = @{ Start = $control.ReadButton; Run = $control.RunStepText; Result = $control.ResultSummary }
    [void]$focus[$Name].Focus()
}

function Get-UiMessageCover {
    # Everything the sheet of a message covers: the screens, the toolbar and the sidebar.
    param()

    $control = $script:UiState.Control
    return @($control.Sidebar, $control.Toolbar, $control.StartPanel, $control.RunPanel, $control.ResultPanel)
}

function Get-UiAboutCover {
    # Everything the About sheet covers: what a message covers, and a message
    # that is open, because the About sheet lies over that too.
    param()

    return @(Get-UiMessageCover) + @($script:UiState.Control.MessagePanel)
}

function Show-UiCover {
    # Switches off what an open sheet covers, and switches it on again when no
    # sheet covers it, so that no access key, Enter or Escape reaches a control
    # that a sheet hides. Called whenever a sheet opens or closes.
    param()

    $control = $script:UiState.Control
    $about = ($control.AboutPanel.Visibility -eq 'Visible')
    $message = ($control.MessagePanel.Visibility -eq 'Visible')
    foreach ($part in @(Get-UiMessageCover)) { $part.IsEnabled = (-not $about -and -not $message) }
    $control.MessagePanel.IsEnabled = (-not $about)
}

function Show-UiAbout {
    # Opens the About sheet over the window. Everything under it is switched off until
    # it is closed, so that no access key, Enter or Escape reaches a control it hides.
    # A read that is going carries on.
    param()

    $state = $script:UiState
    $control = $state.Control
    if ($control.AboutPanel.Visibility -eq 'Visible') {
        return
    }
    $state.AboutReturnFocus = [System.Windows.Input.Keyboard]::FocusedElement
    $control.AboutPanel.Visibility = 'Visible'
    Show-UiCover
    $control.AboutScroll.ScrollToTop()
    $state.Window.UpdateLayout()
    # The focus starts on Close, which is what Enter and Space then press. A screen
    # reader reads the name of the control with the focus, so the name of Close
    # starts with the title of the sheet and whose app this is.
    [System.Windows.Automation.AutomationProperties]::SetName($control.AboutCloseButton, (Get-UiText -Id 'ui.about.close.full' -Value ([string]$control.AboutTitle.Text)))
    [void]$control.AboutCloseButton.Focus()
}

function Hide-UiAbout {
    # Closes the About sheet and gives the focus back to where it was.
    param()

    $state = $script:UiState
    $control = $state.Control
    if ($control.AboutPanel.Visibility -ne 'Visible') {
        return
    }
    $control.AboutPanel.Visibility = 'Collapsed'
    # With the sheet closed, the button is named by the words on it again.
    [System.Windows.Automation.AutomationProperties]::SetName($control.AboutCloseButton, (Get-UiText -Id 'ui.about.close.name'))
    Show-UiCover
    $back = $state.AboutReturnFocus
    $state.AboutReturnFocus = $null
    $usable = ($null -ne $back -and $null -ne $back.PSObject.Properties['IsVisible'] -and $back.IsVisible -and $back.IsEnabled)
    if ($usable) {
        [void]$back.Focus()
    }
    elseif ($control.MessagePanel.Visibility -eq 'Visible') {
        # A message is open under the About sheet. The focus goes into its sheet.
        [void](Get-UiMessageDefaultButton).Focus()
    }
    else {
        [void]$control.AboutButton.Focus()
    }
}

function Show-UiStart {
    # Goes to the start screen. A new dated folder is suggested, unless the person
    # has chosen a folder of their own that has not been used yet.
    param()

    $state = $script:UiState
    $control = $state.Control
    $box = $control.OutputFolderBox
    $root = Get-UiDefaultOutputRoot
    $next = Get-UiNextOutputFolder -Current ([string]$box.Text) -Suggested ([string]$state.DefaultOutputPath) -Used ([string]$state.OutputPath) -ChosenParent ([string]$state.ChosenParent) -DefaultRoot ([string]$root.Root)
    $state.ChosenParent = [string]$next.ChosenParent
    if ($next.Replace) {
        $state.DefaultRedirected = ([bool]$root.Redirected -and [bool]$next.IsDefault)
        $state.DefaultOutputPath = [string]$next.Path
        $box.Text = $state.DefaultOutputPath
    }

    $control.CopyNote.Visibility = 'Collapsed'
    $state.Copied = ''
    $control.ExamplePanel.Visibility = $(if ((Get-UiExamplePath) -ne '') { 'Visible' } else { 'Collapsed' })
    Show-UiOutputFolder
    $control.StartPanel.ScrollToTop()
    Show-UiScreen -Name Start
}

function Invoke-UiStartAgain {
    # The way back from the results to the start screen. The results leave the
    # window and the files stay where they are. What the person chose on the start
    # screen is kept: the tenant and the options. The line about the remembered
    # tenant is read again. A folder that has just been used is replaced by a new
    # dated one, because a read does not write into a folder that holds a report.
    param()

    $state = $script:UiState
    $control = $state.Control
    Hide-UiMessage -KeepFocus
    # No run is left over at this point, but make sure, so that the next read starts clean.
    if ($null -ne $state.Run) { Close-UiRun }
    $state.Result = @()
    $state.Raw = @()
    $state.SignedOut = @()
    $state.Row = @()
    $state.Document = $null
    $state.SnapshotPath = ''
    $state.Filter = 'Summary'
    $state.Choosing = $true
    try {
        $control.SidebarList.ItemsSource = $null
        $control.FilterBox.ItemsSource = $null
        $control.ResultList.ItemsSource = $null
    }
    finally { $state.Choosing = $false }
    $control.SummaryCounts.ItemsSource = $null
    foreach ($button in @(Get-UiFirstLookButton)) { $button.DataContext = $null }
    $control.DetailEvidenceList.ItemsSource = $null
    $control.DetailPanel.Visibility = 'Hidden'
    $control.CopyDetailNote.Visibility = 'Collapsed'
    $control.ResultSummary.Text = ''
    $control.ResultFirstLook.Text = ''
    $control.ResultTitle.Text = ''
    $control.ResultCount.Text = ''
    $control.TenantName.Text = ''
    $control.TenantDomain.Text = ''
    $control.TenantWhen.Text = ''
    $control.OutputPathText.Text = ''
    $control.SaveTargetNote.Text = ''
    $control.SignedOutNote.Text = ''
    $control.SignedOutNote.Visibility = 'Collapsed'
    Show-UiMemory
    Show-UiOptionSummary
    Show-UiStart
}

function Show-UiMemory {
    # Shows the remembered tenant on the start screen, if there is one: the box is
    # ticked, the Tenant box is filled when it is empty, and a quiet line says which
    # tenant it is. The values were checked when the file was read. They are only
    # ever set as the text of a control.
    param()

    $state = $script:UiState
    $control = $state.Control
    $memory = Get-UiMemory -Folder ([string]$state.MemoryFolder)
    $state.Memory = $memory
    if ($null -eq $memory) {
        $control.MemoryPanel.Visibility = 'Collapsed'
        return
    }
    $control.RememberBox.IsChecked = $true
    if (([string]$control.TenantIdBox.Text).Trim() -eq '') {
        $control.TenantIdBox.Text = [string]$memory.TenantId
    }
    $control.MemoryText.Text = Get-UiMemoryLine -Memory $memory
    $control.MemoryPanel.Visibility = 'Visible'
}

function Invoke-UiRemember {
    # After a read: keeps the tenant, when the box is ticked and the read got as far
    # as knowing the tenant. A folder that cannot be written is said quietly.
    param()

    $state = $script:UiState
    $control = $state.Control
    $control.MemoryNote.Visibility = 'Collapsed'
    $state.MemoryNote = $null
    if ($control.RememberBox.IsChecked -ne $true -or $null -eq $state.Document -or $null -eq $state.Document.tenant) {
        return
    }
    $saved = Save-UiMemory -Folder ([string]$state.MemoryFolder) -TenantId ([string]$state.Document.tenant.id) -DefaultDomain ([string]$state.Document.tenant.defaultDomain) -Account ([string]$state.Document.signedInAs)
    $state.MemoryNote = @{ Reason = [string]$saved.Reason; Forget = $false }
    $note = Get-UiMemoryNote -Reason ([string]$saved.Reason) -Folder ([string]$state.MemoryFolder)
    if ($note -ne '') {
        $control.MemoryNote.Text = $note
        $control.MemoryNote.Visibility = 'Visible'
    }
    if ($saved.Saved) {
        # The Tenant box takes the tenant that was read, so that the next read asks for the same one.
        $control.TenantIdBox.Text = ''
        Show-UiMemory
    }
}

function Invoke-UiForget {
    # The Forget action, and unticking the box. The values in the file are emptied.
    # Nothing is deleted.
    param()

    $state = $script:UiState
    $control = $state.Control
    $old = $state.Memory
    $saved = Save-UiMemory -Folder ([string]$state.MemoryFolder) -Forget
    if ($null -ne $old -and ([string]$control.TenantIdBox.Text).Trim() -eq [string]$old.TenantId) {
        $control.TenantIdBox.Text = ''
    }
    $state.Memory = $null
    $control.RememberBox.IsChecked = $false
    $control.MemoryPanel.Visibility = 'Collapsed'
    $state.MemoryNote = @{ Reason = [string]$saved.Reason; Forget = $true }
    $note = Get-UiMemoryNote -Reason ([string]$saved.Reason) -Forget -Folder ([string]$state.MemoryFolder)
    $control.MemoryNote.Text = $note
    $control.MemoryNote.Visibility = $(if ($note -eq '') { 'Collapsed' } else { 'Visible' })
}

function Show-UiOutputFolder {
    # Shows the chosen folder, and warns when it is copied to OneDrive or is on
    # another computer.
    param()

    $state = $script:UiState
    $control = $state.Control
    $path = ([string]$control.OutputFolderBox.Text).Trim()

    Hide-UiFieldProblem -Field OutputPath

    $warning = Get-UiOutputFolderWarning -Path $path
    $synced = ($warning -ne '')
    $wasShown = ($control.SyncNote.Visibility -eq 'Visible')
    $changed = ($synced -and [string]$control.SyncText.Text -ne $warning)
    if ($synced) { $control.SyncText.Text = $warning }
    $control.SyncNote.Visibility = $(if ($synced) { 'Visible' } else { 'Collapsed' })
    if ($synced -and (-not $wasShown -or $changed)) { Send-UiLiveNote -Element $control.SyncText }
    $showDefaultNote = ($state.DefaultRedirected -and $path -eq $state.DefaultOutputPath -and -not $synced)
    $control.DefaultFolderNote.Visibility = $(if ($showDefaultNote) { 'Visible' } else { 'Collapsed' })
}

function Show-UiPrerequisite {
    # Looks for the two Microsoft modules and shows what was found.
    param([switch]$Announce)

    $script:UiState.Prerequisite = @(Get-UiPrerequisite)
    Show-UiReadyState -Announce:$Announce
}

function Show-UiReadyState {
    # Fills the line about the set-up on the 'Read a tenant' card, and the card with the set-up steps, from what was found last.
    param([switch]$Announce)

    $state = $script:UiState
    $control = $state.Control
    $skipExchange = ($control.SkipExchangeBox.IsChecked -eq $true)
    $readiness = Get-UiReadyState -Prerequisite $state.Prerequisite -SkipExchange:$skipExchange

    $needed = ($readiness.State -eq 'SetupNeeded')
    $shape = 'status.pass'
    if ($needed) { $shape = 'status.warning' }
    $control.ReadyShape.DataContext = [pscustomobject]@{ State = [string]$readiness.State; Shape = (Get-UiShape -Name $shape) }
    $control.ReadyText.Text = [string]$readiness.Text
    $control.SetupIntro.Text = [string]$readiness.Intro
    $control.InstallHelp.Text = [string]$readiness.InstallHelp
    $control.ModuleDetailText.Text = [string]$readiness.Detail
    $control.SetupPanel.Visibility = $(if ($needed) { 'Visible' } else { 'Collapsed' })
    $control.ModuleDetailExpander.Visibility = $(if ($needed) { 'Collapsed' } else { 'Visible' })
    $control.SkipExchangeButton.Visibility = $(if ($readiness.OfferSkip) { 'Visible' } else { 'Collapsed' })

    foreach ($row in $state.Prerequisite) {
        # Said again here, so that it is in the language in use now.
        $status = [string]$row.StatusText
        if ($null -ne $row.PSObject.Properties['MinimumVersion']) { $status = Get-UiModuleStatusText -Row $row }
        $control["$($row.Key)ModuleStatus"].Text = $status
        $control["$($row.Key)InstallCommand"].Text = $row.InstallCommand
        $show = (@($readiness.Missing) -contains $row.Key)
        $control["$($row.Key)InstallPanel"].Visibility = $(if ($show) { 'Visible' } else { 'Collapsed' })
    }
    $control.CopyNote.Visibility = 'Collapsed'
    $state.Copied = ''
    if ($Announce) {
        Send-UiLiveNote -Element $control.ReadyText
    }
}

function Copy-UiText {
    # Puts text on the clipboard, when the person presses a 'Copy' button. This is the
    # only place where the app writes to the clipboard. It copies an install command,
    # which is fixed text, or the detail of one check, which is on the screen
    # already, or the statuses with nothing about the tenant. It never copies without a button press.
    param([Parameter(Mandatory = $true)][string]$Text)

    [System.Windows.Clipboard]::SetText($Text)
}

function Copy-UiInstallCommand {
    # Copies the install command of one module.
    param([Parameter(Mandatory = $true)][ValidateSet('Graph', 'Exchange')][string]$Key)

    $row = @($script:UiState.Prerequisite | Where-Object { $_.Key -eq $Key })[0]
    if ($null -eq $row) {
        return
    }
    Copy-UiText -Text ([string]$row.InstallCommand)
    $script:UiState.Copied = $Key
    $note = $script:UiState.Control.CopyNote
    $note.Text = Get-UiCopiedText -Row $row
    $note.Visibility = 'Visible'
    Send-UiLiveNote -Element $note
}

function Copy-UiDetail {
    # Copies the detail and the evidence of the check that is shown.
    param()

    $control = $script:UiState.Control
    $row = $control.ResultList.SelectedItem
    if ($null -eq $row) {
        return
    }
    Copy-UiText -Text (Get-UiDetailCopyText -Row $row)
    # Said at the far end of the line at the foot, and to a screen reader.
    $control.CopyDetailNote.Visibility = 'Visible'
    Send-UiLiveNote -Element $control.CopyDetailNote
}

function Copy-UiCount {
    # Copies the status of each check, with nothing about the tenant.
    param()

    $state = $script:UiState
    $control = $state.Control
    Copy-UiText -Text (Get-UiCountsCopyText -Result $state.Result -Example:(Test-UiExample -Path ([string]$state.SnapshotPath)))
    $control.CopyDetailNote.Visibility = 'Visible'
    Send-UiLiveNote -Element $control.CopyDetailNote
}

function Select-UiOutputFolder {
    # Lets the person choose the folder the report is saved in.
    param()

    $control = $script:UiState.Control
    $box = $control.OutputFolderBox
    $dialog = [System.Windows.Forms.FolderBrowserDialog]::new()
    try {
        $dialog.Description = Get-UiText -Id 'ui.folder.pick'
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
    [void]$control.BrowseButton.Focus()
}

function Select-UiSnapshotFile {
    # Lets the person choose a saved snapshot. Returns the path, or nothing.
    param()

    $state = $script:UiState
    $dialog = [Microsoft.Win32.OpenFileDialog]::new()
    $dialog.Title = Get-UiText -Id 'ui.snapshot.pick'
    $dialog.Filter = Get-UiSnapshotFilter
    $dialog.CheckFileExists = $true
    # Start where the reports are kept: beside the folder on the start screen, or
    # in the folder the app suggests. Looking there reads no file.
    $chosen = ([string]$state.Control.OutputFolderBox.Text).Trim()
    $beside = Get-UiParentFolder -Path $chosen
    $usual = Join-Path -Path ([string](Get-UiDefaultOutputRoot).Root) -ChildPath 'M365 Checklist Reader'
    $start = Get-UiSnapshotStartFolder -Candidate @($beside, $usual)
    if ($start -ne '') { $dialog.InitialDirectory = $start }
    if ($dialog.ShowDialog($script:UiState.Window) -eq $true) {
        return [string]$dialog.FileName
    }
}

function Get-UiMessageDefaultButton {
    # The button of the open message that Enter presses: the one at the far edge.
    param()

    $control = $script:UiState.Control
    foreach ($button in @($control.MessageAction1, $control.MessageAction2, $control.MessageCloseButton)) {
        if ($button.Visibility -eq 'Visible' -and $button.IsDefault) { return $button }
    }
    return $control.MessageCloseButton
}

function Show-UiMessage {
    # Shows a message or a question as a sheet over the window: what happened and
    # what to do next. Everything under the sheet is switched off until it is
    # closed. The keyboard focus goes to its default button, which reads out the
    # title and the advice, and comes back when the sheet is closed.
    param([Parameter(Mandatory = $true)]$Message)

    $state = $script:UiState
    $control = $state.Control
    $state.Message = $Message
    $level = 'Error'
    if ($null -ne $Message.PSObject.Properties['Level'] -and -not [string]::IsNullOrWhiteSpace([string]$Message.Level)) { $level = [string]$Message.Level }
    $shape = @{ Error = 'status.error'; Warning = 'status.warning'; Info = 'status.info' }[$level]
    $control.MessagePanel.DataContext = [pscustomobject]@{ Level = $level; Shape = (Get-UiShape -Name $shape) }

    $control.MessageDetailText.Text = [string]$Message.Detail
    $control.MessageDetailExpander.IsExpanded = $false
    $control.MessageDetailExpander.Visibility = $(if ([string]::IsNullOrWhiteSpace([string]$Message.Detail)) { 'Collapsed' } else { 'Visible' })

    # The buttons. In the window file they stand from the far edge inwards: the
    # two for an action, then the one that only closes the sheet. So the default
    # button of the message, the last one of Get-UiMessageButton, comes first.
    $action = @()
    if ($null -ne $Message.PSObject.Properties['Action']) { $action = @(Get-ItemList $Message.Action | ForEach-Object { [string]$_ }) }
    $wanted = @(Get-UiMessageButton -Action $action)
    $slot = @($control.MessageAction1, $control.MessageAction2)
    $used = 0
    $control.MessageCloseButton.Visibility = 'Collapsed'
    $control.MessageCloseButton.IsDefault = $false
    foreach ($button in $slot) {
        $button.Tag = ''
        $button.Visibility = 'Collapsed'
        $button.IsDefault = $false
    }
    for ($index = $wanted.Count - 1; $index -ge 0; $index--) {
        $one = $wanted[$index]
        $button = $control.MessageCloseButton
        if ([string]$one.Name -ne 'Close') {
            if ($used -ge $slot.Count) { continue }
            $button = $slot[$used]
            $used++
            $button.Tag = [string]$one.Name
        }
        $button.Visibility = 'Visible'
        $button.IsDefault = [bool]$one.Default
        $button.Style = $state.Window.FindResource($(if ($one.Default) { 'Button.Prominent' } else { 'Button.Plain' }))
    }
    Show-UiMessageText

    $aboutOpen = ($control.AboutPanel.Visibility -eq 'Visible')
    if ($control.MessagePanel.Visibility -ne 'Visible') {
        if ($aboutOpen) {
            # The About sheet lies over this one. When it closes, the focus comes here.
            $state.ReturnFocus = $state.AboutReturnFocus
            $state.AboutReturnFocus = Get-UiMessageDefaultButton
        }
        else {
            $state.ReturnFocus = [System.Windows.Input.Keyboard]::FocusedElement
        }
    }
    $control.MessagePanel.Visibility = 'Visible'
    Show-UiCover
    $control.MessageScroll.ScrollToTop()
    $state.Window.UpdateLayout()
    if ($aboutOpen) {
        # The focus cannot move under the About sheet, so the message is read out from its title.
        Send-UiLiveNote -Element $control.MessageTitle
    }
    else {
        [void](Get-UiMessageDefaultButton).Focus()
    }
}

function Show-UiMessageText {
    # The words of the message that is open: its title, its advice and its buttons.
    param()

    $state = $script:UiState
    $control = $state.Control
    $message = $state.Message
    if ($null -eq $message) {
        return
    }
    $control.MessageTitle.Text = [string]$message.Title
    $control.MessageAdvice.Text = [string]$message.Advice
    $action = @()
    if ($null -ne $message.PSObject.Properties['Action']) { $action = @(Get-ItemList $message.Action | ForEach-Object { [string]$_ }) }
    $spoken = Get-UiText -Id 'text.thenNote' -Value ([string]$message.Title), ([string]$message.Advice)
    foreach ($one in @(Get-UiMessageButton -Action $action)) {
        $button = $control.MessageCloseButton
        foreach ($candidate in @($control.MessageAction1, $control.MessageAction2)) {
            if ([string]$one.Name -ne 'Close' -and [string]$candidate.Tag -eq [string]$one.Name) { $button = $candidate }
        }
        $button.Content = [string]$one.Label
        # A screen reader reads the name of the control with the focus. The focus
        # starts on the default button, so its name starts with the title and the
        # advice. The other buttons are named by the words on them.
        $name = [string]$one.Label
        if ($one.Default) { $name = "$spoken $name" }
        [System.Windows.Automation.AutomationProperties]::SetName($button, $name)
    }
    # The title is a live region: it reads the title and the advice together.
    [System.Windows.Automation.AutomationProperties]::SetName($control.MessageTitle, $spoken)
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
    # Closes the sheet of a message, and switches on again what it covered. The
    # focus goes back to where it was, or to the main control of the screen.
    # With -KeepFocus the caller puts the focus somewhere itself.
    param([switch]$KeepFocus)

    $state = $script:UiState
    $control = $state.Control
    $wasOpen = ($control.MessagePanel.Visibility -eq 'Visible')
    $control.MessagePanel.Visibility = 'Collapsed'
    Show-UiCover
    $state.Message = $null
    $back = $state.ReturnFocus
    $state.ReturnFocus = $null
    if ($wasOpen -and $control.AboutPanel.Visibility -eq 'Visible') {
        # The About sheet is open over the message. It gives the focus back later.
        $state.AboutReturnFocus = $back
        return
    }
    if (-not $wasOpen -or $KeepFocus) {
        return
    }
    $usable = ($null -ne $back -and $null -ne $back.PSObject.Properties['IsVisible'] -and $back.IsVisible -and $back.IsEnabled)
    if ($usable) {
        [void]$back.Focus()
    }
    else {
        Show-UiScreen -Name $state.Screen
    }
}

function Invoke-UiMessageAction {
    # Does what a button on a message offers.
    param([Parameter(Mandatory = $true)][string]$Name)

    $control = $script:UiState.Control
    switch ($Name) {
        'ChooseFile' {
            Hide-UiMessage -KeepFocus
            Invoke-UiOpenSnapshot
        }
        'ChangeFolder' {
            Hide-UiMessage -KeepFocus
            Select-UiOutputFolder
        }
        'CheckAgain' {
            Hide-UiMessage -KeepFocus
            Show-UiPrerequisite -Announce
            [void]$control.ReadButton.Focus()
        }
        'SkipMail' {
            $control.SkipExchangeBox.IsChecked = $true
            Hide-UiMessage -KeepFocus
            Show-UiOptionSummary
            Show-UiReadyState -Announce
            [void]$control.ReadButton.Focus()
        }
        'StopAndClose' {
            Hide-UiMessage
            $script:UiState.CloseWhenStopped = $true
            Invoke-UiCancel
        }
        'StopRead' {
            # The focus goes back to the words of the step, which then say 'Stopping'.
            Hide-UiMessage
            Invoke-UiCancel
        }
        'KeepReading' {
            Hide-UiMessage
        }
        default { throw "Unknown action '$Name'." }
    }
}

function Show-UiError {
    # Shows a failure in plain words. The technical text goes into the Details box,
    # cleaned of anything token-like. No stack trace is shown.
    param(
        $ErrorObject,
        [ValidateSet('Read', 'View', 'Snapshot', 'Open', 'Other')][string]$Context = 'Other'
    )

    $text = Get-UiErrorText -ErrorObject $ErrorObject
    $code = Get-ToolFailureCode -ErrorObject $ErrorObject
    $names = @(Get-FailureTypeName -ErrorObject $ErrorObject)
    Show-UiMessage -Message (ConvertTo-UiErrorMessage -Message $text -Context $Context -Code $code -TypeName $names)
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
        MaxSignIns    = [string]$control.MaxSignInsBox.Text
        DnsServer     = [string]$control.DnsServerBox.Text
        SkipExchange  = ($control.SkipExchangeBox.IsChecked -eq $true)
        SkipDns       = ($control.SkipDnsBox.IsChecked -eq $true)
        Html          = ($control.HtmlBox.IsChecked -eq $true)
        # The older sign-in window for Exchange Online, when its box is ticked.
        OlderExchangeSignIn = ($control.OlderSignInBox.IsChecked -eq $true)
    }
    return ConvertTo-UiRunParameter @option
}

function Get-UiFieldControl {
    # The box and the problem line of one field on the start screen.
    param([Parameter(Mandatory = $true)][string]$Field)

    $control = $script:UiState.Control
    switch ($Field) {
        'OutputPath' { return @{ Box = $control.OutputFolderBox; Problem = $control.OutputFolderError; InOptions = $false } }
        'TenantId' { return @{ Box = $control.TenantIdBox; Problem = $control.TenantIdError; InOptions = $true } }
        'SignInLogDays' { return @{ Box = $control.SignInDaysBox; Problem = $control.SignInDaysError; InOptions = $true } }
        'MaxSignIns' { return @{ Box = $control.MaxSignInsBox; Problem = $control.MaxSignInsError; InOptions = $true } }
        'DnsServer' { return @{ Box = $control.DnsServerBox; Problem = $control.DnsServerError; InOptions = $true } }
    }
}

function Hide-UiFieldProblem {
    # Takes away the problem line of one field, for example when its text changes.
    param([Parameter(Mandatory = $true)][string]$Field)

    $part = Get-UiFieldControl -Field $Field
    if ($null -ne $part) {
        $part.Problem.Visibility = 'Collapsed'
        $part.Problem.Text = ''
        [System.Windows.Automation.AutomationProperties]::SetHelpText($part.Box, '')
    }
}

function Show-UiOptionProblem {
    # Shows each problem under the row of its field, opens the part of the screen
    # that holds the first one and puts the focus on that field.
    param([Parameter(Mandatory = $true)]$Option)

    $control = $script:UiState.Control
    $script:UiState.Issue = @(Get-ItemList $Option.Issue)
    $first = $null
    foreach ($issue in @(Get-ItemList $Option.Issue)) {
        $part = Get-UiFieldControl -Field ([string]$issue.Field)
        if ($null -eq $part) { continue }
        $part.Problem.Text = [string]$issue.Problem
        $part.Problem.Visibility = 'Visible'
        # A screen reader reads the help text of a box when the focus comes to it.
        [System.Windows.Automation.AutomationProperties]::SetHelpText($part.Box, [string]$issue.Problem)
        if ($part.InOptions) { $control.OptionsExpander.IsExpanded = $true }
        if ($null -eq $first) { $first = $part }
    }
    # No sheet for this: the problem is said under the row of its field, the focus
    # goes to the first such field, and a screen reader is told.
    if ($null -ne $first) {
        $script:UiState.Window.UpdateLayout()
        [void]$first.Box.Focus()
        # The problem line sits under the box. Showing it shows the box as well.
        $first.Problem.BringIntoView()
        Send-UiLiveNote -Element $first.Problem
    }
}

function Show-UiOptionSummary {
    # Says, next to the 'Options' heading, which options differ from the defaults.
    param()

    $control = $script:UiState.Control
    $option = @{
        TenantId      = [string]$control.TenantIdBox.Text
        SignInLogDays = [string]$control.SignInDaysBox.Text
        MaxSignIns    = [string]$control.MaxSignInsBox.Text
        DnsServer     = [string]$control.DnsServerBox.Text
        SkipExchange  = ($control.SkipExchangeBox.IsChecked -eq $true)
        SkipDns       = ($control.SkipDnsBox.IsChecked -eq $true)
        Html          = ($control.HtmlBox.IsChecked -eq $true)
        # The older sign-in window for Exchange Online, when its box is ticked.
        OlderExchangeSignIn = ($control.OlderSignInBox.IsChecked -eq $true)
    }
    $summary = Get-UiOptionSummary @option -Remember:($control.RememberBox.IsChecked -eq $true)
    $control.OptionSummaryText.Text = $summary
    [System.Windows.Automation.AutomationProperties]::SetName($control.OptionsExpander, (Get-UiText -Id 'ui.options.fullName' -Value $summary))
}

function Invoke-UiReadTenant {
    # The 'Read a tenant' button. Checks the modules and the options, then starts the read.
    param()

    $state = $script:UiState
    Hide-UiMessage -KeepFocus
    Show-UiPrerequisite
    $skipExchange = ($state.Control.SkipExchangeBox.IsChecked -eq $true)
    $missing = @(Get-UiMissingPrerequisite -Prerequisite $state.Prerequisite -SkipExchange:$skipExchange)
    if ($missing.Count -gt 0) {
        Show-UiMessage -Message (Get-UiMissingModuleMessage -Missing $missing)
        # The steps are on the start screen. Make sure they are in view.
        $state.Control.SetupPanel.BringIntoView()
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

    Hide-UiMessage -KeepFocus
    if ([string]::IsNullOrWhiteSpace($Path)) {
        $Path = [string](Select-UiSnapshotFile)
    }
    if ([string]::IsNullOrWhiteSpace($Path)) {
        [void]$script:UiState.Control.SnapshotButton.Focus()
        return
    }
    # Looking at a snapshot writes nothing, so the folder on the start screen is
    # not needed and is not checked.
    Invoke-UiRun -Mode View -Parameter @{ SnapshotPath = $Path; NoFiles = $true }
}

function Invoke-UiOpenExample {
    # The 'See an Example' button. Opens the made-up tenant as any saved snapshot
    # is opened: nobody signs in, and nothing is written.
    param()

    $path = Get-UiExamplePath
    if ($path -eq '') {
        return
    }
    Invoke-UiOpenSnapshot -Path $path
}

function Invoke-UiSaveReport {
    # The 'Save a report' button, shown for a snapshot that was opened to look at.
    # This is the only way such a snapshot leads to files, and only when asked.
    param()

    $state = $script:UiState
    $path = [string]$state.SnapshotPath
    if ([string]::IsNullOrWhiteSpace($path)) {
        return
    }
    Hide-UiMessage -KeepFocus
    $option = Get-UiRunOption -SnapshotPath $path
    if (-not $option.Valid) {
        # The folder is chosen on the start screen. Go there and say what was wrong.
        # Going there can already put it right, with a new dated folder.
        Invoke-UiStartAgain
        $again = Get-UiRunOption -SnapshotPath $path
        if (-not $again.Valid) {
            Show-UiOptionProblem -Option $again
        }
        else {
            $words = [string]$option.Problem
            $issues = @(Get-ItemList $option.Issue)
            if ($issues.Count -gt 0 -and $null -ne $issues[0].PSObject.Properties['Message']) { $words = $issues[0].Message }
            Show-UiMessage -Message (Get-UiNote -Level Info -Title (Get-Message -Id 'ui.save.notSaved.title') -Advice @($words, (Get-Message -Id 'ui.save.notSaved.advice')))
        }
        return
    }
    Invoke-UiRun -Mode Snapshot -Parameter $option.Parameter
}

function Get-UiFirstLookButton {
    # The rows of 'Look at these first' on the summary, in the order they are shown.
    param()

    $control = $script:UiState.Control
    return @($control.FirstLook1, $control.FirstLook2, $control.FirstLook3, $control.FirstLook4, $control.FirstLook5)
}

function Show-UiFocusedRow {
    # Gives the keyboard focus to the chosen row of a list, so that the arrow keys
    # go on from there. Without -Always it does so only when the focus is on the
    # list itself, as it is after the key of its label was pressed.
    param([Parameter(Mandatory = $true)]$List, [switch]$Always)

    if (-not $Always -and -not ($List.IsKeyboardFocused -or $List.IsFocused)) {
        return
    }
    $index = [int]$List.SelectedIndex
    if ($index -lt 0) {
        return
    }
    $script:UiState.Window.UpdateLayout()
    $row = $List.ItemContainerGenerator.ContainerFromIndex($index)
    if ($null -ne $row) {
        [void]$row.Focus()
    }
}

function Invoke-UiFilterChoice {
    # The person chose a row of the sidebar, or of the pop-up button that stands in
    # for it in a narrow window. -Index is the place of the row.
    param([Parameter(Mandatory = $true)][int]$Index)

    $state = $script:UiState
    if ($state.Choosing -or $Index -lt 0) {
        return
    }
    $rows = @($state.Control.SidebarList.ItemsSource)
    if ($Index -ge $rows.Count) {
        return
    }
    Select-UiFilter -Status ([string]$rows[$Index].Status)
}

function Select-UiFilter {
    # Chooses a row of the sidebar: 'Summary', 'All' or a status. The sidebar and
    # the pop-up button both show the choice, and the screen shows the summary or
    # the checks of that row. A name that is not in the sidebar gives the summary.
    param([Parameter(Mandatory = $true)][AllowEmptyString()][string]$Status)

    $state = $script:UiState
    $control = $state.Control
    $rows = @($control.SidebarList.ItemsSource)
    $at = 0
    for ($index = 0; $index -lt $rows.Count; $index++) {
        if ([string]$rows[$index].Status -eq $Status) { $at = $index }
    }
    $state.Filter = 'Summary'
    if ($rows.Count -gt 0) { $state.Filter = [string]$rows[$at].Status }
    $state.Choosing = $true
    try {
        if ($rows.Count -gt 0) {
            $control.SidebarList.SelectedIndex = $at
            $control.FilterBox.SelectedIndex = $at
        }
    }
    finally { $state.Choosing = $false }
    Show-UiResultView
}

function Show-UiResultView {
    # Shows what the chosen row of the sidebar stands for: the summary, the list of
    # checks with the detail of one, or one sentence when no check has the status.
    # The toolbar says what is shown and how many checks that is.
    param()

    $state = $script:UiState
    $control = $state.Control
    $chosen = @(@($control.SidebarList.ItemsSource) | Where-Object { [string]$_.Status -eq [string]$state.Filter }) | Select-Object -First 1
    if ($null -eq $chosen) {
        return
    }
    $control.ResultTitle.Text = [string]$chosen.Title
    $control.ResultCount.Text = [string]$chosen.CountLine
    [System.Windows.Automation.AutomationProperties]::SetName($control.ResultList, [string]$chosen.Title)

    $summary = ([string]$chosen.Status -eq 'Summary')
    $empty = (-not $summary -and [int]$chosen.Count -eq 0)
    $control.SummaryView.Visibility = $(if ($summary) { 'Visible' } else { 'Collapsed' })
    $control.EmptyListNote.Visibility = $(if ($empty) { 'Visible' } else { 'Collapsed' })
    $control.ListArea.Visibility = $(if ($summary -or $empty) { 'Collapsed' } else { 'Visible' })
    $control.DetailScroll.Visibility = $(if ($summary -or $empty) { 'Collapsed' } else { 'Visible' })
    if ($summary) {
        $state.Choosing = $true
        try { $control.ResultList.ItemsSource = $null }
        finally { $state.Choosing = $false }
        $control.SummaryView.ScrollToTop()
        Show-UiResultDetail
        return
    }
    Show-UiResultList
}

function Show-UiCheck {
    # Shows one check: chooses 'All' in the sidebar and the check in the list, and
    # gives the list the keyboard focus. This is what a row of 'Look at these
    # first' does.
    param([Parameter(Mandatory = $true)][AllowEmptyString()][string]$Id)

    $control = $script:UiState.Control
    Select-UiFilter -Status All
    $rows = @($control.ResultList.ItemsSource)
    for ($index = 0; $index -lt $rows.Count; $index++) {
        if ([string]$rows[$index].Id -eq $Id) {
            $control.ResultList.SelectedIndex = $index
            $control.ResultList.ScrollIntoView($rows[$index])
        }
    }
    Show-UiFocusedRow -List $control.ResultList -Always
}
function Show-UiResult {
    # Shows the results screen. After a read, the results come from the file the
    # tool has just written. For a snapshot that was opened to look at, they come
    # from -Document, and nothing has been written.
    param(
        [string]$OutputPath = '',
        $Document = $null,
        [string]$SnapshotPath = '',
        [string[]]$SignedOut = @(),
        # This run wrote report.html. Without it the report is not offered, even if
        # the folder holds a report.html, because that file is from an earlier run.
        [switch]$WroteReport
    )

    $state = $script:UiState
    $control = $state.Control
    $viewOnly = ($null -ne $Document)
    # The example is only looked at. A report of it could be taken for a real one.
    $canSave = ($viewOnly -and -not (Test-UiExample -Path $SnapshotPath))
    if ($viewOnly) {
        # Through JSON and back, so that the screen shows what results.json would hold.
        $document = ConvertFrom-Json -InputObject (ConvertTo-Json -InputObject $Document -Depth $script:ResultJsonDepth)
        $OutputPath = ''
    }
    else {
        $document = Get-UiResultDocument -OutputPath $OutputPath
    }

    $state.OutputPath = $OutputPath
    $state.SnapshotPath = $(if ($viewOnly) { $SnapshotPath } else { '' })
    $state.Document = $document
    # The results as they were read. The screen is worded from these.
    $state.Raw = @(Get-ItemList $document.results)
    $state.SignedOut = @($SignedOut)

    # One button of the toolbar is the main action, and never two. For a snapshot
    # that was opened to look at it is 'Save a Report...': there is no folder yet,
    # and saving is a choice. After a read or a save it is 'Open the Report'.
    # With no HTML report, opening the folder is the main action.
    $hasReport = (Test-UiReportOffered -OutputPath $OutputPath -WroteReport:$WroteReport)
    $control.OpenReportButton.Visibility = $(if ($hasReport) { 'Visible' } else { 'Collapsed' })
    $control.OpenFolderButton.Style = $state.Window.FindResource($(if ($hasReport) { 'Button.Plain.Small' } else { 'Button.Prominent.Small' }))
    $control.OpenFolderButton.Visibility = $(if ($viewOnly) { 'Collapsed' } else { 'Visible' })
    $control.SaveReportButton.Visibility = $(if ($canSave) { 'Visible' } else { 'Collapsed' })
    $control.SaveTargetNote.Visibility = $(if ($canSave) { 'Visible' } else { 'Collapsed' })
    # A lock for a snapshot that was only opened. A folder for results that were saved.
    $control.PathLock.Visibility = $(if ($viewOnly) { 'Visible' } else { 'Collapsed' })
    $control.PathFolder.Visibility = $(if ($viewOnly) { 'Collapsed' } else { 'Visible' })

    Show-UiResultWord -First
    Show-UiScreen -Name Result
    $control.HeaderContext.Text = Get-UiResultHeading -Document $document
}

function Show-UiResultWord {
    # Puts the results that are open into the words of the language in use: the
    # sidebar, the summary, the list and the line at the foot. The words come from
    # the messages the results hold, never from reading their text. -First is for
    # results that have just arrived: the screen then shows the summary. Without
    # it the chosen row of the sidebar and the chosen check stay as they are.
    param([switch]$First)

    $state = $script:UiState
    $control = $state.Control
    if ($null -eq $state.Document) {
        return
    }
    $viewOnly = ([string]$state.SnapshotPath -ne '')
    $state.Result = @(ConvertTo-LocalResult -Result $state.Raw)
    $state.Row = @(ConvertTo-UiResultRow -Result $state.Result)

    # The summary: the sentence, the number of checks for each status that has
    # any, and the checks to look at first, in the same order as the report.
    $control.ResultSummary.Text = Get-UiSummarySentence -Result $state.Result
    # The example says that it is made up: above the summary, in the name of the
    # summary, where the focus starts, and in the line at the foot of every view.
    $example = Test-UiExample -Path ([string]$state.SnapshotPath)
    $control.ExampleNote.Visibility = $(if ($example) { 'Visible' } else { 'Collapsed' })
    $control.PrivateNote.Visibility = $(if ($example) { 'Collapsed' } else { 'Visible' })
    $spoken = ''
    if ($example) { $spoken = Get-UiText -Id 'text.join2' -Value (Get-UiText -Id 'ui.example.note'), ([string]$control.ResultSummary.Text) }
    [System.Windows.Automation.AutomationProperties]::SetName($control.ResultSummary, $spoken)
    $sidebar = @(Get-UiSidebarRow -Result $state.Result)
    $control.SummaryCounts.ItemsSource = @($sidebar | Where-Object { [string]$_.Section -ne '' -and [string]$_.Status -ne 'All' -and [int]$_.Count -gt 0 })
    $firstRow = @(Get-UiListRow -Row $state.Row -Result $state.Result -Status All | Where-Object { $_.First })
    $button = @(Get-UiFirstLookButton)
    for ($index = 0; $index -lt $button.Count; $index++) {
        if ($index -lt $firstRow.Count) {
            $button[$index].DataContext = $firstRow[$index]
            $button[$index].Visibility = 'Visible'
        }
        else {
            $button[$index].DataContext = $null
            $button[$index].Visibility = 'Collapsed'
        }
    }
    $control.FirstLookSection.Visibility = $(if ($firstRow.Count -gt 0) { 'Visible' } else { 'Collapsed' })
    # The same order in one sentence. It is shown when there is no check to look at
    # first, and it then says what is left to do by hand.
    $firstLook = ConvertTo-UiShownText -Text (Get-AttentionOrderText -Result $state.Result)
    $control.ResultFirstLook.Text = $firstLook
    $control.ResultFirstLook.Visibility = $(if ($firstLook -eq '' -or $firstRow.Count -gt 0) { 'Collapsed' } else { 'Visible' })

    $control.OutputPathText.Text = Get-UiSavedText -OutputPath ([string]$state.OutputPath) -SnapshotPath ([string]$state.SnapshotPath)
    $signedOutText = Get-UiSignedOutText -Service $state.SignedOut
    $control.SignedOutNote.Text = $signedOutText
    $control.SignedOutNote.Visibility = $(if ($signedOutText -eq '') { 'Collapsed' } else { 'Visible' })
    $control.SaveTargetNote.Text = $(if ($viewOnly) { Get-UiSaveTargetText -Folder ([string]$control.OutputFolderBox.Text).Trim() } else { '' })

    # Which tenant the results are for: three lines in the sidebar, and one line
    # above the list in a narrow window.
    $tenant = Get-UiResultTenant -Document $state.Document
    $control.TenantName.Text = [string]$tenant.Name
    $control.TenantDomain.Text = [string]$tenant.Domain
    $control.TenantDomain.Visibility = $(if ([string]$tenant.Domain -eq '') { 'Collapsed' } else { 'Visible' })
    $control.TenantWhen.Text = [string]$tenant.When
    if ($state.Screen -eq 'Result') {
        $control.HeaderContext.Text = Get-UiResultHeading -Document $state.Document
    }

    # The sidebar, and the pop-up button that stands in for it. The chosen row and
    # the chosen check are found again by what they are, not by their words.
    $chosen = ''
    if (-not $First -and $null -ne $control.ResultList.SelectedItem) { $chosen = [string]$control.ResultList.SelectedItem.Id }
    $filter = 'Summary'
    if (-not $First) { $filter = [string]$state.Filter }
    $state.Choosing = $true
    try {
        $list = [System.Collections.ArrayList]::new()
        foreach ($row in $sidebar) { [void]$list.Add($row) }
        $control.SidebarList.ItemsSource = $list
        $view = [System.Windows.Data.CollectionViewSource]::GetDefaultView($list)
        $view.GroupDescriptions.Clear()
        $view.GroupDescriptions.Add([System.Windows.Data.PropertyGroupDescription]::new('Section'))
        $control.FilterBox.ItemsSource = $sidebar
    }
    finally { $state.Choosing = $false }
    Select-UiFilter -Status $filter
    if ($chosen -ne '') {
        $index = 0
        foreach ($row in @($control.ResultList.ItemsSource)) {
            if ([string]$row.Id -eq $chosen) { $control.ResultList.SelectedIndex = $index }
            $index++
        }
    }
}

function Show-UiResultList {
    # Fills the list with the checks of the chosen row of the sidebar, under their
    # headings, and chooses the first one, so that the detail is never empty.
    param()

    $state = $script:UiState
    $control = $state.Control
    $rows = @(Get-UiListRow -Row $state.Row -Result $state.Result -Status ([string]$state.Filter))

    $list = [System.Collections.ArrayList]::new()
    foreach ($row in $rows) { [void]$list.Add($row) }
    $control.ResultList.ItemsSource = $list
    $view = [System.Windows.Data.CollectionViewSource]::GetDefaultView($list)
    $view.GroupDescriptions.Clear()
    $view.GroupDescriptions.Add([System.Windows.Data.PropertyGroupDescription]::new('Section'))

    if ($rows.Count -gt 0) {
        $control.ResultList.SelectedIndex = 0
    }
    Show-UiResultDetail
}
function Show-UiResultDetail {
    # Shows the check that is selected in the list. A part with nothing to say is left out.
    param()

    $control = $script:UiState.Control
    if ($script:UiState.Choosing) {
        return
    }
    $row = $control.ResultList.SelectedItem
    $control.CopyDetailNote.Visibility = 'Collapsed'
    # Copy copies the check that is shown. With none shown it is switched off,
    # and its help text says why.
    $control.CopyDetailButton.IsEnabled = ($null -ne $row)
    if ($null -eq $row) {
        $control.DetailPanel.Visibility = 'Hidden'
        return
    }
    $control.DetailPanel.Visibility = 'Visible'
    $control.DetailContext.Text = [string]$row.Context
    $control.DetailTitle.Text = [string]$row.Title
    $control.DetailStatus.Content = $row
    $control.DetailText.Text = [string]$row.Finding
    $control.DetailNext.Text = [string]$row.NextStep
    $control.DetailNextSection.Visibility = $(if ([string]$row.NextStep -ne '') { 'Visible' } else { 'Collapsed' })
    $control.DetailConfirm.Text = [string]$row.ToConfirm
    $control.DetailConfirmSection.Visibility = $(if ([string]$row.ToConfirm -ne '') { 'Visible' } else { 'Collapsed' })
    $evidence = @(Get-UiEvidenceView -Evidence @(Get-ItemList $row.Evidence))
    $control.DetailEvidenceList.ItemsSource = $evidence
    $control.DetailEvidenceSection.Visibility = $(if ($evidence.Count -gt 0) { 'Visible' } else { 'Collapsed' })
    $control.DetailMethod.Text = [string]$row.Method
    $control.DetailCis.Text = [string]$row.CisReference
    $control.DetailCis.Visibility = $(if ([string]$row.CisReference -ne '') { 'Visible' } else { 'Collapsed' })
    $control.DetailLicence.Text = [string]$row.Licence
    $control.DetailLicence.Visibility = $(if ([string]$row.Licence -ne '') { 'Visible' } else { 'Collapsed' })
    $control.DetailScroll.ScrollToTop()
}

function Invoke-UiCloseRequest {
    # Runs when the window is asked to close. Returns true when it may close.
    # During a read it asks first, in the window itself, and then stops the read.
    param()

    $state = $script:UiState
    if ($null -eq $state -or $null -eq $state.Run) {
        return $true
    }
    if (-not $state.CloseWhenStopped) {
        Show-UiMessage -Message (Get-UiQuestion -Kind CloseDuringRead)
    }
    return $false
}

function Close-UiSession {
    # Runs when the window has closed. Stops the timer and any read that is still going.
    param()

    $state = $script:UiState
    if ($null -eq $state) {
        return
    }
    if ($null -ne $state.ThemeHandler) {
        [System.Windows.SystemParameters]::remove_StaticPropertyChanged($state.ThemeHandler)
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
    # The language that was in use before the window opened is in use again.
    if (-not [string]::IsNullOrEmpty([string]$state.LanguageBefore)) {
        $script:Language = [string]$state.LanguageBefore
    }
    $script:UiState = $null
}

function Get-UiCopiedText {
    # What the set-up card says after the command of a module was copied.
    param([Parameter(Mandatory = $true)]$Row)

    return (Get-UiText -Id 'ui.setup.copied' -Value (ConvertTo-LtrValue -Text ([string]$Row.Name)), (ConvertTo-LtrValue -Text (Get-UiShellName)))
}

function Invoke-UiLanguageChoice {
    # The person chose a language in the picker. The whole window changes to it at
    # once, and the choice is kept for the next time. A folder that cannot be
    # written does not stop anything: the choice then lasts until the window closes.
    param([Parameter(Mandatory = $true)][AllowEmptyString()][string]$Language)

    $state = $script:UiState
    if ($Language -eq [string]$state.Language -or @(Get-UiLanguageChoice | ForEach-Object { [string]$_.Code }) -cnotcontains $Language) {
        return
    }
    Show-UiLanguage -Language $Language
    [void](Save-UiSetting -Folder ([string]$state.MemoryFolder) -Language $Language)
}

function Show-UiLanguage {
    # Puts the whole window into one language, at once: the words of
    # MainWindow.xaml, the words the code has put on the screen, the direction of
    # the window and the language picker. The reports of the next run are in this
    # language too. A language that is not on offer gives English.
    param([Parameter(Mandatory = $true)][AllowEmptyString()][string]$Language)

    $state = $script:UiState
    $control = $state.Control
    $choice = @(Get-UiLanguageChoice)
    $code = 'en'
    if (@($choice | ForEach-Object { [string]$_.Code }) -ccontains $Language) { $code = $Language }
    $state.Language = $code
    $script:Language = $code

    # Every text of MainWindow.xaml is a resource named by the ID of its entry.
    $resource = $state.Window.Resources
    foreach ($id in @($state.WordId)) {
        $resource[$id] = Get-UiText -Id $id
    }
    $rightToLeft = ([string](Get-LanguageInfo -Language $code).Direction -eq 'rtl')
    $state.Window.FlowDirection = $(if ($rightToLeft) { 'RightToLeft' } else { 'LeftToRight' })

    # The pop-up names each language in its own words. It is shown when there is
    # more than one language to choose from.
    $box = $control.LanguageBox
    if ($null -eq $box.ItemsSource) { $box.ItemsSource = $choice }
    $at = 0
    for ($index = 0; $index -lt $choice.Count; $index++) {
        if ([string]$choice[$index].Code -ceq $code) { $at = $index }
    }
    $box.SelectedIndex = $at
    $box.Visibility = $(if ($choice.Count -gt 1) { 'Visible' } else { 'Collapsed' })

    Show-UiWord
}

function Show-UiWord {
    # Says again, in the language in use, everything the code has put on the
    # screen. Nothing is read from the text that is shown: each line is made again
    # from what it is about.
    param()

    $state = $script:UiState
    $control = $state.Control

    $control.VersionText.Text = Get-UiText -Id 'ui.version' -Value (ConvertTo-LtrValue -Text ([string]$script:ToolVersion))
    $about = Get-UiAbout
    $control.AboutTitle.Text = [string]$about.Title
    $control.AboutOwner.Text = [string]$about.Owner
    $control.AboutList.ItemsSource = @($about.Row)
    $control.AboutNote.Text = [string]$about.Note
    if ($control.AboutPanel.Visibility -eq 'Visible') {
        [System.Windows.Automation.AutomationProperties]::SetName($control.AboutCloseButton, (Get-UiText -Id 'ui.about.close.full' -Value ([string]$about.Title)))
    }

    # The start screen.
    $copied = [string]$state.Copied
    Show-UiReadyState
    if ($copied -ne '') {
        $row = @($state.Prerequisite | Where-Object { [string]$_.Key -eq $copied }) | Select-Object -First 1
        if ($null -ne $row) {
            $state.Copied = $copied
            $control.CopyNote.Text = Get-UiCopiedText -Row $row
            $control.CopyNote.Visibility = 'Visible'
        }
    }
    Show-UiOptionSummary
    if ($null -ne $state.Memory) {
        $control.MemoryText.Text = Get-UiMemoryLine -Memory $state.Memory
    }
    if ($null -ne $state.MemoryNote -and $control.MemoryNote.Visibility -eq 'Visible') {
        $control.MemoryNote.Text = Get-UiMemoryNote -Reason ([string]$state.MemoryNote.Reason) -Forget:([bool]$state.MemoryNote.Forget) -Folder ([string]$state.MemoryFolder)
    }
    if ($control.SyncNote.Visibility -eq 'Visible') {
        $control.SyncText.Text = Get-UiOutputFolderWarning -Path ([string]$control.OutputFolderBox.Text).Trim()
    }
    foreach ($issue in @($state.Issue)) {
        $part = Get-UiFieldControl -Field ([string]$issue.Field)
        if ($null -eq $part -or $part.Problem.Visibility -ne 'Visible' -or $null -eq $issue.PSObject.Properties['Message']) { continue }
        $part.Problem.Text = ConvertTo-UiShownText -Text (ConvertTo-MessageText -Message $issue.Message)
        [System.Windows.Automation.AutomationProperties]::SetHelpText($part.Box, [string]$part.Problem.Text)
    }

    # A read that is going, and results that are open.
    if ($null -ne $state.Run) {
        Show-UiRunText
        Show-UiRunStep
    }
    Show-UiResultWord

    # The message that is open.
    $message = $state.Message
    if ($null -ne $message) {
        $kind = ''
        if ($null -ne $message.PSObject.Properties['Kind']) { $kind = [string]$message.Kind }
        $again = $null
        if ($kind -eq 'ResultNotice') {
            $again = Get-UiResultNotice -Result $state.Result
        }
        elseif ($null -ne $message.PSObject.Properties['Words']) {
            $again = Get-UiNote -Kind $kind -Level ([string]$message.Level) -Title $message.Words.Title -Advice $message.Words.Advice -Detail ([string]$message.Detail) -Action @(Get-ItemList $message.Action | ForEach-Object { [string]$_ })
        }
        if ($null -ne $again) {
            $state.Message = $again
            Show-UiMessageText
        }
    }
}
