function Invoke-GraphGetRequest {
    # The only place in the module that calls Microsoft Graph.
    # It sends GET requests only. A test fails if this changes.
    param(
        [Parameter(Mandatory = $true)]
        [string]$Uri
    )

    if ($Uri -notmatch '^(/v1\.0/|/beta/|https://)') {
        throw "Refusing to request '$Uri'. Only Microsoft Graph paths and next-page links are allowed."
    }
    return Invoke-MgGraphRequest -Method GET -Uri $Uri -OutputType PSObject -ErrorAction Stop
}
