# The Markdown report. It holds the same content as the HTML report, within what
# Markdown can do. Text from the tenant is escaped before it is written.

function Get-MarkdownRow {
    # One row of a table. With -Rule, the line under the head of a table.
    param([string[]]$Cell, [switch]$Rule)

    if ($Rule) { return ('| ' + (@($Cell | ForEach-Object { '---' }) -join ' | ') + ' |') }
    return ('| ' + ($Cell -join ' | ') + ' |')
}

function Get-MarkdownLabel {
    # 'Label: value', with the label from the table of strings. The value is
    # already escaped.
    param([string]$Id, [string]$Value)

    return (Get-Text -Id 'text.label' -Value (Get-Text -Id $Id), $Value)
}

function ConvertTo-MarkdownPermissionCell {
    # The permissions of one application in one table cell. A permission on the
    # tool's list of broad ones is in bold.
    param($Group, [switch]$Delegated, [switch]$NotRead)

    $parts = foreach ($entry in @(Get-ItemList $Group)) {
        $names = @(Get-ItemList $entry.Permissions)
        if ($Delegated) { $names = @(Get-ItemList $entry.Scopes) }
        $broad = @(Get-ItemList $entry.Broad | ForEach-Object { [string]$_ })
        $shown = @(
            foreach ($name in $names) {
                if ($broad -contains [string]$name) { "**$(ConvertTo-MarkdownText $name)**" } else { ConvertTo-MarkdownText $name }
            }
        )
        $text = Get-Text -Id 'text.label' -Value (ConvertTo-MarkdownName ([string]$entry.Resource)), (Get-TextJoin -Item $shown -Id 'list.comma')
        if ($Delegated) { $text = Get-Text -Id 'text.thenNote' -Value $text, (ConvertTo-MarkdownText (Get-ReportConsentText $entry)) }
        $text
    }
    if (@($parts).Count -eq 0) {
        if ($NotRead) { return (Get-Text -Id 'report.apps.notRead') }
        return (Get-Text -Id 'report.apps.none')
    }
    return (Get-TextJoin -Item @($parts) -Id 'list.semicolon')
}

function Get-MarkdownApplicationTable {
    param($Model)

    $lines = New-Object 'System.Collections.Generic.List[string]'
    $rows = @(Get-ItemList $Model.Applications)
    $withPermissions = @($rows | Where-Object { $_.HasPermissions -eq $true })
    $none = @($rows | Where-Object { $_.HasPermissions -ne $true })

    $lines.Add('')
    $lines.Add('### ' + (Get-Text -Id 'report.apps.heading'))
    $lines.Add('')
    $lines.Add((Get-Text -Id 'report.apps.intro'))
    $lines.Add('')
    $showSignIn = ($Model.SignInKnown -eq $true)
    if (-not $showSignIn -and $rows.Count -gt 0) {
        $lines.Add((Get-Text -Id 'report.apps.noSignIn' -Value (Get-Text -Id 'report.apps.check10')))
        $lines.Add('')
    }
    if ($withPermissions.Count -gt 0) {
        $head = @(
            Get-Text -Id 'report.apps.col.application'
            Get-Text -Id 'report.apps.col.shortId'
            Get-Text -Id 'report.apps.col.publisher'
            Get-Text -Id 'report.apps.col.appPermissions'
            Get-Text -Id 'report.apps.col.delegated'
        )
        if ($showSignIn) { $head += Get-Text -Id 'report.apps.col.lastSignIn' }
        $lines.Add((Get-MarkdownRow -Cell $head))
        $lines.Add((Get-MarkdownRow -Cell $head -Rule))
        foreach ($row in $withPermissions) {
            $name = [string]$row.Name
            $cell = ConvertTo-MarkdownName $name
            if ($name.Trim() -eq '') { $cell = ConvertTo-MarkdownText (Get-Text -Id 'app.noName') }
            # The note is a sentence. Inside brackets it loses its last full stop.
            # A result from an older version has the sentence only.
            $note = [string]$row.NoteShort
            if ([string]::IsNullOrWhiteSpace($note)) { $note = ([string]$row.Note).Trim().TrimEnd('.') }
            if (-not [string]::IsNullOrWhiteSpace($note)) { $cell = Get-Text -Id 'text.withNote' -Value $cell, (ConvertTo-MarkdownText $note) }
            $line = "| $cell | $(ConvertTo-MarkdownText ([string]$row.ShortId)) | $(ConvertTo-MarkdownText ([string]$row.Publisher)) | $(ConvertTo-MarkdownPermissionCell -Group $row.ApplicationPermissions -NotRead:($row.ApplicationPermissionsRead -eq $false)) | $(ConvertTo-MarkdownPermissionCell -Group $row.DelegatedPermissions -Delegated) |"
            if ($showSignIn) { $line = "$line $(ConvertTo-MarkdownText ([string]$row.SignInText)) |" }
            $lines.Add($line)
        }
        $lines.Add('')
    }
    if ($none.Count -gt 0) {
        $names = @($none | ForEach-Object { ConvertTo-MarkdownText (Get-AppLabel $_) })
        $lines.Add((Get-Text -Id 'text.label' -Value (Get-Text -Id 'report.apps.noPermissions' -Value $none.Count), (Get-TextJoin -Item $names -Id 'list.semicolon')))
    }
    if ($rows.Count -eq 0) {
        $lines.Add((Get-Text -Id 'report.apps.empty'))
    }
    return $lines.ToArray()
}

function Get-MarkdownCheckSection {
    param($Item, $Model)

    $lines = New-Object 'System.Collections.Generic.List[string]'
    $lines.Add('')
    $lines.Add('### ' + (Get-Text -Id 'text.numbered' -Value ([int]$Item.Number), (ConvertTo-MarkdownText $Item.Title)))
    $lines.Add('')
    $lines.Add('- ' + (Get-MarkdownLabel -Id 'report.col.status' -Value "**$(ConvertTo-MarkdownText (Get-ResultField $Item 'StatusLabel'))**"))
    if (-not [string]::IsNullOrWhiteSpace([string]$Item.ToConfirm)) {
        $lines.Add('- ' + (Get-MarkdownLabel -Id 'report.check.toConfirm' -Value (ConvertTo-MarkdownText ([string]$Item.ToConfirm))))
    }
    $finding = Get-ResultField $Item 'Finding'
    if (-not [string]::IsNullOrWhiteSpace($finding)) {
        $lines.Add('')
        $lines.Add((ConvertTo-MarkdownText $finding))
    }
    if (@('Fail', 'Warning') -contains [string]$Item.Status -and -not [string]::IsNullOrWhiteSpace([string]$Item.NextStep)) {
        $lines.Add('')
        $lines.Add((Get-MarkdownLabel -Id 'report.check.nextStep' -Value (ConvertTo-MarkdownText ([string]$Item.NextStep))))
    }
    $evidence = @(Get-ReportEvidence -Item $Item -Model $Model)
    if ($evidence.Count -gt 0) {
        $lines.Add('')
        $lines.Add((Get-Text -Id 'text.labelOnly' -Value (Get-Text -Id 'report.check.evidence')))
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
        $lines.Add((Get-Text -Id 'report.check.inTable'))
    }
    $lines.Add('')
    $lines.Add('- ' + (Get-MarkdownLabel -Id 'report.check.method' -Value (ConvertTo-MarkdownText (Get-ReportMethodText $Item))))
    if (-not [string]::IsNullOrWhiteSpace($Item.CisReference)) {
        $lines.Add('- ' + (Get-MarkdownLabel -Id 'report.check.cis' -Value (ConvertTo-MarkdownText (Get-ReportCisText -Reference ([string]$Item.CisReference)))))
    }
    if (-not [string]::IsNullOrWhiteSpace($Item.Licence)) {
        $lines.Add('- ' + (Get-MarkdownLabel -Id 'report.check.licence' -Value (ConvertTo-MarkdownText $Item.Licence)))
    }
    return $lines.ToArray()
}

function Get-MarkdownSignOffTable {
    param($Item)

    $lines = New-Object 'System.Collections.Generic.List[string]'
    $lines.Add('')
    $lines.Add('### ' + (Get-Text -Id 'report.signoff.heading'))
    $lines.Add('')
    $lines.Add((Get-Text -Id 'report.signoff.intro'))
    $lines.Add('')
    $lines.Add((Get-Text -Id 'report.signoff.print'))
    $lines.Add('')
    $head = @(
        Get-Text -Id 'report.col.check'
        Get-Text -Id 'report.col.status'
        Get-Text -Id 'report.col.whatToConfirm'
        Get-Text -Id 'report.col.confirmedBy'
        Get-Text -Id 'report.col.date'
        Get-Text -Id 'report.col.note'
    )
    $lines.Add((Get-MarkdownRow -Cell $head))
    $lines.Add((Get-MarkdownRow -Cell $head -Rule))
    foreach ($check in @(Get-ItemList $Item)) {
        $confirm = [string]$check.ToConfirm
        if ([string]::IsNullOrWhiteSpace($confirm)) { $confirm = [string]$check.Detail }
        $lines.Add("| $(Get-Text -Id 'text.numbered' -Value ([int]$check.Number), (ConvertTo-MarkdownText $check.Title)) | $(ConvertTo-MarkdownText (Get-ResultField $check 'StatusLabel')) | $(ConvertTo-MarkdownText $confirm) |  |  |  |")
    }
    return $lines.ToArray()
}

function ConvertTo-MarkdownReport {
    param($Snapshot, $Result)

    $model = Get-ReportModel -Snapshot $Snapshot -Result $Result
    $lines = New-Object 'System.Collections.Generic.List[string]'
    $lines.Add('# ' + (Get-Text -Id 'report.title'))
    $lines.Add('')
    $lines.Add((Get-Text -Id 'report.readOn' -Value (ConvertTo-NameValue -Text (ConvertTo-MarkdownText $model.TenantName)), (ConvertTo-MarkdownText $model.ReadAt)))
    $lines.Add('')
    # A few plain sentences for someone who reads no further.
    $lines.Add('## ' + (Get-Text -Id 'report.plain.heading'))
    $lines.Add('')
    foreach ($line in $model.PlainWords) {
        $lines.Add((ConvertTo-MarkdownText $line))
        $lines.Add('')
    }
    $lines.Add('**' + (Get-Text -Id 'report.privacy.store') + '**')
    $lines.Add('')
    $lines.Add((Get-Text -Id 'report.privacy.limits'))
    $lines.Add('')
    $lines.Add('## ' + (Get-Text -Id 'report.about.heading'))
    $lines.Add('')
    $lines.Add('- ' + (Get-MarkdownLabel -Id 'report.about.tenant' -Value (ConvertTo-MarkdownText $model.TenantName)))
    $lines.Add('- ' + (Get-MarkdownLabel -Id 'report.about.domain' -Value (ConvertTo-MarkdownLtr $model.DefaultDomain)))
    $lines.Add('- ' + (Get-MarkdownLabel -Id 'report.about.tenantId' -Value (ConvertTo-MarkdownLtr $model.TenantId)))
    $lines.Add('- ' + (Get-MarkdownLabel -Id 'report.about.readOn' -Value (ConvertTo-MarkdownText $model.ReadAt)))
    $readBy = ConvertTo-MarkdownLtr $model.SignedInAs
    if (-not [string]::IsNullOrWhiteSpace([string]$model.ReaderNote)) { $readBy = Get-Text -Id 'text.thenNote' -Value $readBy, (ConvertTo-MarkdownText ([string]$model.ReaderNote)) }
    $lines.Add('- ' + (Get-MarkdownLabel -Id 'report.about.readBy' -Value $readBy))
    $lines.Add('- ' + (Get-MarkdownLabel -Id 'report.about.tool' -Value (ConvertTo-MarkdownText $model.ToolLine)))
    $lines.Add('- ' + (Get-MarkdownLabel -Id 'report.about.options' -Value (@($model.Options | ForEach-Object { ConvertTo-MarkdownText $_ }) -join ' ')))
    $notRead = @(Get-ItemList $model.MissedSummary.NotRead)
    $outOfDate = @(Get-ItemList $model.MissedSummary.OutOfDate)
    if ($notRead.Count -gt 0) {
        $lines.Add('- ' + (Get-MarkdownLabel -Id 'report.about.notRead' -Value (Get-Text -Id 'text.fullStop' -Value (Get-TextJoin -Item @($notRead | ForEach-Object { ConvertTo-MarkdownText ([string]$_) }) -Id 'list.semicolon'))))
    }
    else {
        $lines.Add('- ' + (Get-MarkdownLabel -Id 'report.about.notRead' -Value (Get-Text -Id 'report.about.notRead.none')))
    }
    if ($outOfDate.Count -gt 0) {
        $lines.Add('- ' + (Get-MarkdownLabel -Id 'report.about.outOfDate' -Value (Get-Text -Id 'text.fullStop' -Value (Get-TextJoin -Item @($outOfDate | ForEach-Object { ConvertTo-MarkdownText ([string]$_) }) -Id 'list.semicolon'))))
    }
    $lines.Add('')
    $lines.Add('## ' + (Get-Text -Id 'report.summary.heading'))
    $lines.Add('')
    $lines.Add((ConvertTo-MarkdownText $model.Sentence))
    $lines.Add('')
    $head = @((Get-Text -Id 'report.col.status'), (Get-Text -Id 'report.col.checks'), (Get-Text -Id 'report.col.meaning'))
    $lines.Add((Get-MarkdownRow -Cell $head))
    $lines.Add((Get-MarkdownRow -Cell $head -Rule))
    foreach ($status in $script:StatusOrder) {
        $lines.Add("| $(Get-StatusLabel -Status $status) | $([int]$model.Counts[$status]) | $(Get-StatusMeaning -Status $status) |")
    }

    if ($model.FirstLook.Count -gt 0) {
        $lines.Add('')
        $lines.Add('## ' + (Get-Text -Id 'report.first.heading'))
        $lines.Add('')
        foreach ($item in $model.FirstLook) {
            $lines.Add("- **$(ConvertTo-MarkdownText (Get-AttentionHeadline -Item $item))** $(ConvertTo-MarkdownText (Get-ReportNextStep $item))")
        }
        if ($model.AlsoLook.Count -gt 0) {
            $lines.Add('')
            $lines.Add('### ' + (Get-Text -Id 'report.also.heading'))
            $lines.Add('')
            foreach ($item in $model.AlsoLook) {
                $lines.Add("- $(ConvertTo-MarkdownText (Get-AttentionHeadline -Item $item))")
            }
        }
    }
    elseif ($model.ByHand.Count -gt 0) {
        $lines.Add('')
        $lines.Add('## ' + (Get-Text -Id 'report.byHand.heading'))
        $lines.Add('')
        $lines.Add((Get-Text -Id 'report.byHand.intro'))
        $lines.Add('')
        foreach ($item in $model.ByHand) {
            $lines.Add('- ' + (Get-Text -Id 'text.numbered' -Value ([int]$item.Number), (ConvertTo-MarkdownText $item.Title)))
        }
    }

    if ($model.Missed.Count -gt 0) {
        $lines.Add('')
        $lines.Add('## ' + (Get-Text -Id 'report.missed.heading'))
        $lines.Add('')
        $lines.Add((Get-Text -Id 'report.missed.intro'))
        $lines.Add('')
        foreach ($part in $model.Missed) {
            $text = "**$(ConvertTo-MarkdownText ([string]$part.What))** $(ConvertTo-MarkdownText ([string]$part.Text))"
            if (-not [string]::IsNullOrWhiteSpace([string]$part.Remedy)) { $text = "$text **$(ConvertTo-MarkdownText ([string]$part.Remedy))**" }
            $numbers = @($part.Checks | ForEach-Object { [int]$_ } | Sort-Object -Unique)
            $lines.Add("- $text $(Get-Text -Id 'report.missed.affects' -Value (Get-TextList -Item $numbers) -Count $numbers.Count)")
        }
    }

    $lines.Add('')
    $lines.Add('## ' + (Get-Text -Id 'report.all.heading'))
    $lines.Add('')
    $head = @((Get-Text -Id 'report.col.check'), (Get-Text -Id 'report.col.status'), (Get-Text -Id 'report.col.title'))
    $lines.Add((Get-MarkdownRow -Cell $head))
    $lines.Add((Get-MarkdownRow -Cell $head -Rule))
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
            $lines.Add('## ' + (Get-Text -Id 'text.numbered' -Value ([string]$item.Group), (ConvertTo-MarkdownText $item.GroupTitle)))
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
    $lines.Add('## ' + (Get-Text -Id 'report.cis.heading'))
    $lines.Add('')
    $lines.Add((Get-Text -Id 'report.cis.text'))
    $lines.Add('')
    # Whose tool made the report. The same line ends the HTML report.
    $lines.Add('---')
    $lines.Add('')
    $lines.Add((Get-ReportFooterText))
    $lines.Add('')
    return ($lines.ToArray() -join "`n")
}