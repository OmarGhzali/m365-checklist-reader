@{
    RootModule           = 'M365ChecklistReader.psm1'
    ModuleVersion        = '0.2.3'
    GUID                 = '6f0f6f4e-7d0b-4a52-9d1c-3b6f1f6f2a41'
    Author               = 'Nexa Core Security'
    CompanyName          = 'Nexa Core Security'
    Copyright            = '(c) 2026 Nexa Core Security. MIT licence.'
    Description          = 'Reads the settings of a Microsoft 365 tenant and reports them against a 24-point checklist. It only reads: it creates, changes and removes nothing in the tenant. For Windows. Start the app with Show-M365ChecklistReader. "See an Example" opens a made-up tenant, with no sign-in. To read a tenant, install Microsoft.Graph.Authentication 2.41.2 and ExchangeOnlineManagement 3.11.1 first. An administrator approves four read permissions once. Version 0.2.0 was run against one live tenant. This version has not been. Nobody from outside Nexa Core Security has reviewed the tool yet. It is not a Microsoft product. Read the README on the project site before the first read.'
    PowerShellVersion    = '5.1'
    CompatiblePSEditions = @('Desktop', 'Core')

    FunctionsToExport = @(
        'Invoke-M365ChecklistReader'
        'Get-M365ChecklistSnapshot'
        'Test-M365Checklist'
        'ConvertTo-M365ChecklistReport'
        'Get-M365ChecklistDefinition'
        'Get-M365ChecklistPermission'
        'Show-M365ChecklistReader'
    )
    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @()

    # Microsoft.Graph.Authentication and ExchangeOnlineManagement are needed only
    # to read a live tenant. They are checked at run time, so that a saved
    # snapshot can be evaluated without them.
    PrivateData       = @{
        PSData = @{
            Tags         = @('Microsoft365', 'Security', 'ReadOnly', 'Checklist', 'Audit', 'EntraID', 'ExchangeOnline', 'Windows')
            LicenseUri   = 'https://github.com/OmarGhzali/m365-checklist-reader/blob/main/LICENSE'
            ProjectUri   = 'https://github.com/OmarGhzali/m365-checklist-reader'
            ReleaseNotes = 'https://github.com/OmarGhzali/m365-checklist-reader/blob/main/CHANGELOG.md'
        }
    }
}
