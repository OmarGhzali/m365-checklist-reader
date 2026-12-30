# Group B. Applications. Checks 9 to 12.
# Checks 9 to 11 read the same rows, built in Applications.ps1.

function Test-CheckB9 {
    param($Snapshot, $Definition)

    $appSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'applications'
    $spSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'servicePrincipals'
    if (-not (Test-SectionOk $appSection) -and -not (Test-SectionOk $spSection)) {
        return Get-NotAvailableResult -Definition $Definition -Section $spSection -WhatId 'notAvailable.applications'
    }

    $evidence = @()
    $data = $null
    if (Test-SectionOk $appSection) {
        $evidence += Get-Message -Id 'b9.registrations' -Value @(Get-ItemList $appSection.data).Count
    }
    else {
        $evidence += Get-Message -Id 'b9.registrationsNotRead' -Value (Get-SectionProblem -Section $appSection).Message
    }

    if (Test-SectionOk $spSection) {
        $rows = @(Get-ApplicationRow -Snapshot $Snapshot)
        $microsoft = @($rows | Where-Object { $_.IsMicrosoft })
        $withAppPermissions = @($rows | Where-Object { @(Get-ItemList $_.ApplicationPermissions).Count -gt 0 })
        $adminConsent = @($rows | Where-Object { @(Get-ItemList $_.DelegatedPermissions | Where-Object { $_.ForAllUsers }).Count -gt 0 })
        $userConsent = @($rows | Where-Object { @(Get-ItemList $_.DelegatedPermissions | Where-Object { -not $_.ForAllUsers }).Count -gt 0 })
        $evidence += Get-Message -Id 'b9.listed' -Value $rows.Count, $microsoft.Count, ([int]$spSection.data.microsoftOwnedCount)
        $evidence += Get-Message -Id 'b9.withAppPermissions' -Value $withAppPermissions.Count
        $evidence += Get-Message -Id 'b9.delegated' -Value $adminConsent.Count, $userConsent.Count
        # The rows themselves, for the application table in the reports. Summary holds
        # the lines above, which the reports show in place of one line per application.
        $data = [pscustomobject][ordered]@{ Summary = @($evidence | ForEach-Object { ConvertTo-MessageText -Message $_ }); Applications = $rows; SummaryMessages = @(ConvertTo-CleanMessage -Message $evidence) }
        foreach ($row in @($rows | Where-Object { $_.HasPermissions })) {
            $evidence += Get-AppLineMessage -Row $row
        }
        $none = @($rows | Where-Object { -not $_.HasPermissions })
        if ($none.Count -gt 0) {
            $evidence += Get-Message -Id 'b9.none' -Value $none.Count, (ConvertTo-ListValue -Item @($none | ForEach-Object { Get-AppLabelMessage -Row $_ }) -Join semicolon)
        }
    }
    else {
        $evidence += Get-Message -Id 'b9.servicePrincipalsNotRead' -Value (Get-SectionProblem -Section $spSection).Message
    }

    return ConvertTo-CheckResult -Definition $Definition -Status 'Manual' -Evidence $evidence -Detail (Get-Message -Id 'b9.detail') -ToConfirm (Get-Message -Id 'b9.confirm') -Data $data
}

function Test-CheckB10 {
    param($Snapshot, $Definition)

    $licence = Get-Message -Id 'b10.licence'
    $spSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'servicePrincipals'
    if (-not (Test-SectionOk $spSection)) {
        return Get-NotAvailableResult -Definition $Definition -Section $spSection -WhatId 'notAvailable.servicePrincipals' -Licence $licence
    }
    # Every tenant holds applications of Microsoft. A read that brought back none
    # at all, or no list, did not work, whatever its status says.
    if ($null -eq $spSection.data.items -or (@(Get-ItemList $spSection.data.items).Count -eq 0 -and -not ($spSection.data.microsoftOwnedCount -gt 0))) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'NotAvailable' -Licence $licence -Detail (Get-Message -Id 'notAvailable.servicePrincipals')
    }
    $signIn = Get-AppSignInData -Snapshot $Snapshot
    if (-not $signIn.Read) {
        return Get-NotAvailableResult -Definition $Definition -Section $signIn.Section -WhatId 'notAvailable.appSignIns' -Licence $licence
    }
    if ($null -eq $signIn.Reference) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'NotAvailable' -Licence $licence -Detail (Get-Message -Id 'b10.noDate')
    }

    $rows = @(Get-ApplicationRow -Snapshot $Snapshot | Where-Object { -not $_.IsMicrosoft -and $_.Enabled })
    $evidence = @()
    $evidence += Get-Message -Id 'b10.enabled' -Value $rows.Count

    $appSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'applications'
    $expiredLine = $null
    if (Test-SectionOk $appSection) {
        $reference = $signIn.Reference
        $expired = @(
            foreach ($registration in @(Get-ItemList $appSection.data)) {
                $credentials = @(Get-ItemList $registration.credentials)
                if ($credentials.Count -gt 0) {
                    $live = @($credentials | Where-Object { $end = ConvertTo-UtcDate $_.endDateTime; $null -eq $end -or $end -gt $reference })
                    if ($live.Count -eq 0) { Get-Message -Id 'app.label' -Value (ConvertTo-NameValue -Text ([string]$registration.displayName)), (ConvertTo-LtrValue -Text (Get-ShortId ([string]$registration.appId))) }
                }
            }
        )
        if ($expired.Count -gt 0) {
            $expiredLine = Get-Message -Id 'b10.expired' -Value (ConvertTo-ListValue -Item $expired -Join semicolon)
        }
    }

    if (-not $signIn.Usable) {
        # The report cannot support the claim. Say so. Do not warn about every application.
        $evidence += Get-Message -Id 'b10.entries' -Value $signIn.Entries
        if ($null -eq $signIn.Newest) {
            $evidence += Get-Message -Id 'b10.noDates'
            $detail = Get-Message -Id 'b10.stale.noDates'
        }
        else {
            $evidence += Get-Message -Id 'b10.newest' -Value $signIn.Newest, $signIn.Reference
            $detail = Get-Message -Id 'b10.stale.newest' -Value $signIn.Newest
        }
        if ($null -ne $expiredLine) { $evidence += $expiredLine }
        return ConvertTo-CheckResult -Definition $Definition -Status 'NotAvailable' -Evidence $evidence -Licence $licence -Detail $detail -ReasonCode 'StaleData'
    }

    $unused = @($rows | Where-Object { $_.SignInState -eq 'Old' -or $_.SignInState -eq 'None' })
    $evidence += Get-Message -Id 'b10.unused' -Value $script:UnusedAppDays, $unused.Count
    $summary = @($evidence) + (Get-Message -Id 'b10.dateNote')
    if ($null -ne $expiredLine) { $summary += $expiredLine }
    $data = [pscustomobject][ordered]@{ Summary = @($summary | ForEach-Object { ConvertTo-SafeText -Text (ConvertTo-MessageText -Message $_) -KeepIsolate }); SummaryMessages = @(ConvertTo-CleanMessage -Message $summary) }
    $signInDate = @{}
    foreach ($key in $signIn.LastSeen.Keys) { $signInDate[$key] = $signIn.LastSeen[$key] }
    foreach ($row in $unused) {
        if ($row.SignInState -eq 'Old') { $evidence += Get-Message -Id 'b10.row.old' -Value (Get-AppLabelMessage -Row $row), $signInDate[([string]$row.AppId).ToLowerInvariant()] }
        else { $evidence += Get-Message -Id 'b10.row.none' -Value (Get-AppLabelMessage -Row $row) }
    }
    $evidence += Get-Message -Id 'b10.dateNote'
    if ($null -ne $expiredLine) { $evidence += $expiredLine }

    if ($unused.Count -gt 0) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'Warning' -Evidence $evidence -Licence $licence -Detail (Get-Message -Id 'b10.warning.detail') -ToConfirm (Get-Message -Id 'b10.warning.confirm') -Data $data
    }
    return ConvertTo-CheckResult -Definition $Definition -Status 'Pass' -Evidence $evidence -Licence $licence -Detail (Get-Message -Id 'b10.pass.detail' -Value $script:UnusedAppDays) -ToConfirm (Get-Message -Id 'b10.pass.confirm') -Data $data
}

function Test-CheckB11 {
    param($Snapshot, $Definition)

    $spSection = Get-SnapshotSection -Snapshot $Snapshot -Name 'servicePrincipals'
    if (-not (Test-SectionOk $spSection)) {
        return Get-NotAvailableResult -Definition $Definition -Section $spSection -WhatId 'notAvailable.applications'
    }

    $allRows = @(Get-ApplicationRow -Snapshot $Snapshot)
    $flagged = @($allRows | Where-Object { $_.HasBroadPermission })
    $forUser = @($allRows | Where-Object { $_.HasBroadUserPermission })
    $microsoft = @($flagged | Where-Object { $_.IsMicrosoft })
    $evidence = @()
    $evidence += Get-Message -Id 'b11.broad' -Value $flagged.Count, $microsoft.Count
    $summary = @($evidence)
    foreach ($row in $flagged) {
        $evidence += Get-AppLineMessage -Row $row -BroadOnly
    }
    if ($microsoft.Count -gt 0) {
        $note = Get-Message -Id 'b11.microsoftNote'
        $evidence += $note
        $summary += $note
    }
    # A broad permission that a user gave for themselves reaches that user's own
    # mail or files, not the whole tenant. It is still worth a look, so it is
    # listed in its own part and the check does not stay silent about it.
    $userLine = Get-Message -Id 'b11.forUser' -Value $forUser.Count
    $evidence += $userLine
    $summary += $userLine
    foreach ($row in $forUser) {
        $evidence += Get-AppLineMessage -Row $row -BroadForUserOnly
    }
    $data = [pscustomobject][ordered]@{ Summary = @($summary | ForEach-Object { ConvertTo-SafeText -Text (ConvertTo-MessageText -Message $_) -KeepIsolate }); SummaryMessages = @(ConvertTo-CleanMessage -Message $summary) }

    $closing = Get-Message -Id 'b11.closing'
    if ($flagged.Count -gt 0) {
        $detail = Get-Message -Id 'b11.warning.detail'
        if ($forUser.Count -gt 0) { $detail = Get-Message -Id 'b11.warning.detail.alsoUser' }
        return ConvertTo-CheckResult -Definition $Definition -Status 'Warning' -Evidence $evidence -Detail $detail -ToConfirm $closing -Data $data
    }
    if ($forUser.Count -gt 0) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'Warning' -Evidence $evidence -Detail (Get-Message -Id 'b11.warning.userOnly') -ToConfirm $closing -Data $data
    }
    return ConvertTo-CheckResult -Definition $Definition -Status 'Manual' -Evidence $evidence -Detail (Get-Message -Id 'b11.manual.detail') -ToConfirm $closing -Data $data
}

function Get-ConsentPolicyMessage {
    # One user consent policy in plain words. Microsoft's own policies have fixed IDs.
    # Any other ID is a policy made in this tenant, which the tool cannot interpret.
    param([string]$PolicyId)

    $name = $PolicyId -replace '^(?i)ManagePermissionGrantsForSelf\.', ''
    $known = (Get-MicrosoftAppData).ConsentPolicies
    $shown = ConvertTo-LtrValue -Text $name
    if ($known.ContainsKey($name.ToLowerInvariant())) {
        return (Get-Message -Id "b12.policy.$($known[$name.ToLowerInvariant()])" -Value $shown)
    }
    if ($name -match '^(?i)microsoft-') {
        return (Get-Message -Id 'b12.policy.unknownMicrosoft' -Value $shown)
    }
    return (Get-Message -Id 'b12.policy.custom' -Value $shown)
}
function Test-CheckB12 {
    param($Snapshot, $Definition)

    $section = Get-SnapshotSection -Snapshot $Snapshot -Name 'authorizationPolicy'
    if (-not (Test-SectionOk $section)) {
        return Get-NotAvailableResult -Definition $Definition -Section $section -WhatId 'notAvailable.authorizationPolicy'
    }

    # The check passes when no consent policy is assigned to users. An empty list
    # proves that only when Microsoft Graph did return the setting. A newer
    # snapshot records that. An older one does not, so its empty list proves nothing.
    $assigned = @(Get-ItemList $section.data.permissionGrantPoliciesAssigned | ForEach-Object { [string]$_ })
    $returned = ($null -ne $section.data -and $null -ne $section.data.permissionGrantPoliciesAssigned -and $section.data.defaultUserRolePermissionsRead -ne $false)
    if ($returned -and $assigned.Count -eq 0 -and $section.data.defaultUserRolePermissionsRead -ne $true) { $returned = $false }
    if (-not $returned) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'NotAvailable' -Detail (Get-Message -Id 'b12.notReturned')
    }
    # Everything counts as consent by users, except the one other form that is
    # known. A form that Microsoft adds later is then shown, and does not pass.
    $selfConsent = @($assigned | Where-Object { $_ -notlike 'ManagePermissionGrantsForOwnedResource.*' })

    $evidence = @()
    if ($selfConsent.Count -eq 0) {
        $evidence += Get-Message -Id 'b12.assigned.none'
    }
    else {
        $evidence += Get-Message -Id 'b12.assigned' -Value $selfConsent.Count
        foreach ($policyId in $selfConsent) { $evidence += Get-ConsentPolicyMessage -PolicyId $policyId }
    }
    $ownerConsent = @($assigned | Where-Object { $_ -like 'ManagePermissionGrantsForOwnedResource.*' })
    if ($ownerConsent.Count -gt 0) {
        $evidence += Get-Message -Id 'b12.ownerConsent' -Value $ownerConsent.Count
    }
    if ($null -ne $section.data.adminConsentWorkflowEnabled) {
        if ($section.data.adminConsentWorkflowEnabled -eq $true) { $evidence += Get-Message -Id 'b12.workflow.on' }
        else { $evidence += Get-Message -Id 'b12.workflow.off' }
    }
    else {
        $evidence += Get-Message -Id 'b12.workflow.notRead'
    }

    $closing = Get-Message -Id 'b12.closing'
    if ($selfConsent.Count -eq 0) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'Pass' -Evidence $evidence -Detail (Get-Message -Id 'b12.pass') -ToConfirm $closing
    }
    if (@($selfConsent | Where-Object { $_ -match '(?i)\.microsoft-user-default-legacy$' }).Count -gt 0) {
        return ConvertTo-CheckResult -Definition $Definition -Status 'Fail' -Evidence $evidence -Detail (Get-Message -Id 'b12.fail') -ToConfirm $closing
    }
    return ConvertTo-CheckResult -Definition $Definition -Status 'Warning' -Evidence $evidence -Detail (Get-Message -Id 'b12.warning') -ToConfirm $closing
}