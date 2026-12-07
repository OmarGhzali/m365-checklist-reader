# The one thing the app can keep between runs: which tenant was read last. It is
# kept only when the person ticks "Remember this tenant on this computer". Three
# values are kept: the tenant ID, its default domain and the name of the account
# that made the read. No password, token or sign-in is kept, and the person still
# signs in each time. The module commands never call anything in this file.
#
# The file is read back from disk, so it is treated as input that cannot be
# trusted. Every value is checked. A file that fails any check is ignored as a
# whole. The values are only ever shown as text, or given to the sign-in as the
# tenant, which the Tenant box allows already.

$script:UiMemoryFileName = 'remembered-tenant.json'
$script:UiMemoryMaxBytes = 2048

function Get-UiMemoryFolder {
    # The app's own folder under the local application data of this Windows user.
    param()
    return (Join-Path -Path ([System.Environment]::GetFolderPath('LocalApplicationData')) -ChildPath 'M365 Checklist Reader')
}

function Test-UiMemoryValue {
    # Whether one remembered value has the shape it must have.
    param(
        [Parameter(Mandatory = $true)][ValidateSet('TenantId', 'Domain', 'Account')][string]$Kind,
        [AllowEmptyString()][AllowNull()][string]$Value
    )

    $text = [string]$Value
    if ($text -cmatch '[^\x21-\x7E]') {
        # Plain printable ASCII only: no space, no control character, nothing else.
        return $false
    }
    switch ($Kind) {
        'TenantId' {
            return ($text -match '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$')
        }
        'Domain' {
            # The rule of the Tenant box, with at least one dot.
            return ($text.Length -le 253 -and $text -match '^[A-Za-z0-9]([A-Za-z0-9.-]{0,251}[A-Za-z0-9])?$' -and $text.Contains('.'))
        }
        'Account' {
            return ($text.Length -le 320 -and $text -match '^[A-Za-z0-9._%+#''-]{1,64}@[A-Za-z0-9]([A-Za-z0-9.-]{0,251}[A-Za-z0-9])?$')
        }
    }
    return $false
}

function ConvertTo-UiMemory {
    # Turns the text of the file into the remembered tenant. Returns nothing when
    # the text is not exactly what this app writes, or when nothing is remembered.
    param([AllowEmptyString()][AllowNull()][string]$Text)

    if ([string]::IsNullOrWhiteSpace($Text) -or $Text.Length -gt $script:UiMemoryMaxBytes) {
        return $null
    }
    $document = $null
    try {
        $document = ConvertFrom-Json -InputObject $Text
    }
    catch {
        return $null
    }
    if ($null -eq $document -or $document -is [string] -or $document -is [ValueType] -or @($document).Count -ne 1) {
        return $null
    }
    # Each value must be plain text or a plain yes or no, never an object or a list.
    foreach ($name in @('tenantId', 'defaultDomain', 'account')) {
        if ($null -eq $document.PSObject.Properties[$name] -or $document.$name -isnot [string]) {
            return $null
        }
    }
    if ($document.remember -isnot [bool] -or $document.remember -ne $true) {
        return $null
    }
    $tenantId = [string]$document.tenantId
    $domain = [string]$document.defaultDomain
    $account = [string]$document.account
    if (-not (Test-UiMemoryValue -Kind TenantId -Value $tenantId)) {
        return $null
    }
    if ($domain -ne '' -and -not (Test-UiMemoryValue -Kind Domain -Value $domain)) {
        return $null
    }
    if ($account -ne '' -and -not (Test-UiMemoryValue -Kind Account -Value $account)) {
        return $null
    }
    return [pscustomobject][ordered]@{
        TenantId      = $tenantId.ToLowerInvariant()
        DefaultDomain = $domain
        Account       = $account
    }
}

function Get-UiMemory {
    # Reads the remembered tenant. Returns nothing when there is none, when the file
    # is too large or cannot be read, or when any value fails its check. It never fails.
    param([Parameter(Mandatory = $true)][string]$Folder)

    try {
        $path = Join-Path -Path $Folder -ChildPath $script:UiMemoryFileName
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
            return $null
        }
        $entry = @(Get-ChildItem -LiteralPath $Path -Force)
        if ($entry.Count -ne 1 -or $entry[0].Length -gt $script:UiMemoryMaxBytes) {
            return $null
        }
        return (ConvertTo-UiMemory -Text ([string](Get-Content -LiteralPath $path -Raw -Encoding UTF8)))
    }
    catch {
        return $null
    }
}

function Save-UiMemory {
    # Writes the remembered tenant, or with -Forget writes the same file with empty
    # values. Nothing is ever deleted. This is the only place where the app writes
    # outside the output folder: one small file, in the app's own folder.
    # Returns whether it was written. It never fails: a folder that cannot be
    # written must not stop the app.
    param(
        [Parameter(Mandatory = $true)][string]$Folder,
        [AllowEmptyString()][string]$TenantId = '',
        [AllowEmptyString()][string]$DefaultDomain = '',
        [AllowEmptyString()][string]$Account = '',
        [switch]$Forget
    )

    $memoryFolder = $Folder
    $memoryFile = Join-Path -Path $memoryFolder -ChildPath $script:UiMemoryFileName
    $values = [ordered]@{ schemaVersion = 1; remember = $false; tenantId = ''; defaultDomain = ''; account = '' }
    if ($Forget) {
        if (-not (Test-Path -LiteralPath $memoryFile -PathType Leaf)) {
            # Nothing was ever kept, so there is nothing to empty.
            return [pscustomobject]@{ Saved = $true; Reason = '' }
        }
    }
    else {
        $tenant = ([string]$TenantId).Trim()
        if (-not (Test-UiMemoryValue -Kind TenantId -Value $tenant)) {
            return [pscustomobject]@{ Saved = $false; Reason = 'NoTenant' }
        }
        $values.remember = $true
        $values.tenantId = $tenant.ToLowerInvariant()
        # A domain or an account that is not in the usual shape is left out.
        $domain = ([string]$DefaultDomain).Trim()
        if (Test-UiMemoryValue -Kind Domain -Value $domain) { $values.defaultDomain = $domain }
        $name = ([string]$Account).Trim()
        if (Test-UiMemoryValue -Kind Account -Value $name) { $values.account = $name }
    }
    $json = ConvertTo-Json -InputObject ([pscustomobject]$values)
    try {
        if (-not (Test-Path -LiteralPath $memoryFolder -PathType Container)) {
            New-Item -ItemType Directory -Path $memoryFolder -ErrorAction Stop | Out-Null
        }
        # UTF-8 with no byte order mark, as the output files are. A file that an
        # earlier version wrote with one is still read.
        $content = $json + [System.Environment]::NewLine
        $encoding = [System.Text.UTF8Encoding]::new($false)
        [System.IO.File]::WriteAllText($memoryFile, $content, $encoding)
    }
    catch {
        return [pscustomobject]@{ Saved = $false; Reason = 'NotWritable' }
    }
    return [pscustomobject]@{ Saved = $true; Reason = '' }
}

function Get-UiMemoryLine {
    # The quiet line on the start screen that says which tenant is remembered.
    param($Memory)

    if ($null -eq $Memory) {
        return ''
    }
    # Each line is a whole entry of the table. The three values run left to right.
    $tenant = ConvertTo-LtrValue -Text ([string]$Memory.TenantId)
    $domain = ConvertTo-LtrValue -Text ([string]$Memory.DefaultDomain)
    $account = ConvertTo-LtrValue -Text ([string]$Memory.Account)
    $hasDomain = -not [string]::IsNullOrWhiteSpace([string]$Memory.DefaultDomain)
    $hasAccount = -not [string]::IsNullOrWhiteSpace([string]$Memory.Account)
    if ($hasDomain -and $hasAccount) { return (Get-UiText -Id 'ui.memory.line.domain.as' -Value $domain, $tenant, $account) }
    if ($hasDomain) { return (Get-UiText -Id 'ui.memory.line.domain' -Value $domain, $tenant) }
    if ($hasAccount) { return (Get-UiText -Id 'ui.memory.line.id.as' -Value $tenant, $account) }
    return (Get-UiText -Id 'ui.memory.line.id' -Value $tenant)
}

function Get-UiMemoryNote {
    # What to say, quietly, when the app could not write its file.
    param([string]$Reason, [switch]$Forget, [string]$Folder)

    if ($Reason -ne 'NotWritable') {
        return ''
    }
    if ($Forget) {
        return (Get-UiText -Id 'ui.memory.notCleared' -Value (ConvertTo-LtrValue -Text $Folder), (ConvertTo-LtrValue -Text $script:UiMemoryFileName))
    }
    return (Get-UiText -Id 'ui.memory.notKept' -Value (ConvertTo-LtrValue -Text $Folder))
}
