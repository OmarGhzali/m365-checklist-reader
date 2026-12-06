# The Markdown report. It holds the same content as the HTML report, within what
# Markdown can do. Text from the tenant is escaped before it is written.

function ConvertTo-MarkdownPermissionCell {
    # The permissions of one application in one table cell. A permission on the
    # tool's list of broad ones is in bold.
    param($Group, [switch]$Delegated)

    $parts = foreach ($entry in @(Get-ItemList $Group)) {
        $names = @(Get-ItemList $entry.Permissions)
        if ($Delegated) { $names = @(Get-ItemList $entry.Scopes) }
        $broad = @(Get-ItemList $entry.Broad | ForEach-Object { [string]$_ })
        $shown = @(
            foreach ($name in $names) {
                if ($broad -contains [string]$name) { "**$(ConvertTo-MarkdownText $name)**" } else { ConvertTo-MarkdownText $name }
            }
        )
        $text = "$(ConvertTo-MarkdownText ([string]$entry.Resource)): $($shown -join ', ')"
        if ($Delegated) { $text = "$text. Consented by $(ConvertTo-MarkdownText (Get-ReportConsentText $entry))" }
        $text
    }
    if (@($parts).Count -eq 0) {
        return 'None'
    }
    return (@($parts) -join '; ')
}

function Get-MarkdownApplicationTable {
    param($Model)

    $lines = New-Object 'System.Collections.Generic.List[string]'
    $rows = @(Get-ItemList $Model.Applications)
    $withPermissions = @($rows | Where-Object { $_.HasPermissions -eq $true })
    $none = @($rows | Where-Object { $_.HasPermissions -ne $true })

    $lines.Add('')
    $lines.Add('### Applications in this tenant')
    $lines.Add('')
    $lines.Add('Checks 9, 10 and 11 all use this table. Applications with broad access across the tenant and no recent sign-in come first. A permission in bold is on the tool''s list of broad permissions. The short ID is the start of the application ID. It tells two applications with one name apart.')
    $lines.Add('')
    $showSignIn = ($Model.SignInKnown -eq $true)
    if (-not $showSignIn -and $rows.Count -gt 0) {
        $lines.Add('The last sign-in of each application is not shown, because the sign-in activity report could not be used. Check 10 says why.')
        $lines.Add('')
    }
    if ($withPermissions.Count -gt 0) {
        $head = '| Application | Short ID | Publisher | Application permissions | Delegated permissions, and who consented |'
        $rule = '| --- | --- | --- | --- | --- |'
        if ($showSignIn) {
            $head = "$head Last sign-in |"
            $rule = "$rule --- |"
        }
        $lines.Add($head)
        $lines.Add($rule)
        foreach ($row in $withPermissions) {
            $name = [string]$row.Name
            if ($name.Trim() -eq '') { $name = 'An application with no name' }
            $cell = ConvertTo-MarkdownText $name
            # The note is a sentence. Inside brackets it loses its last full stop.
            if (-not [string]::IsNullOrWhiteSpace([string]$row.Note)) { $cell = "$cell ($(ConvertTo-MarkdownText (([string]$row.Note).Trim().TrimEnd('.'))))" }
            $line = "| $cell | $(ConvertTo-MarkdownText ([string]$row.ShortId)) | $(ConvertTo-MarkdownText ([string]$row.Publisher)) | $(ConvertTo-MarkdownPermissionCell -Group $row.ApplicationPermissions) | $(ConvertTo-MarkdownPermissionCell -Group $row.DelegatedPermissions -Delegated) |"
            if ($showSignIn) { $line = "$line $(ConvertTo-MarkdownText ([string]$row.SignInText)) |" }
            $lines.Add($line)
        }
        $lines.Add('')
    }
    if ($none.Count -gt 0) {
        $names = @($none | ForEach-Object { ConvertTo-MarkdownText (Get-AppLabel $_) })
        $lines.Add("No permissions granted ($($none.Count)): $($names -join '; ')")
    }
    if ($rows.Count -eq 0) {
        $lines.Add('No applications were listed.')
    }
    return $lines.ToArray()
}

function Get-MarkdownCheckSection {
    param($Item, $Model)

    $lines = New-Object 'System.Collections.Generic.List[string]'
    $lines.Add('')
    $lines.Add("### $([int]$Item.Number). $(ConvertTo-MarkdownText $Item.Title)")
    $lines.Add('')
    $lines.Add("- Status: **$(ConvertTo-MarkdownText (Get-ResultField $Item 'StatusLabel'))**")
    if (-not [string]::IsNullOrWhiteSpace([string]$Item.ToConfirm)) {
        $lines.Add("- Still to confirm: $(ConvertTo-MarkdownText ([string]$Item.ToConfirm))")
    }
    $finding = Get-ResultField $Item 'Finding'
    if (-not [string]::IsNullOrWhiteSpace($finding)) {
        $lines.Add('')
        $lines.Add((ConvertTo-MarkdownText $finding))
    }
    if (@('Fail', 'Warning') -contains [string]$Item.Status -and -not [string]::IsNullOrWhiteSpace([string]$Item.NextStep)) {
        $lines.Add('')
        $lines.Add("Next step: $(ConvertTo-MarkdownText ([string]$Item.NextStep))")
    }
    $evidence = @(Get-ReportEvidence -Item $Item -Model $Model)
    if ($evidence.Count -gt 0) {
        $lines.Add('')
        $lines.Add('Evidence:')
        $lines.Add('')
        foreach ($fact in @(Get-EvidenceTree -Evidence $evidence)) {
            $lines.Add("- $(ConvertTo-MarkdownText $fact.Text)")
            # The lines that belong to a count are a list of their own under it.
            foreach ($inner in @($fact.Items)) {
                $lines.Add("  - $(ConvertTo-MarkdownText $inner)")
            }
        }
    }
    if (Test-ReportUsesTable -Item $Item -Model $Model) {
        $lines.Add('')
        $lines.Add('Each application is in the table "Applications in this tenant".')
    }
    $lines.Add('')
    $lines.Add("- How it is checked: $(ConvertTo-MarkdownText (Get-ReportMethodText $Item))")
    if (-not [string]::IsNullOrWhiteSpace($Item.CisReference)) {
        $lines.Add("- Related CIS reference: $(ConvertTo-MarkdownText $Item.CisReference)")
    }
    if (-not [string]::IsNullOrWhiteSpace($Item.Licence)) {
        $lines.Add("- Licence: $(ConvertTo-MarkdownText $Item.Licence)")
    }
    return $lines.ToArray()
}

function Get-MarkdownSignOffTable {
    param($Item)

    $lines = New-Object 'System.Collections.Generic.List[string]'
    $lines.Add('')
    $lines.Add('### Sign-off')
    $lines.Add('')
    $lines.Add('The tool reads nothing for these checks, because the backup is outside the tenant. A person confirms each one and writes down who, when and what they saw.')
    $lines.Add('')
    $lines.Add('To sign this table on paper, print the HTML report, report.html. It prints the table with room to write in.')
    $lines.Add('')
    $lines.Add('| Check | Status | What to confirm | Confirmed by | Date | Note |')
    $lines.Add('| --- | --- | --- | --- | --- | --- |')
    foreach ($check in @(Get-ItemList $Item)) {
        $confirm = [string]$check.ToConfirm
        if ([string]::IsNullOrWhiteSpace($confirm)) { $confirm = [string]$check.Detail }
        $lines.Add("| $([int]$check.Number). $(ConvertTo-MarkdownText $check.Title) | $(ConvertTo-MarkdownText (Get-ResultField $check 'StatusLabel')) | $(ConvertTo-MarkdownText $confirm) |  |  |  |")
    }
    return $lines.ToArray()
}

function ConvertTo-MarkdownReport {
    param($Snapshot, $Result)

    $model = Get-ReportModel -Snapshot $Snapshot -Result $Result
    $lines = New-Object 'System.Collections.Generic.List[string]'
    $lines.Add('# Microsoft 365 checklist report')
    $lines.Add('')
    $lines.Add("$(ConvertTo-MarkdownText $model.TenantName). Read on $(ConvertTo-MarkdownText $model.ReadAt).")
    $lines.Add('')
    # A few plain sentences for someone who reads no further.
    $lines.Add('## In plain words')
    $lines.Add('')
    foreach ($line in $model.PlainWords) {
        $lines.Add((ConvertTo-MarkdownText $line))
        $lines.Add('')
    }
    $lines.Add('**This report holds details of the tenant. Store it privately.**')
    $lines.Add('')
    $lines.Add('A passing report does not mean that the tenant is secure. The checklist is a procedure, not a result. The tool reads settings at one moment. It cannot see everything, and it does not show whether someone has already got in.')
    $lines.Add('')
    $lines.Add('## About this read')
    $lines.Add('')
    $lines.Add("- Tenant: $(ConvertTo-MarkdownText $model.TenantName)")
    $lines.Add("- Default domain: $(ConvertTo-MarkdownText $model.DefaultDomain)")
    $lines.Add("- Tenant ID: $(ConvertTo-MarkdownText $model.TenantId)")
    $lines.Add("- Data read on: $(ConvertTo-MarkdownText $model.ReadAt)")
    $readBy = "- Read by: $(ConvertTo-MarkdownText $model.SignedInAs)"
    if (-not [string]::IsNullOrWhiteSpace([string]$model.ReaderNote)) { $readBy = "$readBy. $(ConvertTo-MarkdownText ([string]$model.ReaderNote))" }
    $lines.Add($readBy)
    $lines.Add("- Tool: $(ConvertTo-MarkdownText $model.ToolLine)")
    $lines.Add("- Options: $(@($model.Options | ForEach-Object { ConvertTo-MarkdownText $_ }) -join ' ')")
    $notRead = @(Get-ItemList $model.MissedSummary.NotRead)
    $outOfDate = @(Get-ItemList $model.MissedSummary.OutOfDate)
    if ($notRead.Count -gt 0) {
        $lines.Add("- Steps not read: $(@($notRead | ForEach-Object { ConvertTo-MarkdownText ([string]$_) }) -join '; ').")
    }
    else {
        $lines.Add('- Steps not read: None. Every step was read.')
    }
    if ($outOfDate.Count -gt 0) {
        $lines.Add("- Out of date: $(@($outOfDate | ForEach-Object { ConvertTo-MarkdownText ([string]$_) }) -join '; ').")
    }
    $lines.Add('')
    $lines.Add('## Summary')
    $lines.Add('')
    $lines.Add((ConvertTo-MarkdownText $model.Sentence))
    $lines.Add('')
    $lines.Add('| Status | Checks | Meaning |')
    $lines.Add('| --- | --- | --- |')
    foreach ($status in $script:StatusOrder) {
        $lines.Add("| $(Get-StatusLabel $status) | $([int]$model.Counts[$status]) | $($script:StatusMeaning[$status]) |")
    }

    if ($model.FirstLook.Count -gt 0) {
        $lines.Add('')
        $lines.Add('## What to look at first')
        $lines.Add('')
        foreach ($item in $model.FirstLook) {
            $lines.Add("- **$(ConvertTo-MarkdownText (Get-AttentionHeadline -Item $item))** $(ConvertTo-MarkdownText (Get-ReportNextStep $item))")
        }
        if ($model.AlsoLook.Count -gt 0) {
            $lines.Add('')
            $lines.Add('### Also needs attention')
            $lines.Add('')
            foreach ($item in $model.AlsoLook) {
                $lines.Add("- $(ConvertTo-MarkdownText (Get-AttentionHeadline -Item $item))")
            }
        }
    }
    elseif ($model.ByHand.Count -gt 0) {
        $lines.Add('')
        $lines.Add('## Still to do by hand')
        $lines.Add('')
        $lines.Add('The tool cannot prove these. A person confirms each one. The detail of each check says what to confirm.')
        $lines.Add('')
        foreach ($item in $model.ByHand) {
            $lines.Add("- $([int]$item.Number). $(ConvertTo-MarkdownText $item.Title)")
        }
    }

    if ($model.Missed.Count -gt 0) {
        $lines.Add('')
        $lines.Add('## Parts of the read that were missed')
        $lines.Add('')
        $lines.Add('The report is not complete. These parts were not read, so the checks named here are missing or say less than they could.')
        $lines.Add('')
        foreach ($part in $model.Missed) {
            $text = "**$(ConvertTo-MarkdownText ([string]$part.What))** $(ConvertTo-MarkdownText ([string]$part.Text))"
            if (-not [string]::IsNullOrWhiteSpace([string]$part.Remedy)) { $text = "$text **$(ConvertTo-MarkdownText ([string]$part.Remedy))**" }
            $lines.Add("- $text This affects $(Get-CheckListText -Number $part.Checks).")
        }
    }

    $lines.Add('')
    $lines.Add('## All 24 checks')
    $lines.Add('')
    $lines.Add('| Check | Status | Title |')
    $lines.Add('| --- | --- | --- |')
    foreach ($item in $model.Results) {
        $lines.Add("| $([int]$item.Number) | $(ConvertTo-MarkdownText (Get-ResultField $item 'StatusLabel')) | $(ConvertTo-MarkdownText $item.Title) |")
    }

    $currentGroup = ''
    $manual = @()
    foreach ($item in $model.Results) {
        if ($item.Group -ne $currentGroup) {
            if ($manual.Count -gt 0) {
                foreach ($line in @(Get-MarkdownSignOffTable -Item $manual)) { $lines.Add($line) }
                $manual = @()
            }
            $currentGroup = $item.Group
            $lines.Add('')
            $lines.Add("## $($item.Group). $(ConvertTo-MarkdownText $item.GroupTitle)")
        }
        if ([string]$item.Automation -eq 'Manual') {
            $manual += $item
            continue
        }
        foreach ($line in @(Get-MarkdownCheckSection -Item $item -Model $model)) { $lines.Add($line) }
        if ($null -ne $model.TableOwner -and [string]$item.Id -eq [string]$model.TableOwner.Id) {
            foreach ($line in @(Get-MarkdownApplicationTable -Model $model)) { $lines.Add($line) }
        }
    }
    if ($manual.Count -gt 0) {
        foreach ($line in @(Get-MarkdownSignOffTable -Item $manual)) { $lines.Add($line) }
    }

    $lines.Add('')
    $lines.Add('## About the CIS references')
    $lines.Add('')
    $lines.Add('CIS numbers refer to the CIS Microsoft 365 Foundations Benchmark. They are related references, not a full mapping. A related number does not mean that a check meets the whole recommendation. Numbers can change between versions of the benchmark.')
    $lines.Add('')
    # Whose tool made the report. The same line ends the HTML report.
    $lines.Add('---')
    $lines.Add('')
    $lines.Add((Get-ReportFooterText))
    $lines.Add('')
    return ($lines.ToArray() -join "`n")
}