@{
    RootModule        = 'M365ChecklistReader.psm1'
    ModuleVersion     = '0.2.0'
    GUID              = '6f0f6f4e-7d0b-4a52-9d1c-3b6f1f6f2a41'
    Author            = 'Nexa Core Security'
    CompanyName       = 'Nexa Core Security'
    Copyright         = '(c) 2026 Nexa Core Security. MIT licence.'
    Description       = 'Read-only tool that reads a Microsoft 365 tenant and reports it against a 24-point checklist.'
    PowerShellVersion = '5.1'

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
            Tags       = @('Microsoft365', 'Security', 'ReadOnly', 'Checklist')
            LicenseUri = 'https://github.com/OmarGhzali/m365-checklist-reader/blob/main/LICENSE'
            ProjectUri = 'https://github.com/OmarGhzali/m365-checklist-reader'
        }
    }
}
