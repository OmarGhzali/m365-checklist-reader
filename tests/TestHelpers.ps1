# Helpers shared by the test files. Dot-source this file in BeforeAll.
# Everything is a function, so that nothing depends on variable scope.

function Get-TestRepositoryRoot {
    return (Split-Path -Path $PSScriptRoot -Parent)
}

function Get-TestSourceFolder {
    return (Join-Path -Path (Get-TestRepositoryRoot) -ChildPath 'src\M365ChecklistReader')
}

function Get-TestModuleManifest {
    return (Join-Path -Path (Get-TestSourceFolder) -ChildPath 'M365ChecklistReader.psd1')
}
function Get-TestSnapshot {
    # Loads a fixture snapshot from disk. Each call returns a fresh copy that a test may change.
    param([ValidateSet('good-tenant', 'poor-tenant')][string]$Name = 'good-tenant')

    $path = Join-Path -Path (Join-Path -Path $PSScriptRoot -ChildPath 'fixtures') -ChildPath "$Name.json"
    return (Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json)
}

function Get-TestResult {
    # Evaluates a snapshot and returns the result of one check.
    param($Snapshot, [string]$Id)

    return @(Test-M365Checklist -Snapshot $Snapshot | Where-Object { $_.Id -eq $Id })
}

function Set-TestSectionUnavailable {
    # Marks a section as unreadable, as the collector does after a failed read.
    param($Snapshot, [string[]]$Name, [string]$Reason = 'Permission was denied. The signed-in account or the granted scopes do not allow this read.')

    foreach ($sectionName in $Name) {
        $Snapshot.sections.$sectionName = [pscustomobject]@{ status = 'Unavailable'; reason = $Reason; data = $null }
    }
}

function Get-TestMfaPolicy {
    # The fixture policy that requires multi-factor sign-in for all users.
    param($Snapshot)

    return @($Snapshot.sections.conditionalAccess.data.policies | Where-Object { $_.grantControls.builtInControls -contains 'mfa' })[0]
}

function Get-TestBlockPolicy {
    # The fixture policy that blocks older sign-in methods.
    param($Snapshot)

    return @($Snapshot.sections.conditionalAccess.data.policies | Where-Object { $_.grantControls.builtInControls -contains 'block' })[0]
}

function Get-TestAdminRow {
    # A copy of a Global Administrator row with a new person in it.
    param($Snapshot, [string]$Id, [string]$Name)

    $row = $Snapshot.sections.roleAssignments.data.assignments[0] | ConvertTo-Json -Depth 5 | ConvertFrom-Json
    $row.principalId = $Id
    $row.principalDisplayName = $Name
    $row.principalUpn = "$Name@example.com"
    return $row
}

function Get-TestOtherAppActivity {
    # A recent entry in the sign-in activity report for an application that is not in
    # the fixtures. It shows that the report is up to date.
    return [pscustomobject]@{ appId = '00000003-0000-0000-c000-000000000000'; lastSignInDateTime = '2026-11-29T06:00:00Z' }
}

function ConvertTo-TestDate {
    param([string]$Text)
    return ([datetime]::Parse($Text, [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::AdjustToUniversal))
}

function Get-TestPartialSnapshot {
    # The poor fixture in the shape of a read that was only partly made: the sign-in
    # to Exchange Online was cancelled, and the sign-in activity report is months old.
    # The sections are in the wording of an older snapshot, with no code field.
    $snapshot = Get-TestSnapshot -Name 'poor-tenant'
    foreach ($name in @($snapshot.sections.PSObject.Properties.Name | Where-Object { $_ -like 'exo*' })) {
        $snapshot.sections.$name = [pscustomobject]@{ status = 'Skipped'; reason = 'Exchange Online could not be reached. The read failed. Message: User canceled authentication.'; data = $null }
    }
    foreach ($entry in $snapshot.sections.servicePrincipalSignInActivity.data) {
        if ((ConvertTo-TestDate $entry.lastSignInDateTime) -gt (ConvertTo-TestDate '2026-01-13T23:59:00Z')) { $entry.lastSignInDateTime = '2026-01-13T23:59:00Z' }
    }
    return $snapshot
}

function Get-TestCheckId {
    return @(
        'A1', 'A2', 'A3', 'A4', 'A5', 'A6', 'A7', 'A8',
        'B9', 'B10', 'B11', 'B12',
        'C13', 'C14', 'C15', 'C16', 'C17', 'C18',
        'D19', 'D20', 'D21', 'D22', 'D23', 'D24'
    )
}

function Get-TestTokenPattern {
    # Patterns that look like a token or secret. Output files must not match any of them.
    return @(
        'eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}'
        '(?i)bearer\s+[A-Za-z0-9._~+/=-]{8,}'
        '(?i)(client_secret|access_token|refresh_token|id_token)\s*[=:]'
        '(?i)secretText'
        '(?i)-----BEGIN [A-Z ]*PRIVATE KEY-----'
    )
}