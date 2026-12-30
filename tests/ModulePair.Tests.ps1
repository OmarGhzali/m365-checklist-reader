# The test of two versions of Microsoft's modules, tools/Test-ModulePair.ps1. These
# tests use made-up modules and no network. They never load the real ones.

BeforeAll {
    . (Join-Path -Path $PSScriptRoot -ChildPath 'TestHelpers.ps1')
    $pairFile = Join-Path -Path (Get-TestRepositoryRoot) -ChildPath 'tools\Test-ModulePair.ps1'
    $pairText = Get-Content -LiteralPath $pairFile -Raw
    $tokens = $null
    $errors = $null
    $pairAst = [System.Management.Automation.Language.Parser]::ParseFile($pairFile, [ref]$tokens, [ref]$errors)
    foreach ($definition in @($pairAst.FindAll({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false))) {
        . ([scriptblock]::Create($definition.Extent.Text))
    }
    $workflow = Get-Content -LiteralPath (Join-Path -Path (Get-TestRepositoryRoot) -ChildPath '.github\workflows\module-pair.yml') -Raw
}

Describe 'The words and exit codes of the module test' {
    It 'gives <ExitCode> for "<Answer>", named: <Named>' -ForEach @(
        @{ Answer = 'COMPILES'; Named = $false; ExitCode = 0; Words = '^Result: the sign-in method compiles with this pair\.$' }
        @{ Answer = 'COMPILES'; Named = $true; ExitCode = 0; Words = 'Look at the list' }
        @{ Answer = 'BREAKS Method not found: x'; Named = $false; ExitCode = 1; Words = 'this pair breaks\..*Method not found: x.*does not name this pair yet' }
        @{ Answer = 'BREAKS Method not found: x'; Named = $true; ExitCode = 3; Words = 'this pair breaks\..*names this pair already' }
        @{ Answer = 'UNKNOWN No network'; Named = $false; ExitCode = 2; Words = '^Result: not finished\. This says nothing about the pair\. No network$' }
        @{ Answer = 'UNKNOWN No network'; Named = $true; ExitCode = 2; Words = 'not finished' }
        @{ Answer = ''; Named = $false; ExitCode = 2; Words = 'gave no answer' }
        @{ Answer = 'something else'; Named = $false; ExitCode = 2; Words = 'not finished' }
    ) {
        $result = Get-ModulePairResult -Answer $Answer -Named:$Named
        $result.ExitCode | Should -Be $ExitCode
        $result.Line | Should -Match $Words
    }
    It 'says what it shows and what it does not' {
        $pairText | Should -Match 'What this does not show: that a sign-in works\. Nobody signed in'
        $page = Get-Content -LiteralPath (Join-Path -Path (Get-TestRepositoryRoot) -ChildPath 'docs\module-versions.md') -Raw
        $page | Should -Match '(?s)\*\*What it does not show\.\*\* That a sign-in works\.'
    }
}

Describe 'The list of the pairs that were tested' {
    It 'is the same in the tool, in the development notes and in the limitations' {
        $root = Get-TestRepositoryRoot
        . (Join-Path -Path $root -ChildPath 'src\M365ChecklistReader\Private\Collect\Connect.ps1')
        $notes = Get-Content -LiteralPath (Join-Path -Path $root -ChildPath 'docs\development-notes.md') -Raw
        $exchange = @('3.9.2', '3.10.1', '3.11.1')
        $notes | Should -Match '\| Microsoft\.Graph\.Authentication \| Exchange 3\.9\.2 \| Exchange 3\.10\.1 \| Exchange 3\.11\.1 \|'
        $tested = 0
        $failed = @(foreach ($row in [regex]::Matches($notes, '(?m)^\| (\d+\.\d+\.\d+) \| ([a-z ]+) \| ([a-z ]+) \| ([a-z ]+) \|')) {
                foreach ($i in 0..2) {
                    $word = $row.Groups[$i + 2].Value
                    $word | Should -BeIn @('fails', 'compiles', 'not tested')
                    if ($word -ne 'not tested') { $tested++ }
                    if ($word -eq 'fails') { "$($row.Groups[1].Value)|$($exchange[$i])" }
                }
            })
        ((@($failed) | Sort-Object) -join ', ') | Should -BeExactly ((@($script:FailingModulePair) | Sort-Object) -join ', ')
        $limits = Get-Content -LiteralPath (Join-Path -Path $root -ChildPath 'docs\limitations.md') -Raw
        $limits | Should -Match ([regex]::Escape("We tested $tested pairs, by loading and not by a live sign-in. $($failed.Count) failed, and the tool names them."))
        $limits | Should -Match ([regex]::Escape("list all $tested."))
    }
}

Describe 'The probe, with made-up modules' {
    BeforeAll {
        # Two builds of one small library, and a made-up Exchange library that was
        # compiled against the first. Beside the second build its method cannot compile.
        # PowerShell 7 gives each build a name of its own, so .NET uses other words there.
        $work = Join-Path -Path $TestDrive -ChildPath "it's a folder"
        foreach ($name in @('with', 'without', 'exchange')) { New-Item -ItemType Directory -Path (Join-Path -Path $work -ChildPath $name) -Force | Out-Null }
        Add-Type -TypeDefinition 'public static class PairDependency { public static void Broker() { } }' -OutputAssembly (Join-Path -Path $work -ChildPath 'with\PairDependency.dll')
        Add-Type -TypeDefinition 'public static class PairDependency { }' -OutputAssembly (Join-Path -Path $work -ChildPath 'without\PairDependency.dll')
        $code = 'namespace Microsoft.Exchange.Management.AdminApiProvider.Authentication { public class MSALTokenProvider { private void GetPublicClientInstance() { PairDependency.Broker(); } } }'
        Add-Type -TypeDefinition $code -ReferencedAssemblies (Join-Path -Path $work -ChildPath 'with\PairDependency.dll') -OutputAssembly (Join-Path -Path $work -ChildPath 'exchange\PairExchange.dll')

        function New-PairFolder {
            param([string]$Name, [string]$Dependency, [string]$ExchangeCode)
            $folder = Join-Path -Path $work -ChildPath $Name
            $graph = Join-Path -Path $folder -ChildPath 'Microsoft.Graph.Authentication\9.1.0'
            $exchange = Join-Path -Path $folder -ChildPath 'ExchangeOnlineManagement\8.1.0'
            New-Item -ItemType Directory -Path $graph, $exchange -Force | Out-Null
            Copy-Item -LiteralPath (Join-Path -Path $work -ChildPath "$Dependency\PairDependency.dll") -Destination $graph
            Copy-Item -LiteralPath (Join-Path -Path $work -ChildPath 'exchange\PairExchange.dll') -Destination $exchange
            Set-Content -LiteralPath (Join-Path -Path $graph -ChildPath 'Microsoft.Graph.Authentication.psm1') -Value 'Add-Type -Path "$PSScriptRoot\PairDependency.dll"; function Get-MgContext { }'
            Set-Content -LiteralPath (Join-Path -Path $exchange -ChildPath 'ExchangeOnlineManagement.psm1') -Value ($ExchangeCode + '; function Get-ConnectionInformation { }')
            New-ModuleManifest -Path (Join-Path -Path $graph -ChildPath 'Microsoft.Graph.Authentication.psd1') -RootModule 'Microsoft.Graph.Authentication.psm1' -ModuleVersion '9.1.0'
            New-ModuleManifest -Path (Join-Path -Path $exchange -ChildPath 'ExchangeOnlineManagement.psd1') -RootModule 'ExchangeOnlineManagement.psm1' -ModuleVersion '8.1.0'
            return $folder
        }
        $load = 'Add-Type -Path "$PSScriptRoot\PairExchange.dll"'
    }
    It 'answers that a good pair compiles' {
        $folder = New-PairFolder -Name 'good' -Dependency 'with' -ExchangeCode $load
        Invoke-ModulePairProbe -Folder $folder -Graph '9.1.0' -Exchange '8.1.0' | Should -BeExactly 'COMPILES'
    }
    It 'answers that a pair with a missing method breaks, with the words of .NET' {
        $folder = New-PairFolder -Name 'bad' -Dependency 'without' -ExchangeCode $load
        Invoke-ModulePairProbe -Folder $folder -Graph '9.1.0' -Exchange '8.1.0' | Should -Match '^BREAKS .*(PairDependency\.Broker|Could not load file or assembly)'
    }
    It 'does not say that a pair works when the method is not there to test' {
        $folder = New-PairFolder -Name 'moved' -Dependency 'with' -ExchangeCode '$null = 1'
        Invoke-ModulePairProbe -Folder $folder -Graph '9.1.0' -Exchange '8.1.0' | Should -Match '^UNKNOWN .*no longer has the method'
    }
    It 'does not say that a pair works when a version is missing' {
        $folder = New-PairFolder -Name 'other' -Dependency 'with' -ExchangeCode $load
        Invoke-ModulePairProbe -Folder $folder -Graph '9.2.0' -Exchange '8.1.0' | Should -Match '^UNKNOWN The modules did not load'
    }
}

Describe 'What the module test may do' {
    It 'signs in to nothing, installs nothing and removes only its own folder' {
        $commands = @($pairAst.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() } | Where-Object { $_ })
        @($commands | Where-Object { $_ -match '^(Connect|Install|Update|Uninstall|Set|Register|Publish|Invoke-Mg|Invoke-Web|Invoke-Rest)' }) | Should -HaveCount 0
        @($commands | Where-Object { $_ -eq 'Remove-Item' }) | Should -HaveCount 1
        $pairText | Should -Match 'Remove-Item -LiteralPath \$folder -Recurse'
        @([regex]::Matches($pairText, '(?m)^\$folder = ')) | Should -HaveCount 1
        $pairText | Should -Match "\`$folder = Join-Path -Path \(\[System\.IO\.Path\]::GetTempPath\(\)\) -ChildPath \('module-pair-' \+ \[guid\]::NewGuid\(\)"
    }
    It 'refuses a version that is not one' -ForEach @("1.0'; x", '2', 'latest', '') {
        { & $pairFile -GraphVersion $_ -ExchangeVersion '3.11.1' } | Should -Throw
    }
    It 'runs each week with read permission only, pinned actions and no secret' {
        @([regex]::Matches($workflow, '(?m)^\s*permissions:')) | Should -HaveCount 1
        $workflow | Should -Match '(?m)^permissions:\r?\n  contents: read\r?\n\r?\n'
        $workflow | Should -Not -Match ':\s*write|secrets\.|GITHUB_TOKEN|github\.token|pull_request_target'
        $uses = @([regex]::Matches($workflow, '(?m)uses:\s*(\S+)') | ForEach-Object { $_.Groups[1].Value })
        $uses.Count | Should -BeGreaterThan 0
        foreach ($action in $uses) { $action | Should -Match '^[\w.-]+/[\w.-]+@[0-9a-f]{40}$' }
        $workflow | Should -Match "(?m)^  schedule:\r?\n    - cron: '"
    }
    It 'ends the weekly run with <Ends> when the test ends with <Code>, after <Tries> tries' -ForEach @(
        @{ Code = 0; Ends = 0; Tries = 1; Mark = '' }
        @{ Code = 1; Ends = 1; Tries = 1; Mark = '::error' }
        @{ Code = 2; Ends = 1; Tries = 3; Mark = '::error' }
        @{ Code = 3; Ends = 0; Tries = 1; Mark = '::warning' }
    ) {
        # The step of the workflow itself is run, as text from the file, with a
        # stand-in for the script that only gives the exit code.
        $found = [regex]::Match($workflow, '(?ms)^        run: \|\r?\n(.+)\z')
        $found.Success | Should -BeTrue
        $step = [regex]::Replace($found.Groups[1].Value, '(?m)^ {10}', '')
        $folder = Join-Path -Path $TestDrive -ChildPath "step$Code"
        New-Item -ItemType Directory -Path (Join-Path -Path $folder -ChildPath 'tools') -Force | Out-Null
        Set-Content -LiteralPath (Join-Path -Path $folder -ChildPath 'tools\Test-ModulePair.ps1') -Value "param(`$GraphVersion, `$ExchangeVersion) 'Result: made up.'; Add-Content -LiteralPath '$folder\tries.txt' -Value `$GraphVersion; exit $Code"
        # No waiting, no gallery and no provider: nothing outside the folder is asked.
        $before = 'function Start-Sleep { param($Seconds) }; function Get-PackageProvider { $true }; function Get-PSRepository { $true }; $ErrorActionPreference = "stop"'
        $stepFile = Join-Path -Path $folder -ChildPath 'step.ps1'
        Set-Content -LiteralPath $stepFile -Value "$before`r`nSet-Location -LiteralPath '$folder'`r`n`$env:PAIR_VERSION = 'Newest'`r`n`$env:GITHUB_STEP_SUMMARY = '$folder\summary.md'`r`n$step"
        $output = @(& (Get-Process -Id $PID).Path -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $stepFile) -join "`n"
        $LASTEXITCODE | Should -Be $Ends
        @(Get-Content -LiteralPath (Join-Path -Path $folder -ChildPath 'tries.txt')) | Should -HaveCount $Tries
        if ($Mark) { $output | Should -Match ([regex]::Escape($Mark)) } else { $output | Should -Not -Match '::' }
        Get-Content -LiteralPath (Join-Path -Path $folder -ChildPath 'summary.md') -Raw | Should -Match 'Result: made up\.'
    }
}
