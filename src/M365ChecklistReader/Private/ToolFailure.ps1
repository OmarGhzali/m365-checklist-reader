# The tool's own failures. Each one carries a fixed code beside its words, so that
# the app window and the reports can tell failures apart without reading the
# words. The words may one day be in another language. The code stays the same.

# The codes the tool uses. A test holds this list.
$script:ToolFailureCodes = @(
    'SnapshotNotFound', 'SnapshotNotJson', 'SnapshotNotSnapshot', 'SnapshotIsResults', 'SnapshotSchema'
    'FileExists', 'NotFullPath', 'ModuleMissing', 'ModuleVersion', 'OtherTenant', 'DnsServerNotValid'
    'ResultsNotFound', 'ResultsEmpty', 'FolderNotFound', 'ReportNotFound'
    'StringsNotFound', 'StringsNotValid', 'StringMissing'
)
$script:ToolFailureKey = 'M365ChecklistReaderCode'

function Get-ToolFailure {
    # Makes a failure to throw: throw (Get-ToolFailure -Code X -Message '...').
    param(
        [Parameter(Mandatory = $true)][string]$Code,
        [Parameter(Mandatory = $true)][string]$Message
    )

    if ($script:ToolFailureCodes -cnotcontains $Code) {
        throw "Unknown failure code '$Code'."
    }
    $failure = [System.InvalidOperationException]::new($Message)
    $failure.Data.Add($script:ToolFailureKey, $Code)
    return $failure
}

function Get-ToolFailureCode {
    # The code of a failure the tool threw itself, or '' for any other failure.
    # A failure that crossed from another runspace is wrapped, so the failures
    # inside it are looked at too.
    param($ErrorObject)

    $exception = $null
    if ($ErrorObject -is [System.Management.Automation.ErrorRecord]) { $exception = $ErrorObject.Exception }
    elseif ($ErrorObject -is [System.Exception]) { $exception = $ErrorObject }
    $depth = 0
    while ($null -ne $exception -and $depth -lt 8) {
        if ($null -ne $exception.Data -and $exception.Data.Contains($script:ToolFailureKey)) {
            return [string]$exception.Data[$script:ToolFailureKey]
        }
        $exception = $exception.InnerException
        $depth++
    }
    return ''
}

function Get-FailureTypeName {
    # The .NET names of a failure and of the failures inside it. A name is the same
    # in every language of Windows. The words of the message are not.
    param($ErrorObject)

    $exception = $null
    if ($ErrorObject -is [System.Management.Automation.ErrorRecord]) { $exception = $ErrorObject.Exception }
    elseif ($ErrorObject -is [System.Exception]) { $exception = $ErrorObject }
    $depth = 0
    while ($null -ne $exception -and $depth -lt 8) {
        # The full name of the type, cut to its last part.
        ([string]$exception.PSObject.TypeNames[0]) -replace '^.*\.', ''
        $exception = $exception.InnerException
        $depth++
    }
}
