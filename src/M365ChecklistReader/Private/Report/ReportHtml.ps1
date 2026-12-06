# The HTML report. One file. No scripts, and nothing loaded from outside the file.
# Every piece of text goes through ConvertTo-HtmlText before it is written. The only
# links are to places inside the file, and their targets are built from check
# numbers and fixed words, never from text that came from the tenant.

function Get-ReportStyleSheet {
    # The style sheet. Every screen colour comes from the palette that the app window uses.
    param()

    $p = Get-ColourPalette
    $paper = $p['Brush.Paper']
    $raised = $p['Brush.Raised']
    $ink = $p['Brush.Ink']
    $muted = $p['Brush.InkMuted']
    $rule = $p['Brush.Rule']
    $primary = $p['Brush.Primary']
    $deep = $p['Brush.PrimaryDeep']
    $focus = $p['Brush.Focus']

    # The same language as the app window: its two fonts with Segoe UI to fall back
    # on, groups with a hairline and a corner of 12, tags with a corner of 6, large
    # numerals for the counts, and hairlines in place of heavy table borders.
    $text = '"Segoe UI Variable Text","Segoe UI",system-ui,Arial,sans-serif'
    $display = '"Segoe UI Variable Display","Segoe UI",system-ui,Arial,sans-serif'

    $css = New-Object 'System.Collections.Generic.List[string]'
    $css.Add('*{box-sizing:border-box}')
    $css.Add("body{margin:0;background:$paper;color:$ink;font-family:$text;font-size:1rem;line-height:1.5}")
    $css.Add('main{max-width:64rem;margin:0 auto;padding:2rem 1.5rem 1.5rem}')
    $css.Add("h1,h2,p.headline,ul.counts strong{font-family:$display}")
    $css.Add('h1{font-size:2rem;line-height:1.15;margin:0 0 .25rem;font-weight:600}')
    $css.Add('h2{font-size:1.375rem;line-height:1.25;margin:2.5rem 0 .75rem;font-weight:600}')
    $css.Add('section.card h2{font-size:1.25rem;margin-top:0}')
    $css.Add('h3{font-size:1.0625rem;line-height:1.35;margin:0 0 .5rem;font-weight:600}')
    $css.Add("h4{font-size:.875rem;line-height:1.35;margin:1rem 0 .25rem;font-weight:600;color:$muted}")
    $css.Add('p{margin:.4rem 0}')
    $css.Add("a{color:$deep;text-decoration:underline;text-underline-offset:2px}")
    $css.Add("a:hover{color:$primary}")
    $css.Add("a:focus-visible{outline:2px solid $focus;outline-offset:2px;border-radius:4px}")
    $css.Add("article:target,section:target,tr:target{outline:2px solid $focus;outline-offset:2px}")
    $css.Add("header.top p{color:$muted;margin:0 0 1.25rem}")
    $css.Add("section.card,article.check{background:$raised;border:1px solid $rule;border-radius:12px;padding:1.25rem 1.5rem;margin:1rem 0}")
    $css.Add('article.check{scroll-margin-top:1rem}')
    $css.Add('section.plain p{margin:.5rem 0;font-size:1.0625rem}')
    $css.Add('section.plain p:first-of-type{font-weight:600}')
    $css.Add("section.notice{border-left:4px solid $primary}")
    $css.Add('dl.facts{display:grid;grid-template-columns:max-content 1fr;gap:.35rem 1.5rem;margin:0}')
    $css.Add("dl.facts dt{color:$muted}")
    $css.Add('dl.facts dd{margin:0;overflow-wrap:anywhere}')
    $css.Add('p.headline{font-size:1.25rem;line-height:1.3;font-weight:600;margin:0 0 1rem}')
    $css.Add('ul.counts{display:grid;grid-template-columns:repeat(auto-fit,minmax(9rem,1fr));gap:.5rem;margin:0;padding:0;list-style:none}')
    $css.Add("ul.counts li{display:flex;flex-direction:column;align-items:flex-start;gap:.25rem;border:1px solid $rule;border-radius:8px;padding:.5rem .75rem .65rem;background:$paper}")
    $css.Add('ul.counts strong{font-size:1.75rem;line-height:1.1;font-weight:600}')
    $css.Add('ul.first{margin:.5rem 0 0;padding:0;list-style:none}')
    $css.Add("ul.first li{padding:.6rem 0;border-top:1px solid $rule}")
    $css.Add('ul.first li:first-child{border-top:0}')
    $css.Add('ul.first span.tag{margin-right:.5rem}')
    $css.Add('ul.first p{margin:.2rem 0 0}')
    $css.Add('h3.also{margin:1.25rem 0 0}')
    $css.Add("caption{caption-side:top;text-align:left;padding:.5rem .75rem;font-size:.875rem;color:$muted}")
    $css.Add('ul.evidence ul{margin:.15rem 0 .3rem;padding-left:1.25rem}')
    $css.Add('span.tag{display:inline-flex;align-items:center;gap:.35rem;padding:.1rem .55rem .15rem .5rem;border:1px solid currentColor;border-radius:6px;font-weight:600;font-size:.875rem;vertical-align:middle;white-space:nowrap}')
    $css.Add('span.tag svg{flex:none;fill:currentColor}')
    foreach ($status in $script:StatusOrder) {
        $css.Add("span.s-$status{color:$($p["Brush.Status.$status"]);background:$($p["Brush.Tint.$status"])}")
    }
    $css.Add('span.label{font-weight:600}')
    # A table sits in a rounded frame. Inside it there are hairlines only.
    $css.Add("div.wide{overflow-x:auto;margin:.75rem 0;border:1px solid $rule;border-radius:8px;background:$raised}")
    $css.Add('table{border-collapse:collapse;width:100%}')
    $css.Add("th,td{border:0;border-top:1px solid $rule;padding:.5rem .75rem;text-align:left;vertical-align:top}")
    $css.Add("th+th,th+td,td+td{border-left:1px solid $rule}")
    $css.Add('thead th{border-top:0;font-size:.875rem}')
    $css.Add("thead th{background:$paper;font-weight:600}")
    $css.Add('tbody th{font-weight:600}')
    $css.Add('tbody th span.tag{margin-top:.3rem}')
    $css.Add('td.num,th.num{text-align:right;white-space:nowrap}')
    $css.Add('td.status{white-space:nowrap}')
    $css.Add('div.status-line{display:flex;flex-wrap:wrap;align-items:baseline;gap:.5rem .75rem;margin:.25rem 0 .5rem}')
    $css.Add('div.status-line p{flex:1 1 22rem;margin:0}')
    $css.Add('ul.evidence{margin:.25rem 0 0;padding-left:1.25rem}')
    $css.Add('ul.evidence li{overflow-wrap:anywhere;margin:.15rem 0}')
    $css.Add("ul.meta{color:$muted;font-size:.875rem;margin:.9rem 0 0;padding:.75rem 0 0;border-top:1px solid $rule;list-style:none}")
    $css.Add('p.back{font-size:.875rem;margin:.75rem 0 0}')
    $css.Add("p.small,span.small{color:$muted;font-size:.875rem}")
    # The application table has fixed column widths, so that a long permission name
    # wraps inside its own column and does not squeeze the others.
    $css.Add('table.apps{table-layout:fixed;min-width:52rem}')
    $css.Add('table.apps thead th:nth-child(1){width:17%}')
    $css.Add('table.apps thead th:nth-child(2){width:10%}')
    $css.Add('table.apps thead th:nth-child(3){width:12%}')
    $css.Add('table.apps thead th:nth-child(4){width:24%}')
    $css.Add('table.apps thead th:nth-child(6){width:11%}')
    $css.Add('table.apps th,table.apps td{font-size:.875rem;overflow-wrap:anywhere}')
    $css.Add('table.apps th span.small{font-weight:400;font-size:inherit}')
    $css.Add('table.apps td p{margin:0 0 .3rem}')
    $css.Add('table.signoff td.fill{min-width:7rem;height:3.5rem}')
    # Whose tool made the report: the mark of Nexa Core Security, drawn as paths, and one line.
    $css.Add("footer.foot{max-width:64rem;margin:0 auto;padding:.5rem 1.5rem 3rem;display:flex;align-items:center;gap:.6rem;color:$muted;font-size:.875rem}")
    $css.Add('footer.foot svg{flex:none}')
    $css.Add('footer.foot p{margin:0}')
    $css.Add("path.mark-n{fill:$ink}")
    $css.Add("path.mark-core{fill:$primary}")
    # Print. Black on white. A status is told by its shape and its words, so it reads
    # the same without colour. Tables are never clipped: a wide table wraps its text.
    $css.Add('@page{margin:15mm}')
    $css.Add('@media print{')
    $css.Add('body{background:#fff;color:#000;font-size:10pt}')
    $css.Add('main{max-width:none;padding:0}')
    $css.Add('section.card,article.check,ul.counts li,div.wide,table,th{background:#fff;border-color:#000}')
    $css.Add('ul.meta,ul.first li{border-color:#000}')
    $css.Add('span.tag{background:#fff;color:#000}')
    $css.Add('a{color:#000;text-decoration:none}')
    $css.Add('p.back{display:none}')
    $css.Add('header.top p,dl.facts dt,ul.meta,p.small,span.small,h4,caption,footer.foot{color:#000}')
    $css.Add('path.mark-n,path.mark-core{fill:#000}')
    $css.Add('footer.foot{max-width:none;padding:1rem 0 0}')
    $css.Add('h2,h3,h4,div.status-line{break-after:avoid;page-break-after:avoid}')
    $css.Add('tr,li,dl.facts,section.notice,div.status-line,footer.foot{break-inside:avoid;page-break-inside:avoid}')
    $css.Add('thead{display:table-header-group}')
    $css.Add('div.wide{overflow:visible}')
    $css.Add('th,td{border-color:#000;overflow-wrap:anywhere;word-break:break-word}')
    $css.Add('table{font-size:9pt}')
    $css.Add('table.apps{min-width:0}')
    $css.Add('table.apps th,table.apps td{font-size:8pt;padding:.25rem .35rem}')
    $css.Add('table.signoff td.fill{height:1.6cm}')
    $css.Add('section.signoff{break-before:page;page-break-before:always}')
    $css.Add('article:target,section:target,tr:target{outline:none}')
    $css.Add('}')
    return ($css.ToArray() -join "`n")
}

function Get-ReportStatusTag {
    # A status as a shape and words. The shape is inline SVG, hidden from screen
    # readers, because the words beside it say the same thing.
    param([string]$Status, [string]$Label)

    $class = 'NotAvailable'
    if ($script:StatusOrder -contains $Status) { $class = $Status }
    if ([string]::IsNullOrWhiteSpace($Label)) { $Label = Get-StatusLabel -Status $Status }
    $path = Get-ShapePath -Name (Get-StatusShapeName -Status $Status)
    $fill = ''
    if ($path.StartsWith('F0 ')) {
        $path = $path.Substring(3)
        $fill = ' fill-rule="evenodd"'
    }
    return "<span class=""tag s-$class""><svg viewBox=""0 0 16 16"" width=""14"" height=""14"" aria-hidden=""true"" focusable=""false""><path d=""$path""$fill /></svg>$(ConvertTo-HtmlText $Label)</span>"
}

function Get-ReportFooterHtml {
    # The last thing in the report: whose tool made it. The mark is inline SVG, hidden
    # from screen readers, because the words beside it say the same thing. Fixed text only.
    param()

    $letter = 'M40,40 L84,40 L84,216 L40,216 Z M172,40 L216,40 L216,216 L172,216 Z M40,40 L88,40 L122.91,88 L74.91,88 Z M216,216 L168,216 L133.09,168 L181.09,168 Z'
    $core = 'M100,100 L156,100 L156,156 L100,156 Z'
    $mark = "<svg viewBox=""0 0 256 256"" width=""20"" height=""20"" aria-hidden=""true"" focusable=""false""><path class=""mark-n"" d=""$letter"" /><path class=""mark-core"" d=""$core"" /></svg>"
    return "<footer class=""foot"">$mark<p>$(ConvertTo-HtmlText (Get-ReportFooterText))</p></footer>"
}

function Get-ReportCheckAnchor {
    # The name of the place in the file where a check is. Built from the number only.
    param($Item)
    return "check-$([int]$Item.Number)"
}

function ConvertTo-HtmlPermissionCell {
    # The permissions of one application, one paragraph per resource. A permission on
    # the tool's list of broad ones is in bold.
    param($Group, [switch]$Delegated)

    $parts = foreach ($entry in @(Get-ItemList $Group)) {
        $names = @(Get-ItemList $entry.Permissions)
        if ($Delegated) { $names = @(Get-ItemList $entry.Scopes) }
        $broad = @(Get-ItemList $entry.Broad | ForEach-Object { [string]$_ })
        $shown = @(
            foreach ($name in $names) {
                if ($broad -contains [string]$name) { "<strong>$(ConvertTo-HtmlText $name)</strong>" } else { ConvertTo-HtmlText $name }
            }
        )
        $lead = ConvertTo-HtmlText ([string]$entry.Resource)
        $after = ''
        if ($Delegated) { $after = "<br /><span class=""small"">Consented by $(ConvertTo-HtmlText (Get-ReportConsentText $entry))</span>" }
        "<p><span class=""label"">${lead}:</span> $($shown -join ', ')$after</p>"
    }
    if (@($parts).Count -eq 0) {
        return 'None'
    }
    return (@($parts) -join '')
}

function Get-HtmlApplicationTable {
    # One table for checks 9 to 11. The applications most in need of a look come first.
    param($Model)

    $html = New-Object 'System.Collections.Generic.List[string]'
    $rows = @(Get-ItemList $Model.Applications)
    $withPermissions = @($rows | Where-Object { $_.HasPermissions -eq $true })
    $none = @($rows | Where-Object { $_.HasPermissions -ne $true })

    $html.Add('<section class="card" id="applications" aria-labelledby="applications-title">')
    $html.Add('<h3 id="applications-title">Applications in this tenant</h3>')
    $html.Add('<p>Checks 9, 10 and 11 all use this table. Applications with broad access across the tenant and no recent sign-in come first. A permission in bold is on the tool''s list of broad permissions. The short ID is the start of the application ID. It tells two applications with one name apart.</p>')
    # With no last sign-in known for any application, the column is left out and
    # the reason is said once.
    $showSignIn = ($Model.SignInKnown -eq $true)
    $columns = 5
    $lastHead = ''
    if ($showSignIn) {
        $columns = 6
        $lastHead = '<th scope="col">Last sign-in</th>'
    }
    elseif ($rows.Count -gt 0) {
        $html.Add('<p>The last sign-in of each application is not shown, because the sign-in activity report could not be used. <a href="#check-10">Check 10</a> says why.</p>')
    }
    $html.Add('<div class="wide">')
    $html.Add('<table class="apps">')
    $html.Add("<thead><tr><th scope=""col"">Application</th><th scope=""col"">Short ID</th><th scope=""col"">Publisher</th><th scope=""col"">Application permissions</th><th scope=""col"">Delegated permissions, and who consented</th>$lastHead</tr></thead>")
    $html.Add('<tbody>')
    foreach ($row in $withPermissions) {
        $name = [string]$row.Name
        if ($name.Trim() -eq '') { $name = 'An application with no name' }
        $cell = ConvertTo-HtmlText $name
        if (-not [string]::IsNullOrWhiteSpace([string]$row.Note)) { $cell = "$cell<br /><span class=""small"">$(ConvertTo-HtmlText ([string]$row.Note))</span>" }
        $html.Add("<tr><th scope=""row"">$cell</th><td>$(ConvertTo-HtmlText ([string]$row.ShortId))</td><td>$(ConvertTo-HtmlText ([string]$row.Publisher))</td><td>$(ConvertTo-HtmlPermissionCell -Group $row.ApplicationPermissions)</td><td>$(ConvertTo-HtmlPermissionCell -Group $row.DelegatedPermissions -Delegated)</td>$(if ($showSignIn) { "<td>$(ConvertTo-HtmlText ([string]$row.SignInText))</td>" })</tr>")
    }
    if ($none.Count -gt 0) {
        $names = @($none | ForEach-Object { ConvertTo-HtmlText (Get-AppLabel $_) })
        $html.Add("<tr><td colspan=""$columns""><span class=""label"">No permissions granted ($($none.Count)):</span> $($names -join '; ')</td></tr>")
    }
    if ($rows.Count -eq 0) {
        $html.Add("<tr><td colspan=""$columns"">No applications were listed.</td></tr>")
    }
    $html.Add('</tbody>')
    $html.Add('</table>')
    $html.Add('</div>')
    $html.Add('<p class="back"><a href="#summary">Back to summary</a></p>')
    $html.Add('</section>')
    return $html.ToArray()
}

function Get-HtmlCheckSection {
    # One check: status with what is still to confirm beside it, then the finding,
    # the next step, the evidence and how it was checked.
    param($Item, $Model)

    $html = New-Object 'System.Collections.Generic.List[string]'
    $anchor = Get-ReportCheckAnchor $Item
    # An article, not a section with a name: 18 named sections would be 18 landmarks
    # for a screen reader to step through. The heading is how a check is found.
    $html.Add("<article class=""check"" id=""$anchor"">")
    $html.Add("<h3 id=""$anchor-title"">$([int]$Item.Number). $(ConvertTo-HtmlText $Item.Title)</h3>")
    $html.Add('<div class="status-line">')
    $html.Add((Get-ReportStatusTag -Status ([string]$Item.Status) -Label (Get-ResultField $Item 'StatusLabel')))
    $confirm = [string]$Item.ToConfirm
    if (-not [string]::IsNullOrWhiteSpace($confirm)) {
        $html.Add("<p><span class=""label"">Still to confirm:</span> $(ConvertTo-HtmlText $confirm)</p>")
    }
    $html.Add('</div>')
    $finding = Get-ResultField $Item 'Finding'
    if (-not [string]::IsNullOrWhiteSpace($finding)) {
        $html.Add("<p>$(ConvertTo-HtmlText $finding)</p>")
    }
    if (@('Fail', 'Warning') -contains [string]$Item.Status -and -not [string]::IsNullOrWhiteSpace([string]$Item.NextStep)) {
        $html.Add("<p><span class=""label"">Next step:</span> $(ConvertTo-HtmlText ([string]$Item.NextStep))</p>")
    }
    $evidence = @(Get-ReportEvidence -Item $Item -Model $Model)
    if ($evidence.Count -gt 0) {
        $html.Add('<h4>Evidence</h4>')
        $html.Add('<ul class="evidence">')
        foreach ($fact in @(Get-EvidenceTree -Evidence $evidence)) {
            # The lines that belong to a count are a list of their own under it.
            if (@($fact.Items).Count -gt 0) {
                $inner = (@($fact.Items | ForEach-Object { "<li>$(ConvertTo-HtmlText $_)</li>" }) -join '')
                $html.Add("<li>$(ConvertTo-HtmlText $fact.Text)<ul>$inner</ul></li>")
            }
            else {
                $html.Add("<li>$(ConvertTo-HtmlText $fact.Text)</li>")
            }
        }
        $html.Add('</ul>')
    }
    if (Test-ReportUsesTable -Item $Item -Model $Model) {
        $html.Add('<p>Each application is in the <a href="#applications">application table</a>.</p>')
    }
    $html.Add('<ul class="meta">')
    $html.Add("<li>How it is checked: $(ConvertTo-HtmlText (Get-ReportMethodText $Item))</li>")
    if (-not [string]::IsNullOrWhiteSpace($Item.CisReference)) {
        $html.Add("<li>Related CIS reference: $(ConvertTo-HtmlText $Item.CisReference)</li>")
    }
    if (-not [string]::IsNullOrWhiteSpace($Item.Licence)) {
        $html.Add("<li>Licence: $(ConvertTo-HtmlText $Item.Licence)</li>")
    }
    $html.Add('</ul>')
    $html.Add('<p class="back"><a href="#summary">Back to summary</a></p>')
    $html.Add('</article>')
    return $html.ToArray()
}

function Get-HtmlAttentionItem {
    # One entry of 'What to look at first': the status, what is wrong as a link to
    # the check, and with -NextStep the first thing to do about it.
    param($Item, [switch]$NextStep)

    $text = "$(Get-ReportStatusTag -Status ([string]$Item.Status) -Label (Get-ResultField $Item 'StatusLabel'))<a href=""#$(Get-ReportCheckAnchor $Item)"">$(ConvertTo-HtmlText (Get-AttentionHeadline -Item $Item))</a>"
    if ($NextStep) { $text = "$text<p>$(ConvertTo-HtmlText (Get-ReportNextStep $Item))</p>" }
    return "<li>$text</li>"
}

function Get-HtmlSignOffTable {
    # The checks that only a person can make, as one table to fill in and sign.
    param($Item)

    $html = New-Object 'System.Collections.Generic.List[string]'
    $html.Add('<section class="card signoff" aria-labelledby="signoff-title">')
    $html.Add('<h3 id="signoff-title">Sign-off</h3>')
    $html.Add('<p>The tool reads nothing for these checks, because the backup is outside the tenant. A person confirms each one and writes down who, when and what they saw.</p>')
    $html.Add('<div class="wide">')
    $html.Add('<table class="signoff">')
    $html.Add('<thead><tr><th scope="col">Check</th><th scope="col">What to confirm</th><th scope="col">Confirmed by</th><th scope="col">Date</th><th scope="col">Note</th></tr></thead>')
    $html.Add('<tbody>')
    foreach ($check in @(Get-ItemList $Item)) {
        $confirm = [string]$check.ToConfirm
        if ([string]::IsNullOrWhiteSpace($confirm)) { $confirm = [string]$check.Detail }
        $html.Add("<tr id=""$(Get-ReportCheckAnchor $check)""><th scope=""row"">$([int]$check.Number). $(ConvertTo-HtmlText $check.Title)<br />$(Get-ReportStatusTag -Status ([string]$check.Status) -Label (Get-ResultField $check 'StatusLabel'))</th><td>$(ConvertTo-HtmlText $confirm)</td><td class=""fill""></td><td class=""fill""></td><td class=""fill""></td></tr>")
    }
    $html.Add('</tbody>')
    $html.Add('</table>')
    $html.Add('</div>')
    $html.Add('<p class="back"><a href="#summary">Back to summary</a></p>')
    $html.Add('</section>')
    return $html.ToArray()
}

function ConvertTo-HtmlReport {
    param($Snapshot, $Result)

    $model = Get-ReportModel -Snapshot $Snapshot -Result $Result
    $html = New-Object 'System.Collections.Generic.List[string]'
    $html.Add('<!DOCTYPE html>')
    $html.Add('<html lang="en-GB">')
    $html.Add('<head>')
    $html.Add('<meta charset="utf-8" />')
    # A second line of defence behind the escaping. The browser is told to load
    # nothing and run nothing: no script, no picture, no font, no frame and no form.
    # Only the style sheet in this file is allowed. The status shapes are drawn by
    # SVG that is part of the page, which needs no permission.
    $html.Add('<meta http-equiv="Content-Security-Policy" content="default-src ''none''; style-src ''unsafe-inline''; base-uri ''none''; form-action ''none''" />')
    $html.Add('<meta name="viewport" content="width=device-width, initial-scale=1" />')
    $html.Add('<meta name="robots" content="noindex" />')
    $html.Add("<title>Microsoft 365 checklist report: $(ConvertTo-HtmlText $model.TenantName)</title>")
    $html.Add('<style>')
    $html.Add((Get-ReportStyleSheet))
    $html.Add('</style>')
    $html.Add('</head>')
    $html.Add('<body>')
    $html.Add('<main>')

    # Run facts, then the privacy line, so that both are on the first printed page.
    $html.Add('<header class="top">')
    $html.Add('<h1>Microsoft 365 checklist report</h1>')
    $html.Add("<p>$(ConvertTo-HtmlText $model.TenantName). Read on $(ConvertTo-HtmlText $model.ReadAt).</p>")
    $html.Add('</header>')
    # A few plain sentences for someone who reads no further.
    $html.Add('<section class="card plain" aria-labelledby="plain-title">')
    $html.Add('<h2 id="plain-title">In plain words</h2>')
    foreach ($line in $model.PlainWords) {
        $html.Add("<p>$(ConvertTo-HtmlText $line)</p>")
    }
    $html.Add('</section>')
    $html.Add('<section class="card notice" aria-label="Privacy and limits">')
    $html.Add('<p><span class="label">This report holds details of the tenant. Store it privately.</span></p>')
    $html.Add('<p>A passing report does not mean that the tenant is secure. The checklist is a procedure, not a result. The tool reads settings at one moment. It cannot see everything, and it does not show whether someone has already got in.</p>')
    $html.Add('</section>')
    $html.Add('<section class="card" aria-labelledby="facts-title">')
    $html.Add('<h2 id="facts-title">About this read</h2>')
    $html.Add('<dl class="facts">')
    $html.Add("<dt>Tenant</dt><dd>$(ConvertTo-HtmlText $model.TenantName)</dd>")
    $html.Add("<dt>Default domain</dt><dd>$(ConvertTo-HtmlText $model.DefaultDomain)</dd>")
    $html.Add("<dt>Tenant ID</dt><dd>$(ConvertTo-HtmlText $model.TenantId)</dd>")
    $html.Add("<dt>Data read on</dt><dd>$(ConvertTo-HtmlText $model.ReadAt)</dd>")
    $readBy = ConvertTo-HtmlText $model.SignedInAs
    if (-not [string]::IsNullOrWhiteSpace([string]$model.ReaderNote)) { $readBy = "$readBy<br />$(ConvertTo-HtmlText ([string]$model.ReaderNote))" }
    $html.Add("<dt>Read by</dt><dd>$readBy</dd>")
    $html.Add("<dt>Tool</dt><dd>$(ConvertTo-HtmlText $model.ToolLine)</dd>")
    $html.Add("<dt>Options</dt><dd>$(@($model.Options | ForEach-Object { ConvertTo-HtmlText $_ }) -join '<br />')</dd>")
    $notRead = @(Get-ItemList $model.MissedSummary.NotRead)
    $outOfDate = @(Get-ItemList $model.MissedSummary.OutOfDate)
    $missedShort = 'None. Every step was read.'
    if ($notRead.Count -gt 0) {
        $missedShort = (@($notRead | ForEach-Object { ConvertTo-HtmlText ([string]$_) }) -join ';<br />') + '.'
    }
    $html.Add("<dt>Steps not read</dt><dd>$missedShort</dd>")
    if ($outOfDate.Count -gt 0) {
        $html.Add("<dt>Out of date</dt><dd>$((@($outOfDate | ForEach-Object { ConvertTo-HtmlText ([string]$_) }) -join ';<br />') + '.')</dd>")
    }
    $html.Add('</dl>')
    $html.Add('</section>')

    # The headline, and what to look at first.
    $html.Add('<section class="card" id="summary" aria-labelledby="summary-title">')
    $html.Add('<h2 id="summary-title">Summary</h2>')
    $html.Add("<p class=""headline"">$(ConvertTo-HtmlText $model.Sentence)</p>")
    $html.Add('<ul class="counts">')
    foreach ($status in $script:StatusOrder) {
        $html.Add("<li><strong>$([int]$model.Counts[$status])</strong> $(Get-ReportStatusTag -Status $status)</li>")
    }
    $html.Add('</ul>')
    $html.Add('</section>')

    if ($model.FirstLook.Count -gt 0) {
        $html.Add('<section class="card" aria-labelledby="first-title">')
        $html.Add('<h2 id="first-title">What to look at first</h2>')
        $html.Add('<ul class="first">')
        foreach ($item in $model.FirstLook) {
            $html.Add((Get-HtmlAttentionItem -Item $item -NextStep))
        }
        $html.Add('</ul>')
        if ($model.AlsoLook.Count -gt 0) {
            $html.Add('<h3 class="also">Also needs attention</h3>')
            $html.Add('<ul class="first">')
            foreach ($item in $model.AlsoLook) {
                $html.Add((Get-HtmlAttentionItem -Item $item))
            }
            $html.Add('</ul>')
        }
        $html.Add('</section>')
    }
    elseif ($model.ByHand.Count -gt 0) {
        # Nothing failed or needs a look. So that 'No check failed' is not the only
        # headline, the checks a person must still make are listed here.
        $html.Add('<section class="card" aria-labelledby="hand-title">')
        $html.Add('<h2 id="hand-title">Still to do by hand</h2>')
        $html.Add('<p>The tool cannot prove these. A person confirms each one. The detail of each check says what to confirm.</p>')
        $html.Add('<ul class="first">')
        foreach ($item in $model.ByHand) {
            $html.Add("<li><a href=""#$(Get-ReportCheckAnchor $item)"">$([int]$item.Number). $(ConvertTo-HtmlText $item.Title)</a></li>")
        }
        $html.Add('</ul>')
        $html.Add('</section>')
    }

    if ($model.Missed.Count -gt 0) {
        $html.Add('<section class="card notice" aria-labelledby="missed-title">')
        $html.Add('<h2 id="missed-title">Parts of the read that were missed</h2>')
        $html.Add('<p>The report is not complete. These parts were not read, so the checks named here are missing or say less than they could.</p>')
        $html.Add('<ul>')
        foreach ($part in $model.Missed) {
            $links = @($part.Checks | ForEach-Object { "<a href=""#check-$([int]$_)"">$([int]$_)</a>" })
            $noun = 'checks'
            if ($links.Count -eq 1) { $noun = 'check' }
            $text = "<span class=""label"">$(ConvertTo-HtmlText ([string]$part.What))</span> $(ConvertTo-HtmlText ([string]$part.Text))"
            if (-not [string]::IsNullOrWhiteSpace([string]$part.Remedy)) { $text = "$text <span class=""label"">$(ConvertTo-HtmlText ([string]$part.Remedy))</span>" }
            $linkText = [string]$links[0]
            if ($links.Count -gt 1) { $linkText = (@($links | Select-Object -First ($links.Count - 1)) -join ', ') + ' and ' + $links[$links.Count - 1] }
            $html.Add("<li>$text This affects $noun $linkText.</li>")
        }
        $html.Add('</ul>')
        $html.Add('</section>')
    }

    $html.Add('<section class="card" aria-labelledby="all-title">')
    $html.Add('<h2 id="all-title">All 24 checks</h2>')
    $html.Add('<div class="wide">')
    $html.Add('<table>')
    $html.Add('<caption>Each check with its status. The title of a check leads to its detail.</caption>')
    $html.Add('<thead><tr><th scope="col" class="num">Check</th><th scope="col">Status</th><th scope="col">Title</th></tr></thead>')
    $html.Add('<tbody>')
    foreach ($item in $model.Results) {
        $html.Add("<tr><th scope=""row"" class=""num"">$([int]$item.Number)</th><td class=""status"">$(Get-ReportStatusTag -Status ([string]$item.Status) -Label (Get-ResultField $item 'StatusLabel'))</td><td><a href=""#$(Get-ReportCheckAnchor $item)"">$(ConvertTo-HtmlText $item.Title)</a></td></tr>")
    }
    $html.Add('</tbody>')
    $html.Add('</table>')
    $html.Add('</div>')
    $html.Add('<h3>What each status means</h3>')
    $html.Add('<div class="wide">')
    $html.Add('<table>')
    $html.Add('<thead><tr><th scope="col">Status</th><th scope="col">Meaning</th></tr></thead>')
    $html.Add('<tbody>')
    foreach ($status in $script:StatusOrder) {
        $html.Add("<tr><td class=""status"">$(Get-ReportStatusTag -Status $status)</td><td>$(ConvertTo-HtmlText $script:StatusMeaning[$status])</td></tr>")
    }
    $html.Add('</tbody>')
    $html.Add('</table>')
    $html.Add('</div>')
    $html.Add('</section>')

    # The checks, group by group. Manual checks go into one sign-off table.
    $currentGroup = ''
    $manual = @()
    foreach ($item in $model.Results) {
        if ($item.Group -ne $currentGroup) {
            if ($manual.Count -gt 0) {
                foreach ($line in @(Get-HtmlSignOffTable -Item $manual)) { $html.Add($line) }
                $manual = @()
            }
            $currentGroup = $item.Group
            $html.Add("<h2>$(ConvertTo-HtmlText $item.Group). $(ConvertTo-HtmlText $item.GroupTitle)</h2>")
        }
        if ([string]$item.Automation -eq 'Manual') {
            $manual += $item
            continue
        }
        foreach ($line in @(Get-HtmlCheckSection -Item $item -Model $model)) { $html.Add($line) }
        if ($null -ne $model.TableOwner -and [string]$item.Id -eq [string]$model.TableOwner.Id) {
            foreach ($line in @(Get-HtmlApplicationTable -Model $model)) { $html.Add($line) }
        }
    }
    if ($manual.Count -gt 0) {
        foreach ($line in @(Get-HtmlSignOffTable -Item $manual)) { $html.Add($line) }
    }

    $html.Add('<h2>About the CIS references</h2>')
    $html.Add('<p>CIS numbers refer to the CIS Microsoft 365 Foundations Benchmark. They are related references, not a full mapping. A related number does not mean that a check meets the whole recommendation. Numbers can change between versions of the benchmark.</p>')
    $html.Add('</main>')
    $html.Add((Get-ReportFooterHtml))
    $html.Add('</body>')
    $html.Add('</html>')
    return ($html.ToArray() -join "`n")
}
