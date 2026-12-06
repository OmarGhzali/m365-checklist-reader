function Test-M365Checklist {
    <#
    .SYNOPSIS
    Evaluates a snapshot against the 24 checks. Works offline.

    .DESCRIPTION
    Takes a snapshot object, as written by Get-M365ChecklistSnapshot and loaded
    with ConvertFrom-Json. Returns exactly one result for each of the 24 checks.
    This command does not connect to anything.

    .PARAMETER Snapshot
    The snapshot object.

    .EXAMPLE
    $snapshot = Get-Content .\snapshot.json -Raw | ConvertFrom-Json
    Test-M365Checklist -Snapshot $snapshot
    #>
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory = $true)]
        [object]$Snapshot
    )

    $results = foreach ($definition in (Get-ChecklistData).Checks) {
        try {
            if ($definition.Automation -eq 'Manual') {
                Test-CheckManual -Definition $definition
            }
            else {
                $command = Get-Command -Name ('Test-Check' + $definition.Id) -CommandType Function -ErrorAction Stop
                $output = @(& $command -Snapshot $Snapshot -Definition $definition)
                if ($output.Count -ne 1) {
                    throw "The check returned $($output.Count) results. One was expected."
                }
                $output[0]
            }
        }
        catch {
            ConvertTo-CheckResult -Definition $definition -Status 'Error' -Detail "The check could not be evaluated, because of a fault in the tool. Tell the person who ran the tool. $($_.Exception.Message)"
        }
    }
    return @($results)
}
