# Sign-in helpers. The tool asks for read scopes only, and never stores a token.

function Get-GraphScopeName {
    return @((Get-M365ChecklistPermission) | ForEach-Object { $_.Scope })
}

function Get-GraphHostName {
    # The Microsoft Graph host of a cloud, by the name the session gives its cloud.
    # A name that is not known gets the worldwide host, so a next-page link to
    # any other host is refused.
    param([string]$Environment)

    switch ($Environment) {
        'USGov' { return 'graph.microsoft.us' }
        'USGovDoD' { return 'dod-graph.microsoft.us' }
        'China' { return 'microsoftgraph.chinacloudapi.cn' }
    }
    return 'graph.microsoft.com'
}

function Connect-GraphReadOnly {
    # Uses the current Microsoft Graph session if there is one. Otherwise signs in with read scopes.
    param([string]$TenantId)

    if ($null -eq (Get-Command -Name 'Invoke-MgGraphRequest' -ErrorAction SilentlyContinue)) {
        throw 'The Microsoft.Graph.Authentication module is needed to read a tenant. Install it, or pass -SnapshotPath to evaluate a saved snapshot.'
    }

    $scopes = @(Get-GraphScopeName)
    $context = Get-MgContext
    if ($null -ne $context -and -not [string]::IsNullOrWhiteSpace($TenantId) -and [string]$context.TenantId -ne $TenantId) {
        throw "The current Microsoft Graph session is for tenant $($context.TenantId), not $TenantId. Disconnect it first."
    }
    if ($null -eq $context) {
        # ContextScope Process keeps this sign-in inside this PowerShell process. It is not
        # saved for later, and ending it does not sign other PowerShell windows out.
        $parameters = @{ Scopes = $scopes; NoWelcome = $true; ContextScope = 'Process'; ErrorAction = 'Stop' }
        if (-not [string]::IsNullOrWhiteSpace($TenantId)) { $parameters.TenantId = $TenantId }
        Connect-MgGraph @parameters
        # The tool opened this session itself, so -SignOut may end it.
        $script:SessionOpened.Graph = $true
        $context = Get-MgContext
    }

    $script:GraphHost = Get-GraphHostName -Environment ([string]$context.Environment)

    $granted = @(Get-ItemList $context.Scopes)
    $missing = @($scopes | Where-Object { $granted -notcontains $_ })
    if ($missing.Count -gt 0) {
        Write-Warning "The Microsoft Graph session does not have these scopes: $($missing -join ', '). The checks that need them will be reported as NotAvailable."
    }
    $writeScopes = @($granted | Where-Object { $_ -match 'ReadWrite|FullControl|\.Send|\.Manage' })
    if ($writeScopes.Count -gt 0) {
        Write-Warning "The Microsoft Graph session holds scopes that allow changes: $($writeScopes -join ', '). The tool does not use them. For a read-only session, disconnect and let the tool sign in."
    }
}

function Get-ExchangeTenantState {
    # Compares the tenant of every connected Exchange Online session with the
    # tenant of the Microsoft Graph session.
    #   None     : there is no connected Exchange Online session.
    #   Same     : every connected session is for the Graph tenant.
    #   Other    : at least one connected session is for another tenant.
    #   NotKnown : a session does not say which tenant it is for.
    param([string]$GraphTenantId)

    $sessions = @(Get-ConnectionInformation | Where-Object { [string]$_.State -eq 'Connected' })
    if ($sessions.Count -eq 0) {
        return 'None'
    }
    $state = 'Same'
    foreach ($session in $sessions) {
        $tenant = ([string]$session.TenantID).Trim()
        if ($tenant -eq '') {
            if ($state -eq 'Same') { $state = 'NotKnown' }
        }
        elseif ($tenant -ne $GraphTenantId.Trim()) {
            # -ne on text ignores case, as tenant IDs must be compared.
            $state = 'Other'
        }
    }
    return $state
}

function Connect-ExchangeReadOnly {
    # Uses the current Exchange Online session if there is one. Otherwise signs in.
    # What the session may do depends on the roles of the account. Use a read-only role.
    #
    # Exchange Online must be read from the same tenant as Microsoft Graph. A person
    # who looks after two tenants may have a session open for the other one. Its
    # mailboxes must never be written into this tenant's report. So the tenant of
    # the Exchange Online session is compared with the tenant of the Graph session,
    # before a session is reused and after a new one is opened.
    #
    # Returns '' when the session is for the right tenant. Otherwise returns a code,
    # and nothing may be read from Exchange Online:
    #   ExchangeOtherTenant   : a session is for another tenant.
    #   ExchangeTenantUnknown : the tenant of a session could not be established.
    param()

    if ($null -eq (Get-Command -Name 'Connect-ExchangeOnline' -ErrorAction SilentlyContinue)) {
        throw 'The ExchangeOnlineManagement module is needed for the mail checks. Install it, or pass -SkipExchange.'
    }
    $graphTenantId = ''
    $account = ''
    $context = Get-MgContext
    if ($null -ne $context) {
        $graphTenantId = ([string]$context.TenantId).Trim()
        $account = ([string]$context.Account).Trim()
    }
    if ($graphTenantId -eq '' -or $null -eq (Get-Command -Name 'Get-ConnectionInformation' -ErrorAction SilentlyContinue)) {
        return 'ExchangeTenantUnknown'
    }

    $state = Get-ExchangeTenantState -GraphTenantId $graphTenantId
    if ($state -eq 'None') {
        $parameters = @{ ShowBanner = $false; ErrorAction = 'Stop' }
        # Offer the account that signed in to Microsoft Graph, so that the second
        # sign-in is less likely to be made with an account of another tenant.
        if ($account -match '^[^@\s]+@[^@\s]+\.[^@\s]+$') { $parameters.UserPrincipalName = $account }
        Connect-ExchangeOnline @parameters
        # The tool opened this session itself, so it may end it.
        $script:SessionOpened.Exchange = $true
        $state = Get-ExchangeTenantState -GraphTenantId $graphTenantId
        if ($state -ne 'Same') {
            # The new session is for the wrong tenant, or does not say. End it now,
            # so that nothing can be read through it.
            Invoke-SessionSignOut -ExchangeOnly | Out-Null
        }
    }
    switch ($state) {
        'Same' { return '' }
        'Other' { return 'ExchangeOtherTenant' }
    }
    return 'ExchangeTenantUnknown'
}