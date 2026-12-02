function Get-FailureReason {
    # Turns an error into a short reason that is safe to store in the snapshot.
    param($ErrorRecord)

    $message = ''
    if ($null -ne $ErrorRecord) {
        $message = [string]$ErrorRecord.Exception.Message
        if ($null -ne $ErrorRecord.ErrorDetails -and -not [string]::IsNullOrWhiteSpace([string]$ErrorRecord.ErrorDetails.Message)) {
            $message = "$message $($ErrorRecord.ErrorDetails.Message)"
        }
    }
    $short = ConvertTo-SafeText -Text $message -MaxLength 240

    if ($message -match '(?i)NonPremiumTenant|premium licen[sc]e|licen[sc]e is required|does not have a (valid )?licen[sc]e|requires? (an? )?(Azure AD|Microsoft Entra)( ID)? (Premium|P1|P2)') {
        return "The tenant licence does not include this data. Microsoft Entra ID P1 or P2 is needed. Service message: $short"
    }
    if ($message -match '(?i)Forbidden|Authorization_RequestDenied|Insufficient privileges|AccessDenied|Access is denied|\b403\b|not authorized|isn''t authorized') {
        return "Permission was denied. The signed-in account or the granted scopes do not allow this read. Service message: $short"
    }
    if ($message -match '(?i)is not recognized as (the name of )?a') {
        return "A command needed for this read is not available in this session. Message: $short"
    }
    return "The read failed. Message: $short"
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
