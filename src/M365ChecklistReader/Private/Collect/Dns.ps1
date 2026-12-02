# DNS reads for SPF, DKIM and DMARC. Public DNS lookups only.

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
            $errorText = ConvertTo-SafeText -Text $message -MaxLength 200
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
            $dkim = @(
                foreach ($selector in @('selector1', 'selector2')) {
                    $answer = Get-DnsTxtAnswer -Name "$selector._domainkey.$name" -DnsServer $DnsServer
                    [pscustomobject][ordered]@{ selector = $selector; cname = $answer.cname; records = $answer.records; error = $answer.error }
                }
            )
            [pscustomobject][ordered]@{
                domain = $name
                spf    = [pscustomobject][ordered]@{ records = $spf.records; error = $spf.error }
                dmarc  = [pscustomobject][ordered]@{ records = $dmarc.records; error = $dmarc.error }
                dkim   = $dkim
            }
        }
    }
    return $sections
}
