# The slow work of the app: reading a tenant, or evaluating a saved snapshot.
# It runs in a second runspace, on its own thread, so that the window stays responsive.
# A timer on the window's thread looks at the run five times a second and shows its
# progress. The other thread never touches the window.

# What the second runspace runs. It is the same command a person would type.
# Sign-in is done by the Microsoft modules, in their own window. Nothing here sees a
# password or a token.
$script:UiWorkerScript = {
    param([string]$ManifestPath, [hashtable]$Parameter)

    Import-Module -Name $ManifestPath -ErrorAction Stop
    Invoke-M365ChecklistReader @Parameter -InformationAction Continue
}

function Invoke-UiRun {
    # Starts a run and shows the running screen.
    param(
        [Parameter(Mandatory = $true)][ValidateSet('Read', 'Snapshot')][string]$Mode,
        [Parameter(Mandatory = $true)][hashtable]$Parameter
    )

    $state = $script:UiState
    if ($null -ne $state.Run) {
        return
    }
    $control = $state.Control

    # One runspace is kept for the life of the window, so that a second read can use
    # the sign-in of the first. A runspace that is busy or broken is left alone and a
    # new one is made.
    $runspace = $state.Runspace
    if ($null -eq $runspace -or [string]$runspace.RunspaceStateInfo.State -ne 'Opened' -or [string]$runspace.RunspaceAvailability -ne 'Available') {
        $runspace = [runspacefactory]::CreateRunspace()
        $runspace.ApartmentState = 'STA'
        $runspace.ThreadOptions = 'ReuseThread'
        $runspace.Open()
        $state.Runspace = $runspace
    }

    $manifest = Join-Path -Path $script:ModuleRoot -ChildPath 'M365ChecklistReader.psd1'
    $shell = [powershell]::Create()
    $shell.Runspace = $runspace
    [void]$shell.AddScript($script:UiWorkerScript.ToString()).AddArgument($manifest).AddArgument($Parameter)

    $control.RunLogList.Items.Clear()
    $control.RunElapsedText.Text = ''
    $control.CancelButton.IsEnabled = $true
    if ($Mode -eq 'Read') {
        $control.RunTitle.Text = 'Reading the tenant'
        $control.RunHelp.Text = "This takes a few minutes. A sign-in window from Microsoft may open. It can open behind this window. This app never sees your password. Nothing in the tenant is changed."
        $control.RunStepText.Text = 'Starting.'
    }
    else {
        $control.RunTitle.Text = 'Opening the saved snapshot'
        $control.RunHelp.Text = 'This works offline. Nobody signs in and nothing is read from a tenant.'
        $control.RunStepText.Text = 'Starting.'
    }

    $state.Run = @{
        PowerShell       = $shell
        Handle           = $null
        Mode             = $Mode
        OutputPath       = [string]$Parameter.OutputPath
        InformationIndex = 0
        WarningIndex     = 0
        Step             = ''
        CancelRequested  = $false
        CancelTime       = $null
        Started          = Get-Date
    }
    $state.Run.Handle = $shell.BeginInvoke()
    $state.Timer.Start()
    Show-UiScreen -Name Run
}

function Add-UiRunStep {
    # Moves the step that has just ended into the list of steps finished, and shows the new one.
    param([Parameter(Mandatory = $true)][AllowEmptyString()][string]$Text)

    $run = $script:UiState.Run
    $control = $script:UiState.Control
    if (-not [string]::IsNullOrWhiteSpace([string]$run.Step)) {
        [void]$control.RunLogList.Items.Add("Done: $($run.Step)")
        $control.RunLogList.ScrollIntoView($control.RunLogList.Items[$control.RunLogList.Items.Count - 1])
    }
    $run.Step = $Text
    if (-not [string]::IsNullOrWhiteSpace($Text) -and -not $run.CancelRequested) {
        $control.RunStepText.Text = $Text
        Send-UiLiveNote -Element $control.RunStepText
    }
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
            Add-UiRunStep -Text (ConvertTo-SafeText -Text ([string]$record.MessageData) -MaxLength 300)
        }
    }
    while ($run.WarningIndex -lt $streams.Warning.Count) {
        $record = $streams.Warning[$run.WarningIndex]
        $run.WarningIndex++
        [void]$control.RunLogList.Items.Add("Note: $(ConvertTo-SafeText -Text ([string]$record.Message) -MaxLength 600)")
    }
    $control.RunElapsedText.Text = Get-UiElapsedText -Elapsed ((Get-Date) - $run.Started)

    if ($run.Handle.IsCompleted) {
        Complete-UiRun
    }
    elseif ($run.CancelRequested -and ((Get-Date) - $run.CancelTime).TotalSeconds -gt 20) {
        # The other thread is stuck, most likely in a sign-in window. Leave it and its runspace behind.
        Close-UiRun -Abandon
        Show-UiScreen -Name Start
        Show-UiMessage -Message ([pscustomobject]@{
                Title  = 'The read was cancelled, but it has not stopped yet'
                Advice = 'Close any sign-in window that is still open. Nothing in the tenant was changed. If the app does not behave as expected, close it and open it again.'
                Detail = ''
            })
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
    foreach ($item in $output) {
        if ($null -ne $item -and $null -ne $item.PSObject.Properties['OutputPath'] -and -not [string]::IsNullOrWhiteSpace([string]$item.OutputPath)) {
            $outputPath = [string]$item.OutputPath
        }
    }
    if ($null -eq $failure -and $output.Count -eq 0) {
        if ($run.PowerShell.Streams.Error.Count -gt 0) {
            $failure = $run.PowerShell.Streams.Error[0]
        }
        else {
            $failure = 'The run ended without a result.'
        }
    }
    Close-UiRun

    if ($null -ne $failure) {
        Show-UiScreen -Name Start
        if ($cancelled) {
            Show-UiMessage -Message ([pscustomobject]@{
                    Title  = 'The read was cancelled'
                    Advice = 'Nothing more is being read, and nothing in the tenant was changed. If a sign-in window is still open, close it.'
                    Detail = ''
                })
        }
        else {
            Show-UiError -ErrorObject $failure -Context $mode
        }
        return
    }
    Show-UiResult -OutputPath $outputPath
}

function Invoke-UiCancel {
    # The Cancel button. Asks the other thread to stop and does not wait for it.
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
    $state.Control.CancelButton.IsEnabled = $false
    $state.Control.RunStepText.Text = 'Stopping. If a sign-in window is open, close it now.'
    Send-UiLiveNote -Element $state.Control.RunStepText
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
