# Group D. Backup and recovery. Checks 19 to 24.
# The backup is outside the Microsoft 365 tenant, so the tool cannot read it.
# Every check in this group is reported as Manual, with what to verify.

function Test-CheckManual {
    param([Parameter(Mandatory = $true)]$Definition)

    $evidence = @(Get-Message -Id 'manual.evidence')
    return ConvertTo-CheckResult -Definition $Definition -Status 'Manual' -Evidence $evidence -Detail (Get-Message -Id 'manual.detail') -ToConfirm (Get-Message -Id "check.$($Definition.Id).confirm")
}
