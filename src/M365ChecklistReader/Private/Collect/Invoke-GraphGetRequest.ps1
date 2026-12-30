function Invoke-GraphGetRequest {
    # The only place in the module that calls Microsoft Graph.
    # It sends GET requests only. A test fails if this changes.
    param(
        [Parameter(Mandatory = $true)]
        [string]$Uri
    )

    # A next-page link is a full address that Microsoft Graph sends back. It is
    # followed only on the Microsoft Graph host of this session, so that the sign-in
    # token is never sent anywhere else. Without a session the worldwide host is used.
    $graphHost = [string]$script:GraphHost
    if ([string]::IsNullOrWhiteSpace($graphHost)) { $graphHost = 'graph.microsoft.com' }
    $allowed = '^(/v1\.0/|/beta/|https://' + [regex]::Escape($graphHost) + '/(v1\.0|beta)/)'
    $ok = ($Uri -cmatch $allowed)
    # A '..' part in the path could lead out of the version that was asked for.
    $path = @($Uri -split '[?#]', 2)[0]
    if ($path -match '(?i)(^|/)(\.|%2e){2}(/|$)' -or $path.Contains('\')) { $ok = $false }
    if (-not $ok) {
        # The address may be one that a service sent, so it is not in the message,
        # which a report can show.
        Write-Verbose "Refused address: $Uri"
        throw 'Refusing to request an address. Only Microsoft Graph paths, and next-page links on the Microsoft Graph host of this session, are allowed.'
    }
    return Invoke-MgGraphRequest -Method GET -Uri $Uri -OutputType PSObject -ErrorAction Stop
}
