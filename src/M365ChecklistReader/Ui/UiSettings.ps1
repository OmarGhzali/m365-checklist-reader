# The language the person chose for the window. It is kept in a small file of its
# own, beside the remembered tenant and apart from it: settings.json in the app's
# own folder. The file holds a schema version and the code of the language, and
# nothing else. It is written only when the person chooses a language.
#
# The file is read back from disk, so it is treated as input that cannot be
# trusted. A file that fails any check is ignored as a whole, and the window
# then starts in the language of Windows, or in English.

$script:UiSettingsFileName = 'settings.json'
$script:UiSettingsMaxBytes = 256

function Get-UiLanguageChoice {
    # The languages the window offers, each with its own name for itself. A
    # language is offered only when its file of strings is there, so that nobody
    # chooses a language and is shown English.
    param()

    foreach ($entry in @(Get-LanguageList)) {
        $code = [string]$entry.Code
        if ($code -ne 'en' -and (Get-StringTable -Language $code).Count -eq 0) { continue }
        [pscustomobject][ordered]@{
            Code      = $code
            Name      = (Get-UiText -Id 'language.name' -Language $code)
            Direction = [string]$entry.Direction
        }
    }
}

function ConvertTo-UiSetting {
    # Turns the text of the file into the settings. Returns nothing when the text
    # is not exactly what this app writes.
    param([AllowEmptyString()][AllowNull()][string]$Text)

    if ([string]::IsNullOrWhiteSpace($Text) -or $Text.Length -gt $script:UiSettingsMaxBytes) {
        return $null
    }
    # One object, and not a list that holds one.
    if (-not $Text.TrimStart().StartsWith('{')) {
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
    # Two values and no other: a version that is the number 1, and a code that is
    # plain text and names a language the tool knows.
    $names = @($document.PSObject.Properties | ForEach-Object { [string]$_.Name })
    if ($names.Count -ne 2 -or $names -cnotcontains 'schemaVersion' -or $names -cnotcontains 'language') {
        return $null
    }
    $version = $document.schemaVersion
    if ($version -isnot [ValueType] -or $version -is [bool] -or [string]$version -cne '1') {
        return $null
    }
    if ($document.language -isnot [string] -or [string]$document.language -cnotmatch '^[a-z]{2}$') {
        return $null
    }
    $code = [string]$document.language
    if (@(Get-LanguageList | ForEach-Object { [string]$_.Code }) -cnotcontains $code) {
        return $null
    }
    return [pscustomobject][ordered]@{ Language = $code }
}

function Get-UiSetting {
    # Reads the settings. Returns nothing when there is no file, when the file is
    # too large or cannot be read, or when a value fails its check. It never fails.
    param([Parameter(Mandatory = $true)][string]$Folder)

    try {
        $path = Join-Path -Path $Folder -ChildPath $script:UiSettingsFileName
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
            return $null
        }
        $entry = @(Get-ChildItem -LiteralPath $Path -Force)
        if ($entry.Count -ne 1 -or $entry[0].Length -gt $script:UiSettingsMaxBytes) {
            return $null
        }
        return (ConvertTo-UiSetting -Text ([string](Get-Content -LiteralPath $path -Raw -Encoding UTF8)))
    }
    catch {
        return $null
    }
}

function Save-UiSetting {
    # Writes the language the person chose. One small file, in the app's own
    # folder. Returns whether it was written. It never fails: a folder that
    # cannot be written must not stop the app, and the choice then lasts until
    # the window is closed.
    param(
        [Parameter(Mandatory = $true)][string]$Folder,
        [Parameter(Mandatory = $true)][AllowEmptyString()][string]$Language
    )

    if (@(Get-LanguageList | ForEach-Object { [string]$_.Code }) -cnotcontains $Language) {
        return $false
    }
    $settingsFolder = $Folder
    $settingsFile = Join-Path -Path $settingsFolder -ChildPath $script:UiSettingsFileName
    $json = ConvertTo-Json -InputObject ([pscustomobject][ordered]@{ schemaVersion = 1; language = $Language })
    try {
        if (-not (Test-Path -LiteralPath $settingsFolder -PathType Container)) {
            New-Item -ItemType Directory -Path $settingsFolder -ErrorAction Stop | Out-Null
        }
        # UTF-8 with no byte order mark, as the remembered tenant is.
        $content = $json + [System.Environment]::NewLine
        $encoding = [System.Text.UTF8Encoding]::new($false)
        [System.IO.File]::WriteAllText($settingsFile, $content, $encoding)
    }
    catch {
        return $false
    }
    return $true
}

function Get-UiStartLanguage {
    # The language the window starts in: the one the person chose before, if it
    # is still offered. Otherwise the display language of Windows, when that is
    # one of the other languages on offer. Otherwise English.
    param(
        $Setting,
        [string[]]$Offered = @('en'),
        [string]$WindowsLanguage = [string]$PSUICulture
    )

    if ($null -ne $Setting -and $Offered -ccontains [string]$Setting.Language) {
        return [string]$Setting.Language
    }
    # 'fr-FR' and 'fr-CA' are both French: the first part names the language.
    $windows = ([string]$WindowsLanguage).Split('-')[0].ToLowerInvariant()
    if ($windows -ne 'en' -and $Offered -ccontains $windows) {
        return $windows
    }
    return 'en'
}
