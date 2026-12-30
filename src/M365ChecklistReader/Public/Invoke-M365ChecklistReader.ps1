function Invoke-M365ChecklistReader {
    <#
    .SYNOPSIS
    Reads a Microsoft 365 tenant and reports it against the 24-point checklist.

    .DESCRIPTION
    Reads the tenant, or loads a saved snapshot, then evaluates the 24 checks and
    writes the output files. The tool only reads. It never creates, changes or
    removes anything in the tenant.

    Files written to the output folder:
      snapshot.json  The raw data that was read. Not written when -SnapshotPath is used.
      results.json   One result for each of the 24 checks.
      report.md      A readable report.
      report.html    The same report as one HTML file. Written with -Html.

    The files hold tenant details. Store them privately.
    A passing report does not mean that the tenant is secure.

    .PARAMETER OutputPath
    The folder to write to. It is created if it does not exist.

    .PARAMETER SnapshotPath
    A saved snapshot.json to evaluate. Nothing is read from a tenant, and no sign-in happens.

    .PARAMETER NoFiles
    With -SnapshotPath: evaluate the saved snapshot and write nothing at all. No
    folder is made and no file is written. The command returns the same document
    that results.json would hold. The app window uses this to show an earlier read.

    .PARAMETER SkipExchange
    Do not connect to Exchange Online. Checks 16 to 18 are then reported as NotAvailable.

    .PARAMETER SkipDns
    Do not make DNS lookups. Checks 13 to 15 are then reported as NotAvailable.

    .PARAMETER TenantId
    The tenant to sign in to. Optional.

    .PARAMETER SignInLogDays
    How many days of sign-in logs to read. 1 to 30. The licence may keep fewer.

    .PARAMETER MaxSignIns
    Stop reading sign-in logs after about this many entries.

    .PARAMETER DnsServer
    A DNS server to ask, in place of the one this computer uses.

    .PARAMETER OlderExchangeSignIn
    Ask the ExchangeOnlineManagement module for its older sign-in window, by its
    DisableWAM switch. Something to try when the Exchange Online sign-in window
    closes by itself. It is not known to help. A module without that switch
    signs in as usual, and a warning says so.

    .PARAMETER Html
    Also write report.html.

    .PARAMETER Force
    Replace output files that already exist. A file that this run would not write,
    such as a report.html from an earlier run when -Html is not given, is never
    replaced or removed. The command stops and says so.

    .PARAMETER Language
    The language of the reports and of the words in results.json: en, fr or ar.
    English when not given. A language that has no file of strings yet gives
    English. The snapshot, and every status, ID and field name, is the same in
    every language, so a saved snapshot can be evaluated again in another one.

    .PARAMETER PassThru
    Return the results as objects as well as writing the files.

    .PARAMETER SignOut
    When the run ends, sign out of the Microsoft Graph and Exchange Online
    sessions that this command opened itself. A session that was already there
    is left alone. Signing out changes nothing in the tenant.

    .EXAMPLE
    Invoke-M365ChecklistReader -OutputPath .\output\example

    .EXAMPLE
    Invoke-M365ChecklistReader -OutputPath .\output\again -SnapshotPath .\output\example\snapshot.json -Html

    .EXAMPLE
    (Invoke-M365ChecklistReader -SnapshotPath .\output\example\snapshot.json -NoFiles).results
    #>
    [CmdletBinding(DefaultParameterSetName = 'Write')]
    param(
        [Parameter(Mandatory = $true, ParameterSetName = 'Write')][string]$OutputPath,
        [Parameter(ParameterSetName = 'Write')][Parameter(Mandatory = $true, ParameterSetName = 'View')][string]$SnapshotPath,
        [Parameter(Mandatory = $true, ParameterSetName = 'View')][switch]$NoFiles,
        [Parameter(ParameterSetName = 'Write')][switch]$SkipExchange,
        [Parameter(ParameterSetName = 'Write')][switch]$SkipDns,
        [Parameter(ParameterSetName = 'Write')][string]$TenantId,
        [Parameter(ParameterSetName = 'Write')][ValidateRange(1, 30)][int]$SignInLogDays = 30,
        [Parameter(ParameterSetName = 'Write')][ValidateRange(100, 100000)][int]$MaxSignIns = 5000,
        [Parameter(ParameterSetName = 'Write')][string]$DnsServer,
        [Parameter(ParameterSetName = 'Write')][switch]$OlderExchangeSignIn,
        [Parameter(ParameterSetName = 'Write')][switch]$Html,
        [Parameter(ParameterSetName = 'Write')][switch]$Force,
        [Parameter(ParameterSetName = 'Write')][switch]$PassThru,
        [Parameter(ParameterSetName = 'Write')][switch]$SignOut,
        [ValidateSet('en', 'fr', 'ar')][string]$Language = 'en'
    )

    $previousLanguage = $script:Language
    $script:Language = Get-LanguageInUse -Language $Language
    try {
        # Everything but the language, which is now set for the whole run.
        $arguments = @{}
        foreach ($key in $PSBoundParameters.Keys) {
            if ($key -ne 'Language') { $arguments[$key] = $PSBoundParameters[$key] }
        }
        return (Invoke-ChecklistRun @arguments)
    }
    finally {
        $script:Language = $previousLanguage
    }
}

function Invoke-ChecklistRun {
    # The run itself, in the language in use. It takes what
    # Invoke-M365ChecklistReader takes.
    [CmdletBinding()]
    param(
        [string]$OutputPath,
        [string]$SnapshotPath,
        [switch]$NoFiles,
        [switch]$SkipExchange,
        [switch]$SkipDns,
        [string]$TenantId,
        [int]$SignInLogDays = 30,
        [int]$MaxSignIns = 5000,
        [string]$DnsServer,
        [switch]$OlderExchangeSignIn,
        [switch]$Html,
        [switch]$Force,
        [switch]$PassThru,
        [switch]$SignOut
    )

    # A saved snapshot is loaded first, so that a file that is not a snapshot leaves
    # no empty output folder behind.
    $snapshot = $null
    if (-not [string]::IsNullOrWhiteSpace($SnapshotPath)) {
        Write-Verbose "Loading the snapshot from $SnapshotPath. Nothing is read from a tenant."
        Invoke-StepNote -Step LoadSnapshot
        $snapshot = Get-SnapshotFromFile -Path $SnapshotPath
    }

    # Looking at an earlier read. Nothing is written: no folder and no file. The
    # code below this block is the only part of the command that writes.
    if ($NoFiles) {
        Invoke-StepNote -Step Evaluate
        $viewed = @(Test-M365Checklist -Snapshot $snapshot)
        return (Get-ResultDocument -Snapshot $snapshot -Result $viewed)
    }

    # The output folder is made before anything is read from a tenant, so that a
    # folder that cannot be made is found before the long read, not after it.
    $createdFolder = ''
    $folderIsNew = (-not (Test-Path -LiteralPath $OutputPath -PathType Container))
    if ($folderIsNew) {
        New-Item -ItemType Directory -Path $OutputPath | Out-Null
    }
    $folder = (Resolve-Path -LiteralPath $OutputPath).ProviderPath
    # Remembered only when this run made the folder, so that it can be taken away
    # again if the run ends before anything was written into it.
    if ($folderIsNew) { $createdFolder = $folder }
    $snapshotFile = Join-Path -Path $folder -ChildPath 'snapshot.json'
    $resultFile = Join-Path -Path $folder -ChildPath 'results.json'
    $markdownFile = Join-Path -Path $folder -ChildPath 'report.md'
    $htmlFile = Join-Path -Path $folder -ChildPath 'report.html'

    $planned = @($resultFile, $markdownFile)
    if ([string]::IsNullOrWhiteSpace($SnapshotPath)) { $planned += $snapshotFile }
    if ($Html) { $planned += $htmlFile }

    # A file that this run will not write must not be left beside the files it does
    # write. It would look like part of this run and be from an earlier one. The
    # tool removes no file, so it stops and says what to do. -Force does not change
    # this, because -Force replaces files and this file would not be replaced.
    if (-not $Html -and (Test-Path -LiteralPath $htmlFile)) {
        throw (Get-ToolFailure -Code FileExists -Message (Get-Text -Id 'failure.htmlFromEarlier' -Value (ConvertTo-LtrValue -Text $htmlFile)))
    }
    if (-not [string]::IsNullOrWhiteSpace($SnapshotPath) -and (Test-Path -LiteralPath $snapshotFile)) {
        # Evaluating a snapshot again in its own folder is fine: it is the same file.
        if ((Resolve-Path -LiteralPath $SnapshotPath).ProviderPath -ne $snapshotFile) {
            throw (Get-ToolFailure -Code FileExists -Message (Get-Text -Id 'failure.snapshotFromEarlier' -Value (ConvertTo-LtrValue -Text $snapshotFile)))
        }
    }
    if (-not $Force) {
        foreach ($file in $planned) {
            if (Test-Path -LiteralPath $file) {
                throw (Get-ToolFailure -Code FileExists -Message (Get-Text -Id 'failure.fileExists' -Value (ConvertTo-LtrValue -Text $file)))
            }
        }
    }

    $signedOut = @()
    $finished = $false
    try {
        if ($null -eq $snapshot) {
            try {
                $live = Get-M365ChecklistSnapshot -TenantId $TenantId -SkipExchange:$SkipExchange -SkipDns:$SkipDns -SignInLogDays $SignInLogDays -MaxSignIns $MaxSignIns -DnsServer $DnsServer -OlderExchangeSignIn:$OlderExchangeSignIn
            }
            finally {
                # Runs when the read ends, fails or is stopped.
                if ($SignOut) {
                    $signedOut = @(Invoke-SessionSignOut)
                }
            }
            Invoke-StepNote -Step SaveSnapshot
            # A name in the tenant can hold a token by mistake. It is taken out before
            # the file is written, not only when the name is shown.
            $json = ConvertTo-TokenFreeText -Text (ConvertTo-Json -InputObject $live -Depth 30 -Compress)
            Save-TextFile -Path $snapshotFile -Text $json -Force:$Force
            # Evaluate what was saved, so that a later run from the file gives the same answer.
            $snapshot = ConvertFrom-Json -InputObject $json
        }

        Invoke-StepNote -Step Evaluate
        $results = @(Test-M365Checklist -Snapshot $snapshot)
        Invoke-StepNote -Step WriteReports

        $resultDocument = Get-ResultDocument -Snapshot $snapshot -Result $results
        Save-TextFile -Path $resultFile -Text (ConvertTo-Json -InputObject $resultDocument -Depth $script:ResultJsonDepth) -Force:$Force
        Save-TextFile -Path $markdownFile -Text (ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result $results -Format Markdown) -Force:$Force
        if ($Html) {
            Save-TextFile -Path $htmlFile -Text (ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result $results -Format Html) -Force:$Force
        }
        $finished = $true
    }
    finally {
        # A read that fails or is stopped before anything was written would leave
        # an empty folder behind. The folder is removed only if this run made it,
        # and only while it is empty: this call does not remove a folder that holds
        # anything. It is the one thing the tool ever removes.
        if (-not $finished -and $createdFolder -ne '') {
            try {
                [System.IO.Directory]::Delete($createdFolder)
            }
            catch {
                Write-Verbose 'The output folder holds files or could not be removed, so it was left in place.'
            }
        }
    }
    Write-Verbose "Output written to $folder."
    if ($PassThru) {
        return $results
    }
    $summary = foreach ($status in $script:StatusOrder) {
        [pscustomobject]@{ Status = $status; Checks = @($results | Where-Object { $_.Status -eq $status }).Count }
    }
    return [pscustomobject][ordered]@{
        OutputPath = $folder
        Summary    = @($summary)
        SignedOut  = @($signedOut)
    }
}
