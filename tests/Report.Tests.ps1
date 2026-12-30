# Report tests: no token-like strings, tenant text is escaped, and the HTML loads nothing from outside.

BeforeAll {
    . (Join-Path -Path $PSScriptRoot -ChildPath 'TestHelpers.ps1')
    Import-Module (Get-TestModuleManifest) -Force

    function Get-TestTaintedSnapshot {
        # A snapshot in which a token and some markup have leaked into the data.
        $token = 'eyJhbGciOiJSUzI1NiIsInR5cCI6IkpXVCJ9.eyJhdWQiOiJodHRwczovL2dyYXBoLm1pY3Jvc29mdC5jb20ifQ.c2lnbmF0dXJlLXBhcnQtb2YtYS1mYWtlLXRva2Vu'
        $snapshot = Get-TestSnapshot -Name 'poor-tenant'
        $snapshot.sections.signIns.reason = "The read failed. Message: Authorization: Bearer $token was rejected. access_token=$token"
        $snapshot.sections.userRegistrationDetails.reason = "client_secret: abcDEF123456~secret-value refresh_token=$token"
        $snapshot.sections.servicePrincipals.data.items[0].displayName = "Old Mail Migration <script>alert(1)</script> | [link](http://example.net) $token"
        $snapshot.tenant.displayName = 'Example <b>Supplies</b> Ltd'
        return $snapshot
    }
}

Describe 'Reports hold no tokens or secrets' {
    BeforeAll {
        $tainted = Get-TestTaintedSnapshot
        $taintedResults = @(Test-M365Checklist -Snapshot $tainted)
        $outputs = @{
            'results JSON'    = (ConvertTo-Json -InputObject $taintedResults -Depth 10)
            'Markdown report' = (ConvertTo-M365ChecklistReport -Snapshot $tainted -Result $taintedResults -Format Markdown)
            'HTML report'     = (ConvertTo-M365ChecklistReport -Snapshot $tainted -Result $taintedResults -Format Html)
        }
    }

    It 'removes token-like strings from the <_>' -ForEach @('results JSON', 'Markdown report', 'HTML report') {
        $text = $outputs[$_]
        $text | Should -Not -BeNullOrEmpty
        foreach ($pattern in (Get-TestTokenPattern)) {
            $text | Should -Not -Match $pattern
        }
        $text | Should -Not -Match 'abcDEF123456'
    }
    It 'gives a plain reason, and leaves out what the service said' {
        $result = @($taintedResults | Where-Object { $_.Id -eq 'A8' })[0]
        $result.Detail | Should -Match 'The read failed\.'
        $result.Detail | Should -Not -Match 'was rejected'
        $result.Detail | Should -Not -Match 'Bearer'
    }
    It 'removes a token from a reason that has no service message part' {
        $result = @($taintedResults | Where-Object { $_.Id -eq 'A6' })[0]
        ($result.Evidence -join ' ') | Should -Match '\[removed\]'
    }
    It 'has no token-like strings in the reports of the clean fixtures' {
        foreach ($name in @('good-tenant', 'poor-tenant')) {
            $snapshot = Get-TestSnapshot -Name $name
            $results = @(Test-M365Checklist -Snapshot $snapshot)
            foreach ($format in @('Markdown', 'Html')) {
                $text = ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result $results -Format $format
                foreach ($pattern in (Get-TestTokenPattern)) {
                    $text | Should -Not -Match $pattern
                }
            }
        }
    }
}

Describe 'The Markdown report makes no link out of text from the tenant' {
    BeforeAll {
        function Add-TestHostileText {
            # Adds an address to every piece of text in the data of a snapshot that a
            # report could show: names, addresses, descriptions and DNS records.
            param($Node, [int]$Depth = 0)

            if ($null -eq $Node -or $Depth -gt 12) { return }
            if ($Node -is [array]) {
                for ($index = 0; $index -lt $Node.Count; $index++) {
                    if ($Node[$index] -is [string]) {
                        if ($Node[$index] -match '\s|=') { $Node[$index] = "$($Node[$index]) https://evil.example/a www.evil.example" }
                    }
                    else { Add-TestHostileText -Node $Node[$index] -Depth ($Depth + 1) }
                }
                return
            }
            if ($Node -isnot [pscustomobject]) { return }
            foreach ($property in @($Node.PSObject.Properties)) {
                if ($property.Value -is [string]) {
                    if ($property.Name -match '(?i)(displayName|^name$|upn$|PrincipalName|description|record|^resource$|roleName|publisher|ForwardingSmtpAddress|ForwardingAddress|RedirectTo|ForwardTo|Identity|^value$|^reason$|^error$|cname)' -and $property.Value -ne '') {
                        $property.Value = "$($property.Value) https://evil.example/a www.evil.example"
                    }
                }
                else { Add-TestHostileText -Node $property.Value -Depth ($Depth + 1) }
            }
        }
        $reports = @{}
        foreach ($name in @('good-tenant', 'poor-tenant')) {
            $snapshot = Get-TestSnapshot -Name $name
            Add-TestHostileText -Node $snapshot.sections
            $snapshot.tenant.displayName = "$($snapshot.tenant.displayName) https://evil.example/a www.evil.example"
            $snapshot.tenant.defaultDomain = 'www.evil.example'
            $snapshot | Add-Member -NotePropertyName signedInAs -NotePropertyValue 'https://evil.example/a' -Force
            $snapshot.options | Add-Member -NotePropertyName dnsServer -NotePropertyValue 'www.evil.example' -Force
            $results = @(Test-M365Checklist -Snapshot $snapshot)
            $reports[$name] = ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result $results -Format Markdown
        }
    }

    It 'ends the <_> report by saying whose tool made it' -ForEach @('good-tenant', 'poor-tenant') {
        $reports[$_].TrimEnd() | Should -Match '(?s)\n\n---\n\nMade with Microsoft 365 Checklist Reader by Nexa Core Security\. Not made or endorsed by Microsoft\. The 24-point checklist is by Nexa Core Security\.$'
        @([regex]::Matches($reports[$_], 'Nexa Core Security')).Count | Should -Be 2
    }
    It 'has no address that a viewer would turn into a link, in the <_> report' -ForEach @('good-tenant', 'poor-tenant') {
        $markdown = $reports[$_]
        # The hostile text did reach the report, many times over, and in many places.
        @([regex]::Matches($markdown, 'evil\.example')).Count | Should -BeGreaterThan 40
        $markdown | Should -Not -Match '(?i)[a-z][a-z0-9+.-]*://'
        $markdown | Should -Not -Match '(?i)(?<![a-z0-9])www\.'
        $markdown | Should -Match 'https\\\[:\\\]//evil\.example/a'
        $markdown | Should -Match 'www\\\[\.\\\]evil\.example'
        # No Markdown link or picture, and no address in angle brackets.
        $markdown | Should -Not -Match '(?<!\\)\]\('
        $markdown | Should -Not -Match '(?<!\\)<[a-z]'
    }
    It 'reaches the places a reader trusts most' {
        $markdown = $reports['poor-tenant']
        $markdown | Should -Match '(?m)^- Tenant: Example Supplies Ltd https\\\[:\\\]//evil'
        $markdown | Should -Match '(?m)^- Default domain: www\\\[\.\\\]evil'
        $markdown | Should -Match '(?m)^- Read by: https\\\[:\\\]//evil'
        $markdown | Should -Match 'DNS server asked: www\\\[\.\\\]evil'
        $markdown | Should -Match '(?m)^\| Old Mail Migration https\\\[:\\\]//evil'
    }
    It 'changes <Text> to <Expected>' -ForEach @(
        @{ Text = 'Sign in at https://evil.example/login'; Expected = 'Sign in at https\[:\]//evil.example/login' }
        @{ Text = 'HTTP://EVIL.EXAMPLE'; Expected = 'HTTP\[:\]//EVIL.EXAMPLE' }
        @{ Text = 'ftp://evil.example and ms-word:ofe|u|https://evil.example/a.docx'; Expected = 'ftp\[:\]//evil.example and ms-word:ofe\|u\|https\[:\]//evil.example/a.docx' }
        @{ Text = 'go to www.evil.example now'; Expected = 'go to www\[.\]evil.example now' }
        @{ Text = '(www.evil.example)'; Expected = '(www\[.\]evil.example)' }
        @{ Text = '<https://evil.example>'; Expected = '\<https\[:\]//evil.example\>' }
        @{ Text = '[here](https://evil.example)'; Expected = '\[here\](https\[:\]//evil.example)' }
    ) {
        $module = Get-Module -Name M365ChecklistReader
        & $module { param($text) ConvertTo-MarkdownText -Text $text } $Text | Should -BeExactly $Expected
    }
    It 'leaves <Text> as it is' -ForEach @(
        @{ Text = 'v=spf1 include:spf.protection.outlook.com ip4:192.0.2.0/24 -all' }
        @{ Text = 'v=DMARC1; p=quarantine; pct=50; rua=mailto:dmarc@example.org' }
        @{ Text = 'v=DKIM1; k=rsa; p=MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8A' }
        @{ Text = 'Cara Example (cara@example.org)' }
        @{ Text = 'selector1-example-org.domainkey.contoso.onmicrosoft.com' }
        @{ Text = 'Ratio 1:2. Awww.fine. C:/Users is a path.' }
    ) {
        $module = Get-Module -Name M365ChecklistReader
        & $module { param($text) ConvertTo-MarkdownText -Text $text } $Text | Should -BeExactly ($Text -replace '_', '\_')
    }
}

Describe 'Names from the tenant are shown as they are' {
    BeforeAll {
        $module = Get-Module -Name M365ChecklistReader
        $token = 'eyJhbGciOiJSUzI1NiIsInR5cCI6IkpXVCJ9.eyJhdWQiOiJodHRwczovL2dyYXBoLm1pY3Jvc29mdC5jb20ifQ.c2lnbmF0dXJlLXBhcnQtb2YtYS1mYWtlLXRva2Vu'
    }

    It 'keeps the name <_>' -ForEach @('Password: reset portal', 'secret=PayrollSync', 'Client_Secret: rotation helper', 'code=red alerts', 'Token: service desk', 'pwd: vault sync') {
        $name = $_
        & $module { param($text) ConvertTo-SafeText -Text $text } $name | Should -BeExactly $name
        $snapshot = Get-TestSnapshot -Name 'poor-tenant'
        @($snapshot.sections.servicePrincipals.data.items | Where-Object { $_.displayName -eq 'Old Mail Migration' })[0].displayName = $name
        $results = @(Test-M365Checklist -Snapshot $snapshot)
        (ConvertTo-Json -InputObject $results -Depth 10) | Should -Match ([regex]::Escape($name))
        (ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result $results -Format Html) | Should -Match ([regex]::Escape($name))
        (ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result $results -Format Markdown).Replace('\_', '_') | Should -Match ([regex]::Escape($name))
    }
    It 'still removes a real token shape from a name' {
        & $module { param($text) ConvertTo-SafeText -Text $text } "App $token" | Should -BeExactly 'App [removed]'
        & $module { param($text) ConvertTo-SafeText -Text $text } "App Bearer abcDEF123456.xyz" | Should -BeExactly 'App [removed]'
    }
    It 'cleans <Text> in an error message' -ForEach @(
        @{ Text = 'Authorization: Basic dXNlcjpwYXNzd29yZA== was refused'; Expected = 'Authorization: [removed] was refused'; Gone = 'dXNlcjpwYXNzd29yZA' }
        @{ Text = 'Authorization: Bearer abcDEF123456.xyz was refused'; Expected = 'Authorization: [removed] was refused'; Gone = 'abcDEF123456' }
        @{ Text = 'GET https://account.blob.core.windows.net/a?sv=1&sig=abc%2Fdef%3D&se=2 failed'; Expected = 'GET https://account.blob.core.windows.net/a?sv=1&sig=[removed]&se=2 failed'; Gone = 'abc%2Fdef' }
        @{ Text = 'Redirect to https://localhost/?code=0.AAA-bbb_ccc&state=7 failed'; Expected = 'Redirect to https://localhost/?code=[removed]&state=7 failed'; Gone = '0.AAA-bbb' }
        @{ Text = 'password=hunter2 client_secret: abcDEF123456~x pwd=letmein'; Expected = 'password [removed] client_secret [removed] pwd [removed]'; Gone = 'hunter2|abcDEF|letmein' }
    ) {
        $clean = & $module { param($text) ConvertTo-SafeMessage -Text $text } $Text
        $clean | Should -BeExactly $Expected
        $clean | Should -Not -Match $Gone
    }
    It 'leaves the plain words of an error message alone' {
        foreach ($text in @('Error code: 403 Forbidden', 'Basic authentication is blocked for this tenant.', 'The signature of the request is not valid.')) {
            & $module { param($text) ConvertTo-SafeMessage -Text $text } $text | Should -BeExactly $text
        }
    }
    It 'cleans the message of a failed read as an error message' {
        $record = New-Object System.Management.Automation.ErrorRecord ((New-Object System.InvalidOperationException 'Request failed. Authorization: Basic dXNlcjpwYXNzd29yZA== client_secret=abcDEF123456'), 'x', 'NotSpecified', $null)
        $info = & $module { param($record) Get-FailureInfo -ErrorRecord $record } $record
        $info.ServiceMessage | Should -Not -Match 'dXNlcjpwYXNzd29yZA|abcDEF123456'
        $info.ServiceMessage | Should -Match 'Request failed\.'
    }
}

Describe 'Reports escape text that comes from the tenant' {
    BeforeAll {
        $tainted = Get-TestTaintedSnapshot
        $taintedResults = @(Test-M365Checklist -Snapshot $tainted)
        $markdown = ConvertTo-M365ChecklistReport -Snapshot $tainted -Result $taintedResults -Format Markdown
        $html = ConvertTo-M365ChecklistReport -Snapshot $tainted -Result $taintedResults -Format Html
    }

    It 'writes no markup from the tenant into the HTML report' {
        $html | Should -Not -Match '<script'
        $html | Should -Not -Match '<b>Supplies'
        $html | Should -Match '&lt;script&gt;'
    }
    It 'escapes Markdown characters from the tenant' {
        $markdown | Should -Not -Match '<script>'
        $markdown | Should -Not -Match '\[link\]\(http'
        $markdown | Should -Match '\\<script\\>'
    }
    It 'makes an HTML report that loads nothing from outside the file' {
        $html | Should -Match '^<!DOCTYPE html>'
        $html | Should -Not -Match '(?i)<script'
        $html | Should -Not -Match '(?i)<link\b'
        $html | Should -Not -Match '(?i)<img\b'
        $html | Should -Not -Match '(?i)<iframe\b'
        $html | Should -Not -Match '(?i)\bsrc\s*='
        # The only links are to places inside the file.
        foreach ($match in [regex]::Matches($html, '(?i)\bhref\s*=\s*"([^"]*)"')) {
            $match.Groups[1].Value | Should -Match '^#[a-z0-9-]+$'
        }
        $html | Should -Not -Match "(?i)\bhref\s*=\s*[^""]"
        $html | Should -Not -Match '(?i)url\('
        $html | Should -Not -Match '(?i)@import'
    }
}

Describe 'Reports say what they are' {
    BeforeAll {
        $snapshot = Get-TestSnapshot -Name 'good-tenant'
        $results = @(Test-M365Checklist -Snapshot $snapshot)
        $markdown = ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result $results -Format Markdown
        $html = ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result $results -Format Html
    }

    It 'names the tenant and the date the data was read' {
        $markdown | Should -Match 'Example Trading Ltd'
        $markdown | Should -Match '30 November 2026, 09:00 UTC'
        $html | Should -Match '30 November 2026, 09:00 UTC'
        $html | Should -Match 'Example Trading Ltd'
    }
    It 'lists all 24 checks in both formats' {
        foreach ($number in 1..18) {
            $markdown | Should -Match "(?m)^### $number\. "
            $html | Should -Match "<article class=""check"" id=""check-$number"">"
        }
        # Checks 19 to 24 are rows of the sign-off table.
        foreach ($number in 19..24) {
            $markdown | Should -Match "(?m)^\| $number\. "
            $html | Should -Match "<tr id=""check-$number"">"
        }
    }
    It 'uses one way of naming checks and statuses, the same as the app window' {
        foreach ($text in @($markdown, $html)) {
            $text | Should -Match 'Manual check'
            $text | Should -Not -Match 'NotAvailable<'
            $text | Should -Not -Match '>Manual<'
            $text | Should -Not -Match '\bManual\. None\.'
            $text | Should -Not -Match '(?m)^\| [A-D]\d+ \|'
            $text | Should -Not -Match '<td>[A-D]\d+</td>'
        }
        $poorSnapshot = Get-TestSnapshot -Name 'poor-tenant'
        $poorResults = @(Test-M365Checklist -Snapshot $poorSnapshot)
        foreach ($format in @('Markdown', 'Html')) {
            $text = ConvertTo-M365ChecklistReport -Snapshot $poorSnapshot -Result $poorResults -Format $format
            $text | Should -Match 'Not available'
            $text | Should -Not -Match '\*\*NotAvailable\*\*'
            $text | Should -Not -Match '>NotAvailable<'
        }
    }
    It 'says that a passing report does not mean the tenant is secure' {
        $markdown | Should -Match 'A passing report does not mean that the tenant is secure'
        $html | Should -Match 'A passing report does not mean that the tenant is secure'
    }
    It 'says that the report should be stored privately' {
        $markdown | Should -Match 'Store it privately'
        $html | Should -Match 'Store it privately'
    }
    It 'says that CIS numbers are related references only' {
        $markdown | Should -Match 'related references, not a full mapping'
    }
}

Describe 'The HTML report is one safe, well-formed file' {
    BeforeAll {
        function Get-TestHtmlDocument {
            # Loads the report as XML. A file that is not well formed fails here.
            param([string]$Html)
            $document = New-Object System.Xml.XmlDocument
            $document.LoadXml(($Html -replace '^<!DOCTYPE html>\s*', ''))
            return $document
        }
        $reports = @{}
        foreach ($name in @('good-tenant', 'poor-tenant')) {
            $snapshot = Get-TestSnapshot -Name $name
            $reports[$name] = ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result @(Test-M365Checklist -Snapshot $snapshot) -Format Html
        }
        $tainted = Get-TestTaintedSnapshot
        $reports['tainted'] = ConvertTo-M365ChecklistReport -Snapshot $tainted -Result @(Test-M365Checklist -Snapshot $tainted) -Format Html
        $partial = Get-TestPartialSnapshot
        $reports['partial'] = ConvertTo-M365ChecklistReport -Snapshot $partial -Result @(Test-M365Checklist -Snapshot $partial) -Format Html
    }

    It 'is well formed for the <_> snapshot' -ForEach @('good-tenant', 'poor-tenant', 'tainted', 'partial') {
        $document = Get-TestHtmlDocument -Html $reports[$_]
        $document.DocumentElement.LocalName | Should -Be 'html'
    }
    It 'has no script, no event handler and nothing that loads a file, for the <_> snapshot' -ForEach @('good-tenant', 'poor-tenant', 'tainted', 'partial') {
        $document = Get-TestHtmlDocument -Html $reports[$_]
        # 'footer' holds the one line that says whose tool made the report. It is a
        # landmark that a screen reader can jump to. It holds fixed text and a drawn mark.
        $allowed = @('html', 'head', 'meta', 'title', 'style', 'body', 'main', 'header', 'footer', 'section', 'article', 'div', 'h1', 'h2', 'h3', 'h4', 'p', 'ul', 'li', 'dl', 'dt', 'dd', 'table', 'caption', 'thead', 'tbody', 'tr', 'th', 'td', 'a', 'span', 'strong', 'br', 'svg', 'path')
        foreach ($element in $document.SelectNodes('//*')) {
            $allowed | Should -Contain $element.LocalName
            foreach ($attribute in $element.Attributes) {
                $attribute.LocalName | Should -Not -Match '^(?i)on'
                $attribute.LocalName | Should -BeIn @('lang', 'dir', 'charset', 'name', 'http-equiv', 'content', 'class', 'id', 'href', 'scope', 'colspan', 'aria-label', 'aria-labelledby', 'aria-hidden', 'focusable', 'viewBox', 'width', 'height', 'd', 'fill-rule')
                if ($attribute.LocalName -ne 'content') { $attribute.Value | Should -Not -Match '(?i)https?:|javascript:|data:|//' }
            }
        }
        $style = $document.SelectSingleNode('//style').InnerText
        $style | Should -Not -Match '(?i)url\(|@import|expression\(|https?:'
    }
    It 'tells the browser to load nothing and run nothing' {
        foreach ($name in $reports.Keys) {
            $document = Get-TestHtmlDocument -Html $reports[$name]
            $policy = @($document.SelectNodes("//head/meta[@http-equiv='Content-Security-Policy']"))
            $policy | Should -HaveCount 1
            $policy[0].GetAttribute('content') | Should -BeExactly "default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'"
            # It must come before the style sheet, or it does not apply to it.
            $head = @($document.SelectSingleNode('//head').ChildNodes | ForEach-Object { $_.LocalName })
            [array]::IndexOf($head, 'meta') | Should -BeLessThan ([array]::IndexOf($head, 'style'))
            # Nothing in the page needs more than the policy gives.
            @($document.SelectNodes('//*[@style]')) | Should -HaveCount 0
            @($document.SelectNodes('//style')) | Should -HaveCount 1
            @($document.SelectNodes('//img | //script | //link | //iframe | //object | //embed | //form | //base')) | Should -HaveCount 0
        }
    }
    It 'links only to places that exist in the file, and names each place once' {
        foreach ($name in $reports.Keys) {
            $document = Get-TestHtmlDocument -Html $reports[$name]
            $ids = @($document.SelectNodes('//*[@id]') | ForEach-Object { $_.GetAttribute('id') })
            @($ids | Group-Object | Where-Object { $_.Count -gt 1 }) | Should -HaveCount 0
            $links = @($document.SelectNodes('//a') | ForEach-Object { $_.GetAttribute('href') })
            $links.Count | Should -BeGreaterThan 24
            foreach ($link in $links) {
                $link | Should -Match '^#[a-z0-9-]+$'
                $ids | Should -Contain $link.Substring(1)
            }
            foreach ($id in $ids) { $id | Should -Match '^[a-z0-9-]+$' }
        }
    }
    It 'links every row of the summary to its check, and every check back to the summary' {
        $document = Get-TestHtmlDocument -Html $reports['poor-tenant']
        foreach ($number in 1..24) {
            @($document.SelectNodes("//table//a[@href='#check-$number']")).Count | Should -BeGreaterThan 0
        }
        @($document.SelectNodes("//a[@href='#summary']")).Count | Should -BeGreaterThan 18
        $document.SelectSingleNode("//*[@id='summary']") | Should -Not -BeNullOrEmpty
    }
    It 'escapes tenant text in the application table and keeps it out of the anchors' {
        $html = $reports['tainted']
        $document = Get-TestHtmlDocument -Html $html
        $cell = @($document.SelectNodes("//table[@class='apps']//th[@scope='row']") | Where-Object { $_.InnerText -like 'Old Mail Migration*' })
        $cell | Should -HaveCount 1
        $cell[0].InnerText | Should -Match '<script>alert\(1\)</script>'
        @($document.SelectNodes('//script')) | Should -HaveCount 0
        $html | Should -Not -Match '(?i)(id|href)="[^"]*(script|Old|Mail)'
        $html | Should -Not -Match '\[link\]\(http://example\.net\)"'
    }
    It 'escapes a tenant name, a domain and an account that hold markup' {
        $snapshot = Get-TestSnapshot
        $snapshot.tenant.displayName = 'A "quoted" <i>name</i> & more'
        $snapshot.tenant.defaultDomain = '"><svg onload=alert(1)>'
        $snapshot | Add-Member -NotePropertyName signedInAs -NotePropertyValue '<img src=x onerror=alert(1)>@example.com'
        $html = ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result @(Test-M365Checklist -Snapshot $snapshot) -Format Html
        $document = Get-TestHtmlDocument -Html $html
        @($document.SelectNodes('//img')) | Should -HaveCount 0
        @($document.SelectNodes('//i')) | Should -HaveCount 0
        @($document.SelectNodes('//svg[@onload]')) | Should -HaveCount 0
        $document.SelectSingleNode('//title').InnerText | Should -Match '<i>name</i>'
    }
    It 'draws each status as a shape with words, hidden from screen readers as a picture' {
        $document = Get-TestHtmlDocument -Html $reports['poor-tenant']
        $tags = @($document.SelectNodes("//span[contains(@class,'tag')]"))
        $tags.Count | Should -BeGreaterThan 30
        foreach ($tag in $tags) {
            $tag.SelectSingleNode('svg').GetAttribute('aria-hidden') | Should -Be 'true'
            $tag.InnerText.Trim() | Should -Not -BeNullOrEmpty
        }
    }
    It 'draws <_> with the shape and the colours of the app window, and with no frame round it' -ForEach @('Pass', 'Fail', 'Warning', 'Manual', 'NotAvailable', 'Error') {
        $module = Get-Module -Name M365ChecklistReader
        $style = & $module { param($status) Get-UiStatusStyle -Status $status } $_
        $html = & $module { param($status) Get-ReportStatusTag -Status $status } $_
        $drawn = [regex]::Match($html, '<path d="([^"]+)" fill-rule="evenodd" />')
        $drawn.Success | Should -BeTrue
        ('F0 ' + $drawn.Groups[1].Value) | Should -BeExactly $style.Shape
        $sheet = (Get-TestHtmlDocument -Html $reports['good-tenant']).SelectSingleNode('//style').InnerText
        $screen = $sheet.Substring(0, $sheet.IndexOf('@media print'))
        $screen | Should -Match ([regex]::Escape("span.s-$_{color:$($style.TextColour)}"))
        $screen | Should -Match ([regex]::Escape("span.s-$_ svg{fill:$($style.Colour)}"))
        # A status is its shape and its words: no pill and no tint behind them.
        [regex]::Match($screen, 'span\.tag\{[^}]*\}').Value | Should -Not -Match 'border|background|padding'
    }
    It 'uses only colours of the app palette on screen' {
        $module = Get-Module -Name M365ChecklistReader
        $palette = @((& $module { Get-UiPalette }).Values)
        $style = (Get-TestHtmlDocument -Html $reports['good-tenant']).SelectSingleNode('//style').InnerText
        $screen = $style.Substring(0, $style.IndexOf('@media print'))
        $used = @([regex]::Matches($screen, '#[0-9A-Fa-f]{3,8}\b') | ForEach-Object { $_.Value } | Sort-Object -Unique)
        $used.Count | Should -BeGreaterThan 10
        foreach ($colour in $used) { $palette | Should -Contain $colour }
        # The page, a group, the text, the hairline and the links are those of the window.
        $named = & $module { Get-UiPalette }
        $screen | Should -Match ([regex]::Escape("body{margin:0;background:$($named['Brush.Window']);color:$($named['Brush.Label']);"))
        $screen | Should -Match ([regex]::Escape("section.card,article.check{background:$($named['Brush.Content']);border:1px solid $($named['Brush.Separator']);border-radius:10px;"))
        $screen | Should -Match ([regex]::Escape("a{color:$($named['Brush.AccentText']);"))
    }
    It 'puts no box inside a group: tables and counts have hairlines only' {
        $style = (Get-TestHtmlDocument -Html $reports['poor-tenant']).SelectSingleNode('//style').InnerText
        $screen = $style.Substring(0, $style.IndexOf('@media print'))
        [regex]::Match($screen, 'div\.wide\{[^}]*\}').Value | Should -Not -Match 'border|background'
        [regex]::Match($screen, 'ul\.counts li\{[^}]*\}').Value | Should -Not -Match 'border|background'
        [regex]::Match($screen, 'section\.notice[^{]*\{[^}]*\}').Value | Should -BeNullOrEmpty
        # A notice is told by a shape before its first words, hidden from screen readers.
        $document = Get-TestHtmlDocument -Html $reports['poor-tenant']
        $glyphs = @($document.SelectNodes("//section[contains(@class,'notice')]//svg[contains(@class,'glyph')]"))
        $glyphs | Should -HaveCount 2
        foreach ($glyph in $glyphs) { $glyph.GetAttribute('aria-hidden') | Should -Be 'true' }
    }
    It 'has enough contrast for every pair of colours it puts together' {
        $module = Get-Module -Name M365ChecklistReader
        $pairs = @(& $module { Get-ReportColourPair })
        $pairs.Count | Should -BeGreaterThan 15
        foreach ($pair in $pairs) {
            $ratio = & $module { param($fore, $back) $palette = Get-UiPalette; Get-UiContrastRatio -Foreground $palette[$fore] -Background $palette[$back] } $pair.Foreground $pair.Background
            $ratio | Should -Not -BeLessThan $pair.Minimum -Because "$($pair.Use): $($pair.Foreground) on $($pair.Background)"
        }
    }
    It 'has a print style sheet that keeps tables whole and reads without colour' {
        $style = (Get-TestHtmlDocument -Html $reports['good-tenant']).SelectSingleNode('//style').InnerText
        $print = $style.Substring($style.IndexOf('@media print'))
        $print | Should -Match 'div\.wide\{overflow:visible\}'
        $print | Should -Match 'thead\{display:table-header-group\}'
        $print | Should -Match 'break-inside:avoid'
        $print | Should -Match 'span\.tag\{background:#fff;color:#000\}'
        $print | Should -Match 'p\.back\{display:none\}'
    }
    It 'ends by saying whose tool made the report, once, in fixed words, for the <_> snapshot' -ForEach @('good-tenant', 'poor-tenant', 'tainted', 'partial') {
        $document = Get-TestHtmlDocument -Html $reports[$_]
        $footers = @($document.SelectNodes('//footer'))
        $footers | Should -HaveCount 1
        # It is the last thing in the page, after the main part, and holds nothing from the tenant.
        $footers[0].ParentNode.LocalName | Should -Be 'body'
        $footers[0].PreviousSibling.LocalName | Should -Be 'main'
        $footers[0].NextSibling | Should -BeNullOrEmpty
        $footers[0].InnerText.Trim() | Should -BeExactly 'Made with Microsoft 365 Checklist Reader by Nexa Core Security. Not made or endorsed by Microsoft. The 24-point checklist is by Nexa Core Security.'
        @($footers[0].SelectNodes('.//a')) | Should -HaveCount 0
        # The mark is drawn. It is hidden from screen readers, because the words say whose it is.
        $mark = @($footers[0].SelectNodes('svg'))
        $mark | Should -HaveCount 1
        $mark[0].GetAttribute('aria-hidden') | Should -Be 'true'
        @($mark[0].SelectNodes('path')) | Should -HaveCount 2
    }
    It 'shares its fonts and its corners with the app window, and prints the owner line in black' {
        $style = (Get-TestHtmlDocument -Html $reports['good-tenant']).SelectSingleNode('//style').InnerText
        $style | Should -Match 'font-family:"Segoe UI Variable Text","Segoe UI",system-ui,Arial,sans-serif'
        $style | Should -Match '"Segoe UI Variable Display","Segoe UI"'
        $style | Should -Not -Match '(?i)SF Pro|San Francisco|Helvetica|-apple-system|BlinkMacSystemFont'
        $screen = $style.Substring(0, $style.IndexOf('@media print'))
        (@([regex]::Matches($screen, 'border-radius:([^;}]+)') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique) -join ',') | Should -Be '10px,6px'
        $screen | Should -Not -Match 'box-shadow|text-shadow|gradient|animation|transition'
        $print = $style.Substring($style.IndexOf('@media print'))
        $print | Should -Match 'path\.mark-n,path\.mark-core\{fill:#000\}'
        $print | Should -Match 'footer\.foot\{color:#000'
    }
    It 'puts the privacy line before everything but the title' {
        $html = $reports['good-tenant']
        $html.IndexOf('Store it privately') | Should -BeLessThan $html.IndexOf('About this read')
    }
}

Describe 'What the reports say near the top' {
    BeforeAll {
        $module = Get-Module -Name M365ChecklistReader
        $poor = Get-TestSnapshot -Name 'poor-tenant'
        $poorResults = @(Test-M365Checklist -Snapshot $poor)
        $poorHtml = ConvertTo-M365ChecklistReport -Snapshot $poor -Result $poorResults -Format Html
        $poorMarkdown = ConvertTo-M365ChecklistReport -Snapshot $poor -Result $poorResults -Format Markdown
        $partial = Get-TestPartialSnapshot
        $partialResults = @(Test-M365Checklist -Snapshot $partial)
        $partialHtml = ConvertTo-M365ChecklistReport -Snapshot $partial -Result $partialResults -Format Html
        $partialMarkdown = ConvertTo-M365ChecklistReport -Snapshot $partial -Result $partialResults -Format Markdown
    }

    It 'gives the same sentence as the app window' {
        $sentence = & $module { param($results) Get-UiSummarySentence -Result $results } $poorResults
        $sentence | Should -BeExactly '9 checks failed, 6 need a look, 1 could not be read and 8 need a person to check.'
        $poorHtml | Should -Match ([regex]::Escape($sentence))
        $poorMarkdown | Should -Match ([regex]::Escape($sentence))
    }
    It 'lists the failed checks and the warnings first, each with its next step' {
        foreach ($text in @($poorHtml, $poorMarkdown)) {
            $text | Should -Match 'What to look at first'
            $text | Should -Match 'Bring the number of Global Administrators to between 2 and 4\.'
            $text | Should -Match 'Stop users approving applications on their own'
        }
        $first = [regex]::Match($poorHtml, '(?s)<section class="card" aria-labelledby="first-title">.*?</section>').Value
        # Every check that failed or needs a look is there once: five lead, the rest follow.
        @([regex]::Matches($first, 'href="#check-\d+"')).Count | Should -Be 15
    }
    It 'leads with five checks in the fixed order, and puts the rest under their own heading' {
        $first = [regex]::Match($poorHtml, '(?s)<section class="card" aria-labelledby="first-title">.*?</section>').Value
        $cut = $first.IndexOf('Also needs attention')
        $cut | Should -BeGreaterThan 0
        $lead = $first.Substring(0, $cut)
        $rest = $first.Substring($cut)
        # Sign-in and admin checks and outside forwarding lead, whatever their number.
        (@([regex]::Matches($lead, 'href="#check-(\d+)"') | ForEach-Object { $_.Groups[1].Value }) -join ',') | Should -Be '5,1,7,16,2'
        (@([regex]::Matches($rest, 'href="#check-(\d+)"') | ForEach-Object { $_.Groups[1].Value }) -join ',') | Should -Be '3,6,12,11,17,15,13,14,18,10'
        # The five have a next step each. The rest are one line each.
        @([regex]::Matches($lead, '</a><p>')).Count | Should -Be 5
        @([regex]::Matches($rest, '</a><p>')).Count | Should -Be 0
        $poorMarkdown | Should -Match '(?s)## What to look at first\n\n(- \*\*Check \d+ [^\n]+\n){5}\n### Also needs attention\n\n(- Check \d+ [^\n]+\n){10}'
    }
    It 'words each entry by its result, not by the title of the check' {
        $poorHtml | Should -Match '<a href="#check-5">Check 5 failed: multi-factor sign-in is not required for everyone\.</a><p>Before you change anything, test that every administrator, and the emergency account, can sign in with a second step'
        $poorHtml | Should -Match '<a href="#check-16">Check 16 needs a look: mail is forwarded outside the business'
        $poorMarkdown | Should -Match '(?m)^- \*\*Check 5 failed: multi-factor sign-in is not required for everyone\.\*\* Before you change anything, test that every administrator, and the emergency account, can sign in with a second step'
        $first = [regex]::Match($poorHtml, '(?s)<section class="card" aria-labelledby="first-title">.*?</section>').Value
        # The title of check 5 says that the goal is met. It is not put beside a failure.
        $first | Should -Not -Match 'Multi-factor sign-in is required for everyone\.'
    }
    It 'has wording and a place in the order for every check that can fail or warn' {
        $data = & (Get-Module -Name M365ChecklistReader) { Get-ChecklistData }
        (@($data.Checks | ForEach-Object { [int]$_.Priority } | Sort-Object) -join ',') | Should -Be ((1..24) -join ',')
        foreach ($check in $data.Checks) {
            if ($check.NextStep.Count -eq 0) { $check.Headline.Count | Should -Be 0; continue }
            foreach ($status in @($check.NextStep.Keys)) {
                $check.Headline[$status] | Should -Not -BeNullOrEmpty
                # Read after 'Check 5 failed:', so it starts in lower case, or with a name, and ends a sentence.
                ([string]$check.Headline[$status] -cmatch '^([a-z]|DKIM|DMARC|SPF).*\.$') | Should -BeTrue
            }
        }
        # Sign-in and admin checks and outside forwarding come first.
        (@($data.Checks | Sort-Object { [int]$_.Priority } | Select-Object -First 5 | ForEach-Object { $_.Id }) -join ',') | Should -Be 'A5,A1,A7,C16,A4'
    }
    It 'words a fault and an unknown check without a title' {
        $module = Get-Module -Name M365ChecklistReader
        (& $module { Get-AttentionHeadline -Item ([pscustomobject]@{ Id = 'A5'; Number = 5; Status = 'Error' }) }) | Should -BeExactly 'Check 5 could not be evaluated, because of a fault in the tool.'
        (& $module { Get-AttentionHeadline -Item ([pscustomobject]@{ Id = 'Z9'; Number = 99; Status = 'Fail' }) }) | Should -BeExactly 'Check 99 failed.'
        (& $module { Get-AttentionHeadline -Item ([pscustomobject]@{ Id = 'A8'; Number = 8; Status = 'Warning' }) }) | Should -BeExactly 'Check 8 needs a look.'
    }
    It 'starts with a few plain sentences, built from the counts and the first things to do' {
        $module = Get-Module -Name M365ChecklistReader
        $lines = @(& $module { param($r) Get-ReportPlainText -Result $r -Attention @(Get-AttentionList -Result $r) -MissedCount 2 } $poorResults)
        $lines | Should -HaveCount 5
        $lines[0] | Should -BeExactly '9 checks failed, 6 need a look, 1 could not be read and 8 need a person to check.'
        $lines[1] | Should -BeExactly 'First, check 5: Before you change anything, test that every administrator, and the emergency account, can sign in with a second step. If there is no emergency account, set one up first. Move anything that signs in with an older method, such as an office scanner. Look also for devices and programs where you type a code on another device to sign in. Security defaults block both. A backup or a script that signs in with a person''s account and password stops too, whichever way you choose. Then choose one way. If you already have Conditional Access policies, stay with Conditional Access: do not switch them off for security defaults. Security defaults, which need no extra licence: make sure that the Microsoft Authenticator app is on for everyone, and leave every other method on. Tell people that they must set up a second step at their next sign-in. Then switch security defaults on. They cover the emergency account too. Or a Conditional Access policy, which needs Microsoft Entra ID P1: leave out the emergency account, and the account that synchronises your directory if you have one. Start in report-only mode, look at the result, and only then switch the policy on.'
        $lines[2] | Should -BeExactly 'Then, check 1: Bring the number of Global Administrators to between 2 and 4. Emergency accounts count, and they stay: Microsoft recommends two. If there is none, set one up first. Before you take the role from anyone, find out what the account is used for: a backup or your IT provider may depend on it, and a smaller role may be enough. Test that you and the emergency account can sign in, and that both hold the role. Then change one account at a time.'
        $lines[3] | Should -BeExactly '13 more checks need attention. They are listed under "What to look at first".'
        $lines[4] | Should -BeExactly 'Parts of the read were missed, so this report is not complete.'
        # It is the first thing after the title, before the facts of the read.
        $poorHtml.IndexOf('id="plain-title"') | Should -BeGreaterThan 0
        $poorHtml.IndexOf('id="plain-title"') | Should -BeLessThan $poorHtml.IndexOf('id="facts-title"')
        $poorHtml.IndexOf('id="plain-title"') | Should -BeLessThan $poorHtml.IndexOf('Store it privately')
        $poorMarkdown.IndexOf('## In plain words') | Should -BeLessThan $poorMarkdown.IndexOf('## About this read')
        $poorMarkdown | Should -Match '(?m)^First, check 5: Before you change anything, test that every administrator, and the emergency account, can sign in with a second step'
    }
    It 'lists what is still to do by hand when nothing failed and nothing needs a look' {
        $snapshot = Get-TestSnapshot
        $results = @(Test-M365Checklist -Snapshot $snapshot)
        $html = ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result $results -Format Html
        $markdown = ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result $results -Format Markdown
        $html | Should -Match '<h2 id="hand-title">Still to do by hand</h2>'
        $start = $html.IndexOf('id="hand-title"')
        $hand = $html.Substring($start, $html.IndexOf('id="all-title"') - $start)
        @([regex]::Matches($hand, 'href="#check-\d+"')).Count | Should -Be 14
        $markdown | Should -Match '(?s)## Still to do by hand\n\n[^\n]+\n\n(- \d+\. [^\n]+\n){14}'
        foreach ($text in @($html, $markdown)) {
            $text | Should -Match '14 checks are for a person to confirm\. They are listed under (&quot;|")Still to do by hand(&quot;|")\.'
        }
    }
    It 'says which version read the tenant and which one worked out the results, by the name people know' {
        foreach ($text in @($poorHtml, $poorMarkdown)) {
            $text | Should -Match 'Microsoft 365 Checklist Reader\. Read with version \S+\. Evaluated with version \d+\.\d+\.\d+ on \d{1,2} [A-Z][a-z]+ \d{4}\.'
            $text | Should -Not -Match 'm365-checklist-reader'
        }
        $module = Get-Module -Name M365ChecklistReader
        (& $module { Get-ReportToolLine -ReadVersion '0.1.0' -Now ([datetime]::new(2026, 12, 6)) }) | Should -Match '^Microsoft 365 Checklist Reader\. Read with version 0\.1\.0\. Evaluated with version \d+\.\d+\.\d+ on 6 December 2026\.$'
    }
    It 'points to the person who ran the tool, not to nowhere, when a check met a fault' {
        foreach ($text in @($poorHtml, $poorMarkdown)) {
            $text | Should -Not -Match '(?i)please report it'
            $text | Should -Match 'because of a fault in the tool\. Tell the person who ran the tool\.'
        }
    }
    It 'does not make a landmark of every check' {
        $document = New-Object System.Xml.XmlDocument
        $document.LoadXml(($poorHtml -replace '^<!DOCTYPE html>\s*', ''))
        @($document.SelectNodes('//article[@class="check"]')) | Should -HaveCount 18
        @($document.SelectNodes('//article[@aria-label or @aria-labelledby]')) | Should -HaveCount 0
        # The named sections that are left are few.
        @($document.SelectNodes('//section[@aria-label or @aria-labelledby]')).Count | Should -BeLessThan 12
    }
    It 'gives the table of all 24 checks a caption and a header for each row' {
        $document = New-Object System.Xml.XmlDocument
        $document.LoadXml(($poorHtml -replace '^<!DOCTYPE html>\s*', ''))
        $table = $document.SelectSingleNode('//section[@aria-labelledby="all-title"]//table')
        $table.SelectSingleNode('caption').InnerText | Should -Match 'Each check with its status'
        $rows = @($table.SelectNodes('tbody/tr'))
        $rows | Should -HaveCount 24
        foreach ($row in $rows) {
            $row.FirstChild.LocalName | Should -Be 'th'
            $row.FirstChild.GetAttribute('scope') | Should -Be 'row'
        }
    }
    It 'puts the lines that belong to a count under it' {
        $module = Get-Module -Name M365ChecklistReader
        $tree = @(& $module { Get-EvidenceTree -Evidence @('Mailboxes read: 4.', 'Forwarding outside: 2.', 'one', 'two', 'A note.', 'Entries in the report: 57.', 'Newest: today.', 'Holders: 1 of 3. These count.', 'x') })
        (@($tree | ForEach-Object { "$($_.Text)=$(@($_.Items).Count)" }) -join '|') | Should -Be 'Mailboxes read: 4.=0|Forwarding outside: 2.=2|A note.=0|Entries in the report: 57.=0|Newest: today.=0|Holders: 1 of 3. These count.=1'
        # No line is lost and none is said twice.
        (@($tree | ForEach-Object { $_.Text; $_.Items }).Count) | Should -Be 9
        $sixteen = $poorHtml.Substring($poorHtml.IndexOf('id="check-16"'))
        $sixteen = $sixteen.Substring(0, $sixteen.IndexOf('</article>'))
        $sixteen | Should -Match '<li>Forwarding to an address outside the business: 3\.<ul><li>Mailbox cara@example\.org forwards all mail'
        @([regex]::Matches($sixteen, '<ul><li>')).Count | Should -Be 3
        $poorMarkdown | Should -Match '(?m)^- Forwarding to an address outside the business: 3\.\n  - Mailbox cara@example\.org forwards'
    }
    It 'keeps every evidence line of every check in both reports' {
        foreach ($result in @($poorResults | Where-Object { $_.Automation -ne 'Manual' -and @('B9', 'B11') -notcontains $_.Id })) {
            foreach ($line in @($result.Evidence)) {
                $poorHtml.Contains([System.Net.WebUtility]::HtmlEncode($line)) | Should -BeTrue
            }
        }
    }
    It 'says in the Markdown sign-off that the HTML report is the one to print and sign' {
        $poorMarkdown | Should -Match '(?s)### Sign-off\n\n[^\n]+\n\nTo sign this table on paper, print the HTML report, report\.html\.'
    }
    It 'gives every failed check and warning a next step' {
        foreach ($name in @('good-tenant', 'poor-tenant')) {
            foreach ($result in @(Test-M365Checklist -Snapshot (Get-TestSnapshot -Name $name) | Where-Object { $_.Status -in @('Fail', 'Warning') })) {
                $result.NextStep | Should -Not -BeNullOrEmpty
            }
        }
    }
    It 'leaves the list out when nothing failed and nothing needs a look' {
        $snapshot = Get-TestSnapshot
        $html = ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result @(Test-M365Checklist -Snapshot $snapshot) -Format Html
        $html | Should -Not -Match 'What to look at first'
        $html | Should -Match 'No check failed\. 14 still need a person to check\.'
    }
    It 'says near the top which checks an unfinished sign-in affects, and what to try' {
        foreach ($text in @($partialHtml, $partialMarkdown)) {
            $text | Should -Match 'Parts of the read that were missed'
            $text | Should -Match 'Not read: Exchange Online settings\.'
            $text | Should -Match 'The sign-in to Exchange Online did not finish\.'
            $text | Should -Match 'reported it as cancelled\. That also happens when the window closes by itself'
            $text | Should -Match 'Run the read again\. If it happens again, choose another sign-in method'
            $text | Should -Not -Match 'was cancelled before it finished|finish the second sign-in'
            $text.IndexOf('Parts of the read that were missed') | Should -BeLessThan $text.IndexOf('All 24 checks')
        }
        $partialMarkdown | Should -Match 'This affects checks 14, 16, 17 and 18\.'
        $partialMarkdown | Should -Match 'Microsoft Entra ID P1 or P2 is needed\.\*? This affects checks 6, 7 and 8\.'
        $partialMarkdown | Should -Match 'Out of date: application sign-in activity\.'
        $partialMarkdown | Should -Match 'This affects check 10\.'
    }
    It 'says when a step was skipped by choice' {
        $snapshot = Get-TestSnapshot
        $snapshot.sections.dns = [pscustomobject]@{ status = 'Skipped'; reason = 'DNS lookups were skipped by choice.'; data = $null; code = 'Skipped' }
        $snapshot.options.skipDns = $true
        $markdown = ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result @(Test-M365Checklist -Snapshot $snapshot) -Format Markdown
        $markdown | Should -Match 'Not read: DNS records\.\*\* DNS lookups were skipped by choice\. \*\*Run the read again without skipping this step\.\*\* This affects checks 13, 14 and 15\.'
        $markdown | Should -Match 'DNS lookups: skipped by choice\.'
    }
    It 'has no such note when every step was read' {
        $snapshot = Get-TestSnapshot
        $html = ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result @(Test-M365Checklist -Snapshot $snapshot) -Format Html
        $html | Should -Not -Match 'Parts of the read that were missed'
        $html | Should -Match 'None\. Every step was read\.'
    }
    It 'gives the facts of the run, and says so when an older snapshot does not hold one' {
        foreach ($text in @($poorHtml, $poorMarkdown)) {
            $text | Should -Match 'Example Supplies Ltd'
            $text | Should -Match 'example\.org'
            $text | Should -Match '30 November 2026, 09:00 UTC'
            $text | Should -Match 'Sign-in logs: the last 30 days, up to 5000 entries\.'
        }
        $poorMarkdown | Should -Match '(?m)^- Read by: not recorded$'
        $poorHtml | Should -Match '<dt>Read by</dt><dd>not recorded</dd>'
    }
    It 'names the account that made the read when the snapshot holds it' {
        $snapshot = Get-TestSnapshot
        $snapshot | Add-Member -NotePropertyName signedInAs -NotePropertyValue 'reader@example.com'
        $markdown = ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result @(Test-M365Checklist -Snapshot $snapshot) -Format Markdown
        $markdown | Should -Match '(?m)^- Read by: reader@example\.com$'
    }
    It 'still makes a report from a snapshot with almost nothing in it' {
        $empty = [pscustomobject]@{ schemaVersion = 1; sections = [pscustomobject]@{} }
        $results = @(Test-M365Checklist -Snapshot $empty)
        foreach ($format in @('Markdown', 'Html')) {
            $text = ConvertTo-M365ChecklistReport -Snapshot $empty -Result $results -Format $format
            $text | Should -Match 'Unknown tenant'
            $text | Should -Match 'not recorded'
        }
    }
}

Describe 'What the reports say about each check' {
    BeforeAll {
        $good = Get-TestSnapshot
        $goodResults = @(Test-M365Checklist -Snapshot $good)
        $goodHtml = ConvertTo-M365ChecklistReport -Snapshot $good -Result $goodResults -Format Html
        $goodMarkdown = ConvertTo-M365ChecklistReport -Snapshot $good -Result $goodResults -Format Markdown
        $poor = Get-TestSnapshot -Name 'poor-tenant'
        $poorResults = @(Test-M365Checklist -Snapshot $poor)
        $poorHtml = ConvertTo-M365ChecklistReport -Snapshot $poor -Result $poorResults -Format Html
        $poorMarkdown = ConvertTo-M365ChecklistReport -Snapshot $poor -Result $poorResults -Format Markdown
    }

    It 'says that a pass on a partly automated check covers what the tool can measure' {
        $one = @($goodResults | Where-Object { $_.Id -eq 'A1' })[0]
        $one.Status | Should -Be 'Pass'
        $one.StatusLabel | Should -Be 'Pass: the part the tool can measure'
        $one.ToConfirm | Should -Match 'Review the list with the business'
        $one.Detail | Should -Be "$($one.Finding) $($one.ToConfirm)"
        $goodMarkdown | Should -Match '(?m)^- Status: \*\*Pass: the part the tool can measure\*\*\n- Still to confirm: The tool cannot tell whether each person should hold the role'
        $goodHtml | Should -Match 'Pass: the part the tool can measure</span>\n<p><span class="label">Still to confirm:</span> The tool cannot tell'
    }
    It 'says the same in the table of all 24 checks, in both formats' {
        $goodHtml | Should -Match '<th scope="row" class="num">1</th><td class="status"><span class="tag s-Pass">.*?Pass: the part the tool can measure</span></td>'
        $goodHtml | Should -Match '<th scope="row" class="num">6</th><td class="status"><span class="tag s-Pass">.*?</svg>Pass</span></td>'
        $goodMarkdown | Should -Match '(?m)^\| 1 \| Pass: the part the tool can measure \| '
        $goodMarkdown | Should -Match '(?m)^\| 6 \| Pass \| '
    }
    It 'keeps the plain word for a pass on a fully automated check' {
        @($goodResults | Where-Object { $_.Id -eq 'A6' })[0].StatusLabel | Should -Be 'Pass'
    }
    It 'leaves the machine values of the statuses as they are' {
        foreach ($result in @($goodResults) + @($poorResults)) {
            $result.Status | Should -BeIn @('Pass', 'Fail', 'Warning', 'Manual', 'NotAvailable', 'Error')
        }
        @($poorResults | Where-Object { $_.Status -eq 'NotAvailable' })[0].StatusLabel | Should -Be 'Not available'
    }
    It 'keeps every field that results had before, and adds the new ones after them' {
        $names = @($goodResults[0].PSObject.Properties.Name)
        ($names[0..11] -join ',') | Should -Be 'Id,Number,Group,GroupTitle,Title,Status,Evidence,Detail,CisReference,Licence,Automation,DataSource'
        ($names[12..17] -join ',') | Should -Be 'StatusLabel,Finding,ToConfirm,NextStep,ReasonCode,Data'
    }
    It 'shows one application table for checks 9 to 11, with the broadest access first' {
        $poorHtml | Should -Match '<table class="apps">'
        @([regex]::Matches($poorHtml, '<table class="apps">')).Count | Should -Be 1
        @([regex]::Matches($poorHtml, 'href="#applications"')).Count | Should -Be 3
        $table = $poorHtml.Substring($poorHtml.IndexOf('<table class="apps">'))
        $table = $table.Substring(0, $table.IndexOf('</table>'))
        $table.IndexOf('Old Mail Migration') | Should -BeLessThan $table.IndexOf('Calendar Helper')
        $table | Should -Match '<td>cccc0005</td><td>Another organisation</td>'
        $table | Should -Match '<td>cccccccc</td><td>This tenant</td>'
        $table | Should -Match '<td>14d82eec</td><td>Microsoft</td>'
        $table | Should -Match 'Microsoft application\. This tool signs in through it\.'
        $table | Should -Match '<strong>full_access_as_app</strong>'
        $table | Should -Match 'Microsoft Graph:</span> Mail\.Read, offline_access<br /><span class="small">Consented by 2 users, each for themselves</span>'
        $table | Should -Match '<th scope="col">Last sign-in</th>'
        $table | Should -Match '1 February 2023, more than 90 days ago'
        $table | Should -Match '<td colspan="6"><span class="label">No permissions granted \(2\):</span> Old Notes Tool \(ID cccc0006\); Team Wiki \(ID cccc0007\)</td>'
    }
    It 'shows the same application table in Markdown' {
        $poorMarkdown | Should -Match '(?m)^### Applications in this tenant$'
        $poorMarkdown | Should -Match '(?m)^\| Sales Connector \| cccc0005 \| Another organisation \| '
        $poorMarkdown | Should -Match '\*\*full\\_access\\_as\\_app\*\*'
        $poorMarkdown | Should -Match '(?m)^No permissions granted \(2\): Old Notes Tool \(ID cccc0006\); Team Wiki \(ID cccc0007\)$'
    }
    It 'names the user who gave a permission when the snapshot holds the name' {
        $snapshot = Get-TestSnapshot -Name 'poor-tenant'
        $helper = @($snapshot.sections.servicePrincipals.data.items | Where-Object { $_.displayName -eq 'Calendar Helper' })[0]
        $helper.delegatedPermissions[0] | Add-Member -NotePropertyName principalUpn -NotePropertyValue 'cara@example.org'
        $markdown = ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result @(Test-M365Checklist -Snapshot $snapshot) -Format Markdown
        $markdown | Should -Match 'Microsoft Graph: [^|;]*\. Consented by cara@example\.org, for themselves'
        # No name is followed by a second colon.
        $markdown | Should -Not -Match 'cara@example\.org:'
        $markdown | Should -Not -Match 'each for themselves:'
    }
    It 'reads well when an administrator, one user or several users consented' {
        $poorMarkdown | Should -Match 'Consented by an administrator, for all users'
        $poorMarkdown | Should -Match 'Consented by 2 users, each for themselves'
        ($poorMarkdown -cmatch 'Consented by An ') | Should -BeFalse
        $snapshot = Get-TestSnapshot -Name 'poor-tenant'
        $helper = @($snapshot.sections.servicePrincipals.data.items | Where-Object { $_.displayName -eq 'Calendar Helper' })[0]
        $own = @($helper.delegatedPermissions | Where-Object { $_.consentType -ne 'AllPrincipals' })
        $own.Count | Should -BeGreaterThan 1
        $own[0] | Add-Member -NotePropertyName principalUpn -NotePropertyValue 'cara@example.org'
        $own[1] | Add-Member -NotePropertyName principalUpn -NotePropertyValue 'dan@example.org'
        $html = ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result @(Test-M365Checklist -Snapshot $snapshot) -Format Html
        $html | Should -Match 'Consented by cara@example\.org, dan@example\.org, each for themselves'
    }
    It 'puts no full stop inside the brackets after the name of an application' {
        $poorMarkdown | Should -Match '\(Microsoft application\. This tool signs in through it\) \|'
        $poorMarkdown | Should -Not -Match '\.\) \|'
        $snapshot = Get-TestSnapshot -Name 'poor-tenant'
        $tool = @($snapshot.sections.servicePrincipals.data.items | Where-Object { $_.appId -eq '14d82eec-204b-4c2f-b7e8-296a70dab67e' })[0]
        $tool.appId = '00000003-0000-0000-c000-000000000000'
        $markdown = ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result @(Test-M365Checklist -Snapshot $snapshot) -Format Markdown
        $markdown | Should -Match '\(Microsoft application\) \|'
        $markdown | Should -Not -Match 'Microsoft application\.\)'
    }
    It 'leaves the last sign-in column out, and says once why, when no sign-in is known' {
        $partial = Get-TestPartialSnapshot
        $partialResult = @(Test-M365Checklist -Snapshot $partial)
        $partialHtml = ConvertTo-M365ChecklistReport -Snapshot $partial -Result $partialResult -Format Html
        $partialMarkdown = ConvertTo-M365ChecklistReport -Snapshot $partial -Result $partialResult -Format Markdown
        foreach ($text in @($partialHtml, $partialMarkdown)) {
            # 'Not known' was the text of every cell in the column.
            ($text -cmatch '(\| |<td>)Not known') | Should -BeFalse
            @([regex]::Matches($text, 'The last sign-in of each application is not shown, because the sign-in activity report could not be used\.')).Count | Should -Be 1
        }
        $partialMarkdown | Should -Match '(?m)^\| Application \| Short ID \| Publisher \| Application permissions \| Delegated permissions, and who consented \|$'
        $partialMarkdown | Should -Match 'Check 10 says why\.'
        $partialHtml | Should -Not -Match '<th scope="col">Last sign-in</th>'
        $partialHtml | Should -Match '<a href="#check-10">Check 10</a> says why\.'
        $partialHtml | Should -Match '<td colspan="5"><span class="label">No permissions granted'
        # Every row of the table has as many cells as the head.
        $table = $partialMarkdown.Substring($partialMarkdown.IndexOf('| Application | Short ID'))
        $table = ($table -split "`n`n", 2)[0]
        foreach ($line in @($table -split "`n")) { @([regex]::Matches($line, '(?<!\\)\|')).Count | Should -Be 6 }
        # With sign-ins known, the column is there and the sentence is not.
        $poorMarkdown | Should -Match '\| Last sign-in \|'
        $poorMarkdown | Should -Not -Match 'is not shown, because'
    }
    It 'says the label of the missed steps once under About this read' {
        $partial = Get-TestPartialSnapshot
        $partialResult = @(Test-M365Checklist -Snapshot $partial)
        $partialHtml = ConvertTo-M365ChecklistReport -Snapshot $partial -Result $partialResult -Format Html
        $partialMarkdown = ConvertTo-M365ChecklistReport -Snapshot $partial -Result $partialResult -Format Markdown
        $partialMarkdown | Should -Match '(?m)^- Steps not read: the report of registered sign-in methods and sign-in logs; Exchange Online settings; eligible \(just in time\) role assignments\.$'
        $partialMarkdown | Should -Match '(?m)^- Out of date: application sign-in activity\.$'
        $partialMarkdown | Should -Not -Match 'Steps not read: Not read'
        $facts = $partialHtml.Substring($partialHtml.IndexOf('<dl class="facts">'))
        $facts = $facts.Substring(0, $facts.IndexOf('</dl>'))
        $facts | Should -Match '<dt>Steps not read</dt><dd>the report of registered sign-in methods and sign-in logs;<br />Exchange Online settings;<br />eligible \(just in time\) role assignments\.</dd>'
        $facts | Should -Match '<dt>Out of date</dt><dd>application sign-in activity\.</dd>'
        $facts | Should -Not -Match 'Not read:|Out of date:'
        # The full section keeps its own labels.
        $partialMarkdown | Should -Match '\*\*Not read: Exchange Online settings\.\*\*'
        $goodMarkdown = ConvertTo-M365ChecklistReport -Snapshot (Get-TestSnapshot) -Result @(Test-M365Checklist -Snapshot (Get-TestSnapshot)) -Format Markdown
        $goodMarkdown | Should -Match '(?m)^- Steps not read: None\. Every step was read\.$'
        $goodMarkdown | Should -Not -Match '(?m)^- Out of date:'
    }
    It 'says once under About this read when the reading account is a Global Administrator' {
        $snapshot = Get-TestSnapshot
        $snapshot | Add-Member -NotePropertyName signedInAs -NotePropertyValue 'ada@example.com' -Force
        $results = @(Test-M365Checklist -Snapshot $snapshot)
        $markdown = ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result $results -Format Markdown
        $html = ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result $results -Format Html
        $markdown | Should -Match '(?m)^- Read by: ada@example\.com\. This account holds the Global Administrator role\. The read needs only read access\. The Global Reader role is enough for everything except the inbox rules of check 16, as Microsoft documents\. We have not tested this\.$'
        $html | Should -Match '<dt>Read by</dt><dd>ada@example\.com<br />This account holds the Global Administrator role\. The read needs only read access\. The Global Reader role is enough for everything except the inbox rules of check 16, as Microsoft documents\. We have not tested this\.</dd>'
        foreach ($text in @($markdown, $html)) {
            @([regex]::Matches($text, 'This account holds the Global Administrator role')).Count | Should -Be 1
            @([regex]::Matches($text, 'is one of these Global Administrators')).Count | Should -Be 1
        }
        $snapshot | Add-Member -NotePropertyName signedInAs -NotePropertyValue 'reader@example.com' -Force
        (ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result @(Test-M365Checklist -Snapshot $snapshot) -Format Markdown) | Should -Not -Match 'Global Reader role is enough'
    }
    It 'gives checks 9 to 11 their own status and a short finding' {
        foreach ($number in 9..11) {
            $section = $poorHtml.Substring($poorHtml.IndexOf("id=""check-$number"""))
            $section = $section.Substring(0, $section.IndexOf('</article>'))
            $section | Should -Match '<span class="tag s-(Manual|Warning)">'
            $section | Should -Match 'application table'
        }
        $nine = $poorHtml.Substring($poorHtml.IndexOf('id="check-9"'))
        $nine = $nine.Substring(0, $nine.IndexOf('</article>'))
        $nine | Should -Not -Match 'Sales Connector'
        $nine | Should -Match 'Applications listed: 9\.'
        # Check 10 keeps its own lines, because the table has no sign-in date for an
        # application with no permissions.
        $ten = $poorHtml.Substring($poorHtml.IndexOf('id="check-10"'))
        $ten = $ten.Substring(0, $ten.IndexOf('</article>'))
        $ten | Should -Match 'With no sign-in in the last 90 days: 2\.'
        $ten | Should -Match '\(ID cccc'
    }
    It 'still gives every line when results are passed in without the table' {
        $old = @($poorResults | ForEach-Object { $_ | Select-Object -Property Id, Number, Group, GroupTitle, Title, Status, Evidence, Detail, CisReference, Licence, Automation, DataSource })
        foreach ($format in @('Markdown', 'Html')) {
            $text = ConvertTo-M365ChecklistReport -Snapshot $poor -Result $old -Format $format
            $text | Should -Match 'Sales Connector \(ID cccc0005\)'
            $text | Should -Not -Match 'Applications in this tenant'
            $text | Should -Match 'Not available'
            $text | Should -Match 'Fewer than 2 users hold Global Administrator'
        }
    }
    It 'puts checks 19 to 24 into one sign-off table with room to write' {
        $table = $goodHtml.Substring($goodHtml.IndexOf('<table class="signoff">'))
        $table = $table.Substring(0, $table.IndexOf('</table>'))
        @([regex]::Matches($table, '<tr id="check-\d+">')).Count | Should -Be 6
        @([regex]::Matches($table, '<td class="fill"></td>')).Count | Should -Be 18
        $table | Should -Match 'Confirmed by</th><th scope="col">Date</th><th scope="col">Note'
        $table | Should -Match 'Restore one mailbox with the business to a separate place, never over the live mailbox'
        $goodMarkdown | Should -Match '(?m)^\| Check \| Status \| What to confirm \| Confirmed by \| Date \| Note \|$'
        $goodMarkdown | Should -Match '(?m)^\| 24\. One mailbox is restored with the business, and the date is recorded\. \| Manual check \| Restore one mailbox.* \|  \|  \|  \|$'
    }
    It 'keeps the status of checks 19 to 24 in the summary' {
        foreach ($number in 19..24) {
            $goodMarkdown | Should -Match "(?m)^\| $number \| Manual check \| "
        }
    }
    It 'has the same headings in both reports' {
        foreach ($heading in @('About this read', 'Summary', 'What to look at first', 'Parts of the read that were missed', 'All 24 checks', 'Applications in this tenant', 'Sign-off', 'About the CIS references')) {
            $poorHtml | Should -Match ">$heading</h[23]>"
            $poorMarkdown | Should -Match "(?m)^###? $heading$"
        }
    }
}

Describe 'Writing rules' {
    It 'uses plain ASCII in every source and test file' {
        $root = Get-TestRepositoryRoot
        $files = @(Get-ChildItem -LiteralPath $root -Recurse -File | Where-Object { $_.FullName -notmatch '[\\/]\.git[\\/]' -and $_.Extension -in @('.ps1', '.psm1', '.psd1', '.md', '.yml', '.json', '.xaml', '.cmd') })
        $files.Count | Should -BeGreaterThan 10
        # French and Arabic words are held in two places only: a language file of
        # the table, and the list of terms beside the glossary. Both are data.
        $otherLetters = '[\\/](src[\\/]M365ChecklistReader[\\/]Data[\\/]Strings[\\/](fr|ar)\.json|docs[\\/]translation-glossary\.json)$'
        foreach ($file in $files) {
            if ($file.FullName -match $otherLetters) { continue }
            $text = Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8
            $bad = [regex]::Match($text, '[^\x00-\x7F]')
            if ($bad.Success) {
                throw "Non-ASCII character U+$('{0:X4}' -f [int][char]$bad.Value) in $($file.Name). Long dashes and curly quotes are not used in this repository."
            }
        }
    }
    It 'makes no claim the tool cannot back up' {
        $root = Get-TestRepositoryRoot
        $files = @(Get-ChildItem -LiteralPath $root -Recurse -File | Where-Object { $_.FullName -notmatch '[\\/](\.git|tests)[\\/]' -and $_.Extension -in @('.ps1', '.psm1', '.psd1', '.md', '.xaml', '.cmd') })
        foreach ($file in $files) {
            $text = Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8
            $text | Should -Not -Match '(?i)\b(compliant|compliance|certified|guarantee[sd]?|bulletproof|military.grade)\b'
        }
    }
}

Describe 'Text from the tenant cannot dress itself up in a report' {
    BeforeAll {
        # The functions that clean text are not exported, so they are called inside the module.
        function Get-TestCleanText {
            param([string]$Kind, [string]$Text)
            & (Get-Module -Name M365ChecklistReader) {
                param($kind, $text)
                switch ($kind) {
                    'Markdown' { ConvertTo-MarkdownText -Text $text }
                    'Html' { ConvertTo-HtmlText -Text $text }
                    'Message' { ConvertTo-SafeMessage -Text $text }
                    default { ConvertTo-SafeText -Text $text }
                }
            } $Kind $Text
        }
    }
    It 'escapes a tilde in Markdown, so that a name cannot strike text through' {
        Get-TestCleanText -Kind Markdown -Text 'Old ~~policy~~ name' | Should -BeExactly 'Old \~\~policy\~\~ name'
    }
    It 'stops <Name> from becoming a link in Markdown' -ForEach @(
        @{ Name = 'a mailto address'; Text = 'Write to mailto:help@example.net now'; Expected = 'Write to mailto[:]help@example.net now' }
        @{ Name = 'a mailto address in capitals'; Text = 'MAILTO:help@example.net'; Expected = 'MAILTO[:]help@example.net' }
        @{ Name = 'an xmpp address'; Text = 'xmpp:help@example.net'; Expected = 'xmpp[:]help@example.net' }
    ) {
        (Get-TestCleanText -Kind Markdown -Text $Text).Replace('\[', '[').Replace('\]', ']') | Should -BeExactly $Expected
    }
    It 'leaves mailto alone where no viewer makes a link of it: <Text>' -ForEach @(
        @{ Text = 'notmailto:x' }
        @{ Text = 'v=DMARC1; p=none; rua=mailto:dmarc@example.org' }
    ) {
        Get-TestCleanText -Kind Markdown -Text $Text | Should -BeExactly $Text
    }
    It 'stops mailto after <Name>' -ForEach @(
        @{ Name = 'a round bracket'; Text = '(mailto:a@example.net)'; Expected = '(mailto\[:\]a@example.net)' }
        @{ Name = 'a star'; Text = '*mailto:a@example.net'; Expected = '\*mailto\[:\]a@example.net' }
        @{ Name = 'a tilde'; Text = '~mailto:a@example.net'; Expected = '\~mailto\[:\]a@example.net' }
        @{ Name = 'an underscore'; Text = '_mailto:a@example.net'; Expected = '\_mailto\[:\]a@example.net' }
    ) {
        Get-TestCleanText -Kind Markdown -Text $Text | Should -BeExactly $Expected
    }
    It 'takes <Name> out of text from the tenant' -ForEach @(
        @{ Name = 'a right-to-left override'; Code = 0x202E }
        @{ Name = 'a left-to-right override'; Code = 0x202D }
        @{ Name = 'a right-to-left embedding'; Code = 0x202B }
        @{ Name = 'a pop of direction'; Code = 0x202C }
        @{ Name = 'a right-to-left isolate'; Code = 0x2067 }
        @{ Name = 'a pop of an isolate'; Code = 0x2069 }
        @{ Name = 'a right-to-left mark'; Code = 0x200F }
        @{ Name = 'a zero width space'; Code = 0x200B }
        @{ Name = 'a zero width joiner'; Code = 0x200D }
        @{ Name = 'a word joiner'; Code = 0x2060 }
        @{ Name = 'a byte order mark'; Code = 0xFEFF }
        @{ Name = 'a soft hyphen'; Code = 0x00AD }
        @{ Name = 'an Arabic letter mark'; Code = 0x061C }
    ) {
        # PowerShell compares text in a way that passes over these characters, so
        # the test compares character by character.
        $text = 'Invoice' + [string][char]$Code + 'Sync'
        foreach ($kind in @('Safe', 'Markdown', 'Html', 'Message')) {
            [string]::CompareOrdinal([string](Get-TestCleanText -Kind $kind -Text $text), 'InvoiceSync') | Should -Be 0
        }
    }
    It 'turns <Name> into a space' -ForEach @(
        @{ Name = 'a line separator'; Code = 0x2028 }
        @{ Name = 'a paragraph separator'; Code = 0x2029 }
        @{ Name = 'a next line character'; Code = 0x0085 }
        @{ Name = 'a vertical tab'; Code = 0x000B }
        @{ Name = 'a form feed'; Code = 0x000C }
    ) {
        [string]::CompareOrdinal([string](Get-TestCleanText -Kind Safe -Text ('Invoice' + [string][char]$Code + 'Sync')), 'Invoice Sync') | Should -Be 0
    }
    It 'takes out other control characters' {
        Get-TestCleanText -Kind Safe -Text ('Invoice' + [string][char]0x0001 + [string][char]0x001B + [string][char]0x007F + 'Sync') | ForEach-Object { [string]::CompareOrdinal([string]$_, 'InvoiceSync') } | Should -Be 0
    }
    It 'keeps letters of other scripts, and accents' {
        $name = 'Caf' + [string][char]0x00E9 + ' ' + [string][char]0x0645 + [string][char]0x0631 + [string][char]0x062D
        [string]::CompareOrdinal([string](Get-TestCleanText -Kind Safe -Text $name), $name) | Should -Be 0
    }
    It 'keeps both reports free of those characters when a name holds them' {
        $snapshot = Get-TestSnapshot -Name 'poor-tenant'
        $app = @($snapshot.sections.servicePrincipals.data.items | Where-Object { $_.appId -ne '14d82eec-204b-4c2f-b7e8-296a70dab67e' })[0]
        $app.displayName = 'Pay' + [string][char]0x202E + 'roll' + [string][char]0x200B + ' ~~x~~ mailto:a@example.net'
        $results = @(Test-M365Checklist -Snapshot $snapshot)
        foreach ($format in @('Markdown', 'Html')) {
            $report = ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result $results -Format $format
            $report | Should -Not -Match '[\u202A-\u202E\u2066-\u2069\u200B-\u200F\uFEFF]'
            $report | Should -Match 'Payroll'
        }
        $markdown = ConvertTo-M365ChecklistReport -Snapshot $snapshot -Result $results -Format Markdown
        $markdown | Should -Not -Match '(?<!\\)~'
        $markdown | Should -Not -Match 'mailto:'
    }
}

Describe 'The label that says an application is Microsoft''s' {
    BeforeAll {
        $module = Get-Module -Name M365ChecklistReader
    }
    It 'comes before the name, in square brackets' {
        $row = [pscustomobject]@{ Name = 'Graph Explorer'; ShortId = 'de8bc8b5'; IsMicrosoft = $true; IsToolSignInApp = $false }
        & $module { param($row) Get-AppLabel $row } $row | Should -BeExactly '[Microsoft application] Graph Explorer (ID de8bc8b5)'
        $row.IsToolSignInApp = $true
        & $module { param($row) Get-AppLabel $row } $row | Should -BeExactly '[Microsoft application. This tool signs in through it.] Graph Explorer (ID de8bc8b5)'
    }
    It 'cannot be imitated by a name: <Name>' -ForEach @(
        @{ Name = 'Payroll [Microsoft application]'; Expected = 'Payroll (Microsoft application) (ID 12345678)' }
        @{ Name = '[Microsoft application] Payroll'; Expected = '(Microsoft application) Payroll (ID 12345678)' }
        @{ Name = '[Microsoft application. This tool signs in through it.] Payroll'; Expected = '(Microsoft application. This tool signs in through it.) Payroll (ID 12345678)' }
    ) {
        $row = [pscustomobject]@{ Name = $Name; ShortId = '12345678'; IsMicrosoft = $false; IsToolSignInApp = $false }
        $label = & $module { param($row) Get-AppLabel $row } $row
        $label | Should -BeExactly $Expected
        $label | Should -Not -Match '[\[\]]'
    }
    It 'shows no square bracket in the evidence for an application that is not Microsoft''s' {
        $snapshot = Get-TestSnapshot -Name 'poor-tenant'
        $app = @($snapshot.sections.servicePrincipals.data.items | Where-Object { $_.appId -ne '14d82eec-204b-4c2f-b7e8-296a70dab67e' -and $_.appOwnerOrganizationId -ne 'f8cdef31-a31e-4b4a-93e4-5f571e91255a' })[0]
        $app.displayName = 'Helper [Microsoft application]'
        $lines = @(Test-M365Checklist -Snapshot $snapshot | Where-Object { $_.Id -match '^B' } | ForEach-Object { $_.Evidence }) | Where-Object { $_ -match 'Helper' }
        @($lines).Count | Should -BeGreaterThan 0
        foreach ($line in @($lines)) { $line | Should -Not -Match 'Helper \[Microsoft application\]' }
    }
}
