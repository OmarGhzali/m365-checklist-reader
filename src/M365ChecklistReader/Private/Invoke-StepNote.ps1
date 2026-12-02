function Invoke-StepNote {
    # Says which step of a run has started. The message goes to the verbose stream, as
    # before, and to the information stream with a tag. The app window reads the tagged
    # messages to show progress. On the command line the information stream is not
    # shown unless it is asked for, so nothing changes there.
    param([Parameter(Mandatory = $true)][string]$Message)

    Write-Verbose $Message
    Write-Information -MessageData $Message -Tags $script:StepNoteTag
}
