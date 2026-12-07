# The steps of a run, in order. This is the one list of step names. Invoke-StepNote
# announces a step by its key, and Get-StepPlan returns the steps a run will take, so
# that a caller can show "step 4 of 19". The words of a step come from the table of
# strings, by its key. They hold nothing that was read from a tenant.
$script:StepList = @(
    @{ Key = 'GraphSignIn'; Part = 'Graph'; SignIn = $true }
    # Both sign-ins come first, so that a sign-in that does not finish is known
    # before the long read and not after it.
    @{ Key = 'ExchangeSignIn'; Part = 'Exchange'; SignIn = $true }
    @{ Key = 'Organisation'; Part = 'Graph'; SignIn = $false }
    @{ Key = 'Users'; Part = 'Graph'; SignIn = $false }
    @{ Key = 'ServicePrincipals'; Part = 'Graph'; SignIn = $false }
    @{ Key = 'RoleAssignments'; Part = 'Graph'; SignIn = $false }
    @{ Key = 'PartnerSettings'; Part = 'Graph'; SignIn = $false }
    @{ Key = 'SignInPolicies'; Part = 'Graph'; SignIn = $false }
    @{ Key = 'SignInLogs'; Part = 'Graph'; SignIn = $false }
    @{ Key = 'Applications'; Part = 'Graph'; SignIn = $false }
    @{ Key = 'ExchangeSettings'; Part = 'Exchange'; SignIn = $false }
    @{ Key = 'Mailboxes'; Part = 'Exchange'; SignIn = $false }
    @{ Key = 'InboxRules'; Part = 'Exchange'; SignIn = $false }
    @{ Key = 'MailboxAudit'; Part = 'Exchange'; SignIn = $false }
    @{ Key = 'MailProtection'; Part = 'Exchange'; SignIn = $false }
    @{ Key = 'Dns'; Part = 'Dns'; SignIn = $false }
    @{ Key = 'SaveSnapshot'; Part = 'Live'; SignIn = $false }
    @{ Key = 'LoadSnapshot'; Part = 'Saved'; SignIn = $false }
    @{ Key = 'Evaluate'; Part = 'Always'; SignIn = $false }
    @{ Key = 'WriteReports'; Part = 'Always'; SignIn = $false }
)

function Get-StepPlan {
    # The steps a run will take with the given choices, in order. It reads nothing.
    param(
        [switch]$SkipExchange,
        [switch]$SkipDns,
        [switch]$FromSnapshot,
        # A snapshot is looked at and nothing is written.
        [switch]$NoFiles
    )

    foreach ($step in $script:StepList) {
        $part = [string]$step.Part
        if ($NoFiles -and [string]$step.Key -eq 'WriteReports') { continue }
        if ($FromSnapshot) {
            if ($part -ne 'Saved' -and $part -ne 'Always') { continue }
        }
        else {
            if ($part -eq 'Saved') { continue }
            if ($part -eq 'Exchange' -and $SkipExchange) { continue }
            if ($part -eq 'Dns' -and $SkipDns) { continue }
        }
        [pscustomobject][ordered]@{
            Key    = [string]$step.Key
            Text   = (Get-Text -Id "step.$($step.Key)")
            SignIn = [bool]$step.SignIn
        }
    }
}

function Invoke-StepNote {
    # Says which step of a run has started, or that part of the current step could
    # not be read. The message goes to the verbose stream, and to the information
    # stream with a tag. The app window reads the tagged messages to show progress.
    # On the command line the information stream is not shown unless it is asked
    # for, so nothing changes there.
    # -Notice names something the person should know at once, by a fixed code. The
    # app window shows a lasting notice for it. The code is never text from a tenant.
    param(
        [string]$Step,
        [string]$Problem,
        [string]$Notice
    )

    if (-not [string]::IsNullOrWhiteSpace($Step)) {
        $found = @($script:StepList | Where-Object { $_.Key -eq $Step })
        if ($found.Count -ne 1) {
            throw "Unknown step '$Step'."
        }
        $words = Get-Text -Id "step.$($found[0].Key)"
        Write-Verbose $words
        Write-Information -MessageData $words -Tags $script:StepNoteTag
    }
    if (-not [string]::IsNullOrWhiteSpace($Problem)) {
        Write-Verbose $Problem
        Write-Information -MessageData $Problem -Tags $script:StepProblemTag
    }
    if (-not [string]::IsNullOrWhiteSpace($Notice)) {
        Write-Information -MessageData $Notice -Tags $script:StepNoticeTag
    }
}
