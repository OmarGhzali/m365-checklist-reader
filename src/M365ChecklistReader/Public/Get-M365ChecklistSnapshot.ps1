function Get-M365ChecklistSnapshot {
    <#
    .SYNOPSIS
    Reads a Microsoft 365 tenant and returns the raw data as one snapshot object.

    .DESCRIPTION
    Signs in to Microsoft Graph with read scopes, and then to Exchange Online, unless
    a session already exists. Both sign-ins come before anything is read. Then it
    reads the data the 24 checks need. It only reads. It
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

    .PARAMETER OlderExchangeSignIn
    Ask the ExchangeOnlineManagement module for its older sign-in window, by its
    DisableWAM switch. Something to try when the Exchange Online sign-in window
    closes by itself. It is not known to help. A module without that switch
    signs in as usual, and a warning says so.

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
        [string]$DnsServer,
        [switch]$OlderExchangeSignIn
    )

    if (-not $SkipDns -and -not [string]::IsNullOrWhiteSpace($DnsServer) -and -not (Test-DnsServerName -Name $DnsServer)) {
        throw (Get-ToolFailure -Code DnsServerNotValid -Message 'The DNS server must be an IP address or a host name.')
    }

    Invoke-StepNote -Step GraphSignIn
    Connect-GraphReadOnly -TenantId $TenantId
    # Who made the read. The session already knows, so this needs no extra permission.
    $signedInAs = ''
    $context = Get-MgContext
    if ($null -ne $context) { $signedInAs = [string]$context.Account }

    # The sign-in to Exchange Online comes straight after the first one, before the
    # long read. If it does not finish, the person knows at once and can choose to
    # stop. Nothing is read from Exchange Online until Connect-ExchangeReadOnly has
    # found that its session is for the same tenant as the Microsoft Graph session.
    $exchangeNames = @('exoAcceptedDomains', 'exoOrganizationConfig', 'exoMailboxes', 'exoRecipients', 'exoInboxRules', 'exoTransportRules', 'exoOutboundSpam', 'exoAuditBypass', 'exoDkim', 'exoAntiPhish', 'exoSafeLinks')
    $exchangeReason = ''
    $exchangeCode = ''
    $exchangeMessage = ''
    $olderAvailable = $false
    if ($SkipExchange) {
        $exchangeReason = 'Exchange Online was skipped by choice.'
        $exchangeCode = 'Skipped'
    }
    else {
        try {
            Invoke-StepNote -Step ExchangeSignIn
            if ($OlderExchangeSignIn) { $olderAvailable = [bool](Test-ExchangeOlderSignIn) }
            $exchangeCode = [string](Connect-ExchangeReadOnly -OlderSignIn:$OlderExchangeSignIn)
            if ($exchangeCode -ne '') {
                # The Exchange Online session is not known to be for this tenant, so
                # nothing is read through it. The wording is fixed, in Get-SectionProblem.
                $exchangeReason = (Get-SectionProblem -Section ([pscustomobject]@{ reason = ''; code = $exchangeCode })).Text
                Invoke-StepNote -Problem 'The Exchange Online session is not for the tenant that is being read, so the mail checks will not be read.' -Notice $exchangeCode
            }
        }
        catch {
            # A sign-in that did not finish is not a fault in the service. Say which
            # of the two it was. The tool cannot know why the sign-in did not finish,
            # so it never says that the person cancelled it.
            $failure = Get-FailureInfo -ErrorRecord $_
            $exchangeCode = [string]$failure.Code
            $exchangeMessage = [string]$failure.ServiceMessage
            if ($exchangeCode -eq 'SignInCancelled') {
                $exchangeReason = 'The sign-in to Exchange Online did not finish.'
                Invoke-StepNote -Problem 'The sign-in to Exchange Online did not finish, so the mail checks will not be read.' -Notice $exchangeCode
            }
            else {
                $exchangeReason = "Exchange Online could not be reached. $($failure.Reason)"
                Invoke-StepNote -Problem 'Exchange Online could not be reached, so the mail checks will not be read.' -Notice 'ExchangeNotReached'
            }
        }
    }

    $sections = Get-GraphSectionSet -SignInLogDays $SignInLogDays -MaxSignIns $MaxSignIns

    if ([string]::IsNullOrWhiteSpace($exchangeReason)) {
        $exchangeSections = Get-ExchangeSectionSet
        foreach ($name in $exchangeSections.Keys) { $sections[$name] = $exchangeSections[$name] }
    }
    else {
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
            # Whether the older sign-in window was asked for, and whether the
            # installed module had the switch for it.
            olderExchangeSignIn          = [bool]$OlderExchangeSignIn
            olderExchangeSignInAvailable = [bool]$olderAvailable
        }
        sections      = [pscustomobject]$sections
    }
}
