# DNS reads for SPF, DKIM and DMARC. Public DNS lookups only.

function Test-DnsServerName {
    # True when the text is an IP address or a host name. Anything else is refused
    # before it can reach Resolve-DnsName.
    param([AllowEmptyString()][string]$Name)

    $text = ([string]$Name).Trim()
    if ($text -eq '' -or $text.Length -gt 253) {
        return $false
    }
    if ($text -match '^[0-9.]+$') {
        # Only digits and dots: it must be a full IPv4 address.
        if ($text -notmatch '^[0-9]{1,3}(\.[0-9]{1,3}){3}$') { return $false }
        foreach ($part in $text.Split('.')) {
            if ([int]$part -gt 255) { return $false }
        }
        return $true
    }
    if ($text -match ':') {
        # IPv6: hexadecimal groups and colons, with at least two colons.
        return ($text -match '^[0-9A-Fa-f:]{2,39}$' -and $text -match ':.*:')
    }
    return ($text -match '^[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?(\.[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?)*$')
}
function Get-DnsTxtAnswer {
    # Looks up TXT records for a name. A name that does not exist is not an error.
    # Returns the TXT strings, the CNAME target if there is one, and an error text for a failed lookup.
    param(
        [Parameter(Mandatory = $true)][string]$Name,
        [string]$DnsServer
    )

    $records = @()
    $cname = ''
    $errorText = $null
    try {
        $parameters = @{ Name = $Name; Type = 'TXT'; DnsOnly = $true; ErrorAction = 'Stop' }
        if (-not [string]::IsNullOrWhiteSpace($DnsServer)) { $parameters.Server = $DnsServer }
        $answers = @(Resolve-DnsName @parameters)
        $records = @($answers | Where-Object { [string]$_.Type -eq 'TXT' -and [string]$_.Section -ne 'Authority' } | ForEach-Object { (@(Get-ItemList $_.Strings) -join '') })
        $pointer = @($answers | Where-Object { [string]$_.Type -eq 'CNAME' }) | Select-Object -First 1
        if ($null -ne $pointer) { $cname = [string]$pointer.NameHost }
    }
    catch {
        $message = [string]$_.Exception.Message
        $notFound = $false
        if ($_.Exception -is [System.ComponentModel.Win32Exception]) {
            # 9003: the name does not exist. 9501: the name exists but has no record of this type.
            if (@(9003, 9501) -contains $_.Exception.NativeErrorCode) { $notFound = $true }
        }
        if ($message -match '(?i)DNS name does not exist|DNS_ERROR_RCODE_NAME_ERROR|no records? found|DNS_INFO_NO_RECORDS') { $notFound = $true }
        if (-not $notFound) {
            $errorText = ConvertTo-SafeMessage -Text $message -MaxLength 200
        }
    }

    return [pscustomobject][ordered]@{
        records = $records
        cname   = $cname
        error   = $errorText
    }
}

function Get-DnsSectionSet {
    # Looks up SPF, DKIM and DMARC records for each verified custom domain.
    param(
        $DomainSection,
        [string]$DnsServer
    )

    $sections = [ordered]@{}
    $sections.dns = Invoke-CollectorStep -AsList -ScriptBlock {
        if ($null -eq $DomainSection -or $DomainSection.status -ne 'Ok') {
            throw 'The verified domains could not be read, so there was nothing to look up.'
        }
        if ($null -eq (Get-Command -Name 'Resolve-DnsName' -ErrorAction SilentlyContinue)) {
            throw 'Resolve-DnsName is not available on this computer. DNS checks need Windows.'
        }
        $names = @(Get-ItemList $DomainSection.data | ForEach-Object { ([string]$_.id).ToLowerInvariant() } | Where-Object { $_ -and $_ -notlike '*.onmicrosoft.com' } | Sort-Object -Unique)
        foreach ($name in $names) {
            Write-Verbose "Looking up DNS records for $name."
            $spf = Get-DnsTxtAnswer -Name $name -DnsServer $DnsServer
            $dmarc = Get-DnsTxtAnswer -Name "_dmarc.$name" -DnsServer $DnsServer
            # A domain with no DMARC record of its own is covered by the one of the main
            # domain, so the names above it are looked up too. A receiver looks at no
            # more than seven of them.
            # https://www.rfc-editor.org/rfc/rfc9989.txt, section 4.10
            $above = @(
                if ([string]::IsNullOrWhiteSpace([string]$dmarc.error) -and @(Get-ValidDmarcRecord -Record $dmarc.records).Count -eq 0) {
                    $labels = @($name.Split('.'))
                    $first = $labels.Count - 7
                    if ($first -lt 1) { $first = 1 }
                    for ($index = $first; $index -lt $labels.Count; $index++) {
                        $parentName = $labels[$index..($labels.Count - 1)] -join '.'
                        $answer = Get-DnsTxtAnswer -Name "_dmarc.$parentName" -DnsServer $DnsServer
                        [pscustomobject][ordered]@{ name = $parentName; records = $answer.records; error = $answer.error }
                    }
                }
            )
            $dkim = @(
                foreach ($selector in @('selector1', 'selector2')) {
                    $answer = Get-DnsTxtAnswer -Name "$selector._domainkey.$name" -DnsServer $DnsServer
                    [pscustomobject][ordered]@{ selector = $selector; cname = $answer.cname; records = $answer.records; error = $answer.error }
                }
            )
            [pscustomobject][ordered]@{
                domain = $name
                spf    = [pscustomobject][ordered]@{ records = $spf.records; error = $spf.error }
                dmarc  = [pscustomobject][ordered]@{ records = $dmarc.records; error = $dmarc.error; parents = $above }
                dkim   = $dkim
            }
        }
    }
    return $sections
}
