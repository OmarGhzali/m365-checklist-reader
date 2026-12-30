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
        # Loads one of Microsoft's two modules in the exact version that was tested,
        # when that version is installed. By fixed names, in one file. It installs nothing.
        'Import-Module'                      = @{ File = @('Connect.ps1'); Pattern = "^Import-Module -Name ('Microsoft\.Graph\.Authentication' -RequiredVersion \`$script:TestedModule\.Graph|'ExchangeOnlineManagement' -RequiredVersion \`$script:TestedModule\.Exchange) -Global -ErrorAction Stop`$" }
        # Asks whether a command exists, by a fixed name. The two patterns with
        # -ListImported ask only about what is loaded already, and load nothing.
        'Get-Command'                        = @{ File = @(); Pattern = "^Get-Command -Name ('[A-Za-z]+-[A-Za-z]+' -ErrorAction SilentlyContinue|'(Connect-MgGrap\[h\]|Connect-ExchangeOnlin\[e\])' -ListImported -ErrorAction SilentlyContinue|\('Test-Check' \+ \`$definition\.Id\) -CommandType Function -ErrorAction Stop)`$" }
        # Local files: the module's own function files, and a file the person named.
        'Get-ChildItem'                      = @{ File = @('M365ChecklistReader.psm1'); Pattern = "^Get-ChildItem -LiteralPath \`$folderPath -Filter '\*\.ps1' -Recurse`$" }
        'Get-Content'                        = @{ File = @('Save-TextFile.ps1', 'Strings.ps1'); Pattern = '^Get-Content -LiteralPath \$Path -Raw -Encoding UTF8$' }
        'New-Item'                           = @{ File = @('Invoke-M365ChecklistReader.ps1'); Pattern = '^New-Item -ItemType Directory -Path \$OutputPath$' }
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
        # A cast from a number, to write a character that the source, which is plain
        # ASCII, cannot hold: the marks that keep an address left to right.
        'char'
        'object', 'object[]', 'hashtable', 'ordered', 'pscustomobject', 'ref', 'ValueType'
        # The type of a parameter that holds a script block of the module itself.
        'scriptblock'
        'System.Collections.IDictionary', 'System.Collections.IEnumerable'
        # A failure that was caught, to read its code, its name and the failures inside it.
        'System.Exception', 'System.Management.Automation.ErrorRecord'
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
        # The one write of the module, in Save-TextFile: the text, as UTF-8 with no
        # byte order mark, to the path that the function was given.
        'System.IO.File'                      = @{ Member = @('WriteAllText'); File = @('Save-TextFile.ps1'); Text = '[System.IO.File]::WriteAllText($Path, $content, $encoding)' }
        'System.Text.UTF8Encoding'            = @{ Member = @('new'); File = @('Save-TextFile.ps1'); Text = '[System.Text.UTF8Encoding]::new($false)' }
        'System.Environment'                  = @{ Member = @('NewLine'); File = @('Save-TextFile.ps1') }
        # A failure of the tool's own, made to be thrown. It holds the words and a fixed code.
        'System.InvalidOperationException'    = @{ Member = @('new'); File = @('ToolFailure.ps1'); Text = '[System.InvalidOperationException]::new($Message)' }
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
        'Get-ChildItem' = @{ File = @('UiLogic.ps1', 'UiMemory.ps1', 'UiSettings.ps1'); Pattern = '^Get-ChildItem -LiteralPath \$Path -Force$' }
        'Get-Content'   = @{ File = @('UiLogic.ps1', 'UiWindow.ps1', 'UiMemory.ps1', 'UiSettings.ps1'); Pattern = '^Get-Content -LiteralPath \$(file|path) -Raw -Encoding UTF8$' }
        # The one write of the app outside the output folder: a small file that
        # holds which tenant was read last, kept only when the person asks for it.
        # One file, UiMemory.ps1, makes the app's own folder and writes that file,
        # each in one exact form. Nothing is deleted: forgetting writes empty values.
        # In the window code this rule takes the place of the core rule, so the
        # window code cannot make any other folder. The write itself is one .NET
        # call, held by Get-ReadOnlyUiStaticRule.
        #
        # UiSettings.ps1 writes one more small file into the same folder: the
        # language the person chose for the window, and nothing else. It may make
        # that folder in one exact form of its own, and no other folder.
        'New-Item'      = @{
            File    = @('UiMemory.ps1', 'UiSettings.ps1')
            Pattern = @{
                'UiMemory.ps1'   = '^New-Item -ItemType Directory -Path \$memoryFolder -ErrorAction Stop$'
                'UiSettings.ps1' = '^New-Item -ItemType Directory -Path \$settingsFolder -ErrorAction Stop$'
            }
        }
    }
}

function Get-RuleForm {
    # The one form a rule allows in a file. A rule that holds a table of forms
    # has one form for each file, by the name of the file. A file that the table
    # does not name gets a form that nothing matches.
    param($Form, [string]$FileName)

    if ($Form -is [hashtable]) {
        if ($Form.ContainsKey($FileName)) { return [string]$Form[$FileName] }
        return '^(?!)no form for this file$'
    }
    return [string]$Form
}

function Get-ReadOnlyUiPlainType {
    # Extra types the window code may name where nothing is called on the type.
    return @(
        'timespan', 'version', 'void'
        # Hears that Windows changed to or from a high-contrast theme.
        'System.ComponentModel.PropertyChangedEventHandler'
    )
}

function Get-ReadOnlyUiStaticRule {
    # Extra types the window code may use with the [type]::member syntax.
    return @{
        # The one write of the window code: the app's own small file, as UTF-8 with
        # no byte order mark, in one exact form, in UiMemory.ps1. In the window code
        # these rules take the place of the core rules for the same types.
        # The second write: the chosen language, in UiSettings.ps1, in one exact
        # form of its own. Each of the two files may use only its own form.
        'System.IO.File'                                          = @{
            Member = @('WriteAllText')
            File   = @('UiMemory.ps1', 'UiSettings.ps1')
            Text   = @{
                'UiMemory.ps1'   = '[System.IO.File]::WriteAllText($memoryFile, $content, $encoding)'
                'UiSettings.ps1' = '[System.IO.File]::WriteAllText($settingsFile, $content, $encoding)'
            }
        }
        'System.Text.UTF8Encoding'                                = @{ Member = @('new'); File = @('UiMemory.ps1', 'UiSettings.ps1'); Text = '[System.Text.UTF8Encoding]::new($false)' }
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
        'System.Environment'                                      = @{ Member = @('GetFolderPath', 'OSVersion', 'NewLine') }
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
            'BringIntoView', 'FindName', 'FindResource', 'Focus', 'RaiseAutomationEvent'
            'ScrollIntoView', 'ScrollToTop', 'SelectAll', 'UpdateLayout', 'GetApartmentState'
            # Finds the row of a list that is chosen, so that the keyboard focus can be
            # put on it. It reads the window only.
            'ContainerFromIndex'
            # Hearing what the person does.
            'Add_Checked', 'Add_Click', 'Add_Closed', 'Add_Closing', 'Add_GotFocus', 'Add_GotKeyboardFocus', 'Add_Loaded'
            'Add_PreviewKeyDown', 'Add_SelectionChanged', 'Add_SizeChanged', 'Add_TextChanged', 'Add_Tick'
        )) {
        $rule[$name] = $any
    }
    # Names that many kinds of value have. Start on a timer starts a timer, and
    # Start on a process starts a program. So each of these may be called only on
    # the values named here. Target is what the text before the dot must match.
    $rule['Start'] = @{ File = @('UiRun.ps1'); Target = '^\$state\.Timer$' }
    $rule['Stop'] = @{ File = @('UiRun.ps1', 'UiWindow.ps1'); Target = '^\$state\.Timer$' }
    $rule['Close'] = @{ File = @('UiRun.ps1'); Target = '^\$state\.Window$' }
    $rule['Dispose'] = @{ File = @('UiRun.ps1', 'UiWindow.ps1'); Target = '^\$(dialog|state\.Run\.PowerShell|state\.Runspace)$' }
    $rule['Clear'] = @{ File = @('UiWindow.ps1'); Target = '^\$view\.GroupDescriptions$' }
    $rule['ShowDialog'] = @{ File = @('Show-M365ChecklistReader.ps1', 'UiWindow.ps1'); Target = '^\$(window|dialog)$' }
    $rule['Activate'] = @{ File = @('UiWindow.ps1'); Target = '^\$script:UiState\.Window$' }
    # The second runspace. It runs one fixed script of the module, by these calls only.
    $rule['AddScript'] = @{ File = @('UiRun.ps1'); Text = '$shell.AddScript($script:UiWorkerScript.ToString())' }
    $rule['AddArgument'] = @{ File = @('UiRun.ps1') }
    $rule['Open'] = @{ File = @('UiRun.ps1'); Text = '$runspace.Open()' }
    $rule['BeginInvoke'] = @{ File = @('UiRun.ps1'); Text = '$shell.BeginInvoke()' }
    $rule['EndInvoke'] = @{ File = @('UiRun.ps1') }
    $rule['BeginStop'] = @{ File = @('UiRun.ps1', 'UiWindow.ps1') }
    return $rule
}

function Get-ReadOnlyUiPropertyName {
    # The properties that the window code may set on a value, by name. Setting a
    # property can do more than it seems: the Source of a picture or a frame loads
    # from an address, and a link has an address to open. So a name that is not
    # here is refused. None of these loads or opens anything.
    return @(
        # The controls of the window.
        'Columns', 'Content', 'DataContext', 'FontSize', 'Height', 'IsChecked', 'IsEnabled', 'IsExpanded', 'IsTabStop'
        'IsDefault', 'ItemsSource', 'Margin', 'Maximum', 'MaxWidth', 'SelectedIndex', 'Style', 'Tag', 'Text', 'Topmost', 'Value'
        'Visibility', 'Width'
        # The progress bar of a run whose number of steps is not known: it then shows
        # no length. A switch on a control, which loads and opens nothing.
        'IsIndeterminate'
        # A key press or a closing window that the code has dealt with.
        'Cancel', 'Handled'
        # The file and folder pickers.
        'CheckFileExists', 'Description', 'Filter', 'InitialDirectory', 'SelectedPath', 'ShowNewFolderButton', 'Title'
        # The timer and the second runspace.
        'Interval', 'ApartmentState', 'ThreadOptions', 'Runspace'
        # The window's own notes about itself, and the options of a read.
        'AboutReturnFocus', 'CancelRequested', 'CancelTime', 'Choosing', 'ChosenParent','CloseWhenStopped', 'CurrentIndex', 'DefaultOutputPath'
        'DefaultRedirected', 'Document', 'Handle', 'HighContrast', 'LightBrush', 'Memory', 'Notice', 'NotRun'
        'Prerequisite', 'Result', 'ReturnFocus', 'Row', 'Run', 'Screen', 'ThemeHandler', 'Timer'
        # The language of the window, the direction it runs in, and what the window
        # keeps so that it can say the same things again in another language.
        'Language', 'FlowDirection', 'Copied', 'Issue', 'MemoryNote', 'Message', 'Raw', 'SignedOut', 'StartLayout'
        'DnsServer', 'Html', 'MaxSignIns', 'OlderExchangeSignIn', 'OutputPath', 'SignInLogDays', 'SignOut'
        'SkipDns', 'SkipExchange', 'SnapshotPath', 'TenantId', 'InformationIndex', 'WarningIndex'
        # The three values of the remembered tenant, and the tick.
        'account', 'defaultDomain', 'remember', 'tenantId'
    )
}

function Get-ReadOnlyDeniedFunctionName {
    # Why a function of the module may not have this name, or nothing when it may.
    # A call to a function of the module is trusted by its name. So a function
    # must not carry the name of a command from outside: one on the lists, one of
    # Microsoft's modules, or one that PowerShell already knows on this computer.
    # An alias of that name would even run in place of the function.
    param([Parameter(Mandatory = $true)][string]$Name)

    $listed = @((Get-ReadOnlyCommandRule).Keys) + @((Get-ReadOnlySessionCommandRule).Keys) + @((Get-ReadOnlyUiCommandRule).Keys)
    if ($listed -contains $Name) {
        return 'it is the name of a command on the lists'
    }
    if ($Name -match '^(?i)(Invoke-RestMethod|Invoke-WebRequest|Invoke-Expression|Invoke-Command|Invoke-Item|Start-Process|Add-Type)$') {
        return 'it is the name of a command that is never allowed'
    }
    if ($Name -match '^(?i)[A-Za-z]+-(Mg|Exo|Az|AzureAD|Msol|PnP|SPO|Cs)[A-Z0-9]') {
        return 'it looks like a command of one of Microsoft''s modules'
    }
    $ownModules = @('', 'M365ChecklistReader')
    foreach ($found in @(Get-Command -Name $Name -All -ErrorAction SilentlyContinue)) {
        $kind = [string]$found.CommandType
        if ($kind -eq 'Function' -or $kind -eq 'Filter') {
            if ($ownModules -contains [string]$found.Source) { continue }
        }
        return "PowerShell knows it on this computer as a command from outside ($kind)"
    }
    return ''
}

function Get-SignInArgumentViolation {
    # Holds what the two sign-ins are given. The scan holds each sign-in to the
    # form "Connect-... @parameters". This holds every use of $parameters and of
    # $scopes in Connect.ps1 to the few exact forms below, so that nothing can be
    # added to a sign-in by another route, such as += or a second name for the
    # same table.
    param([Parameter(Mandatory = $true)][string]$ScriptText, [string]$FileName = 'Connect.ps1')

    $tokens = $null
    $errors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseInput($ScriptText, [ref]$tokens, [ref]$errors)
    $allowed = @{
        parameters = @(
            '$parameters = @{ Scopes = $scopes; NoWelcome = $true; ContextScope = ''Process''; ErrorAction = ''Stop'' }'
            '$parameters = @{ ShowBanner = $false; ErrorAction = ''Stop'' }'
            '$parameters.TenantId = $TenantId'
            '$parameters.DisableWAM = $true'
            'Connect-MgGraph @parameters'
            'Connect-ExchangeOnline @parameters'
        )
        scopes     = @(
            '$scopes = @(Get-GraphScopeName)'
            '$parameters = @{ Scopes = $scopes; NoWelcome = $true; ContextScope = ''Process''; ErrorAction = ''Stop'' }'
            # Reads only: which scopes the session lacks.
            '$missing = @($scopes | Where-Object { $granted -notcontains $_ })'
        )
    }
    foreach ($variable in @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.VariableExpressionAst] }, $true))) {
        $name = ([string]$variable.VariablePath.UserPath).ToLowerInvariant()
        if (-not $allowed.ContainsKey($name)) { continue }
        # The statement or the command that the variable stands in.
        $holder = $variable.Parent
        while ($null -ne $holder -and $holder -isnot [System.Management.Automation.Language.AssignmentStatementAst] -and $holder -isnot [System.Management.Automation.Language.CommandAst]) {
            $holder = $holder.Parent
        }
        $text = ''
        if ($null -ne $holder) {
            $text = $holder.Extent.Text
            # A command on the right of an assignment is judged with the assignment.
            $outer = $holder.Parent
            while ($null -ne $outer -and $outer -isnot [System.Management.Automation.Language.AssignmentStatementAst] -and $outer -isnot [System.Management.Automation.Language.FunctionDefinitionAst]) { $outer = $outer.Parent }
            if ($outer -is [System.Management.Automation.Language.AssignmentStatementAst]) { $text = $outer.Extent.Text }
        }
        if (@($allowed[$name]) -cnotcontains $text) {
            $shown = $text
            if ($shown -eq '') { $shown = $variable.Parent.Extent.Text }
            "${FileName}:$($variable.Extent.StartLineNumber): uses `$$($variable.VariablePath.UserPath) of a sign-in in a form that is not allowed: $shown"
        }
    }
    # The two tables are each built once.
    foreach ($form in @($allowed.parameters | Select-Object -First 2)) {
        $count = @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.AssignmentStatementAst] }, $true) | Where-Object { $_.Extent.Text -ceq $form }).Count
        if ($count -ne 1) { "${FileName}: builds the arguments of a sign-in $count times, not once: $form" }
    }
}

function Get-ReadOnlyLoadedFolder {
    # The folders whose files the module loads. A test holds this to the psm1.
    return @('Private', 'Public', 'Ui')
}

function Get-XamlViolation {
    # Returns one line for each thing in the window markup that could do more
    # than draw a window. The markup is loaded with full trust, so a provider of
    # objects, a type from outside or an address in it would run or load something.
    param(
        [Parameter(Mandatory = $true)][string]$XamlText,
        [Parameter(Mandatory = $true)][string]$FileName
    )

    $violations = New-Object 'System.Collections.Generic.List[string]'
    $presentation = 'http://schemas.microsoft.com/winfx/2006/xaml/presentation'
    $language = 'http://schemas.microsoft.com/winfx/2006/xaml'
    $document = New-Object System.Xml.XmlDocument
    $document.XmlResolver = $null
    try {
        $document.LoadXml($XamlText)
    }
    catch {
        return @("${FileName}: is not well-formed XML.")
    }
    if ($null -ne $document.DocumentType) {
        $violations.Add("${FileName}: has a document type declaration.")
    }

    # Elements that draw, lay out, style or animate. Nothing else.
    $elements = @(
        'AccessText', 'BeginStoryboard', 'Border', 'Button', 'CheckBox', 'ColumnDefinition', 'ContentControl', 'ContentPresenter'
        'ControlTemplate', 'CornerRadius', 'CubicEase', 'DataTemplate', 'DataTrigger', 'DockPanel', 'DoubleAnimation'
        'DrawingGroup', 'DrawingImage', 'Duration', 'Ellipse', 'Expander', 'FontFamily', 'Geometry', 'GeometryDrawing', 'Grid'
        'GroupStyle', 'ItemsControl', 'ItemsPresenter', 'Label', 'ListBox', 'Path', 'ProgressBar', 'RadioButton', 'Rectangle'
        'RectangleGeometry', 'RepeatButton', 'RotateTransform', 'RowDefinition', 'ScrollViewer', 'Setter', 'SolidColorBrush'
        'StackPanel', 'Storyboard', 'Style', 'TextBlock', 'TextBox', 'Thickness', 'Thumb', 'ToggleButton', 'Track', 'Trigger'
        'UniformGrid', 'Viewbox', 'Window', 'WrapPanel'
        # The pop-up button that chooses the language of the window: a ComboBox, the
        # things in its list and the Popup that holds the list. A ComboBox shows what
        # it is given and runs nothing.
        'ComboBox', 'ComboBoxItem', 'Popup'
        # The shadow under the tile of the app, under a sheet and under an open pop-up.
        # It only draws.
        'DropShadowEffect'
    )
    $extensions = @('Binding', 'DynamicResource', 'RelativeSource', 'StaticResource', 'TemplateBinding')
    $languageAttributes = @('Key', 'Name')

    foreach ($node in @($document.SelectNodes('//*'))) {
        # A property written as an element, such as Grid.RowDefinitions, is judged by its owner.
        $owner = ([string]$node.LocalName).Split('.')[0]
        if ($node.NamespaceURI -ne $presentation) {
            $violations.Add("${FileName}: has the element <$($node.Name)>, which is not a part of the window.")
        }
        elseif ($elements -cnotcontains $owner) {
            $violations.Add("${FileName}: has the element <$($node.Name)>, which is not on the list.")
        }
        foreach ($attribute in @($node.Attributes)) {
            $value = [string]$attribute.Value
            if ($attribute.Name -eq 'xmlns' -or $attribute.Prefix -eq 'xmlns') {
                $isDefault = ($attribute.Name -eq 'xmlns' -and $value -ceq $presentation)
                $isLanguage = ($attribute.Name -eq 'xmlns:x' -and $value -ceq $language)
                if ($node -ne $document.DocumentElement -or -not ($isDefault -or $isLanguage)) {
                    $violations.Add("${FileName}: declares the namespace $($attribute.Name)=""$value"". Only the two standard ones are allowed, on the first element.")
                }
                continue
            }
            if ($attribute.NamespaceURI -eq $language) {
                if ($languageAttributes -cnotcontains $attribute.LocalName) {
                    $violations.Add("${FileName}: uses $($attribute.Name), which is not allowed.")
                }
            }
            elseif ($attribute.NamespaceURI -ne '') {
                $violations.Add("${FileName}: uses the attribute $($attribute.Name) from another namespace.")
            }
            $property = ([string]$attribute.LocalName).Split('.')[-1]
            if (@('Source', 'NavigateUri', 'Uri', 'ObjectType', 'MethodName', 'ObjectInstance', 'CommandParameter', 'CommandTarget') -contains $property) {
                $violations.Add("${FileName}: sets $($attribute.Name), which can load or run something.")
            }
            # The only commands are the four of a scroll bar, which page it.
            if ($property -eq 'Command' -and $value -cnotmatch '^ScrollBar\.Page(Up|Down|Left|Right)Command$') {
                $violations.Add("${FileName}: sets $($attribute.Name) to a command that is not on the list: $value")
            }
            foreach ($match in [regex]::Matches($value, '\{\s*(?<name>[^\s{}]+)')) {
                $extension = [string]$match.Groups['name'].Value
                if ($extensions -cnotcontains $extension) {
                    $violations.Add("${FileName}: uses the markup extension {$extension}, which is not on the list.")
                }
            }
            # An address, a path, a type from outside, or a binding to a source
            # other than the control itself.
            if ($value -match '(?i)clr-namespace|assembly=|://|^\s*\\\\|pack:|file:|(?<![A-Za-z])Source\s*=') {
                $violations.Add("${FileName}: the attribute $($attribute.Name) names something outside the window: $value")
            }
        }
    }
    foreach ($node in @($document.SelectNodes('//processing-instruction()'))) {
        if ($node.Name -ne 'xml') { $violations.Add("${FileName}: has the processing instruction <?$($node.Name)?>.") }
    }
    return $violations.ToArray()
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

function Test-IsTopLevelFunction {
    # True when a function is defined at the top of its file: not inside another
    # function, a script block, an if or a loop. Only such a function is surely
    # there when the module has loaded.
    param($Function, $Root)

    $block = $Function.Parent
    return ($block -is [System.Management.Automation.Language.NamedBlockAst] -and $block.Parent -eq $Root -and $null -eq $Root.BeginBlock -and $null -eq $Root.ProcessBlock -and $null -eq $Root.DynamicParamBlock)
}

function Get-SourceFunctionName {
    # Names of the functions defined at the top of the given source text. A
    # function defined anywhere else is left out, and the scan reports it.
    param([string]$ScriptText)

    $tokens = $null
    $errors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseInput($ScriptText, [ref]$tokens, [ref]$errors)
    return @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true) | Where-Object { Test-IsTopLevelFunction -Function $_ -Root $ast } | ForEach-Object { $_.Name })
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
        # A function inside another block may never be defined when the module
        # runs. A call to its name would then reach a command from outside.
        if (-not (Test-IsTopLevelFunction -Function $function -Root $ast)) {
            $violations.Add("${FileName}:$($function.Extent.StartLineNumber): defines the function '$($function.Name)' inside another block. Functions must be defined at the top of a file.")
        }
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
        $form = Get-RuleForm -Form $rule.Pattern -FileName $FileName
        if (-not [string]::IsNullOrEmpty($form) -and $command.Extent.Text -cnotmatch $form) {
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
        $form = Get-RuleForm -Form $rule.Text -FileName $FileName
        if (-not [string]::IsNullOrEmpty($form) -and $parent.Extent.Text -cne $form) {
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
        if (-not [string]::IsNullOrEmpty($rule.Target) -and $call.Expression.Extent.Text -cnotmatch $rule.Target) {
            $violations.Add("${FileName}:${line}: the method '$method' is called on a value it is not allowed on: $($call.Extent.Text)")
        }
    }

    # 5b. In the window code, every property that is set must be on the list, and
    #     its name must be written out. Setting a property can load or open something.
    if ($RuleSet -eq 'Ui') {
        $propertyNames = @(Get-ReadOnlyUiPropertyName)
        $setTargets = New-Object 'System.Collections.Generic.List[object]'
        foreach ($assignment in @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.AssignmentStatementAst] }, $true))) {
            $setTargets.Add($assignment.Left)
        }
        foreach ($step in @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.UnaryExpressionAst] }, $true))) {
            if ([string]$step.TokenKind -match 'PlusPlus|MinusMinus') { $setTargets.Add($step.Child) }
        }
        foreach ($target in $setTargets) {
            # The members that are written to: the target itself, or each one in a
            # list of targets, with any cast in front of it taken off.
            $members = New-Object 'System.Collections.Generic.List[object]'
            $waiting = New-Object 'System.Collections.Generic.Stack[object]'
            $waiting.Push($target)
            while ($waiting.Count -gt 0) {
                $node = $waiting.Pop()
                if ($node -is [System.Management.Automation.Language.ConvertExpressionAst] -or $node -is [System.Management.Automation.Language.AttributedExpressionAst]) { $waiting.Push($node.Child) }
                elseif ($node -is [System.Management.Automation.Language.ArrayLiteralAst]) { foreach ($element in $node.Elements) { $waiting.Push($element) } }
                elseif ($node -is [System.Management.Automation.Language.ParenExpressionAst]) { foreach ($inner in @($node.FindAll({ param($n) $n -is [System.Management.Automation.Language.MemberExpressionAst] }, $true))) { $members.Add($inner) } }
                elseif ($node -is [System.Management.Automation.Language.IndexExpressionAst]) { }
                elseif ($node -is [System.Management.Automation.Language.MemberExpressionAst]) { $members.Add($node) }
            }
            foreach ($member in $members) {
                $line = $member.Extent.StartLineNumber
                if ($member.Member -isnot [System.Management.Automation.Language.StringConstantExpressionAst]) {
                    $violations.Add("${FileName}:${line}: sets a property whose name is not written out: $($member.Extent.Text)")
                }
                elseif ($propertyNames -cnotcontains [string]$member.Member.Value) {
                    $violations.Add("${FileName}:${line}: sets the property '$($member.Member.Value)', which is not on the list: $($member.Extent.Text)")
                }
            }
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
    $root = (Get-Item -LiteralPath $SourceFolder).FullName.TrimEnd('\')
    $loadedFolders = @(Get-ReadOnlyLoadedFolder)
    foreach ($file in $files) {
        $texts[$file.FullName] = Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8
        # A function counts as one of the module's only when the module loads its
        # file: a .ps1 file under one of the folders that the psm1 reads.
        $relative = $file.FullName.Substring($root.Length).TrimStart('\')
        $top = $relative.Split('\')[0]
        if ($file.Extension -eq '.psm1') {
            if ($relative -ne 'M365ChecklistReader.psm1') { "$($file.Name): is a module file that the manifest does not name." }
            continue
        }
        if ($relative -eq $file.Name -or $loadedFolders -cnotcontains $top) {
            "$($file.Name): is a script that the module does not load. Its place is $relative."
            continue
        }
        foreach ($name in @(Get-SourceFunctionName -ScriptText $texts[$file.FullName])) {
            $reason = Get-ReadOnlyDeniedFunctionName -Name $name
            if ($reason -ne '') {
                "$($file.Name): defines the function '$name', which may not have that name: $reason."
                continue
            }
            $functionNames += $name
        }
    }
    foreach ($file in @($files | Where-Object { $_.Name -eq 'Connect.ps1' })) {
        Get-SignInArgumentViolation -ScriptText $texts[$file.FullName] -FileName $file.Name
    }
    foreach ($xaml in @(Get-ChildItem -LiteralPath $SourceFolder -Recurse -File | Where-Object { $_.Extension -eq '.xaml' })) {
        Get-XamlViolation -XamlText (Get-Content -LiteralPath $xaml.FullName -Raw -Encoding UTF8) -FileName $xaml.Name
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
