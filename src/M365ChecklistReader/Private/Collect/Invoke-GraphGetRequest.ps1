function Invoke-GraphGetRequest {
    # The only place in the module that calls Microsoft Graph.
    # It sends GET requests only. A test fails if this changes.
    param(
        [Parameter(Mandatory = $true)]
        [string]$Uri
    )

    # Next-page links are full addresses. Accept them only on a Microsoft Graph host,
    # so that the sign-in token is never sent anywhere else.
    $graphHosts = 'graph\.microsoft\.com|graph\.microsoft\.us|dod-graph\.microsoft\.us|microsoftgraph\.chinacloudapi\.cn'
    if ($Uri -notmatch "^(/v1\.0/|/beta/|https://($graphHosts)/(v1\.0|beta)/)") {
        throw "Refusing to request '$Uri'. Only Microsoft Graph paths and next-page links are allowed."
    }
    return Invoke-MgGraphRequest -Method GET -Uri $Uri -OutputType PSObject -ErrorAction Stop
}
