# The commands on docs/remove-one-approval.md, run with a stand-in for Microsoft Graph.
# They are documentation. The tool must not hold them, and nothing here reaches a tenant:
# the two commands that sign in and out are read as text and never run.

BeforeDiscovery {
    $Kinds = @('PATCH', 'DELETE', 'POST', 'PUT')
}

BeforeAll {
    . (Join-Path -Path $PSScriptRoot -ChildPath 'TestHelpers.ps1')
    $root = Get-TestRepositoryRoot
    $page = (Get-Content -LiteralPath (Join-Path -Path $root -ChildPath 'docs\remove-one-approval.md') -Raw -Encoding UTF8) -replace "`r`n", "`n"
    $blocks = @([regex]::Matches($page, '(?ms)^ *```powershell\n(.*?)^ *```') | ForEach-Object { $_.Groups[1].Value })

    $app = '00000000-0000-0000-0000-0000000000a1'
    $otherApp = '00000000-0000-0000-0000-0000000000a2'
    $reader = '00000000-0000-0000-0000-0000000000b1'
    $colleague = '00000000-0000-0000-0000-0000000000b2'
    $four = 'Directory.Read.All Policy.Read.All RoleManagement.Read.Directory AuditLog.Read.All'

    function Get-TestApproval {
        param($Id, $Client, $Principal, $Kind, $Scope)
        return [pscustomobject]@{ id = $Id; clientId = $Client; principalId = $Principal; consentType = $Kind; resourceId = 'graph'; scope = $Scope }
    }
    function Invoke-TestPage {
        # Runs steps 1, 3, 4 and 3 again for one person, as the page says.
        param([string]$Person, [switch]$OwnExtra)
        # Only the stand-in may answer. Without it nothing is run.
        (Get-Command -Name Invoke-MgGraphRequest).CommandType | Should -Be 'Function'
        $first = $blocks[0].Replace('OBJECT ID OF THE APPLICATION', $app).Replace('OBJECT ID OF THE PERSON', $Person)
        if ($OwnExtra) { $first += "`n" + ($blocks[4] -replace 'YOUR OWN OBJECT ID', $Person) }
        . ([scriptblock]::Create($first))
        . ([scriptblock]::Create($blocks[2])) | Out-Null
        $before = @($approvals)
        $said = @(. ([scriptblock]::Create($blocks[3])))
        . ([scriptblock]::Create($blocks[2])) | Out-Null
        return [pscustomobject]@{ Before = $before; Said = ($said -join ' '); After = @($approvals) }
    }
}

Describe 'The page on removing the approval of one person' {
    BeforeEach {
        $global:TestGrant = @(
            (Get-TestApproval 'reader' $app $reader 'Principal' " openid profile User.Read $four Mail.Read")
            (Get-TestApproval 'colleague' $app $colleague 'Principal' $four)
            (Get-TestApproval 'everyone' $app $null 'AllPrincipals' $four)
            (Get-TestApproval 'other-app' $otherApp $reader 'Principal' $four)
        )
        $global:TestRequest = New-Object 'System.Collections.Generic.List[object]'
        # The stand-in ignores the filter on purpose, so that the page's own check is tested.
        function global:Invoke-MgGraphRequest {
            param($Method, $Uri, $Body, $ContentType, $OutputType)
            $global:TestRequest.Add([pscustomobject]@{ Method = [string]$Method; Uri = [string]$Uri; Body = [string]$Body })
            $id = ([string]$Uri -split '/')[-1]
            switch ([string]$Method) {
                'GET' { return [pscustomobject]@{ value = @($global:TestGrant) } }
                'PATCH' { @($global:TestGrant | Where-Object { $_.id -eq $id })[0].scope = (ConvertFrom-Json $Body).scope }
                'DELETE' { $global:TestGrant = @($global:TestGrant | Where-Object { $_.id -ne $id }) }
                default { throw "Not expected: $Method" }
            }
        }
    }
    AfterEach {
        Remove-Item -Path 'Function:\Invoke-MgGraphRequest' -ErrorAction SilentlyContinue
        Remove-Variable -Name TestGrant, TestRequest -Scope Global -ErrorAction SilentlyContinue
    }

    It 'has the six blocks of commands in the order of its steps, and each one can be read by PowerShell' {
        $blocks | Should -HaveCount 6
        foreach ($block in $blocks) {
            $errors = $null
            [void][System.Management.Automation.Language.Parser]::ParseInput($block, [ref]$null, [ref]$errors)
            @($errors) | Should -HaveCount 0
        }
        # Pasted into a window, a line that starts with else or elseif would be run by itself.
        $page | Should -Not -Match '(?m)^\s*else'
        $blocks[1].Trim() | Should -BeExactly "Connect-MgGraph -Scopes 'DelegatedPermissionGrant.ReadWrite.All' -ContextScope Process"
        $blocks[5].Trim() | Should -BeExactly 'Disconnect-MgGraph'
    }
    It 'takes out the four permissions of that person only, and leaves the rest of the approval' {
        $run = Invoke-TestPage -Person $reader
        $run.Before | Should -HaveCount 1
        $run.Before[0].Remove | Should -BeExactly $four
        $run.Before[0].Stay | Should -BeExactly 'openid profile User.Read Mail.Read'
        $run.After[0].Remove | Should -BeExactly ''
        $run.After[0].Stay | Should -BeExactly 'openid profile User.Read Mail.Read'
        @($global:TestRequest | Where-Object { $_.Method -ne 'GET' } | ForEach-Object { "$($_.Method) $($_.Uri)" }) | Should -Be @('PATCH https://graph.microsoft.com/v1.0/oauth2PermissionGrants/reader')
        foreach ($id in @('colleague', 'everyone', 'other-app')) { @($global:TestGrant | Where-Object { $_.id -eq $id })[0].scope | Should -BeExactly $four }
    }
    It 'deletes the approval of that person only when it holds nothing else' {
        $run = Invoke-TestPage -Person $colleague
        $run.After | Should -HaveCount 0
        (@($global:TestGrant | ForEach-Object { $_.id }) -join ',') | Should -Be 'reader,everyone,other-app'
    }
    It 'changes nothing when the person has no approval, or when two approvals match' {
        (Invoke-TestPage -Person '00000000-0000-0000-0000-0000000000b9').Said | Should -Match '^Nothing was changed\.'
        $global:TestGrant += Get-TestApproval 'second' $app $colleague 'Principal' $four
        (Invoke-TestPage -Person $colleague).Said | Should -Match '^Nothing was changed\.'
        @($global:TestRequest | Where-Object { $_.Method -ne 'GET' }) | Should -HaveCount 0
        $global:TestGrant | Should -HaveCount 5
    }
    It 'takes out the extra permission of the administrator and nothing else' {
        $global:TestGrant[0].scope = 'openid User.Read DelegatedPermissionGrant.ReadWrite.All Mail.Read'
        $run = Invoke-TestPage -Person $reader -OwnExtra
        $run.Before[0].Remove | Should -BeExactly 'DelegatedPermissionGrant.ReadWrite.All'
        $global:TestGrant[0].scope | Should -BeExactly 'openid User.Read Mail.Read'
    }
    It 'asks Microsoft Graph with the filter for one person and one application' {
        Invoke-TestPage -Person $reader | Out-Null
        [uri]::UnescapeDataString($global:TestRequest[0].Uri) | Should -BeExactly "https://graph.microsoft.com/v1.0/oauth2PermissionGrants?`$filter=clientId eq '$app' and principalId eq '$reader' and consentType eq 'Principal'"
    }
    It 'names the four permissions that the tool asks for, and one more that the steps need' {
        $data = Get-Content -LiteralPath (Join-Path -Path $root -ChildPath 'src\M365ChecklistReader\Data\GraphScopes.psd1') -Raw
        $scopes = @([regex]::Matches($data, "(?m)^\s*Scope\s*=\s*'([^']+)'") | ForEach-Object { $_.Groups[1].Value })
        $listed = @([regex]::Matches($blocks[0], "'([A-Za-z]+\.[A-Za-z.]+)'") | ForEach-Object { $_.Groups[1].Value })
        ($listed | Sort-Object) | Should -Be ($scopes | Sort-Object)
        @([regex]::Matches($page, '[A-Za-z]+\.ReadWrite[A-Za-z.]*') | ForEach-Object { $_.Value.TrimEnd('.') } | Select-Object -Unique) | Should -Be @('DelegatedPermissionGrant.ReadWrite.All')
    }
    It 'says that it was not tried, and that the tool never does this' {
        $page | Should -Match '\*\*Not tried by us\.\*\*'
        $page | Should -Match '\*\*The tool never does this\.\*\*'
        (Get-Content -LiteralPath (Join-Path -Path $root -ChildPath 'docs\for-the-administrator.md') -Raw) | Should -Match ([regex]::Escape('](remove-one-approval.md)'))
    }
    It 'is not in the tool: no request of the kind <_>, and not the extra permission' -ForEach $Kinds {
        $kind = $_
        $files = @(Get-ChildItem -LiteralPath (Join-Path -Path $root -ChildPath 'src'), (Join-Path -Path $root -ChildPath 'tools') -Recurse -File -Include '*.ps1', '*.psm1', '*.psd1')
        $files.Count | Should -BeGreaterThan 20
        foreach ($file in $files) {
            $text = Get-Content -LiteralPath $file.FullName -Raw
            $text | Should -Not -Match "(?i)-Method\s+['""]?$kind\b" -Because $file.Name
            $text | Should -Not -Match 'DelegatedPermissionGrant' -Because $file.Name
        }
    }
}
