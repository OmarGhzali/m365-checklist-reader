function Get-FailureInfo {
    # Turns an error into a code, a plain reason and the service's own message.
    # The reason is fixed wording. The service's message is kept apart from it, so
    # that it is stored in the snapshot only and never shown in a report.
    param($ErrorRecord)

    $message = ''
    $own = $false
    if ($null -ne $ErrorRecord) {
        $message = [string]$ErrorRecord.Exception.Message
        # A message the tool threw itself, as plain text, is already a plain reason.
        # So is a failure of the tool's own that carries a code. Microsoft's modules
        # throw plain text too, so the text counts as the tool's own only when it was
        # thrown from a file of this module.
        $from = ''
        if ($null -ne $ErrorRecord.InvocationInfo) { $from = ([string]$ErrorRecord.InvocationInfo.ScriptName).ToLowerInvariant() }
        $thrownHere = $from.StartsWith(([string]$script:ModuleRoot).TrimEnd('\').ToLowerInvariant() + '\')
        $own = (($thrownHere -and $ErrorRecord.TargetObject -is [string] -and [string]$ErrorRecord.TargetObject -eq $message) -or (Get-ToolFailureCode -ErrorObject $ErrorRecord) -ne '')
        if ($null -ne $ErrorRecord.ErrorDetails -and -not [string]::IsNullOrWhiteSpace([string]$ErrorRecord.ErrorDetails.Message)) {
            $message = "$message $($ErrorRecord.ErrorDetails.Message)"
        }
    }

    # The words below are Microsoft's, from its modules and services. Most are
    # error codes that are the same in every language. Where PowerShell itself
    # gives a name for the failure, the name is used first.
    $types = @(Get-FailureTypeName -ErrorObject $ErrorRecord)
    $code = 'Failed'
    $reason = 'The read failed.'
    if ($types -contains 'CommandNotFoundException') {
        $code = 'MissingCommand'
        $reason = 'A command needed for this read is not available in this session.'
    }
    elseif ($message -match '(?i)cancell?ed authentication|authentication (was |has been )?cancell?ed|user cancell?ed|authentication_canceled|cancell?ed by the user') {
        $code = 'SignInCancelled'
        $reason = 'The sign-in was cancelled before it finished.'
    }
    elseif ($message -match '(?i)NonPremiumTenant|premium licen[sc]e|licen[sc]e is required|does not have a (valid )?licen[sc]e|requires? (an? )?(Azure AD|Microsoft Entra)( ID)? (Premium|P1|P2)') {
        $code = 'Licence'
        $reason = 'The tenant licence does not include this data. Microsoft Entra ID P1 or P2 is needed.'
    }
    elseif ($message -match '(?i)Forbidden|Authorization_RequestDenied|Insufficient privileges|AccessDenied|Access is denied|\b403\b|not authorized|isn''t authorized') {
        $code = 'Permission'
        $reason = 'Permission was denied. The signed-in account or the granted scopes do not allow this read.'
    }
    elseif ($message -match '(?i)is not recognized as (the name of )?a') {
        $code = 'MissingCommand'
        $reason = 'A command needed for this read is not available in this session.'
    }
    if ($code -eq 'Failed' -and $own) {
        return [pscustomobject]@{ Code = 'Dependent'; Reason = (ConvertTo-SafeMessage -Text $message); ServiceMessage = '' }
    }
    return [pscustomobject]@{
        Code           = $code
        Reason         = $reason
        ServiceMessage = (ConvertTo-SafeMessage -Text $message -MaxLength 240)
    }
}

function Test-HasProperty {
    # True when an object that a service returned has every field in -Name. A field
    # that is there and empty means "none". One that is not there was not read.
    param([AllowNull()]$InputObject, [string[]]$Name)

    if ($null -eq $InputObject) { return $false }
    foreach ($field in $Name) {
        if ($null -eq $InputObject.PSObject.Properties[$field]) { return $false }
    }
    return $true
}

function Get-YesNoValue {
    # True, false, or nothing when the service did not give a yes or a no.
    # A comparison with $true would turn a value that is missing into no, and a
    # check would then rest on something that was not read.
    param($Value)

    if ($Value -is [bool]) { return $Value }
    $text = ([string]$Value).Trim()
    if ($text -match '^(?i)true$') { return $true }
    if ($text -match '^(?i)false$') { return $false }
    return $null
}

function Get-FailureReason {
    # The plain reason only.
    param($ErrorRecord)
    return (Get-FailureInfo -ErrorRecord $ErrorRecord).Reason
}
function Get-GraphObject {
    # Reads one Microsoft Graph object.
    param([Parameter(Mandatory = $true)][string]$Uri)

    return Invoke-GraphGetRequest -Uri $Uri
}

function Get-GraphCollection {
    # Reads every page of a Microsoft Graph collection.
    param([Parameter(Mandatory = $true)][string]$Uri)

    $next = $Uri
    while (-not [string]::IsNullOrWhiteSpace($next)) {
        $page = Invoke-GraphGetRequest -Uri $next
        foreach ($item in @(Get-ItemList $page.value)) {
            $item
        }
        $next = [string]$page.'@odata.nextLink'
    }
}

function ConvertTo-PlainObject {
    # Copies nested data into plain objects and arrays, so that it is written to JSON the same way
    # in every PowerShell version.
    param($InputObject, [int]$Depth = 0)

    if ($null -eq $InputObject -or $Depth -gt 20) {
        return $null
    }
    if ($InputObject -is [string] -or $InputObject -is [ValueType]) {
        return $InputObject
    }
    if ($InputObject -is [System.Collections.IDictionary]) {
        $copy = [ordered]@{}
        foreach ($key in $InputObject.Keys) {
            $copy[[string]$key] = ConvertTo-PlainObject -InputObject $InputObject[$key] -Depth ($Depth + 1)
        }
        return [pscustomobject]$copy
    }
    if ($InputObject -is [System.Collections.IEnumerable]) {
        $list = New-Object 'System.Collections.Generic.List[object]'
        foreach ($item in $InputObject) {
            $list.Add((ConvertTo-PlainObject -InputObject $item -Depth ($Depth + 1)))
        }
        return , $list.ToArray()
    }
    $copy = [ordered]@{}
    foreach ($property in $InputObject.PSObject.Properties) {
        $copy[$property.Name] = ConvertTo-PlainObject -InputObject $property.Value -Depth ($Depth + 1)
    }
    return [pscustomobject]$copy
}
