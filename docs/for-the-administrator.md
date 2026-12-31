# For the administrator who approves

Someone asked you to approve four read permissions, so that they can run Microsoft 365 Checklist Reader on your tenant. This page says what you approve, for whom, how to limit it to named people and how to remove it.

Most of this page is **not tried by us**. We ran the tool on one tenant, with version 0.2.0. Version 0.2.3 has not read a live tenant yet. We advise a first read on a test tenant only. If this is a real one and nobody here has used the tool before, do not approve for now. We have not tried the steps to approve, limit or remove on a tenant where nothing was approved before. They come from Microsoft's documentation as it stood in December 2026, and each part links to its page. Nobody from outside the project has reviewed the tool.

## In short

- You approve an application of Microsoft's own, not an application of ours: "Microsoft Graph Command Line Tools".
- The four permissions only read. The tool cannot change your tenant with them.
- The approval is for the whole organisation unless you limit it. Other PowerShell scripts that use the same application can then use these permissions too, within what the person who signs in may read.
- **Look at what the application already has before you approve.** A new approval may remove an earlier one. See [Before you approve](#before-you-approve).

## What you approve

| Permission | What it lets the application read |
| --- | --- |
| `Directory.Read.All` | Users, groups, applications and their permissions. |
| `Policy.Read.All` | Security defaults, Conditional Access and other policies. |
| `RoleManagement.Read.Directory` | Who holds which admin role. |
| `AuditLog.Read.All` | Sign-in logs and the report on sign-in methods. |

They are delegated permissions. The application can read only what the person who signs in may read, so that person also needs a role such as Global Reader. The tool has no server. What it reads is written to the PC that runs it. [Privacy and output](output-and-privacy.md) says what the files hold.

Exchange Online is separate. The tool signs in to it with Microsoft's own module, and this approval does not cover it. Global Reader is not enough there for inbox rules. See [Limitations](limitations.md).

## Before you approve

Microsoft [says](https://learn.microsoft.com/en-us/entra/identity/enterprise-apps/grant-admin-consent):

> "Granting tenant-wide admin consent may revoke permissions that have already been granted tenant-wide for that application."

Scripts in your organisation may use the same application. So first:

1. Open the Microsoft Entra admin center, then **Entra ID**, **Enterprise apps**, "Microsoft Graph Command Line Tools", **Permissions**. If the application is not in the list, nothing was approved for it before.
2. Write down every permission under **Admin consent**.
3. After you approve, look at the list again. If something that a script needs has gone, do not use the **Grant admin consent** button to bring it back. Microsoft [describes how to restore one permission with PowerShell](https://learn.microsoft.com/en-us/entra/identity/enterprise-apps/restore-permissions).

## How to approve

Microsoft names the Privileged Role Administrator role for any permission. Cloud Application Administrator and Application Administrator are enough for permissions of this kind.

[Step 3 of the README](../README.md#step-3-before-the-first-read) gives two ways: at sign-in, or by request. Prefer the first. The Maester project, whose tool uses the same application, [reports](https://maester.dev/docs/connect-maester) that approving a request in the admin center can fail with the error `AADSTS70011`.

The admin center also has a button, **Grant admin consent**, on the page named above. **Do not use it for this.** Microsoft [says](https://learn.microsoft.com/en-us/entra/identity/enterprise-apps/restore-permissions) that it removes any permission outside the default set of the application. That can include permissions that your other scripts use.

## How to limit it to named people

By default, an approval for the whole organisation lets every user use the application. To limit it:

1. Find out who else uses "Microsoft Graph Command Line Tools", such as an administrator with scripts. **From step 3 on, anyone you did not assign can no longer sign in to it, except a Global Administrator. People can no longer approve permissions for themselves either: an administrator must do it.**
2. On the page of the application, open **Users and groups** and assign the people who need it, yourself included if you use it. Assigning a group needs Microsoft Entra ID P1 or P2, and people in a group inside that group do not count.
3. Open **Properties**, set **Assignment required** to **Yes** and save.

If a script or a person that you know can no longer sign in, leave the setting on **Yes**, assign that one, and try again. If you do not know who or what it is, find out first, and do not assign it until you do.

Microsoft's pages: [Manage users and groups assignment](https://learn.microsoft.com/en-us/entra/identity/enterprise-apps/assign-user-or-group-access-portal), [Properties of an application](https://learn.microsoft.com/en-us/entra/identity/enterprise-apps/application-properties) and [Requiring user assignment](https://learn.microsoft.com/en-us/entra/identity/enterprise-apps/what-is-access-management). The last one says that the setting is not shown for some applications. We do not know whether it is shown for this one.

## How to remove it

1. Open the same page: **Entra ID**, **Enterprise apps**, "Microsoft Graph Command Line Tools", **Permissions**.
2. Under **Admin consent**, find each of the four permissions, choose **...** and then **Revoke permission**. Leave a permission that your list from before the approval already held. If you have no such list, or somebody has started to use the application since, first ask everyone who runs PowerShell scripts for the business which permissions they need. Leave those. The admin center cannot give a revoked permission back.
3. A permission that one person approved for themselves is under **User consent**. Microsoft [says](https://learn.microsoft.com/en-us/entra/identity/enterprise-apps/manage-application-permissions) that the portal cannot remove those. **Do not run the PowerShell script on that page for this.** It removes every permission of the application, for everyone. [Remove the approval of one person](remove-one-approval.md) has the commands that remove that approval and no other. We have not tried them on a tenant.

Do not delete the application to remove the approval: other scripts may use it. The next read by the tool will need approval again. Removing the approval does not delete reports that were already saved.

To see the result, run the tool again before you remove the approval: the application and its permissions are in its own list for check 9.
