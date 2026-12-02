# Logic for the app window that needs no window. Everything here can be tested
# without WPF: paths, prerequisites, options, view rows, filters and messages.

function Get-UiDocumentFolder {
    # The Documents folder of the person who runs the app.
    return [System.Environment]::GetFolderPath('MyDocuments')
}

function Get-UiDefaultOutputPath {
    # A new dated folder, for example Documents\M365 Checklist Reader\2026-12-02 1430.
    # If that folder exists already, a number is added, so that nothing is replaced.
    param(
        [Parameter(Mandatory = $true)][string]$Root,
        [datetime]$Now = (Get-Date)
    )

    $stamp = $Now.ToString('yyyy-MM-dd HHmm', [System.Globalization.CultureInfo]::InvariantCulture)
    $parent = Join-Path -Path $Root -ChildPath 'M365 Checklist Reader'
    $first = Join-Path -Path $parent -ChildPath $stamp
    $path = $first
    $number = 2
    while (Test-Path -LiteralPath $path) {
        $path = "$first ($number)"
        $number++
    }
    return $path
}

function Test-UiSyncedPath {
    # True when the path is inside a folder that a sync client copies to the cloud.
    param(
        [AllowEmptyString()][string]$Path,
        [string[]]$SyncRoot = @($env:OneDrive, $env:OneDriveCommercial, $env:OneDriveConsumer)
    )

    if ([string]::IsNullOrWhiteSpace($Path)) {
        return $false
    }
    $candidate = $Path.Trim().TrimEnd('\') + '\'
    foreach ($root in @($SyncRoot)) {
        if ([string]::IsNullOrWhiteSpace($root)) { continue }
        $prefix = $root.Trim().TrimEnd('\') + '\'
        if ($candidate.StartsWith($prefix, [System.StringComparison]::OrdinalIgnoreCase)) {
            return $true
        }
    }
    return $false
}

function Get-UiShellName {
    # The name of the PowerShell the app runs in, as shown in the Start menu.
    # A module must be installed from the same one.
    param([string]$Edition = [string]$PSVersionTable.PSEdition)

    if ($Edition -eq 'Core') {
        return 'PowerShell 7'
    }
    return 'Windows PowerShell'
}

function Get-UiPrerequisite {
    # Says whether the two Microsoft modules are installed. The app never installs them.
    # It only shows the command to copy.
    param([object[]]$AvailableModule)

    $wanted = @(
        @{ Key = 'Graph'; Name = 'Microsoft.Graph.Authentication'; MinimumVersion = '2.0.0'; Purpose = 'Needed to read a tenant.' }
        @{ Key = 'Exchange'; Name = 'ExchangeOnlineManagement'; MinimumVersion = '3.0.0'; Purpose = 'Needed for the mail checks, 16 to 18.' }
    )
    if (-not $PSBoundParameters.ContainsKey('AvailableModule')) {
        $AvailableModule = @(Get-Module -ListAvailable -Name @($wanted | ForEach-Object { $_.Name }) -ErrorAction SilentlyContinue)
    }

    foreach ($entry in $wanted) {
        $newest = $null
        foreach ($module in @(Get-ItemList $AvailableModule)) {
            if ([string]$module.Name -ne $entry.Name) { continue }
            $version = $null
            try { $version = [version]([string]$module.Version) } catch { $version = [version]'0.0' }
            if ($null -eq $newest -or $version -gt $newest) { $newest = $version }
        }

        $found = ($null -ne $newest)
        $ready = ($found -and $newest -ge [version]$entry.MinimumVersion)
        $command = "Install-Module $($entry.Name) -Scope CurrentUser"
        if ($ready) {
            $statusText = "Found, version $newest. $($entry.Purpose)"
        }
        elseif ($found) {
            $statusText = "Version $newest was found. Version $($entry.MinimumVersion) or later is needed. $($entry.Purpose)"
            $command = "$command -Force"
        }
        else {
            $statusText = "Not found. $($entry.Purpose)"
        }

        [pscustomobject][ordered]@{
            Key            = [string]$entry.Key
            Name           = [string]$entry.Name
            Found          = $found
            Ready          = $ready
            Version        = $(if ($found) { [string]$newest } else { '' })
            MinimumVersion = [string]$entry.MinimumVersion
            StatusText     = $statusText
            InstallCommand = $command
        }
    }
}

function Get-UiMissingPrerequisite {
    # The modules that stop a tenant from being read with the chosen options.
    param(
        [object[]]$Prerequisite,
        [switch]$SkipExchange
    )

    foreach ($row in @(Get-ItemList $Prerequisite)) {
        if ($row.Ready) { continue }
        if ($row.Key -eq 'Exchange' -and $SkipExchange) { continue }
        $row
    }
}

function Get-UiMissingModuleMessage {
    # Plain words for the person, when a module is missing.
    param(
        [object[]]$Missing,
        [string]$ShellName = (Get-UiShellName)
    )

    $names = @(Get-ItemList $Missing | ForEach-Object { $_.Name })
    $advice = "The app does not install anything. Open $ShellName from the Start menu, paste the command shown under 'Before you read a tenant' and press Enter. Then choose 'Check again'."
    if ($names -contains 'ExchangeOnlineManagement' -and $names -notcontains 'Microsoft.Graph.Authentication') {
        $advice = "$advice Or tick 'Skip Exchange Online' to read the tenant without the mail checks."
    }
    return [pscustomobject][ordered]@{
        Kind   = 'MissingModule'
        Title  = 'A PowerShell module is needed first'
        Advice = "Missing: $($names -join ', '). $advice"
        Detail = ''
    }
}

function ConvertTo-UiRunParameter {
    # Checks the options on the start screen and turns them into the parameters of
    # Invoke-M365ChecklistReader. Returns a problem in plain words when an option is wrong.
    param(
        [AllowEmptyString()][string]$OutputPath,
        [AllowEmptyString()][string]$SnapshotPath,
        [AllowEmptyString()][string]$TenantId,
        [AllowEmptyString()][string]$SignInLogDays,
        [switch]$SkipExchange,
        [switch]$SkipDns,
        [switch]$Html
    )

    $problem = ''
    $field = ''
    $folder = ([string]$OutputPath).Trim().Trim('"')
    $tenant = ([string]$TenantId).Trim()
    $daysText = ([string]$SignInLogDays).Trim()
    $days = 30
    $fromSnapshot = -not [string]::IsNullOrWhiteSpace($SnapshotPath)

    if ([string]::IsNullOrWhiteSpace($folder)) {
        $problem = 'Choose an output folder.'
        $field = 'OutputPath'
    }
    elseif ($folder -notmatch '^([A-Za-z]:\\|\\\\[^\\]+\\[^\\]+)' -or $folder -match '[<>"|?*]' -or $folder.Substring(2) -match ':') {
        $problem = 'The output folder must be a full path, such as C:\Users\you\Documents\M365 Checklist Reader. It must not hold any of these characters: < > " | ? *'
        $field = 'OutputPath'
    }
    elseif (-not $fromSnapshot -and $tenant -ne '' -and $tenant -notmatch '^[A-Za-z0-9]([A-Za-z0-9.-]{0,251}[A-Za-z0-9])?$') {
        $problem = 'The tenant ID must be an ID such as 00000000-0000-0000-0000-000000000000, or a domain name such as example.com. Leave it empty to choose the tenant when you sign in.'
        $field = 'TenantId'
    }
    elseif (-not $fromSnapshot) {
        if ($daysText -eq '') { $daysText = '30' }
        if ($daysText -notmatch '^[0-9]{1,2}$' -or [int]$daysText -lt 1 -or [int]$daysText -gt 30) {
            $problem = 'Days of sign-in logs must be a whole number from 1 to 30.'
            $field = 'SignInLogDays'
        }
        else {
            $days = [int]$daysText
        }
    }

    if ($problem -eq '') {
        $planned = @('results.json', 'report.md')
        if (-not $fromSnapshot) { $planned += 'snapshot.json' }
        if ($Html) { $planned += 'report.html' }
        foreach ($name in $planned) {
            if (Test-Path -LiteralPath (Join-Path -Path $folder -ChildPath $name)) {
                $problem = "The output folder already holds a file named $name. The app does not replace files. Choose a new or empty folder."
                $field = 'OutputPath'
                break
            }
        }
    }

    $parameter = @{}
    if ($problem -eq '') {
        $parameter.OutputPath = $folder
        if ($Html) { $parameter.Html = $true }
        if ($fromSnapshot) {
            $parameter.SnapshotPath = [string]$SnapshotPath
        }
        else {
            if ($SkipExchange) { $parameter.SkipExchange = $true }
            if ($SkipDns) { $parameter.SkipDns = $true }
            if ($tenant -ne '') { $parameter.TenantId = $tenant }
            $parameter.SignInLogDays = $days
        }
    }

    return [pscustomobject][ordered]@{
        Valid     = ($problem -eq '')
        Problem   = $problem
        Field     = $field
        Parameter = $parameter
    }
}

function Get-UiStatusStyle {
    # How one status is shown: words, a shape and a colour. The shape and the words
    # carry the meaning. The colour only repeats it.
    # Each colour has a contrast of at least 4.5 to 1 on white. A test checks this.
    param([Parameter(Mandatory = $true)][string]$Status)

    switch ($Status) {
        'Pass' {
            $style = @{ Label = 'Pass'; ShapeName = 'tick'; Colour = '#1B6B2F'; Shape = 'M1.5,8.5 L3.5,6.5 L6.5,9.5 L12.5,2.5 L14.5,4.5 L6.5,13.5 Z' }
        }
        'Fail' {
            $style = @{ Label = 'Fail'; ShapeName = 'cross'; Colour = '#A4262C'; Shape = 'M3,1.5 L8,6.5 L13,1.5 L14.5,3 L9.5,8 L14.5,13 L13,14.5 L8,9.5 L3,14.5 L1.5,13 L6.5,8 L1.5,3 Z' }
        }
        'Warning' {
            $style = @{ Label = 'Warning'; ShapeName = 'triangle'; Colour = '#8A4B00'; Shape = 'F0 M8,1 L15.5,15 L0.5,15 Z M7.2,6 L8.8,6 L8.8,10.5 L7.2,10.5 Z M7.2,11.7 L8.8,11.7 L8.8,13.3 L7.2,13.3 Z' }
        }
        'Manual' {
            $style = @{ Label = 'Manual check'; ShapeName = 'ring'; Colour = '#0B5CAD'; Shape = 'F0 M8,1 A7,7 0 1 1 8,15 A7,7 0 1 1 8,1 Z M8,4 A4,4 0 1 0 8,12 A4,4 0 1 0 8,4 Z' }
        }
        'NotAvailable' {
            $style = @{ Label = 'Not available'; ShapeName = 'dash'; Colour = '#5A5A5A'; Shape = 'M1.5,6.5 L14.5,6.5 L14.5,9.5 L1.5,9.5 Z' }
        }
        'Error' {
            $style = @{ Label = 'Error'; ShapeName = 'diamond'; Colour = '#6B2FA0'; Shape = 'F0 M8,0.5 L15.5,8 L8,15.5 L0.5,8 Z M7.2,4 L8.8,4 L8.8,9 L7.2,9 Z M7.2,10.3 L8.8,10.3 L8.8,12 L7.2,12 Z' }
        }
        default {
            $style = @{ Label = $Status; ShapeName = 'dash'; Colour = '#5A5A5A'; Shape = 'M1.5,6.5 L14.5,6.5 L14.5,9.5 L1.5,9.5 Z' }
        }
    }
    return [pscustomobject][ordered]@{
        Status    = $Status
        Label     = [string]$style.Label
        ShapeName = [string]$style.ShapeName
        Shape     = [string]$style.Shape
        Colour    = [string]$style.Colour
    }
}

function ConvertTo-UiResultRow {
    # Turns the results into the rows the results list shows.
    # In high-contrast mode no colour is used, so that Windows chooses the colours.
    param(
        [object[]]$Result,
        [switch]$HighContrast
    )

    foreach ($item in @(Get-ItemList $Result)) {
        $style = Get-UiStatusStyle -Status ([string]$item.Status)
        $evidence = @(Get-ItemList $item.Evidence | ForEach-Object { [string]$_ } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
        if ($evidence.Count -gt 0) {
            $evidenceText = (@($evidence | ForEach-Object { "- $_" }) -join "`r`n")
        }
        else {
            $evidenceText = 'None recorded.'
        }
        $cis = [string]$item.CisReference
        if ([string]::IsNullOrWhiteSpace($cis)) { $cis = 'None.' }
        $licence = [string]$item.Licence
        if ([string]::IsNullOrWhiteSpace($licence)) { $licence = 'None.' }
        $listTitle = "$($item.Number). $($item.Title)"

        [pscustomobject][ordered]@{
            Id             = [string]$item.Id
            Number         = [int]$item.Number
            Group          = [string]$item.Group
            GroupHeading   = "$($item.Group). $($item.GroupTitle)"
            Title          = [string]$item.Title
            ListTitle      = $listTitle
            Status         = [string]$item.Status
            StatusLabel    = $style.Label
            Shape          = $style.Shape
            ShapeName      = $style.ShapeName
            Colour         = $style.Colour
            UseColour      = (-not $HighContrast)
            Detail         = [string]$item.Detail
            EvidenceText   = $evidenceText
            CisReference   = $cis
            Licence        = $licence
            Automation     = [string]$item.Automation
            DataSource     = [string]$item.DataSource
            AccessibleName = "Check $listTitle Status: $($style.Label)."
        }
    }
}

function Get-UiSummaryCount {
    # One row for each status, in the order the reports use, with the number of checks.
    param(
        [object[]]$Result,
        [switch]$HighContrast
    )

    $all = @(Get-ItemList $Result)
    foreach ($status in $script:StatusOrder) {
        $style = Get-UiStatusStyle -Status $status
        $count = @($all | Where-Object { [string]$_.Status -eq $status }).Count
        [pscustomobject][ordered]@{
            Status         = $status
            StatusLabel    = $style.Label
            Shape          = $style.Shape
            Colour         = $style.Colour
            UseColour      = (-not $HighContrast)
            Count          = $count
            AccessibleName = "$($style.Label): $count"
        }
    }
}

function Get-UiFilterOption {
    # The choices of the status filter. The first one shows every check.
    param([object[]]$Result)

    $all = @(Get-ItemList $Result)
    [pscustomobject][ordered]@{ Status = 'All'; Label = "All statuses ($($all.Count))" }
    foreach ($row in @(Get-UiSummaryCount -Result $all)) {
        [pscustomobject][ordered]@{ Status = $row.Status; Label = "$($row.StatusLabel) ($($row.Count))" }
    }
}

function Get-UiFilteredRow {
    # The rows with the chosen status. 'All', or nothing, gives every row.
    param(
        [object[]]$Row,
        [AllowEmptyString()][string]$Status = 'All'
    )

    foreach ($item in @(Get-ItemList $Row)) {
        if ([string]::IsNullOrWhiteSpace($Status) -or $Status -eq 'All' -or [string]$item.Status -eq $Status) {
            $item
        }
    }
}

function Get-UiResultDocument {
    # Loads results.json from the output folder the tool has just written.
    param([Parameter(Mandatory = $true)][string]$OutputPath)

    $file = Join-Path -Path $OutputPath -ChildPath 'results.json'
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) {
        throw "The results file '$file' was not found."
    }
    $document = ConvertFrom-Json -InputObject (Get-Content -LiteralPath $file -Raw -Encoding UTF8)
    if ($null -eq $document -or @(Get-ItemList $document.results).Count -eq 0) {
        throw "The results file '$file' holds no results."
    }
    return $document
}

function Get-UiResultHeading {
    # One line that says which tenant the results are for, and when it was read.
    param($Document)

    $name = ''
    $domain = ''
    $when = ''
    if ($null -ne $Document) {
        if ($null -ne $Document.tenant) {
            $name = ([string]$Document.tenant.displayName).Trim()
            $domain = ([string]$Document.tenant.defaultDomain).Trim()
        }
        $date = ConvertTo-UtcDate $Document.collectedAt
        if ($null -ne $date) {
            $when = $date.ToString('d MMMM yyyy, HH:mm', [System.Globalization.CultureInfo]::InvariantCulture) + ' UTC'
        }
    }
    if ($name -eq '') { $name = 'Tenant name not recorded' }
    if ($domain -ne '') { $name = "$name ($domain)" }
    if ($when -eq '') { $when = 'date not recorded' }
    return "$name. Read on $when."
}

function Get-UiErrorText {
    # Collects the messages of an error and of the errors inside it, without a stack trace.
    param($ErrorObject)

    $messages = New-Object 'System.Collections.Generic.List[string]'
    $exception = $null
    if ($null -ne $ErrorObject) {
        if ($ErrorObject -is [System.Management.Automation.ErrorRecord]) {
            $exception = $ErrorObject.Exception
            if ($null -ne $ErrorObject.ErrorDetails -and -not [string]::IsNullOrWhiteSpace([string]$ErrorObject.ErrorDetails.Message)) {
                $messages.Add([string]$ErrorObject.ErrorDetails.Message)
            }
        }
        elseif ($ErrorObject -is [System.Exception]) {
            $exception = $ErrorObject
        }
        else {
            $messages.Add([string]$ErrorObject)
        }
    }
    $depth = 0
    while ($null -ne $exception -and $depth -lt 8) {
        $text = [string]$exception.Message
        # A wrapper such as 'Exception calling "EndInvoke"' only repeats the message inside it.
        $isWrapper = ($null -ne $exception.InnerException -and $text -match '^Exception calling "')
        if (-not $isWrapper -and -not [string]::IsNullOrWhiteSpace($text) -and -not $messages.Contains($text)) {
            $messages.Add($text)
        }
        $exception = $exception.InnerException
        $depth++
    }
    return ($messages.ToArray() -join ' | ')
}

function ConvertTo-UiErrorMessage {
    # Turns a failure into plain words: what happened and what to do next.
    # The technical message is kept for the Details box, cleaned of anything token-like.
    param(
        [AllowEmptyString()][string]$Message,
        [ValidateSet('Read', 'Snapshot', 'Open', 'Other')][string]$Context = 'Other'
    )

    $detail = ConvertTo-SafeText -Text $Message -MaxLength 2000
    $kind = 'Unknown'
    $title = 'Something went wrong'
    $advice = 'Try again. If it happens again, report it to the person who gave you this app. Open Technical details below and copy the text, but leave out anything that names your tenant.'

    if ($Message -match '(?i)not valid JSON|is not a snapshot|schema version|snapshot file .* was not found|holds no results|results file .* was not found') {
        $kind = 'SnapshotNotValid'
        $title = 'That file is not a snapshot this app can read'
        $advice = 'Choose the file named snapshot.json from an output folder that this tool wrote. A results.json file or a report cannot be opened here. A snapshot from a newer version of the tool needs that version.'
    }
    elseif ($Message -match '(?i)already exists') {
        $kind = 'OutputFolder'
        $title = 'The output folder already holds output files'
        $advice = 'The app does not replace files. Choose a new or empty output folder, then try again.'
    }
    elseif ($Message -match '(?i)Access to the path|UnauthorizedAccessException|could not find a part of the path|PathTooLong|path is too long|not enough space|disk is full|illegal characters in path|cannot find drive|drive .* does not exist|network path was not found|read-only') {
        $kind = 'OutputFolder'
        $title = 'The output folder cannot be written to'
        $advice = 'Choose another output folder, for example one inside your Documents folder, then try again. Check that the folder is not read-only and that the disk is not full.'
    }
    elseif ($Message -match '(?i)module is needed|Connect-MgGraph.* is not recognized|Connect-ExchangeOnline.* is not recognized|could not load file or assembly|module .* could not be loaded|was not loaded because no valid module') {
        $kind = 'MissingModule'
        $title = 'A PowerShell module is needed first'
        $advice = "Look under 'Before you read a tenant' on the start screen. Install the module with the command shown there, then choose 'Check again'. If the module is installed but will not load, close the app and open it again."
    }
    elseif ($Message -match '(?i)current Microsoft Graph session is for tenant') {
        $kind = 'OtherTenant'
        $title = 'You are already signed in to another tenant'
        $advice = 'Close the app and open it again, then sign in to the tenant you want to read. Or clear the Tenant ID box to read the tenant you are signed in to.'
    }
    elseif ($Message -match '(?i)AADSTS65001|AADSTS65004|AADSTS90094|AADSTS50105|AADSTS500113|admin approval|admin consent|need[s]? consent|has not consented|Authorization_RequestDenied|Insufficient privileges|Forbidden|AccessDenied|Access is denied|not authorized|isn''t authorized|\b403\b') {
        $kind = 'MissingPermission'
        $title = 'The account does not have permission'
        $advice = 'The account you signed in with may not read this data, or an administrator has not yet approved the read permissions. Ask an administrator of the tenant to approve the four read permissions listed in the README, and to give your account the Global Reader role. Then try again.'
    }
    elseif ($Message -match '(?i)authentication_canceled|user cancel{1,2}ed|cancel{1,2}ed by the user|was cancel{1,2}ed|operation was cancel{1,2}ed|task was cancel{1,2}ed|AADSTS50126|InteractiveBrowserCredential authentication failed|authentication failed|window was closed|timed out waiting|pipeline has been stopped') {
        $kind = 'SignInCancelled'
        $title = 'Sign-in did not finish'
        $advice = "The sign-in window was closed, or sign-in was not completed. Nothing was read. Choose 'Read a tenant' to try again. The sign-in window can open behind this window."
    }
    elseif ($Message -match '(?i)No such host|could not be resolved|unable to connect|connection (attempt )?failed|actively refused|network is unreachable|proxy|SSL connection|name resolution') {
        $kind = 'Network'
        $title = 'Microsoft 365 could not be reached'
        $advice = 'Check the internet connection of this computer, then try again. On a business network, a proxy or firewall may block PowerShell.'
    }
    elseif ($Context -eq 'Open') {
        $kind = 'OpenFailed'
        $title = 'The file or folder could not be opened'
        $advice = 'Open the output folder yourself in File Explorer. Its path is shown on the results screen.'
    }

    return [pscustomobject][ordered]@{
        Kind   = $kind
        Title  = $title
        Advice = $advice
        Detail = $detail
    }
}

function Get-UiElapsedText {
    # Time so far, in words.
    param([timespan]$Elapsed)

    $minutes = [int][System.Math]::Floor($Elapsed.TotalMinutes)
    $seconds = $Elapsed.Seconds
    if ($minutes -le 0) {
        return "Time so far: $seconds s"
    }
    return "Time so far: $minutes min $seconds s"
}
