# m365-checklist-reader

A read-only PowerShell tool, with a Windows app for people who would rather not type commands. It reads a Microsoft 365 tenant and reports it against the 24-point Microsoft 365 checklist used by Nexa Core Security.

The tool only reads. It never creates, changes or removes anything in a tenant.

**A passing report does not mean that a tenant is secure.** The checklist is a procedure, not a result. The tool reads settings at one moment. It cannot see everything, and it does not show whether someone has already got in.

Status: version 0.2.0, not yet released. It has been run against one live tenant, and one of those reads was complete, with Exchange Online. The faults those reads showed have been fixed, and the fixes were tested against saved example data only. See [Limitations](#limitations).

There are two ways to use it. Both do the same work and write the same files.

- [Use the app](#use-the-app): a window with buttons. No commands to type.
- [Use the command line](#use-the-command-line): PowerShell commands, for people who are used to them.

## Use the app

The app is called Microsoft 365 Checklist Reader. It is made and owned by Nexa Core Security, and says so in its header, on its icon and under **About**. It runs on your own Windows PC. It makes no update check and reports no usage data. It makes two kinds of connection, both needed to read your tenant. Microsoft's own PowerShell modules connect to Microsoft Graph and Exchange Online. And Windows looks up DNS records for the tenant's own domains, through the DNS server that this computer uses or the one you name in the options. That server sees the names of those domains. You can skip the DNS lookups in the options.

The pictures below show the app and the report with the made-up example data in `tests/fixtures`. No real tenant is shown.

![The start screen of the app, with a button to read a tenant and a button to open a saved snapshot](docs/images/app-start.png)

![The results screen of the app, with a count for each status, the list of checks and the detail of one check](docs/images/app-results.png)

![The top of the HTML report, with the facts of the read, the summary and what to look at first](docs/images/report-top.png)

### What you need

- A Windows 10 or Windows 11 PC. Nothing needs to be installed to open a saved snapshot.
- To read a tenant: two PowerShell modules from Microsoft, and an account in the tenant that may read its settings. The Global Reader role is the one we suggest. See [Permissions](#permissions).

### Step 1. Download

1. On the GitHub page of this repository, choose **Code**, then **Download ZIP**.
2. Find the ZIP file in your Downloads folder. Do not open it yet.
3. Right-click the ZIP file and choose **Properties**.
4. If there is an **Unblock** box at the bottom of the General tab, tick it and choose **OK**. Windows marks files that come from the internet, and this removes the mark. If there is no such box, carry on.
5. Right-click the ZIP file again, choose **Extract All**, and extract it to a folder you can find again, such as Documents.

### Step 2. Start the app

1. Open the extracted folder.
2. Double-click **Start-M365ChecklistReader.cmd**. Windows may show the name without `.cmd` at the end. Its type is "Windows Command Script".
3. The app opens. A second window, named "Microsoft 365 Checklist Reader console", starts minimised on the taskbar. PowerShell runs in it, and the app needs it. Leave it alone. It closes when you close the app.

Windows may ask before it runs the file:

- **"Windows protected your PC"** (Microsoft Defender SmartScreen). Choose **More info**, then **Run anyway**. This appears because the file came from the internet and is not signed by a publisher that Windows knows.
- **"Open File - Security Warning"**. Choose **Open** or **Run**.

Choose these only if you downloaded the ZIP from this repository yourself. You will not be asked for an administrator password. If you are, stop: the app does not need one.

The launcher starts PowerShell for this one run. It does not change the script setting of your PC or of your account.

Which PowerShell is used: the launcher uses Windows PowerShell 5.1, which is part of Windows. It uses PowerShell 7 only if PowerShell 7 is installed in its usual place, `C:\Program Files\PowerShell\7`, and the Microsoft Graph module is found there and not in Windows PowerShell. The launcher starts each program by its full path and does not search for one. The app says which one it runs in, under **Details** in the "A live tenant" row or in the set-up steps. Install the modules from that same PowerShell.

### Step 3. Read a tenant, or open a saved snapshot

The start screen has one group with two rows, "A live tenant" and "A saved snapshot". Each row ends with its button. Under the group are three short lines on what the app does with your data, then the folder the report is saved in, then **Options**. At the usual window size both buttons, the folder and Options are in view without scrolling.

**Read a tenant** signs in and reads the settings. It takes a few minutes.

1. Look at the line in the "A live tenant" row. It says "Ready to read", or "Set-up needed".
2. If set-up is needed, the screen shows "Set-up for reading a tenant", with the command to install each missing module and a **Copy** button beside it. The app does not install anything itself. Open the PowerShell named on the screen from the Start menu, paste the command, press Enter and answer Yes if asked. Then choose **Check again**. If only the Exchange Online module is missing, you can choose **Skip the mail checks** in place of installing it.
3. Check "Where the report is saved". See [Where the report is saved](#where-the-report-is-saved).
4. Open **Options** if you need to. You can skip Exchange Online or the DNS lookups, ask for the older sign-in window for Exchange Online, leave out the HTML report, give a tenant ID, ask the app to remember the tenant, change how many days of sign-in logs and how many sign-in entries are read, and name a DNS server. The line beside "Options" says which settings differ from the standard ones.
5. Choose **Read a tenant**. If a box holds something that cannot be used, the app says so beside that box and reads nothing.
6. A sign-in window from Microsoft opens. It can open behind the app. Sign in there. You sign in to Microsoft, not to this app. The app never sees, asks for or stores your password. There are two sign-ins, one straight after the other: first Microsoft Graph, then Exchange Online. Both come before anything is read, so a sign-in that does not finish is known in the first minute.
7. The app lists the steps and marks each one as it finishes. A step that could not read everything says why in a few words. If the sign-in to Exchange Online does not finish, a notice above the steps says so at once. You can let the read finish without the mail checks, or cancel and read again. **Cancel** stops the read. If a sign-in window is open, you must close that window yourself.
8. If you close the app during a read, it asks first. If you choose to stop, it stops the read, signs out and closes.

**Open a saved snapshot** works offline. Nobody signs in and nothing is read from a tenant. Choose a `snapshot.json` file from an earlier output folder. The app evaluates it again and writes new results to the folder shown under "Where the report is saved".

### Where the report is saved

The app suggests a new dated folder each time, such as `Documents\M365 Checklist Reader\2026-12-02 1430`.

- If your Documents folder is kept in OneDrive, the app does not use it. It suggests a folder in your user folder, such as `C:\Users\you\M365 Checklist Reader\2026-12-02 1430`, and says so. Files saved in OneDrive are copied to OneDrive, and the report holds details of the tenant.
- **Change...** opens a folder picker. **Type a path** lets you type or paste a folder.
- If you choose a folder inside OneDrive yourself, the app warns you. It does not stop you.
- If you type a folder on another computer, such as `\\server\share\Reports`, the app warns you in the same way. It does not stop you. A network drive with a letter, such as `Z:`, is not known to the app, so it gives no warning for one.
- The app looks only at the OneDrive folders that Windows names. It does not know about other sync or backup programs.
- The folder is made before sign-in. If it cannot be made, the app says so before anything is read.
- The app never replaces a report. If the folder already holds one, choose another folder.

### Step 4. Look at the results

- The sentence at the top sums up the results, worst first. For example: "9 checks failed, 6 need a look, 1 could not be read and 8 need a person to check."
- The filter under it is one bar with a segment for each status. Each segment shows how many checks have that status, as a large numeral with the shape and the name of the status. Choose a segment to show only those checks. **All** shows every check. A segment with no checks cannot be chosen. The chosen segment is raised, with a border and a bar under it.
- Each status is shown as words and a shape, not as a colour alone.
- The list at the left shows the checks in groups A to D, each with the shape of its status first and the name of the status under its title. Choose a check to see what it means, the evidence, how it is checked, the related CIS reference and any licence note. **Copy** copies the detail of that check as text.
- **Open the report** opens the HTML report in your browser. The report is a file on your PC.
- **Open the folder** shows the files in File Explorer.
- **Back to start**, at the top right, goes back to the start screen. The report stays saved, and what you chose on the start screen is kept, so you can read again without closing the app. A new folder is suggested for the next report.

After a read, the app signs out of Microsoft Graph and Exchange Online, and says so at the foot of the results screen. It signs out only of sessions that it opened itself. It also signs out when a read is cancelled or fails. The sign-in to Microsoft Graph is kept inside the app and is not saved for later. This is meant to leave other PowerShell windows signed in; it has not yet been confirmed with a live sign-in.

**The output holds details of the tenant.** Store it privately. See [Output](#output).

A passing report does not mean that a tenant is secure. See [Statuses](#statuses) for what each status means.

### Keyboard and display

- Every control can be reached with the Tab key. Hold Alt to see the underlined letter of each button and box, then press that letter.
- Enter starts **Read a tenant** on the start screen. Escape cancels a read.
- F1, or the round **i** button at the top right, opens **About**. It names the app, its version, its owner, the copyright and the licence, and gives the web address of Nexa Core Security as text to read. The app opens nothing on the web. Escape or **Close** closes it. While it is open, the keys of the screen under it do nothing, and a read that is going carries on.
- On the results screen, the segments of the status filter work as one group. Tab moves to the group, and the arrow keys move between the segments. In the list, the arrow keys move between the checks, and typing a number jumps to that check.
- When a message appears, the keyboard focus moves to it. When it is closed, the focus goes back.
- The app has its own light colours. In a high-contrast theme it uses the colours of Windows in their place. It follows the display scaling of Windows. The window can be resized: in a narrow window, each button of the start screen goes under its words, and the list and the detail are placed one above the other. A control answers the pointer with a short fade, and a screen fades in. When Windows is set to show no animation, the app shows none. There is no dark theme yet. See [Limitations](#limitations) for what has not been tested yet.

### If the app does not start

- **Nothing happens, or a window flashes and closes.** Extract the ZIP first. The app cannot run from inside the ZIP file.
- **"The file tools\Start-M365ChecklistReaderApp.ps1 was not found."** The launcher was moved out of its folder. Keep all the extracted files together.
- **A message says that scripts are blocked by policy.** The launcher starts PowerShell with `-ExecutionPolicy Bypass`, for that one run only. This lets the app's own scripts run on a PC where scripts are off by default, which is the usual state of Windows. It changes no setting of the computer or of your account. It cannot override a policy that your organisation set through Group Policy, or a rule of App Control or AppLocker. If you see this message, one of those is in force. Ask your IT administrator, and do not try to work round it.
- **The app says that a module is missing after you installed it.** Install the module from the PowerShell that the app names. Modules installed in PowerShell 7 are not seen by Windows PowerShell, and the other way round.
- **Nothing happens, and the folder has an unusual name.** Windows changes some folder names before the launcher starts, so the launcher cannot put this right. A name with a word between two percent signs, such as `%TEMP%`, is one. Move the extracted folder to a place with a plain name, such as `C:\Tools\m365-checklist-reader`. Names with spaces, brackets, `&`, `^`, `!`, `'`, `,`, `;`, `=` or a single `%` were tested and work.
- **A console window says "Microsoft 365 Checklist Reader could not start".** PowerShell could not run the app, and the app could not show a message box. The reason is in the other console window, which is minimised on the taskbar.
- **Anything else.** A message box says why, and the console window stays open with the same message. Find it on the taskbar. Copy the message when you report the problem, and leave out anything that names your tenant.

### If the sign-in to Exchange Online does not finish

The PowerShell console may show `Error Acquiring Token: User canceled authentication.` although you did not cancel. Microsoft's sign-in window reports the same thing when you close it and when it closes by itself. The read carries on without Exchange Online. Checks 16 to 18 are then `NotAvailable`, and check 14 looks at DNS only.

This is what was seen on one PC. It is not a rule, and the cause is not known.

- The PC ran Windows PowerShell 5.1 with ExchangeOnlineManagement 3.11.1. The account signed in with a passkey.
- Every read from the app ended this way at the Exchange Online sign-in, on several days. The sign-in to Microsoft Graph worked each time.
- Then the same person signed in to Exchange Online once from a plain PowerShell window, with the two commands below. That sign-in worked.
- After that, the app signed in to Exchange Online at the first try. The app had not been changed.

Tests on the same PC ruled some causes out. The sign-in also worked from a minimised console, from a background worker, after the Microsoft Graph sign-in in the same process, and with another window in front. So none of those was the cause. We do not know why the first sign-in from a plain window made the difference, or whether it would on another PC.

Things to try, in this order:

1. Sign in to Exchange Online once from a plain PowerShell window, then sign out again, then read again from the app. Open Windows PowerShell and type:

   ```powershell
   Connect-ExchangeOnline -ShowBanner:$false
   Disconnect-ExchangeOnline
   ```

   The first command opens Microsoft's sign-in window. The second asks you to confirm, and ends the session. Neither changes anything in the tenant. This helped on the one PC above. It is not known to help on any other.
2. Read again.
3. At the Exchange Online sign-in, choose another sign-in method, if the account has one.
4. Tick **Use the older sign-in window for Exchange Online** under Options, or pass `-OlderExchangeSignIn` on the command line. The tool then passes `-DisableWAM` to `Connect-ExchangeOnline`, which Microsoft documents for sign-in problems with the Windows account broker. On the PC above it did not help. It is something to try, not a fix.

The tool signs in to Microsoft Graph first and to Exchange Online second, and that order stays. In a test, signing in to Exchange Online first broke the Microsoft Graph module in the same PowerShell process, because the two modules load different versions of the same library.

If none of these works, the rest of the report is still good. Please report what you saw, and leave out anything that names your tenant.

### Starting the app from PowerShell

```powershell
Import-Module .\src\M365ChecklistReader\M365ChecklistReader.psd1
Show-M365ChecklistReader
```

This opens the same window, in the PowerShell you typed the commands in.

## What it does

- Reads the tenant through Microsoft Graph, Exchange Online and public DNS.
- From Exchange Online it reads the accepted domains, the mailboxes, the inbox rules of each mailbox, the transport rules, the outbound spam policies, the mailbox auditing settings, the DKIM signing settings, and the anti-phishing and Safe Links policies. It also reads the mail contacts, mail users and groups, but only what is needed to name a forwarding target: names, IDs, addresses and the kind of recipient. It does not read who is in a group.
- Saves what it read as one JSON file, the snapshot.
- Evaluates the snapshot against the 24 checks. This step works offline, so a saved snapshot can be evaluated again later.
- Writes one result for each check, as JSON, as a Markdown report and, if asked, as one HTML file.

## Remembering the tenant

The app keeps nothing between runs unless you ask it to. The Tenant box is empty at each start, and you choose the tenant when you sign in.

If you read the same tenant often, tick **Remember this tenant on this computer** under Options. It is off by default.

- **What is kept:** three values, after a read that got as far as knowing the tenant. They are the tenant ID, the tenant's default domain and the name of the account that read it. The tick itself is kept too.
- **What is not kept:** no password, no token and no sign-in. You still sign in each time, and the app still signs out after each read.
- **Where:** one small file, `remembered-tenant.json`, in the folder `M365 Checklist Reader` under `%LOCALAPPDATA%`. It is for your Windows account only and is not copied to OneDrive. It is plain text. Anyone who can read your Windows profile can read it.
- **What it does:** at the next start the Tenant box holds the tenant ID, and a strip under "Ready to read" says which tenant was read last and by which account. The tenant ID is given to the Microsoft Graph sign-in, as a tenant that you type is. The account name is only shown. It is not passed to either sign-in.
- **How to forget:** choose **Forget** at the end of that strip, or untick the box. Both empty the values in the file at once. The app does not delete the file: you can delete it, or the folder, yourself at any time.

If the app cannot write to that folder, it says so in one line under the box and carries on. The read and the report are not affected.

The app checks the file each time it reads it. A file that is not exactly what the app writes is ignored as a whole. The command line never reads or writes this file: `Invoke-M365ChecklistReader` keeps nothing.

## What it does not do

- It keeps nothing between runs, unless you tick "Remember this tenant on this computer" in the app. See [Remembering the tenant](#remembering-the-tenant).
- It does not change anything. See [How read-only is kept](#how-read-only-is-kept).
- It does not fix findings.
- It does not check the backup. Checks 19 to 24 are about a system outside the tenant, so they are always reported as `Manual`.
- It does not replace a person. Many checks need a decision that a script cannot make, such as whether someone should still hold an admin role.
- It does not cover the whole CIS benchmark. See [Relation to CIS](#relation-to-cis).

## Statuses

Each check gets exactly one status.

| Status | Meaning |
| --- | --- |
| `Pass` | The part the tool can measure meets the check. The detail says what a person must still confirm. |
| `Fail` | The tool found a setting that does not meet the check. |
| `Warning` | The tool found something that needs a person to look at it. |
| `Manual` | The tool cannot prove this. A person must check it. Any facts the tool could read are listed. |
| `NotAvailable` | The data could not be read, for example because of a missing permission or licence, or a skipped step. The reason is given. |
| `Error` | The check could not be evaluated because of a fault in the tool. Please report it. |

These are the values in `results.json`. The reports and the app window show them in words: `Manual` is shown as "Manual check" and `NotAvailable` as "Not available". A `Pass` on a partly automated check is shown as "Pass: the part the tool can measure", with what a person must still confirm beside it.

## The 24 checks

"Automated" means the tool can give `Pass` or `Fail`. "Partly automated" means the tool reads facts and may warn, but a person decides. "Manual" means the tool reads nothing.

| Check | Title | How it is checked | Data source | Related CIS reference |
| --- | --- | --- | --- | --- |
| A1 | Everyone with full admin rights is listed, and cut to the people who should hold them. | Partly automated. Counts Global Administrators. Passes for 2 to 4 users, of whom at least 2 can sign in. | Graph: role assignments | CIS 1.1.3 |
| A2 | Every other admin role is listed and cut to need. | Partly automated. Lists roles. Never passes. | Graph: role assignments | |
| A3 | Standing access held by an IT provider or reseller is listed, and removed where unjustified. | Partly automated. Looks for signs of provider access. Never passes. | Graph: cross-tenant partners, role assignments | |
| A4 | An emergency account is created and handed to the business. | Partly automated. Inferred only. Never passes. | Graph: role assignments, Conditional Access | CIS 1.1.2 |
| A5 | Multi-factor sign-in is required for everyone. | Automated | Graph: security defaults, Conditional Access | CIS 5.2.2 |
| A6 | Text-message codes are off, and an authenticator app or passkey is on. | Automated | Graph: authentication methods policy | CIS 5.2.3 |
| A7 | Older sign-in methods that skip multi-factor are blocked. | Automated | Graph: security defaults, Conditional Access, sign-in logs | CIS 5.2.2.3 |
| A8 | Sign-in logs are read for the period the licence covers. | Partly automated. Gives a summary. Never passes. | Graph: sign-in logs | |
| B9 | Every registered application is listed with its permissions. | Partly automated. Lists applications. Never passes. | Graph: applications, service principals, grants | CIS 5.1.5 (related section) |
| B10 | Unused applications are removed. | Partly automated. Warns about applications with no recent sign-in. | Graph: application sign-in activity (beta) | CIS 5.1.5 (related section) |
| B11 | Permissions are cut to what each app uses. | Partly automated. Warns about broad permissions, for all users or for single users. Never passes. | Graph: application permissions, grants | CIS 5.1.5 (related section) |
| B12 | User consent to new apps is restricted. | Automated | Graph: authorization policy | CIS 5.1.5 (related section) |
| C13 | The domain lists which servers may send its mail (SPF). | Automated. A record that hands the decision to another domain is `Manual`. | DNS | |
| C14 | Outgoing mail is signed (DKIM). | Automated. Passes only when both keys are in DNS and Exchange Online says that signing is on. | DNS, Exchange Online | |
| C15 | Fake email in the business's name is rejected, switched on in two steps (DMARC). | Automated. Passes only for `p=reject`. | DNS | |
| C16 | Every forwarding rule on every mailbox is listed, and suspicious ones are removed. | Partly automated. Passes only when no forwarding is found. | Exchange Online | CIS 6.2.1 |
| C17 | A record is kept of who opens each mailbox. | Automated | Exchange Online | CIS 6.1 |
| C18 | Anti-phishing and link protection are reviewed. | Partly automated. Lists settings. Never passes. | Exchange Online | CIS 2.1 |
| D19 | Every mailbox is copied every 15 minutes to locked storage outside Microsoft. | Manual | None | |
| D20 | The storage account is in the business's name, and its country is written in the scope. | Manual | None | |
| D21 | The time that copies are kept is set, and the key that writes them cannot read or delete them. | Manual | None | |
| D22 | SharePoint and OneDrive are covered the same way. | Manual | None | |
| D23 | A daily signal and any failures are sent to an address outside Microsoft 365. | Manual | None | |
| D24 | One mailbox is restored with the business, and the date is recorded. | Manual | None | |

Check 4 can only be inferred. The tool looks for a cloud-only Global Administrator that is excluded from the Conditional Access policies that require multi-factor sign-in. That pattern suggests an emergency account. It does not prove that one exists, that it is stored safely, or that it has been handed to the business.

### What a check needs before it can pass

A check does not pass on data that was not read. When part of what a check rests on is missing, the result is `NotAvailable`, `Manual` or `Warning`, and the evidence says which part.

- **Check 1** counts an account that is blocked from signing in towards the upper limit of 4, but not towards the lower limit of 2. A blocked account that still holds the role gives a `Warning`. The holders of roles are named from the lists of users and applications. If either list could not be read, checks 1, 2 and 4 are `NotAvailable`.
- **Checks 5 and 7** pass on a Conditional Access policy only when it leaves out no more than 2 accounts. The tool counts the users excluded by name and the members of excluded groups, each account once. 2 is the number of emergency accounts that CIS recommends. If the members of an excluded group were not read, the result is a `Warning`. A policy that carries a condition the tool does not read, such as an authentication flow or a filter for applications, is treated as a policy with a gap, and the result is a `Warning`.
- **Check 5** counts an authentication strength as multi-factor when it is one of the three that Microsoft ships, or when every combination it allows has two methods or is a method that is multi-factor by itself, such as a passkey. Any other strength gives a `Warning`.
- **Check 12** passes only when Microsoft Graph returned the setting that says which consent policies apply to users. A snapshot saved by an older version does not record that, so an empty list in it gives `NotAvailable`. Run the read again.
- **Check 13** gives a `Warning` when the record allows a very large range of addresses, such as `ip4:0.0.0.0/0`, and `Manual` when it hands the decision to another domain with `redirect=`, because the tool does not read that domain's record.
- **Check 14** passes only when both selectors publish a key and Exchange Online says that signing is switched on for the domain. Keys in DNS alone give `Manual` when the signing settings were not read, and a `Warning` when Exchange Online lists no signing settings for the domain.
- **Check 16** is `NotAvailable` when the inbox rules or the transport rules could not be read and no forwarding was found in the rest.
- **Check 17** is `NotAvailable` when the organisation setting or the list of accounts that bypass auditing could not be read, unless what was read already gives a `Fail` or a `Warning`.

## Prerequisites

- Windows PowerShell 5.1, or PowerShell 7.2 or later. The app launcher uses Windows PowerShell 5.1 unless the Microsoft Graph module is found only in a PowerShell 7 that is installed in its usual place.
- To read a live tenant: the `Microsoft.Graph.Authentication` module, version 2 or later.
- For checks 16 to 18: the `ExchangeOnlineManagement` module, version 3 or later.
- The tool checks both versions before it signs in. With an older Microsoft Graph module it stops and says which version it found. With an older Exchange Online module it reads the rest and reports the mail checks as not read, with the reason.
- For checks 13 to 15: Windows, because the tool uses `Resolve-DnsName`.
- To evaluate a saved snapshot: nothing else. No modules, no sign-in, no network.

The tool does not install anything. Install the modules yourself if you need them:

```powershell
Install-Module Microsoft.Graph.Authentication -Scope CurrentUser
Install-Module ExchangeOnlineManagement -Scope CurrentUser
```

## Permissions

The tool signs in as you, with delegated permissions. It asks Microsoft Graph for these four scopes. All are read scopes. A test fails if a scope that is not a read scope is added.

| Scope | Why it is needed | Checks |
| --- | --- | --- |
| `Directory.Read.All` | Read the organisation, verified domains, users, groups, app registrations, service principals and permission grants. | A1 to A4, B9 to B11, C13 to C15 |
| `Policy.Read.All` | Read security defaults, Conditional Access policies, the authentication methods policy, the authorization policy, the admin consent request policy and cross-tenant partner settings. | A3 to A7, B12 |
| `RoleManagement.Read.Directory` | Read admin role definitions, active role assignments and eligible role assignments. | A1 to A4 |
| `AuditLog.Read.All` | Read sign-in logs, the authentication method registration report and application sign-in activity. | A6 to A8, B10 |

A scope is not enough on its own. The account that signs in must also hold a role that can read the data. The Global Reader role is the one we suggest. Do not use a Global Administrator account to run the tool if you can avoid it. When the account that made the read holds Global Administrator, the report says so once, under "About this read" and on check 1.

For Exchange Online, the tool uses whatever the signed-in account may do. It calls `Get-` cmdlets only. Global Reader should be enough for most of them. If a read is refused, the check is reported as `NotAvailable` with the reason.

Two things to know about sign-in:

- The first time these scopes are used in a tenant, an administrator must consent to them. Microsoft Entra then records a permission grant for the application "Microsoft Graph Command Line Tools". Sign-in makes that record, not the tool. The grant will appear in the tool's own list for check 9. Remove it afterwards if you do not want to keep it.
- If you are already connected to Microsoft Graph or Exchange Online in the same PowerShell session, the tool uses that session and does not sign in again. If that session holds scopes that allow changes, the tool warns you. It still sends read requests only. The tool never signs out of a session that it did not open.

## Licences

Some data depends on the tenant's licence. When it is missing, the check is reported as `NotAvailable`, or the result carries a licence note.

| Data | Needs | Checks |
| --- | --- | --- |
| Conditional Access policies | Microsoft Entra ID P1 | A4, A5, A7 |
| Sign-in logs through Microsoft Graph | Microsoft Entra ID P1 or P2 | A7, A8 |
| Authentication method registration report | Microsoft Entra ID P1 or P2 | A6 (evidence only) |
| Application sign-in activity | Microsoft Entra ID P1 or P2 | B10 |
| Eligible role assignments | Microsoft Entra ID P2 | A1, A2 (evidence only) |
| Safe Links | Microsoft Defender for Office 365 | C18 |

These notes were written from Microsoft's public documentation. Licensing changes. Check the current documentation if a result depends on it.

## Use the command line

On Windows, PowerShell does not run scripts by default. If `Import-Module` fails with "running scripts is disabled on this system", allow scripts for the current window only, then try again:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy RemoteSigned
```

This lasts until you close the window. It does not change the setting for the computer. If the files were downloaded as a ZIP, also run `Get-ChildItem -Recurse | Unblock-File` in the folder.

```powershell
Import-Module .\src\M365ChecklistReader\M365ChecklistReader.psd1

# Read a tenant and write the output files.
Invoke-M365ChecklistReader -OutputPath .\output\example

# The same, with an HTML report, without Exchange Online.
Invoke-M365ChecklistReader -OutputPath .\output\example -Html -SkipExchange

# Evaluate a saved snapshot again. No sign-in, no network.
Invoke-M365ChecklistReader -OutputPath .\output\again -SnapshotPath .\output\example\snapshot.json -Html
```

| Parameter | Meaning |
| --- | --- |
| `-OutputPath` | Folder to write to. Created if it does not exist. Required. |
| `-SnapshotPath` | A saved `snapshot.json` to evaluate. Nothing is read from a tenant. |
| `-SkipExchange` | Do not connect to Exchange Online. Checks 16 to 18 become `NotAvailable`. |
| `-OlderExchangeSignIn` | Ask the ExchangeOnlineManagement module for its older sign-in window, by its `-DisableWAM` switch. Something to try when the Exchange Online sign-in window closes by itself. It is not known to help. A module without that switch signs in as usual, and a warning says so. The choice is shown under "About this read". |
| `-SkipDns` | Do not make DNS lookups. Checks 13 to 15 become `NotAvailable`. |
| `-TenantId` | The tenant to sign in to: its ID or one of its domain names. If a Microsoft Graph session is open already, the tool compares its tenant with an ID that you give, and stops when they differ. It cannot compare a domain name, and says so. |
| `-SignInLogDays` | Days of sign-in logs to read, 1 to 30. Default 30. The licence may keep fewer. |
| `-MaxSignIns` | Stop reading sign-in logs after about this many entries. Default 5000. |
| `-DnsServer` | A DNS server to ask, in place of the one this computer uses. An IP address or a host name. Anything else is refused before sign-in. |
| `-Html` | Also write `report.html`. |
| `-Force` | Replace output files that already exist. A file that this run would not write, such as an older `report.html` when `-Html` is not given, is never replaced or removed: the run stops and asks for another folder. |
| `-PassThru` | Return the results as objects. |
| `-SignOut` | When the read ends, sign out of the Microsoft Graph and Exchange Online sessions that this run opened. A session that was open before is left alone. The app always does this. |

Other commands:

| Command | Purpose |
| --- | --- |
| `Get-M365ChecklistSnapshot` | Read a tenant and return the snapshot object. |
| `Test-M365Checklist -Snapshot <object>` | Evaluate a snapshot. Offline. |
| `ConvertTo-M365ChecklistReport` | Turn results into Markdown or HTML text. |
| `Get-M365ChecklistDefinition` | List the 24 checks. |
| `Get-M365ChecklistPermission` | List the Microsoft Graph scopes and why each is needed. |
| `Show-M365ChecklistReader` | Open the app window. Windows only. |

While it works, the tool writes the name of each step to the information stream. Add `-InformationAction Continue` to see the steps, or `-Verbose` as before. The app window reads the same messages to show progress.

Without `-SignOut`, the tool leaves you signed in, as it did before. When you have finished, close the sessions yourself:

```powershell
Disconnect-MgGraph
Disconnect-ExchangeOnline -Confirm:$false
```

## Output

| File | Content |
| --- | --- |
| `snapshot.json` | The raw data that was read. Not written when `-SnapshotPath` is used. |
| `results.json` | One result for each of the 24 checks. |
| `report.md` | A readable report. |
| `report.html` | The same report as one HTML file, with no scripts and nothing loaded from outside the file. Written with `-Html`. |

Each file is UTF-8 with no byte order mark, under Windows PowerShell 5.1 and under PowerShell 7 alike. Before, Windows PowerShell 5.1 put a byte order mark at the start. If you open a file in a program that guesses the encoding, and a name with an accent looks wrong, tell the program that the file is UTF-8.

### What the report holds

The Markdown and HTML reports hold the same content, in this order.

1. A line that says the report holds details of the tenant, and that a passing report does not mean the tenant is secure.
2. The facts of the read: the tenant, the date and time in UTC, the account that made the read, the version of the tool, the options, and any step that was not read. A snapshot saved by an older version does not hold the account, so the report says "not recorded".
3. The results in one sentence, the same sentence as in the app window, and the number of checks with each status.
4. What to look at first: each failed check and each warning, with a next step.
5. If part of the read was missed, a note that says which part, why, which checks it affects and how to get them.
6. A table of all 24 checks. In the HTML report each row links to its check, and each check links back.
7. The checks, group by group. Checks 9 to 11 share one table of applications. It gives each application's name, the start of its application ID, its publisher, its application permissions, its delegated permissions with who consented, and its last sign-in. Applications with broad access across the tenant and no recent sign-in come first. Applications with no permissions are in one line.
8. Checks 19 to 24 as one sign-off table, with room to write who confirmed each one, the date and a note.
9. One last line: "Made with Microsoft 365 Checklist Reader by Nexa Core Security." It says whose tool made the report. The report itself is yours.

The HTML report uses the same fonts, corners, status shapes and colours as the app window. It can be printed. It prints in black on white, and a status is told by its shape and its words.

### Fields of a result

Each result has these fields: `Id`, `Number`, `Group`, `GroupTitle`, `Title`, `Status`, `Evidence`, `Detail`, `CisReference`, `Licence`, `Automation` and `DataSource`.

Version 0.2.0 adds these fields after them. No field was renamed or removed.

| Field | Content |
| --- | --- |
| `StatusLabel` | The status in words, as the reports show it. |
| `Finding` | What the tool found. The first part of `Detail`. |
| `ToConfirm` | What a person must still confirm. The second part of `Detail`. It can be empty. |
| `NextStep` | The first thing to do about a `Fail` or a `Warning`. Empty for other statuses. |
| `ReasonCode` | For `NotAvailable`, a short code for the cause, such as `SignInCancelled`, `Licence`, `Permission`, `Skipped` or `StaleData`. |
| `Data` | Structured data for the report, or nothing. Check 9 holds the rows of the application table in `Data.Applications`. Checks 9 to 11 hold their short summary lines in `Data.Summary`. |

**The output holds details of the tenant.** Store it privately. Do not commit it to a repository, attach it to a public issue or send it by unprotected email. The `.gitignore` file in this repository leaves out the usual output folders, but that is a safety net, not a control.

What the snapshot keeps, and the reports show:

- The tenant: its ID, name and verified domains, and the name of the account that made the read.
- Each holder of an admin role: display name, sign-in name, kind of account, whether sign-in is blocked, and the group that gives the role, if any.
- Conditional Access policies: name, state, conditions and controls, and the IDs of the members of excluded groups. The reports show the names of the policies and counts, not those IDs.
- Applications: name, IDs, publisher, permissions, and the sign-in name of a user who gave a permission for themselves. For a secret or a certificate, only its name, kind and end date.
- Mailboxes: address, display name, alias, Exchange IDs, kind, forwarding and the auditing setting. Inbox rules and transport rules that forward mail, with their targets.
- Mail contacts, mail users and groups: display name, Exchange IDs, address, kind and, for a contact, the outside address that its mail goes to.
- The mail protection settings, and the DNS records of the tenant's domains.

What the snapshot does not keep:

- No list of all users. Users are read to name the holders of roles, and the list is then dropped.
- Not who signed in, when, from which IP address or to which application. Of each sign-in it keeps the kind of client, the country and the error code, which is all that checks 7 and 8 use.
- Not which sign-in methods each user has registered. It keeps two numbers: how many users are in that report, and how many have a mobile phone registered.

A snapshot saved by an earlier version does hold those three things. It still evaluates. Treat it with more care, or delete it and read again.

The tool never asks for, reads or stores a token, password or application secret. That holds for the remembered tenant too: the file holds a tenant ID, a domain and an account name, and nothing that could sign anyone in. For application credentials it keeps only the name, type and end date. Two kinds of cleaning are done before text is stored or shown.

- Names and facts read from the tenant, such as the name of an application, lose only two shapes: a JSON Web Token, and the word `Bearer` followed by a long value. Each is replaced by `[removed]`. Nothing else in a name is changed, so an application called "Password: reset portal" is shown under that name.
- Error text and messages from a service are cleaned further. The value after an `Authorization` header is removed. So is the value after `password`, `pwd`, `secret`, `client_secret`, `client_assertion`, `access_token`, `refresh_token`, `id_token` or `api_key`, when it is followed by `=` or `:`. In an address, the values of `sig=` and `code=` are removed.

This is pattern matching. It cannot know every shape a secret may take. Read a snapshot before you share it.

In the Markdown report, an address in text from the tenant is written so that no viewer makes a link of it: `https://example.org` becomes `https[:]//example.org`, and `www.example.org` becomes `www[.]example.org`. `mailto:` at the start of a word becomes `mailto[:]`. A tilde is escaped, so that a name cannot strike text through. An email address is left as it is, and some viewers make a link of it that opens a new message to that same address.

In all output, characters that are not shown but change how text is shown are taken out of text from the tenant: the Unicode format characters, such as the marks that turn the direction of text round and the zero width space, and the control characters. With them a name could read as one thing and be another. So a name in the report can differ from the name in the tenant by such a character.

The words `[Microsoft application]` come before the name of an application and are the tool's own. The tool decides this from the application ID, never from the name. Square brackets in the name of an application are shown as round ones in that line, so a name cannot put those words there itself.

## How read-only is kept

- Microsoft Graph is called in one place, `Invoke-GraphGetRequest`, with `-Method GET` only. A next-page link is followed only on the Microsoft Graph host of the session.
- Exchange Online is read with `Get-` cmdlets only, and only when its session is for the same tenant as the Microsoft Graph session. If the tool cannot establish that, it reads nothing from Exchange Online and the report says so.
- DNS records are looked up with `Resolve-DnsName`, for the verified domains of the tenant only. This is the one connection that does not go through Microsoft's modules. It goes to the DNS server that this computer uses, or the one you name.
- The module writes files in one place, `Save-TextFile`, with one .NET call in one exact form, and only to the output folder. That folder is on your computer unless you choose one in OneDrive or on a share, and the app warns you of both. A test holds this: `Save-TextFile` is called in one file, four times, and each call writes one of four fixed file names in the output folder.
- The app window writes one more file, and only when you tick "Remember this tenant on this computer": `remembered-tenant.json` in its own folder under `%LOCALAPPDATA%`. See [Remembering the tenant](#remembering-the-tenant). The scan holds that write, and the making of that folder, to one exact form each in one file, `UiMemory.ps1`. The window code can make no other folder and write no other file.
- The tool removes no file. It removes one thing only: the output folder that the same run made, when the run ends before anything was written into it. The call it uses cannot remove a folder that holds anything, and the scan holds it to that one form in one file.
- Both sign-ins get fixed arguments. The tool names no account and passes no secret. The only argument that a choice of yours adds is the tenant for Microsoft Graph, and `-DisableWAM` for Exchange Online when you ask for the older sign-in window. The scan holds every use of the two tables of arguments to a few exact forms, and the stand-ins for the two sign-ins check the exact arguments and their values. A test fails if another argument is added.
- The tool can sign out. `Disconnect-MgGraph` and `Disconnect-ExchangeOnline -Confirm:$false` are called in one file, `Invoke-SessionSignOut.ps1`, in that exact form, and only for a session that the tool opened itself. Signing out ends the session in PowerShell. It changes nothing in the tenant. The scan fails if either command appears anywhere else or in another form.
- A test, the scan, reads the module source as a syntax tree. It fails when the source uses a command, a type, a method or a construct that is not on its lists. The lists are in `tests/ReadOnlyScan.ps1`.
  - Every command is listed by name. There is no rule for all `Get-` commands. The Graph request, the DNS lookup, the two sign-ins and the file commands must each be written in one exact form, in one named file.
  - A call to one of the module's own functions is trusted by its name. So a function counts only when it is defined at the top of a file that the module loads. A function defined inside another function, an `if` or a script block is refused. So is a function that carries the name of a command from outside: one on the lists, one that looks like a command of Microsoft's modules, or one that PowerShell already knows on the computer that runs the test.
  - Every type that the source names is checked, and so is the member used after `::`. Every method called on a value must be on a list of names, and its name must be written out.
  - Sending output to a file with `>`, `$ExecutionContext`, a drive variable such as `$function:`, a path on another computer, and a class definition are all refused.
  - A Graph scope that is not a read scope fails a separate test.
  - The module manifest may hold a fixed list of keys only. It loads one module file and nothing else: no scripts to run first, no nested modules and no assemblies. The source folder may hold only scripts, data files and the window markup.
- The scan is a guard for reviewers. It is not a proof. It reads the source as text and cannot follow a value while the tool runs. It does not read Microsoft's modules. Someone who wants to hide a change from it may still find a way, so a change to the lists, or to the scan, deserves a careful review.

- The app window calls the same commands as the command line. It has no way of its own to reach a tenant. Its code is scanned with the same rules, and a few additions that are listed with their reasons in `tests/ReadOnlyScan.ps1`: loading the parts of Windows that draw the window, the file and folder pickers, the clipboard, and opening the output folder or `report.html`. The app can open only those two things. It never opens text that was read from a tenant. It writes to the clipboard only when you press a **Copy** button, and it never reads the clipboard.
- In the window code, every property that is set must be on a list of names. That keeps out, for example, the source of a picture, which would load from an address. `Start`, `Stop`, `Close`, `Dispose`, `Clear`, `Activate` and `ShowDialog` may be called only on the named values that the app uses them on: the timer, the window, a picker and the second runspace.
- The window markup, `MainWindow.xaml`, is scanned too. It may declare the two standard namespaces only, use elements and markup extensions from a fixed list, and name no address, no file and no type from outside. `x:Static`, `x:Type`, `x:Code`, a provider of objects, a frame, a web browser and a link are all refused.
- What the scan of the window code cannot do: it goes by the name written before the dot, not by the value that the name holds when the app runs. It does not list the properties that the rest of the module sets, which are fields of the tool's own data. It does not check a value that is put into a list by its index.
- The app does not install modules and does not change the script setting of the PC. The window code makes no connection of its own. The only connections are the ones listed above: Microsoft's modules, and the DNS lookups.

This shows what the code asks for. It cannot control what the signed-in account is able to do. Use an account with read-only roles.

## Limitations

- **Run against one live tenant only.** The reads were made through the app window. One of them was complete: Microsoft Graph, Exchange Online and DNS were all read, so checks 14 and 16 to 18 had real data for the first time. Each read showed faults in the report, which have been fixed. The fixes were tested with saved example data and with stand-ins for Microsoft Graph, Exchange Online and DNS. The latest fixes, to the mail checks, have not yet been tried in a new read of a live tenant. One tenant is a small sample. Expect more faults. Please report them.
- The tool knows a short list of Microsoft's own applications by their application IDs. An application that is not on the list is marked as Microsoft's only when Microsoft Graph says that a Microsoft tenant owns it.
- Application sign-in activity is often out of date or empty in a tenant without Microsoft Entra ID P1 or P2. When the newest sign-in in the whole report is more than 30 days older than the read, check 10 is reported as `NotAvailable` and no application is called unused.
- Microsoft's modules may keep their own temporary or cache files outside the output folder, for example for sign-in. The tool does not control that and does not remove them.
- Exchange Online is read only when the tool can see that its session is for the same tenant as the Microsoft Graph session. This was tested with stand-ins. With a real session it depends on what `Get-ConnectionInformation` reports, which has not been tried.
- If the output folder holds a `report.html` or a `snapshot.json` that the run would not write, the run stops and asks for another folder. The tool removes no file.
- The printed HTML report was checked as a PDF made by one browser. Other browsers and printers may lay it out differently.
- **The sign-in to Exchange Online has failed on one PC for a reason that is not known.** In the first reads of one tenant, the sign-in to Exchange Online ended each time with "User canceled authentication", although nobody cancelled. It began to work after the same person had signed in to Exchange Online once from a plain PowerShell window. The app was not changed in between. Nothing in this version is known to prevent the fault. See [If the sign-in to Exchange Online does not finish](#if-the-sign-in-to-exchange-online-does-not-finish).
- Both sign-ins now come at the start of a read. This order, the notice in the app, and the older sign-in window were tested with stand-ins only.
- A read that fails before anything is written leaves no empty folder. If the path had parent folders that did not exist, those stay. Nobody has checked progress during a real read, or signing out afterwards, in detail. Everything else was tested by opening saved snapshots, and with a stand-in for a read. The app has not been tested with a screen reader, in a real high-contrast theme, at 200% display scaling or in PowerShell 7. Its look was checked in pictures drawn from the window at 100% scaling, with the example data. Please report what you find.
- The app has a light theme only. A dark theme is left for later.
- On the taskbar the app can be grouped with PowerShell, because PowerShell runs it. The window itself carries the mark of Nexa Core Security as its icon.
- The app window needs Windows. It checks for the two Microsoft modules, but it cannot tell whether a module that is installed will load.
- Cancel asks the read to stop. A sign-in window that is already open belongs to Microsoft's module, and the app cannot close it.
- Signing out ends the sessions in the app. It does not sign you out of Windows or of your browser. The tool asks Microsoft Graph to keep its sign-in inside its own process, so that other PowerShell windows are not affected. This has not yet been confirmed with a live sign-in.
- If the app is stopped from outside, for example from Task Manager, it cannot sign out first. Its sessions end with it.
- If a read is cancelled while a sign-in window is open, and the sign-in is then completed, the tool is written to sign that session out as soon as the sign-in returns. This was tested with stand-ins only, not with a real sign-in. If you are not sure, close the app: a session of the app does not outlive it.
- The app checks before sign-in that the output folder can be made. It cannot tell in advance whether Windows will refuse to write into a folder that exists already. If that happens, the read is lost and must be run again.
- A snapshot is one moment. Settings can change the next minute.
- Check 3: the tool cannot read every kind of partner access from inside the tenant. It reads cross-tenant partner settings and looks for role assignments held by principals outside the tenant. Confirm partner relationships in the Microsoft 365 admin centre.
- Check 4: inferred only, as described above.
- Check 5: the older per-user multi-factor settings are not read. Security defaults count as a pass, although they ask ordinary users for a second step only when Microsoft judges that it is needed.
- Check 5 and check 7: the tool reads the main conditions of a Conditional Access policy. It does not model every combination of conditions. An unusual policy may be read wrongly. A condition that the tool does not read gives a `Warning`, not a pass.
- Check 5 and check 7: the limit of 2 accounts left out of a policy is the tool's own choice. A business with good reason to leave out more gets a `Warning` and must judge it. Excluded roles, applications and guests give a `Warning` whatever their number.
- Check 5: whether Microsoft Graph returns the methods of a custom authentication strength with the policy has not been tried on a live tenant. If it does not, such a policy gives a `Warning`.
- Check 7: only interactive sign-ins are read from the logs. A sign-in with an older method that was not interactive does not show. The status rests on the policy, not on the logs.
- Check 8: only interactive user sign-ins are read, and only a summary is given. A person must read the logs.
- Check 10: sign-in activity comes from a beta Microsoft Graph endpoint, which can change without notice. Some applications work without signing in.
- Check 11: the tool cannot see which permissions an application uses. Its list of broad permissions is a starting point and is not complete. It goes by the name of a permission only. Permissions that only read the directory, such as `Directory.Read.All`, are not counted as broad. A broad permission that a user gave for themselves is listed apart from the tenant-wide ones. It reaches that user's own data, and it also gives a `Warning`.
- Check 16: a forwarding target is shown with an address only when it is an address already, or when it matches a mailbox, a mail contact, a mail user or a group that was read. A mail contact or a mail user is placed by the address that its mail goes to, and the report says that it is a contact. A target that matches nothing is listed under "a recipient the tool could not place", and the check is then a `Warning`, because such a target may lead outside the business. The display name of a target is never used to match it, because a contact outside can carry the same name as a colleague.
- Check 16: a group counts as inside the business. The tool does not read the members of a group, so a group with a member outside the business looks the same as any other group. Look at the members of each group that mail is forwarded to.
- Check 16: if the mail contacts and groups cannot be read, the read carries on and the report says so. Targets that are one of them are then listed as not placed. A snapshot saved before this was added does not hold them either.
- Check 16: the read of mail contacts, mail users and groups has been tested with stand-ins only. It has not yet been tried on a live tenant.
- Check 16: the tool reports the forwarding mode of each outbound spam policy. It does not know what Microsoft does with the mode `Automatic` in a given tenant.
- Check 17: a mailbox that Microsoft 365 makes for itself, such as the discovery search mailbox, is known by its type. The start of its address is used only when the type is not that of a person's or a shared mailbox, because anyone who can make a mailbox can choose its address. Such a mailbox does not count against the check.
- Check 18: the tool does not read the rules of anti-phishing policies, so it cannot say whether a custom policy is applied, or to whom. It does not read the preset security policies, which take the place of these settings for the people they cover.
- Check 13: the tool cannot tell whether the SPF record lists every service that sends mail for the business. It does not count DNS lookups or follow `include` and `redirect`. A range is called very large when it is wider than `/8` for IPv4 or `/16` for IPv6. That line is the tool's own choice.
- Check 14: only the Microsoft 365 selectors, `selector1` and `selector2`, are looked up.
- Checks 13 to 15: lookups use the DNS server of the computer that runs the tool, unless `-DnsServer` is given. A filtered or internal DNS server can give a different answer from the public one.
- Check 16: hidden inbox rules are not listed by Exchange Online, so the tool cannot see them.
- Check 17: the tool checks that mailbox auditing is on. It does not check what is recorded or for how long.
- Checks 19 to 24: not read at all.
- Large tenants: the tool reads mailboxes and inbox rules one by one. It was written for small businesses and has not been tuned for thousands of mailboxes.
- On Windows PowerShell 5.1, a very large snapshot file may not load again. Use PowerShell 7, or lower `-MaxSignIns`.

## Relation to CIS

Where a check relates to the CIS Microsoft 365 Foundations Benchmark, a public checklist from the Center for Internet Security, the result gives the number.

- The numbers are related references, not a full mapping. A related number does not mean that a check meets the whole recommendation.
- Several references are to a section, not to one recommendation: 5.2.2, 5.2.3, 6.1, 2.1 and 5.1.5. CIS 5.1.5 covers settings related to checks 9 to 12, but does not match each of those four checks exactly.
- Numbers change between versions of the benchmark. The numbers here were taken from public copies of versions 5.0.0 to 7.0.0. Not all of them have been confirmed against the current official document.
- The checks do not copy the wording of the benchmark, and some go beyond it. Checks 19 to 24 have no CIS number.
- This tool is not a CIS assessment, and CIS has not reviewed it.

## Tests

```powershell
.\tools\Invoke-LocalCheck.ps1
```

This parses every PowerShell file, runs PSScriptAnalyzer if it is installed, and runs the tests if Pester 5 is installed. The tests are written for Pester 5, and another major version is not used. The last line says `Result: passed.` only when all three parts ran and passed. When a part was skipped it says `Result: not complete.` and names the part. With `-Strict` a missing part is a failure. The tests never need a tenant. They cover:

- every automated check, with a passing and a failing example;
- one result, and only one, for each of the 24 checks;
- the read-only scan of the source;
- output files with no token-like strings;
- the collector, run against stand-ins that record every call;
- signing out: only when the tool connected, and never when a session was open already;
- the app window: its logic, the names that screen readers use, the contrast of every pair of colours it uses, access keys that are not used twice on a screen, and opening a saved snapshot through the window code;
- the look of the app and of the report: the named fonts, corners and lengths of motion, no motion when Windows shows none, and the owner in the header, in About and at the foot of both reports.

## Security

To report a security problem in this tool privately, see [SECURITY.md](SECURITY.md).

## Licence

MIT. See [LICENSE](LICENSE). Copyright (c) 2026 Nexa Core Security.

Microsoft 365 Checklist Reader is made and owned by Nexa Core Security. It is not made, endorsed or supported by Microsoft.

Microsoft 365, Microsoft Entra, Exchange Online and Microsoft Graph are names that belong to Microsoft.
