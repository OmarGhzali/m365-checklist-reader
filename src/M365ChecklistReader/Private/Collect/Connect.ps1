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

# The versions of Microsoft's two modules that were tested together, by loading them
# and not by a live sign-in. The app and the documents give these to install.
$script:TestedModule = @{ Graph = '2.41.2'; Exchange = '3.11.1' }

# The lowest versions that the tool takes, because Microsoft stops older ones:
# - Microsoft Graph PowerShell 2.36.0 and older cannot sign in through a browser
#   from 23 February 2027.
#   https://devblogs.microsoft.com/microsoft365dev/upcoming-security-change-to-microsoft-graph-powershell-interactive-sign-in/
# - Exchange Online PowerShell needs 3.10.1 or newer from 31 March 2027.
#   https://techcommunity.microsoft.com/blog/exchange/action-required-upgrade-exchangeonlinemanagement-powershell-module-to-version-3-/4561418
$script:LowestModule = @{ Graph = '2.37.0'; Exchange = '3.10.1' }

# Pairs, Graph then Exchange Online, that cannot sign in to Exchange Online in
# Windows PowerShell 5.1. Each was tested on 23 December 2026: with that Graph
# version loaded first, .NET cannot compile the method that signs in.
# https://github.com/microsoftgraph/msgraph-sdk-powershell/issues/3576
$script:FailingModulePair = @(
    '2.35.1|3.11.1', '2.36.1|3.11.1', '2.38.0|3.11.1', '2.40.0|3.11.1', '2.42.0|3.11.1'
    '2.35.1|3.9.2', '2.40.0|3.9.2', '2.41.1|3.9.2', '2.41.2|3.9.2', '2.42.0|3.9.2'
)

function Get-PowerShellEdition {
    # Desktop is Windows PowerShell 5.1. Core is PowerShell 7.
    param()

    return [string]$PSVersionTable.PSEdition
}

function Get-ModulePairState {
    # What is known about two versions together: Tested, Fails or NotTried. Returns ''
    # when a version is not known. A pair that nobody tried is never stopped.
    param(
        [string]$GraphVersion,
        [string]$ExchangeVersion,
        [string]$Edition = (Get-PowerShellEdition)
    )

    foreach ($version in @($GraphVersion, $ExchangeVersion)) {
        if ([string]::IsNullOrWhiteSpace($version) -or $version -match '^0(\.0)*$') { return '' }
    }
    if ($GraphVersion -eq $script:TestedModule.Graph -and $ExchangeVersion -eq $script:TestedModule.Exchange) { return 'Tested' }
    if ($Edition -ne 'Core' -and $script:FailingModulePair -contains "$GraphVersion|$ExchangeVersion") { return 'Fails' }
    return 'NotTried'
}

function Invoke-TestedModuleImport {
    # Loads the tested version of one of the two modules, when it is installed.
    # Without this, PowerShell takes the newest version it finds. A module that this
    # PowerShell has loaded already is left alone, and so is its session. When the
    # tested version is not there, PowerShell chooses as usual.
    # The letter in brackets matters. Asked for a full name, Get-Command loads the
    # newest module that has it, even with -ListImported. A pattern loads nothing.
    param([Parameter(Mandatory = $true)][ValidateSet('Graph', 'Exchange')][string]$Name)

    try {
        if ($Name -eq 'Graph') {
            if ($null -eq (Get-Command -Name 'Connect-MgGrap[h]' -ListImported -ErrorAction SilentlyContinue)) {
                Import-Module -Name 'Microsoft.Graph.Authentication' -RequiredVersion $script:TestedModule.Graph -Global -ErrorAction Stop
            }
        }
        elseif ($null -eq (Get-Command -Name 'Connect-ExchangeOnlin[e]' -ListImported -ErrorAction SilentlyContinue)) {
            Import-Module -Name 'ExchangeOnlineManagement' -RequiredVersion $script:TestedModule.Exchange -Global -ErrorAction Stop
        }
    }
    catch {
        Write-Verbose "The tested version of the $Name module was not loaded. PowerShell chooses the version."
    }
}

function Get-CommandVersion {
    # The version of the module that a command comes from, or nothing.
    param($Command)

    if ($null -eq $Command) {
        return $null
    }
    return $Command.Version
}

function Get-ModuleInstallCommand {
    # The command that installs the tested version of a module, as text to show.
    # The tool never runs it. Every message and the window take it from here.
    # The tested version and not the newest one, which may fail with the other module.
    # -Beside is for a PC that has another version already: without -Force the
    # command would stop there.
    param(
        [Parameter(Mandatory = $true)][ValidateSet('Graph', 'Exchange')][string]$Name,
        [switch]$Beside
    )

    $moduleName = $(if ($Name -eq 'Exchange') { 'ExchangeOnlineManagement' } else { 'Microsoft.Graph.Authentication' })
    $command = "Install-Module $moduleName -RequiredVersion $($script:TestedModule[$Name]) -Repository PSGallery -Scope CurrentUser"
    if ($Beside) { return "$command -Force" }
    return $command
}

function Get-ModuleVersionProblem {
    # Says, in plain words, that a module is older than the lowest version above.
    # Returns '' when the version is new enough, or is not known.
    param(
        [Parameter(Mandatory = $true)][string]$ModuleName,
        $Version
    )

    if ($null -eq $Version -or [string]$Version -eq '' -or [int]$Version.Major -eq 0) {
        return ''
    }
    $key = $(if ($ModuleName -eq 'ExchangeOnlineManagement') { 'Exchange' } else { 'Graph' })
    if ($Version -ge $script:LowestModule[$key]) {
        return ''
    }
    $command = Get-ModuleInstallCommand -Name $key -Beside
    return (Get-Text -Id 'failure.moduleVersion' -Value (ConvertTo-LtrValue -Text $ModuleName), ([string]$Version), $script:LowestModule[$key], (ConvertTo-LtrValue -Text $command))
}

function Test-GraphSessionOpen {
    # Whether this PowerShell holds a Microsoft Graph session now. If that cannot be
    # found out, the answer is no.
    param()

    try {
        return ($null -ne (Get-MgContext))
    }
    catch {
        return $false
    }
}

function Test-ExchangeSessionOpen {
    # Whether this PowerShell holds a connected Exchange Online session now.
    param()

    try {
        return (@(Get-ConnectionInformation | Where-Object { [string]$_.State -eq 'Connected' }).Count -gt 0)
    }
    catch {
        return $false
    }
}

function Connect-GraphReadOnly {
    # Uses the current Microsoft Graph session if there is one. Otherwise signs in with read scopes.
    param([string]$TenantId)

    # A sign-in that an earlier run started is no longer followed.
    $script:SessionOpened.GraphStarted = $false
    $script:SessionOpened.ExchangeStarted = $false
    # Before anything else can load a version of the module.
    Invoke-TestedModuleImport -Name Graph
    if ($null -eq (Get-Command -Name 'Invoke-MgGraphRequest' -ErrorAction SilentlyContinue)) {
        throw (Get-ToolFailure -Code ModuleMissing -Message (Get-Text -Id 'failure.graphModuleMissing' -Value (ConvertTo-LtrValue -Text (Get-ModuleInstallCommand -Name Graph))))
    }
    $versionProblem = Get-ModuleVersionProblem -ModuleName 'Microsoft.Graph.Authentication' -Version (Get-CommandVersion -Command (Get-Command -Name 'Connect-MgGraph' -ErrorAction SilentlyContinue))
    if ($versionProblem -ne '') {
        throw (Get-ToolFailure -Code ModuleVersion -Message $versionProblem)
    }

    $scopes = @(Get-GraphScopeName)
    $context = Get-MgContext
    if ($null -ne $context -and -not [string]::IsNullOrWhiteSpace($TenantId)) {
        # A session gives its tenant as an ID. So the two can be compared only
        # when the person gave an ID too, and not a domain name.
        $wanted = $TenantId.Trim().TrimStart('{').TrimEnd('}')
        if ($wanted -match '^[0-9A-Fa-f]{8}(-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}$') {
            if (([string]$context.TenantId).Trim() -ne $wanted) {
                throw (Get-ToolFailure -Code OtherTenant -Message (Get-Text -Id 'failure.otherTenant' -Value (ConvertTo-LtrValue -Text ([string]$context.TenantId)), (ConvertTo-LtrValue -Text $TenantId)))
            }
        }
        else {
            Write-Warning "The current Microsoft Graph session is for tenant $($context.TenantId). The tool cannot tell whether that is $wanted, because a session gives its tenant as an ID. Check the name of the tenant at the top of the report."
        }
    }
    if ($null -eq $context) {
        # ContextScope Process keeps this sign-in inside this PowerShell process. It is not
        # saved for later, and ending it does not sign other PowerShell windows out.
        $parameters = @{ Scopes = $scopes; NoWelcome = $true; ContextScope = 'Process'; ErrorAction = 'Stop' }
        if (-not [string]::IsNullOrWhiteSpace($TenantId)) { $parameters.TenantId = $TenantId }
        # There was no session before this line. So a session that exists after it
        # is one that the tool opened, and -SignOut may end it. That is recorded in
        # a finally block, because a read that is stopped during the sign-in never
        # reaches the line after it, and the sign-in may still complete.
        $script:SessionOpened.GraphStarted = $true
        $returned = $false
        try {
            Connect-MgGraph @parameters
            $returned = $true
        }
        finally {
            if ($returned -or (Test-GraphSessionOpen)) { $script:SessionOpened.Graph = $true }
        }
        $context = Get-MgContext
    }

    $script:GraphHost = Get-GraphHostName -Environment ([string]$context.Environment)

    $granted = @(Get-ItemList $context.Scopes)
    $missing = @($scopes | Where-Object { $granted -notcontains $_ })
    if ($missing.Count -gt 0) {
        Write-Warning "The Microsoft Graph session does not have these scopes: $($missing -join ', '). The checks that need them will be reported as NotAvailable."
    }
    # Every scope that is not known to be for reading is named. A list of the ones
    # that write would miss some: Directory.AccessAsUser.All and User.Invite.All do
    # not have the word write in their names.
    $otherScopes = @($granted | Where-Object { $_ -notmatch '\.Read(Basic)?(\.|$)' -and @('openid', 'profile', 'email', 'offline_access') -notcontains $_ })
    if ($otherScopes.Count -gt 0) {
        Write-Warning "The Microsoft Graph session holds scopes that may allow more than reading: $($otherScopes -join ', '). The tool does not use them. For a read-only session, disconnect and let the tool sign in."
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

function Test-ExchangeOlderSignIn {
    # Whether the installed ExchangeOnlineManagement module can be told to sign in
    # with its older sign-in window. Newer versions of the module sign in through
    # the Windows account broker (WAM) and have a DisableWAM switch to turn that off.
    # Versions from before that have no such switch, and none is needed there.
    param()

    $command = Get-Command -Name 'Connect-ExchangeOnline' -ErrorAction SilentlyContinue
    if ($null -eq $command -or $null -eq $command.Parameters) {
        return $false
    }
    return [bool]$command.Parameters.ContainsKey('DisableWAM')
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
    #
    # -OlderSignIn asks the module for its older sign-in window. It is a thing to
    # try when the usual sign-in window closes by itself. Nothing shows that it helps.
    param([switch]$OlderSignIn)

    Invoke-TestedModuleImport -Name Exchange
    if ($null -eq (Get-Command -Name 'Connect-ExchangeOnline' -ErrorAction SilentlyContinue)) {
        throw (Get-ToolFailure -Code ModuleMissing -Message (Get-Text -Id 'failure.exchangeModuleMissing' -Value (ConvertTo-LtrValue -Text (Get-ModuleInstallCommand -Name Exchange))))
    }
    $versionProblem = Get-ModuleVersionProblem -ModuleName 'ExchangeOnlineManagement' -Version (Get-CommandVersion -Command (Get-Command -Name 'Connect-ExchangeOnline' -ErrorAction SilentlyContinue))
    if ($versionProblem -ne '') {
        throw (Get-ToolFailure -Code ModuleVersion -Message $versionProblem)
    }
    $graphVersion = [string](Get-CommandVersion -Command (Get-Command -Name 'Connect-MgGraph' -ErrorAction SilentlyContinue))
    $exchangeVersion = [string](Get-CommandVersion -Command (Get-Command -Name 'Connect-ExchangeOnline' -ErrorAction SilentlyContinue))
    $pair = Get-ModulePairState -GraphVersion $graphVersion -ExchangeVersion $exchangeVersion
    if ($pair -eq 'Fails') {
        throw (Get-ToolFailure -Code ModuleVersion -Message (Get-Text -Id 'failure.modulePair' -Value (ConvertTo-LtrValue -Text "Microsoft.Graph.Authentication $graphVersion"), (ConvertTo-LtrValue -Text "ExchangeOnlineManagement $exchangeVersion")))
    }
    if ($pair -eq 'NotTried') {
        Write-Warning "The tool was not tried with Microsoft.Graph.Authentication $graphVersion and ExchangeOnlineManagement $exchangeVersion together. It goes on. If the sign-in to Exchange Online fails, install the versions that the README names."
    }
    $graphTenantId = ''
    $context = Get-MgContext
    if ($null -ne $context) {
        $graphTenantId = ([string]$context.TenantId).Trim()
    }
    if ($graphTenantId -eq '' -or $null -eq (Get-Command -Name 'Get-ConnectionInformation' -ErrorAction SilentlyContinue)) {
        return 'ExchangeTenantUnknown'
    }

    $state = Get-ExchangeTenantState -GraphTenantId $graphTenantId
    if ($state -eq 'None') {
        # No account is named. The person chooses it in Microsoft's sign-in window,
        # and the tenant is checked below, after the sign-in.
        $parameters = @{ ShowBanner = $false; ErrorAction = 'Stop' }
        if ($OlderSignIn) {
            if (Test-ExchangeOlderSignIn) {
                $parameters.DisableWAM = $true
            }
            else {
                Write-Warning 'This version of the ExchangeOnlineManagement module has no switch for the older sign-in window, so its usual sign-in is used.'
            }
        }
        # As for Microsoft Graph: there was no session before this line, so one that
        # exists after it is the tool's own, even if the sign-in did not return.
        $script:SessionOpened.ExchangeStarted = $true
        $returned = $false
        try {
            Connect-ExchangeOnline @parameters
            $returned = $true
        }
        finally {
            if ($returned -or (Test-ExchangeSessionOpen)) { $script:SessionOpened.Exchange = $true }
        }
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