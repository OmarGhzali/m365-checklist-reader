# Group A. Accounts and sign-in. Checks 1 to 8.
# These functions are pure. They read the snapshot and return one result each.

$script:GlobalAdminTemplateId = '62e90394-69f5-4237-9190-012177145e10'
$script:GlobalAdminMinimum = 2
$script:GlobalAdminMaximum = 4
$script:ModernClientAppNames = @('Browser', 'Mobile Apps and Desktop clients')
# How many accounts a policy for all users may leave out, by name or through a
# group, before checks 5 and 7 stop passing. CIS recommends two emergency
# accounts, and those are the accounts that are usually left out.
$script:PolicyExclusionMaximum = 2
# The conditions of a Conditional Access policy that the tool reads. A policy
# that carries any other condition applies in fewer cases than the tool can
# tell, so it is treated as one with a gap.
$script:KnownPolicyConditions = @('users', 'applications', 'clientAppTypes', 'locations', 'platforms', 'devices', 'signInRiskLevels', 'userRiskLevels')
# The fields of who and what a policy covers that the tool reads. Any other field
# that is set may leave someone or something out.
$script:KnownPolicyFields = @{
    users        = @('includeUsers', 'excludeUsers', 'includeGroups', 'excludeGroups', 'includeRoles', 'excludeRoles', 'includeGuestsOrExternalUsers', 'excludeGuestsOrExternalUsers')
    applications = @('includeApplications', 'excludeApplications', 'applicationFilter')
}
# The role of the account that synchronises a directory. Microsoft says to leave it
# out of a policy for everyone, because nobody signs in with it.
# https://learn.microsoft.com/en-us/entra/identity/conditional-access/policy-all-users-mfa-strength
# https://learn.microsoft.com/en-us/entra/identity/role-based-access-control/permissions-reference
$script:DirectorySyncRoleId = 'd29b2b05-8046-44ba-8758-1e26182fcf32'
# From this day Microsoft ends its own text-message codes, in stages, and keeps the
# setting on, so that people who have only a phone number can register a passkey.
# https://learn.microsoft.com/en-us/entra/identity/authentication/concept-sms-voice-retirement-experience
$script:SmsChangeDate = '2027-02-01T00:00:00Z'
# The authentication strengths that Microsoft ships. Each one asks for more
# than one step, or for a method that is strong by itself.
$script:BuiltInStrengthIds = @(
    '00000000-0000-0000-0000-000000000002'
    '00000000-0000-0000-0000-000000000003'
    '00000000-0000-0000-0000-000000000004'
)
# Single methods that Microsoft counts as multi-factor by themselves.
$script:StrongSingleMethods = @('fido2', 'windowsHelloForBusiness', 'x509CertificateMultiFactor', 'deviceBasedPush', 'federatedMultiFactor')

function Test-IsGlobalAdminRow {
    param($Row)
    return (($Row.roleTemplateId -eq $script:GlobalAdminTemplateId) -or ($Row.roleName -eq 'Global Administrator'))
}

function Test-ReaderHoldsGlobalAdmin {
    # True when the account that made the read is among the users with an active
    # Global Administrator assignment. The read needs read access only, so this is
    # worth saying once. It is a fact about the read, not a fault in the tenant.
    param($Snapshot)

    $reader = ([string]$Snapshot.signedInAs).Trim()
    if ($reader -eq '') {
        return $false
    }
    $section = Get-SnapshotSection -Snapshot $Snapshot -Name 'roleAssignments'
    if (-not (Test-SectionOk $section)) {
        return $false
    }
    $held = @(Get-ItemList $section.data.assignments | Where-Object {
            (Test-IsGlobalAdminRow $_) -and $_.principalType -eq 'user' -and $_.assignmentType -ne 'Eligible' -and ([string]$_.principalUpn).Trim() -eq $reader
        })
    return ($held.Count -gt 0)
}

function Test-IsOutsideAccount {
    # True for a guest, and for an account from outside whose type was changed to
    # member. Microsoft Entra ID puts #EXT# in the sign-in name of an account that
    # was invited, and leaves it there.
    # https://learn.microsoft.com/en-us/entra/external-id/user-properties
    param($Row)

    return ($Row.userType -eq 'Guest' -or [string]$Row.principalUpn -like '*#EXT#*')
}

function Get-PrincipalMessage {
    # One line that describes who holds a role assignment: the name, the address
    # where there is one, and in square brackets the facts about the assignment
    # and the holder. Each fact is an entry of its own in the table of strings.
    param($Row)

    $name = ConvertTo-NameValue -Text ([string]$Row.principalDisplayName)
    if ([string]::IsNullOrWhiteSpace([string]$Row.principalDisplayName)) {
        $name = ConvertTo-LtrValue -Text ([string]$Row.principalId)
    }
    $flags = @()
    if ($Row.assignmentType -eq 'Eligible') { $flags += Get-Message -Id 'role.tag.eligible' } else { $flags += Get-Message -Id 'role.tag.active' }
    switch ([string]$Row.principalType) {
        'user' { }
        'servicePrincipal' { $flags += Get-Message -Id 'role.tag.application' }
        'group' { $flags += Get-Message -Id 'role.tag.emptyGroup' }
        default { $flags += Get-Message -Id 'role.tag.notIdentified' }
    }
    if ($Row.userType -eq 'Guest') { $flags += Get-Message -Id 'role.tag.guest' }
    elseif (Test-IsOutsideAccount $Row) { $flags += Get-Message -Id 'role.tag.outside' }
    if ($Row.accountEnabled -eq $false) { $flags += Get-Message -Id 'role.tag.blocked' }
    if ($Row.onPremisesSyncEnabled -eq $true) { $flags += Get-Message -Id 'role.tag.synced' }
    if (-not [string]::IsNullOrWhiteSpace([string]$Row.viaGroup)) { $flags += Get-Message -Id 'role.tag.viaGroup' -Value (ConvertTo-NameValue -Text ([string]$Row.viaGroup)) }
    $tags = ConvertTo-ListValue -Item $flags -Join comma
    if (-not [string]::IsNullOrWhiteSpace([string]$Row.principalUpn)) {
        return (Get-Message -Id 'role.holder.address' -Value $name, (ConvertTo-LtrValue -Text ([string]$Row.principalUpn)), $tags)
    }
    return (Get-Message -Id 'role.holder' -Value $name, $tags)
}

function Get-PrincipalText {
    # The same in words, in the language in use.
    param($Row)

    return (ConvertTo-MessageText -Message (Get-PrincipalMessage -Row $Row))
}

function Get-RoleNameMessage {
    # The name of the role in a role assignment, as a value for a message.
    # Microsoft Graph does not name every role. An older snapshot then holds the
    # ID of the role in place of the name.
    param($Row)

    $name = [string]$Row.roleName
    if ([string]::IsNullOrWhiteSpace($name) -or (Test-IsIdText $name)) {
        $id = [string]$Row.roleDefinitionId
        if ([string]::IsNullOrWhiteSpace($id)) { $id = $name }
        return (Get-Message -Id 'role.noName' -Value (ConvertTo-LtrValue -Text (Get-ShortId $id)))
    }
    # The name is Microsoft's own, as Microsoft Graph gives it.
    return (ConvertTo-LtrValue -Text $name)
}

function Get-RoleNameText {
    # The same in words. Role assignments are put in groups by it.
    param($Row)

    return (ConvertTo-MessageText -Message (Get-Message -Id 'text.value' -Value (Get-RoleNameMessage -Row $Row)))
}
function Get-ServicePrincipalIndex {
    # The applications in the snapshot, by object ID.
    param($Snapshot)

    $section = Get-SnapshotSection -Snapshot $Snapshot -Name 'servicePrincipals'
    $index = @{ Read = (Test-SectionOk $section); ById = @{} }
    if ($index.Read) {
        foreach ($item in @(Get-ItemList $section.data.items)) { $index.ById[[string]$item.id] = $item }
    }
    return $index
}

function Test-IsMicrosoftServiceRow {
    # True when a role is held by one of Microsoft's own services.
    param($Row, $Index)

    if ($Row.principalType -ne 'servicePrincipal') {
        return $false
    }
    if ($null -ne $Row.principalIsMicrosoft) {
        return ($Row.principalIsMicrosoft -eq $true)
    }
    # An older snapshot does not say. It lists every application that Microsoft does
    # not own, so an application that is not in the list is one of Microsoft's.
    if (-not $Index.Read) {
        return $false
    }
    $item = $Index.ById[[string]$Row.principalId]
    if ($null -eq $item) {
        return $true
    }
    return (Test-IsMicrosoftApp $item)
}

function Get-DistinctPrincipalRow {
    # One row per principal. An active assignment is kept in preference to an eligible one.
    param($Row)

    $sorted = @(Get-ItemList $Row | Sort-Object -Property @{ Expression = { if ($_.assignmentType -eq 'Eligible') { 1 } else { 0 } } }, principalDisplayName, principalId)
    $seen = @{}
    foreach ($item in $sorted) {
        $key = [string]$item.principalId
        if (-not $seen.ContainsKey($key)) {
            $seen[$key] = $true
            $item
        }
    }
}

function Get-EligibleProblem {
    # Why the eligible assignments were not read, from the code that the read
    # kept. An older snapshot has no code, so its reason is read by its wording.
    param($RoleData)

    return (Get-SectionProblem -Section ([pscustomobject]@{ reason = [string]$RoleData.eligibleReason; code = [string]$RoleData.eligibleCode }))
}

function Get-EligibleLicenceNote {
    # The licence is named only when the licence was the reason, or when no
    # reason was kept. Nothing otherwise.
    param($RoleData)
    if ($RoleData.eligibleRead -eq $true) {
        return $null
    }
    $code = [string](Get-EligibleProblem $RoleData).Code
    if ($code -eq 'Licence' -or $code -eq 'NotRecorded') {
        return (Get-Message -Id 'role.eligible.licence')
    }
    return $null
}

function Get-EligibleEvidenceLine {
    # The line of evidence for eligible assignments that were not read.
    param($RoleData)

    $problem = Get-EligibleProblem $RoleData
    if ([string]$problem.Code -eq 'Licence' -or [string]$problem.Code -eq 'NotRecorded') {
        return (Get-Message -Id 'role.eligible.notRead')
    }
    return (Get-Message -Id 'role.eligible.notRead.reason' -Value $problem.Message)
}
function Test-IsStrongStrength {
    # True when an authentication strength asks for multi-factor sign-in in every
    # combination it allows. One that Microsoft ships does. A custom one is read
    # from its combinations: each must name two methods, or one method that is
    # multi-factor by itself. A strength that cannot be read is not counted.
    param($Strength)

    if ($null -eq $Strength) {
        return $false
    }
    if ($script:BuiltInStrengthIds -contains ([string]$Strength.id).Trim()) {
        return $true
    }
    $combinations = @(Get-ItemList $Strength.allowedCombinations | ForEach-Object { ([string]$_).Trim() } | Where-Object { $_ -ne '' })
    if ($combinations.Count -eq 0) {
        return $false
    }
    foreach ($combination in $combinations) {
        $methods = @($combination.Split(',') | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' })
        if ($methods.Count -ge 2) { continue }
        if ($script:StrongSingleMethods -notcontains $methods[0]) { return $false }
    }
    return $true
}

function Get-SetFieldName {
    # The names of the fields of an object that are set and are not in -Known. An
    # empty list and an empty text are not set. A name that holds @ is a note of
    # the service about a field, such as authenticationStrength@odata.context, which
    # Microsoft Graph sends with every policy. It is not a setting.
    # https://learn.microsoft.com/en-us/graph/api/conditionalaccessroot-list-policies
    param([AllowNull()]$InputObject, [string[]]$Known)

    if ($null -eq $InputObject) { return }
    foreach ($property in @($InputObject.PSObject.Properties)) {
        $name = [string]$property.Name
        if ($name.Contains('@') -or $Known -contains $name) { continue }
        if ($null -eq $property.Value) { continue }
        if (@(Get-ItemList $property.Value | Where-Object { -not ($_ -is [string]) -or $_.Trim() -ne '' }).Count -eq 0) { continue }
        $name
    }
}

function Get-CaPolicySummary {
    # Reduces a Conditional Access policy to the facts the checks need.
    param($Policy)

    $users = $Policy.conditions.users
    $apps = $Policy.conditions.applications
    $controls = @(Get-ItemList $Policy.grantControls.builtInControls)
    $hasStrength = ($null -ne $Policy.grantControls.authenticationStrength)
    $requiresMfa = (($controls -contains 'mfa') -or $hasStrength)
    # A strength that allows one weak step, or that cannot be read, still marks
    # the policy as one about multi-factor sign-in. It does not let it pass.
    $weakStrength = ($hasStrength -and ($controls -notcontains 'mfa') -and -not (Test-IsStrongStrength $Policy.grantControls.authenticationStrength))
    $operator = [string]$Policy.grantControls.operator
    # Everything else that the policy accepts: another built-in control, terms of
    # use, a custom control, or a kind that Microsoft adds later. Unless the policy
    # asks for all of them, each is a way round what the check looks for.
    $wanted = $(if ($controls -contains 'block') { 'block' } else { 'mfa' })
    $otherControls = @(
        $controls | Where-Object { $_ -ne $wanted }
        Get-SetFieldName -InputObject $Policy.grantControls -Known @('operator', 'builtInControls', 'authenticationStrength')
        if ($hasStrength -and ($controls -contains 'mfa') -and -not (Test-IsStrongStrength $Policy.grantControls.authenticationStrength)) { 'authenticationStrength' }
    )
    if ($operator -eq 'AND') { $otherControls = @() }

    $scoped = $false
    $locations = $Policy.conditions.locations
    if ($null -ne $locations) {
        $includeLocations = @(Get-ItemList $locations.includeLocations)
        $excludeLocations = @(Get-ItemList $locations.excludeLocations)
        if ($excludeLocations.Count -gt 0) { $scoped = $true }
        if ($includeLocations.Count -gt 0 -and $includeLocations -notcontains 'All') { $scoped = $true }
    }
    if ($null -ne $Policy.conditions.platforms) { $scoped = $true }
    if ($null -ne $Policy.conditions.devices) { $scoped = $true }
    if (@(Get-ItemList $Policy.conditions.signInRiskLevels).Count -gt 0) { $scoped = $true }
    if (@(Get-ItemList $Policy.conditions.userRiskLevels).Count -gt 0) { $scoped = $true }
    if ($null -ne $apps.applicationFilter) { $scoped = $true }
    # Any other condition that is set. An empty list is not a condition.
    $unknownConditions = @(
        Get-SetFieldName -InputObject $Policy.conditions -Known $script:KnownPolicyConditions
        Get-SetFieldName -InputObject $users -Known $script:KnownPolicyFields.users | ForEach-Object { "users.$_" }
        Get-SetFieldName -InputObject $apps -Known $script:KnownPolicyFields.applications | ForEach-Object { "applications.$_" }
    )
    if ($unknownConditions.Count -gt 0) { $scoped = $true }

    # The list of excluded users can hold the entry for guests in place of an ID.
    $excludedUserIds = @(Get-ItemList $users.excludeUsers | ForEach-Object { ([string]$_).Trim() } | Where-Object { $_ -ne '' -and $_ -ne 'GuestsOrExternalUsers' })
    $guestEntry = (@(Get-ItemList $users.excludeUsers) -contains 'GuestsOrExternalUsers')

    # Microsoft Graph gives an empty list where nothing is left out. A list that is
    # not there was not read, so it does not show that nothing is left out.
    $notReported = @(
        if ($null -eq $users.excludeUsers) { 'excludeUsers' }
        if ($null -eq $users.excludeGroups) { 'excludeGroups' }
        if ($null -eq $users.excludeRoles) { 'excludeRoles' }
        if ($null -eq $apps.excludeApplications) { 'excludeApplications' }
        if ($null -eq $Policy.conditions.clientAppTypes) { 'clientAppTypes' }
    )

    return [pscustomobject]@{
        Name            = [string]$Policy.displayName
        State           = [string]$Policy.state
        AllUsers        = (@(Get-ItemList $users.includeUsers) -contains 'All')
        AllApps         = (@(Get-ItemList $apps.includeApplications) -contains 'All')
        RequiresMfa     = $requiresMfa
        MfaOrOther      = ($requiresMfa -and $otherControls.Count -gt 0)
        OtherControls   = $otherControls
        Blocks          = ($controls -contains 'block')
        ClientAppTypes  = @(Get-ItemList $Policy.conditions.clientAppTypes)
        Scoped          = $scoped
        UnknownConditions = $unknownConditions
        NotReported     = $notReported
        WeakStrength    = $weakStrength
        StrengthName    = [string]$Policy.grantControls.authenticationStrength.displayName
        ExcludedUsers   = $excludedUserIds.Count
        ExcludedGroups  = @(Get-ItemList $users.excludeGroups).Count
        ExcludedRoles   = @(Get-ItemList $users.excludeRoles | Where-Object { [string]$_ -ne $script:DirectorySyncRoleId }).Count
        ExcludesSyncRole = (@(Get-ItemList $users.excludeRoles) -contains $script:DirectorySyncRoleId)
        ExcludedApps    = @(Get-ItemList $apps.excludeApplications).Count
        ExcludesGuests  = (($null -ne $users.excludeGuestsOrExternalUsers) -or $guestEntry)
        Policy          = $Policy
    }
}

function Get-PolicyExclusion {
    # The accounts that a policy leaves out, by name or as a member of an excluded
    # group. Each account is counted once. UnreadGroups is the number of excluded
    # groups whose members were not read, or are not in the snapshot.
    param($Policy, $GroupMember)

    $users = $Policy.conditions.users
    $ids = @{}
    foreach ($id in @(Get-ItemList $users.excludeUsers)) {
        $key = ([string]$id).Trim().ToLowerInvariant()
        if ($key -ne '' -and $key -ne 'guestsorexternalusers') { $ids[$key] = $true }
    }
    $unread = 0
    foreach ($groupId in @(Get-ItemList $users.excludeGroups)) {
        $entry = @(Get-ItemList $GroupMember | Where-Object { [string]$_.groupId -eq [string]$groupId }) | Select-Object -First 1
        # No members, and not known whether the group hides them, is not "nobody".
        $notShown = ($null -ne $entry -and @(Get-ItemList $entry.memberIds).Count -eq 0 -and $entry.hidesMembers -ne $false)
        if ($null -eq $entry -or $entry.read -ne $true -or $notShown) {
            $unread++
            continue
        }
        foreach ($id in @(Get-ItemList $entry.memberIds)) {
            $key = ([string]$id).Trim().ToLowerInvariant()
            if ($key -ne '') { $ids[$key] = $true }
        }
    }
    return [pscustomobject]@{ Count = $ids.Count; UnreadGroups = $unread; Ids = @($ids.Keys | Sort-Object) }
}

function Get-NotEmergencyLine {
    # The line that names the accounts a policy leaves out and that are not emergency
    # accounts. Microsoft says that an emergency account holds Global Administrator all
    # the time, so an account counts as one only with an active assignment. The
    # account that synchronises a directory is left out as Microsoft recommends.
    # https://learn.microsoft.com/en-us/entra/identity/role-based-access-control/security-emergency-access
    param($Name, [string[]]$Id, $Snapshot)

    $left = @($Id | Where-Object { $_ })
    if ($left.Count -eq 0) { return }
    $section = Get-SnapshotSection -Snapshot $Snapshot -Name 'roleAssignments'
    if (-not (Test-SectionOk $section)) {
        return (Get-Message -Id 'a.gap.rolesNotRead' -Value $Name)
    }
    $rows = @(Get-ItemList $section.data.assignments)
    $accepted = @($rows | Where-Object { $_.assignmentType -ne 'Eligible' -and ((Test-IsGlobalAdminRow $_) -or $_.roleTemplateId -eq $script:DirectorySyncRoleId) } | ForEach-Object { ([string]$_.principalId).ToLowerInvariant() })
    $mailboxes = @()
    $mailboxSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'exoMailboxes'
    if (Test-SectionOk $mailboxSection) { $mailboxes = @(Get-ItemList $mailboxSection.data) }
    $others = @(
        foreach ($one in @($left | Where-Object { $accepted -notcontains $_ })) {
            # The address, from a role or a mailbox that was read. The ID otherwise.
            $address = [string](@($rows | Where-Object { [string]$_.principalId -eq $one }) | Select-Object -First 1).principalUpn
            if ($address.Trim() -eq '') { $address = [string](@($mailboxes | Where-Object { [string]$_.externalDirectoryObjectId -eq $one }) | Select-Object -First 1).primarySmtpAddress }
            if ($address.Trim() -eq '') { $address = $one }
            ConvertTo-LtrValue -Text $address
        }
    )
    if ($others.Count -gt 0) { Get-Message -Id 'a.gap.notEmergency' -Value $Name, (ConvertTo-ListValue -Item $others -Join comma) }
}

function Get-PolicyGapLine {
    # The lines of evidence that say why an enabled policy for all users has a
    # gap in who or what it covers. Nothing is returned for a policy without one.
    param($Summary, $GroupMember, $Snapshot)

    $name = ConvertTo-NameValue -Text ([string]$Summary.Name)
    $exclusion = Get-PolicyExclusion -Policy $Summary.Policy -GroupMember $GroupMember
    if ($exclusion.Count -gt $script:PolicyExclusionMaximum) {
        Get-Message -Id 'a.gap.excluded' -Value $name, $exclusion.Count, $script:PolicyExclusionMaximum
    }
    else {
        Get-NotEmergencyLine -Name $name -Id $exclusion.Ids -Snapshot $Snapshot
    }
    if ($exclusion.UnreadGroups -ge 1) {
        Get-Message -Id 'a.gap.unreadGroups' -Value $name, $exclusion.UnreadGroups -Count $exclusion.UnreadGroups
    }
    if (@(Get-ItemList $Summary.UnknownConditions).Count -gt 0) {
        $conditions = ConvertTo-ListValue -Item @(Get-ItemList $Summary.UnknownConditions | ForEach-Object { ConvertTo-LtrValue -Text ([string]$_) }) -Join comma
        Get-Message -Id 'a.gap.unknownCondition' -Value $name, $conditions
    }
    if (@(Get-ItemList $Summary.OtherControls).Count -gt 0) {
        $others = ConvertTo-ListValue -Item @(Get-ItemList $Summary.OtherControls | ForEach-Object { ConvertTo-LtrValue -Text ([string]$_) }) -Join comma
        Get-Message -Id 'a.gap.otherControl' -Value $name, $others
    }
    if (@(Get-ItemList $Summary.NotReported).Count -gt 0) {
        $missing = ConvertTo-ListValue -Item @(Get-ItemList $Summary.NotReported | ForEach-Object { ConvertTo-LtrValue -Text ([string]$_) }) -Join comma
        Get-Message -Id 'a.gap.notReported' -Value $name, $missing
    }
    if ($Summary.WeakStrength -eq $true) {
        $strength = ([string]$Summary.StrengthName).Trim()
        if ($strength -eq '') { Get-Message -Id 'a.gap.weakStrength.noName' -Value $name }
        else { Get-Message -Id 'a.gap.weakStrength' -Value $name, (ConvertTo-NameValue -Text $strength) }
    }
}
function Test-CoversModernClient {
    # True when a policy applies to browsers and to modern desktop and mobile apps.
    param($Summary)

    $types = @($Summary.ClientAppTypes)
    if ($types.Count -eq 0 -or $types -contains 'all') {
        return $true
    }
    return (($types -contains 'browser') -and ($types -contains 'mobileAppsAndDesktopClients'))
}

function Test-HasPolicyGap {
    # True when an enabled policy leaves out something or someone it should cover.
    param($Summary, $GroupMember, $Snapshot)

    return ($Summary.Scoped -or $Summary.ExcludedRoles -gt 0 -or $Summary.ExcludedApps -gt 0 -or $Summary.ExcludesGuests -or @(Get-PolicyGapLine -Summary $Summary -GroupMember $GroupMember -Snapshot $Snapshot).Count -gt 0)
}

function Get-OlderClientBlock {
    # The policies that block older sign-in methods for all users and all apps, and
    # what they cover. Checks 5 and 7 both rest on it.
    param($Summary, $GroupMember, $Snapshot)

    $blocking = @($Summary | Where-Object {
            $_.Blocks -and $_.AllUsers -and $_.AllApps -and (($_.ClientAppTypes -contains 'exchangeActiveSync') -or ($_.ClientAppTypes -contains 'other'))
        })
    $enabled = @($blocking | Where-Object { $_.State -eq 'enabled' })
    $covered = @($enabled | ForEach-Object { $_.ClientAppTypes } | Where-Object { $_ -eq 'exchangeActiveSync' -or $_ -eq 'other' } | Select-Object -Unique)
    $loose = @($enabled | Where-Object { Test-HasPolicyGap -Summary $_ -GroupMember $GroupMember -Snapshot $Snapshot })
    return [pscustomobject]@{
        Blocking = $blocking
        Enabled  = $enabled
        Covered  = $covered
        Loose    = $loose
        Whole    = ($covered.Count -ge 2 -and $loose.Count -eq 0)
    }
}

function Test-CoversOlderClient {
    # True when a policy applies to older mail programs too, and not only to
    # browsers and modern apps.
    param($Summary)

    $types = @($Summary.ClientAppTypes)
    if ($types.Count -eq 0 -or $types -contains 'all') { return $true }
    return (($types -contains 'exchangeActiveSync') -and ($types -contains 'other'))
}

function Get-ExclusionMessage {
    # What a policy leaves out, to read on inside the line about the policy:
    # 'excludes 1 user, 2 groups'. Each kind is an entry with its plural forms.
    param($Summary)

    $parts = @()
    if ($Summary.ExcludedUsers -gt 0) { $parts += Get-Message -Id 'a.excluded.users' -Value ([int]$Summary.ExcludedUsers) -Count ([int]$Summary.ExcludedUsers) }
    if ($Summary.ExcludedGroups -gt 0) { $parts += Get-Message -Id 'a.excluded.groups' -Value ([int]$Summary.ExcludedGroups) -Count ([int]$Summary.ExcludedGroups) }
    if ($Summary.ExcludedRoles -gt 0) { $parts += Get-Message -Id 'a.excluded.roles' -Value ([int]$Summary.ExcludedRoles) -Count ([int]$Summary.ExcludedRoles) }
    if ($Summary.ExcludesSyncRole) { $parts += Get-Message -Id 'a.excluded.syncRole' }
    if ($Summary.ExcludedApps -gt 0) { $parts += Get-Message -Id 'a.excluded.apps' -Value ([int]$Summary.ExcludedApps) -Count ([int]$Summary.ExcludedApps) }
    if ($Summary.ExcludesGuests) { $parts += Get-Message -Id 'a.excluded.guests' }
    if ($parts.Count -eq 0) {
        return (Get-Message -Id 'a.excludes.none')
    }
    return (Get-Message -Id 'a.excludes' -Value (ConvertTo-ListValue -Item $parts -Join comma))
}

function Get-ExclusionText {
    # The same in words, in the language in use.
    param($Summary)

    return (ConvertTo-MessageText -Message (Get-ExclusionMessage -Summary $Summary))
}
function Test-UserExcludedFromPolicy {
    param($Policy, [string]$UserId, $GroupMember)

    $users = $Policy.conditions.users
    if (@(Get-ItemList $users.excludeUsers) -contains $UserId) {
        return $true
    }
    foreach ($groupId in @(Get-ItemList $users.excludeGroups)) {
        $entry = @(Get-ItemList $GroupMember | Where-Object { $_.groupId -eq $groupId }) | Select-Object -First 1
        if ($null -ne $entry -and (@(Get-ItemList $entry.memberIds) -contains $UserId)) {
            return $true
        }
    }
    return $false
}

function Get-SecurityDefaultsState {
    # On, Off or NotRead, and the line of evidence that says so. An answer that
    # does not say whether they are on counts as not read. It is never "off".
    param($Snapshot)

    $section = Get-SnapshotSection -Snapshot $Snapshot -Name 'securityDefaults'
    if (-not (Test-SectionOk $section)) {
        return [pscustomobject]@{ State = 'NotRead'; Message = (Get-Message -Id 'a5.defaultsNotRead' -Value (Get-SectionProblem -Section $section).Message) }
    }
    if ($section.data.isEnabled -isnot [bool]) {
        return [pscustomobject]@{ State = 'NotRead'; Message = (Get-Message -Id 'a5.defaultsNotRead' -Value (Get-Message -Id 'problem.reason.defaultsNotSaid')) }
    }
    if ($section.data.isEnabled) { return [pscustomobject]@{ State = 'On'; Message = (Get-Message -Id 'a.defaults.on') } }
    return [pscustomobject]@{ State = 'Off'; Message = (Get-Message -Id 'a.defaults.off') }
}

function Test-PolicyStateKnown {
    # True when a policy came back as on, off or report-only.
    param($Summary)

    return (@('enabled', 'disabled', 'enabledForReportingButNotEnforced') -contains [string]$Summary.State)
}

function Get-LegacySignIn {
    # Sign-ins that used an older client, which cannot ask for a second step.
    param($SignInData)

    foreach ($item in @(Get-ItemList $SignInData.items)) {
        $client = [string]$item.clientAppUsed
        if (-not [string]::IsNullOrWhiteSpace($client) -and ($script:ModernClientAppNames -notcontains $client)) {
            $item
        }
    }
}

function Test-CheckA1 {
    param($Snapshot, $Definition)

    $section = Get-SnapshotSection -Snapshot $Snapshot -Name 'roleAssignments'
    if (-not (Test-SectionOk $section)) {
        return Get-NotAvailableResult -Definition $Definition -Section $section -WhatId 'notAvailable.roleAssignments'
    }

    $rows = @(Get-ItemList $section.data.assignments | Where-Object { Test-IsGlobalAdminRow $_ })
    $userRows = @(Get-DistinctPrincipalRow ($rows | Where-Object { $_.principalType -eq 'user' }))
    $otherRows = @(Get-DistinctPrincipalRow ($rows | Where-Object { $_.principalType -ne 'user' }))
    $guests = @($userRows | Where-Object { Test-IsOutsideAccount $_ })
    $count = $userRows.Count
    # An account that is blocked from signing in cannot be used to get back in,
    # so it does not count towards the lower limit. It still holds the role, and
    # can be unblocked, so it counts towards the upper one.
    $blocked = @($userRows | Where-Object { $_.accountEnabled -eq $false })
    $usable = $count - $blocked.Count

    $evidence = @()
    if ($blocked.Count -gt 0) {
        $evidence += Get-Message -Id 'a1.count.blocked' -Value $count, $usable, $blocked.Count
    }
    else {
        $evidence += Get-Message -Id 'a1.count' -Value $count
    }
    foreach ($row in $userRows) { $evidence += Get-PrincipalMessage -Row $row }
    if ($otherRows.Count -gt 0) {
        $evidence += Get-Message -Id 'a1.others' -Value $otherRows.Count
        foreach ($row in $otherRows) { $evidence += Get-PrincipalMessage -Row $row }
    }
    if ($section.data.eligibleRead -ne $true) {
        $evidence += Get-EligibleEvidenceLine $section.data
    }
    if (Test-ReaderHoldsGlobalAdmin -Snapshot $Snapshot) {
        $evidence += Get-Message -Id 'a1.reader' -Value (ConvertTo-LtrValue -Text ([string]$Snapshot.signedInAs).Trim())
    }

    # Every finding names the range the tool uses, from the lower to the upper number.
    $range = @($script:GlobalAdminMinimum, $script:GlobalAdminMaximum)
    $confirm = $null
    if ($count -lt $script:GlobalAdminMinimum) {
        $status = 'Fail'
        $detail = Get-Message -Id 'a1.fail.few' -Value $range
    }
    elseif ($usable -lt $script:GlobalAdminMinimum) {
        $status = 'Fail'
        $detail = Get-Message -Id 'a1.fail.fewUsable' -Value $range
    }
    elseif ($count -gt $script:GlobalAdminMaximum) {
        $status = 'Fail'
        $detail = Get-Message -Id 'a1.fail.many' -Value $range
    }
    elseif ($otherRows.Count -gt 0 -or $guests.Count -gt 0) {
        $status = 'Warning'
        $detail = Get-Message -Id 'a1.warning.others' -Value $range
    }
    elseif ($blocked.Count -gt 0) {
        $status = 'Warning'
        $detail = Get-Message -Id 'a1.warning.blocked' -Value $range
    }
    elseif (@($userRows | Where-Object { $_.accountEnabled -isnot [bool] -or [string]::IsNullOrWhiteSpace([string]$_.userType) }).Count -gt 0) {
        # Not known to be able to sign in, or not known to be a guest or not.
        $status = 'NotAvailable'
        $detail = Get-Message -Id 'a1.notComplete.accounts' -Value $script:GlobalAdminMinimum, $script:GlobalAdminMaximum
    }
    elseif ($section.data.eligibleRead -ne $true -and [string](Get-EligibleProblem $section.data).Code -ne 'Licence') {
        # Without the licence there are no eligible assignments. After any other
        # failure, or when no reason was kept, there may be some, and they count
        # towards the upper limit.
        $status = 'NotAvailable'
        $detail = Get-Message -Id 'a1.notComplete.eligible' -Value $script:GlobalAdminMinimum, $script:GlobalAdminMaximum
    }
    elseif (@($rows | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_.viaGroup) }).Count -gt 0) {
        # An owner of the group can add people to it, with any licence that allows
        # such a group. With Microsoft Entra ID P2, people may also make themselves
        # a member. The tool reads neither, so a group never gives a pass.
        # https://learn.microsoft.com/en-us/entra/identity/role-based-access-control/groups-concept
        $status = 'Manual'
        $detail = Get-Message -Id 'a1.manual.group' -Value $range
        $confirm = Get-Message -Id 'a1.manual.group.confirm'
    }
    else {
        $status = 'Pass'
        $detail = Get-Message -Id 'a1.pass' -Value $range
        $confirm = Get-Message -Id 'a1.pass.confirm'
    }

    return ConvertTo-CheckResult -Definition $Definition -Status $status -Evidence $evidence -Detail $detail -ToConfirm $confirm -Licence (Get-EligibleLicenceNote $section.data)
}
function Test-CheckA2 {
    param($Snapshot, $Definition)

    $section = Get-SnapshotSection -Snapshot $Snapshot -Name 'roleAssignments'
    if (-not (Test-SectionOk $section)) {
        return Get-NotAvailableResult -Definition $Definition -Section $section -WhatId 'notAvailable.roleAssignments'
    }

    # A role held by one of Microsoft's own services is set up by Microsoft. It is not
    # a person or an application that the business chose, so it is listed apart and
    # is not counted as an admin role in use.
    $index = Get-ServicePrincipalIndex -Snapshot $Snapshot
    $allRows = @(Get-ItemList $section.data.assignments | Where-Object { -not (Test-IsGlobalAdminRow $_) })
    $serviceRows = @($allRows | Where-Object { Test-IsMicrosoftServiceRow -Row $_ -Index $index })
    $rows = @($allRows | Where-Object { -not (Test-IsMicrosoftServiceRow -Row $_ -Index $index) })

    $evidence = @()
    $roleGroups = @($rows | Group-Object -Property { Get-RoleNameText $_ } | Sort-Object -Property Name)
    $evidence += Get-Message -Id 'a2.count' -Value $roleGroups.Count, $rows.Count
    foreach ($group in $roleGroups) {
        $holders = @(Get-DistinctPrincipalRow $group.Group | ForEach-Object { Get-PrincipalMessage -Row $_ })
        $evidence += Get-Message -Id $(if ($group.Group[0].roleTemplateId -eq $script:DirectorySyncRoleId) { 'a2.syncRole' } else { 'a2.role' }) -Value (Get-RoleNameMessage -Row $group.Group[0]), (ConvertTo-ListValue -Item $holders -Join semicolon)
    }
    if ($serviceRows.Count -gt 0) {
        $evidence += Get-Message -Id 'a2.services' -Value $serviceRows.Count
        foreach ($group in @($serviceRows | Group-Object -Property { Get-RoleNameText $_ } | Sort-Object -Property Name)) {
            $holders = @(Get-DistinctPrincipalRow $group.Group | ForEach-Object { $name = [string]$_.principalDisplayName; if ($name.Trim() -eq '') { Get-Message -Id 'a2.serviceNoName' } else { ConvertTo-NameValue -Text $name } })
            $evidence += Get-Message -Id 'a2.serviceRole' -Value (Get-RoleNameMessage -Row $group.Group[0]), (ConvertTo-ListValue -Item $holders -Join semicolon)
        }
    }
    if ($section.data.eligibleRead -ne $true) {
        $evidence += Get-EligibleEvidenceLine $section.data
    }

    $flagged = @($rows | Where-Object { (Test-IsOutsideAccount $_) -or $_.principalType -eq 'unknown' })
    if ($flagged.Count -gt 0) {
        $status = 'Warning'
        $detail = Get-Message -Id 'a2.warning.detail'
        $confirm = Get-Message -Id 'a2.warning.confirm'
    }
    elseif ($rows.Count -eq 0) {
        $status = 'Manual'
        $detail = Get-Message -Id 'a2.none.detail'
        $confirm = Get-Message -Id 'a2.none.confirm'
    }
    else {
        $status = 'Manual'
        $detail = Get-Message -Id 'a2.manual.detail'
        $confirm = Get-Message -Id 'a2.manual.confirm'
    }

    return ConvertTo-CheckResult -Definition $Definition -Status $status -Evidence $evidence -Detail $detail -ToConfirm $confirm -Licence (Get-EligibleLicenceNote $section.data)
}function Test-CheckA3 {
    param($Snapshot, $Definition)

    $partnerSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'partnerAccess'
    $roleSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'roleAssignments'
    if (-not (Test-SectionOk $partnerSection) -and -not (Test-SectionOk $roleSection)) {
        return Get-NotAvailableResult -Definition $Definition -Section $partnerSection -WhatId 'notAvailable.partner'
    }

    $evidence = @()
    $found = 0

    if (Test-SectionOk $partnerSection) {
        $providers = @(Get-ItemList $partnerSection.data.serviceProviders)
        $evidence += Get-Message -Id 'a3.providers' -Value $providers.Count
        foreach ($provider in $providers) { $evidence += Get-Message -Id 'a3.provider' -Value (ConvertTo-LtrValue -Text ([string]$provider.tenantId)) }
        $found += $providers.Count
    }
    else {
        $evidence += Get-Message -Id 'a3.partnerNotRead' -Value (Get-SectionProblem -Section $partnerSection).Message
    }

    if (Test-SectionOk $roleSection) {
        $unknown = @(Get-ItemList $roleSection.data.assignments | Where-Object { $_.principalType -eq 'unknown' })
        $evidence += Get-Message -Id 'a3.unknown' -Value $unknown.Count
        foreach ($row in $unknown) { $evidence += Get-Message -Id 'a3.unknownRow' -Value (Get-RoleNameMessage -Row $row), (ConvertTo-LtrValue -Text ([string]$row.principalId)) }
        $found += $unknown.Count
    }
    else {
        $evidence += Get-Message -Id 'a3.rolesNotRead' -Value (Get-SectionProblem -Section $roleSection).Message
    }

    $instruction = Get-Message -Id 'a3.instruction'
    if ($found -gt 0) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'Warning' -Evidence $evidence -Detail (Get-Message -Id 'a3.warning') -ToConfirm $instruction
    }
    return ConvertTo-CheckResult -Definition $Definition -Status 'Manual' -Evidence $evidence -Detail (Get-Message -Id 'a3.manual') -ToConfirm $instruction
}
function Test-CheckA4 {
    param($Snapshot, $Definition)

    $roleSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'roleAssignments'
    if (-not (Test-SectionOk $roleSection)) {
        return Get-NotAvailableResult -Definition $Definition -Section $roleSection -WhatId 'notAvailable.roleAssignments'
    }

    $closing = Get-Message -Id 'a4.closing'
    $rows = @(Get-ItemList $roleSection.data.assignments | Where-Object { (Test-IsGlobalAdminRow $_) -and $_.principalType -eq 'user' -and $_.assignmentType -ne 'Eligible' })
    $cloudOnly = @(Get-DistinctPrincipalRow ($rows | Where-Object { $_.onPremisesSyncEnabled -ne $true -and -not (Test-IsOutsideAccount $_) -and $_.accountEnabled -ne $false }))

    $evidence = @()
    $evidence += Get-Message -Id 'a4.cloudOnly' -Value $cloudOnly.Count
    # The accounts that were counted, as plain facts. Nothing is judged from a name.
    foreach ($row in $cloudOnly) { $evidence += Get-PrincipalMessage -Row $row }
    if ($cloudOnly.Count -gt 0) {
        $onInitialDomain = @($cloudOnly | Where-Object { [string]$_.principalUpn -match '(?i)@[^@\s]+\.onmicrosoft\.com$' })
        $evidence += Get-Message -Id 'a4.onInitialDomain' -Value $onInitialDomain.Count
    }

    $caSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'conditionalAccess'
    if (-not (Test-SectionOk $caSection)) {
        $evidence += Get-Message -Id 'a4.caNotRead' -Value (Get-SectionProblem -Section $caSection).Message
        return ConvertTo-CheckResult -Definition $Definition -Status 'Manual' -Evidence $evidence -Detail (Get-Message -Id 'a4.caNotRead.detail') -ToConfirm $closing
    }
    $mfaPolicies = @(
        foreach ($policy in @(Get-ItemList $caSection.data.policies)) {
            $summary = Get-CaPolicySummary $policy
            if ($summary.State -eq 'enabled' -and $summary.AllUsers -and $summary.RequiresMfa) { $summary }
        }
    )
    if ($mfaPolicies.Count -eq 0) {
        $evidence += Get-Message -Id 'a4.noPolicy'
        return ConvertTo-CheckResult -Definition $Definition -Status 'Manual' -Evidence $evidence -Detail (Get-Message -Id 'a4.noPolicy.detail') -ToConfirm $closing
    }
    $candidates = @(
        foreach ($row in $cloudOnly) {
            $excludedFromAll = $true
            foreach ($summary in $mfaPolicies) {
                if (-not (Test-UserExcludedFromPolicy -Policy $summary.Policy -UserId ([string]$row.principalId) -GroupMember $caSection.data.excludedGroupMembers)) {
                    $excludedFromAll = $false
                }
            }
            if ($excludedFromAll) { $row }
        }
    )

    if ($candidates.Count -gt 0) {
        $evidence += Get-Message -Id 'a4.candidates' -Value $candidates.Count
        foreach ($row in $candidates) { $evidence += Get-Message -Id 'a4.candidate' -Value (Get-PrincipalMessage -Row $row) }
        return ConvertTo-CheckResult -Definition $Definition -Status 'Manual' -Evidence $evidence -Detail (Get-Message -Id 'a4.candidates.detail') -ToConfirm $closing
    }

    # An excluded group that was not read may hold such an account.
    $unread = @(
        foreach ($summary in $mfaPolicies) {
            $exclusion = Get-PolicyExclusion -Policy $summary.Policy -GroupMember $caSection.data.excludedGroupMembers
            if ($exclusion.UnreadGroups -ge 1) { Get-Message -Id 'a.gap.unreadGroups' -Value (ConvertTo-NameValue -Text ([string]$summary.Name)), $exclusion.UnreadGroups -Count $exclusion.UnreadGroups }
        }
    )
    if ($unread.Count -gt 0) { $evidence += $unread } else { $evidence += Get-Message -Id 'a4.none' }
    return ConvertTo-CheckResult -Definition $Definition -Status 'Warning' -Evidence $evidence -Detail (Get-Message -Id 'a4.none.detail') -ToConfirm $closing
}
function Test-CheckA5 {
    param($Snapshot, $Definition)

    $licence = Get-Message -Id 'a5.licence'
    $defaultsSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'securityDefaults'
    $caSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'conditionalAccess'
    if (-not (Test-SectionOk $defaultsSection) -and -not (Test-SectionOk $caSection)) {
        return Get-NotAvailableResult -Definition $Definition -Section $caSection -WhatId 'notAvailable.securityDefaults' -Licence $licence
    }

    $note = Get-Message -Id 'a5.note'
    $evidence = @()

    $defaults = Get-SecurityDefaultsState -Snapshot $Snapshot
    $evidence += $defaults.Message
    if ($defaults.State -eq 'On') {
        return ConvertTo-CheckResult -Definition $Definition -Status 'Pass' -Evidence $evidence -Licence $licence -Detail (Get-Message -Id 'a5.defaults.detail') -ToConfirm $note
    }
    if (-not (Test-SectionOk $caSection)) {
        return Get-NotAvailableResult -Definition $Definition -Section $caSection -WhatId 'notAvailable.conditionalAccess' -Licence $licence
    }

    $summaries = @(Get-ItemList $caSection.data.policies | ForEach-Object { Get-CaPolicySummary $_ })
    $mfa = @($summaries | Where-Object { $_.RequiresMfa })
    $full = @($mfa | Where-Object { $_.AllUsers -and $_.AllApps -and (Test-CoversModernClient $_) })
    $enabledFull = @($full | Where-Object { $_.State -eq 'enabled' })
    $members = $caSection.data.excludedGroupMembers
    $noGap = @($enabledFull | Where-Object { -not $_.MfaOrOther -and -not (Test-HasPolicyGap -Summary $_ -GroupMember $members -Snapshot $Snapshot) })
    # A policy for browsers and modern apps leaves older mail programs with one step,
    # unless they are blocked in a way that would let check 7 pass.
    $olderBlocked = (Get-OlderClientBlock -Summary $summaries -GroupMember $members -Snapshot $Snapshot).Whole
    $strict = @($noGap | Where-Object { $olderBlocked -or (Test-CoversOlderClient $_) })
    $reportOnly = @($full | Where-Object { $_.State -eq 'enabledForReportingButNotEnforced' })
    $partial = @($mfa | Where-Object { $_.State -eq 'enabled' -and -not ($_.AllUsers -and $_.AllApps) })

    $evidence += Get-Message -Id 'a5.policiesRead' -Value $summaries.Count
    foreach ($summary in $enabledFull) { $evidence += Get-Message -Id 'a5.enabledFull' -Value (ConvertTo-NameValue -Text ([string]$summary.Name)), (Get-ExclusionMessage -Summary $summary) }
    foreach ($summary in $reportOnly) { $evidence += Get-Message -Id 'a5.reportOnly' -Value (ConvertTo-NameValue -Text ([string]$summary.Name)) }
    if ($partial.Count -gt 0) { $evidence += Get-Message -Id 'a5.partial' -Value $partial.Count }
    foreach ($summary in $enabledFull) {
        foreach ($line in @(Get-PolicyGapLine -Summary $summary -GroupMember $members -Snapshot $Snapshot)) { $evidence += $line }
    }

    if ($strict.Count -eq 0 -and -not $olderBlocked) {
        foreach ($summary in @($enabledFull | Where-Object { -not (Test-CoversOlderClient $_) })) { $evidence += Get-Message -Id 'a5.gap.olderClients' -Value (ConvertTo-NameValue -Text ([string]$summary.Name)) }
    }

    if ($strict.Count -gt 0) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'Pass' -Evidence $evidence -Licence $licence -Detail (Get-Message -Id 'a5.pass.detail') -ToConfirm @((Get-Message -Id 'a5.pass.confirm'), $note)
    }
    if ($enabledFull.Count -gt 0) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'Warning' -Evidence $evidence -Licence $licence -Detail (Get-Message -Id 'a5.warning.detail' -Value $script:PolicyExclusionMaximum) -ToConfirm $note
    }
    if ($defaults.State -eq 'NotRead') {
        return ConvertTo-CheckResult -Definition $Definition -Status 'NotAvailable' -Evidence $evidence -Licence $licence -Detail (Get-Message -Id 'a5.notComplete') -ToConfirm $note
    }
    if (@($full | Where-Object { -not (Test-PolicyStateKnown $_) }).Count -gt 0) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'NotAvailable' -Evidence $evidence -Licence $licence -Detail (Get-Message -Id 'a.policyStateNotKnown') -ToConfirm $note
    }
    return ConvertTo-CheckResult -Definition $Definition -Status 'Fail' -Evidence $evidence -Licence $licence -Detail (Get-Message -Id 'a5.fail.detail') -ToConfirm $note
}
function Get-MethodReach {
    # For whom a sign-in method that is on is on: Everyone, Part or NotRead. An
    # older snapshot does not hold it. It is then NotRead, never "everyone".
    param($Method)

    if ($Method.allUsers -isnot [bool] -or $null -eq $Method.includedGroups -or $null -eq $Method.excludedGroups) { return 'NotRead' }
    if ($Method.allUsers -and [int]$Method.excludedGroups -eq 0) { return 'Everyone' }
    return 'Part'
}

function Test-CheckA6 {
    param($Snapshot, $Definition)

    $licence = Get-Message -Id 'a6.licence'
    $section = Get-SnapshotSection -Snapshot $Snapshot -Name 'authenticationMethodsPolicy'
    if (-not (Test-SectionOk $section)) {
        return Get-NotAvailableResult -Definition $Definition -Section $section -WhatId 'notAvailable.authMethods' -Licence $licence
    }
    $methods = @(Get-ItemList $section.data.methods)
    if ($methods.Count -eq 0) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'NotAvailable' -Licence $licence -Detail (Get-Message -Id 'a6.noMethods')
    }

    $state = @{}
    foreach ($method in $methods) { $state[[string]$method.id] = [string]$method.state }
    # The names of the methods whose state came back as neither on nor off.
    $notKnown = @(@('Sms', 'Voice', 'MicrosoftAuthenticator', 'Fido2') | Where-Object { @('enabled', 'disabled') -notcontains $state[$_] })
    $smsOn = ($state['Sms'] -eq 'enabled')
    $voiceOn = ($state['Voice'] -eq 'enabled')
    $authenticatorOn = ($state['MicrosoftAuthenticator'] -eq 'enabled')
    $passkeyOn = ($state['Fido2'] -eq 'enabled')
    $migration = [string]$section.data.policyMigrationState

    $evidence = @()
    # One line for each of the four methods the check rests on. The table of
    # strings has a whole line for each method in each state that Microsoft
    # Graph gives, and one for a state that the tool does not know.
    foreach ($name in @('Sms', 'Voice', 'MicrosoftAuthenticator', 'Fido2')) {
        $value = [string]$state[$name]
        if ([string]::IsNullOrWhiteSpace($value)) { $evidence += Get-Message -Id "a6.method.$name.notListed" }
        elseif ($value -ceq 'enabled') { $evidence += Get-Message -Id "a6.method.$name.enabled" }
        elseif ($value -ceq 'disabled') { $evidence += Get-Message -Id "a6.method.$name.disabled" }
        else { $evidence += Get-Message -Id "a6.method.$name.other" -Value (ConvertTo-LtrValue -Text $value) }
    }
    # A stronger method helps only the people it is on for.
    $reach = @()
    $appReach = 'Part'
    foreach ($method in @($methods | Where-Object { @('MicrosoftAuthenticator', 'Fido2') -contains [string]$_.id -and [string]$_.state -eq 'enabled' })) {
        $name = [string]$method.id
        $one = Get-MethodReach -Method $method
        $reach += $one
        if ($name -eq 'MicrosoftAuthenticator') { $appReach = $one }
        if ($one -eq 'NotRead') { $evidence += Get-Message -Id "a6.who.$name.notRead" }
        elseif ($one -eq 'Part' -and $method.allUsers) { $evidence += Get-Message -Id "a6.who.$name.except" -Value ([int]$method.excludedGroups) }
        elseif ($one -eq 'Part') { $evidence += Get-Message -Id "a6.who.$name.groups" -Value ([int]$method.includedGroups), ([int]$method.excludedGroups) }
    }
    $forEveryone = ($reach -contains 'Everyone')
    # Microsoft is moving the method settings from two older places into this policy.
    switch ($migration) {
        'preMigration' { $evidence += Get-Message -Id 'a6.move.notStarted' }
        'migrationInProgress' { $evidence += Get-Message -Id 'a6.move.inProgress' }
        'migrationComplete' { $evidence += Get-Message -Id 'a6.move.complete' }
        default { $evidence += Get-Message -Id 'a6.move.unknown' }
    }

    $registration = Get-SnapshotSection -Snapshot $Snapshot -Name 'userRegistrationDetails'
    if (Test-SectionOk $registration) {
        # A newer snapshot holds two counts. An older one holds a line for each user.
        $details = @(Get-ItemList $registration.data)
        if ($details.Count -eq 1 -and $null -ne $details[0].userCount) {
            $evidence += Get-Message -Id 'a6.phones' -Value ([int]$details[0].mobilePhoneCount), ([int]$details[0].userCount)
        }
        else {
            $withPhone = @($details | Where-Object { @(Get-ItemList $_.methodsRegistered) -contains 'mobilePhone' })
            $evidence += Get-Message -Id 'a6.phones' -Value $withPhone.Count, $details.Count
        }
    }
    else {
        $evidence += Get-Message -Id 'a6.registrationNotRead' -Value (Get-SectionProblem -Section $registration).Message
    }

    # Only the word for "complete" shows that the older settings no longer count.
    $migrationOpen = ($migration -ne 'migrationComplete')
    $nextStep = $null
    $confirm = $null
    if (-not $authenticatorOn -and -not $passkeyOn -and ($notKnown -contains 'MicrosoftAuthenticator' -or $notKnown -contains 'Fido2')) {
        $status = 'NotAvailable'
        $detail = Get-Message -Id 'a6.stateNotKnown'
    }
    elseif (-not $authenticatorOn -and -not $passkeyOn) {
        $status = 'Fail'
        $detail = Get-Message -Id 'a6.fail.none'
        $nextStep = Get-Message -Id 'a6.next.none'
    }
    elseif ($smsOn -or $voiceOn -or $migrationOpen) {
        # Microsoft warns against switching a method off while security defaults are
        # on, because that can lock everyone out of the tenant. Finishing the move
        # from the older settings can switch methods off too. So the advice to do
        # either is given only when security defaults were read and are off.
        # https://learn.microsoft.com/en-us/entra/fundamentals/security-defaults
        $defaults = Get-SecurityDefaultsState -Snapshot $Snapshot
        $evidence += $defaults.Message
        if ($defaults.State -eq 'NotRead') {
            $status = 'Warning'
            $detail = Get-Message -Id 'a6.warning.defaultsNotRead'
            $nextStep = Get-Message -Id 'a6.next.defaultsNotRead'
        }
        elseif ($defaults.State -eq 'On' -and $appReach -eq 'Everyone') {
            # All that Microsoft asks for is done, and there is nothing to switch off.
            $status = 'Manual'
            $detail = Get-Message -Id 'a6.manual.defaultsOn'
            $nextStep = Get-Message -Id 'a6.next.defaultsOn'
        }
        elseif ($defaults.State -eq 'On') {
            $status = 'Warning'
            $detail = Get-Message -Id 'a6.warning.defaultsOn'
            $nextStep = Get-Message -Id 'a6.next.defaultsOn'
        }
        else {
            $readOn = ConvertTo-UtcDate $Snapshot.collectedAt
            if (-not $migrationOpen -and $forEveryone -and $null -ne $readOn -and $readOn -ge (ConvertTo-UtcDate $script:SmsChangeDate)) {
                # The day of the read decides, not the version of the tool. Microsoft
                # leaves both settings on after the change, so that people can register
                # a passkey. The tool cannot tell whether anyone still needs that.
                $status = 'Manual'
                $detail = Get-Message -Id 'a6.manual.afterChange'
                $nextStep = Get-Message -Id 'check.A6.next.Fail'
            }
            elseif ($smsOn) {
                $status = 'Fail'
                $detail = Get-Message -Id 'a6.fail.sms'
            }
            else {
                $status = 'Warning'
                $detail = Get-Message -Id 'a6.warning'
            }
            # Someone the stronger method is not on for would be cut off.
            if (-not $forEveryone) { $nextStep = Get-Message -Id 'a6.next.groups' }
        }
    }
    elseif ($notKnown -contains 'Sms' -or $notKnown -contains 'Voice') {
        $status = 'NotAvailable'
        $detail = Get-Message -Id 'a6.stateNotKnown'
    }
    elseif (-not $forEveryone -and $reach -contains 'NotRead') {
        $status = 'NotAvailable'
        $detail = Get-Message -Id 'a6.groupsNotRead'
    }
    elseif (-not $forEveryone) {
        $status = 'Warning'
        $detail = Get-Message -Id 'a6.warning.groups'
        $nextStep = Get-Message -Id 'a6.next.groups'
    }
    elseif ($appReach -ne 'Everyone' -and (Get-SecurityDefaultsState -Snapshot $Snapshot).State -ne 'Off') {
        # Passkeys alone are on for everyone. That is strong, but security defaults
        # ask people for the app, and Microsoft warns against switching a method off
        # while they are on. So it is a pass only when they were read and are off.
        $defaults = Get-SecurityDefaultsState -Snapshot $Snapshot
        $evidence += $defaults.Message
        if ($appReach -eq 'NotRead') {
            $status = 'NotAvailable'
            $detail = Get-Message -Id 'a6.groupsNotRead'
        }
        elseif ($defaults.State -eq 'On') {
            $status = 'Warning'
            $detail = Get-Message -Id 'a6.warning.passkeysDefaultsOn'
            $nextStep = Get-Message -Id 'a6.next.defaultsOn'
        }
        else {
            $status = 'Warning'
            $detail = Get-Message -Id 'a6.warning.passkeysDefaultsNotRead'
            $nextStep = Get-Message -Id 'a6.next.defaultsNotRead'
        }
    }
    else {
        $status = 'Pass'
        $detail = Get-Message -Id 'a6.pass'
    }
    # https://learn.microsoft.com/en-us/entra/identity/authentication/concept-sms-voice-retirement
    if ($smsOn -or $voiceOn) { $confirm = Get-Message -Id 'a6.retirement' }

    return ConvertTo-CheckResult -Definition $Definition -Status $status -Evidence $evidence -Detail $detail -ToConfirm $confirm -OtherNextStep $nextStep -Licence $licence
}
function Test-CheckA7 {
    param($Snapshot, $Definition)

    $licence = Get-Message -Id 'a7.licence'
    $defaultsSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'securityDefaults'
    $caSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'conditionalAccess'
    if (-not (Test-SectionOk $defaultsSection) -and -not (Test-SectionOk $caSection)) {
        return Get-NotAvailableResult -Definition $Definition -Section $caSection -WhatId 'notAvailable.securityDefaults' -Licence $licence
    }

    $evidence = @()
    # What the sign-in logs add. It goes last, after the setting that the status rests on.
    $successfulLegacy = 0
    $logLine = $null
    $signInSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'signIns'
    if (Test-SectionOk $signInSection) {
        $legacy = @(Get-LegacySignIn $signInSection.data)
        $successfulLegacy = @($legacy | Where-Object { [string]$_.errorCode -eq '0' }).Count
        if ($signInSection.data.truncated -eq $true) {
            $logLine = Get-Message -Id 'a7.log.truncated' -Value $legacy.Count, $successfulLegacy
        }
        else {
            $logLine = Get-Message -Id 'a7.log' -Value $legacy.Count, $successfulLegacy
        }
        $noOutcome = @($legacy | Where-Object { [string]::IsNullOrWhiteSpace([string]$_.errorCode) }).Count
        if ($noOutcome -gt 0) { $logLine = @($logLine, (Get-Message -Id 'a.signIn.noOutcome' -Value $noOutcome)) }
    }
    else {
        $logLine = Get-Message -Id 'a7.logNotRead' -Value (Get-SectionProblem -Section $signInSection).Message
    }

    $status = $null
    $detail = $null
    $confirm = $null
    $defaults = Get-SecurityDefaultsState -Snapshot $Snapshot
    if ($defaults.State -eq 'On') {
        $evidence += $defaults.Message
        $status = 'Pass'
        $detail = Get-Message -Id 'a7.defaults.detail'
    }    elseif (-not (Test-SectionOk $caSection)) {
        return Get-NotAvailableResult -Definition $Definition -Section $caSection -WhatId 'notAvailable.conditionalAccess' -Licence $licence
    }
    else {
        $evidence += $defaults.Message
        $summaries = @(Get-ItemList $caSection.data.policies | ForEach-Object { Get-CaPolicySummary $_ })
        $members = $caSection.data.excludedGroupMembers
        $block = Get-OlderClientBlock -Summary $summaries -GroupMember $members -Snapshot $Snapshot
        $blocking = @($block.Blocking)
        $enabled = @($block.Enabled)
        $reportOnly = @($blocking | Where-Object { $_.State -eq 'enabledForReportingButNotEnforced' })
        $covered = @($block.Covered)
        $loose = @($block.Loose)

        foreach ($summary in $enabled) {
            $types = ConvertTo-ListValue -Item @($summary.ClientAppTypes | ForEach-Object { ConvertTo-LtrValue -Text ([string]$_) }) -Join comma
            $evidence += Get-Message -Id 'a7.enabled' -Value (ConvertTo-NameValue -Text ([string]$summary.Name)), $types, (Get-ExclusionMessage -Summary $summary)
        }
        foreach ($summary in $reportOnly) { $evidence += Get-Message -Id 'a7.reportOnly' -Value (ConvertTo-NameValue -Text ([string]$summary.Name)) }
        foreach ($summary in $enabled) {
            foreach ($line in @(Get-PolicyGapLine -Summary $summary -GroupMember $members -Snapshot $Snapshot)) { $evidence += $line }
        }

        if ($covered.Count -ge 2) {
            if ($loose.Count -gt 0) {
                $status = 'Warning'
                $detail = Get-Message -Id 'a7.warning.detail'
            }
            else {
                $status = 'Pass'
                $detail = Get-Message -Id 'a7.pass.detail'
                $confirm = Get-Message -Id 'a7.pass.confirm'
            }
        }
        elseif ($defaults.State -eq 'NotRead') {
            $status = 'NotAvailable'
            $detail = Get-Message -Id 'a7.notComplete'
        }
        elseif (@($blocking | Where-Object { -not (Test-PolicyStateKnown $_) }).Count -gt 0) {
            $status = 'NotAvailable'
            $detail = Get-Message -Id 'a.policyStateNotKnown'
        }
        else {
            $status = 'Fail'
            $detail = Get-Message -Id 'a7.fail.detail'
        }
    }

    $evidence += $logLine
    if ($status -eq 'Pass' -and $successfulLegacy -gt 0) {
        $status = 'Warning'
        $detail = @($detail, (Get-Message -Id 'a7.stillSuccessful'))
    }
    return ConvertTo-CheckResult -Definition $Definition -Status $status -Evidence $evidence -Detail $detail -ToConfirm $confirm -Licence $licence
}
function Test-CheckA8 {
    param($Snapshot, $Definition)

    $licence = Get-Message -Id 'a8.licence'
    $section = Get-SnapshotSection -Snapshot $Snapshot -Name 'signIns'
    if (-not (Test-SectionOk $section)) {
        return Get-NotAvailableResult -Definition $Definition -Section $section -WhatId 'notAvailable.signIns' -Licence $licence
    }

    $items = @(Get-ItemList $section.data.items)
    $noOutcome = @($items | Where-Object { [string]::IsNullOrWhiteSpace([string]$_.errorCode) })
    $failed = @($items | Where-Object { [string]$_.errorCode -ne '0' -and -not [string]::IsNullOrWhiteSpace([string]$_.errorCode) })
    $countries = @($items | ForEach-Object { [string]$_.country } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Group-Object | Sort-Object -Property Count -Descending)
    $legacy = @(Get-LegacySignIn $section.data)

    $evidence = @()
    $evidence += Get-Message -Id 'a8.period' -Value (ConvertTo-LtrValue -Text ([string](ConvertTo-IsoText $section.data.from))), (ConvertTo-LtrValue -Text ([string](ConvertTo-IsoText $section.data.to)))
    $evidence += Get-Message -Id 'a8.read' -Value $items.Count, $failed.Count
    if ($noOutcome.Count -gt 0) { $evidence += Get-Message -Id 'a.signIn.noOutcome' -Value $noOutcome.Count }
    if ($section.data.truncated -eq $true) {
        $evidence += Get-Message -Id 'a8.truncated'
    }
    if ($countries.Count -gt 0) {
        $seen = @($countries | Select-Object -First 15 | ForEach-Object { Get-Message -Id 'a8.country' -Value ([string]$_.Name), ([int]$_.Count) })
        $evidence += Get-Message -Id 'a8.countries' -Value (ConvertTo-ListValue -Item $seen -Join comma)
    }
    $evidence += Get-Message -Id 'a8.legacy' -Value $legacy.Count

    return ConvertTo-CheckResult -Definition $Definition -Status 'Manual' -Evidence $evidence -Detail (Get-Message -Id 'a8.detail') -ToConfirm (Get-Message -Id 'a8.confirm') -Licence $licence
}