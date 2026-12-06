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

function Get-PrincipalText {
    # One line that describes who holds a role assignment.
    param($Row)

    $name = [string]$Row.principalDisplayName
    if ([string]::IsNullOrWhiteSpace($name)) {
        $name = [string]$Row.principalId
    }
    $text = $name
    if (-not [string]::IsNullOrWhiteSpace([string]$Row.principalUpn)) {
        $text = "$name ($($Row.principalUpn))"
    }
    $flags = @()
    if ($Row.assignmentType -eq 'Eligible') { $flags += 'eligible' } else { $flags += 'active' }
    switch ([string]$Row.principalType) {
        'user' { }
        'servicePrincipal' { $flags += 'application' }
        'group' { $flags += 'group with no members' }
        default { $flags += 'not identified in this tenant' }
    }
    if ($Row.userType -eq 'Guest') { $flags += 'guest' }
    if ($Row.accountEnabled -eq $false) { $flags += 'sign-in blocked' }
    if ($Row.onPremisesSyncEnabled -eq $true) { $flags += 'synced from on-premises' }
    if (-not [string]::IsNullOrWhiteSpace([string]$Row.viaGroup)) { $flags += "through group $($Row.viaGroup)" }
    return "$text [$($flags -join ', ')]"
}

function Get-RoleNameText {
    # The name of the role in a role assignment. Microsoft Graph does not name every
    # role. An older snapshot then holds the ID of the role in place of the name.
    param($Row)

    $name = [string]$Row.roleName
    if ([string]::IsNullOrWhiteSpace($name) -or (Test-IsIdText $name)) {
        $id = [string]$Row.roleDefinitionId
        if ([string]::IsNullOrWhiteSpace($id)) { $id = $name }
        return "A role that Microsoft Graph gives no name for (ID $(Get-ShortId $id))"
    }
    return $name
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
    # reason was kept.
    param($RoleData)
    if ($RoleData.eligibleRead -eq $true) {
        return ''
    }
    $code = [string](Get-EligibleProblem $RoleData).Code
    if ($code -eq 'Licence' -or $code -eq 'NotRecorded') {
        return 'Eligible (just in time) role assignments need Microsoft Entra ID P2. They were not read, so the list shows active assignments only.'
    }
    return ''
}

function Get-EligibleEvidenceLine {
    # The line of evidence for eligible assignments that were not read.
    param($RoleData)

    $problem = Get-EligibleProblem $RoleData
    if ([string]$problem.Code -eq 'Licence' -or [string]$problem.Code -eq 'NotRecorded') {
        return 'Eligible assignments were not read.'
    }
    return "Eligible (just in time) role assignments were not read, so the list shows active assignments only. $($problem.Full)"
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
    $otherControls = @($controls | Where-Object { $_ -ne 'mfa' })
    $operator = [string]$Policy.grantControls.operator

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
    $unknownConditions = @()
    if ($null -ne $Policy.conditions) {
        foreach ($property in @($Policy.conditions.PSObject.Properties)) {
            $conditionName = [string]$property.Name
            if ($conditionName.StartsWith('@') -or $script:KnownPolicyConditions -contains $conditionName) { continue }
            $value = $property.Value
            if ($null -eq $value) { continue }
            # An empty list and an empty text both leave nothing here.
            if (@(Get-ItemList $value | Where-Object { -not ($_ -is [string]) -or $_.Trim() -ne '' }).Count -eq 0) { continue }
            $unknownConditions += $conditionName
        }
    }
    if ($unknownConditions.Count -gt 0) { $scoped = $true }

    # The list of excluded users can hold the entry for guests in place of an ID.
    $excludedUserIds = @(Get-ItemList $users.excludeUsers | ForEach-Object { ([string]$_).Trim() } | Where-Object { $_ -ne '' -and $_ -ne 'GuestsOrExternalUsers' })
    $guestEntry = (@(Get-ItemList $users.excludeUsers) -contains 'GuestsOrExternalUsers')

    return [pscustomobject]@{
        Name            = [string]$Policy.displayName
        State           = [string]$Policy.state
        AllUsers        = (@(Get-ItemList $users.includeUsers) -contains 'All')
        AllApps         = (@(Get-ItemList $apps.includeApplications) -contains 'All')
        RequiresMfa     = $requiresMfa
        MfaOrOther      = ($requiresMfa -and $operator -eq 'OR' -and $otherControls.Count -gt 0)
        Blocks          = ($controls -contains 'block')
        ClientAppTypes  = @(Get-ItemList $Policy.conditions.clientAppTypes)
        Scoped          = $scoped
        UnknownConditions = $unknownConditions
        WeakStrength    = $weakStrength
        StrengthName    = [string]$Policy.grantControls.authenticationStrength.displayName
        ExcludedUsers   = $excludedUserIds.Count
        ExcludedGroups  = @(Get-ItemList $users.excludeGroups).Count
        ExcludedRoles   = @(Get-ItemList $users.excludeRoles).Count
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
        if ($null -eq $entry -or $entry.read -eq $false) {
            $unread++
            continue
        }
        foreach ($id in @(Get-ItemList $entry.memberIds)) {
            $key = ([string]$id).Trim().ToLowerInvariant()
            if ($key -ne '') { $ids[$key] = $true }
        }
    }
    return [pscustomobject]@{ Count = $ids.Count; UnreadGroups = $unread }
}

function Get-PolicyGapLine {
    # The lines of evidence that say why an enabled policy for all users has a
    # gap in who or what it covers. Nothing is returned for a policy without one.
    param($Summary, $GroupMember)

    $name = [string]$Summary.Name
    $exclusion = Get-PolicyExclusion -Policy $Summary.Policy -GroupMember $GroupMember
    if ($exclusion.Count -gt $script:PolicyExclusionMaximum) {
        "Accounts left out of '$name', by name or through a group: $($exclusion.Count). The tool accepts up to $($script:PolicyExclusionMaximum), which is the number of emergency accounts that CIS recommends."
    }
    if ($exclusion.UnreadGroups -eq 1) {
        "The members of 1 excluded group were not read, so the tool cannot say how many accounts '$name' leaves out."
    }
    elseif ($exclusion.UnreadGroups -gt 1) {
        "The members of $($exclusion.UnreadGroups) excluded groups were not read, so the tool cannot say how many accounts '$name' leaves out."
    }
    if (@(Get-ItemList $Summary.UnknownConditions).Count -gt 0) {
        "'$name' carries a condition that the tool does not know ($(@(Get-ItemList $Summary.UnknownConditions) -join ', ')), so it may apply in fewer cases than it seems."
    }
    if ($Summary.WeakStrength -eq $true) {
        $strength = ([string]$Summary.StrengthName).Trim()
        if ($strength -eq '') { $strength = 'with no name' }
        "'$name' uses the authentication strength '$strength', which the tool cannot count as multi-factor. It allows a single step that is not multi-factor by itself, or the methods it allows were not read."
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

function Get-ExclusionText {
    param($Summary)

    $parts = @()
    if ($Summary.ExcludedUsers -gt 0) { $parts += (Get-CountText -Count ([int]$Summary.ExcludedUsers) -One 'user' -Many 'users') }
    if ($Summary.ExcludedGroups -gt 0) { $parts += (Get-CountText -Count ([int]$Summary.ExcludedGroups) -One 'group' -Many 'groups') }
    if ($Summary.ExcludedRoles -gt 0) { $parts += (Get-CountText -Count ([int]$Summary.ExcludedRoles) -One 'admin role' -Many 'admin roles') }
    if ($Summary.ExcludedApps -gt 0) { $parts += (Get-CountText -Count ([int]$Summary.ExcludedApps) -One 'application' -Many 'applications') }
    if ($Summary.ExcludesGuests) { $parts += 'guests or external users' }
    if ($parts.Count -eq 0) {
        return 'no exclusions'
    }
    return 'excludes ' + ($parts -join ', ')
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
        return Get-NotAvailableResult -Definition $Definition -Section $section -What 'Admin role assignments'
    }

    $rows = @(Get-ItemList $section.data.assignments | Where-Object { Test-IsGlobalAdminRow $_ })
    $userRows = @(Get-DistinctPrincipalRow ($rows | Where-Object { $_.principalType -eq 'user' }))
    $otherRows = @(Get-DistinctPrincipalRow ($rows | Where-Object { $_.principalType -ne 'user' }))
    $guests = @($userRows | Where-Object { $_.userType -eq 'Guest' })
    $count = $userRows.Count
    # An account that is blocked from signing in cannot be used to get back in,
    # so it does not count towards the lower limit. It still holds the role, and
    # can be unblocked, so it counts towards the upper one.
    $blocked = @($userRows | Where-Object { $_.accountEnabled -eq $false })
    $usable = $count - $blocked.Count

    $evidence = New-Object 'System.Collections.Generic.List[string]'
    if ($blocked.Count -gt 0) {
        $evidence.Add("Users holding Global Administrator: $count. Of these, able to sign in: $usable. Sign-in blocked: $($blocked.Count).")
    }
    else {
        $evidence.Add("Users holding Global Administrator: $count.")
    }
    foreach ($row in $userRows) { $evidence.Add((Get-PrincipalText $row)) }
    if ($otherRows.Count -gt 0) {
        $evidence.Add("Other principals holding Global Administrator: $($otherRows.Count).")
        foreach ($row in $otherRows) { $evidence.Add((Get-PrincipalText $row)) }
    }
    if ($section.data.eligibleRead -ne $true) {
        $evidence.Add((Get-EligibleEvidenceLine $section.data))
    }
    if (Test-ReaderHoldsGlobalAdmin -Snapshot $Snapshot) {
        $evidence.Add("The account that made this read, $(([string]$Snapshot.signedInAs).Trim()), is one of these Global Administrators. The read needs only read access. The Global Reader role is enough.")
    }

    $range = "$($script:GlobalAdminMinimum) to $($script:GlobalAdminMaximum)"
    $confirm = ''
    if ($count -lt $script:GlobalAdminMinimum) {
        $status = 'Fail'
        $detail = "Fewer than $($script:GlobalAdminMinimum) users hold Global Administrator. Losing one account could lock the business out. The tool uses the range $range, as in the related CIS recommendation."
    }
    elseif ($usable -lt $script:GlobalAdminMinimum) {
        $status = 'Fail'
        $detail = "Fewer than $($script:GlobalAdminMinimum) of the users who hold Global Administrator can sign in. Losing one account could lock the business out. An account that is blocked from signing in does not count. The tool uses the range $range, as in the related CIS recommendation."
    }
    elseif ($count -gt $script:GlobalAdminMaximum) {
        $status = 'Fail'
        $detail = "More than $($script:GlobalAdminMaximum) users hold Global Administrator. Each extra one is another way in. The tool uses the range $range, as in the related CIS recommendation."
    }
    elseif ($otherRows.Count -gt 0 -or $guests.Count -gt 0) {
        $status = 'Warning'
        $detail = "The number of users is within the range $range. A guest, an application or a principal the tool could not identify also holds the role. Review each one."
    }
    elseif ($blocked.Count -gt 0) {
        $status = 'Warning'
        $detail = "The number of users is within the range $range, but an account that is blocked from signing in still holds the role. Remove the role from an account that is no longer used."
    }
    else {
        $status = 'Pass'
        $detail = "The number of users is within the range $range."
        $confirm = 'The tool cannot tell whether each person should hold the role. Review the list with the business.'
    }

    return ConvertTo-CheckResult -Definition $Definition -Status $status -Evidence $evidence.ToArray() -Detail $detail -ToConfirm $confirm -Licence (Get-EligibleLicenceNote $section.data)
}

function Test-CheckA2 {
    param($Snapshot, $Definition)

    $section = Get-SnapshotSection -Snapshot $Snapshot -Name 'roleAssignments'
    if (-not (Test-SectionOk $section)) {
        return Get-NotAvailableResult -Definition $Definition -Section $section -What 'Admin role assignments'
    }

    # A role held by one of Microsoft's own services is set up by Microsoft. It is not
    # a person or an application that the business chose, so it is listed apart and
    # is not counted as an admin role in use.
    $index = Get-ServicePrincipalIndex -Snapshot $Snapshot
    $allRows = @(Get-ItemList $section.data.assignments | Where-Object { -not (Test-IsGlobalAdminRow $_) })
    $serviceRows = @($allRows | Where-Object { Test-IsMicrosoftServiceRow -Row $_ -Index $index })
    $rows = @($allRows | Where-Object { -not (Test-IsMicrosoftServiceRow -Row $_ -Index $index) })

    $evidence = New-Object 'System.Collections.Generic.List[string]'
    $roleGroups = @($rows | Group-Object -Property { Get-RoleNameText $_ } | Sort-Object -Property Name)
    $evidence.Add("Other admin roles held by people, groups or applications of this tenant: $($roleGroups.Count). Assignments: $($rows.Count).")
    foreach ($group in $roleGroups) {
        $holders = @(Get-DistinctPrincipalRow $group.Group | ForEach-Object { Get-PrincipalText $_ })
        $evidence.Add("$($group.Name): $($holders -join '; ')")
    }
    if ($serviceRows.Count -gt 0) {
        $evidence.Add("Roles held by Microsoft's own services: $($serviceRows.Count). Microsoft sets these up so that its services work. They are not counted above.")
        foreach ($group in @($serviceRows | Group-Object -Property { Get-RoleNameText $_ } | Sort-Object -Property Name)) {
            $holders = @(Get-DistinctPrincipalRow $group.Group | ForEach-Object { $name = [string]$_.principalDisplayName; if ($name.Trim() -eq '') { $name = 'a Microsoft service with no name' }; $name })
            $evidence.Add("$($group.Name): $($holders -join '; ') [Microsoft service]")
        }
    }
    if ($section.data.eligibleRead -ne $true) {
        $evidence.Add((Get-EligibleEvidenceLine $section.data))
    }

    $flagged = @($rows | Where-Object { $_.userType -eq 'Guest' -or $_.principalType -eq 'unknown' })
    if ($flagged.Count -gt 0) {
        $status = 'Warning'
        $detail = 'A guest, or a principal the tool could not identify, holds an admin role. Review these first.'
        $confirm = 'The tool cannot tell whether a role is still needed. A person must confirm each one.'
    }
    elseif ($rows.Count -eq 0) {
        $status = 'Manual'
        $detail = 'The tool found no admin role other than Global Administrator held by a person, a group or an application of this tenant.'
        $confirm = 'Confirm that this is what the business expects.'
    }
    else {
        $status = 'Manual'
        $detail = 'The tool lists the roles.'
        $confirm = 'The tool cannot tell whether a role is still needed. Confirm each holder with the business, and remove roles that are no longer needed.'
    }

    return ConvertTo-CheckResult -Definition $Definition -Status $status -Evidence $evidence.ToArray() -Detail $detail -ToConfirm $confirm -Licence (Get-EligibleLicenceNote $section.data)
}
function Test-CheckA3 {
    param($Snapshot, $Definition)

    $partnerSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'partnerAccess'
    $roleSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'roleAssignments'
    if (-not (Test-SectionOk $partnerSection) -and -not (Test-SectionOk $roleSection)) {
        return Get-NotAvailableResult -Definition $Definition -Section $partnerSection -What 'Partner settings and role assignments'
    }

    $evidence = New-Object 'System.Collections.Generic.List[string]'
    $found = 0

    if (Test-SectionOk $partnerSection) {
        $providers = @(Get-ItemList $partnerSection.data.serviceProviders)
        $evidence.Add("Cross-tenant partners marked as a service provider: $($providers.Count).")
        foreach ($provider in $providers) { $evidence.Add("Service provider tenant: $($provider.tenantId)") }
        $found += $providers.Count
    }
    else {
        $evidence.Add("Cross-tenant partner settings were not read. $(Get-SectionReasonText $partnerSection)")
    }

    if (Test-SectionOk $roleSection) {
        $unknown = @(Get-ItemList $roleSection.data.assignments | Where-Object { $_.principalType -eq 'unknown' })
        $evidence.Add("Role assignments held by a principal that is not in this tenant: $($unknown.Count).")
        foreach ($row in $unknown) { $evidence.Add("$(Get-RoleNameText $row): held by a principal with the ID $($row.principalId).") }
        $found += $unknown.Count
    }
    else {
        $evidence.Add("Role assignments were not read. $(Get-SectionReasonText $roleSection)")
    }

    $instruction = 'The tool cannot read every kind of partner access. In the Microsoft 365 admin centre, open Settings, then Partner relationships. List each partner and the roles it holds, and agree any change with the provider.'
    if ($found -gt 0) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'Warning' -Evidence $evidence.ToArray() -Detail 'Signs of provider access were found. Confirm that each one is justified.' -ToConfirm $instruction
    }
    return ConvertTo-CheckResult -Definition $Definition -Status 'Manual' -Evidence $evidence.ToArray() -Detail 'No sign of provider access was found in the data the tool can read. This does not show that there is none.' -ToConfirm $instruction
}

function Test-CheckA4 {
    param($Snapshot, $Definition)

    $roleSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'roleAssignments'
    if (-not (Test-SectionOk $roleSection)) {
        return Get-NotAvailableResult -Definition $Definition -Section $roleSection -What 'Admin role assignments'
    }

    $closing = 'The tool cannot prove that an emergency account exists, is stored safely or has been handed to the business. Confirm this by hand. CIS recommends two such accounts.'
    $rows = @(Get-ItemList $roleSection.data.assignments | Where-Object { (Test-IsGlobalAdminRow $_) -and $_.principalType -eq 'user' -and $_.assignmentType -ne 'Eligible' })
    $cloudOnly = @(Get-DistinctPrincipalRow ($rows | Where-Object { $_.onPremisesSyncEnabled -ne $true -and $_.userType -ne 'Guest' -and $_.accountEnabled -ne $false }))

    $evidence = New-Object 'System.Collections.Generic.List[string]'
    $evidence.Add("Cloud-only users with an active Global Administrator assignment: $($cloudOnly.Count).")
    # The accounts that were counted, as plain facts. Nothing is judged from a name.
    foreach ($row in $cloudOnly) { $evidence.Add((Get-PrincipalText $row)) }
    if ($cloudOnly.Count -gt 0) {
        $onInitialDomain = @($cloudOnly | Where-Object { [string]$_.principalUpn -match '(?i)@[^@\s]+\.onmicrosoft\.com$' })
        $evidence.Add("Of these, signing in on the tenant's onmicrosoft.com domain: $($onInitialDomain.Count).")
    }

    $caSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'conditionalAccess'
    if (-not (Test-SectionOk $caSection)) {
        $evidence.Add("Conditional Access policies were not read. $(Get-SectionReasonText $caSection)")
        return ConvertTo-CheckResult -Definition $Definition -Status 'Manual' -Evidence $evidence.ToArray() -Detail 'The tool could not look for an account that is excluded from Conditional Access.' -ToConfirm $closing
    }

    $mfaPolicies = @(
        foreach ($policy in @(Get-ItemList $caSection.data.policies)) {
            $summary = Get-CaPolicySummary $policy
            if ($summary.State -eq 'enabled' -and $summary.AllUsers -and $summary.RequiresMfa) { $summary }
        }
    )
    if ($mfaPolicies.Count -eq 0) {
        $evidence.Add('No enabled Conditional Access policy requires multi-factor sign-in for all users, so there is no exclusion to look for.')
        return ConvertTo-CheckResult -Definition $Definition -Status 'Manual' -Evidence $evidence.ToArray() -Detail 'The tool infers an emergency account from Conditional Access exclusions. That is not possible in this tenant.' -ToConfirm $closing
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
        $evidence.Add("Possible emergency accounts: $($candidates.Count).")
        foreach ($row in $candidates) { $evidence.Add("Possible emergency account: $(Get-PrincipalText $row)") }
        return ConvertTo-CheckResult -Definition $Definition -Status 'Manual' -Evidence $evidence.ToArray() -Detail 'These accounts look like emergency accounts, because they are cloud-only Global Administrators excluded from the policies that require multi-factor sign-in. This is an inference, not proof. An excluded account needs strong sign-in protection of its own.' -ToConfirm $closing
    }

    $evidence.Add('No cloud-only Global Administrator is excluded from every policy that requires multi-factor sign-in.')
    return ConvertTo-CheckResult -Definition $Definition -Status 'Warning' -Evidence $evidence.ToArray() -Detail 'The tool found no account that looks like an emergency account. One may exist in another form, for example protected by a passkey and not excluded from any policy.' -ToConfirm $closing
}

function Test-CheckA5 {
    param($Snapshot, $Definition)

    $licence = 'Conditional Access needs Microsoft Entra ID P1. Without it, security defaults are the option that is available.'
    $defaultsSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'securityDefaults'
    $caSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'conditionalAccess'
    if (-not (Test-SectionOk $defaultsSection) -and -not (Test-SectionOk $caSection)) {
        return Get-NotAvailableResult -Definition $Definition -Section $caSection -What 'Security defaults and Conditional Access policies' -Licence $licence
    }

    $note = 'The tool does not read the older per-user multi-factor settings. Look at those by hand.'
    $evidence = New-Object 'System.Collections.Generic.List[string]'

    if (Test-SectionOk $defaultsSection) {
        if ($defaultsSection.data.isEnabled -eq $true) {
            $evidence.Add('Security defaults are on.')
            return ConvertTo-CheckResult -Definition $Definition -Status 'Pass' -Evidence $evidence.ToArray() -Licence $licence -Detail 'Security defaults make every user register for multi-factor sign-in. Administrators are asked at every sign-in. Other users are asked when Microsoft judges that it is needed.' -ToConfirm $note
        }
        $evidence.Add('Security defaults are off.')
    }
    else {
        $evidence.Add("Security defaults were not read. $(Get-SectionReasonText $defaultsSection)")
    }

    if (-not (Test-SectionOk $caSection)) {
        return Get-NotAvailableResult -Definition $Definition -Section $caSection -What 'Conditional Access policies' -Licence $licence
    }

    $summaries = @(Get-ItemList $caSection.data.policies | ForEach-Object { Get-CaPolicySummary $_ })
    $mfa = @($summaries | Where-Object { $_.RequiresMfa })
    $full = @($mfa | Where-Object { $_.AllUsers -and $_.AllApps -and (Test-CoversModernClient $_) })
    $enabledFull = @($full | Where-Object { $_.State -eq 'enabled' })
    $members = $caSection.data.excludedGroupMembers
    $strict = @($enabledFull | Where-Object { -not $_.Scoped -and -not $_.MfaOrOther -and $_.ExcludedRoles -eq 0 -and $_.ExcludedApps -eq 0 -and -not $_.ExcludesGuests -and @(Get-PolicyGapLine -Summary $_ -GroupMember $members).Count -eq 0 })
    $reportOnly = @($full | Where-Object { $_.State -eq 'enabledForReportingButNotEnforced' })
    $partial = @($mfa | Where-Object { $_.State -eq 'enabled' -and -not ($_.AllUsers -and $_.AllApps) })

    $evidence.Add("Conditional Access policies read: $($summaries.Count).")
    foreach ($summary in $enabledFull) { $evidence.Add("Enabled policy for all users and all apps: '$($summary.Name)', $(Get-ExclusionText $summary).") }
    foreach ($summary in $reportOnly) { $evidence.Add("Report-only policy, not enforced: '$($summary.Name)'.") }
    if ($partial.Count -gt 0) { $evidence.Add("Enabled policies that require multi-factor sign-in for some users or apps only: $($partial.Count).") }
    foreach ($summary in $enabledFull) {
        foreach ($line in @(Get-PolicyGapLine -Summary $summary -GroupMember $members)) { $evidence.Add($line) }
    }

    if ($strict.Count -gt 0) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'Pass' -Evidence $evidence.ToArray() -Licence $licence -Detail 'An enabled policy requires multi-factor sign-in for all users and all apps.' -ToConfirm "Any account left out is a gap. Review each exclusion, and confirm that it is recorded and protected in another way. $note"
    }
    if ($enabledFull.Count -gt 0) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'Warning' -Evidence $evidence.ToArray() -Licence $licence -Detail "A policy requires multi-factor sign-in for all users and all apps, but it has gaps. It may exclude admin roles, applications, guests or more than $($script:PolicyExclusionMaximum) accounts, apply only in some places or on some devices, carry a condition the tool does not know, or accept another control or a single step in place of multi-factor sign-in. Review the policy." -ToConfirm $note
    }
    return ConvertTo-CheckResult -Definition $Definition -Status 'Fail' -Evidence $evidence.ToArray() -Licence $licence -Detail "Security defaults are off, and no enabled Conditional Access policy requires multi-factor sign-in for all users and all apps. A report-only policy does not require anything." -ToConfirm $note
}

function Test-CheckA6 {
    param($Snapshot, $Definition)

    $licence = 'The registration report needs Microsoft Entra ID P1. The policy itself can be read without it.'
    $section = Get-SnapshotSection -Snapshot $Snapshot -Name 'authenticationMethodsPolicy'
    if (-not (Test-SectionOk $section)) {
        return Get-NotAvailableResult -Definition $Definition -Section $section -What 'The authentication methods policy' -Licence $licence
    }
    $methods = @(Get-ItemList $section.data.methods)
    if ($methods.Count -eq 0) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'NotAvailable' -Licence $licence -Detail 'The authentication methods policy was read, but it listed no methods. The check was not evaluated.'
    }

    $state = @{}
    foreach ($method in $methods) { $state[[string]$method.id] = [string]$method.state }
    $smsOn = ($state['Sms'] -eq 'enabled')
    $voiceOn = ($state['Voice'] -eq 'enabled')
    $authenticatorOn = ($state['MicrosoftAuthenticator'] -eq 'enabled')
    $passkeyOn = ($state['Fido2'] -eq 'enabled')
    $migration = [string]$section.data.policyMigrationState

    $evidence = New-Object 'System.Collections.Generic.List[string]'
    $plainNames = [ordered]@{
        Sms                    = 'Text-message codes (SMS)'
        Voice                  = 'Voice calls'
        MicrosoftAuthenticator = 'Microsoft Authenticator app'
        Fido2                  = 'Passkeys (FIDO2 security keys)'
    }
    foreach ($name in $plainNames.Keys) {
        $value = $state[$name]
        if ([string]::IsNullOrWhiteSpace($value)) { $value = 'not listed' }
        $evidence.Add("$($plainNames[$name]): $value.")
    }
    # Microsoft is moving the method settings from two older places into this policy.
    switch ($migration) {
        'preMigration' { $evidence.Add('Move from the older method settings: not started. The older multi-factor and password reset settings still apply as well, so a method that is off in this policy may still be allowed there.') }
        'migrationInProgress' { $evidence.Add('Move from the older method settings: in progress. The older multi-factor and password reset settings still apply as well, so a method that is off in this policy may still be allowed there.') }
        'migrationComplete' { $evidence.Add('Move from the older method settings: complete. Only this policy decides which methods are allowed.') }
        '' { }
        default { $evidence.Add('Move from the older method settings: the tool does not know the state that was read, so treat the move as not complete.') }
    }

    $registration = Get-SnapshotSection -Snapshot $Snapshot -Name 'userRegistrationDetails'
    if (Test-SectionOk $registration) {
        # A newer snapshot holds two counts. An older one holds a line for each user.
        $details = @(Get-ItemList $registration.data)
        if ($details.Count -eq 1 -and $null -ne $details[0].userCount) {
            $evidence.Add("Users with a mobile phone registered as a sign-in method: $([int]$details[0].mobilePhoneCount) of $([int]$details[0].userCount).")
        }
        else {
            $withPhone = @($details | Where-Object { @(Get-ItemList $_.methodsRegistered) -contains 'mobilePhone' })
            $evidence.Add("Users with a mobile phone registered as a sign-in method: $($withPhone.Count) of $($details.Count).")
        }
    }
    else {
        $evidence.Add("The registration report was not read. $(Get-SectionReasonText $registration)")
    }

    $migrationOpen = (-not [string]::IsNullOrWhiteSpace($migration) -and $migration -ne 'migrationComplete')
    if ($smsOn) {
        $status = 'Fail'
        $detail = 'Text-message codes are enabled in the authentication methods policy. Move people to an authenticator app or passkey in groups, so that nobody is locked out, then switch text messages off.'
    }
    elseif (-not $authenticatorOn -and -not $passkeyOn) {
        $status = 'Fail'
        $detail = 'Neither the authenticator app nor passkeys are enabled in the authentication methods policy.'
    }
    elseif ($voiceOn -or $migrationOpen) {
        $status = 'Warning'
        $detail = 'Text-message codes are off and a stronger method is on. Voice calls are still enabled, or the move from the older method settings is not complete, so a weaker method may still be allowed elsewhere. Review both.'
    }
    else {
        $status = 'Pass'
        $detail = 'Text-message codes are off, and an authenticator app or passkey is on. Authenticator codes and prompts can still be shared or approved by mistake. Passkeys resist fake sign-in pages.'
    }

    return ConvertTo-CheckResult -Definition $Definition -Status $status -Evidence $evidence.ToArray() -Detail $detail -Licence $licence
}

function Test-CheckA7 {
    param($Snapshot, $Definition)

    $licence = 'Conditional Access and sign-in logs need Microsoft Entra ID P1. Without it, security defaults block older sign-in methods.'
    $defaultsSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'securityDefaults'
    $caSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'conditionalAccess'
    if (-not (Test-SectionOk $defaultsSection) -and -not (Test-SectionOk $caSection)) {
        return Get-NotAvailableResult -Definition $Definition -Section $caSection -What 'Security defaults and Conditional Access policies' -Licence $licence
    }

    $evidence = New-Object 'System.Collections.Generic.List[string]'
    # What the sign-in logs add. It goes last, after the setting that the status rests on.
    $successfulLegacy = 0
    $logLine = ''
    $signInSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'signIns'
    if (Test-SectionOk $signInSection) {
        $legacy = @(Get-LegacySignIn $signInSection.data)
        $successfulLegacy = @($legacy | Where-Object { [string]$_.errorCode -eq '0' }).Count
        $logLine = "Interactive sign-ins with an older method in the logs read: $($legacy.Count), of which successful: $successfulLegacy. Sign-ins that are not interactive are not read."
        if ($signInSection.data.truncated -eq $true) {
            $logLine = "$logLine The read stopped at the item limit, so the period is not complete, and an older sign-in may be missing."
        }
    }
    else {
        $logLine = "Sign-in logs were not read, so the tool could not look for sign-ins with an older method. $(Get-SectionReasonText $signInSection)"
    }

    $status = $null
    $detail = ''
    $confirm = ''
    if ((Test-SectionOk $defaultsSection) -and $defaultsSection.data.isEnabled -eq $true) {
        $evidence.Add('Security defaults are on.')
        $status = 'Pass'
        $detail = 'Security defaults block older sign-in methods.'
    }
    elseif (-not (Test-SectionOk $caSection)) {
        return Get-NotAvailableResult -Definition $Definition -Section $caSection -What 'Conditional Access policies' -Licence $licence
    }
    else {
        if (Test-SectionOk $defaultsSection) { $evidence.Add('Security defaults are off.') }
        $summaries = @(Get-ItemList $caSection.data.policies | ForEach-Object { Get-CaPolicySummary $_ })
        $blocking = @($summaries | Where-Object {
                $_.Blocks -and $_.AllUsers -and $_.AllApps -and (($_.ClientAppTypes -contains 'exchangeActiveSync') -or ($_.ClientAppTypes -contains 'other'))
            })
        $enabled = @($blocking | Where-Object { $_.State -eq 'enabled' })
        $reportOnly = @($blocking | Where-Object { $_.State -eq 'enabledForReportingButNotEnforced' })
        $covered = @($enabled | ForEach-Object { $_.ClientAppTypes } | Where-Object { $_ -eq 'exchangeActiveSync' -or $_ -eq 'other' } | Select-Object -Unique)
        $members = $caSection.data.excludedGroupMembers
        $loose = @($enabled | Where-Object { $_.Scoped -or $_.ExcludedRoles -gt 0 -or $_.ExcludedApps -gt 0 -or $_.ExcludesGuests -or @(Get-PolicyGapLine -Summary $_ -GroupMember $members).Count -gt 0 })

        foreach ($summary in $enabled) { $evidence.Add("Enabled blocking policy: '$($summary.Name)', client types $($summary.ClientAppTypes -join ', '), $(Get-ExclusionText $summary).") }
        foreach ($summary in $reportOnly) { $evidence.Add("Report-only blocking policy, not enforced: '$($summary.Name)'.") }
        foreach ($summary in $enabled) {
            foreach ($line in @(Get-PolicyGapLine -Summary $summary -GroupMember $members)) { $evidence.Add($line) }
        }

        if ($covered.Count -ge 2) {
            if ($loose.Count -gt 0) {
                $status = 'Warning'
                $detail = 'A policy blocks older sign-in methods for all users, but it has exclusions or conditions that leave a gap. Review the policy.'
            }
            else {
                $status = 'Pass'
                $detail = 'An enabled Conditional Access policy blocks older sign-in methods for all users and all apps.'
                $confirm = 'Review any excluded account, such as one used by an office scanner.'
            }
        }
        else {
            $status = 'Fail'
            $detail = 'Security defaults are off, and no enabled Conditional Access policy blocks both Exchange ActiveSync and other older clients for all users. Before blocking, look for anything that still uses them, such as an office scanner.'
        }
    }

    $evidence.Add($logLine)
    if ($status -eq 'Pass' -and $successfulLegacy -gt 0) {
        $status = 'Warning'
        $detail = "$detail The logs still show successful sign-ins with an older method. Find out which account and device made them."
    }
    return ConvertTo-CheckResult -Definition $Definition -Status $status -Evidence $evidence.ToArray() -Detail $detail -ToConfirm $confirm -Licence $licence
}

function Test-CheckA8 {
    param($Snapshot, $Definition)

    $licence = 'Reading sign-in logs through Microsoft Graph needs Microsoft Entra ID P1 or P2. How far back the logs go depends on the licence.'
    $section = Get-SnapshotSection -Snapshot $Snapshot -Name 'signIns'
    if (-not (Test-SectionOk $section)) {
        return Get-NotAvailableResult -Definition $Definition -Section $section -What 'Sign-in logs' -Licence $licence
    }

    $items = @(Get-ItemList $section.data.items)
    $failed = @($items | Where-Object { [string]$_.errorCode -ne '0' })
    $countries = @($items | ForEach-Object { [string]$_.country } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Group-Object | Sort-Object -Property Count -Descending)
    $legacy = @(Get-LegacySignIn $section.data)

    $evidence = New-Object 'System.Collections.Generic.List[string]'
    $evidence.Add("Period requested: $(ConvertTo-IsoText $section.data.from) to $(ConvertTo-IsoText $section.data.to).")
    $evidence.Add("Interactive sign-ins read: $($items.Count). Failed: $($failed.Count).")
    if ($section.data.truncated -eq $true) {
        $evidence.Add('The read stopped at the item limit, so the period is not complete.')
    }
    if ($countries.Count -gt 0) {
        $countryText = @($countries | Select-Object -First 15 | ForEach-Object { "$($_.Name) ($($_.Count))" }) -join ', '
        $evidence.Add("Countries seen: $countryText.")
    }
    $evidence.Add("Sign-ins with an older method: $($legacy.Count).")

    $detail = 'The tool gives a summary of interactive sign-ins only.'
    $confirm = 'A person must read the logs and look for sign-ins from unexpected places or apps. Finding nothing does not prove that nothing happened.'
    return ConvertTo-CheckResult -Definition $Definition -Status 'Manual' -Evidence $evidence.ToArray() -Detail $detail -ToConfirm $confirm -Licence $licence
}
