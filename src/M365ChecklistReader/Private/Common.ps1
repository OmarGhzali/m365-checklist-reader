function Get-ItemList {
    # Returns the non-null items of a value that may be null, a single item or a list.
    # Call it as @(Get-ItemList $value) to always get an array.
    param($InputObject)

    if ($null -eq $InputObject) {
        return
    }
    foreach ($item in @($InputObject)) {
        if ($null -ne $item) {
            $item
        }
    }
}

function Get-ChecklistData {
    if ($null -eq $script:ChecklistData) {
        $path = Join-Path -Path $script:ModuleRoot -ChildPath 'Data\Checklist.psd1'
        $script:ChecklistData = Import-PowerShellDataFile -Path $path
    }
    return $script:ChecklistData
}

function Get-SnapshotSection {
    # Returns a section of the snapshot. A missing section is returned as unavailable.
    param($Snapshot, [string]$Name)

    $section = $null
    if ($null -ne $Snapshot -and $null -ne $Snapshot.sections) {
        $section = $Snapshot.sections.$Name
    }
    if ($null -eq $section) {
        return [pscustomobject]@{
            status = 'Unavailable'
            reason = "The snapshot has no '$Name' section."
            data   = $null
        }
    }
    return $section
}

function Test-SectionOk {
    param($Section)
    return ($null -ne $Section -and $Section.status -eq 'Ok')
}

function ConvertTo-SafeText {
    # Removes anything that looks like a token or secret, and flattens line breaks.
    param(
        [AllowNull()][AllowEmptyString()][string]$Text,
        [int]$MaxLength = 0
    )

    if ([string]::IsNullOrEmpty($Text)) {
        return ''
    }
    $clean = $Text -replace 'eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}(\.[A-Za-z0-9_-]*)?', '[removed]'
    $clean = $clean -replace '(?i)bearer\s+[A-Za-z0-9._~+/=-]{8,}', '[removed]'
    $clean = $clean -replace '(?i)(client_secret|access_token|refresh_token|id_token|password|secret)\s*[=:]\s*\S+', '$1 [removed]'
    $clean = $clean -replace '[\r\n\t]+', ' '
    if ($MaxLength -gt 0 -and $clean.Length -gt $MaxLength) {
        $clean = $clean.Substring(0, $MaxLength) + '...'
    }
    return $clean
}

function ConvertTo-CheckResult {
    # Builds the one result object that every check returns.
    param(
        [Parameter(Mandatory = $true)]$Definition,
        [Parameter(Mandatory = $true)][string]$Status,
        [string[]]$Evidence = @(),
        [string]$Detail = '',
        [string]$Licence = ''
    )

    $validStatuses = @('Pass', 'Fail', 'Warning', 'Manual', 'NotAvailable', 'Error')
    if ($validStatuses -cnotcontains $Status) {
        throw "Unknown status '$Status' for check $($Definition.Id)."
    }

    $facts = @(
        foreach ($line in @($Evidence)) {
            if (-not [string]::IsNullOrWhiteSpace($line)) {
                ConvertTo-SafeText -Text $line -MaxLength 500
            }
        }
    )
    $groupTitle = (Get-ChecklistData).Groups[$Definition.Group]

    return [pscustomobject][ordered]@{
        Id           = [string]$Definition.Id
        Number       = [int]$Definition.Number
        Group        = [string]$Definition.Group
        GroupTitle   = [string]$groupTitle
        Title        = [string]$Definition.Title
        Status       = $Status
        Evidence     = $facts
        Detail       = (ConvertTo-SafeText -Text $Detail)
        CisReference = [string]$Definition.CisReference
        Licence      = (ConvertTo-SafeText -Text $Licence)
        Automation   = [string]$Definition.Automation
        DataSource   = [string]$Definition.DataSource
    }
}

function Get-NotAvailableResult {
    # Result for a check whose data could not be read.
    param(
        [Parameter(Mandatory = $true)]$Definition,
        $Section,
        [string]$What = 'The data for this check',
        [string]$Licence = ''
    )

    $reason = ''
    if ($null -ne $Section) {
        $reason = [string]$Section.reason
    }
    if ([string]::IsNullOrWhiteSpace($reason)) {
        $reason = 'No reason was recorded.'
    }
    $detail = "$What could not be read, so this check was not evaluated. Reason: $reason"
    return ConvertTo-CheckResult -Definition $Definition -Status 'NotAvailable' -Detail $detail -Licence $Licence
}

function ConvertTo-UtcDate {
    # Accepts a date or an ISO 8601 string. Returns a UTC date, or null.
    param($Value)

    if ($null -eq $Value) {
        return $null
    }
    if ($Value -is [datetime]) {
        return $Value.ToUniversalTime()
    }
    $text = [string]$Value
    if ([string]::IsNullOrWhiteSpace($text)) {
        return $null
    }
    $parsed = [datetime]::MinValue
    $styles = [System.Globalization.DateTimeStyles]::AssumeUniversal -bor [System.Globalization.DateTimeStyles]::AdjustToUniversal
    if ([datetime]::TryParse($text, [System.Globalization.CultureInfo]::InvariantCulture, $styles, [ref]$parsed)) {
        return $parsed
    }
    return $null
}

function Get-WorstStatus {
    # Combines per-item statuses into one. Fail first, then Warning, NotAvailable, Manual, Pass.
    param([string[]]$Status)

    foreach ($candidate in @('Error', 'Fail', 'Warning', 'NotAvailable', 'Manual', 'Pass')) {
        if (@($Status) -contains $candidate) {
            return $candidate
        }
    }
    return 'NotAvailable'
}

function Get-CappedList {
    # Returns at most $Max lines, with a closing line that says how many were left out.
    param([string[]]$Line, [int]$Max = 25)

    $all = @(Get-ItemList $Line)
    if ($all.Count -le $Max) {
        return $all
    }
    $kept = @($all | Select-Object -First $Max)
    $left = $all.Count - $Max
    return @($kept) + "... and $left more. See the snapshot file for the full list."
}

function Get-DomainFromAddress {
    param([string]$Address)

    if ([string]::IsNullOrWhiteSpace($Address)) {
        return ''
    }
    $index = $Address.LastIndexOf('@')
    if ($index -lt 0) {
        return ''
    }
    return $Address.Substring($index + 1).Trim().TrimEnd('>', ']', '"').ToLowerInvariant()
}

function ConvertTo-IsoText {
    # Writes a date as an ISO 8601 UTC string. Returns null when there is no date.
    param($Value)

    $date = ConvertTo-UtcDate $Value
    if ($null -eq $date) {
        return $null
    }
    return $date.ToString('yyyy-MM-ddTHH:mm:ssZ', [System.Globalization.CultureInfo]::InvariantCulture)
}