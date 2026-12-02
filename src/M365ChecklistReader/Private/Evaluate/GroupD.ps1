# Group D. Backup and recovery. Checks 19 to 24.
# The backup is outside the Microsoft 365 tenant, so the tool cannot read it.
# Every check in this group is reported as Manual, with what to verify.

function Test-CheckManual {
    param([Parameter(Mandatory = $true)]$Definition)

    $evidence = @('Not read. This check is about a system outside the Microsoft 365 tenant.')
    return ConvertTo-CheckResult -Definition $Definition -Status 'Manual' -Evidence $evidence -Detail 'The tool cannot check this.' -ToConfirm ([string]$Definition.ManualInstruction)
}
