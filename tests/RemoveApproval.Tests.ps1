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
        param([string]$Person)
        # Only the stand-in may answer. Without it nothing is run.
        (Get-Command -Name Invoke-MgGraphRequest).CommandType | Should -Be 'Function'
        $first = $blocks[0].Replace('OBJECT ID OF THE APPLICATION', $app).Replace('OBJECT ID OF THE PERSON', $Person)
        . ([scriptblock]::Create($first))
        . ([scriptblock]::Create($blocks[2])) | Out-Null
        $before = @($approvals)
        $said = @(. ([scriptblock]::Create($blocks[3])))
        . ([scriptblock]::Create($blocks[2])) | Out-Null
        return [pscustomobject]@{ Before = $before; Said = ($said -join ' '); After = @($approvals) }
    }
    function Invoke-TestOwnStep {
        # Runs step 1 for one person, then step 6 for the administrator, as in one window.
        # With -Removed, steps 3 and 4 run for the person first. Without it, this is a new
        # window. -Late gives the approvals as they were before the removal when step 6 looks.
        param([string]$Person, [string]$Own, [switch]$Removed, [switch]$Late, [int]$Times = 1)
        (Get-Command -Name Invoke-MgGraphRequest).CommandType | Should -Be 'Function'
        . ([scriptblock]::Create($blocks[0].Replace('OBJECT ID OF THE APPLICATION', $app).Replace('OBJECT ID OF THE PERSON', $Person)))
        if ($Late) { $global:TestLate = @($global:TestGrant | ForEach-Object { $_ | Select-Object -Property * }) }
        if ($Removed) {
            $old = $global:TestLate
            $global:TestLate = $null
            . ([scriptblock]::Create($blocks[2])) | Out-Null
            . ([scriptblock]::Create($blocks[3])) | Out-Null
            $global:TestLate = $old
        }
        $global:TestRequest.Clear()
        foreach ($turn in 1..$Times) {
            . ([scriptblock]::Create($blocks[4].Replace('YOUR OWN OBJECT ID', $Own)))
            . ([scriptblock]::Create($blocks[2])) | Out-Null
            . ([scriptblock]::Create($blocks[3])) | Out-Null
        }
    }
    function Get-TestScope {
        param([string]$Id)
        return [string]@($global:TestGrant | Where-Object { $_.id -eq $Id })[0].scope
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
        $global:TestLate = $null
        $global:TestPart = $false
        # The stand-in ignores the filter on purpose, so that the page's own check is tested.
        function global:Invoke-MgGraphRequest {
            param($Method, $Uri, $Body, $ContentType, $OutputType)
            $global:TestRequest.Add([pscustomobject]@{ Method = [string]$Method; Uri = [string]$Uri; Body = [string]$Body })
            $id = ([string]$Uri -split '/')[-1]
            switch ([string]$Method) {
                'GET' {
                    if ($null -ne $global:TestLate) { return [pscustomobject]@{ value = @($global:TestLate) } }
                    if ($global:TestPart) { return [pscustomobject]@{ value = @($global:TestGrant); '@odata.nextLink' = 'https://graph.microsoft.com/v1.0/next' } }
                    return [pscustomobject]@{ value = @($global:TestGrant) }
                }
                'PATCH' { @($global:TestGrant | Where-Object { $_.id -eq $id })[0].scope = (ConvertFrom-Json $Body).scope }
                'DELETE' { $global:TestGrant = @($global:TestGrant | Where-Object { $_.id -ne $id }) }
                default { throw "Not expected: $Method" }
            }
        }
    }
    AfterEach {
        Remove-Item -Path 'Function:\Invoke-MgGraphRequest' -ErrorAction SilentlyContinue
        Remove-Variable -Name TestGrant, TestRequest, TestLate, TestPart -Scope Global -ErrorAction SilentlyContinue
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
    It 'step 6, the same person: does not give the four back when Microsoft sends a late old answer' {
        $global:TestGrant[0].scope = "openid User.Read $four Mail.Read DelegatedPermissionGrant.ReadWrite.All"
        Invoke-TestOwnStep -Person $reader -Own $reader -Removed -Late
        # The old answer still held the four. What is written back must not.
        @($global:TestLate | Where-Object { $_.id -eq 'reader' })[0].scope | Should -Match 'Policy\.Read\.All'
        @($global:TestRequest | Where-Object { $_.Method -eq 'PATCH' }) | Should -HaveCount 1
        Get-TestScope -Id 'reader' | Should -BeExactly 'openid User.Read Mail.Read'
    }
    It 'step 6, another person: takes out the extra permission only, and the administrator keeps the four' {
        $global:TestGrant[0].scope = "openid User.Read $four Mail.Read DelegatedPermissionGrant.ReadWrite.All"
        Invoke-TestOwnStep -Person $colleague -Own $reader -Removed
        Get-TestScope -Id 'reader' | Should -BeExactly "openid User.Read $four Mail.Read"
        (@($global:TestGrant | ForEach-Object { $_.id }) -join ',') | Should -Be 'reader,everyone,other-app'
    }
    It 'step 6 twice changes nothing more: <Case>' -ForEach @(
        @{ Case = 'the same person'; Same = $true; Left = 'openid User.Read Mail.Read' }
        @{ Case = 'another person'; Same = $false; Left = 'openid User.Read Directory.Read.All Policy.Read.All RoleManagement.Read.Directory AuditLog.Read.All Mail.Read' }
    ) {
        $global:TestGrant[0].scope = "openid User.Read $four Mail.Read DelegatedPermissionGrant.ReadWrite.All"
        Invoke-TestOwnStep -Person $(if ($Same) { $reader } else { $colleague }) -Own $reader -Removed -Times 2
        Get-TestScope -Id 'reader' | Should -BeExactly $Left
        @($global:TestRequest | Where-Object { $_.Method -ne 'GET' }) | Should -HaveCount 1
    }
    It 'steps 1, 2 and 6 in a new window: <Case>' -ForEach @(
        @{ Case = 'the same person, with a late old answer'; Same = $true; Left = 'openid User.Read Mail.Read' }
        @{ Case = 'another person'; Same = $false; Left = 'openid User.Read Directory.Read.All Policy.Read.All RoleManagement.Read.Directory AuditLog.Read.All Mail.Read' }
    ) {
        $global:TestGrant[0].scope = "openid User.Read $four Mail.Read DelegatedPermissionGrant.ReadWrite.All"
        Invoke-TestOwnStep -Person $(if ($Same) { $reader } else { $colleague }) -Own $reader -Late:$Same
        Get-TestScope -Id 'reader' | Should -BeExactly $Left
        Get-TestScope -Id 'colleague' | Should -BeExactly $four
    }
    It 'cannot see a late old answer by itself in every case, so the page tells the reader how to' {
        # Another administrator took Mail.Read away a moment ago, and the answer is old.
        Invoke-TestOwnStep -Person $reader -Own $reader -Late
        $global:TestLate[0].scope = "openid User.Read $four Mail.Read"
        $global:TestGrant[0].scope = "openid User.Read $four"
        Invoke-TestPage -Person $reader | Out-Null
        Get-TestScope -Id 'reader' | Should -Match 'Mail\.Read'
        $page | Should -Match 'must be under \*\*User consent\*\* in the portal at this moment'
        $page | Should -Match 'The change writes the whole list after `Stay`'
    }
    It 'stops when Microsoft sends only a part of the list' {
        $global:TestPart = $true
        (Invoke-TestPage -Person $reader).Said | Should -Match '^Nothing was changed\.'
        @($global:TestRequest | Where-Object { $_.Method -ne 'GET' }) | Should -HaveCount 0
    }
    It 'has the warning beside every link to the page with the script that removes everything' {
        $files = @(Get-ChildItem -LiteralPath $root -Filter '*.md' -File) + @(Get-ChildItem -LiteralPath (Join-Path -Path $root -ChildPath 'docs') -Filter '*.md' -File)
        $lines = @($files | ForEach-Object { Get-Content -LiteralPath $_.FullName -Encoding UTF8 } | Where-Object { $_ -match 'manage-application-permissions' })
        $lines.Count | Should -BeGreaterOrEqual 2
        foreach ($line in $lines) { $line | Should -Match '\*\*Do not run the (PowerShell )?script on that page for this\.\*\* It removes every permission of the application, for everyone\.' }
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
