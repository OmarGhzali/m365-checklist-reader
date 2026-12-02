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

function Get-ReadOnlySessionCommandRule {
    # The two commands that end a sign-in session. Ending a session signs this
    # PowerShell out. It changes nothing in the tenant. Each may be called in one
    # named file only, and in one exact form.
    return @{
        'Disconnect-MgGraph'        = @{ File = 'Invoke-SessionSignOut.ps1'; Pattern = '^Disconnect-MgGraph$' }
        'Disconnect-ExchangeOnline' = @{ File = 'Invoke-SessionSignOut.ps1'; Pattern = '^Disconnect-ExchangeOnline -Confirm:\$false$' }
    }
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

# ---------------------------------------------------------------------------
# The app window. The files in the Ui folder, and the script that the launcher
# runs, are scanned with every rule above and these few additions. Each one is
# listed with the reason, and most are tied to one file and one exact form.
# Nothing here can reach a tenant: the window calls the same module commands
# as the command line.
# ---------------------------------------------------------------------------

function Get-ReadOnlyUiCommandRule {
    # Extra commands the window code may call. File = the only files that may call it.
    # Pattern = what the whole call must look like. An empty value means no extra limit.
    return @{
        # Loads parts of Windows that draw the window. By name only: no source code
        # is compiled and no file path is loaded.
        'Add-Type'      = @{
            File    = @('Show-M365ChecklistReader.ps1', 'Start-M365ChecklistReaderApp.ps1')
            Pattern = '^Add-Type -AssemblyName (PresentationFramework|PresentationCore|WindowsBase|System\.Xaml|System\.Windows\.Forms)(, (PresentationFramework|PresentationCore|WindowsBase|System\.Xaml|System\.Windows\.Forms))*$'
        }
        # Opens the output folder, or the report.html inside it, with the default
        # program. The path is built in Get-UiOpenTarget from the folder the person
        # chose and a fixed file name.
        'Start-Process' = @{
            File    = @('Open-UiLocalPath.ps1')
            Pattern = '^Start-Process -FilePath \$target$'
        }
        # Loads this module, by the path of its own manifest: in the second runspace
        # that does the slow work, and in the script the launcher runs.
        'Import-Module' = @{
            File    = @('UiRun.ps1', 'Start-M365ChecklistReaderApp.ps1')
            Pattern = '^Import-Module -Name \$(ManifestPath -ErrorAction Stop|manifest -Force)$'
        }
        # Local path work and plain console text.
        'Split-Path'    = @{ File = @(); Pattern = '' }
        'Write-Output'  = @{ File = @('Start-M365ChecklistReaderApp.ps1'); Pattern = '' }
    }
}

function Get-ReadOnlyUiAllowedType {
    # Extra types the window code may use with the [type]::member syntax.
    return @(
        # Loading and showing the window.
        'System.Windows.Markup.XamlReader'
        'System.Windows.SystemParameters'
        # The colours of Windows, used in place of the palette in high-contrast mode.
        'System.Windows.SystemColors'
        # Which control has the keyboard focus, so that it can be given back.
        'System.Windows.Input.Keyboard'
        'System.Windows.Threading.DispatcherTimer'
        'System.Windows.Data.CollectionViewSource'
        'System.Windows.Data.PropertyGroupDescription'
        'System.Windows.MessageBox'
        # Names and change notices for screen readers.
        'System.Windows.Automation.AutomationProperties'
        'System.Windows.Automation.Peers.UIElementAutomationPeer'
        # File and folder pickers. They return a path the person chose.
        'Microsoft.Win32.OpenFileDialog'
        'System.Windows.Forms.FolderBrowserDialog'
        # Copies an install command, or the detail of one check, when the person
        # presses a Copy button. Only SetText, and only in UiWindow.ps1: the scanner
        # checks that. Copy-UiText holds the only call: a test checks that.
        'System.Windows.Clipboard'
        # The second runspace that runs the module's own command off the window's thread.
        'powershell', 'runspacefactory'
        # Local facts and small helpers.
        'System.Environment', 'System.Threading.Thread', 'System.Math', 'System.StringComparison'
        'System.Collections.ArrayList', 'timespan'
    )
}

function Get-ReadOnlyUiFunctionName {
    # Window functions must be named Verb-Ui..., so that none can be mistaken for a
    # command that changes a tenant. The exported command is the one exception.
    return @('Show-M365ChecklistReader')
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
        [string[]]$ModuleFunctionName = @(),
        # 'Ui' adds the rules for the app window to the core rules.
        [ValidateSet('Core', 'Ui')][string]$RuleSet = 'Core'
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
    $sessionRules = Get-ReadOnlySessionCommandRule
    $uiRules = @{}
    $uiFunctionNames = @()
    if ($RuleSet -eq 'Ui') {
        $uiRules = Get-ReadOnlyUiCommandRule
        $uiFunctionNames = Get-ReadOnlyUiFunctionName
        $allowedCommands = @($allowedCommands) + @($uiRules.Keys)
        $allowedTypes = @($allowedTypes) + @(Get-ReadOnlyUiAllowedType)
    }

    # 1. Functions defined in the module must use a harmless verb.
    #    Window functions must be named Verb-Ui... instead.
    foreach ($function in @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true))) {
        $verb = ($function.Name -split '-', 2)[0]
        if ($RuleSet -eq 'Ui') {
            if ($function.Name -notmatch '^[A-Za-z]+-Ui[A-Z][A-Za-z0-9]*$' -and $uiFunctionNames -notcontains $function.Name) {
                $violations.Add("${FileName}: function '$($function.Name)' is in the window code but is not named Verb-Ui...")
            }
        }
        elseif ($allowedVerbs -notcontains $verb) {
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
        if ($sessionRules.ContainsKey($name)) {
            $rule = $sessionRules[$name]
            if ($FileName -ne $rule.File) {
                $violations.Add("${FileName}:${line}: calls '$name' outside $($rule.File).")
            }
            elseif ($command.Extent.Text -cnotmatch $rule.Pattern) {
                $violations.Add("${FileName}:${line}: '$name' is not called in the one allowed form: $($command.Extent.Text)")
            }
            continue
        }
        if ($allowedCommands -notcontains $name) {
            $violations.Add("${FileName}:${line}: calls '$name', which is not a Get- command and is not on the allowlist.")
            continue
        }

        if ($uiRules.ContainsKey($name)) {
            $rule = $uiRules[$name]
            if (@($rule.File).Count -gt 0 -and @($rule.File) -notcontains $FileName) {
                $violations.Add("${FileName}:${line}: calls '$name', which the window code may only call in: $(@($rule.File) -join ', ').")
            }
            if (-not [string]::IsNullOrEmpty($rule.Pattern) -and $command.Extent.Text -cnotmatch $rule.Pattern) {
                $violations.Add("${FileName}:${line}: '$name' is not called in the one allowed form: $($command.Extent.Text)")
            }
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
            elseif ($type.TypeName.FullName -eq 'System.Windows.Clipboard' -and ($FileName -ne 'UiWindow.ps1' -or $parent.Member.Extent.Text -cne 'SetText')) {
                # The window may put text on the clipboard. It may never read the clipboard.
                $violations.Add("${FileName}:$($type.Extent.StartLineNumber): the clipboard may only be used as [System.Windows.Clipboard]::SetText in UiWindow.ps1.")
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
        # The window code may name the two commands that its rules allow, in their own files only.
        if ($uiRules.ContainsKey($match.Value) -and @($uiRules[$match.Value].File) -contains $FileName) { continue }
        $violations.Add("${FileName}: names a command or class that is not allowed: $($match.Value)")
    }

    return $violations.ToArray()
}

function Get-ReadOnlyRuleSet {
    # The window code is everything in the module's Ui folder.
    param([Parameter(Mandatory = $true)]$File)

    if ($File.Directory.Name -eq 'Ui') {
        return 'Ui'
    }
    return 'Core'
}

function Get-RepositoryReadOnlyViolation {
    # Scans every source file of the module. With -LauncherScript, also the script that
    # the launcher runs, which is held to the rules for the window code.
    param(
        [Parameter(Mandatory = $true)][string]$SourceFolder,
        [string]$LauncherScript
    )

    $files = @(Get-ChildItem -LiteralPath $SourceFolder -Recurse -File | Where-Object { $_.Extension -eq '.ps1' -or $_.Extension -eq '.psm1' })
    $texts = @{}
    $functionNames = @()
    foreach ($file in $files) {
        $texts[$file.FullName] = Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8
        $functionNames += @(Get-SourceFunctionName -ScriptText $texts[$file.FullName])
    }
    foreach ($file in $files) {
        Get-ReadOnlyViolation -ScriptText $texts[$file.FullName] -FileName $file.Name -ModuleFunctionName $functionNames -RuleSet (Get-ReadOnlyRuleSet -File $file)
    }
    if (-not [string]::IsNullOrWhiteSpace($LauncherScript)) {
        $launcher = Get-Item -LiteralPath $LauncherScript
        $launcherText = Get-Content -LiteralPath $launcher.FullName -Raw -Encoding UTF8
        Get-ReadOnlyViolation -ScriptText $launcherText -FileName $launcher.Name -ModuleFunctionName $functionNames -RuleSet 'Ui'
    }
}
