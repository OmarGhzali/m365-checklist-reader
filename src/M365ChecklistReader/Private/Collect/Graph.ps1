# Microsoft Graph reads. Every request goes through Invoke-GraphGetRequest, which sends GET only.
# Each object is reduced to the properties the checks need. Secrets are never selected or stored.
# What no check uses is not kept: the list of all users, who signed in and from
# which address, and which methods each user has registered.

$script:MicrosoftTenantIds = @(
    'f8cdef31-a31e-4b4a-93e4-5f571e91255a'
    '72f988bf-86f1-41af-91ab-2d7cd011db47'
)

function Get-RoleAssignmentRow {
    # Turns one role assignment into one row per person or application that holds it.
    param($Assignment, [string]$AssignmentType, [hashtable]$RoleMap, [hashtable]$UserMap, [hashtable]$ServicePrincipalMap, [hashtable]$GroupCache)

    $role = $RoleMap[[string]$Assignment.roleDefinitionId]
    $base = [ordered]@{
        roleDefinitionId      = [string]$Assignment.roleDefinitionId
        roleTemplateId        = [string]$role.templateId
        roleName              = [string]$role.displayName
        directoryScopeId      = [string]$Assignment.directoryScopeId
        assignmentType        = $AssignmentType
        principalId           = [string]$Assignment.principalId
        principalType         = 'unknown'
        principalDisplayName  = ''
        principalUpn          = ''
        userType              = ''
        accountEnabled        = $null
        onPremisesSyncEnabled = $null
        viaGroup              = ''
        principalAppId        = ''
        principalIsMicrosoft  = $null
    }
    # A role with no name stays without one. The ID is in roleDefinitionId, and the
    # check says in words that Microsoft Graph gave no name.

    $principalId = [string]$Assignment.principalId
    $principalIds = @($principalId)
    $viaGroup = ''

    if (-not $UserMap.ContainsKey($principalId) -and -not $ServicePrincipalMap.ContainsKey($principalId)) {
        if (-not $GroupCache.ContainsKey($principalId)) {
            $entry = $null
            try {
                $group = Get-GraphObject -Uri ('/v1.0/groups/{0}?$select=id,displayName' -f $principalId)
                $members = @(Get-GraphCollection -Uri ('/v1.0/groups/{0}/transitiveMembers?$select=id' -f $principalId) | ForEach-Object { [string]$_.id })
                # A group without a name keeps its ID, so that it is still seen as a group.
                $name = [string]$group.displayName
                if ([string]::IsNullOrWhiteSpace($name)) { $name = $principalId }
                $entry = [pscustomobject]@{ displayName = $name; memberIds = $members }
            }
            catch {
                Write-Verbose "Principal $principalId is not a user, an application or a readable group in this tenant."
            }
            $GroupCache[$principalId] = $entry
        }
        $cached = $GroupCache[$principalId]
        if ($null -eq $cached) {
            return [pscustomobject]$base
        }
        $viaGroup = $cached.displayName
        $principalIds = @($cached.memberIds)
        if ($principalIds.Count -eq 0) {
            $base.principalType = 'group'
            $base.principalDisplayName = $cached.displayName
            return [pscustomobject]$base
        }
    }

    foreach ($id in $principalIds) {
        $row = [ordered]@{}
        foreach ($key in $base.Keys) { $row[$key] = $base[$key] }
        $row.principalId = $id
        $row.viaGroup = $viaGroup
        if ($UserMap.ContainsKey($id)) {
            $user = $UserMap[$id]
            $row.principalType = 'user'
            $row.principalDisplayName = [string]$user.displayName
            $row.principalUpn = [string]$user.userPrincipalName
            $row.userType = [string]$user.userType
            $row.accountEnabled = $user.accountEnabled
            $row.onPremisesSyncEnabled = $user.onPremisesSyncEnabled
        }
        elseif ($ServicePrincipalMap.ContainsKey($id)) {
            $holder = $ServicePrincipalMap[$id]
            $row.principalType = 'servicePrincipal'
            $row.principalDisplayName = [string]$holder.displayName
            $row.principalAppId = [string]$holder.appId
            $row.principalIsMicrosoft = (Test-IsMicrosoftApp ([pscustomobject]@{
                        appId            = [string]$holder.appId
                        isMicrosoftOwned = ($script:MicrosoftTenantIds -contains [string]$holder.appOwnerOrganizationId)
                    }))
        }
        [pscustomobject]$row
    }
}

function Get-GraphSectionSet {
    # Reads everything the checks need from Microsoft Graph.
    # Returns an ordered table of sections. A failed read becomes an unavailable section.
    param(
        [int]$SignInLogDays = 30,
        [int]$MaxSignIns = 5000
    )

    $sections = [ordered]@{}

    Invoke-StepNote -Step Organisation
    $sections.organization = Invoke-CollectorStep -ScriptBlock {
        $organization = @(Get-GraphCollection -Uri '/v1.0/organization?$select=id,displayName,verifiedDomains') | Select-Object -First 1
        $default = @(Get-ItemList $organization.verifiedDomains | Where-Object { $_.isDefault -eq $true }) | Select-Object -First 1
        [pscustomobject][ordered]@{
            id            = [string]$organization.id
            displayName   = [string]$organization.displayName
            defaultDomain = [string]$default.name
            domains       = @(Get-ItemList $organization.verifiedDomains | ForEach-Object {
                    [pscustomobject][ordered]@{ id = [string]$_.name; isDefault = (Get-YesNoValue $_.isDefault); isInitial = (Get-YesNoValue $_.isInitial) }
                })
        }
    }
    $sections.domains = Invoke-CollectorStep -AsList -ScriptBlock {
        if ($sections.organization.status -ne 'Ok') { throw 'The organisation could not be read, so the verified domains are not known.' }
        Get-ItemList $sections.organization.data.domains
    }
    if ($sections.domains.status -ne 'Ok') { $sections.domains.reason = $sections.organization.reason }

    Invoke-StepNote -Step Users
    # The users are read to name the holders of roles and the people who gave an
    # application a permission. The list itself is not kept in the snapshot.
    $userRead = Invoke-CollectorStep -AsList -ScriptBlock {
        Get-GraphCollection -Uri '/v1.0/users?$select=id,displayName,userPrincipalName,userType,accountEnabled,onPremisesSyncEnabled&$top=999' | ForEach-Object {
            [pscustomobject][ordered]@{
                id                    = [string]$_.id
                displayName           = [string]$_.displayName
                userPrincipalName     = [string]$_.userPrincipalName
                userType              = [string]$_.userType
                accountEnabled        = $_.accountEnabled
                onPremisesSyncEnabled = $_.onPremisesSyncEnabled
            }
        }
    }
    $users = @(Get-ItemList $userRead.data)
    $userMap = @{}
    foreach ($user in $users) { $userMap[[string]$user.id] = $user }

    Invoke-StepNote -Step ServicePrincipals
    $servicePrincipalRead = Invoke-CollectorStep -AsList -ScriptBlock {
        Get-GraphCollection -Uri '/v1.0/servicePrincipals?$select=id,appId,displayName,appOwnerOrganizationId,servicePrincipalType,accountEnabled,createdDateTime&$top=999'
    }
    $allServicePrincipals = @(Get-ItemList $servicePrincipalRead.data)
    $servicePrincipalMap = @{}
    foreach ($servicePrincipal in $allServicePrincipals) { $servicePrincipalMap[[string]$servicePrincipal.id] = $servicePrincipal }

    Invoke-StepNote -Step RoleAssignments
    $sections.roleAssignments = Invoke-CollectorStep -ScriptBlock {
        # A holder of a role is named from the lists of users and applications.
        # Without one of them, every holder of that kind would read as "not in
        # this tenant", which is a wrong finding. So the step needs both.
        if ($userRead.status -ne 'Ok') { throw 'Users could not be read, so the holders of admin roles could not be named.' }
        if ($servicePrincipalRead.status -ne 'Ok') { throw 'Applications could not be read, so the holders of admin roles could not be named.' }
        $roleMap = @{}
        foreach ($role in @(Get-GraphCollection -Uri '/v1.0/roleManagement/directory/roleDefinitions?$select=id,displayName,templateId')) {
            $roleMap[[string]$role.id] = $role
        }
        $assignments = @(Get-GraphCollection -Uri '/v1.0/roleManagement/directory/roleAssignments')
        # The list of roles leaves some roles out. Ask for each missing one by its ID.
        foreach ($roleId in @($assignments | ForEach-Object { [string]$_.roleDefinitionId } | Select-Object -Unique)) {
            if ($roleMap.ContainsKey($roleId)) { continue }
            try {
                $roleMap[$roleId] = Get-GraphObject -Uri ('/v1.0/roleManagement/directory/roleDefinitions/{0}?$select=id,displayName,templateId' -f $roleId)
            }
            catch {
                Write-Verbose "Microsoft Graph gives no name for the role $roleId."
            }
        }
        $groupCache = @{}
        $rows = New-Object 'System.Collections.Generic.List[object]'
        foreach ($assignment in $assignments) {
            foreach ($row in @(Get-RoleAssignmentRow -Assignment $assignment -AssignmentType 'Active' -RoleMap $roleMap -UserMap $userMap -ServicePrincipalMap $servicePrincipalMap -GroupCache $groupCache)) { $rows.Add($row) }
        }
        $eligibleRead = $false
        $eligibleReason = ''
        $eligibleCode = ''
        try {
            foreach ($assignment in @(Get-GraphCollection -Uri '/v1.0/roleManagement/directory/roleEligibilityScheduleInstances')) {
                foreach ($row in @(Get-RoleAssignmentRow -Assignment $assignment -AssignmentType 'Eligible' -RoleMap $roleMap -UserMap $userMap -ServicePrincipalMap $servicePrincipalMap -GroupCache $groupCache)) { $rows.Add($row) }
            }
            $eligibleRead = $true
        }
        catch {
            # The code is kept with the reason, so that a refused read is not
            # reported as a missing licence.
            $failure = Get-FailureInfo -ErrorRecord $_
            $eligibleReason = [string]$failure.Reason
            $eligibleCode = [string]$failure.Code
        }
        [pscustomobject][ordered]@{
            assignments    = @($rows.ToArray())
            eligibleRead   = $eligibleRead
            eligibleReason = $eligibleReason
            eligibleCode   = $eligibleCode
        }
    }
    # The reason and the code of the read that failed first are the ones to show.
    if ($sections.roleAssignments.status -ne 'Ok' -and [string]$sections.roleAssignments.code -eq 'Dependent') {
        $failedRead = $servicePrincipalRead
        if ($userRead.status -ne 'Ok') { $failedRead = $userRead }
        $sections.roleAssignments.reason = $failedRead.reason
        $sections.roleAssignments.code = $failedRead.code
    }

    Invoke-StepNote -Step PartnerSettings
    $sections.partnerAccess = Invoke-CollectorStep -ScriptBlock {
        $partners = @(Get-GraphCollection -Uri '/v1.0/policies/crossTenantAccessPolicy/partners')
        [pscustomobject][ordered]@{
            partnerCount     = $partners.Count
            serviceProviders = @($partners | Where-Object { $_.isServiceProvider -eq $true } | ForEach-Object {
                    [pscustomobject][ordered]@{ tenantId = [string]$_.tenantId }
                })
        }
    }

    Invoke-StepNote -Step SignInPolicies
    $sections.securityDefaults = Invoke-CollectorStep -ScriptBlock {
        $policy = Get-GraphObject -Uri '/v1.0/policies/identitySecurityDefaultsEnforcementPolicy'
        # An answer that does not say is a failed read. Checks 5, 6 and 7 rest on it.
        $enabled = Get-YesNoValue $policy.isEnabled
        if ($null -eq $enabled) { throw 'Security defaults were read, but the answer did not say whether they are on.' }
        [pscustomobject][ordered]@{ isEnabled = $enabled }
    }

    $sections.conditionalAccess = Invoke-CollectorStep -ScriptBlock {
        $policies = @(Get-GraphCollection -Uri '/v1.0/identity/conditionalAccess/policies' | ForEach-Object {
                [pscustomobject][ordered]@{
                    id            = [string]$_.id
                    displayName   = [string]$_.displayName
                    state         = [string]$_.state
                    conditions    = ConvertTo-PlainObject -InputObject $_.conditions
                    grantControls = ConvertTo-PlainObject -InputObject $_.grantControls
                }
            })
        $groupIds = @($policies | ForEach-Object { Get-ItemList $_.conditions.users.excludeGroups } | Select-Object -Unique)
        $members = @(
            foreach ($groupId in $groupIds) {
                $memberIds = @()
                $read = $true
                $hidden = $null
                try {
                    # A Microsoft 365 group can hide its members. Microsoft Graph lists
                    # those only with a permission that the tool does not ask for, so
                    # what comes back for such a group is not "its members".
                    # https://learn.microsoft.com/en-us/graph/api/group-list-transitivemembers
                    $group = Get-GraphObject -Uri ('/v1.0/groups/{0}?$select=id,visibility' -f $groupId)
                    if (Test-HasProperty -InputObject $group -Name visibility) { $hidden = ([string]$group.visibility -eq 'HiddenMembership') }
                    # The answer holds the groups inside the group beside the people in
                    # them. Only a person can be left out of a policy, so a group, a
                    # device or an application is not counted. One of no known kind is.
                    # https://learn.microsoft.com/en-us/graph/api/group-list-transitivemembers
                    $memberIds = @(Get-GraphCollection -Uri ('/v1.0/groups/{0}/transitiveMembers?$select=id' -f $groupId) | Where-Object { @('#microsoft.graph.group', '#microsoft.graph.device', '#microsoft.graph.servicePrincipal', '#microsoft.graph.orgContact') -notcontains [string]$_.'@odata.type' } | ForEach-Object { [string]$_.id })
                }
                catch {
                    $read = $false
                }
                # Hidden, or no answer to that question: the members count as not read.
                if ($hidden -ne $false) { $read = $false }
                [pscustomobject][ordered]@{ groupId = [string]$groupId; read = $read; hidesMembers = $hidden; memberIds = $memberIds }
            }
        )
        [pscustomobject][ordered]@{
            policies             = $policies
            excludedGroupMembers = $members
        }
    }

    $sections.authenticationMethodsPolicy = Invoke-CollectorStep -ScriptBlock {
        $policy = Get-GraphObject -Uri '/v1.0/policies/authenticationMethodsPolicy'
        [pscustomobject][ordered]@{
            policyMigrationState = [string]$policy.policyMigrationState
            methods              = @(Get-ItemList $policy.authenticationMethodConfigurations | ForEach-Object {
                    # Whether the method is on for everyone, and how many groups the
                    # policy names. Not which groups. An answer without the two lists
                    # leaves all three empty, because that is not "no groups".
                    # https://learn.microsoft.com/en-us/graph/api/authenticationmethodspolicy-get
                    $everyone = $null
                    $included = $null
                    $excluded = $null
                    if ($null -ne $_.includeTargets -and $null -ne $_.excludeTargets) {
                        $targets = @(Get-ItemList $_.includeTargets | ForEach-Object { [string]$_.id })
                        $everyone = ($targets -contains 'all_users')
                        $included = @($targets | Where-Object { $_ -ne 'all_users' }).Count
                        $excluded = @(Get-ItemList $_.excludeTargets).Count
                    }
                    [pscustomobject][ordered]@{
                        id = [string]$_.id; state = [string]$_.state
                        allUsers = $everyone; includedGroups = $included; excludedGroups = $excluded
                    }
                })
        }
    }

    $sections.authorizationPolicy = Invoke-CollectorStep -ScriptBlock {
        $policy = Get-GraphObject -Uri '/v1.0/policies/authorizationPolicy'
        if ($null -ne $policy.value) { $policy = @($policy.value) | Select-Object -First 1 }
        $workflow = $null
        try {
            $consentPolicy = Get-GraphObject -Uri '/v1.0/policies/adminConsentRequestPolicy'
            $workflow = Get-YesNoValue $consentPolicy.isEnabled
        }
        catch {
            Write-Verbose 'The admin consent request policy could not be read.'
        }
        # Whether the setting came back at all. Without it, an empty list below
        # would read as "users cannot consent", which nobody has shown.
        $permissions = $policy.defaultUserRolePermissions
        $permissionsRead = ($null -ne $permissions -and $null -ne $permissions.permissionGrantPoliciesAssigned)
        [pscustomobject][ordered]@{
            defaultUserRolePermissionsRead  = $permissionsRead
            permissionGrantPoliciesAssigned = @(Get-ItemList $policy.defaultUserRolePermissions.permissionGrantPoliciesAssigned | ForEach-Object { [string]$_ })
            adminConsentWorkflowEnabled     = $workflow
        }
    }

    Invoke-StepNote -Step SignInLogs
    # Check 6 uses two numbers from this report. Who registered what is not kept.
    $sections.userRegistrationDetails = Invoke-CollectorStep -ScriptBlock {
        $userCount = 0
        $mobilePhoneCount = 0
        foreach ($detail in @(Get-GraphCollection -Uri '/v1.0/reports/authenticationMethods/userRegistrationDetails')) {
            $userCount++
            if (@(Get-ItemList $detail.methodsRegistered | ForEach-Object { [string]$_ }) -contains 'mobilePhone') { $mobilePhoneCount++ }
        }
        [pscustomobject][ordered]@{ userCount = $userCount; mobilePhoneCount = $mobilePhoneCount }
    }

    $sections.signIns = Invoke-CollectorStep -ScriptBlock {
        $to = [datetime]::UtcNow
        $from = $to.AddDays(-1 * $SignInLogDays)
        $fromText = $from.ToString('yyyy-MM-ddTHH:mm:ssZ')
        $next = '/v1.0/auditLogs/signIns?$filter=createdDateTime%20ge%20{0}&$top=500' -f $fromText
        $items = New-Object 'System.Collections.Generic.List[object]'
        $truncated = $false
        while (-not [string]::IsNullOrWhiteSpace($next)) {
            $page = Invoke-GraphGetRequest -Uri $next
            foreach ($entry in @(Get-ItemList $page.value)) {
                # Checks 7 and 8 use the kind of client, the country and whether
                # the sign-in failed. The user, the address, the application and
                # the time of a sign-in are not kept.
                $items.Add([pscustomobject][ordered]@{
                        clientAppUsed = [string]$entry.clientAppUsed
                        country       = [string]$entry.location.countryOrRegion
                        errorCode     = [string]$entry.status.errorCode
                    })
            }
            $next = [string]$page.'@odata.nextLink'
            if ($items.Count -ge $MaxSignIns -and -not [string]::IsNullOrWhiteSpace($next)) {
                $truncated = $true
                $next = ''
            }
        }
        [pscustomobject][ordered]@{
            from      = $fromText
            to        = $to.ToString('yyyy-MM-ddTHH:mm:ssZ')
            truncated = $truncated
            items     = @($items.ToArray())
        }
    }

    Invoke-StepNote -Step Applications
    $sections.applications = Invoke-CollectorStep -AsList -ScriptBlock {
        Get-GraphCollection -Uri '/v1.0/applications?$select=id,appId,displayName,createdDateTime,signInAudience,passwordCredentials,keyCredentials&$top=999' | ForEach-Object {
            # Only the name, type and dates of each credential are kept. Secret values and hints are not.
            $credentials = @(
                foreach ($credential in @(Get-ItemList $_.passwordCredentials)) {
                    [pscustomobject][ordered]@{ type = 'secret'; displayName = [string]$credential.displayName; endDateTime = ConvertTo-IsoText $credential.endDateTime }
                }
                foreach ($credential in @(Get-ItemList $_.keyCredentials)) {
                    [pscustomobject][ordered]@{ type = 'certificate'; displayName = [string]$credential.displayName; endDateTime = ConvertTo-IsoText $credential.endDateTime }
                }
            )
            [pscustomobject][ordered]@{
                id              = [string]$_.id
                appId           = [string]$_.appId
                displayName     = [string]$_.displayName
                createdDateTime = ConvertTo-IsoText $_.createdDateTime
                signInAudience  = [string]$_.signInAudience
                credentials     = $credentials
            }
        }
    }

    $sections.servicePrincipals = Invoke-CollectorStep -ScriptBlock {
        if ($servicePrincipalRead.status -ne 'Ok') { throw $servicePrincipalRead.reason }

        $grantsByClient = @{}
        foreach ($grant in @(Get-GraphCollection -Uri '/v1.0/oauth2PermissionGrants?$top=999')) {
            $clientId = [string]$grant.clientId
            if (-not $grantsByClient.ContainsKey($clientId)) { $grantsByClient[$clientId] = New-Object 'System.Collections.Generic.List[object]' }
            $grantsByClient[$clientId].Add($grant)
        }

        $resourceCache = @{}
        $microsoftOwnedCount = 0
        $items = New-Object 'System.Collections.Generic.List[object]'
        foreach ($servicePrincipal in $allServicePrincipals) {
            $id = [string]$servicePrincipal.id
            $isMicrosoft = ($script:MicrosoftTenantIds -contains [string]$servicePrincipal.appOwnerOrganizationId)
            if ($isMicrosoft -and -not $grantsByClient.ContainsKey($id)) {
                $microsoftOwnedCount++
                continue
            }

            $applicationPermissions = @()
            if (-not $isMicrosoft) {
                $applicationPermissions = @(
                    foreach ($assignment in @(Get-GraphCollection -Uri ('/v1.0/servicePrincipals/{0}/appRoleAssignments' -f $id))) {
                        $resourceId = [string]$assignment.resourceId
                        if (-not $resourceCache.ContainsKey($resourceId)) {
                            $resourceCache[$resourceId] = Get-GraphObject -Uri ('/v1.0/servicePrincipals/{0}?$select=id,displayName,appRoles' -f $resourceId)
                        }
                        $resource = $resourceCache[$resourceId]
                        $appRole = @(Get-ItemList $resource.appRoles | Where-Object { [string]$_.id -eq [string]$assignment.appRoleId }) | Select-Object -First 1
                        $permission = [string]$appRole.value
                        # A resource can stop listing a permission. Then only the ID is known.
                        if ([string]::IsNullOrWhiteSpace($permission)) { $permission = [string]$assignment.appRoleId }
                        [pscustomobject][ordered]@{ resource = [string]$resource.displayName; permission = $permission; permissionId = [string]$assignment.appRoleId }
                    }
                )
            }

            $delegatedPermissions = @()
            if ($grantsByClient.ContainsKey($id)) {
                $delegatedPermissions = @(
                    foreach ($grant in $grantsByClient[$id]) {
                        $resourceName = [string]$servicePrincipalMap[[string]$grant.resourceId].displayName
                        # For a grant that one user made, say which user.
                        $consentBy = ''
                        if ([string]$grant.consentType -ne 'AllPrincipals' -and $userMap.ContainsKey([string]$grant.principalId)) {
                            $consentBy = [string]$userMap[[string]$grant.principalId].userPrincipalName
                        }
                        [pscustomobject][ordered]@{
                            resource     = $resourceName
                            scopes       = @(([string]$grant.scope).Split(' ') | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
                            consentType  = [string]$grant.consentType
                            principalUpn = $consentBy
                        }
                    }
                )
            }

            $items.Add([pscustomobject][ordered]@{
                    id                     = $id
                    appId                  = [string]$servicePrincipal.appId
                    displayName            = [string]$servicePrincipal.displayName
                    servicePrincipalType   = [string]$servicePrincipal.servicePrincipalType
                    accountEnabled         = $servicePrincipal.accountEnabled
                    createdDateTime        = ConvertTo-IsoText $servicePrincipal.createdDateTime
                    isMicrosoftOwned       = $isMicrosoft
                    appOwnerOrganizationId = [string]$servicePrincipal.appOwnerOrganizationId
                    applicationPermissions = $applicationPermissions
                    delegatedPermissions   = $delegatedPermissions
                })
        }
        [pscustomobject][ordered]@{
            microsoftOwnedCount = $microsoftOwnedCount
            items               = @($items.ToArray())
        }
    }

    $sections.servicePrincipalSignInActivity = Invoke-CollectorStep -AsList -ScriptBlock {
        Get-GraphCollection -Uri '/beta/reports/servicePrincipalSignInActivities' | ForEach-Object {
            # One date for each way an application can sign in. The check uses the newest.
            [pscustomobject][ordered]@{
                appId                            = [string]$_.appId
                lastSignInDateTime               = ConvertTo-IsoText $_.lastSignInActivity.lastSignInDateTime
                delegatedClientSignInDateTime    = ConvertTo-IsoText $_.delegatedClientSignInActivity.lastSignInDateTime
                delegatedResourceSignInDateTime  = ConvertTo-IsoText $_.delegatedResourceSignInActivity.lastSignInDateTime
                applicationClientSignInDateTime  = ConvertTo-IsoText $_.applicationAuthenticationClientSignInActivity.lastSignInDateTime
                applicationResourceSignInDateTime = ConvertTo-IsoText $_.applicationAuthenticationResourceSignInActivity.lastSignInDateTime
            }
        }
    }

    return $sections
}
