# Group B. Applications. Checks 9 to 12.
# Checks 9 to 11 read the same rows, built in Applications.ps1.

function Test-CheckB9 {
    param($Snapshot, $Definition)

    $appSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'applications'
    $spSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'servicePrincipals'
    if (-not (Test-SectionOk $appSection) -and -not (Test-SectionOk $spSection)) {
        return Get-NotAvailableResult -Definition $Definition -Section $spSection -What 'Applications and their permissions'
    }

    $evidence = New-Object 'System.Collections.Generic.List[string]'
    $data = $null
    if (Test-SectionOk $appSection) {
        $evidence.Add("App registrations created in this tenant: $(@(Get-ItemList $appSection.data).Count).")
    }
    else {
        $evidence.Add("App registrations were not read. $(Get-SectionReasonText $appSection)")
    }

    if (Test-SectionOk $spSection) {
        $rows = @(Get-ApplicationRow -Snapshot $Snapshot)
        $microsoft = @($rows | Where-Object { $_.IsMicrosoft })
        $withAppPermissions = @($rows | Where-Object { @(Get-ItemList $_.ApplicationPermissions).Count -gt 0 })
        $adminConsent = @($rows | Where-Object { @(Get-ItemList $_.DelegatedPermissions | Where-Object { $_.ForAllUsers }).Count -gt 0 })
        $userConsent = @($rows | Where-Object { @(Get-ItemList $_.DelegatedPermissions | Where-Object { -not $_.ForAllUsers }).Count -gt 0 })
        $evidence.Add("Applications listed: $($rows.Count). Of these, Microsoft's own: $($microsoft.Count). Other Microsoft applications, with no delegated permissions, are not listed: $([int]$spSection.data.microsoftOwnedCount).")
        $evidence.Add("Applications with application permissions: $($withAppPermissions.Count).")
        $evidence.Add("Applications with delegated permissions for all users: $($adminConsent.Count). With delegated permissions for single users: $($userConsent.Count).")
        # The rows themselves, for the application table in the reports. Summary holds
        # the lines above, which the reports show in place of one line per application.
        $data = [pscustomobject][ordered]@{ Summary = @($evidence.ToArray()); Applications = $rows }
        foreach ($row in @($rows | Where-Object { $_.HasPermissions })) {
            $evidence.Add("$(Get-AppLabel $row): $(Get-AppPermissionText $row).")
        }
        $none = @($rows | Where-Object { -not $_.HasPermissions })
        if ($none.Count -gt 0) {
            $evidence.Add("Applications with no permissions granted: $($none.Count). $(@($none | ForEach-Object { Get-AppLabel $_ }) -join '; ').")
        }
    }
    else {
        $evidence.Add("Service principals were not read. $(Get-SectionReasonText $spSection)")
    }

    $detail = 'The tool lists the applications and what they can reach.'
    $confirm = 'The tool does not show who approved each application. Record that with the business. A person must judge whether each application should be there.'
    return ConvertTo-CheckResult -Definition $Definition -Status 'Manual' -Evidence $evidence.ToArray() -Detail $detail -ToConfirm $confirm -Data $data
}

function Test-CheckB10 {
    param($Snapshot, $Definition)

    $licence = 'Application sign-in activity needs Microsoft Entra ID P1 or P2. It is read from a beta Microsoft Graph endpoint, which can change.'
    $spSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'servicePrincipals'
    if (-not (Test-SectionOk $spSection)) {
        return Get-NotAvailableResult -Definition $Definition -Section $spSection -What 'Service principals' -Licence $licence
    }
    $signIn = Get-AppSignInData -Snapshot $Snapshot
    if (-not $signIn.Read) {
        return Get-NotAvailableResult -Definition $Definition -Section $signIn.Section -What 'Application sign-in activity' -Licence $licence
    }
    if ($null -eq $signIn.Reference) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'NotAvailable' -Licence $licence -Detail 'The snapshot has no collection date, so the age of the last sign-in could not be worked out.'
    }

    $rows = @(Get-ApplicationRow -Snapshot $Snapshot | Where-Object { -not $_.IsMicrosoft -and $_.Enabled })
    $evidence = New-Object 'System.Collections.Generic.List[string]'
    $evidence.Add("Enabled applications not owned by Microsoft: $($rows.Count).")

    $appSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'applications'
    $expiredLine = ''
    if (Test-SectionOk $appSection) {
        $reference = $signIn.Reference
        $expired = @(
            foreach ($registration in @(Get-ItemList $appSection.data)) {
                $credentials = @(Get-ItemList $registration.credentials)
                if ($credentials.Count -gt 0) {
                    $live = @($credentials | Where-Object { $end = ConvertTo-UtcDate $_.endDateTime; $null -eq $end -or $end -gt $reference })
                    if ($live.Count -eq 0) { "$($registration.displayName) (ID $(Get-ShortId ([string]$registration.appId)))" }
                }
            }
        )
        if ($expired.Count -gt 0) {
            $expiredLine = "App registrations whose secrets and certificates have all expired: $($expired -join '; ')."
        }
    }

    if (-not $signIn.Usable) {
        # The report cannot support the claim. Say so. Do not warn about every application.
        $evidence.Add("Entries in the sign-in activity report, for all applications: $($signIn.Entries).")
        if ($null -eq $signIn.Newest) {
            $evidence.Add('The report holds no sign-in date for any application.')
            $what = 'The sign-in activity report holds no sign-in date for any application, Microsoft''s own included.'
        }
        else {
            $newest = $signIn.Newest.ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture)
            $newestWords = $signIn.Newest.ToString('d MMMM yyyy', [System.Globalization.CultureInfo]::InvariantCulture)
            $evidence.Add("Newest sign-in in the whole report, for any application: $newest. The data was read on $($signIn.Reference.ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture)).")
            $what = "The newest sign-in in the whole activity report is from $newestWords, for any application, Microsoft's own included."
        }
        if ($expiredLine -ne '') { $evidence.Add($expiredLine) }
        $detail = "$what Some of those applications are used every day, so the report is out of date or empty. This is usual in a tenant without Microsoft Entra ID P1 or P2. The tool cannot tell from it which applications are unused, so it lists none. Ask the people who use each application, or look at each one in the Microsoft Entra admin centre."
        return ConvertTo-CheckResult -Definition $Definition -Status 'NotAvailable' -Evidence $evidence.ToArray() -Licence $licence -Detail $detail -ReasonCode 'StaleData'
    }

    $unused = @($rows | Where-Object { $_.SignInState -eq 'Old' -or $_.SignInState -eq 'None' })
    $evidence.Add("With no sign-in in the last $($script:UnusedAppDays) days: $($unused.Count).")
    $summary = @($evidence.ToArray()) + 'The date is the newest of every kind of sign-in the report gives: for a person or as the application itself, and as the client or as the resource.'
    if ($expiredLine -ne '') { $summary += $expiredLine }
    $data = [pscustomobject][ordered]@{ Summary = $summary }
    foreach ($row in $unused) {
        if ($row.SignInState -eq 'Old') { $evidence.Add("$(Get-AppLabel $row): last sign-in $($row.LastSignIn).") }
        else { $evidence.Add("$(Get-AppLabel $row): no sign-in recorded.") }
    }
    $evidence.Add('The date is the newest of every kind of sign-in the report gives: for a person or as the application itself, and as the client or as the resource.')
    if ($expiredLine -ne '') { $evidence.Add($expiredLine) }

    if ($unused.Count -gt 0) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'Warning' -Evidence $evidence.ToArray() -Licence $licence -Detail 'Some applications show no recent sign-in. They may be unused.' -ToConfirm 'Before removing one, confirm that nothing depends on it. Some applications work without signing in.' -Data $data
    }
    return ConvertTo-CheckResult -Definition $Definition -Status 'Pass' -Evidence $evidence.ToArray() -Licence $licence -Detail "Every enabled application not owned by Microsoft has signed in during the last $($script:UnusedAppDays) days, or was created during that time." -ToConfirm 'A recent sign-in does not show that the application is still wanted. Confirm that each one is.' -Data $data
}

function Test-CheckB11 {
    param($Snapshot, $Definition)

    $spSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'servicePrincipals'
    if (-not (Test-SectionOk $spSection)) {
        return Get-NotAvailableResult -Definition $Definition -Section $spSection -What 'Applications and their permissions'
    }

    $allRows = @(Get-ApplicationRow -Snapshot $Snapshot)
    $flagged = @($allRows | Where-Object { $_.HasBroadPermission })
    $forUser = @($allRows | Where-Object { $_.HasBroadUserPermission })
    $microsoft = @($flagged | Where-Object { $_.IsMicrosoft })
    $evidence = New-Object 'System.Collections.Generic.List[string]'
    $evidence.Add("Applications with a broad tenant-wide permission: $($flagged.Count). Of these, Microsoft's own: $($microsoft.Count).")
    $summary = @($evidence.ToArray())
    foreach ($row in $flagged) {
        $evidence.Add("$(Get-AppLabel $row): $(Get-AppPermissionText $row -BroadOnly).")
    }
    if ($microsoft.Count -gt 0) {
        $note = 'A Microsoft application is listed when it holds a broad permission for all users. The application is Microsoft''s, but the grant was made in this tenant, and anyone who signs in through the application can use it.'
        $evidence.Add($note)
        $summary += $note
    }
    # A broad permission that a user gave for themselves reaches that user's own
    # mail or files, not the whole tenant. It is still worth a look, so it is
    # listed in its own part and the check does not stay silent about it.
    $userLine = "Applications with a broad permission that single users gave for themselves: $($forUser.Count)."
    $evidence.Add($userLine)
    $summary += $userLine
    foreach ($row in $forUser) {
        $evidence.Add("$(Get-AppLabel $row): $(Get-AppPermissionText $row -BroadForUserOnly).")
    }
    $data = [pscustomobject][ordered]@{ Summary = $summary }

    $closing = 'The tool cannot see which permissions an application uses. A person must compare what each application has with what it needs.'
    if ($flagged.Count -gt 0) {
        $detail = 'Some applications hold permissions that reach mail, files or the directory across the whole tenant. Review these first.'
        if ($forUser.Count -gt 0) { $detail = "$detail Some also hold a broad permission that single users gave for themselves." }
        return ConvertTo-CheckResult -Definition $Definition -Status 'Warning' -Evidence $evidence.ToArray() -Detail $detail -ToConfirm $closing -Data $data
    }
    if ($forUser.Count -gt 0) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'Warning' -Evidence $evidence.ToArray() -Detail 'No application holds a broad permission across the whole tenant, but single users gave some applications a broad permission for themselves. That reaches the mail, files or settings of those users. Review each one.' -ToConfirm $closing -Data $data
    }
    return ConvertTo-CheckResult -Definition $Definition -Status 'Manual' -Evidence $evidence.ToArray() -Detail 'No permission on the tool''s list of broad permissions was found. The list is not complete.' -ToConfirm $closing -Data $data
}

function Get-ConsentPolicyText {
    # One user consent policy in plain words. Microsoft's own policies have fixed IDs.
    # Any other ID is a policy made in this tenant, which the tool cannot interpret.
    param([string]$PolicyId)

    $name = $PolicyId -replace '^(?i)ManagePermissionGrantsForSelf\.', ''
    $known = (Get-MicrosoftAppData).ConsentPolicies
    if ($known.ContainsKey($name.ToLowerInvariant())) {
        return "$($known[$name.ToLowerInvariant()]) (Microsoft policy '$name')"
    }
    if ($name -match '^(?i)microsoft-') {
        return "A policy that Microsoft ships, which this tool does not know. It lets users approve some applications. (Microsoft policy '$name')"
    }
    return "A custom policy made in this tenant. The tool cannot tell what it allows. To see it, open the Microsoft Entra admin centre, then Enterprise applications, then Consent and permissions. (Policy '$name')"
}
function Test-CheckB12 {
    param($Snapshot, $Definition)

    $section = Get-SnapshotSection -Snapshot $Snapshot -Name 'authorizationPolicy'
    if (-not (Test-SectionOk $section)) {
        return Get-NotAvailableResult -Definition $Definition -Section $section -What 'The authorization policy'
    }

    # The check passes when no consent policy is assigned to users. An empty list
    # proves that only when Microsoft Graph did return the setting. A newer
    # snapshot records that. An older one does not, so its empty list proves nothing.
    $assigned = @(Get-ItemList $section.data.permissionGrantPoliciesAssigned | ForEach-Object { [string]$_ })
    $returned = ($null -ne $section.data -and $null -ne $section.data.permissionGrantPoliciesAssigned -and $section.data.defaultUserRolePermissionsRead -ne $false)
    if ($returned -and $assigned.Count -eq 0 -and $section.data.defaultUserRolePermissionsRead -ne $true) { $returned = $false }
    if (-not $returned) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'NotAvailable' -Detail 'The authorization policy was read, but it did not say which consent policies apply to users, so this check was not evaluated. A snapshot from an older version of the tool does not record this. Run the read again.'
    }
    $selfConsent = @($assigned | Where-Object { $_ -like 'ManagePermissionGrantsForSelf.*' })

    $evidence = New-Object 'System.Collections.Generic.List[string]'
    if ($selfConsent.Count -eq 0) {
        $evidence.Add('User consent policies assigned: none.')
    }
    else {
        $evidence.Add("User consent policies assigned: $($selfConsent.Count).")
        foreach ($policyId in $selfConsent) { $evidence.Add((Get-ConsentPolicyText -PolicyId $policyId)) }
    }
    $ownerConsent = @($assigned | Where-Object { $_ -like 'ManagePermissionGrantsForOwnedResource.*' })
    if ($ownerConsent.Count -gt 0) {
        $evidence.Add("Policies that let the owner of a team or a chat approve an application for it: $($ownerConsent.Count). This check does not cover them.")
    }
    if ($null -ne $section.data.adminConsentWorkflowEnabled) {
        if ($section.data.adminConsentWorkflowEnabled -eq $true) { $evidence.Add('Users can ask an administrator to approve an application: yes. The admin consent request workflow is on.') }
        else { $evidence.Add('Users can ask an administrator to approve an application: no. The admin consent request workflow is off.') }
    }
    else {
        $evidence.Add('The admin consent request workflow setting was not read.')
    }

    $closing = 'Restricting new consent does not remove access already given. See checks 9 to 11.'
    if ($selfConsent.Count -eq 0) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'Pass' -Evidence $evidence.ToArray() -Detail 'Users cannot give an application access on their own. Requests go to an administrator.' -ToConfirm $closing
    }
    if (@($selfConsent | Where-Object { $_ -match '(?i)\.microsoft-user-default-legacy$' }).Count -gt 0) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'Fail' -Evidence $evidence.ToArray() -Detail 'Users can give any application access to their own data without an administrator.' -ToConfirm $closing
    }
    return ConvertTo-CheckResult -Definition $Definition -Status 'Warning' -Evidence $evidence.ToArray() -Detail 'User consent is limited, but users can still approve some applications on their own. Review whether every request should go to an administrator.' -ToConfirm $closing
}
