function Invoke-CollectorStep {
    # Runs one read and wraps the outcome as a snapshot section.
    # A failure becomes an 'Unavailable' section with a reason. It never stops the run.
    param(
        [Parameter(Mandatory = $true)]
        [scriptblock]$ScriptBlock,
        [switch]$AsList
    )

    try {
        if ($AsList) {
            $data = @(& $ScriptBlock | Where-Object { $null -ne $_ })
        }
        else {
            $data = & $ScriptBlock
        }
        return [pscustomobject][ordered]@{
            status = 'Ok'
            reason = ''
            data   = $data
        }
    }
    catch {
        return [pscustomobject][ordered]@{
            status = 'Unavailable'
            reason = (Get-FailureReason -ErrorRecord $_)
            data   = $null
        }
    }
}
