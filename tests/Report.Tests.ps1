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
        $html | Should -Not -Match '(?i)\b(src|href)\s*='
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
        $markdown | Should -Match '2026-11-30T09:00:00Z'
        $html | Should -Match 'Example Trading Ltd'
    }
    It 'lists all 24 checks in both formats' {
        foreach ($number in 1..24) {
            $markdown | Should -Match "(?m)^### $number\. "
            $html | Should -Match "<h3>$number\. "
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

Describe 'Writing rules' {
    It 'uses plain ASCII in every source and test file' {
        $root = Get-TestRepositoryRoot
        $files = @(Get-ChildItem -LiteralPath $root -Recurse -File | Where-Object { $_.FullName -notmatch '[\\/]\.git[\\/]' -and $_.Extension -in @('.ps1', '.psm1', '.psd1', '.md', '.yml', '.json', '.xaml', '.cmd') })
        $files.Count | Should -BeGreaterThan 10
        foreach ($file in $files) {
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
