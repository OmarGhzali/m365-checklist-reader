# One row per application, built from the snapshot. Checks 9, 10 and 11 all read
# these rows, so that the three checks and the report agree with each other.
# These functions are pure. They read the snapshot and nothing else.

$script:UnusedAppDays = 90
# The sign-in activity report covers every application in the tenant, Microsoft's
# own included. Some of those are used every day. When the newest date in the whole
# report is older than this, the report is out of date and proves nothing.
$script:ActivityReportMaxAgeDays = 30

# Permissions that reach mail, files or the directory across the whole tenant.
# The list is a starting point for review. It is not complete.
# A name that ends in ReadWrite, ReadWrite.All or ReadWrite.Directory, or that
# holds FullControl, is broad without being listed. That covers, for example,
# Directory.ReadWrite.All, Application.ReadWrite.All,
# AppRoleAssignment.ReadWrite.All and RoleManagement.ReadWrite.Directory.
$script:BroadPermissionNames = @(
    # Mail and mailboxes.
    'Mail.Read', 'Mail.Read.Shared', 'Mail.ReadBasic.All', 'Mail.Send', 'Mail.Send.Shared', 'Mail.ReadWrite.Shared',
    'MailboxSettings.ReadWrite', 'MailboxItem.Read.All', 'MailboxItem.ImportExport.All',
    'full_access_as_app', 'full_access_as_user', 'Exchange.Manage', 'Exchange.ManageAsApp',
    'EWS.AccessAsUser.All', 'EAS.AccessAsUser.All', 'IMAP.AccessAsUser.All', 'POP.AccessAsUser.All', 'SMTP.Send',
    # Files and sites.
    'Files.Read.All', 'Sites.Read.All', 'Sites.FullControl.All', 'Sites.Manage.All',
    # Acting as the signed-in user across the directory.
    'Directory.AccessAsUser.All',
    # Applications that the app owns.
    'Application.ReadWrite.OwnedBy'
)
# Families of permissions that manage roles, privileged access or tenant-wide
# policy, whatever the last part of the name is.
$script:BroadPermissionPatterns = @(
    '^RoleManagement\.ReadWrite\.',
    '^Privileged(Access|AssignmentSchedule|EligibilitySchedule)\.ReadWrite\.',
    '^Role(Assignment|Eligibility)Schedule\.ReadWrite\.',
    '^Policy\.ReadWrite\.'
)

# Scopes that are broad by name but reach only the profile of the user who is
# signed in: the user's own details, presence and activity feed. When one user
# approves such a scope for themselves, nothing of anyone else is reached, so it
# is not counted among the broad permissions that single users gave. Mail, files,
# calendar and contacts are not here: they hold other people's data too.
$script:OwnProfilePermissionNames = @(
    'User.ReadWrite', 'Presence.ReadWrite', 'UserActivity.ReadWrite.CreatedByApp', 'UserNotification.ReadWrite.CreatedByApp'
)

function Test-IsBroadUserPermission {
    # Whether a scope that one user approved for themselves counts as broad.
    param([string]$Name)

    if ($script:OwnProfilePermissionNames -contains $Name) {
        return $false
    }
    return (Test-IsBroadPermission $Name)
}

function Test-IsBroadPermission {
    param([string]$Name)

    if ([string]::IsNullOrWhiteSpace($Name)) {
        return $false
    }
    if ($script:BroadPermissionNames -contains $Name) {
        return $true
    }
    foreach ($pattern in $script:BroadPermissionPatterns) {
        if ($Name -match $pattern) {
            return $true
        }
    }
    return ($Name -match 'ReadWrite(\.All|\.Directory)?$' -or $Name -match 'FullControl')
}

function Get-MicrosoftAppData {
    if ($null -eq $script:MicrosoftAppData) {
        $path = Join-Path -Path $script:ModuleRoot -ChildPath 'Data\MicrosoftApps.psd1'
        $script:MicrosoftAppData = Import-PowerShellDataFile -Path $path
    }
    return $script:MicrosoftAppData
}

function Test-IsMicrosoftApp {
    # True when Microsoft Graph says a Microsoft tenant owns the application, or when
    # its application ID is one of Microsoft's well-known ones. The display name is
    # never used: anyone can give an application any name.
    param($App)

    if ($null -eq $App) {
        return $false
    }
    if ($App.isMicrosoftOwned -eq $true) {
        return $true
    }
    $appId = ([string]$App.appId).Trim().ToLowerInvariant()
    if ($appId -eq '') {
        return $false
    }
    return (Get-MicrosoftAppData).Apps.ContainsKey($appId)
}

function Get-DistinctText {
    # The texts in the order given, each one once. Empty ones are left out.
    param([string[]]$Text)

    $seen = @{}
    foreach ($item in @(Get-ItemList $Text)) {
        # Text from the tenant. Anything that looks like a token is removed.
        $value = (ConvertTo-SafeText -Text ([string]$item)).Trim()
        if ($value -eq '' -or $seen.ContainsKey($value)) { continue }
        $seen[$value] = $true
        $value
    }
}

function Get-PermissionName {
    # A permission by name. When the resource no longer lists the permission, the
    # snapshot holds its ID only. That is said in words, with a short form of the ID.
    param([string]$Permission)

    if (Test-IsIdText $Permission) {
        return "a permission the resource no longer names (ID $(Get-ShortId $Permission.Trim()))"
    }
    return ([string]$Permission).Trim()
}

function Get-AppSignInData {
    # Reads the sign-in activity report. Says whether it can support a claim that an
    # application is unused.
    param($Snapshot)

    $data = [pscustomobject]@{
        Read      = $false
        Usable    = $false
        Section   = $null
        Entries   = 0
        Newest    = $null
        Reference = $null
        Cutoff    = $null
        LastSeen  = @{}
    }
    $section = Get-SnapshotSection -Snapshot $Snapshot -Name 'servicePrincipalSignInActivity'
    $data.Section = $section
    $data.Reference = ConvertTo-UtcDate $Snapshot.collectedAt
    if ($null -ne $data.Reference) {
        $data.Cutoff = $data.Reference.AddDays(-1 * $script:UnusedAppDays)
    }
    if (-not (Test-SectionOk $section)) {
        return $data
    }
    $data.Read = $true

    # The report gives one date for each way an application can sign in: for a
    # person or as itself, and as the client or as the resource. The newest counts.
    $fields = @('lastSignInDateTime', 'delegatedClientSignInDateTime', 'delegatedResourceSignInDateTime', 'applicationClientSignInDateTime', 'applicationResourceSignInDateTime')
    foreach ($entry in @(Get-ItemList $section.data)) {
        $data.Entries++
        $latest = $null
        foreach ($field in $fields) {
            $when = ConvertTo-UtcDate $entry.$field
            if ($null -ne $when -and ($null -eq $latest -or $when -gt $latest)) { $latest = $when }
        }
        if ($null -eq $latest) { continue }
        $key = ([string]$entry.appId).ToLowerInvariant()
        if (-not $data.LastSeen.ContainsKey($key) -or $latest -gt $data.LastSeen[$key]) { $data.LastSeen[$key] = $latest }
        if ($null -eq $data.Newest -or $latest -gt $data.Newest) { $data.Newest = $latest }
    }
    if ($null -ne $data.Reference -and $null -ne $data.Newest) {
        $data.Usable = ($data.Newest -ge $data.Reference.AddDays(-1 * $script:ActivityReportMaxAgeDays))
    }
    return $data
}

function Get-ApplicationRow {
    # One row for each application in the snapshot, most in need of a look first.
    param($Snapshot)

    $spSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'servicePrincipals'
    if (-not (Test-SectionOk $spSection)) {
        return
    }
    $appData = Get-MicrosoftAppData
    $toolAppId = ([string]$appData.ToolSignInAppId).ToLowerInvariant()
    $tenantId = ([string]$Snapshot.tenant.id).ToLowerInvariant()

    $registered = @{}
    $appSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'applications'
    $registrationsRead = Test-SectionOk $appSection
    if ($registrationsRead) {
        foreach ($registration in @(Get-ItemList $appSection.data)) { $registered[([string]$registration.appId).ToLowerInvariant()] = $true }
    }
    $signIn = Get-AppSignInData -Snapshot $Snapshot

    $rows = foreach ($app in @(Get-ItemList $spSection.data.items)) {
        $appId = ([string]$app.appId).ToLowerInvariant()
        $isMicrosoft = Test-IsMicrosoftApp $app
        $isTool = ($appId -ne '' -and $appId -eq $toolAppId)
        $owner = ([string]$app.appOwnerOrganizationId).ToLowerInvariant()

        $publisher = 'Not recorded'
        if ($isMicrosoft) { $publisher = 'Microsoft' }
        elseif ($registered.ContainsKey($appId) -or ($owner -ne '' -and $owner -eq $tenantId)) { $publisher = 'This tenant' }
        elseif ($owner -ne '' -or ($registrationsRead -and [string]$app.servicePrincipalType -eq 'Application')) { $publisher = 'Another organisation' }

        # Application permissions, grouped by the resource they are on. Each name once.
        $applicationPermissions = @(
            foreach ($group in @(Get-ItemList $app.applicationPermissions | Group-Object -Property resource | Sort-Object -Property Name)) {
                $resource = ConvertTo-SafeText -Text ([string]$group.Name)
                if ($resource.Trim() -eq '') { $resource = 'A resource with no name' }
                [pscustomobject][ordered]@{
                    Resource    = $resource
                    Permissions = @(Get-DistinctText -Text @($group.Group | ForEach-Object { Get-PermissionName ([string]$_.permission) }))
                    Broad       = @(Get-DistinctText -Text @($group.Group | ForEach-Object { [string]$_.permission } | Where-Object { Test-IsBroadPermission $_ }))
                }
            }
        )

        # Delegated permissions, grouped by resource and by who consented. A grant
        # for all users is made by an administrator. Other grants are one per user.
        $delegatedPermissions = @(
            foreach ($group in @(Get-ItemList $app.delegatedPermissions | Group-Object -Property resource, { $_.consentType -eq 'AllPrincipals' } | Sort-Object -Property Name)) {
                $first = $group.Group[0]
                $resource = ConvertTo-SafeText -Text ([string]$first.resource)
                if ($resource.Trim() -eq '') { $resource = 'A resource with no name' }
                $forAll = ($first.consentType -eq 'AllPrincipals')
                $scopes = @(Get-DistinctText -Text @($group.Group | ForEach-Object { Get-ItemList $_.scopes } | ForEach-Object { [string]$_ }))
                $users = @(Get-DistinctText -Text @($group.Group | ForEach-Object { [string]$_.principalUpn }))
                # Who consented. ConsentBy reads on after the words 'Consented by'.
                $consent = 'An administrator, for all users'
                $consentBy = 'an administrator, for all users'
                $userCount = 0
                if (-not $forAll) {
                    $userCount = $group.Group.Count
                    if ($users.Count -eq 1) { $consentBy = "$($users[0]), for themselves" }
                    elseif ($users.Count -gt 1) { $consentBy = "$($users -join ', '), each for themselves" }
                    elseif ($userCount -eq 1) { $consentBy = '1 user, for themselves' }
                    else { $consentBy = "$userCount users, each for themselves" }
                    $consent = $consentBy
                }
                # Broad holds the broad scopes of a grant for all users. BroadForUser
                # holds those of a grant that single users made for themselves. That
                # reaches less, so check 11 lists the two apart.
                $broad = @()
                $broadForUser = @()
                if ($forAll) { $broad = @($scopes | Where-Object { Test-IsBroadPermission $_ }) }
                else { $broadForUser = @($scopes | Where-Object { Test-IsBroadUserPermission $_ }) }
                [pscustomobject][ordered]@{
                    Resource    = $resource
                    ForAllUsers = $forAll
                    Consent     = $consent
                    ConsentBy   = $consentBy
                    UserCount   = $userCount
                    Scopes      = $scopes
                    Broad       = $broad
                    BroadForUser = $broadForUser
                }
            }
        )

        $broadApplication = @($applicationPermissions | ForEach-Object { $_.Broad })
        $broadDelegated = @($delegatedPermissions | ForEach-Object { $_.Broad })
        $hasBroad = (($broadApplication.Count + $broadDelegated.Count) -gt 0)
        $hasBroadForUser = (@($delegatedPermissions | ForEach-Object { $_.BroadForUser }).Count -gt 0)
        $hasPermissions = (($applicationPermissions.Count + $delegatedPermissions.Count) -gt 0)
        $tenantWide = ($applicationPermissions.Count -gt 0 -or @($delegatedPermissions | Where-Object { $_.ForAllUsers }).Count -gt 0)

        # Sign-in state: Recent, Old, None, New (made too recently to judge) or NotKnown.
        $last = $null
        $state = 'NotKnown'
        if ($signIn.Read -and $signIn.Usable -and $null -ne $signIn.Cutoff) {
            $last = $signIn.LastSeen[$appId]
            $created = ConvertTo-UtcDate $app.createdDateTime
            if ($null -ne $last) {
                if ($last -lt $signIn.Cutoff) { $state = 'Old' } else { $state = 'Recent' }
            }
            elseif ($null -eq $created -or $created -lt $signIn.Cutoff) { $state = 'None' }
            else { $state = 'New' }
        }
        $lastText = ''
        if ($null -ne $last) { $lastText = $last.ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture) }
        switch ($state) {
            'Recent' { $signInText = $lastText }
            'Old' { $signInText = "$lastText, more than $($script:UnusedAppDays) days ago" }
            'None' { $signInText = 'None recorded' }
            'New' { $signInText = "None yet. Made in the last $($script:UnusedAppDays) days" }
            default { $signInText = 'Not known' }
        }

        $note = ''
        if ($isTool) { $note = 'Microsoft application. This tool signs in through it.' }
        elseif ($isMicrosoft) { $note = 'Microsoft application.' }
        if ($app.accountEnabled -eq $false) { $note = ("$note Sign-in is switched off.").Trim() }

        # 1: broad tenant-wide access and no recent sign-in. 2: broad tenant-wide access.
        # 3: other tenant-wide access. 4: access for single users only. 5: no permissions.
        $rank = 5
        if ($hasBroad -and $state -ne 'Recent' -and $state -ne 'New') { $rank = 1 }
        elseif ($hasBroad) { $rank = 2 }
        elseif ($tenantWide) { $rank = 3 }
        elseif ($hasPermissions) { $rank = 4 }

        [pscustomobject][ordered]@{
            Name                   = (ConvertTo-SafeText -Text ([string]$app.displayName))
            AppId                  = (ConvertTo-SafeText -Text ([string]$app.appId))
            ShortId                = (Get-ShortId ([string]$app.appId))
            Publisher              = $publisher
            IsMicrosoft            = $isMicrosoft
            IsToolSignInApp        = $isTool
            Note                   = $note
            Enabled                = ($app.accountEnabled -ne $false)
            ApplicationPermissions = $applicationPermissions
            DelegatedPermissions   = $delegatedPermissions
            HasPermissions         = $hasPermissions
            HasBroadPermission     = $hasBroad
            HasBroadUserPermission = $hasBroadForUser
            LastSignIn             = $lastText
            SignInState            = $state
            SignInText             = $signInText
            Rank                   = $rank
        }
    }
    return @($rows | Sort-Object -Property Rank, Name, AppId)
}

function Get-AppLabel {
    # The name of an application with a short form of its ID, so that two
    # applications with one name can be told apart. Says when it is Microsoft's.
    #
    # The tool's own words come first, in square brackets. A name is chosen in the
    # tenant, so a name could say 'Microsoft application' of itself. Square
    # brackets in a name are therefore shown as round ones here: what stands in
    # square brackets in this label is always the tool's word, never the name's.
    param($Row)

    $name = ([string]$Row.Name).Replace('[', '(').Replace(']', ')')
    if ($name.Trim() -eq '') { $name = 'An application with no name' }
    $label = "$name (ID $($Row.ShortId))"
    if ($Row.IsToolSignInApp -eq $true) { return "[Microsoft application. This tool signs in through it.] $label" }
    if ($Row.IsMicrosoft -eq $true) { return "[Microsoft application] $label" }
    return $label
}

function Get-AppPermissionText {
    # The permissions of one application in one line. With -BroadOnly, only the
    # tenant-wide permissions on the tool's list of broad ones. With
    # -BroadForUserOnly, only the broad ones that single users gave for themselves.
    param($Row, [switch]$BroadOnly, [switch]$BroadForUserOnly)

    $parts = New-Object 'System.Collections.Generic.List[string]'
    foreach ($group in @(Get-ItemList $Row.ApplicationPermissions)) {
        if ($BroadForUserOnly) { continue }
        $names = @(Get-ItemList $group.Permissions)
        if ($BroadOnly) { $names = @(Get-ItemList $group.Broad) }
        if ($names.Count -gt 0) { $parts.Add("application permissions on $($group.Resource): $($names -join ', ')") }
    }
    foreach ($group in @(Get-ItemList $Row.DelegatedPermissions)) {
        $names = @(Get-ItemList $group.Scopes)
        if ($BroadOnly) { $names = @(Get-ItemList $group.Broad) }
        if ($BroadForUserOnly) { $names = @(Get-ItemList $group.BroadForUser) }
        if ($names.Count -eq 0) { continue }
        if ($group.ForAllUsers -eq $true) {
            $parts.Add("delegated permissions on $($group.Resource), for all users by an administrator: $($names -join ', ')")
        }
        elseif ($group.UserCount -eq 1) {
            $parts.Add("delegated permissions on $($group.Resource), for 1 user by that user: $($names -join ', ')")
        }
        else {
            $parts.Add("delegated permissions on $($group.Resource), for $($group.UserCount) users by each of them: $($names -join ', ')")
        }
    }
    if ($parts.Count -eq 0) {
        return 'no permissions granted'
    }
    return ($parts.ToArray() -join '; ')
}
