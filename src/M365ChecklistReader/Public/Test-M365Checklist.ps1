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

    .PARAMETER Language
    The language of the words in the results: en, fr or ar. A language that has
    no file of strings yet gives English. Statuses, IDs and field names are the
    same in every language.

    .EXAMPLE
    $snapshot = Get-Content .\snapshot.json -Raw | ConvertFrom-Json
    Test-M365Checklist -Snapshot $snapshot
    #>
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory = $true)]
        [object]$Snapshot,
        [ValidateSet('en', 'fr', 'ar')][string]$Language
    )

    $previous = $script:Language
    if ($PSBoundParameters.ContainsKey('Language')) { $script:Language = Get-LanguageInUse -Language $Language }
    try {
        return @(Get-ChecklistResult -Snapshot $Snapshot)
    }
    finally {
        $script:Language = $previous
    }
}

function Get-ChecklistResult {
    # One result for each check, in the language in use.
    param($Snapshot)

    $results = foreach ($definition in (Get-ChecklistData).Checks) {
        try {
            if ($definition.Automation -eq 'Manual') {
                Test-CheckManual -Definition $definition
            }
            else {
                $command = Get-Command -Name ('Test-Check' + $definition.Id) -CommandType Function -ErrorAction Stop
                $output = @(& $command -Snapshot $Snapshot -Definition $definition)
                if ($output.Count -ne 1) {
                    throw (Get-Text -Id 'error.results' -Value $output.Count)
                }
                $output[0]
            }
        }
        catch {
            ConvertTo-CheckResult -Definition $definition -Status 'Error' -Detail (Get-Message -Id 'error.detail' -Value ([string]$_.Exception.Message))
        }
    }
    return @($results)
}
