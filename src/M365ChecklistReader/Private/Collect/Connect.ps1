# Sign-in helpers. The tool asks for read scopes only, and never stores a token.

function Get-GraphScopeName {
    return @((Get-M365ChecklistPermission) | ForEach-Object { $_.Scope })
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

function Connect-ExchangeReadOnly {
    # Uses the current Exchange Online session if there is one. Otherwise signs in.
    # What the session may do depends on the roles of the account. Use a read-only role.
    param()

    if ($null -eq (Get-Command -Name 'Connect-ExchangeOnline' -ErrorAction SilentlyContinue)) {
        throw 'The ExchangeOnlineManagement module is needed for the mail checks. Install it, or pass -SkipExchange.'
    }
    $existing = @()
    if ($null -ne (Get-Command -Name 'Get-ConnectionInformation' -ErrorAction SilentlyContinue)) {
        $existing = @(Get-ConnectionInformation | Where-Object { [string]$_.State -eq 'Connected' })
    }
    if ($existing.Count -eq 0) {
        Connect-ExchangeOnline -ShowBanner:$false -ErrorAction Stop
        $script:SessionOpened.Exchange = $true
    }
}
