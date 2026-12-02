function Get-M365ChecklistDefinition {
    <#
    .SYNOPSIS
    Lists the 24 checks, with their group, CIS reference and data source.

    .EXAMPLE
    Get-M365ChecklistDefinition | Format-Table Id, Automation, Title
    #>
    [CmdletBinding()]
    [OutputType([object[]])]
    param()

    $data = Get-ChecklistData
    $list = foreach ($definition in $data.Checks) {
        [pscustomobject][ordered]@{
            Id           = [string]$definition.Id
            Number       = [int]$definition.Number
            Group        = [string]$definition.Group
            GroupTitle   = [string]$data.Groups[$definition.Group]
            Title        = [string]$definition.Title
            CisReference = [string]$definition.CisReference
            Automation   = [string]$definition.Automation
            DataSource   = [string]$definition.DataSource
        }
    }
    return @($list)
}

function Get-M365ChecklistPermission {
    <#
    .SYNOPSIS
    Lists the Microsoft Graph scopes the tool asks for, and why.

    .EXAMPLE
    Get-M365ChecklistPermission | Format-List
    #>
    [CmdletBinding()]
    [OutputType([object[]])]
    param()

    $path = Join-Path -Path $script:ModuleRoot -ChildPath 'Data\GraphScopes.psd1'
    $data = Import-PowerShellDataFile -Path $path
    $list = foreach ($entry in $data.Scopes) {
        [pscustomobject][ordered]@{
            Scope  = [string]$entry.Scope
            Reason = [string]$entry.Reason
            Checks = [string]$entry.Checks
        }
    }
    return @($list)
}
