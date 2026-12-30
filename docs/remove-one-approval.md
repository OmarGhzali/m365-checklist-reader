# Remove the approval of one person

For the administrator. One person approved the four read permissions **for themselves**, on Microsoft's own application "Microsoft Graph Command Line Tools". These steps take away that approval and no other.

**Not tried by us.** We ran the commands with made-up answers only, never on a tenant. They follow Microsoft's pages as they stood on 24 December 2026, linked at the end. Try them on a test tenant first if you have one.

**The tool never does this.** It only reads. It does not hold these commands and does not run them. You run them yourself.

## Before you start

- **Is it the right kind of approval?** Open the Microsoft Entra admin center, then **Entra ID**, **Enterprise apps**, "Microsoft Graph Command Line Tools", **Permissions**. An approval under **User consent** is for one person: go on. An approval under **Admin consent** is for everyone: use [the steps in the portal](for-the-administrator.md#how-to-remove-it).
- **If the four are under Admin consent too,** the person can still use them after these steps.
- **Write down what the person holds** under **User consent**. Do the same for your own account. You need both lists below.
- **Your role.** Microsoft names Cloud Application Administrator as enough.
- **What you must approve.** One permission, `DelegatedPermissionGrant.ReadWrite.All`. It is the least that Microsoft names for this. It is a strong one: it can change what any application may do in the name of a person. Step 6 removes it again.

## 1. Copy two IDs

- **The application:** on its **Overview** page under **Enterprise apps**, copy the **Object ID**. Not the Application ID.
- **The person:** under **Entra ID**, **Users**, open the person and copy the **Object ID**.

Open Windows PowerShell. Put the two IDs in, then run this. It changes nothing.

```powershell
$application = 'OBJECT ID OF THE APPLICATION'
$person = 'OBJECT ID OF THE PERSON'
$remove = @('Directory.Read.All', 'Policy.Read.All', 'RoleManagement.Read.Directory', 'AuditLog.Read.All')
```

Did the person hold one of the four before, for another script? Then take it out of the last line.

## 2. Sign in

This needs the `Microsoft.Graph.Authentication` module. The command to install it is in [Command line](command-line.md).

```powershell
Connect-MgGraph -Scopes 'DelegatedPermissionGrant.ReadWrite.All' -ContextScope Process
```

When Microsoft asks for the approval, leave **Consent on behalf of your organization** empty. The approval is then for your account only. The sign-in ends with this window.

## 3. Look first

This only reads. It shows what would be removed and what would stay.

```powershell
$answer = $null
$approvals = @()
$filter = "clientId eq '$application' and principalId eq '$person' and consentType eq 'Principal'"
$answer = Invoke-MgGraphRequest -Method GET -Uri ('https://graph.microsoft.com/v1.0/oauth2PermissionGrants?$filter=' + [uri]::EscapeDataString($filter)) -OutputType PSObject
$approvals = @($answer.value | Where-Object { $_.consentType -eq 'Principal' -and $_.clientId -eq $application -and $_.principalId -eq $person } | ForEach-Object {
    $held = @(([string]$_.scope).Trim() -split '\s+')
    [pscustomobject]@{
        Id     = $_.id
        Remove = @($held | Where-Object { $remove -contains $_ }) -join ' '
        Stay   = @($held | Where-Object { $remove -notcontains $_ }) -join ' '
    }
})
$approvals | Format-List
if ($answer.'@odata.nextLink') { $approvals = @(); 'Microsoft sent only a part of the list. Stop here.' }
```

- **Nothing is shown, and no red error:** this person has no approval of their own for this application, or an ID is wrong. Stop.
- **Compare it with your list.** Everything that another script needs must be after `Stay`. If something is wrong, change the line that starts with `$remove` and run this step again.
- **Look for a name too many after `Stay`.** The change writes the whole list after `Stay`. Microsoft can send an old answer, and then a permission that was taken away a moment ago would be given back. The commands cannot see that, but you can: every name after `Stay` must be under **User consent** in the portal at this moment. Reload that page first. If a name is not there, do not run step 4. Wait a few minutes and run this step again. `openid`, `profile` and `offline_access` do not count here.
- **If the person is you,** `DelegatedPermissionGrant.ReadWrite.All` is after `Stay` too. That is expected. Step 6 removes it.
- `openid`, `profile`, `offline_access` and `User.Read` belong to the sign-in itself. They stay.

## 4. Remove

Run it straight after step 3. When other permissions are in the same approval, it takes out only those after `Remove`. When nothing else is in it, it deletes that one approval.

```powershell
$chosen = @($approvals | Where-Object { $_.Remove })
$approvals = @()
if ($chosen.Count -ne 1) {
    'Nothing was changed. Run step 3 again: exactly one approval must have something after Remove.'
} elseif ($chosen[0].Stay) {
    Invoke-MgGraphRequest -Method PATCH -Uri "https://graph.microsoft.com/v1.0/oauth2PermissionGrants/$($chosen[0].Id)" -Body (ConvertTo-Json @{ scope = $chosen[0].Stay }) -ContentType 'application/json'
} else {
    Invoke-MgGraphRequest -Method DELETE -Uri "https://graph.microsoft.com/v1.0/oauth2PermissionGrants/$($chosen[0].Id)"
}
```

## 5. See the result

Run step 3 again. Nothing must be after `Remove`, and `Stay` must be the same as before. Microsoft says that a change can take a while to show. If the old answer comes back, wait a few minutes and look again.

This does not stop the person from approving again.

A sign-in that is open already keeps its access until it runs out, often after an hour or more. Reports that were saved stay where they are.

## 6. Remove your own extra approval

Skip this if your list says that your account held `DelegatedPermissionGrant.ReadWrite.All` before. Otherwise stay in the same window, because this sign-in still has the permission:

1. Put your own **Object ID** in and run these three lines. If you removed your own approval above, it is the same ID, and the four stay on the list of what to remove.

   ```powershell
   $own = 'YOUR OWN OBJECT ID'
   if ($own -eq $person) { $remove = @($remove) + 'DelegatedPermissionGrant.ReadWrite.All' } else { $remove = @('DelegatedPermissionGrant.ReadWrite.All') }
   $person = $own
   ```

2. Run steps 3, 4 and 5 again, in that order. Compare `Stay` with the list for your own account this time.
3. Sign out:

   ```powershell
   Disconnect-MgGraph
   ```

4. In the portal, look at **User consent** once more. Do not sign in as in step 2 to check: that would ask for the approval again.

If you ticked the box for the whole organisation in step 2, the extra approval is under **Admin consent**. Remove it there, in the portal.

## If something goes wrong

- **A red error in step 3:** the list is empty because the question failed. It does not mean that there is no approval. Solve the error and run step 3 again.
- **A red error in step 4:** it sends one request, so nothing is half done. Run step 3 to see whether the change was made.
- **The window closed, or step 6 failed:** the extra permission may still be approved for you. Look under **User consent**. If it is there, run steps 1 and 2 again in a new window, with the same two IDs and the same change to the last line if you made one. Then run step 6.

## Microsoft's pages

- [Revoke permissions for one user: name only those to keep, or delete the approval](https://learn.microsoft.com/en-us/graph/permissions-grant-via-msgraph)
- [Update an approval](https://learn.microsoft.com/en-us/graph/api/oauth2permissiongrant-update?view=graph-rest-1.0), and [delete one](https://learn.microsoft.com/en-us/graph/api/oauth2permissiongrant-delete?view=graph-rest-1.0): the least permission, and what happens to a sign-in that is open
- [List approvals](https://learn.microsoft.com/en-us/graph/api/oauth2permissiongrant-list?view=graph-rest-1.0): why a change can show late
- [Review permissions granted to applications](https://learn.microsoft.com/en-us/entra/identity/enterprise-apps/manage-application-permissions): the role. **Do not run the script on that page for this.** It removes every permission of the application, for everyone.
- [Invoke-MgGraphRequest](https://learn.microsoft.com/en-us/powershell/module/microsoft.graph.authentication/invoke-mggraphrequest?view=graph-powershell-1.0)

[Back to the page for the administrator](for-the-administrator.md)
