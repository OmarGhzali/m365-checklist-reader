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
        # The message is kept beside its words, so that a line of evidence can
        # hold the message and not the words.
        $message = Get-Message -Id 'app.permission.unnamed' -Value (ConvertTo-LtrValue -Text (Get-ShortId $Permission.Trim()))
        $text = ConvertTo-MessageText -Message $message
        $script:UnnamedPermission[$text] = $message
        return $text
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
        if ($key.Trim() -eq '') { continue }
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

        # Every text of a row that is made of the tool's own words is kept as a
        # message as well, under Messages, as a result keeps its messages. The
        # row can then be put into words in another language later.
        $publisherMessage = Get-Message -Id 'app.publisher.notRecorded'
        if ($isMicrosoft) { $publisherMessage = Get-Message -Id 'app.publisher.microsoft' }
        elseif ($registered.ContainsKey($appId) -or ($owner -ne '' -and $owner -eq $tenantId)) { $publisherMessage = Get-Message -Id 'app.publisher.thisTenant' }
        elseif ($owner -ne '' -or ($registrationsRead -and [string]$app.servicePrincipalType -eq 'Application')) { $publisherMessage = Get-Message -Id 'app.publisher.other' }
        $publisher = ConvertTo-MessageText -Message $publisherMessage

        # Application permissions, grouped by the resource they are on. Each name once.
        $applicationPermissions = @(
            foreach ($group in @(Get-ItemList $app.applicationPermissions | Group-Object -Property resource | Sort-Object -Property Name)) {
                $resource = ConvertTo-SafeText -Text ([string]$group.Name)
                $groupMessages = [ordered]@{}
                if ($resource.Trim() -eq '') {
                    $groupMessages['Resource'] = Get-Message -Id 'app.resource.noName'
                    $resource = ConvertTo-MessageText -Message $groupMessages['Resource']
                }
                # A permission that has no name any more is shown in words. Those
                # words are kept with their message, so that they can be said again.
                $permissionNames = @(Get-DistinctText -Text @($group.Group | ForEach-Object { Get-PermissionName ([string]$_.permission) }))
                $inWords = @($permissionNames | Where-Object { $script:UnnamedPermission.ContainsKey($_) } | ForEach-Object { [pscustomobject][ordered]@{ text = [string]$_; message = @(ConvertTo-CleanMessage -Message $script:UnnamedPermission[$_])[0] } })
                if ($inWords.Count -gt 0) { $groupMessages['Permissions'] = $inWords }
                [pscustomobject][ordered]@{
                    Resource    = $resource
                    Permissions = $permissionNames
                    Broad       = @(Get-DistinctText -Text @($group.Group | ForEach-Object { [string]$_.permission } | Where-Object { Test-IsBroadPermission $_ }))
                    Messages    = [pscustomobject]$groupMessages
                }
            }
        )

        # Delegated permissions, grouped by resource and by who consented. A grant
        # for all users is made by an administrator. Other grants are one per user.
        $delegatedPermissions = @(
            foreach ($group in @(Get-ItemList $app.delegatedPermissions | Group-Object -Property resource, { $_.consentType -eq 'AllPrincipals' } | Sort-Object -Property Name)) {
                $first = $group.Group[0]
                $resource = ConvertTo-SafeText -Text ([string]$first.resource)
                $groupMessages = [ordered]@{}
                if ($resource.Trim() -eq '') {
                    $groupMessages['Resource'] = Get-Message -Id 'app.resource.noName'
                    $resource = ConvertTo-MessageText -Message $groupMessages['Resource']
                }
                $forAll = ($first.consentType -eq 'AllPrincipals')
                $scopes = @(Get-DistinctText -Text @($group.Group | ForEach-Object { Get-ItemList $_.scopes } | ForEach-Object { [string]$_ }))
                $users = @(Get-DistinctText -Text @($group.Group | ForEach-Object { [string]$_.principalUpn }))
                # Who consented. ConsentText is the whole of it, as the reports
                # show it: 'Consented by an administrator, for all users'. Consent
                # and ConsentBy are the older fields, which an older reader of
                # results.json may use. ConsentBy reads on after 'Consented by'.
                $consentMessage = Get-Message -Id 'app.consent.admin'
                $consentByMessage = Get-Message -Id 'app.consentBy.admin'
                $consentTextMessage = Get-Message -Id 'app.consented.admin'
                $userCount = 0
                if (-not $forAll) {
                    $userCount = $group.Group.Count
                    $names = ConvertTo-ListValue -Item @($users | ForEach-Object { ConvertTo-LtrValue -Text $_ }) -Join comma
                    if ($users.Count -eq 1) {
                        $consentByMessage = Get-Message -Id 'app.consentBy.user' -Value $names
                        $consentTextMessage = Get-Message -Id 'app.consented.user' -Value $names
                    }
                    elseif ($users.Count -gt 1) {
                        $consentByMessage = Get-Message -Id 'app.consentBy.users' -Value $names
                        $consentTextMessage = Get-Message -Id 'app.consented.users' -Value $names
                    }
                    else {
                        $consentByMessage = Get-Message -Id 'app.consentBy.count' -Value $userCount -Count $userCount
                        $consentTextMessage = Get-Message -Id 'app.consented.count' -Value $userCount -Count $userCount
                    }
                    $consentMessage = $consentByMessage
                }
                $groupMessages['Consent'] = @(ConvertTo-CleanMessage -Message $consentMessage)[0]
                $groupMessages['ConsentBy'] = @(ConvertTo-CleanMessage -Message $consentByMessage)[0]
                $groupMessages['ConsentText'] = @(ConvertTo-CleanMessage -Message $consentTextMessage)[0]
                $consent = ConvertTo-MessageText -Message $groupMessages['Consent']
                $consentBy = ConvertTo-MessageText -Message $groupMessages['ConsentBy']
                $consentText = ConvertTo-MessageText -Message $groupMessages['ConsentText']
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
                    ConsentText = $consentText
                    UserCount   = $userCount
                    Scopes      = $scopes
                    Broad       = $broad
                    BroadForUser = $broadForUser
                    Messages    = [pscustomobject]$groupMessages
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
        $rowMessages = [ordered]@{ Publisher = $publisherMessage }
        $lastText = ''
        if ($null -ne $last) {
            $rowMessages['LastSignIn'] = Get-Message -Id 'text.value' -Value $last
            $lastText = ConvertTo-MessageText -Message $rowMessages['LastSignIn']
        }
        switch ($state) {
            'Recent' { $rowMessages['SignInText'] = $rowMessages['LastSignIn'] }
            'Old' { $rowMessages['SignInText'] = Get-Message -Id 'app.signIn.old' -Value $last, $script:UnusedAppDays }
            'None' { $rowMessages['SignInText'] = Get-Message -Id 'app.signIn.none' }
            'New' { $rowMessages['SignInText'] = Get-Message -Id 'app.signIn.new' -Value $script:UnusedAppDays }
            default { $rowMessages['SignInText'] = Get-Message -Id 'app.signIn.notKnown' }
        }
        $signInText = ConvertTo-MessageText -Message $rowMessages['SignInText']

        # The note under the name of the application: a whole entry of the table
        # for each case. NoteShort is the same without its last full stop, for a
        # place where the note stands in brackets.
        $noteId = ''
        if ($isTool) { $noteId = 'app.note.tool' }
        elseif ($isMicrosoft) { $noteId = 'app.note.microsoft' }
        if ($app.accountEnabled -eq $false) {
            if ($noteId -eq '') { $noteId = 'app.note.off' } else { $noteId = "$noteId.off" }
        }
        $note = ''
        $noteShort = ''
        if ($noteId -ne '') {
            $rowMessages['Note'] = Get-Message -Id $noteId
            $rowMessages['NoteShort'] = Get-Message -Id ($noteId -replace '^app\.note\.', 'app.noteShort.')
            $note = ConvertTo-MessageText -Message $rowMessages['Note']
            $noteShort = ConvertTo-MessageText -Message $rowMessages['NoteShort']
        }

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
            NoteShort              = $noteShort
            Enabled                = ($app.accountEnabled -ne $false)
            ApplicationPermissions = $applicationPermissions
            # The read does not ask for those of an application that Microsoft owns.
            ApplicationPermissionsRead = ($app.isMicrosoftOwned -ne $true)
            DelegatedPermissions   = $delegatedPermissions
            HasPermissions         = $hasPermissions
            HasBroadPermission     = $hasBroad
            HasBroadUserPermission = $hasBroadForUser
            LastSignIn             = $lastText
            SignInState            = $state
            SignInText             = $signInText
            Rank                   = $rank
            Messages               = [pscustomobject]$rowMessages
        }
    }
    return @($rows | Sort-Object -Property Rank, Name, AppId)
}

function Get-AppLabelMessage {
    # The name of an application with a short form of its ID, so that two
    # applications with one name can be told apart. Says when it is Microsoft's.
    #
    # The tool's own words come first, in square brackets. A name is chosen in the
    # tenant, so a name could say 'Microsoft application' of itself. Square
    # brackets in a name are therefore shown as round ones here: what stands in
    # square brackets in this label is always the tool's word, never the name's.
    param($Row)

    $name = ([string]$Row.Name).Replace('[', '(').Replace(']', ')')
    if ($name.Trim() -eq '') { $name = Get-Message -Id 'app.noName' }
    else { $name = ConvertTo-NameValue -Text $name }
    $id = 'app.label'
    if ($Row.IsToolSignInApp -eq $true) { $id = 'app.label.tool' }
    elseif ($Row.IsMicrosoft -eq $true) { $id = 'app.label.microsoft' }
    return (Get-Message -Id $id -Value $name, (ConvertTo-LtrValue -Text ([string]$Row.ShortId)))
}

function Get-AppLabel {
    # The same in words, in the language in use.
    param($Row)

    return (ConvertTo-MessageText -Message (Get-AppLabelMessage -Row $Row))
}

function Get-AppPermissionMessage {
    # The permissions of one application as one value. With -BroadOnly, only the
    # tenant-wide permissions on the tool's list of broad ones. With
    # -BroadForUserOnly, only the broad ones that single users gave for themselves.
    param($Row, [switch]$BroadOnly, [switch]$BroadForUserOnly)

    $parts = @()
    foreach ($group in @(Get-ItemList $Row.ApplicationPermissions)) {
        if ($BroadForUserOnly) { continue }
        $names = @(Get-ItemList $group.Permissions)
        if ($BroadOnly) { $names = @(Get-ItemList $group.Broad) }
        if ($names.Count -gt 0) { $parts += Get-Message -Id 'app.perm.application' -Value ([string]$group.Resource), (ConvertTo-PermissionList -Name $names) }
    }
    foreach ($group in @(Get-ItemList $Row.DelegatedPermissions)) {
        $names = @(Get-ItemList $group.Scopes)
        if ($BroadOnly) { $names = @(Get-ItemList $group.Broad) }
        if ($BroadForUserOnly) { $names = @(Get-ItemList $group.BroadForUser) }
        if ($names.Count -eq 0) { continue }
        if ($group.ForAllUsers -eq $true) {
            $parts += Get-Message -Id 'app.perm.delegated.all' -Value ([string]$group.Resource), (ConvertTo-PermissionList -Name $names)
        }
        else {
            $users = [int]$group.UserCount
            $parts += Get-Message -Id 'app.perm.delegated.users' -Value ([string]$group.Resource), (ConvertTo-PermissionList -Name $names), $users -Count $users
        }
    }
    if ($parts.Count -eq 0) {
        return (Get-Message -Id 'app.perm.none')
    }
    return (ConvertTo-ListValue -Item $parts -Join semicolon)
}

function ConvertTo-PermissionList {
    # Names of permissions as one value: each stays left to right, with commas.
    param([string[]]$Name)

    # A permission that has no name any more is given in words, which run
    # with the language.
    return (ConvertTo-ListValue -Item @($Name | ForEach-Object {
                if ($script:UnnamedPermission.ContainsKey($_)) { $script:UnnamedPermission[$_] }
                elseif ($_ -match '\s') { $_ }
                else { ConvertTo-LtrValue -Text $_ }
            }) -Join comma)
}

function Get-AppLineMessage {
    # One line of evidence for one application: its label, then its permissions.
    param($Row, [switch]$BroadOnly, [switch]$BroadForUserOnly)

    return (Get-Message -Id 'app.line' -Value (Get-AppLabelMessage -Row $Row), (Get-AppPermissionMessage -Row $Row -BroadOnly:$BroadOnly -BroadForUserOnly:$BroadForUserOnly))
}