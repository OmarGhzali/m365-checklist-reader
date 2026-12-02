# The scanner behind the read-only test. It reads PowerShell source as a syntax tree
# and reports anything that is not on the allowlists below.
#
# The rule is strict on purpose. A new command must be added here before it can be used,
# and that change is visible in review.

function Get-ReadOnlyAllowedCommand {
    # Commands from outside the module that the source may call, apart from Get- commands.
    return @(
        # Sign-in. The scopes are tested separately.
        'Connect-MgGraph'
        'Connect-ExchangeOnline'
        # The single Microsoft Graph call. It must use -Method GET.
        'Invoke-MgGraphRequest'
        # DNS lookup.
        'Resolve-DnsName'
        # Local work on data already read.
        'Where-Object', 'ForEach-Object', 'Select-Object', 'Sort-Object', 'Group-Object'
        'ConvertTo-Json', 'ConvertFrom-Json'
        'Join-Path', 'Test-Path', 'Resolve-Path'
        'Import-PowerShellDataFile'
        'Write-Verbose', 'Write-Warning'
        # Says which step has started. Used in Invoke-StepNote.ps1 only.
        'Write-Information'
        'Out-Null'
        'New-Object'
        'Export-ModuleMember'
        # Local output files. Each has an extra rule in the scanner.
        'New-Item'
        'Set-Content'
    )
}

function Get-ReadOnlyAllowedVerb {
    # Verbs that functions defined in the module may use.
    return @('Get', 'Test', 'ConvertTo', 'Invoke', 'Connect', 'Save')
}

function Get-ReadOnlyAllowedType {
    # Types the source may use with the [type]::member syntax.
    return @(
        'string', 'datetime', 'regex', 'int'
        'System.Net.WebUtility'
        'System.Globalization.CultureInfo'
        'System.Globalization.DateTimeStyles'
    )
}

function Get-ReadOnlyDynamicCallFile {
    # Files that may run a command held in a variable.
    return @(
        'M365ChecklistReader.psm1'   # dot-sources the function files
        'Invoke-CollectorStep.ps1'   # runs one read inside try and catch
        'Test-M365Checklist.ps1'     # runs the function for each check
    )
}

function Get-SourceFunctionName {
    # Names of all functions defined in the given source text.
    param([string]$ScriptText)

    $tokens = $null
    $errors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseInput($ScriptText, [ref]$tokens, [ref]$errors)
    return @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true) | ForEach-Object { $_.Name })
}

function Get-ReadOnlyViolation {
    # Returns one line for each thing in the source that breaks the read-only rules.
    param(
        [Parameter(Mandatory = $true)][string]$ScriptText,
        [Parameter(Mandatory = $true)][string]$FileName,
        [string[]]$ModuleFunctionName = @()
    )

    $violations = New-Object 'System.Collections.Generic.List[string]'
    $tokens = $null
    $errors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseInput($ScriptText, [ref]$tokens, [ref]$errors)
    foreach ($parseError in @($errors)) {
        $violations.Add("${FileName}: parse error: $($parseError.Message)")
    }

    $allowedCommands = Get-ReadOnlyAllowedCommand
    $allowedVerbs = Get-ReadOnlyAllowedVerb
    $allowedTypes = Get-ReadOnlyAllowedType
    $dynamicFiles = Get-ReadOnlyDynamicCallFile

    # 1. Functions defined in the module must use a harmless verb.
    foreach ($function in @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true))) {
        $verb = ($function.Name -split '-', 2)[0]
        if ($allowedVerbs -notcontains $verb) {
            $violations.Add("${FileName}: function '$($function.Name)' uses the verb '$verb', which is not allowed.")
        }
    }

    # 2. Every command call must be a module function, a Get- command or on the allowlist.
    foreach ($command in @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true))) {
        $name = $command.GetCommandName()
        $line = $command.Extent.StartLineNumber

        if ([string]::IsNullOrWhiteSpace($name)) {
            if ($dynamicFiles -notcontains $FileName) {
                $violations.Add("${FileName}:${line}: runs a command held in a variable: $($command.Extent.Text)")
            }
            continue
        }
        if ($ModuleFunctionName -contains $name) { continue }
        if ($name -match '^Get-[A-Za-z0-9]+$') { continue }
        if ($allowedCommands -notcontains $name) {
            $violations.Add("${FileName}:${line}: calls '$name', which is not a Get- command and is not on the allowlist.")
            continue
        }

        $elements = @($command.CommandElements)
        if ($name -eq 'Invoke-MgGraphRequest') {
            if ($FileName -ne 'Invoke-GraphGetRequest.ps1') {
                $violations.Add("${FileName}:${line}: calls Invoke-MgGraphRequest outside Invoke-GraphGetRequest.ps1.")
            }
            $method = $null
            for ($index = 0; $index -lt $elements.Count - 1; $index++) {
                $element = $elements[$index]
                if ($element -is [System.Management.Automation.Language.CommandParameterAst] -and $element.ParameterName -eq 'Method') {
                    $method = $elements[$index + 1].Extent.Text
                }
            }
            if ($method -cne 'GET') {
                $violations.Add("${FileName}:${line}: Invoke-MgGraphRequest must be called with a literal '-Method GET'. Found '$method'.")
            }
        }
        if ($name -eq 'Set-Content' -and $FileName -ne 'Save-TextFile.ps1') {
            $violations.Add("${FileName}:${line}: writes a file outside Save-TextFile.ps1.")
        }
        if ($name -eq 'New-Item' -and $command.Extent.Text -notmatch '-ItemType\s+Directory\b') {
            $violations.Add("${FileName}:${line}: New-Item may only create a local folder.")
        }
        if ($name -eq 'New-Object' -and $command.Extent.Text -notmatch "New-Object\s+'System\.Collections\.Generic\.List\[(string|object)\]'") {
            $violations.Add("${FileName}:${line}: New-Object may only create a list.")
        }
    }

    # 3. The [type]::member syntax may only be used with harmless types.
    foreach ($type in @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.TypeExpressionAst] }, $true))) {
        $parent = $type.Parent
        if ($parent -is [System.Management.Automation.Language.MemberExpressionAst] -and $parent.Static) {
            if ($allowedTypes -notcontains $type.TypeName.FullName) {
                $violations.Add("${FileName}:$($type.Extent.StartLineNumber): uses [$($type.TypeName.FullName)]::, which is not on the allowlist.")
            }
        }
    }

    # 4. No write method may be named anywhere, even in a string.
    $writeMethod = [regex]::Matches($ScriptText, '(?i)-Method\s+[''"]?(POST|PUT|PATCH|DELETE)\b')
    foreach ($match in $writeMethod) {
        $violations.Add("${FileName}: names a write method: $($match.Value)")
    }
    $otherClients = [regex]::Matches($ScriptText, '(?i)\b(Invoke-RestMethod|Invoke-WebRequest|Invoke-Expression|Invoke-Command|Start-Process|Add-Type|HttpClient|WebClient)\b')
    foreach ($match in $otherClients) {
        $violations.Add("${FileName}: names a command or class that is not allowed: $($match.Value)")
    }

    return $violations.ToArray()
}

function Get-RepositoryReadOnlyViolation {
    # Scans every source file of the module.
    param([Parameter(Mandatory = $true)][string]$SourceFolder)

    $files = @(Get-ChildItem -LiteralPath $SourceFolder -Recurse -File | Where-Object { $_.Extension -eq '.ps1' -or $_.Extension -eq '.psm1' })
    $texts = @{}
    $functionNames = @()
    foreach ($file in $files) {
        $texts[$file.FullName] = Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8
        $functionNames += @(Get-SourceFunctionName -ScriptText $texts[$file.FullName])
    }
    foreach ($file in $files) {
        Get-ReadOnlyViolation -ScriptText $texts[$file.FullName] -FileName $file.Name -ModuleFunctionName $functionNames
    }
}
