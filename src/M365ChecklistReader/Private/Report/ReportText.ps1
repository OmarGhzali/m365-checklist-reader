# Report writers. Text from the tenant, such as an application name, is escaped before it is written.

$script:StatusOrder = @('Fail', 'Warning', 'Error', 'NotAvailable', 'Manual', 'Pass')
$script:StatusMeaning = [ordered]@{
    Pass         = 'The part the tool can measure meets the check. Read the detail for what a person must still confirm.'
    Fail         = 'The tool found a setting that does not meet the check.'
    Warning      = 'The tool found something that needs a person to look at it.'
    Manual       = 'The tool cannot prove this. A person must check it. Any facts the tool could read are listed.'
    NotAvailable = 'The data could not be read, for example because of a missing permission or licence, or a skipped step.'
    Error        = 'The check could not be evaluated because of a fault. Please report it.'
}

function ConvertTo-MarkdownText {
    # Escapes characters that Markdown would treat as formatting.
    param([AllowNull()][AllowEmptyString()][string]$Text)

    if ([string]::IsNullOrEmpty($Text)) {
        return ''
    }
    $clean = ConvertTo-SafeText -Text $Text
    return [regex]::Replace($clean, '([\\`*_{}\[\]<>|#])', '\$1')
}

function ConvertTo-HtmlText {
    param([AllowNull()][AllowEmptyString()][string]$Text)

    if ([string]::IsNullOrEmpty($Text)) {
        return ''
    }
    return [System.Net.WebUtility]::HtmlEncode((ConvertTo-SafeText -Text $Text))
}

function Get-ReportMethodText {
    # How a check is checked, in one line. A manual check reads nothing.
    param($Item)

    if ([string]$Item.Automation -eq 'Manual') {
        return 'By a person. The tool reads nothing for this check, because the backup is outside the tenant.'
    }
    return "$($Item.Automation). $($Item.DataSource)"
}

function Get-ReportHeaderData {
    param($Snapshot, $Result)

    $counts = [ordered]@{}
    foreach ($status in $script:StatusOrder) {
        $counts[$status] = @($Result | Where-Object { $_.Status -eq $status }).Count
    }
    $tenantName = [string]$Snapshot.tenant.displayName
    if ([string]::IsNullOrWhiteSpace($tenantName)) { $tenantName = 'Unknown tenant' }
    return [pscustomobject]@{
        TenantName    = $tenantName
        TenantId      = [string]$Snapshot.tenant.id
        DefaultDomain = [string]$Snapshot.tenant.defaultDomain
        CollectedAt   = [string](ConvertTo-IsoText $Snapshot.collectedAt)
        ToolVersion   = [string]$Snapshot.tool.version
        Counts        = $counts
    }
}

function ConvertTo-MarkdownReport {
    param($Snapshot, $Result)

    $header = Get-ReportHeaderData -Snapshot $Snapshot -Result $Result
    $lines = New-Object 'System.Collections.Generic.List[string]'
    $lines.Add('# Microsoft 365 checklist report')
    $lines.Add('')
    $lines.Add("- Tenant: $(ConvertTo-MarkdownText $header.TenantName)")
    $lines.Add("- Tenant ID: $(ConvertTo-MarkdownText $header.TenantId)")
    $lines.Add("- Default domain: $(ConvertTo-MarkdownText $header.DefaultDomain)")
    $lines.Add("- Data read at (UTC): $(ConvertTo-MarkdownText $header.CollectedAt)")
    $lines.Add("- Tool: $(ConvertTo-MarkdownText $script:ToolName) $(ConvertTo-MarkdownText $header.ToolVersion)")
    $lines.Add('')
    $lines.Add('This report holds details of the tenant. Store it privately.')
    $lines.Add('')
    $lines.Add('A passing report does not mean that the tenant is secure. The checklist is a procedure, not a result. The tool reads settings at one moment. It cannot see everything, and it does not show whether someone has already got in.')
    $lines.Add('')
    $lines.Add('## Summary')
    $lines.Add('')
    $lines.Add('| Status | Checks | Meaning |')
    $lines.Add('| --- | --- | --- |')
    foreach ($status in $script:StatusOrder) {
        $lines.Add("| $(Get-StatusLabel $status) | $($header.Counts[$status]) | $($script:StatusMeaning[$status]) |")
    }
    $lines.Add('')
    $lines.Add('| Check | Status | Title |')
    $lines.Add('| --- | --- | --- |')
    foreach ($item in $Result) {
        $lines.Add("| $($item.Number) | $(ConvertTo-MarkdownText (Get-StatusLabel $item.Status)) | $(ConvertTo-MarkdownText $item.Title) |")
    }

    $currentGroup = ''
    foreach ($item in $Result) {
        if ($item.Group -ne $currentGroup) {
            $currentGroup = $item.Group
            $lines.Add('')
            $lines.Add("## $($item.Group). $(ConvertTo-MarkdownText $item.GroupTitle)")
        }
        $lines.Add('')
        $lines.Add("### $($item.Number). $(ConvertTo-MarkdownText $item.Title)")
        $lines.Add('')
        $lines.Add("- Status: **$(ConvertTo-MarkdownText (Get-StatusLabel $item.Status))**")
        $lines.Add("- How it is checked: $(ConvertTo-MarkdownText (Get-ReportMethodText $item))")
        if (-not [string]::IsNullOrWhiteSpace($item.CisReference)) {
            $lines.Add("- Related CIS reference: $(ConvertTo-MarkdownText $item.CisReference)")
        }
        if (-not [string]::IsNullOrWhiteSpace($item.Licence)) {
            $lines.Add("- Licence: $(ConvertTo-MarkdownText $item.Licence)")
        }
        $lines.Add('')
        $lines.Add((ConvertTo-MarkdownText $item.Detail))
        $evidence = @(Get-ItemList $item.Evidence)
        if ($evidence.Count -gt 0) {
            $lines.Add('')
            $lines.Add('Evidence:')
            $lines.Add('')
            foreach ($fact in $evidence) {
                $lines.Add("- $(ConvertTo-MarkdownText $fact)")
            }
        }
    }

    $lines.Add('')
    $lines.Add('## About the CIS references')
    $lines.Add('')
    $lines.Add('CIS numbers refer to the CIS Microsoft 365 Foundations Benchmark. They are related references, not a full mapping. A related number does not mean that a check meets the whole recommendation. Numbers can change between versions of the benchmark.')
    $lines.Add('')
    return ($lines.ToArray() -join "`n")
}

function ConvertTo-HtmlReport {
    # A single HTML file. No scripts, and nothing loaded from outside the file.
    param($Snapshot, $Result)

    $header = Get-ReportHeaderData -Snapshot $Snapshot -Result $Result
    $html = New-Object 'System.Collections.Generic.List[string]'
    $html.Add('<!DOCTYPE html>')
    $html.Add('<html lang="en-GB">')
    $html.Add('<head>')
    $html.Add('<meta charset="utf-8">')
    $html.Add('<meta name="viewport" content="width=device-width, initial-scale=1">')
    $html.Add('<meta name="robots" content="noindex">')
    $html.Add("<title>Microsoft 365 checklist report: $(ConvertTo-HtmlText $header.TenantName)</title>")
    $html.Add('<style>')
    $html.Add('body{font-family:Segoe UI,Arial,sans-serif;line-height:1.5;color:#1b1b1b;background:#fff;max-width:60rem;margin:2rem auto;padding:0 1rem}')
    $html.Add('h1,h2,h3{line-height:1.25}h2{margin-top:2.5rem;border-bottom:1px solid #ccc;padding-bottom:.3rem}')
    $html.Add('table{border-collapse:collapse;width:100%}th,td{border:1px solid #ccc;padding:.4rem .6rem;text-align:left;vertical-align:top}th{background:#f2f2f2}')
    $html.Add('.status{display:inline-block;padding:.1rem .5rem;border:1px solid #555;border-radius:.2rem;font-weight:600}')
    $html.Add('.Pass{background:#e3f4e3}.Fail{background:#fbdcdc}.Warning{background:#fff1cc}.Manual{background:#e3ecfb}.NotAvailable{background:#ececec}.Error{background:#f3d9f5}')
    $html.Add('.notice{border:1px solid #555;padding:.6rem 1rem;background:#f8f8f8}')
    $html.Add('</style>')
    $html.Add('</head>')
    $html.Add('<body>')
    $html.Add('<h1>Microsoft 365 checklist report</h1>')
    $html.Add('<ul>')
    $html.Add("<li>Tenant: $(ConvertTo-HtmlText $header.TenantName)</li>")
    $html.Add("<li>Tenant ID: $(ConvertTo-HtmlText $header.TenantId)</li>")
    $html.Add("<li>Default domain: $(ConvertTo-HtmlText $header.DefaultDomain)</li>")
    $html.Add("<li>Data read at (UTC): $(ConvertTo-HtmlText $header.CollectedAt)</li>")
    $html.Add("<li>Tool: $(ConvertTo-HtmlText $script:ToolName) $(ConvertTo-HtmlText $header.ToolVersion)</li>")
    $html.Add('</ul>')
    $html.Add('<div class="notice"><p>This report holds details of the tenant. Store it privately.</p>')
    $html.Add('<p>A passing report does not mean that the tenant is secure. The checklist is a procedure, not a result. The tool reads settings at one moment. It cannot see everything, and it does not show whether someone has already got in.</p></div>')
    $html.Add('<h2>Summary</h2>')
    $html.Add('<table><thead><tr><th scope="col">Status</th><th scope="col">Checks</th><th scope="col">Meaning</th></tr></thead><tbody>')
    foreach ($status in $script:StatusOrder) {
        $html.Add("<tr><td><span class=""status $status"">$(ConvertTo-HtmlText (Get-StatusLabel $status))</span></td><td>$($header.Counts[$status])</td><td>$(ConvertTo-HtmlText $script:StatusMeaning[$status])</td></tr>")
    }
    $html.Add('</tbody></table>')
    $html.Add('<table><thead><tr><th scope="col">Check</th><th scope="col">Status</th><th scope="col">Title</th></tr></thead><tbody>')
    foreach ($item in $Result) {
        $html.Add("<tr><td>$([int]$item.Number)</td><td><span class=""status $(ConvertTo-HtmlText $item.Status)"">$(ConvertTo-HtmlText (Get-StatusLabel $item.Status))</span></td><td>$(ConvertTo-HtmlText $item.Title)</td></tr>")
    }
    $html.Add('</tbody></table>')

    $currentGroup = ''
    foreach ($item in $Result) {
        if ($item.Group -ne $currentGroup) {
            $currentGroup = $item.Group
            $html.Add("<h2>$(ConvertTo-HtmlText $item.Group). $(ConvertTo-HtmlText $item.GroupTitle)</h2>")
        }
        $html.Add("<h3>$($item.Number). $(ConvertTo-HtmlText $item.Title)</h3>")
        $html.Add("<p><span class=""status $(ConvertTo-HtmlText $item.Status)"">$(ConvertTo-HtmlText (Get-StatusLabel $item.Status))</span></p>")
        $html.Add('<ul>')
        $html.Add("<li>How it is checked: $(ConvertTo-HtmlText (Get-ReportMethodText $item))</li>")
        if (-not [string]::IsNullOrWhiteSpace($item.CisReference)) {
            $html.Add("<li>Related CIS reference: $(ConvertTo-HtmlText $item.CisReference)</li>")
        }
        if (-not [string]::IsNullOrWhiteSpace($item.Licence)) {
            $html.Add("<li>Licence: $(ConvertTo-HtmlText $item.Licence)</li>")
        }
        $html.Add('</ul>')
        $html.Add("<p>$(ConvertTo-HtmlText $item.Detail)</p>")
        $evidence = @(Get-ItemList $item.Evidence)
        if ($evidence.Count -gt 0) {
            $html.Add('<p>Evidence:</p>')
            $html.Add('<ul>')
            foreach ($fact in $evidence) {
                $html.Add("<li>$(ConvertTo-HtmlText $fact)</li>")
            }
            $html.Add('</ul>')
        }
    }

    $html.Add('<h2>About the CIS references</h2>')
    $html.Add('<p>CIS numbers refer to the CIS Microsoft 365 Foundations Benchmark. They are related references, not a full mapping. A related number does not mean that a check meets the whole recommendation. Numbers can change between versions of the benchmark.</p>')
    $html.Add('</body>')
    $html.Add('</html>')
    return ($html.ToArray() -join "`n")
}
