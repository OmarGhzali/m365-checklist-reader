# Microsoft 365 Checklist Reader

Microsoft 365 Checklist Reader is a read-only tool for Windows. It reads a Microsoft 365 tenant and reports it against the 24-point Microsoft 365 checklist used by Nexa Core Security. It comes as an app with buttons, for people who would rather not type commands, and as a PowerShell module, `M365ChecklistReader`. This repository is called `m365-checklist-reader`. The tool only reads. Nothing in its code asks Microsoft 365 to change anything. [How read-only is kept](docs/read-only.md) says how we test this, and what the test cannot show.

**A passing report does not mean that a tenant is secure.** The checklist is a procedure, not a result. The tool reads settings at one moment. It cannot see everything, and it does not show whether someone has already got in.

Status: version 0.2.3, 31 December 2026. Version 0.2.0 was run against one live tenant. Versions 0.2.1 to 0.2.3 have not been. Nobody from outside Nexa Core Security has reviewed the tool yet. See [Limits in brief](#limits-in-brief). A `Pass` can still be wrong: see [Known gaps](docs/limitations.md#known-gaps).

**You used 0.2.0 to 0.2.2? Do not act on a report from those versions.**

1. Changed something because of one? [Undo that first](docs/limitations.md#if-you-have-already-followed-one-of-them), today. Let no administrator sign out before you have read it.
2. Do not rely on an old `Pass`. If you shared a saved file, look for a token in it today. [What to do](docs/limitations.md#wrong-advice-and-wrong-results-in-versions-020-to-022).
3. Then put 0.2.3 in a new folder and read the same tenant again, if it belongs to your own business. Do not read a client's tenant again for now: go through [the points](docs/limitations.md#a-pass-that-can-be-wrong) by hand. Before you delete the old folder, look for reports of yours in it.
4. 0.2.3 has not read a live tenant. Before you change anything, compare the finding with Microsoft's own page and with [Known gaps](docs/limitations.md#known-gaps).

If you used 0.2.0, also read the [changelog](CHANGELOG.md): check 6 gave unsafe advice.

**New here?** Start the app and choose **See an Example**. It shows a made-up tenant and needs no sign-in. After that, read a test tenant only. If you have none, stop there for now. Do not try it on a client's tenant. There are two ways to use the tool. Both do the same work and write the same files.

- [Use the app](#use-the-app): a window with buttons. No commands to type.
- [Use the command line](#use-the-command-line): PowerShell commands, for people who are used to them.

## Use the app

The app is called Microsoft 365 Checklist Reader. It is made and owned by Nexa Core Security, and says so in its toolbar, on its icon and under **About**. It runs on your own Windows PC. Our code makes no update check and reports no usage data. We have not looked at what Microsoft's modules send to Microsoft. It makes two kinds of connection, both needed to read your tenant. Microsoft's own PowerShell modules connect to Microsoft Graph and Exchange Online. And Windows looks up DNS records for the tenant's own domains, through the DNS server that this computer uses or the one you name in the options. That server sees the names of those domains, and for a domain without a DMARC record the names above it. You can skip the DNS lookups in the options.

The pictures below show the app and the report with the made-up example data in `tests/fixtures`. No real tenant is shown.

![The start screen of the app, with a button to read a tenant and a button to open a saved snapshot](docs/images/app-start.png)

![The summary of the results in the app, with the count for each status and the checks to look at first](docs/images/app-summary.png)

![The results screen of the app, with the sidebar, the list of checks and the detail of one check](docs/images/app-results.png)

![The top of the HTML report, with the results in plain words, the facts of the read and the summary](docs/images/report-top.png)

### What you need

- A Windows 10 or Windows 11 PC. Nothing needs to be installed to open a saved snapshot.
- To read a tenant: two PowerShell modules from Microsoft, and an account in the tenant that may read its settings. The Global Reader role is the one we suggest. It should cover everything except the inbox rules of check 16. Do not use a stronger role for the read because of that. Ask a person who already is an Exchange Administrator to make that one look, with [the commands](docs/limitations.md#look-at-forwarding) in check 16. See [Permissions](#permissions).
- For the first read of a tenant only: an administrator of that tenant, once. See [Step 3](#step-3-before-the-first-read).

### Step 1. Download

1. Open the [Releases page](https://github.com/OmarGhzali/m365-checklist-reader/releases) and download the file `m365-checklist-reader-<version>.zip` of the latest release. To check that the file is the one we published, see [Check your download](docs/check-your-download.md).
2. Find the ZIP file in your Downloads folder. Do not open it yet.
3. Right-click the ZIP file and choose **Properties**.
4. If there is an **Unblock** box at the bottom of the General tab, we advise you to check first that the file is the one we published (point 1). Then tick the box and choose **OK**. Windows marks files that come from the internet. This removes the mark, so Windows may not ask in Step 2. If there is no such box, carry on.
5. Right-click the ZIP file again, choose **Extract All**, and extract it to a folder you can find again, such as Documents.

### Step 2. Start the app

1. Open the extracted folder. Inside it is one more folder, named `m365-checklist-reader-<version>`. Open that one too.
2. Double-click **Start-M365ChecklistReader.cmd**. Windows may show the name without `.cmd` at the end. Its type is "Windows Command Script".
3. The app opens. A second window, named "Microsoft 365 Checklist Reader console", starts minimised on the taskbar. PowerShell runs in it, and the app needs it. Leave it alone. It closes when you close the app.

Windows may ask before it runs the file:

- **"Windows protected your PC"** (Microsoft Defender SmartScreen). Choose **More info**, then **Run anyway**. This appears because the file came from the internet and is not signed by a publisher that Windows knows.
- **"Open File - Security Warning"**. Choose **Open** or **Run**.
- **Smart App Control** (some Windows 11 PCs). This one does not ask, it blocks. Microsoft's [list of file types](https://support.microsoft.com/en-us/topic/smart-app-control-has-blocked-an-app-with-a-dangerous-file-extension-60343058-66f2-4548-b978-e484e13abe89) that it blocks when they come from the internet names `.cmd` and `.ps1`, and this app uses both. Microsoft also says that a single app cannot be let through. If it blocks this app, leave it on and stop here. The pictures above show the app with made-up data. We have not tried the app on a PC where it is on.

Choose **Run anyway**, **Open** or **Run** only if you downloaded the ZIP from this repository yourself. You will not be asked for an administrator password. If you are, stop: the app does not need one.

The launcher starts PowerShell for this one run. It does not change the script setting of your PC or of your account.

Which PowerShell is used: the launcher uses Windows PowerShell 5.1, which is part of Windows. It uses PowerShell 7 only if PowerShell 7 is installed in its usual place, `C:\Program Files\PowerShell\7`, and the Microsoft Graph module is found there and not in Windows PowerShell. The launcher starts each program by its full path and does not search for one. The app says which one it runs in, under **Details** at the foot of the start screen, or in the set-up steps. Install the modules from that same PowerShell.

### Step 3. Before the first read

This step is needed once for each tenant. Skip it to open a saved snapshot. If someone else is the administrator, send them [For the administrator who approves](docs/for-the-administrator.md). It says what they approve, how to limit it to named people and how to remove it.

The app signs in through an application of Microsoft's own, "Microsoft Graph Command Line Tools", and asks it for four read permissions: `Directory.Read.All`, `Policy.Read.All`, `RoleManagement.Read.Directory` and `AuditLog.Read.All`. In a tenant where nobody has approved these yet, an administrator must approve them once, for the whole organisation. An account that holds only the Global Reader role cannot approve them. If you try, Microsoft's sign-in window says that approval is needed and to ask an administrator, and the app says that the account does not have permission.

**Who can approve.** Microsoft's documentation names the Privileged Role Administrator role for any permission, and the Cloud Application Administrator and Application Administrator roles for permissions of this kind. A Global Administrator can approve as well.

**Before you approve, in either way,** look at what the application already has, and write it down. Microsoft says that a new approval for the whole organisation may remove earlier ones for the same application, and a script or a backup of yours may rely on them. [The page for the administrator](docs/for-the-administrator.md#before-you-approve) says where to look. **Two ways to do it:**

1. **At sign-in.** The administrator starts the app once, chooses **Read** and signs in. Microsoft's window lists the four permissions and has a box, "Consent on behalf of your organization". The administrator ticks the box and accepts. Without the tick, the approval counts for that administrator alone. Microsoft documents that the box is shown to a Privileged Role Administrator or a higher role, and not to the two application administrator roles. The read can then finish or be cancelled. Either way the approval stays.
2. **By request.** If the tenant has the admin consent workflow switched on, the person who will make the reads signs in from the app. Microsoft's window then offers to ask for approval. An administrator reviews the request in the Microsoft Entra admin center and approves it.

**After that.** Later reads work with an account that holds only Global Reader, apart from the inbox rules that check 16 uses (see [Permissions](#permissions)). Microsoft documents that people are not asked again once an administrator has approved for the organisation, unless an application asks for something new. The application can read only what the signed-in account may read, so the role still matters.

The approval is a record in the tenant, made by Microsoft's sign-in and not by this tool. It appears in the tool's own list for check 9. An administrator can remove it afterwards, and the next read will then need approval again. None of this has been tried by us on a tenant where nothing was approved before. It is taken from Microsoft's documentation as it stood in December 2026.

### Step 4. Read a tenant, or open a saved snapshot

The start screen is one column. Its first group has two rows, "Read a tenant" and "Open a saved snapshot". Each row ends with its button: **Read** and **Open...**. Two short lines under the group say what the app does with your data, and that the first read of a tenant needs an administrator once. The second group holds the folder the report is saved in, and **Options**. The last line says whether this PC is ready to read a tenant. At the usual window size both buttons, the folder and Options are in view without scrolling.

**Read** signs in and reads the settings. It takes a few minutes.

1. Look at the line at the foot of the column. It says "Ready to read", or "Set-up needed".
2. On a work computer, ask your IT administrator before you install anything. If set-up is needed, a group named "Set-up for reading a tenant" appears under the two buttons, with the command to install each missing module and a **Copy** button beside it. **The commands name exact versions:** `Install-Module Microsoft.Graph.Authentication -RequiredVersion 2.41.2 -Repository PSGallery -Scope CurrentUser` and `Install-Module ExchangeOnlineManagement -RequiredVersion 3.11.1 -Repository PSGallery -Scope CurrentUser`. Do not leave the versions out. The newest on 23 December 2026 were 2.42.0 and 3.11.1, and in Windows PowerShell 5.1 that pair breaks the sign-in to Exchange Online ([Microsoft's issue](https://github.com/microsoftgraph/msgraph-sdk-powershell/issues/3576)). The versions named here were tested by loading, not by a live sign-in. If you have another version already, keep it and add `-Force` to the end of the command. The version named here is then installed beside it, and the app uses it. See [Method not found](docs/exchange-sign-in.md#if-the-message-says-method-not-found). The app does not install anything itself. Open the PowerShell named on the screen from the Start menu, paste each command and press Enter. PowerShell may ask to install the NuGet provider, and may say that the repository PSGallery is untrusted. Answer Yes to both: PSGallery is the PowerShell Gallery, where Microsoft publishes these modules. If PowerShell cannot find the repository PSGallery, type `Register-PSRepository -Default` first. On a work computer, ask your IT administrator before you do. Then choose **Check Again**. If only the Exchange Online module is missing, you can choose **Skip the Mail Checks** in place of installing it.
3. Check "Save the report in". See [Where the report is saved](#where-the-report-is-saved).
4. Open **Options** if you need to. You can skip Exchange Online or the DNS lookups, ask for the older sign-in window for Exchange Online, leave out the HTML report, give a tenant ID, ask the app to remember the tenant, change how many days of sign-in logs and how many sign-in entries are read, and name a DNS server. The words at the end of the "Options" row say which settings differ from the standard ones.
5. Choose **Read**. If a box holds something that cannot be used, the app says so under that box and reads nothing.
6. A sign-in window from Microsoft opens. It can open behind the app. Sign in there. You sign in to Microsoft, not to this app. You type your password in Microsoft's window. The app's own code does not ask for it, read it or store it. There are two sign-ins, one straight after the other: first Microsoft Graph, then Exchange Online. Both come before anything is read, so a sign-in that does not finish is known in the first minute.
7. The app lists the steps and marks each one as it finishes. A step that could not be read says why in a few words. A step that was read only in part can look finished: see [Known gaps](docs/limitations.md#known-gaps). If the sign-in to Exchange Online does not finish, a notice above the steps says so at once. You can let the read finish without the mail checks, or cancel and read again. **Cancel** stops the read. Once a sign-in has finished, the app asks first, so that a sign-in is not thrown away by one key. The question offers **Keep Reading** and **Stop Read**, and Enter keeps reading. If a sign-in window is open, you must close that window yourself.
8. If you close the app during a read, it asks first. If you choose to stop, it stops the read, signs out and closes.

**See an Example,** under the row for a saved snapshot, opens the results of a made-up tenant, so that you can look round before you sign in anywhere. The app says that they are made up, and writes nothing. **Open...** works offline. Nobody signs in and nothing is read from a tenant. The file picker starts in the folder where your reports are kept and shows the snapshot files. Choose a `snapshot.json` file from an earlier output folder. A `results.json` file cannot be opened this way, and the app says so. The app evaluates the snapshot again with the version you have now and shows the results. It writes nothing. If you want a report of what you see, choose **Save a Report...** on the results screen. The report then goes to a new folder, which the Summary names, and the earlier report is left as it was.

### Where the report is saved

The app suggests a new dated folder each time, such as `Documents\M365 Checklist Reader\2026-12-02 1430`.

- If your Documents folder is kept in OneDrive, the app does not use it. It suggests a folder in your user folder, such as `C:\Users\you\M365 Checklist Reader\2026-12-02 1430`, and says so. Files saved in OneDrive are copied to OneDrive, and the report holds details of the tenant.
- **Change...** opens a folder picker. You can also type or paste a folder into the box under it.
- A folder you chose is kept. After a read, the app suggests a new dated folder beside the one you used, not the standard place.
- If you choose a folder inside OneDrive yourself, the app warns you. It does not stop you.
- If you type a folder on another computer, such as `\\server\share\Reports`, the app warns you in the same way. It does not stop you. A network drive with a letter, such as `Z:`, is not known to the app, so it gives no warning for one.
- The app looks only at the OneDrive folders that Windows names. It does not know about other sync or backup programs.
- The folder is made before sign-in. If it cannot be made, the app says so before anything is read.
- The app never replaces a report. If the folder already holds one, choose another folder.

### Step 5. Look at the results

- The results open on **Summary**. The sentence at the top sums up the results, worst first. For example: "9 checks failed, 6 need a look, 1 could not be read and 8 need a person to check."
- Under it are the number of checks for each status, and "Look at these first": up to five checks, in the same order as the report. Choose one to open it.
- The sidebar names the tenant and lists **Summary**, **All** and the six statuses, each with its number of checks. Choose a status to show only those checks. **All** shows every check. A status with no checks is dimmed. In a narrow window the sidebar becomes one line above the list, with the same choices in a pop-up button.
- Each status is shown as words and a shape, not as a colour alone.
- The list shows the checks: under **All**, the ones to look at first and then the four parts of the checklist. Each check has the shape of its status, and its number and status under its title. Choose a check to see what was found, the next step, what a person must still confirm, the evidence, how it is checked, the related CIS reference and any licence note. **Copy**, in the toolbar, copies the detail of that check as text. The status is worded as in the report, so a pass on a partly automated check reads "Pass: the part the tool can measure".
- **Open the Report**, in the toolbar, opens the HTML report in your browser. The report is a file on your PC. After **Open...** there is no report yet, and the button is **Save a Report...**.
- **Open the Folder** shows the files in File Explorer.
- **Copy the Counts**, at the end of the Summary, copies the status of each check and the versions of the app and of PowerShell. It holds no name, domain or ID of the tenant, so you can send it with a question or a fault report. Read it before you send it.
- **Start**, at the top of the sidebar, goes back to the start screen. The report stays saved, and what you chose on the start screen is kept, so you can read again without closing the app. A new folder is suggested for the next report.
- The line at the foot of the window says where the results were saved, or which snapshot was opened.

After a read, the app asks Microsoft's modules to sign out of Microsoft Graph and Exchange Online, and says so at the foot of the Summary. It warns you if that fails. We tested this with stand-ins only. It signs out only of sessions that it opened itself. It also signs out when a read is cancelled or fails. The app asks Microsoft Graph to keep its sign-in inside the app, and not to save it for later. This is meant to leave other PowerShell windows signed in; it has not yet been confirmed with a live sign-in.

**The output holds details of the tenant.** Store it privately. See [Output and privacy](docs/output-and-privacy.md).

A passing report does not mean that a tenant is secure. See [Statuses](#statuses) for what each status means.

### Language

The app and its reports are written in English, in French and in Arabic. The French and the Arabic text use Microsoft's own terms in that language where Microsoft has one. Not all of the French and Arabic has been read by a native speaker yet. Please open an issue if a sentence reads badly or says something else than the English. Names that are read from the tenant, such as the name of a role or of a policy, are shown as Microsoft Graph gives them. In Arabic the window and the HTML report run right to left, and addresses, IDs and names of permissions stay left to right.

When more than one language is there, the toolbar has a **Language** pop-up button on every screen, with each language under its own name. Choosing one changes the whole window at once, results that are open included, and the next report is written in that language. A report that is already written, and a read that is already going, keep their language. While a message or the About sheet is open, the language cannot be changed. The first time, the app starts in the display language of Windows when that is one of its languages, and in English otherwise. With one language to choose from, the button is not shown.

The choice is kept in one small file, `settings.json`, in the folder `M365 Checklist Reader` under `%LOCALAPPDATA%`. It holds the code of the language and nothing else. Delete the file to go back to the language of Windows. See [The language you chose](docs/output-and-privacy.md#the-language-you-chose).

On the command line, `-Language` chooses the language of the reports. See [the command line](docs/command-line.md).

### Keyboard and display

- Every control can be reached with the Tab key. Hold Alt to see the underlined letter of each button and box, then press that letter.
- Enter starts **Read** on the start screen. During a read, Escape asks to stop it. If a message is open, Escape closes the message first, and the read carries on. Before any sign-in has finished there is nothing to lose, so Escape stops the read at once.
- A message or a question is a sheet over the screen. Enter chooses its main button and Escape closes it. In the question about stopping a read, the main button is **Keep Reading**.
- F1, or the round **i** button at the end of the toolbar, opens **About**. It names the app, its version, its owner, the copyright and the licence, and gives the web address of Nexa Core Security as text to read. The app opens nothing on the web. Escape or **Close** closes it. While it is open, the keys of the screen under it do nothing, and a read that is going carries on.
- On the results screen, Tab moves between the sidebar, the toolbar, the list and the detail, and the access key of "Checks" moves to the sidebar. In the sidebar and in the list, the arrow keys move between the rows. In the list, typing a number jumps to that check.
- When a message appears, the keyboard focus moves to it. When it is closed, the focus goes back.
- The app has its own light colours. In a high-contrast theme it uses the colours of Windows in their place. It follows the display scaling of Windows. The window can be resized, down to 640 by 540: in a narrow window, the sidebar of the results becomes one line above the list. A control answers the pointer with a short fade, and a screen fades in. When Windows is set to show no animation, the app shows none. There is no dark theme yet. See [Limitations](docs/limitations.md#limitations) for what has not been tested yet.

### If the app does not start

- **Nothing happens, or a window flashes and closes.** Extract the ZIP first. The app cannot run from inside the ZIP file.
- **"The file tools\Start-M365ChecklistReaderApp.ps1 was not found."** The launcher was moved out of its folder. Keep all the extracted files together.
- **A message says that scripts are blocked by policy.** The launcher starts PowerShell with `-ExecutionPolicy Bypass`, for that one run only. This lets the app's own scripts run on a PC where scripts are off by default, which is the usual state of Windows. It changes no setting of the computer or of your account. It cannot override a policy that your organisation set through Group Policy, or a rule of App Control or AppLocker. If you see this message, one of those is in force. Ask your IT administrator, and do not try to work round it.
- **The app says that a module is missing after you installed it.** Install the module from the PowerShell that the app names. Modules installed in PowerShell 7 are not seen by Windows PowerShell, and the other way round.
- **Nothing happens, and the folder has an unusual name.** With square brackets in the name, a message says what to do. Windows also changes some folder names before the launcher starts, so the launcher cannot put this right. A name with a word between two percent signs, such as `%TEMP%`, is one. Move the extracted folder to a place with a plain name, such as `C:\Tools\m365-checklist-reader`. Names with spaces, brackets, `&`, `^`, `!`, `'`, `,`, `;`, `=` or a single `%` were tested and work.
- **A message names "ConstrainedLanguage", or says that a type or a method is not allowed.** Some organisations lock PowerShell down with App Control or AppLocker. PowerShell then runs in a mode called Constrained Language, in which only a short list of types may be used. The app draws its window with types that are not on that list, so it cannot run there. To see the mode, open PowerShell and type `$ExecutionContext.SessionState.LanguageMode`. If the answer is `ConstrainedLanguage`, ask your IT administrator. Do not try to work round it. We have not tried the app on such a PC.
- **`Install-Module` fails with a message about a connection or a secure channel.** The PowerShell Gallery needs TLS 1.2 or later. An older Windows PowerShell may not use it by default. Microsoft gives this command, which lasts for the open window only: `[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12`. Type it, then run the install command again.
- **A console window says "Microsoft 365 Checklist Reader could not start".** PowerShell could not run the app, and the app could not show a message box. The reason is in the other console window, which is minimised on the taskbar.
- **Anything else.** A message box says why, and the console window stays open with the same message. Find it on the taskbar. Copy the message when you report the problem. See [Getting help and reporting a fault](#getting-help-and-reporting-a-fault).

### If the sign-in to Exchange Online does not finish

The read carries on without Exchange Online. Checks 16 to 18 are then `NotAvailable`, and check 14 looks at DNS only. The app says so in a notice above the steps. What was seen on one PC, and four things to try, are in [If the sign-in to Exchange Online does not finish](docs/exchange-sign-in.md).

### Starting the app from PowerShell

```powershell
Import-Module .\src\M365ChecklistReader\M365ChecklistReader.psd1
Show-M365ChecklistReader
```

This opens the same window, in the PowerShell you typed the commands in.

On Windows, PowerShell does not run scripts by default. If `Import-Module` fails with "running scripts is disabled on this system", allow scripts for the current window only, then try again:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy RemoteSigned
```

This lasts until you close the window. It does not change the setting for the computer. If the files were downloaded as a ZIP, also run `Get-ChildItem -Recurse | Unblock-File` in the extracted folder of the tool, and nowhere else.

## Use the command line

```powershell
Import-Module .\src\M365ChecklistReader\M365ChecklistReader.psd1
Invoke-M365ChecklistReader -OutputPath .\output\example -Html
```

`.\output` is inside the folder of the tool. For a real tenant, name a folder outside it: if you delete the old version later, everything inside it goes too. Every parameter, the other commands, the output files and the tests are in [Use the command line](docs/command-line.md).

## What it does

- Reads the tenant through Microsoft Graph, Exchange Online and public DNS.
- From Exchange Online it reads the accepted domains, the mailboxes, the inbox rules of each mailbox, the transport rules, the outbound spam policies, the mailbox auditing settings, the DKIM signing settings, and the anti-phishing and Safe Links policies. It also reads the mail contacts, mail users and groups, but only what is needed to name a forwarding target: names, IDs, addresses and the kind of recipient. It does not read who is in these mail groups. Through Microsoft Graph it does read the members of groups that hold an admin role or are left out of a policy.
- Saves what it read as one JSON file, the snapshot.
- Evaluates the snapshot against the 24 checks. This step works offline, so a saved snapshot can be evaluated again later.
- Writes one result for each check, as JSON, as a Markdown report and, if asked, as one HTML file.

## What it does not do

- It keeps nothing between runs, unless you tick "Remember this tenant on this computer" in the app. It then keeps the tenant ID, its default domain and the account name in one small file, and never a password or a token. See [Remembering the tenant](docs/output-and-privacy.md#remembering-the-tenant). The app also keeps the language you choose for its window, once there is more than one to choose from.
- Nothing in its code asks Microsoft 365 to change anything. See [How read-only is kept](docs/read-only.md#how-read-only-is-kept).
- It does not fix findings.
- It does not check the backup. Checks 19 to 24 are about a system outside the tenant, so they are always reported as `Manual`.
- It does not replace a person. Many checks need a decision that a script cannot make, such as whether someone should still hold an admin role.
- It does not cover the whole CIS benchmark. See [Relation to CIS](docs/limitations.md#relation-to-cis).

## Statuses

Each check gets exactly one status.

| Status | Meaning |
| --- | --- |
| `Pass` | The part the tool can measure meets the check. The detail says what a person must still confirm. |
| `Fail` | The tool found a setting that does not meet the check. |
| `Warning` | The tool found something that needs a person to look at it. |
| `Manual` | The tool cannot prove this. A person must check it. Any facts the tool could read are listed. |
| `NotAvailable` | The data could not be read, for example because of a missing permission or licence, or a skipped step. The reason is given. |
| `Error` | The check could not be evaluated because of a fault in the tool. The report says to tell the person who ran the tool. If that is you, see [Getting help and reporting a fault](#getting-help-and-reporting-a-fault). |

These are the values in `results.json`. The reports and the app window show them in words: `Manual` is shown as "Manual check" and `NotAvailable` as "Not available". A `Pass` on a partly automated check is shown as "Pass: the part the tool can measure", with what a person must still confirm beside it.

## The 24 checks

**The titles are goals, not steps.** Do not act on a title alone. The report says what to test, ask or save first. "Automated" means the tool can give `Pass` or `Fail`. "Partly automated" means the tool reads facts and may warn, but a person decides. "Manual" means the tool reads nothing.

| Check | Title | How it is checked | Data source | Related CIS reference |
| --- | --- | --- | --- | --- |
| A1 | Everyone with full admin rights is listed, and cut to the people who should hold them. | Partly automated. Counts Global Administrators. Passes for 2 to 4 users, of whom at least 2 can sign in, and never when a group holds the role. | Graph: role assignments | CIS 1.1.3 |
| A2 | Every other admin role is listed and cut to need. | Partly automated. Lists roles. Never passes. | Graph: role assignments | |
| A3 | Standing access held by an IT provider or reseller is listed, and removed where unjustified. | Partly automated. Looks for signs of provider access. Never passes. | Graph: cross-tenant partners, role assignments | |
| A4 | An emergency account is created and handed to the business. | Partly automated. Inferred only. Never passes. | Graph: role assignments, Conditional Access | CIS 1.1.2 |
| A5 | Multi-factor sign-in is required for everyone. | Automated | Graph: security defaults, Conditional Access | CIS 5.2.2 |
| A6 | Text-message codes are off, and an authenticator app or passkey is on. | Automated. If security defaults are on, leave every method on: the tool then does not ask you to switch one off. | Graph: authentication methods policy | CIS 5.2.3 |
| A7 | Older sign-in methods that skip multi-factor are blocked. | Automated | Graph: security defaults, Conditional Access, sign-in logs | CIS 5.2.2.3 |
| A8 | Sign-in logs are read for the period the licence covers. | Partly automated. Gives a summary. Never passes. | Graph: sign-in logs | |
| B9 | Every registered application is listed with its permissions. | Partly automated. Lists applications. Never passes. | Graph: applications, service principals, grants | CIS 5.1.5 (related section) |
| B10 | Unused applications are removed. | Partly automated. Warns about applications with no recent sign-in. | Graph: application sign-in activity (beta) | CIS 5.1.5 (related section) |
| B11 | Permissions are cut to what each app uses. | Partly automated. Warns about broad permissions, for all users or for single users. Never passes. | Graph: application permissions, grants | CIS 5.1.5 (related section) |
| B12 | User consent to new apps is restricted. | Automated | Graph: authorization policy | CIS 5.1.5 (related section) |
| C13 | The domain lists which servers may send its mail (SPF). | Automated. A mistake in the record is a `Fail`. A record that hands the decision to another domain is `Manual`. | DNS | |
| C14 | Outgoing mail is signed (DKIM). | Automated. Passes only when both keys are in DNS and usable, and Exchange Online says that signing is on. | DNS, Exchange Online | |
| C15 | Fake email in the business's name is rejected, switched on in stages (DMARC). | Automated. Passes only for `p=reject`, for subdomains too. A subdomain without a record is judged by the main domain's. | DNS | |
| C16 | Every forwarding rule on every mailbox is listed, and suspicious ones are removed. | Partly automated. Lists forwarding. Never passes, because hidden rules are not read. | Exchange Online | CIS 6.2.1 |
| C17 | A record is kept of who opens each mailbox. | Automated | Exchange Online | CIS 6.1 |
| C18 | Anti-phishing and link protection are reviewed. | Partly automated. Lists settings. Never passes. | Exchange Online | CIS 2.1 |
| D19 | Every mailbox is copied every 15 minutes to locked storage outside Microsoft. | Manual | None | |
| D20 | The storage account is in the business's name, and its country is written in the scope. | Manual | None | |
| D21 | The time that copies are kept is set, and the key that writes them cannot read or delete them. | Manual | None | |
| D22 | SharePoint and OneDrive are covered the same way. | Manual | None | |
| D23 | A daily signal and any failures are sent to an address outside Microsoft 365. | Manual | None | |
| D24 | One mailbox is restored with the business, and the date is recorded. | Manual | None | |

Check 4 can only be inferred. The tool looks for a cloud-only Global Administrator that is excluded from the Conditional Access policies that require multi-factor sign-in. That pattern suggests an emergency account. It does not prove that one exists, that it is stored safely, or that it has been handed to the business.

A check should not pass on data that was not read. In 0.2.0 to 0.2.2, checks 1, 5, 6, 7, 10, 16 and 17 could. The rules are in [What a check needs before it can pass](docs/limitations.md#what-a-check-needs-before-it-can-pass).

## Permissions

The tool signs in as you, with delegated permissions. It asks Microsoft Graph for these four scopes. All are read scopes. A test fails if a scope that is not a read scope is added.

| Scope | Why it is needed | Checks |
| --- | --- | --- |
| `Directory.Read.All` | Read the organisation, verified domains, users, groups, app registrations, service principals and permission grants. | A1 to A4, B9 to B11, C13 to C15 |
| `Policy.Read.All` | Read security defaults, Conditional Access policies, the authentication methods policy, the authorization policy, the admin consent request policy and cross-tenant partner settings. | A3 to A7, B12 |
| `RoleManagement.Read.Directory` | Read admin role definitions, active role assignments and eligible role assignments. | A1 to A4 |
| `AuditLog.Read.All` | Read sign-in logs, the authentication method registration report and application sign-in activity. | A6 to A8, B10 |

A scope is not enough on its own. The account that signs in must also hold a role that can read the data. The Global Reader role is the one we suggest. Do not use a Global Administrator account to run the tool if you can avoid it. When the account that made the read holds Global Administrator, the report says so once, under "About this read" and on check 1.

For Exchange Online, the tool uses whatever the signed-in account may do. It calls `Get-` cmdlets only. Global Reader should be enough for most of them, but Microsoft documents that it [is not enough for inbox rules](https://learn.microsoft.com/en-us/powershell/module/exchangepowershell/get-inboxrule), which check 16 uses. We have not tested this. If a read is refused, the check is `NotAvailable` with the reason, unless something else already decides the result. In check 16 any forwarding that was found does that: see [Known gaps](docs/limitations.md#known-gaps). An empty answer for the inbox rules proves nothing, and the report says so. A stronger role does not solve this, because the tool never asks for hidden rules. After each read, a person who already is an [Exchange Administrator](https://learn.microsoft.com/en-us/exchange/permissions-exo/permissions-exo), or a Global Administrator if there is no other, runs [the commands](docs/limitations.md#look-at-forwarding) in check 16. They only read. Do not give anybody a new role just for this.

Two things to know about sign-in:

- The first time these scopes are used in a tenant, an administrator must approve them. [Step 3](#step-3-before-the-first-read) says who can, and how. Microsoft Entra then records a permission grant for the application "Microsoft Graph Command Line Tools". Sign-in makes that record, not the tool. The grant will appear in the tool's own list for check 9. To remove it afterwards, follow [How to remove it](docs/for-the-administrator.md#how-to-remove-it). Do not delete the application, and do not remove permissions that were there before.
- If you are already connected to Microsoft Graph or Exchange Online in the same PowerShell session, the tool uses that session and does not sign in again. If that session holds scopes that may allow more than reading, the tool warns you. It still sends read requests only. The tool never signs out of a session that it did not open.

Some data also depends on the licence of the tenant. See [Licences](docs/limitations.md#licences).

## Other tools, and when to use them instead

These four tools check more than this one does. If you are at ease with PowerShell or with Microsoft's admin portals, start with one of them. We have not run them side by side. What we say here comes from their own pages.

- **[Microsoft Secure Score](https://learn.microsoft.com/en-us/defender-xdr/microsoft-secure-score)** is in the Microsoft Defender portal, so there is nothing to install. It follows your score over time and compares it with similar organisations. Use it if you want Microsoft's own list of what to do next.
- **[ScubaGear](https://github.com/cisagov/ScubaGear)** comes from CISA, a United States government agency, and checks a tenant against CISA's published baselines. It also covers Teams, SharePoint, Power Platform and Power BI, and can show what changed between two runs. It has an app of its own, which can run the assessment and show the report. Use it if you want those services checked, or a published standard to answer to.
- **[M365-Assess](https://github.com/Galvnyz/M365-Assess)** is the closest to this tool, and it covers much more: 333 checks on 25 December 2026, with Teams, SharePoint, Intune and Power BI among them. It can look for signs of a break-in if you ask for that, and it makes a summary for a client. It does not change settings, its Microsoft Graph permissions are for reading only, and it sends no usage data. It runs in PowerShell 7.6 or later, with more modules to install and more permissions to approve. Use it if you are at ease with a console and want the fuller picture.
- **[Maester](https://maester.dev)** is a framework for tests. You can add your own, run them in a pipeline and send the results by email, Teams or Slack. Use it if you look after a tenant over time, or after several. It sends usage data unless you [switch that off](https://maester.dev/docs/faq). For now that includes the ID of the tenant. It does not include test results or what is in the tenant.

This tool is for a smaller need: one look at a small business, with a report in plain sentences in English, French or Arabic. It has an app for the whole run, four read permissions in Microsoft Graph, and six questions about the backup for a person to answer. It has been run against one live tenant, and nobody from outside Nexa Core Security has reviewed it. You can use it beside any of the four.

## Limits in brief

- It has been run against one live tenant only. Expect faults.
- No outside practitioner has reviewed it yet. That review is on the [roadmap](ROADMAP.md).
- A report is one moment. Settings can change the next minute.
- The tool reads settings. It does not show whether someone has already got in.
- Checks 19 to 24, about the backup, are not read at all. A person confirms them.
- Several checks never pass by themselves, because a person must decide. They are marked in the table above.
- The app has a light theme only, needs Windows, and has not been tested with a screen reader, in a real high-contrast theme, at 200% display scaling or in PowerShell 7.
- The first read of a tenant needs an administrator once. That part is written from Microsoft's documentation and has not been tried by us.
- The sign-in to Exchange Online has failed on one PC for a reason that is not known.

Our list, check by check, is in [Limitations](docs/limitations.md#limitations).

## More to read

- [Use the command line](docs/command-line.md): parameters, other commands, output files, fields of a result, tests.
- [Output and privacy](docs/output-and-privacy.md): what the reports hold, what the snapshot keeps and does not keep, how text from the tenant is cleaned, and remembering the tenant.
- [How read-only is kept](docs/read-only.md): the rules that the source is held to, and the scan that checks them.
- [Check your download](docs/check-your-download.md): the SHA-256 of the ZIP and the signature of the release.
- [Limitations](docs/limitations.md): the limits that we know, what a check needs before it can pass, licences, and the relation to CIS.
- [If the sign-in to Exchange Online does not finish](docs/exchange-sign-in.md).
- [Architecture](docs/architecture.md): the four stages of a run, the snapshot, the folders and the tests.
- [Threat model](docs/threat-model.md): what could go wrong with the tool, what it does about it, and what is left to you. The [review guide](docs/review-guide.md) is for someone who checks the code.
- [Roadmap](ROADMAP.md): what is planned, with dates, and what is not planned.
- [Development notes](docs/development-notes.md): how the tool got to this version.

## Getting help and reporting a fault

The tool is given as it is, with no support promise. Faults are still worth reporting, and we read every report. We do not promise a date for a correction.
- **Where, except for a wrong `Pass` (see below):** open an issue at <https://github.com/OmarGhzali/m365-checklist-reader/issues>. Issues are public.
- **You finished a read, stopped halfway, or only opened the example:** the [tester feedback form](https://github.com/OmarGhzali/m365-checklist-reader/issues/new?template=feedback.yml) takes about two minutes. "Finished, nothing unclear" is a useful answer. You can write in English, French or Arabic.
- **A check says `Pass` and should not, or a security problem:** do not open an issue. [Write in private](https://github.com/OmarGhzali/m365-checklist-reader/security/advisories/new). See [SECURITY.md](SECURITY.md). By email you need no GitHub account. Until we answer, do not rely on that `Pass`: go by what Microsoft's own page shows. Have you seen a forwarding that nobody can explain? It can be a break-in, so do not wait for us: call your IT provider or Microsoft partner today, do not block your only administrator, and follow [these steps](https://www.nexa-coresolutions.com/en/writing/is-microsoft-365-secure#alone). An administrator or an application that nobody knows? Delete nothing, and [read this first](docs/limitations.md#nobody-knows-it). Is it under [Known gaps](docs/limitations.md#known-gaps) already? Then you need not report it.
- **You want to change something in the code:** see [CONTRIBUTING.md](CONTRIBUTING.md).
- **How we behave here:** see the [code of conduct](CODE_OF_CONDUCT.md).
- **What to say:** what you did, what you expected, what happened, the version from **About**, and which PowerShell the app ran in. In the app, a message has **Technical details**, which you can copy.
- **What to leave out:** anything that names your tenant or a person. That means the tenant name and ID, domain names, account names and email addresses, names of applications of your own, and every output file: `snapshot.json`, `results.json`, `report.md` and `report.html`. Do not attach a picture of the results screen of a real tenant. Never send a password, a code or a token. The tool never asks for one.
- **If a report shows `Error` for a check** and someone else ran the tool for you, tell that person. They can report it here.

If you can reproduce the fault with the made-up data in `tests/fixtures`, say so. That is the quickest report to act on.

## Security

To report a security problem in this tool privately, see [SECURITY.md](SECURITY.md).

## Licence

MIT. See [LICENSE](LICENSE). Copyright (c) 2026 Nexa Core Security.

Microsoft 365 Checklist Reader is made and owned by Nexa Core Security. It is not made, endorsed or supported by Microsoft. Microsoft 365, Microsoft Entra, Exchange Online and Microsoft Graph are names that belong to Microsoft.
