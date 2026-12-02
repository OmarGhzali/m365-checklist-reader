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
        $failure = Get-FailureInfo -ErrorRecord $_
        $reason = [string]$failure.Reason
        # Tell the caller now, in fixed words, so that the result is not a surprise later.
        # Only the first sentence is used. It never holds text from the tenant.
        Invoke-StepNote -Problem (($reason -split '(?<=\.)\s', 2)[0])
        return [pscustomobject][ordered]@{
            status         = 'Unavailable'
            reason         = $reason
            data           = $null
            code           = [string]$failure.Code
            serviceMessage = [string]$failure.ServiceMessage
        }
    }
}
