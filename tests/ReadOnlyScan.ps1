# The scanner behind the read-only test. It reads PowerShell source as a syntax tree
# and reports every command, type, method and construct that is not on the lists below.
#
# The rule is strict on purpose. A new command, type or method must be added here
# before it can be used, and that change is visible in review.
#
# The scan is a guard for reviewers. It is not a proof. It reads the source as text.
# It cannot follow a value at run time, and it does not read Microsoft's modules.

function Get-ReadOnlyCommandRule {
    # Every command from outside the module that the source may call.
    # File    = the only files that may call it. Empty means any file.
    # Pattern = what the whole call must look like. Empty means no extra limit.
    # There is no rule for a whole family of names: a Get- command that is not
    # listed here is refused like any other.
    $exchange = @{ File = @('Exchange.ps1'); Pattern = '' }
    $free = @{ File = @(); Pattern = '' }
    return @{
        # Sign-in. The scopes are tested separately.
        'Connect-MgGraph'                    = @{ File = @('Connect.ps1'); Pattern = '^Connect-MgGraph @parameters$' }
        'Connect-ExchangeOnline'             = @{ File = @('Connect.ps1'); Pattern = '^Connect-ExchangeOnline @parameters$' }
        'Get-MgContext'                      = @{ File = @('Connect.ps1', 'Get-M365ChecklistSnapshot.ps1'); Pattern = '^Get-MgContext$' }
        'Get-ConnectionInformation'          = @{ File = @('Connect.ps1'); Pattern = '^Get-ConnectionInformation$' }
        # The single Microsoft Graph call, in its one exact form.
        'Invoke-MgGraphRequest'              = @{ File = @('Invoke-GraphGetRequest.ps1'); Pattern = '^Invoke-MgGraphRequest -Method GET -Uri \$Uri -OutputType PSObject -ErrorAction Stop$' }
        # The DNS lookup. Its arguments are built in Dns.ps1, a few lines above the call.
        'Resolve-DnsName'                    = @{ File = @('Dns.ps1'); Pattern = '^Resolve-DnsName @parameters$' }
        # Exchange Online. Reads only, and only in the one file.
        'Get-AcceptedDomain'                 = $exchange
        'Get-AntiPhishPolicy'                = $exchange
        'Get-DkimSigningConfig'              = $exchange
        'Get-HostedOutboundSpamFilterPolicy' = $exchange
        'Get-InboxRule'                      = $exchange
        'Get-Mailbox'                        = $exchange
        'Get-MailboxAuditBypassAssociation'  = $exchange
        'Get-OrganizationConfig'             = $exchange
        # Mail contacts, mail users and groups, so that a forwarding target can be
        # named. Two exact forms: the kinds are fixed, and nothing else is passed.
        'Get-Recipient'                      = @{ File = @('Exchange.ps1'); Pattern = '^Get-Recipient -RecipientTypeDetails (MailContact, MailUser, GuestMailUser, MailUniversalDistributionGroup, MailUniversalSecurityGroup, MailNonUniversalGroup, DynamicDistributionGroup, RoomList|GroupMailbox) -ResultSize Unlimited -ErrorAction Stop$' }
        'Get-SafeLinksPolicy'                = $exchange
        'Get-TransportRule'                  = $exchange
        # Asks whether a command exists, by a fixed name.
        'Get-Command'                        = @{ File = @(); Pattern = "^Get-Command -Name ('[A-Za-z]+-[A-Za-z]+' -ErrorAction SilentlyContinue|\('Test-Check' \+ \`$definition\.Id\) -CommandType Function -ErrorAction Stop)`$" }
        # Local files: the module's own function files, and a file the person named.
        'Get-ChildItem'                      = @{ File = @('M365ChecklistReader.psm1'); Pattern = "^Get-ChildItem -Path \`$folderPath -Filter '\*\.ps1' -Recurse`$" }
        'Get-Content'                        = @{ File = @('Save-TextFile.ps1'); Pattern = '^Get-Content -LiteralPath \$Path -Raw -Encoding UTF8$' }
        'New-Item'                           = @{ File = @('Invoke-M365ChecklistReader.ps1'); Pattern = '^New-Item -ItemType Directory -Path \$OutputPath$' }
        'Set-Content'                        = @{ File = @('Save-TextFile.ps1'); Pattern = '^Set-Content -LiteralPath \$Path -Value \$Text -Encoding UTF8$' }
        'New-Object'                         = @{ File = @(); Pattern = "^New-Object 'System\.Collections\.Generic\.List\[(string|object)\]'`$" }
        # Says which step has started.
        'Write-Information'                  = @{ File = @('Invoke-StepNote.ps1'); Pattern = '' }
        # Local work on data already read.
        'Where-Object'                       = $free
        'ForEach-Object'                     = $free
        'Select-Object'                      = $free
        'Sort-Object'                        = $free
        'Group-Object'                       = $free
        'ConvertTo-Json'                     = $free
        'ConvertFrom-Json'                   = $free
        'Join-Path'                          = $free
        'Test-Path'                          = $free
        'Resolve-Path'                       = $free
        'Import-PowerShellDataFile'          = $free
        'Write-Verbose'                      = $free
        'Write-Warning'                      = $free
        'Out-Null'                           = $free
        'Export-ModuleMember'                = @{ File = @('M365ChecklistReader.psm1'); Pattern = '' }
    }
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

function Get-ReadOnlyPlainType {
    # Types the source may name where nothing is called on the type: a parameter
    # type, a cast, or the right side of -is. Every [type] in the source is checked,
    # wherever it stands.
    return @(
        'string', 'string[]', 'int', 'int[]', 'bool', 'double', 'datetime', 'switch'
        'object', 'object[]', 'hashtable', 'ordered', 'pscustomobject', 'ref', 'ValueType'
        # The type of a parameter that holds a script block of the module itself.
        'scriptblock'
        'System.Collections.IDictionary', 'System.Collections.IEnumerable'
        # Tells a DNS name that does not exist from a lookup that failed.
        'System.ComponentModel.Win32Exception'
    )
}

function Get-ReadOnlyStaticRule {
    # Types the source may use with the [type]::member syntax, and the members it may use.
    # File = the only files that may use the type. Text = what the whole call must look like.
    return @{
        'string'                              = @{ Member = @('IsNullOrEmpty', 'IsNullOrWhiteSpace') }
        'datetime'                            = @{ Member = @('MinValue', 'TryParse', 'UtcNow') }
        'int'                                 = @{ Member = @('TryParse') }
        'regex'                               = @{ Member = @('Matches', 'Replace', 'Escape') }
        'System.Net.WebUtility'               = @{ Member = @('HtmlEncode') }
        'System.Globalization.CultureInfo'    = @{ Member = @('InvariantCulture') }
        'System.Globalization.DateTimeStyles' = @{ Member = @('AdjustToUniversal', 'AssumeUniversal') }
        # Takes away the output folder that the same run made, when the run ends
        # before anything was written into it. This form of Delete takes one
        # argument and does not remove a folder that holds anything.
        'System.IO.Directory'                 = @{ Member = @('Delete'); File = @('Invoke-M365ChecklistReader.ps1'); Text = '[System.IO.Directory]::Delete($createdFolder)' }
    }
}

function Get-ReadOnlyMethodRule {
    # Methods the source may call on a value, by name. A method that runs text as
    # code, loads something from an address or opens a connection is not here, so
    # it is refused whatever the value is. File = the only files that may call it.
    $any = @{ File = @() }
    $rule = @{}
    foreach ($name in @('Add', 'AddDays', 'Contains', 'ContainsKey', 'GetRange', 'IndexOf', 'LastIndexOf', 'Split', 'StartsWith', 'EndsWith', 'Substring', 'ToArray', 'ToLowerInvariant', 'ToString', 'ToUniversalTime', 'Trim', 'TrimEnd', 'TrimStart', 'Replace')) {
        $rule[$name] = $any
    }
    return $rule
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
    # Extra commands the window code may call, in the same shape as the core rules.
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
        'Split-Path'    = @{ File = @(); Pattern = '^Split-Path -Path \$[A-Za-z]+ -Parent$' }
        'Write-Output'  = @{ File = @('Start-M365ChecklistReaderApp.ps1'); Pattern = '' }
        # The time, for the name of a new folder and for how long a read has run.
        'Get-Date'      = @{ File = @(); Pattern = '^Get-Date$' }
        # Asks whether the two Microsoft modules are installed. It loads nothing.
        'Get-Module'    = @{ File = @('UiLogic.ps1'); Pattern = '^Get-Module -ListAvailable -Name @\(\$wanted \| ForEach-Object \{ \$_\.Name \}\) -ErrorAction SilentlyContinue$' }
        # Whether the chosen folder is empty, and the text of the window file and of
        # a results file that this tool wrote.
        # And the size and the text of the app's own small file, see below.
        'Get-ChildItem' = @{ File = @('UiLogic.ps1', 'UiMemory.ps1'); Pattern = '^Get-ChildItem -LiteralPath \$Path -Force$' }
        'Get-Content'   = @{ File = @('UiLogic.ps1', 'UiWindow.ps1', 'UiMemory.ps1'); Pattern = '^Get-Content -LiteralPath \$(file|path) -Raw -Encoding UTF8$' }
        # The one write of the app outside the output folder: a small file that
        # holds which tenant was read last, kept only when the person asks for it.
        # One file, UiMemory.ps1, makes the app's own folder and writes that file,
        # each in one exact form. Nothing is deleted: forgetting writes empty values.
        # In the window code these two rules take the place of the core rules, so the
        # window code cannot make any other folder or write any other file.
        'New-Item'      = @{ File = @('UiMemory.ps1'); Pattern = '^New-Item -ItemType Directory -Path \$memoryFolder -ErrorAction Stop$' }
        'Set-Content'   = @{ File = @('UiMemory.ps1'); Pattern = '^Set-Content -LiteralPath \$memoryFile -Value \$json -Encoding UTF8 -ErrorAction Stop$' }
    }
}

function Get-ReadOnlyUiPlainType {
    # Extra types the window code may name where nothing is called on the type.
    return @(
        'timespan', 'version', 'void'
        'System.Exception', 'System.Management.Automation.ErrorRecord'
        # Hears that Windows changed to or from a high-contrast theme.
        'System.ComponentModel.PropertyChangedEventHandler'
    )
}

function Get-ReadOnlyUiStaticRule {
    # Extra types the window code may use with the [type]::member syntax.
    return @{
        # Loading the window from the module's own MainWindow.xaml, in one exact form.
        'System.Windows.Markup.XamlReader'                        = @{ Member = @('Parse'); File = @('UiWindow.ps1'); Text = '[System.Windows.Markup.XamlReader]::Parse($markup)' }
        'System.Windows.SystemParameters'                         = @{ Member = @('add_StaticPropertyChanged', 'remove_StaticPropertyChanged', 'ClientAreaAnimation', 'HighContrast', 'WorkArea') }
        # The colours of Windows, used in place of the palette in high-contrast mode.
        'System.Windows.SystemColors'                             = @{ Member = @('GrayTextBrush', 'HighlightBrush', 'HighlightTextBrush', 'HotTrackBrush', 'WindowBrush', 'WindowTextBrush') }
        # Which control has the keyboard focus, so that it can be given back.
        'System.Windows.Input.Keyboard'                           = @{ Member = @('FocusedElement') }
        'System.Windows.Threading.DispatcherTimer'                = @{ Member = @('new') }
        'System.Windows.Data.CollectionViewSource'                = @{ Member = @('GetDefaultView') }
        'System.Windows.Data.PropertyGroupDescription'            = @{ Member = @('new') }
        'System.Windows.MessageBox'                               = @{ Member = @('Show') }
        # Names and change notices for screen readers.
        'System.Windows.Automation.AutomationProperties'          = @{ Member = @('SetHelpText', 'SetName') }
        'System.Windows.Automation.Peers.UIElementAutomationPeer' = @{ Member = @('CreatePeerForElement') }
        # File and folder pickers. They return a path the person chose.
        'Microsoft.Win32.OpenFileDialog'                          = @{ Member = @('new') }
        'System.Windows.Forms.FolderBrowserDialog'                = @{ Member = @('new') }
        # Copies an install command, or the detail of one check, when the person
        # presses a Copy button. Only SetText, so the clipboard is never read.
        # Copy-UiText holds the only call: a test checks that.
        'System.Windows.Clipboard'                                = @{ Member = @('SetText'); File = @('UiWindow.ps1') }
        # The second runspace that runs the module's own command off the window's
        # thread. Each is made in one exact form, in one file.
        'powershell'                                              = @{ Member = @('Create'); File = @('UiRun.ps1'); Text = '[powershell]::Create()' }
        'runspacefactory'                                         = @{ Member = @('CreateRunspace'); File = @('UiRun.ps1'); Text = '[runspacefactory]::CreateRunspace()' }
        # Local facts and small helpers. The environment is read, never set.
        'System.Environment'                                      = @{ Member = @('GetFolderPath', 'OSVersion') }
        'System.Threading.Thread'                                 = @{ Member = @('CurrentThread') }
        'System.Math'                                             = @{ Member = @('Floor', 'Max', 'Min', 'Pow', 'Round') }
        'System.StringComparison'                                 = @{ Member = @('OrdinalIgnoreCase') }
        'System.Collections.ArrayList'                            = @{ Member = @('new') }
        'timespan'                                                = @{ Member = @('FromMilliseconds') }
    }
}

function Get-ReadOnlyUiMethodRule {
    # Extra methods the window code may call on a value.
    $any = @{ File = @() }
    $rule = @{}
    foreach ($name in @(
            # The window and its controls.
            'Activate', 'BringIntoView', 'Clear', 'Close', 'FindName', 'FindResource', 'Focus', 'RaiseAutomationEvent'
            'ScrollIntoView', 'ScrollToTop', 'SelectAll', 'ShowDialog', 'UpdateLayout', 'GetApartmentState'
            # Hearing what the person does.
            'Add_Checked', 'Add_Click', 'Add_Closed', 'Add_Closing', 'Add_GotKeyboardFocus', 'Add_Loaded'
            'Add_PreviewKeyDown', 'Add_SelectionChanged', 'Add_SizeChanged', 'Add_TextChanged', 'Add_Tick'
            # The timer, and freeing a picker or the second runspace.
            'Start', 'Stop', 'Dispose'
        )) {
        $rule[$name] = $any
    }
    # The second runspace. It runs one fixed script of the module, by these calls only.
    $rule['AddScript'] = @{ File = @('UiRun.ps1'); Text = '$shell.AddScript($script:UiWorkerScript.ToString())' }
    $rule['AddArgument'] = @{ File = @('UiRun.ps1') }
    $rule['Open'] = @{ File = @('UiRun.ps1'); Text = '$runspace.Open()' }
    $rule['BeginInvoke'] = @{ File = @('UiRun.ps1'); Text = '$shell.BeginInvoke()' }
    $rule['EndInvoke'] = @{ File = @('UiRun.ps1') }
    $rule['BeginStop'] = @{ File = @('UiRun.ps1', 'UiWindow.ps1') }
    return $rule
}

function Get-ReadOnlyUiFunctionName {
    # Window functions must be named Verb-Ui..., so that none can be mistaken for a
    # command that changes a tenant. The exported command is the one exception.
    return @('Show-M365ChecklistReader')
}

function Get-RuleFile {
    # The files a rule is tied to. None means any file.
    param($Rule)
    return @(@($Rule.File) | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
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

    $commandRules = Get-ReadOnlyCommandRule
    $allowedVerbs = Get-ReadOnlyAllowedVerb
    $plainTypes = @(Get-ReadOnlyPlainType)
    $staticRules = Get-ReadOnlyStaticRule
    $methodRules = Get-ReadOnlyMethodRule
    $dynamicFiles = Get-ReadOnlyDynamicCallFile
    $sessionRules = Get-ReadOnlySessionCommandRule
    $uiCommandNames = @()
    $uiFunctionNames = @()
    if ($RuleSet -eq 'Ui') {
        # A window rule takes the place of the core rule of the same name, in the window code only.
        $uiRules = Get-ReadOnlyUiCommandRule
        $uiCommandNames = @($uiRules.Keys)
        foreach ($key in $uiRules.Keys) { $commandRules[$key] = $uiRules[$key] }
        $uiFunctionNames = Get-ReadOnlyUiFunctionName
        $plainTypes = @($plainTypes) + @(Get-ReadOnlyUiPlainType)
        $extra = Get-ReadOnlyUiStaticRule
        foreach ($key in $extra.Keys) { $staticRules[$key] = $extra[$key] }
        $extra = Get-ReadOnlyUiMethodRule
        foreach ($key in $extra.Keys) { $methodRules[$key] = $extra[$key] }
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

    # 2. Every command call must be a module function or on the list, in its file and form.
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
        if (-not $commandRules.ContainsKey($name)) {
            $violations.Add("${FileName}:${line}: calls '$name', which is not on the list of commands.")
            continue
        }

        $rule = $commandRules[$name]
        if (@(Get-RuleFile $rule).Count -gt 0 -and @(Get-RuleFile $rule) -notcontains $FileName) {
            $violations.Add("${FileName}:${line}: calls '$name', which may only be called in: $(@(Get-RuleFile $rule) -join ', ').")
        }
        if (-not [string]::IsNullOrEmpty($rule.Pattern) -and $command.Extent.Text -cnotmatch $rule.Pattern) {
            $violations.Add("${FileName}:${line}: '$name' is not called in the one allowed form: $($command.Extent.Text)")
        }
        if (@('ForEach-Object', 'Where-Object') -contains $name) {
            # With a script block the code is in the source and is scanned. With a
            # member name, a method could be called that the scan never sees.
            foreach ($element in @($command.CommandElements | Select-Object -Skip 1)) {
                if ($element -isnot [System.Management.Automation.Language.ScriptBlockExpressionAst]) {
                    $violations.Add("${FileName}:${line}: '$name' may only be given a script block: $($command.Extent.Text)")
                    break
                }
            }
        }
    }

    # 3. Nothing may be sent to a file with a redirection sign.
    foreach ($redirection in @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.FileRedirectionAst] }, $true))) {
        $violations.Add("${FileName}:$($redirection.Extent.StartLineNumber): sends output to a file: $($redirection.Extent.Text)")
    }

    # 4. Every type that is named must be on a list. With ::, the member must be too.
    $typeNodes = @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.TypeExpressionAst] -or $node -is [System.Management.Automation.Language.TypeConstraintAst] }, $true))
    foreach ($type in $typeNodes) {
        $typeName = $type.TypeName.FullName
        $line = $type.Extent.StartLineNumber
        $parent = $type.Parent
        $isStatic = ($type -is [System.Management.Automation.Language.TypeExpressionAst] -and $parent -is [System.Management.Automation.Language.MemberExpressionAst] -and $parent.Static -and $parent.Expression -eq $type)
        if (-not $isStatic) {
            if ($plainTypes -notcontains $typeName) {
                $violations.Add("${FileName}:${line}: names the type [$typeName], which is not on the list.")
            }
            continue
        }
        if (-not $staticRules.ContainsKey($typeName)) {
            $violations.Add("${FileName}:${line}: uses [$typeName]::, which is not on the list.")
            continue
        }
        $rule = $staticRules[$typeName]
        $member = ''
        if ($parent.Member -is [System.Management.Automation.Language.StringConstantExpressionAst]) { $member = [string]$parent.Member.Value }
        if (@($rule.Member) -cnotcontains $member) {
            $violations.Add("${FileName}:${line}: uses [$typeName]::$($parent.Member.Extent.Text), which is not on the list of members.")
        }
        if (@(Get-RuleFile $rule).Count -gt 0 -and @(Get-RuleFile $rule) -notcontains $FileName) {
            $violations.Add("${FileName}:${line}: uses [$typeName]::, which may only be used in: $(@(Get-RuleFile $rule) -join ', ').")
        }
        if (-not [string]::IsNullOrEmpty($rule.Text) -and $parent.Extent.Text -cne $rule.Text) {
            $violations.Add("${FileName}:${line}: [$typeName]:: is not used in the one allowed form: $($parent.Extent.Text)")
        }
    }

    # 5. Every method called on a value must be on the list, and its name must be written out.
    foreach ($call in @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.InvokeMemberExpressionAst] }, $true))) {
        $line = $call.Extent.StartLineNumber
        if ($call.Member -isnot [System.Management.Automation.Language.StringConstantExpressionAst]) {
            $violations.Add("${FileName}:${line}: calls a method whose name is not written out: $($call.Extent.Text)")
            continue
        }
        if ($call.Static) { continue }
        $method = [string]$call.Member.Value
        if (-not $methodRules.ContainsKey($method)) {
            $violations.Add("${FileName}:${line}: calls the method '$method', which is not on the list.")
            continue
        }
        $rule = $methodRules[$method]
        if (@(Get-RuleFile $rule).Count -gt 0 -and @(Get-RuleFile $rule) -notcontains $FileName) {
            $violations.Add("${FileName}:${line}: calls the method '$method', which may only be called in: $(@(Get-RuleFile $rule) -join ', ').")
        }
        if (-not [string]::IsNullOrEmpty($rule.Text) -and $call.Extent.Text -cne $rule.Text) {
            $violations.Add("${FileName}:${line}: the method '$method' is not called in the one allowed form: $($call.Extent.Text)")
        }
    }

    # 6. Variables that reach outside the script. $ExecutionContext can run text as
    #    code. A drive such as function: or variable: can replace a command. The
    #    environment may be read by the window code, and never set.
    foreach ($variable in @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.VariableExpressionAst] }, $true))) {
        $line = $variable.Extent.StartLineNumber
        $path = $variable.VariablePath
        if ($path.UserPath -match '^(?i)(global:|script:|local:|private:)?ExecutionContext$') {
            $violations.Add("${FileName}:${line}: uses `$ExecutionContext.")
        }
        if ($path.IsDriveQualified) {
            if ($RuleSet -ne 'Ui' -or $path.DriveName -ne 'env') {
                $violations.Add("${FileName}:${line}: uses the drive variable $($variable.Extent.Text).")
            }
        }
    }
    foreach ($assignment in @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.AssignmentStatementAst] }, $true))) {
        $targets = @($assignment.Left.FindAll({ param($node) $node -is [System.Management.Automation.Language.VariableExpressionAst] -and $node.VariablePath.IsDriveQualified }, $true))
        if ($targets.Count -gt 0) {
            $violations.Add("${FileName}:$($assignment.Extent.StartLineNumber): sets a drive variable: $($assignment.Left.Extent.Text)")
        }
    }

    # 7. No path on another computer may be written in the source.
    foreach ($text in @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.StringConstantExpressionAst] -or $node -is [System.Management.Automation.Language.ExpandableStringExpressionAst] }, $true))) {
        if ([string]$text.Value -match '^\\\\[A-Za-z0-9.$?]') {
            $violations.Add("${FileName}:$($text.Extent.StartLineNumber): names a path on another computer: $($text.Extent.Text)")
        }
    }

    # 8. No class may be defined, because its methods would be new, unlisted code paths.
    foreach ($definition in @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.TypeDefinitionAst] -or $node -is [System.Management.Automation.Language.UsingStatementAst] }, $true))) {
        $violations.Add("${FileName}:$($definition.Extent.StartLineNumber): defines a class or has a using statement.")
    }

    # 9. No write method and no other client may be named anywhere, even in a string.
    $writeMethod = [regex]::Matches($ScriptText, '(?i)-Method[\s:]+[''"]?(POST|PUT|PATCH|DELETE)\b')
    foreach ($match in $writeMethod) {
        $violations.Add("${FileName}: names a write method: $($match.Value)")
    }
    $otherClients = [regex]::Matches($ScriptText, '(?i)\b(Invoke-RestMethod|Invoke-WebRequest|Invoke-Expression|Invoke-Command|Start-Process|Add-Type|HttpClient|WebClient|TcpClient|InvokeScript|NewScriptBlock|AddCommand|DownloadString|DownloadFile)\b')
    foreach ($match in $otherClients) {
        # The window code may name the commands that its rules allow, in their own files only.
        if ($uiCommandNames -contains $match.Value -and @($commandRules[$match.Value].File) -contains $FileName) { continue }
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
