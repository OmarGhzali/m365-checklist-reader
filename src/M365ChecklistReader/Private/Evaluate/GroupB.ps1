# Group B. Applications. Checks 9 to 12.

$script:UnusedAppDays = 90

# Permissions that reach mail, files or the directory across the whole tenant.
# The list is a starting point for review. It is not complete.
$script:BroadPermissionNames = @(
    'Mail.Read', 'Mail.ReadBasic.All', 'Mail.Send', 'MailboxSettings.ReadWrite',
    'Files.Read.All', 'Sites.Read.All', 'Sites.FullControl.All', 'Sites.Manage.All',
    'full_access_as_app', 'Exchange.ManageAsApp', 'EWS.AccessAsUser.All',
    'IMAP.AccessAsUser.All', 'POP.AccessAsUser.All', 'SMTP.Send'
)

function Test-IsBroadPermission {
    param([string]$Name)

    if ([string]::IsNullOrWhiteSpace($Name)) {
        return $false
    }
    if ($script:BroadPermissionNames -contains $Name) {
        return $true
    }
    return ($Name -match 'ReadWrite(\.All|\.Directory)?$' -or $Name -match 'FullControl')
}

function Get-AppPermissionText {
    # One line per application, with its application and delegated permissions.
    param($App)

    $appPermissions = @(Get-ItemList $App.applicationPermissions | ForEach-Object { [string]$_.permission })
    $delegated = @(
        foreach ($grant in @(Get-ItemList $App.delegatedPermissions)) {
            $consent = 'consent by one user'
            if ($grant.consentType -eq 'AllPrincipals') { $consent = 'admin consent for all users' }
            "$(@(Get-ItemList $grant.scopes) -join ' ') ($consent)"
        }
    )
    $parts = @()
    if ($appPermissions.Count -gt 0) { $parts += "application permissions: $($appPermissions -join ', ')" }
    if ($delegated.Count -gt 0) { $parts += "delegated permissions: $($delegated -join '; ')" }
    if ($parts.Count -eq 0) { $parts += 'no permissions granted' }
    $owner = ''
    if ($App.isMicrosoftOwned -eq $true) { $owner = ' [Microsoft app]' }
    return "$($App.displayName)${owner}: $($parts -join '. ')"
}

function Test-CheckB9 {
    param($Snapshot, $Definition)

    $appSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'applications'
    $spSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'servicePrincipals'
    if (-not (Test-SectionOk $appSection) -and -not (Test-SectionOk $spSection)) {
        return Get-NotAvailableResult -Definition $Definition -Section $spSection -What 'Applications and their permissions'
    }

    $evidence = New-Object 'System.Collections.Generic.List[string]'
    if (Test-SectionOk $appSection) {
        $evidence.Add("App registrations created in this tenant: $(@(Get-ItemList $appSection.data).Count).")
    }
    else {
        $evidence.Add("App registrations were not read. $($appSection.reason)")
    }

    if (Test-SectionOk $spSection) {
        $items = @(Get-ItemList $spSection.data.items)
        $thirdParty = @($items | Where-Object { $_.isMicrosoftOwned -ne $true })
        $withAppPermissions = @($items | Where-Object { @(Get-ItemList $_.applicationPermissions).Count -gt 0 })
        $grants = @($items | ForEach-Object { Get-ItemList $_.delegatedPermissions })
        $adminGrants = @($grants | Where-Object { $_.consentType -eq 'AllPrincipals' })
        $evidence.Add("Applications not owned by Microsoft: $($thirdParty.Count). Microsoft applications not listed: $($spSection.data.microsoftOwnedCount).")
        $evidence.Add("Applications with application permissions: $($withAppPermissions.Count).")
        $evidence.Add("Delegated grants with admin consent for all users: $($adminGrants.Count). Grants by one user: $($grants.Count - $adminGrants.Count).")
        foreach ($line in @(Get-CappedList -Line @($items | Sort-Object -Property displayName | ForEach-Object { Get-AppPermissionText $_ }))) { $evidence.Add($line) }
    }
    else {
        $evidence.Add("Service principals were not read. $($spSection.reason)")
    }

    $detail = 'The tool lists the applications and what they can reach. It does not show who approved each one. Record that with the business. A person must judge whether each application should be there.'
    return ConvertTo-CheckResult -Definition $Definition -Status 'Manual' -Evidence $evidence.ToArray() -Detail $detail
}

function Test-CheckB10 {
    param($Snapshot, $Definition)

    $licence = 'Application sign-in activity needs Microsoft Entra ID P1 or P2. It is read from a beta Microsoft Graph endpoint, which can change.'
    $spSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'servicePrincipals'
    if (-not (Test-SectionOk $spSection)) {
        return Get-NotAvailableResult -Definition $Definition -Section $spSection -What 'Service principals' -Licence $licence
    }
    $activitySection = Get-SnapshotSection -Snapshot $Snapshot -Name 'servicePrincipalSignInActivity'
    if (-not (Test-SectionOk $activitySection)) {
        return Get-NotAvailableResult -Definition $Definition -Section $activitySection -What 'Application sign-in activity' -Licence $licence
    }

    $reference = ConvertTo-UtcDate $Snapshot.collectedAt
    if ($null -eq $reference) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'NotAvailable' -Licence $licence -Detail 'The snapshot has no collection date, so the age of the last sign-in could not be worked out.'
    }
    $cutoff = $reference.AddDays(-1 * $script:UnusedAppDays)

    $lastSeen = @{}
    foreach ($entry in @(Get-ItemList $activitySection.data)) {
        $when = ConvertTo-UtcDate $entry.lastSignInDateTime
        if ($null -ne $when) { $lastSeen[[string]$entry.appId] = $when }
    }

    $apps = @(Get-ItemList $spSection.data.items | Where-Object { $_.isMicrosoftOwned -ne $true -and $_.accountEnabled -ne $false })
    $unused = New-Object 'System.Collections.Generic.List[string]'
    foreach ($app in $apps) {
        $created = ConvertTo-UtcDate $app.createdDateTime
        $last = $lastSeen[[string]$app.appId]
        if ($null -ne $last) {
            if ($last -lt $cutoff) {
                $unused.Add("$($app.displayName): last sign-in $($last.ToString('yyyy-MM-dd')).")
            }
        }
        elseif ($null -eq $created -or $created -lt $cutoff) {
            $unused.Add("$($app.displayName): no sign-in recorded.")
        }
    }

    $evidence = New-Object 'System.Collections.Generic.List[string]'
    $evidence.Add("Enabled applications not owned by Microsoft: $($apps.Count).")
    $evidence.Add("With no sign-in in the last $($script:UnusedAppDays) days: $($unused.Count).")
    foreach ($line in @(Get-CappedList -Line $unused.ToArray())) { $evidence.Add($line) }

    $appSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'applications'
    if (Test-SectionOk $appSection) {
        $expired = @(
            foreach ($registration in @(Get-ItemList $appSection.data)) {
                $credentials = @(Get-ItemList $registration.credentials)
                if ($credentials.Count -gt 0) {
                    $live = @($credentials | Where-Object { $end = ConvertTo-UtcDate $_.endDateTime; $null -eq $end -or $end -gt $reference })
                    if ($live.Count -eq 0) { [string]$registration.displayName }
                }
            }
        )
        if ($expired.Count -gt 0) {
            $evidence.Add("App registrations whose secrets and certificates have all expired: $($expired -join ', ').")
        }
    }

    if ($unused.Count -gt 0) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'Warning' -Evidence $evidence.ToArray() -Licence $licence -Detail 'Some applications show no recent sign-in. They may be unused. Before removing one, confirm that nothing depends on it. Some applications work without signing in.'
    }
    return ConvertTo-CheckResult -Definition $Definition -Status 'Pass' -Evidence $evidence.ToArray() -Licence $licence -Detail "Every enabled application not owned by Microsoft has signed in during the last $($script:UnusedAppDays) days, or was created during that time. A recent sign-in does not show that the application is still wanted."
}

function Test-CheckB11 {
    param($Snapshot, $Definition)

    $spSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'servicePrincipals'
    if (-not (Test-SectionOk $spSection)) {
        return Get-NotAvailableResult -Definition $Definition -Section $spSection -What 'Applications and their permissions'
    }

    $flagged = New-Object 'System.Collections.Generic.List[string]'
    foreach ($app in @(Get-ItemList $spSection.data.items | Sort-Object -Property displayName)) {
        $broad = @(Get-ItemList $app.applicationPermissions | Where-Object { Test-IsBroadPermission ([string]$_.permission) } | ForEach-Object { [string]$_.permission })
        $broadDelegated = @(
            foreach ($grant in @(Get-ItemList $app.delegatedPermissions | Where-Object { $_.consentType -eq 'AllPrincipals' })) {
                Get-ItemList $grant.scopes | Where-Object { Test-IsBroadPermission ([string]$_) }
            }
        )
        $parts = @()
        if ($broad.Count -gt 0) { $parts += "application permissions $($broad -join ', ')" }
        if ($broadDelegated.Count -gt 0) { $parts += "delegated for all users $($broadDelegated -join ', ')" }
        if ($parts.Count -gt 0) {
            $flagged.Add("$($app.displayName): $($parts -join '; ').")
        }
    }

    $evidence = New-Object 'System.Collections.Generic.List[string]'
    $evidence.Add("Applications with a broad tenant-wide permission: $($flagged.Count).")
    foreach ($line in @(Get-CappedList -Line $flagged.ToArray())) { $evidence.Add($line) }

    $closing = 'The tool cannot see which permissions an application uses. A person must compare what each application has with what it needs.'
    if ($flagged.Count -gt 0) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'Warning' -Evidence $evidence.ToArray() -Detail "Some applications hold permissions that reach mail, files or the directory across the whole tenant. Review these first. $closing"
    }
    return ConvertTo-CheckResult -Definition $Definition -Status 'Manual' -Evidence $evidence.ToArray() -Detail "No permission on the tool's list of broad permissions was found. The list is not complete. $closing"
}

function Test-CheckB12 {
    param($Snapshot, $Definition)

    $section = Get-SnapshotSection -Snapshot $Snapshot -Name 'authorizationPolicy'
    if (-not (Test-SectionOk $section)) {
        return Get-NotAvailableResult -Definition $Definition -Section $section -What 'The authorization policy'
    }

    $assigned = @(Get-ItemList $section.data.permissionGrantPoliciesAssigned | ForEach-Object { [string]$_ })
    $selfConsent = @($assigned | Where-Object { $_ -like 'ManagePermissionGrantsForSelf.*' })

    $evidence = New-Object 'System.Collections.Generic.List[string]'
    if ($selfConsent.Count -eq 0) {
        $evidence.Add('User consent policies assigned: none.')
    }
    else {
        $evidence.Add("User consent policies assigned: $($selfConsent -join ', ').")
    }
    if ($null -ne $section.data.adminConsentWorkflowEnabled) {
        $evidence.Add("Admin consent request workflow enabled: $($section.data.adminConsentWorkflowEnabled).")
    }
    else {
        $evidence.Add('The admin consent request workflow setting was not read.')
    }

    $closing = 'Restricting new consent does not remove access already given. See checks 9 to 11.'
    if ($selfConsent.Count -eq 0) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'Pass' -Evidence $evidence.ToArray() -Detail "Users cannot give an application access on their own. Requests go to an administrator. $closing"
    }
    if ($selfConsent -contains 'ManagePermissionGrantsForSelf.microsoft-user-default-legacy') {
        return ConvertTo-CheckResult -Definition $Definition -Status 'Fail' -Evidence $evidence.ToArray() -Detail "Users can give any application access to their own data without an administrator. $closing"
    }
    return ConvertTo-CheckResult -Definition $Definition -Status 'Warning' -Evidence $evidence.ToArray() -Detail "User consent is limited, but users can still approve some applications on their own. Review whether every request should go to an administrator. $closing"
}
