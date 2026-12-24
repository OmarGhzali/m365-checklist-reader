# Stand-ins for Microsoft Graph, Exchange Online and DNS, used by the collector tests.
# They return canned data and record every call. Nothing leaves the computer and nobody signs in.
# The functions are global on purpose, so that the module finds them in place of the real commands.

function Install-CollectorStub {
    # By default the stand-ins behave as if a session is open already, and a sign-in
    # is an error. With -NotConnected there is no session until the stand-in for
    # Connect- is called. That stand-in only sets a flag. Nobody signs in.
    # With -CancelExchange the stand-in for the Exchange Online sign-in fails the way
    # the real one does when the person closes the sign-in window.
    # -ExchangeTenant is the tenant of the Exchange Online session that is open
    # already. -ConnectTenant is the tenant that a new Exchange Online sign-in lands
    # in. Both are the tenant of the Microsoft Graph stand-in unless given. An empty
    # value stands for a session that does not say which tenant it is for.
    # With -NoOlderSignIn the stand-in for the Exchange Online sign-in has no
    # DisableWAM switch, like a version of the module from before that switch.
    param(
        [switch]$NotConnected,
        [switch]$CancelExchange,
        [switch]$NoOlderSignIn,
        # -NoRecipients makes the read of mail contacts and groups fail.
        # -NoGroups makes only the read of Microsoft 365 groups fail.
        [switch]$NoRecipients,
        [switch]$NoGroups,
        # -FailUri makes every Microsoft Graph request whose address is like it
        # fail, as a read that is refused does.
        [string]$FailUri = '',
        # -NoOrganizationConfig makes Exchange Online return no organisation
        # configuration. -NoConsentSetting makes the authorization policy come
        # back without the part that says what users may approve.
        [switch]$NoOrganizationConfig,
        [switch]$NoConsentSetting,
        # -NotSaid names yes or no values that the stand-ins leave out of their
        # answers, as a service may do. The answer itself comes back.
        [string[]]$NotSaid = @(),
        # -OpenThenFail makes the stand-in for that sign-in open its session and
        # then fail, as a sign-in does that completes after the read was stopped.
        [ValidateSet('', 'Graph', 'Exchange')][string]$OpenThenFail = '',
        # -WithRegistration makes the report of registered sign-in methods readable.
        # Without it that read fails, with a made-up token in the message.
        [switch]$WithRegistration,
        [AllowEmptyString()][string]$ExchangeTenant = '00000000-0000-0000-0000-00000000aaaa',
        [AllowEmptyString()][string]$ConnectTenant = '00000000-0000-0000-0000-00000000aaaa'
    )

    $global:M365StubCalls = New-Object 'System.Collections.Generic.List[object]'
    $global:M365StubNoRecipients = [bool]$NoRecipients
    $global:M365StubNoGroups = [bool]$NoGroups
    $global:M365StubFailUri = $FailUri
    $global:M365StubNoOrganizationConfig = [bool]$NoOrganizationConfig
    $global:M365StubNoConsentSetting = [bool]$NoConsentSetting
    $global:M365StubWithRegistration = [bool]$WithRegistration
    $global:M365StubNotSaid = @($NotSaid)
    $global:M365StubSession = @{
        MayConnect     = [bool]$NotConnected
        Graph          = (-not $NotConnected)
        Exchange       = (-not $NotConnected)
        CancelExchange = [bool]$CancelExchange
        OpenThenFail   = $OpenThenFail
        ExchangeTenant = $ExchangeTenant
        ConnectTenant  = $ConnectTenant
    }

    function global:Get-MgContext {
        if (-not $global:M365StubSession.Graph) { return $null }
        return [pscustomobject]@{
            TenantId = '00000000-0000-0000-0000-00000000aaaa'
            Account  = 'reader@example.com'
            Scopes   = @('Directory.Read.All', 'Policy.Read.All', 'RoleManagement.Read.Directory', 'AuditLog.Read.All')
        }
    }

    # The stand-ins for the two sign-ins take the arguments that the tool is
    # allowed to pass, and no other: an argument that is not declared here makes
    # the call fail. Bound is every argument that was passed, with its value.
    function global:Connect-MgGraph {
        [CmdletBinding()]
        param($Scopes, $TenantId, [switch]$NoWelcome, $ContextScope)
        if (-not $global:M365StubSession.MayConnect) { throw 'The tests must never sign in to Microsoft Graph.' }
        $bound = @($PSBoundParameters.Keys | Sort-Object | ForEach-Object { "$_=$(@($PSBoundParameters[$_]) -join ',')" }) -join ';'
        $global:M365StubCalls.Add([pscustomobject]@{ Command = 'Connect-MgGraph'; Scopes = @($Scopes); Bound = $bound })
        $global:M365StubSession.Graph = $true
        if ($global:M365StubSession.OpenThenFail -eq 'Graph') { throw (New-Object System.InvalidOperationException 'The operation was stopped.') }
    }

    function global:Connect-ExchangeOnline {
        [CmdletBinding()]
        param([switch]$ShowBanner, $UserPrincipalName, [switch]$DisableWAM)
        if (-not $global:M365StubSession.MayConnect) { throw 'The tests must never sign in to Exchange Online.' }
        $bound = @($PSBoundParameters.Keys | Sort-Object | ForEach-Object { "$_=$(@($PSBoundParameters[$_]) -join ',')" }) -join ';'
        $global:M365StubCalls.Add([pscustomobject]@{ Command = 'Connect-ExchangeOnline'; UserPrincipalName = [string]$UserPrincipalName; DisableWAM = [bool]$DisableWAM; Given = @($PSBoundParameters.Keys | Where-Object { $_ -ne 'ErrorAction' } | Sort-Object); Bound = $bound })
        if ($global:M365StubSession.CancelExchange) { throw (New-Object System.InvalidOperationException 'User canceled authentication.') }
        $global:M365StubSession.Exchange = $true
        $global:M365StubSession.ExchangeTenant = $global:M365StubSession.ConnectTenant
        if ($global:M365StubSession.OpenThenFail -eq 'Exchange') { throw (New-Object System.InvalidOperationException 'The operation was stopped.') }
    }
    if ($NoOlderSignIn) {
        function global:Connect-ExchangeOnline {
            [CmdletBinding()]
            param([switch]$ShowBanner, $UserPrincipalName)
            if (-not $global:M365StubSession.MayConnect) { throw 'The tests must never sign in to Exchange Online.' }
            $bound = @($PSBoundParameters.Keys | Sort-Object | ForEach-Object { "$_=$(@($PSBoundParameters[$_]) -join ',')" }) -join ';'
            $global:M365StubCalls.Add([pscustomobject]@{ Command = 'Connect-ExchangeOnline'; UserPrincipalName = [string]$UserPrincipalName; DisableWAM = $false; Given = @($PSBoundParameters.Keys | Where-Object { $_ -ne 'ErrorAction' } | Sort-Object); Bound = $bound })
            $global:M365StubSession.Exchange = $true
            $global:M365StubSession.ExchangeTenant = $global:M365StubSession.ConnectTenant
        }
    }

    function global:Disconnect-MgGraph {
        $global:M365StubCalls.Add([pscustomobject]@{ Command = 'Disconnect-MgGraph' })
        $global:M365StubSession.Graph = $false
        # The real command returns the context it ended. The tool must not pass it on.
        return [pscustomobject]@{ TenantId = '00000000-0000-0000-0000-00000000aaaa' }
    }

    function global:Disconnect-ExchangeOnline {
        param([switch]$Confirm)
        $global:M365StubCalls.Add([pscustomobject]@{ Command = 'Disconnect-ExchangeOnline'; Confirm = [bool]$Confirm })
        $global:M365StubSession.Exchange = $false
    }

    function global:Get-ConnectionInformation {
        if (-not $global:M365StubSession.Exchange) { return }
        # Upper case, as a tenant ID may be written either way.
        return [pscustomobject]@{ State = 'Connected'; TenantID = ([string]$global:M365StubSession.ExchangeTenant).ToUpperInvariant() }
    }

    function global:Invoke-MgGraphRequest {
        param($Method, $Uri, $OutputType)

        $global:M365StubCalls.Add([pscustomobject]@{ Command = 'Invoke-MgGraphRequest'; Method = [string]$Method; Uri = [string]$Uri })
        if ($global:M365StubFailUri -ne '' -and $Uri -like $global:M365StubFailUri) {
            throw 'Response status code does not indicate success: Forbidden (Forbidden). Authorization_RequestDenied'
        }
        $userOne = '11111111-1111-1111-1111-111111111111'
        $userTwo = '22222222-2222-2222-2222-222222222222'
        $group = '77777777-0000-0000-0000-000000000001'
        $outsider = '99999999-9999-9999-9999-999999999999'
        $globalAdmin = '62e90394-69f5-4237-9190-012177145e10'
        $fakeToken = 'eyJhbGciOiJSUzI1NiIsInR5cCI6IkpXVCJ9.eyJhdWQiOiJodHRwczovL2dyYXBoLm1pY3Jvc29mdC5jb20ifQ.c2lnbmF0dXJl'

        if ($Uri -like '/v1.0/organization*') {
            return [pscustomobject]@{ value = @([pscustomobject]@{
                        id = '00000000-0000-0000-0000-00000000aaaa'; displayName = 'Example Trading Ltd'
                        verifiedDomains = @(
                            [pscustomobject]@{ name = 'example.com'; isDefault = $true; isInitial = $false }
                            [pscustomobject]@{ name = 'contoso.onmicrosoft.com'; isDefault = $false; isInitial = $true }
                        )
                    })
            }
        }
        if ($Uri.StartsWith('/v1.0/users?')) {
            return [pscustomobject]@{ value = @(
                    [pscustomobject]@{ id = $userOne; displayName = 'Ada Example'; userPrincipalName = 'ada@example.com'; userType = 'Member'; accountEnabled = $true; onPremisesSyncEnabled = $null }
                    [pscustomobject]@{ id = $userTwo; displayName = 'Ben Example'; userPrincipalName = 'ben@example.com'; userType = 'Member'; accountEnabled = $true; onPremisesSyncEnabled = $null }
                )
            }
        }
        if ($Uri.StartsWith('/v1.0/servicePrincipals?')) {
            return [pscustomobject]@{ value = @(
                    [pscustomobject]@{ id = 'sp-microsoft'; appId = 'app-microsoft'; displayName = 'Microsoft Graph'; appOwnerOrganizationId = 'f8cdef31-a31e-4b4a-93e4-5f571e91255a'; servicePrincipalType = 'Application'; accountEnabled = $true; createdDateTime = '2020-01-01T00:00:00Z' }
                    [pscustomobject]@{ id = 'sp-invoice'; appId = 'app-invoice'; displayName = 'Invoice Sync'; appOwnerOrganizationId = '00000000-0000-0000-0000-00000000aaaa'; servicePrincipalType = 'Application'; accountEnabled = $true; createdDateTime = '2025-03-01T10:05:00Z' }
                )
            }
        }
        if ($Uri -like '/v1.0/roleManagement/directory/roleDefinitions/*') {
            # A role that the list of roles leaves out has no name to give.
            throw 'Request_ResourceNotFound: the role definition does not exist.'
        }
        if ($Uri -like '/v1.0/roleManagement/directory/roleDefinitions*') {
            return [pscustomobject]@{ value = @(
                    [pscustomobject]@{ id = $globalAdmin; displayName = 'Global Administrator'; templateId = $globalAdmin }
                    [pscustomobject]@{ id = 'role-helpdesk'; displayName = 'Helpdesk Administrator'; templateId = 'role-helpdesk' }
                )
            }
        }
        if ($Uri -eq '/v1.0/roleManagement/directory/roleAssignments') {
            return [pscustomobject]@{ value = @(
                    [pscustomobject]@{ roleDefinitionId = $globalAdmin; principalId = $userOne; directoryScopeId = '/' }
                    [pscustomobject]@{ roleDefinitionId = $globalAdmin; principalId = $group; directoryScopeId = '/' }
                    [pscustomobject]@{ roleDefinitionId = 'role-helpdesk'; principalId = $outsider; directoryScopeId = '/' }
                    [pscustomobject]@{ roleDefinitionId = 'role-not-in-the-list'; principalId = 'sp-microsoft'; directoryScopeId = '/' }
                )
            }
        }
        if ($Uri -like '/v1.0/roleManagement/directory/roleEligibilityScheduleInstances*') {
            throw 'Forbidden: The tenant does not have a premium license. Code: AadPremiumLicenseRequired'
        }
        if ($Uri -like "/v1.0/groups/$group/transitiveMembers*") {
            return [pscustomobject]@{ value = @([pscustomobject]@{ id = $userTwo }) }
        }
        if ($Uri.StartsWith("/v1.0/groups/$group`?")) {
            return [pscustomobject]@{ id = $group; displayName = 'Tenant admins' }
        }
        if ($Uri -like '/v1.0/groups/*') {
            throw 'Request_ResourceNotFound: the resource does not exist.'
        }
        if ($Uri -like '/v1.0/policies/crossTenantAccessPolicy/partners*') {
            return [pscustomobject]@{ value = @([pscustomobject]@{ tenantId = '00000000-0000-0000-0000-00000000cccc'; isServiceProvider = $true }) }
        }
        if ($Uri -like '/v1.0/policies/identitySecurityDefaultsEnforcementPolicy*') {
            if ($global:M365StubNotSaid -contains 'SecurityDefaults') { return [pscustomobject]@{ id = 'securityDefaults' } }
            return [pscustomobject]@{ isEnabled = $true }
        }
        if ($Uri -like '/v1.0/identity/conditionalAccess/policies*') {
            throw 'Response status code does not indicate success: Forbidden (Forbidden). Authorization_RequestDenied'
        }
        if ($Uri -like '/v1.0/policies/authenticationMethodsPolicy*') {
            return [pscustomobject]@{
                policyMigrationState = 'migrationComplete'
                authenticationMethodConfigurations = @(
                    [pscustomobject]@{ id = 'Sms'; state = 'disabled'; includeTargets = @(); excludeTargets = @() }
                    [pscustomobject]@{ id = 'Voice'; state = 'disabled' }
                    [pscustomobject]@{ id = 'MicrosoftAuthenticator'; state = 'enabled'; includeTargets = @([pscustomobject]@{ targetType = 'group'; id = 'all_users' }); excludeTargets = @() }
                    [pscustomobject]@{ id = 'Fido2'; state = 'enabled'; includeTargets = @([pscustomobject]@{ targetType = 'group'; id = 'group-two' }, [pscustomobject]@{ targetType = 'group'; id = 'group-three' }); excludeTargets = @([pscustomobject]@{ targetType = 'group'; id = 'group-one' }) }
                )
            }
        }
        if ($Uri -like '/v1.0/policies/authorizationPolicy*') {
            if ($global:M365StubNoConsentSetting) { return [pscustomobject]@{ id = 'authorizationPolicy' } }
            return [pscustomobject]@{ defaultUserRolePermissions = [pscustomobject]@{ permissionGrantPoliciesAssigned = @() } }
        }
        if ($Uri -like '/v1.0/policies/adminConsentRequestPolicy*') {
            if ($global:M365StubNotSaid -contains 'ConsentWorkflow') { return [pscustomobject]@{ id = 'consent' } }
            return [pscustomobject]@{ isEnabled = $true }
        }
        if ($Uri -like '/v1.0/reports/authenticationMethods/userRegistrationDetails*' -and $global:M365StubWithRegistration) {
            return [pscustomobject]@{ value = @(
                    [pscustomobject]@{ userPrincipalName = 'ada@example.com'; isAdmin = $true; isMfaRegistered = $true; isMfaCapable = $true; methodsRegistered = @('microsoftAuthenticatorPush', 'fido2') }
                    [pscustomobject]@{ userPrincipalName = 'ben@example.com'; isAdmin = $false; isMfaRegistered = $true; isMfaCapable = $true; methodsRegistered = @('mobilePhone') }
                    [pscustomobject]@{ userPrincipalName = 'cara@example.com'; isAdmin = $false; isMfaRegistered = $false; isMfaCapable = $false; methodsRegistered = @() }
                )
            }
        }
        if ($Uri -like '/v1.0/reports/authenticationMethods/userRegistrationDetails*') {
            # The real command throws an exception, not plain text. Plain text is how the tool words its own reasons.
            throw (New-Object System.InvalidOperationException "The request failed. Authorization: Bearer $fakeToken")
        }
        if ($Uri -like '/v1.0/auditLogs/signIns*') {
            return [pscustomobject]@{
                value = @(
                    [pscustomobject]@{ createdDateTime = '2026-11-29T08:01:00Z'; userPrincipalName = 'ada@example.com'; appDisplayName = 'Office 365 Exchange Online'; clientAppUsed = 'Browser'; ipAddress = '192.0.2.10'; location = [pscustomobject]@{ countryOrRegion = 'GB' }; status = [pscustomobject]@{ errorCode = 0 } }
                    [pscustomobject]@{ createdDateTime = '2026-11-29T09:00:00Z'; userPrincipalName = 'ben@example.com'; appDisplayName = 'Microsoft Teams'; clientAppUsed = 'Mobile Apps and Desktop clients'; ipAddress = '192.0.2.11'; location = [pscustomobject]@{ countryOrRegion = 'GB' }; status = [pscustomobject]@{ errorCode = 0 } }
                )
                '@odata.nextLink' = 'https://graph.microsoft.com/v1.0/auditLogs/signIns?$skiptoken=page2'
            }
        }
        if ($Uri -eq 'https://graph.microsoft.com/v1.0/auditLogs/signIns?$skiptoken=page2') {
            return [pscustomobject]@{ value = @(
                    [pscustomobject]@{ createdDateTime = '2026-11-28T17:12:00Z'; userPrincipalName = 'ben@example.com'; appDisplayName = 'Office 365 Exchange Online'; clientAppUsed = 'Browser'; ipAddress = '192.0.2.11'; location = [pscustomobject]@{ countryOrRegion = 'GB' }; status = [pscustomobject]@{ errorCode = 50126 } }
                )
            }
        }
        if ($Uri.StartsWith('/v1.0/applications?')) {
            return [pscustomobject]@{ value = @([pscustomobject]@{
                        id = 'obj-invoice'; appId = 'app-invoice'; displayName = 'Invoice Sync'; createdDateTime = '2025-03-01T10:00:00Z'; signInAudience = 'AzureADMyOrg'
                        passwordCredentials = @([pscustomobject]@{ displayName = 'sync'; endDateTime = '2027-03-01T10:00:00Z'; hint = 'Zx9'; secretText = 'Zx9-this-must-never-be-stored' })
                        keyCredentials = @()
                    })
            }
        }
        if ($Uri -like '/v1.0/oauth2PermissionGrants*') {
            return [pscustomobject]@{ value = @(
                    [pscustomobject]@{ clientId = 'sp-invoice'; resourceId = 'sp-microsoft'; consentType = 'AllPrincipals'; scope = ' User.Read openid ' }
                    [pscustomobject]@{ clientId = 'sp-invoice'; resourceId = 'sp-microsoft'; consentType = 'Principal'; principalId = $userTwo; scope = 'Calendars.Read' }
                )
            }
        }
        if ($Uri -eq '/v1.0/servicePrincipals/sp-invoice/appRoleAssignments') {
            return [pscustomobject]@{ value = @(
                    [pscustomobject]@{ resourceId = 'sp-microsoft'; appRoleId = 'role-mail-read' }
                    # A permission that the resource no longer lists.
                    [pscustomobject]@{ resourceId = 'sp-microsoft'; appRoleId = 'eeeeeeee-0000-0000-0000-00000000000e' }
                )
            }
        }
        if ($Uri.StartsWith('/v1.0/servicePrincipals/sp-microsoft?')) {
            return [pscustomobject]@{ id = 'sp-microsoft'; displayName = 'Microsoft Graph'; appRoles = @([pscustomobject]@{ id = 'role-mail-read'; value = 'Mail.Read' }) }
        }
        if ($Uri -like '/beta/reports/servicePrincipalSignInActivities*') {
            return [pscustomobject]@{ value = @([pscustomobject]@{
                        appId                                         = 'app-invoice'
                        lastSignInActivity                            = [pscustomobject]@{ lastSignInDateTime = '2026-11-25T06:00:00Z' }
                        delegatedClientSignInActivity                 = [pscustomobject]@{ lastSignInDateTime = '2026-11-20T06:00:00Z' }
                        applicationAuthenticationClientSignInActivity = [pscustomobject]@{ lastSignInDateTime = '2026-11-25T06:00:00Z' }
                    })
            }
        }
        throw "The stub has no answer for $Uri"
    }

    function global:Get-AcceptedDomain { $global:M365StubCalls.Add([pscustomobject]@{ Command = 'Get-AcceptedDomain' }); [pscustomobject]@{ DomainName = 'example.com' } }
    function global:Get-OrganizationConfig { $global:M365StubCalls.Add([pscustomobject]@{ Command = 'Get-OrganizationConfig' }); if ($global:M365StubNoOrganizationConfig) { return }; [pscustomobject]@{ AuditDisabled = $false } }
    function global:Get-Mailbox {
        param($ResultSize)
        $global:M365StubCalls.Add([pscustomobject]@{ Command = 'Get-Mailbox' })
        [pscustomobject]@{ PrimarySmtpAddress = 'ada@example.com'; DisplayName = 'Ada Example'; Name = 'Ada Example20250101101010'; Alias = 'ada'; Identity = 'Ada Example20250101101010'; Guid = [guid]'cccccccc-0000-0000-0000-000000000001'; ExchangeGuid = [guid]'cccccccc-0000-0000-0000-000000000011'; ExternalDirectoryObjectId = 'cccccccc-0000-0000-0000-000000000021'; LegacyExchangeDN = '/o=ExchangeLabs/ou=Exchange Administrative Group (FYDIBOHF23SPDLT)/cn=Recipients/cn=11111111111111111111111111111111-Ada'; RecipientTypeDetails = 'UserMailbox'; ForwardingSmtpAddress = 'smtp:ada.home@example.net'; ForwardingAddress = $null; DeliverToMailboxAndForward = $true; AuditEnabled = $(if ($global:M365StubNotSaid -contains 'MailboxAudit') { $null } else { $true }) }
        [pscustomobject]@{ PrimarySmtpAddress = 'ben@example.com'; DisplayName = 'Ben Example'; Name = 'Ben Example'; Alias = 'ben'; Identity = 'Ben Example'; Guid = [guid]'cccccccc-0000-0000-0000-000000000002'; ExchangeGuid = [guid]'cccccccc-0000-0000-0000-000000000012'; ExternalDirectoryObjectId = 'cccccccc-0000-0000-0000-000000000022'; LegacyExchangeDN = '/o=ExchangeLabs/ou=Exchange Administrative Group (FYDIBOHF23SPDLT)/cn=Recipients/cn=22222222222222222222222222222222-Ben'; RecipientTypeDetails = 'UserMailbox'; ForwardingSmtpAddress = $null; ForwardingAddress = 'Ada Example20250101101010'; DeliverToMailboxAndForward = $false; AuditEnabled = $true }
    }
    function global:Get-Recipient {
        param($RecipientTypeDetails, $ResultSize)
        $global:M365StubCalls.Add([pscustomobject]@{ Command = 'Get-Recipient'; Given = (@($RecipientTypeDetails) -join ',') })
        if (@($RecipientTypeDetails) -contains 'GroupMailbox') {
            if ($global:M365StubNoGroups) { throw 'The operation could not be performed for this kind of recipient.' }
            [pscustomobject]@{ DisplayName = 'Project Team'; Name = 'Project Team_1a2b3c'; Identity = 'Project Team_1a2b3c'; Guid = [guid]'dddddddd-0000-0000-0000-000000000003'; ExternalDirectoryObjectId = 'dddddddd-0000-0000-0000-000000000023'; LegacyExchangeDN = '/o=ExchangeLabs/ou=Exchange Administrative Group (FYDIBOHF23SPDLT)/cn=Recipients/cn=33333333333333333333333333333333-Project'; PrimarySmtpAddress = 'project@example.com'; ExternalEmailAddress = ''; RecipientType = 'MailUniversalDistributionGroup'; RecipientTypeDetails = 'GroupMailbox'; Members = @('must not be kept') }
            return
        }
        if ($global:M365StubNoRecipients) { throw 'Access was denied to Get-Recipient.' }
        [pscustomobject]@{ DisplayName = 'Erin Supplier'; Name = 'Erin Supplier'; Identity = 'Erin Supplier'; Guid = [guid]'dddddddd-0000-0000-0000-000000000001'; ExternalDirectoryObjectId = ''; LegacyExchangeDN = '/o=ExchangeLabs/ou=Exchange Administrative Group (FYDIBOHF23SPDLT)/cn=Recipients/cn=44444444444444444444444444444444-Erin'; PrimarySmtpAddress = 'erin@example.net'; ExternalEmailAddress = 'SMTP:erin@example.net'; RecipientType = 'MailContact'; RecipientTypeDetails = 'MailContact'; Notes = 'must not be kept' }
        [pscustomobject]@{ DisplayName = 'All Staff'; Name = 'All Staff'; Identity = 'All Staff'; Guid = [guid]'dddddddd-0000-0000-0000-000000000002'; ExternalDirectoryObjectId = 'dddddddd-0000-0000-0000-000000000022'; LegacyExchangeDN = ''; PrimarySmtpAddress = 'staff@example.com'; ExternalEmailAddress = ''; RecipientType = 'MailUniversalDistributionGroup'; RecipientTypeDetails = 'MailUniversalDistributionGroup' }
    }
    function global:Get-InboxRule {
        param($Mailbox)
        $global:M365StubCalls.Add([pscustomobject]@{ Command = 'Get-InboxRule' })
        if ($Mailbox -eq 'ben@example.com') {
            [pscustomobject]@{ Name = 'Move newsletters'; Enabled = $true; ForwardTo = $null; ForwardAsAttachmentTo = $null; RedirectTo = $null }
            [pscustomobject]@{ Name = 'Copy to accounts'; Enabled = $(if ($global:M365StubNotSaid -contains 'InboxRule') { $null } else { $true }); ForwardTo = @('"Accounts" [SMTP:accounts@example.com]'); ForwardAsAttachmentTo = $null; RedirectTo = $null }
        }
    }
    function global:Get-TransportRule { $global:M365StubCalls.Add([pscustomobject]@{ Command = 'Get-TransportRule' }) }
    function global:Get-HostedOutboundSpamFilterPolicy { $global:M365StubCalls.Add([pscustomobject]@{ Command = 'Get-HostedOutboundSpamFilterPolicy' }); [pscustomobject]@{ Name = 'Default'; AutoForwardingMode = 'Automatic' } }
    function global:Get-MailboxAuditBypassAssociation { param($ResultSize) $global:M365StubCalls.Add([pscustomobject]@{ Command = 'Get-MailboxAuditBypassAssociation' }); if ($global:M365StubNotSaid -contains 'NoBypassRow') { return }; [pscustomobject]@{ Name = 'ada'; AuditBypassEnabled = $(if ($global:M365StubNotSaid -contains 'Bypass') { $null } else { $false }) } }
    function global:Get-DkimSigningConfig { $global:M365StubCalls.Add([pscustomobject]@{ Command = 'Get-DkimSigningConfig' }); [pscustomobject]@{ Domain = 'example.com'; Enabled = $(if ($global:M365StubNotSaid -contains 'Dkim') { $null } else { $true }) } }
    function global:Get-AntiPhishPolicy { $global:M365StubCalls.Add([pscustomobject]@{ Command = 'Get-AntiPhishPolicy' }); [pscustomobject]@{ Name = 'Office365 AntiPhish Default'; IsDefault = $true; Enabled = $true; EnableSpoofIntelligence = $(if ($global:M365StubNotSaid -contains 'Spoof') { $null } else { $true }); EnableMailboxIntelligence = $true; PhishThresholdLevel = 1 } }

    function global:Resolve-DnsName {
        param($Name, $Type, [switch]$DnsOnly, $Server)

        $global:M365StubCalls.Add([pscustomobject]@{ Command = 'Resolve-DnsName'; Name = [string]$Name })
        switch ($Name) {
            'example.com' {
                [pscustomobject]@{ Type = 'TXT'; Section = 'Answer'; Strings = @('v=spf1 include:spf.protection.outlook.com -all') }
                [pscustomobject]@{ Type = 'TXT'; Section = 'Answer'; Strings = @('MS=ms12345678') }
            }
            '_dmarc.example.com' {
                [pscustomobject]@{ Type = 'TXT'; Section = 'Answer'; Strings = @('v=DMARC1; p=quarantine; ', 'rua=mailto:dmarc@example.com') }
            }
            'selector1._domainkey.example.com' {
                [pscustomobject]@{ Type = 'CNAME'; Section = 'Answer'; NameHost = 'selector1-example-com._domainkey.contoso.onmicrosoft.com' }
                [pscustomobject]@{ Type = 'TXT'; Section = 'Answer'; Strings = @('v=DKIM1; k=rsa; p=MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8A', 'MIIBCgKCAQEAexamplekeyone') }
            }
            'selector2._domainkey.example.com' {
                throw (New-Object System.ComponentModel.Win32Exception 9003)
            }
            default {
                throw "The stub has no DNS answer for $Name"
            }
        }
    }
}

function Uninstall-CollectorStub {
    $names = @(
        'Get-MgContext', 'Connect-MgGraph', 'Connect-ExchangeOnline', 'Disconnect-MgGraph', 'Disconnect-ExchangeOnline', 'Get-ConnectionInformation', 'Invoke-MgGraphRequest',
        'Get-AcceptedDomain', 'Get-OrganizationConfig', 'Get-Mailbox', 'Get-Recipient', 'Get-InboxRule', 'Get-TransportRule',
        'Get-HostedOutboundSpamFilterPolicy', 'Get-MailboxAuditBypassAssociation', 'Get-DkimSigningConfig', 'Get-AntiPhishPolicy',
        'Resolve-DnsName'
    )
    foreach ($name in $names) {
        if (Test-Path -Path "function:\$name") {
            Remove-Item -Path "function:\$name"
        }
    }
    Remove-Variable -Name M365StubCalls -Scope Global -ErrorAction SilentlyContinue
    Remove-Variable -Name M365StubSession -Scope Global -ErrorAction SilentlyContinue
    foreach ($name in @('M365StubFailUri', 'M365StubNoOrganizationConfig', 'M365StubNoConsentSetting', 'M365StubWithRegistration', 'M365StubNoRecipients', 'M365StubNoGroups', 'M365StubNotSaid')) {
        Remove-Variable -Name $name -Scope Global -ErrorAction SilentlyContinue
    }
}
