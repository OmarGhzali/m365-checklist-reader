function Invoke-SessionSignOut {
    # Ends the Microsoft Graph and Exchange Online sessions that this tool opened
    # itself. A session that was there before the tool connected is left alone.
    # Ending a session signs this PowerShell out. It changes nothing in the tenant.
    # This is the only file that may call the two Disconnect- commands.
    # Returns the names of the services that were signed out.
    # With -ExchangeOnly the Microsoft Graph session is left as it is.
    param([switch]$ExchangeOnly)

    $ended = New-Object 'System.Collections.Generic.List[string]'
    if ($script:SessionOpened.Graph -and -not $ExchangeOnly) {
        $script:SessionOpened.Graph = $false
        try {
            Disconnect-MgGraph | Out-Null
            $ended.Add('Microsoft Graph')
        }
        catch {
            Write-Warning "Microsoft Graph could not be signed out. $(ConvertTo-SafeMessage -Text $_.Exception.Message -MaxLength 240)"
        }
    }
    if ($script:SessionOpened.Exchange) {
        $script:SessionOpened.Exchange = $false
        try {
            Disconnect-ExchangeOnline -Confirm:$false | Out-Null
            $ended.Add('Exchange Online')
        }
        catch {
            Write-Warning "Exchange Online could not be signed out. $(ConvertTo-SafeMessage -Text $_.Exception.Message -MaxLength 240)"
        }
    }
    return $ended.ToArray()
}
