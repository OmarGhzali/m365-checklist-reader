function Get-M365ChecklistSnapshot {
    <#
    .SYNOPSIS
    Reads a Microsoft 365 tenant and returns the raw data as one snapshot object.

    .DESCRIPTION
    Signs in to Microsoft Graph with read scopes, and to Exchange Online, unless a
    session already exists. Reads the data the 24 checks need. It only reads. It
    never creates, changes or removes anything in the tenant.

    A read that fails, for example because of a missing permission or licence,
    is stored as an unavailable section with the reason. It does not stop the run.

    The snapshot holds tenant details. Store it privately.

    .PARAMETER TenantId
    The tenant to sign in to. Optional.

    .PARAMETER SkipExchange
    Do not connect to Exchange Online. Checks 16 to 18 are then reported as NotAvailable.

    .PARAMETER SkipDns
    Do not make DNS lookups. Checks 13 to 15 are then reported as NotAvailable.

    .PARAMETER SignInLogDays
    How many days of sign-in logs to read. 1 to 30. The licence may keep fewer.

    .PARAMETER MaxSignIns
    Stop reading sign-in logs after about this many entries.

    .PARAMETER DnsServer
    A DNS server to ask, in place of the one this computer uses.

    .EXAMPLE
    $snapshot = Get-M365ChecklistSnapshot -SkipExchange
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [string]$TenantId,
        [switch]$SkipExchange,
        [switch]$SkipDns,
        [ValidateRange(1, 30)][int]$SignInLogDays = 30,
        [ValidateRange(100, 100000)][int]$MaxSignIns = 5000,
        [string]$DnsServer
    )

    if (-not $SkipDns -and -not [string]::IsNullOrWhiteSpace($DnsServer) -and -not (Test-DnsServerName -Name $DnsServer)) {
        throw 'The DNS server must be an IP address or a host name.'
    }

    Invoke-StepNote -Step GraphSignIn
    Connect-GraphReadOnly -TenantId $TenantId
    # Who made the read. The session already knows, so this needs no extra permission.
    $signedInAs = ''
    $context = Get-MgContext
    if ($null -ne $context) { $signedInAs = [string]$context.Account }
    $sections = Get-GraphSectionSet -SignInLogDays $SignInLogDays -MaxSignIns $MaxSignIns

    $exchangeNames = @('exoAcceptedDomains', 'exoOrganizationConfig', 'exoMailboxes', 'exoInboxRules', 'exoTransportRules', 'exoOutboundSpam', 'exoAuditBypass', 'exoDkim', 'exoAntiPhish', 'exoSafeLinks')
    $exchangeReason = ''
    $exchangeCode = ''
    $exchangeMessage = ''
    if ($SkipExchange) {
        $exchangeReason = 'Exchange Online was skipped by choice.'
        $exchangeCode = 'Skipped'
    }
    else {
        try {
            Invoke-StepNote -Step ExchangeSignIn
            $exchangeCode = [string](Connect-ExchangeReadOnly)
            if ($exchangeCode -eq '') {
                $exchangeSections = Get-ExchangeSectionSet
                foreach ($name in $exchangeSections.Keys) { $sections[$name] = $exchangeSections[$name] }
            }
            else {
                # The Exchange Online session is not known to be for this tenant, so
                # nothing is read through it. The wording is fixed, in Get-SectionProblem.
                $exchangeReason = (Get-SectionProblem -Section ([pscustomobject]@{ reason = ''; code = $exchangeCode })).Text
                Invoke-StepNote -Problem 'The Exchange Online session is not for the tenant that is being read, so the mail checks were not read.'
            }
        }
        catch {
            # A cancelled sign-in is not a fault in the service. Say which of the two it was.
            $failure = Get-FailureInfo -ErrorRecord $_
            $exchangeCode = [string]$failure.Code
            $exchangeMessage = [string]$failure.ServiceMessage
            if ($exchangeCode -eq 'SignInCancelled') {
                $exchangeReason = 'The sign-in to Exchange Online was cancelled before it finished.'
                Invoke-StepNote -Problem 'The sign-in to Exchange Online was cancelled, so the mail checks were not read.'
            }
            else {
                $exchangeReason = "Exchange Online could not be reached. $($failure.Reason)"
                Invoke-StepNote -Problem 'Exchange Online could not be reached, so the mail checks were not read.'
            }
        }
    }
    if (-not [string]::IsNullOrWhiteSpace($exchangeReason)) {
        foreach ($name in $exchangeNames) {
            $sections[$name] = [pscustomobject][ordered]@{ status = 'Skipped'; reason = $exchangeReason; data = $null; code = $exchangeCode; serviceMessage = $exchangeMessage }
        }
    }

    if ($SkipDns) {
        $sections.dns = [pscustomobject][ordered]@{ status = 'Skipped'; reason = 'DNS lookups were skipped by choice.'; data = $null; code = 'Skipped'; serviceMessage = '' }
    }
    else {
        Invoke-StepNote -Step Dns
        $dnsSections = Get-DnsSectionSet -DomainSection $sections.domains -DnsServer $DnsServer
        $sections.dns = $dnsSections.dns
    }

    $tenant = [pscustomobject][ordered]@{ id = ''; displayName = ''; defaultDomain = '' }
    if ($sections.organization.status -eq 'Ok') {
        $tenant = [pscustomobject][ordered]@{
            id            = [string]$sections.organization.data.id
            displayName   = [string]$sections.organization.data.displayName
            defaultDomain = [string]$sections.organization.data.defaultDomain
        }
    }

    return [pscustomobject][ordered]@{
        schemaVersion = $script:SnapshotSchemaVersion
        tool          = [pscustomobject][ordered]@{ name = $script:ToolName; version = $script:ToolVersion }
        collectedAt   = ConvertTo-IsoText ([datetime]::UtcNow)
        signedInAs    = $signedInAs
        tenant        = $tenant
        options       = [pscustomobject][ordered]@{
            skipExchange  = [bool]$SkipExchange
            skipDns       = [bool]$SkipDns
            signInLogDays = $SignInLogDays
            maxSignIns    = $MaxSignIns
            dnsServer     = [string]$DnsServer
        }
        sections      = [pscustomobject]$sections
    }
}
