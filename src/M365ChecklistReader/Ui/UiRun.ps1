# The slow work of the app: reading a tenant, or evaluating a saved snapshot.
# It runs in a second runspace, on its own thread, so that the window stays responsive.
# A timer on the window's thread looks at the run five times a second and shows its
# progress. The other thread never touches the window.

# What the second runspace runs. It is the same command a person would type.
# Sign-in is done by the Microsoft modules, in their own window. Nothing here sees a
# password or a token. For a read, the parameters hold -SignOut, so the command ends
# the sessions it opened when it finishes, fails or is stopped. To look at a saved
# snapshot, the parameters hold -NoFiles, and the command writes nothing.
$script:UiWorkerScript = {
    param([string]$ManifestPath, [hashtable]$Parameter)

    Import-Module -Name $ManifestPath -ErrorAction Stop
    Invoke-M365ChecklistReader @Parameter -InformationAction Continue
}

function Invoke-UiRun {
    # Starts a run and shows the running screen. 'Read' reads a tenant. 'View'
    # evaluates a saved snapshot to show it, and writes nothing. 'Snapshot' writes
    # the report of a saved snapshot, when the person has asked for that.
    param(
        [Parameter(Mandatory = $true)][ValidateSet('Read', 'View', 'Snapshot')][string]$Mode,
        [Parameter(Mandatory = $true)][hashtable]$Parameter
    )

    $state = $script:UiState
    if ($null -ne $state.Run) {
        return
    }
    $control = $state.Control

    # One runspace is kept for the life of the window. A runspace that is busy or
    # broken is left alone and a new one is made.
    $runspace = $state.Runspace
    if ($null -eq $runspace -or [string]$runspace.RunspaceStateInfo.State -ne 'Opened' -or [string]$runspace.RunspaceAvailability -ne 'Available') {
        $runspace = [runspacefactory]::CreateRunspace()
        $runspace.ApartmentState = 'STA'
        $runspace.ThreadOptions = 'ReuseThread'
        $runspace.Open()
        $state.Runspace = $runspace
    }

    # The run words its results and its reports in the language of the window.
    $Parameter = @{} + $Parameter
    $Parameter['Language'] = [string]$state.Language

    $manifest = Join-Path -Path $script:ModuleRoot -ChildPath 'M365ChecklistReader.psd1'
    $shell = [powershell]::Create()
    $shell.Runspace = $runspace
    [void]$shell.AddScript($script:UiWorkerScript.ToString()).AddArgument($manifest).AddArgument($Parameter)

    # The steps are known before the run starts, so that the screen can count them.
    $plan = @(Get-StepPlan -SkipExchange:([bool]$Parameter.SkipExchange) -SkipDns:([bool]$Parameter.SkipDns) -FromSnapshot:($Mode -ne 'Read') -NoFiles:($Mode -eq 'View'))

    $control.RunElapsedText.Text = ''
    $control.RunNotice.Visibility = 'Collapsed'
    $control.CancelButton.IsEnabled = $true
    $control.RunStepText.Text = Get-UiText -Id 'ui.run.starting'

    $state.CloseWhenStopped = $false
    $state.Run = @{
        PowerShell       = $shell
        Handle           = $null
        Mode             = $Mode
        OutputPath       = [string]$Parameter.OutputPath
        SnapshotPath     = [string]$Parameter.SnapshotPath
        # Whether this run was asked to write report.html.
        Html             = ($Parameter.Html -eq $true)
        InformationIndex = 0
        WarningIndex     = 0
        Plan             = $plan
        # The language the read was started in. Its steps arrive in those words.
        Language         = [string]$script:Language
        CurrentIndex     = -1
        # The code of the lasting notice, when the read has sent one.
        Notice           = ''
        Note             = @{}
        NotRun           = @()
        CancelRequested  = $false
        CancelTime       = $null
        Started          = Get-Date
    }
    Show-UiRunText
    Show-UiRunStep
    $state.Run.Handle = $shell.BeginInvoke()
    $state.Timer.Start()
    $control.RunPanel.ScrollToTop()
    Show-UiScreen -Name Run
}

function Show-UiRunText {
    # The fixed words of the running screen, for the kind of run that is going.
    # Called when a run starts, and again when the language changes.
    param()

    $state = $script:UiState
    $run = $state.Run
    if ($null -eq $run) {
        return
    }
    $control = $state.Control
    $mode = [string]$run.Mode
    $control.RunTitle.Text = Get-UiText -Id "ui.run.title.$mode"
    $control.RunHelp.Text = Get-UiText -Id "ui.run.help.$mode"
    $control.CancelNote.Text = Get-UiText -Id "ui.run.cancelNote.$mode"
    $control.SignInCardText.Text = Get-UiSignInCardText -Plan $run.Plan
    if ($run.CancelRequested) {
        $control.CancelButton.Content = Get-UiText -Id 'ui.run.stopping'
        $control.RunStepText.Text = Get-UiText -Id 'ui.run.stoppingText'
    }
    else {
        $control.CancelButton.Content = Get-UiText -Id 'ui.run.cancel'
    }
    if ([string]$run.Notice -ne '') {
        $notice = Get-UiRunNotice -Code ([string]$run.Notice)
        $control.RunNoticeTitle.Text = [string]$notice.Title
        $control.RunNoticeText.Text = [string]$notice.Text
        $control.RunNoticeMoreText.Text = [string]$notice.More
        [System.Windows.Automation.AutomationProperties]::SetName($control.RunNoticeTitle, (Get-UiText -Id 'text.thenNote' -Value ([string]$notice.Title), ([string]$notice.Text)))
    }
}

function Show-UiRunStep {
    # Draws the list of steps, the count and the bar from the state of the run.
    param([switch]$Announce)

    $state = $script:UiState
    $run = $state.Run
    $control = $state.Control
    # The steps in the words of the language in use now.
    $plan = @($run.Plan | ForEach-Object { [pscustomobject]@{ Key = [string]$_.Key; Text = (Get-UiStepText -Step $_); SignIn = [bool]$_.SignIn } })
    $current = [int]$run.CurrentIndex
    $animate = [bool][System.Windows.SystemParameters]::ClientAreaAnimation -and -not $run.CancelRequested

    $rows = @(Get-UiStepRow -Plan $plan -CurrentIndex $current -Note $run.Note -NotRun $run.NotRun -Animate:$animate)
    $control.RunStepList.ItemsSource = $rows
    $control.RunProgress.Maximum = [System.Math]::Max(1, $plan.Count)
    $control.RunProgress.Value = [System.Math]::Max(0, $current)
    # The number of steps is known before a run starts, so the bar has a length.
    # Only a run with no plan shows a bar of no length, which breathes when
    # Windows allows animation.
    $unknown = ($plan.Count -eq 0)
    $control.RunProgress.IsIndeterminate = $unknown
    $control.RunProgress.Tag = $(if ($unknown -and [bool][System.Windows.SystemParameters]::ClientAreaAnimation) { 'Pulse' } else { '' })

    $expectSignIn = ($run.Mode -eq 'Read' -and -not $run.CancelRequested -and (Test-UiSignInExpected -Plan $plan -CurrentIndex $current))
    $control.SignInCard.Visibility = $(if ($expectSignIn) { 'Visible' } else { 'Collapsed' })

    if ($current -ge 0 -and $current -lt $rows.Count) {
        $control.RunStepCount.Text = Get-UiText -Id 'ui.step.count' -Value ($current + 1), $plan.Count
        # The list scrolls to the step in progress. On a page that scrolls the list does
        # not scroll, and the screen stays where the person put it.
        if ([string]$control.RunColumn.Tag -ne 'Page') { $control.RunStepList.ScrollIntoView($rows[$current]) }
        if (-not $run.CancelRequested) {
            $control.RunStepText.Text = [string]$rows[$current].Text
        }
    }
    else {
        $control.RunStepCount.Text = Get-UiText -Id 'ui.step.total' -Value $plan.Count -Count $plan.Count
    }
    [System.Windows.Automation.AutomationProperties]::SetHelpText($control.RunProgress, [string]$control.RunStepCount.Text)
    if ($Announce -and -not $run.CancelRequested) {
        # Said once for each step, not for each tick of the clock.
        Send-UiLiveNote -Element $control.RunStepText
    }
}

function Add-UiRunStep {
    # A step has started. Finds it in the plan and moves the run on to it. Steps of
    # the plan that were passed over are marked as not read.
    param([Parameter(Mandatory = $true)][AllowEmptyString()][string]$Text)

    $run = $script:UiState.Run
    $plan = @($run.Plan)
    $found = -1
    for ($index = [int]$run.CurrentIndex + 1; $index -lt $plan.Count; $index++) {
        if ((Get-UiStepText -Step $plan[$index] -Language ([string]$run.Language)) -eq $Text) {
            $found = $index
            break
        }
    }
    if ($found -lt 0) {
        return
    }
    for ($index = [int]$run.CurrentIndex + 1; $index -lt $found; $index++) {
        $run.NotRun = @($run.NotRun) + $index
    }
    $run.CurrentIndex = $found
    Show-UiRunStep -Announce
}

function Add-UiRunNote {
    # Something about the step in progress could not be read. The step says so.
    param([Parameter(Mandatory = $true)][AllowEmptyString()][string]$Text)

    $run = $script:UiState.Run
    $index = [int]$run.CurrentIndex
    if ($index -lt 0 -or [string]::IsNullOrWhiteSpace($Text)) {
        return
    }
    if ($run.Note.ContainsKey($index)) {
        if (([string]$run.Note[$index]).Contains($Text)) { return }
        $run.Note[$index] = "$($run.Note[$index]) $Text"
    }
    else {
        $run.Note[$index] = $Text
    }
    Show-UiRunStep
}

function Show-UiRunNotice {
    # The read has sent something the person should know at once. It is shown
    # above the steps and stays there until the run ends. The first one stays.
    param([Parameter(Mandatory = $true)][AllowEmptyString()][string]$Code)

    $state = $script:UiState
    $run = $state.Run
    if ($null -eq $run -or [string]::IsNullOrWhiteSpace($Code) -or [string]$run.Notice -ne '') {
        return
    }
    $control = $state.Control
    $notice = Get-UiRunNotice -Code $Code
    $run.Notice = [string]$notice.Code
    $control.RunNoticeTitle.Text = [string]$notice.Title
    $control.RunNoticeText.Text = [string]$notice.Text
    $control.RunNoticeMoreText.Text = [string]$notice.More
    $control.RunNoticeMore.IsExpanded = $false
    $control.RunNoticeMore.Visibility = $(if ([string]$notice.More -eq '') { 'Collapsed' } else { 'Visible' })
    [System.Windows.Automation.AutomationProperties]::SetName($control.RunNoticeTitle, (Get-UiText -Id 'text.thenNote' -Value ([string]$notice.Title), ([string]$notice.Text)))
    $control.RunNotice.Visibility = 'Visible'
    $control.RunPanel.ScrollToTop()
    Send-UiLiveNote -Element $control.RunNoticeTitle
}

function Invoke-UiRunTick {
    # Runs on the window's thread, from the timer. Shows new steps and notes, and
    # finishes the run when the other thread has ended.
    param()

    $state = $script:UiState
    if ($null -eq $state -or $null -eq $state.Run) {
        return
    }
    $run = $state.Run
    $control = $state.Control
    $streams = $run.PowerShell.Streams

    while ($run.InformationIndex -lt $streams.Information.Count) {
        $record = $streams.Information[$run.InformationIndex]
        $run.InformationIndex++
        if (@($record.Tags) -contains $script:StepNoteTag) {
            Add-UiRunStep -Text ([string]$record.MessageData)
        }
        elseif (@($record.Tags) -contains $script:StepNoticeTag) {
            Show-UiRunNotice -Code ([string]$record.MessageData)
        }
        elseif (@($record.Tags) -contains $script:StepProblemTag) {
            Add-UiRunNote -Text (ConvertTo-SafeMessage -Text ([string]$record.MessageData) -MaxLength 300)
        }
    }
    while ($run.WarningIndex -lt $streams.Warning.Count) {
        $record = $streams.Warning[$run.WarningIndex]
        $run.WarningIndex++
        Add-UiRunNote -Text (ConvertTo-SafeMessage -Text ([string]$record.Message) -MaxLength 300)
    }
    $control.RunElapsedText.Text = Get-UiElapsedText -Elapsed ((Get-Date) - $run.Started)
    Show-UiRunFit

    # A read that will not stop is left behind after a while. When the window is
    # waiting to close, the wait is short.
    $patience = 20
    if ($state.CloseWhenStopped) { $patience = 5 }
    if ($run.Handle.IsCompleted) {
        Complete-UiRun
    }
    elseif ($run.CancelRequested -and ((Get-Date) - $run.CancelTime).TotalSeconds -gt $patience) {
        # The other thread is stuck, most likely in a sign-in window. Leave it and its runspace behind.
        Close-UiRun -Abandon
        if ($state.CloseWhenStopped) {
            $state.Window.Close()
            return
        }
        Show-UiScreen -Name Start
        Show-UiMessage -Message (Get-UiNote -Level Warning -Title (Get-Message -Id 'ui.cancel.stuck.title') -Advice (Get-Message -Id 'ui.cancel.stuck.advice'))
    }
}

function Complete-UiRun {
    # The other thread has ended. Shows the results, or says what went wrong.
    param()

    $state = $script:UiState
    $run = $state.Run
    $failure = $null
    $output = @()
    try {
        $output = @($run.PowerShell.EndInvoke($run.Handle))
    }
    catch {
        $failure = $_
    }

    $mode = [string]$run.Mode
    $cancelled = [bool]$run.CancelRequested
    $outputPath = [string]$run.OutputPath
    $wroteReport = ($run.Html -eq $true)
    $snapshotPath = [string]$run.SnapshotPath
    $document = $null
    $signedOut = @()
    foreach ($item in $output) {
        if ($null -eq $item) { continue }
        if ($mode -eq 'View' -and $null -ne $item.PSObject.Properties['results']) {
            $document = $item
        }
        if ($null -ne $item.PSObject.Properties['OutputPath'] -and -not [string]::IsNullOrWhiteSpace([string]$item.OutputPath)) {
            $outputPath = [string]$item.OutputPath
        }
        if ($null -ne $item.PSObject.Properties['SignedOut']) {
            $signedOut = @(Get-ItemList $item.SignedOut | ForEach-Object { [string]$_ })
        }
    }
    if ($null -eq $failure -and $output.Count -eq 0) {
        if ($run.PowerShell.Streams.Error.Count -gt 0) {
            $failure = $run.PowerShell.Streams.Error[0]
        }
        else {
            $failure = Get-UiText -Id 'ui.run.noResult'
        }
    }
    if ($null -eq $failure -and $mode -eq 'View' -and $null -eq $document) {
        $failure = Get-UiText -Id 'ui.run.noResult'
    }
    Close-UiRun

    if ($state.CloseWhenStopped) {
        $state.Window.Close()
        return
    }
    if ($null -ne $failure) {
        Hide-UiMessage -KeepFocus
        if ($mode -eq 'Snapshot') {
            # Saving the report of a snapshot that is on screen. The results stay on
            # screen, and the person can try again.
            Show-UiScreen -Name Result
            if ($cancelled) {
                Show-UiMessage -Message (Get-UiNote -Level Info -Title (Get-Message -Id 'ui.cancel.save.title') -Advice (Get-Message -Id 'ui.cancel.save.advice'))
            }
            else {
                Show-UiError -ErrorObject $failure -Context $mode
            }
            $state.ReturnFocus = $state.Control.SaveReportButton
            return
        }
        Show-UiStart
        if ($cancelled) {
            $advice = Get-Message -Id 'ui.cancel.advice'
            if ($mode -eq 'Read') { $advice = Get-JoinedMessage -Message $advice, (Get-Message -Id 'ui.cancel.advice.signedOut') }
            $title = Get-Message -Id 'ui.cancel.view.title'
            if ($mode -eq 'Read') { $title = Get-Message -Id 'ui.cancel.read.title' }
            Show-UiMessage -Message (Get-UiNote -Level Info -Title $title -Advice $advice)
        }
        else {
            Show-UiError -ErrorObject $failure -Context $mode
        }
        if ($mode -eq 'View') {
            # Closing the message goes back to the button that was used.
            $state.ReturnFocus = $state.Control.SnapshotButton
        }
        return
    }
    Hide-UiMessage -KeepFocus
    if ($mode -eq 'View') {
        Show-UiResult -Document $document -SnapshotPath $snapshotPath
    }
    else {
        Show-UiResult -OutputPath $outputPath -SignedOut $signedOut -WroteReport:$wroteReport
    }
    if ($mode -eq 'Read') {
        Invoke-UiRemember
    }
    # The same next steps as the report gives, for a sign-in that did not finish.
    $notice = Get-UiResultNotice -Result $state.Result
    if ($null -ne $notice) {
        Show-UiMessage -Message $notice
    }
}

function Invoke-UiCancelRequest {
    # The Cancel button, and Escape on the running screen. Before any sign-in has
    # finished there is nothing to lose, so the read stops at once. After that the
    # app asks first, once, because stopping throws the sign-in away.
    param()

    $state = $script:UiState
    $run = $state.Run
    if ($null -eq $run -or $run.CancelRequested) {
        return
    }
    if ($run.Mode -eq 'Read' -and (Test-UiSignInFinished -Plan $run.Plan -CurrentIndex ([int]$run.CurrentIndex))) {
        Show-UiMessage -Message (Get-UiQuestion -Kind CancelRead)
        return
    }
    Invoke-UiCancel
}

function Invoke-UiCancel {
    # Stops the read. Asks the other thread to stop and does not wait for it.
    # A sign-in window that is already open belongs to Microsoft's module. The person
    # must close it.
    param()

    $state = $script:UiState
    $run = $state.Run
    if ($null -eq $run -or $run.CancelRequested) {
        return
    }
    $run.CancelRequested = $true
    $run.CancelTime = Get-Date
    $control = $state.Control
    $control.CancelButton.IsEnabled = $false
    Show-UiRunText
    Show-UiRunStep
    Send-UiLiveNote -Element $control.RunStepText
    [void]$run.PowerShell.BeginStop($null, $null)
}

function Close-UiRun {
    # Ends the bookkeeping of a run. With -Abandon the other thread is still busy, so
    # it and its runspace are left alone, and the next run gets a new runspace.
    param([switch]$Abandon)

    $state = $script:UiState
    if ($null -eq $state) {
        return
    }
    if ($null -ne $state.Timer) {
        $state.Timer.Stop()
    }
    if ($null -ne $state.Run) {
        if ($Abandon) {
            $state.Runspace = $null
        }
        else {
            $state.Run.PowerShell.Dispose()
        }
        $state.Run = $null
    }
}
