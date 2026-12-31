# Development notes

This is the history of the work before the first release, moved here from the changelog. It is kept for people who work on the tool. It names faults that were found and fixed along the way, so it reads as a list of problems. The [changelog](../CHANGELOG.md) says what the released tool does.

Where these notes point to a section of the README, that section may since have moved to a file in this folder.

## Which versions of Microsoft's modules were loaded together

Tested on 23 December 2026 in Windows PowerShell 5.1.26100, each pair in a new PowerShell, with `Microsoft.Graph.Authentication` loaded first. The test asks .NET to compile the method of `ExchangeOnlineManagement` that starts the sign-in, `GetPublicClientInstance`. It does not run it. Nobody signed in, so "compiles" does not mean that a sign-in works.

| Microsoft.Graph.Authentication | Exchange 3.9.2 | Exchange 3.10.1 | Exchange 3.11.1 |
| --- | --- | --- | --- |
| 2.35.1 | fails | compiles | fails |
| 2.36.1 | not tested | not tested | fails |
| 2.38.0 | not tested | not tested | fails |
| 2.40.0 | fails | compiles | fails |
| 2.41.1 | fails | compiles | compiles |
| 2.41.2 | fails | compiles | compiles |
| 2.42.0 | fails | compiles | fails |

Each failure was `Method not found`. In PowerShell 7.6.11 two pairs were tested, 2.41.2 and 2.42.0 with 3.11.1, and both compile. No other version was tried.

## Before the first release

Version 0.2.0 was the first release, with the app window. It was run against one live tenant. That read was made on 23 December 2026, with Exchange Online, after all the changes below. No later version has been run against a live tenant. The [changelog](../CHANGELOG.md) lists what changed after 0.2.0. The newest changes are listed first.

### The window and the report in one design language

Nothing here changes what the tool reads, how it signs in or what a check reports.

- The app window was rebuilt on one set of named parts: a light window, white groups with one hairline and a corner of 10, one accent colour, six sizes of type, and a solid shape with a word for each status. The comment at the top of `MainWindow.xaml` lists the parts and ten rules, such as one filled button on a screen and no group inside a group.
- One toolbar on every screen, with the language as a pop-up button and About at its far end. The header bar, the "Read-only" label and the two language pickers are gone.
- Start screen: one centred column. The two actions are two rows of one group, the folder and Options are rows of a second group, and what explains a group is a footnote under it. A value that cannot be used is marked under its row, with no message.
- Running screen: one column with a progress bar that has a length, the step in progress, the steps as a quiet list, and one Cancel button. The sign-in hint and a notice are groups.
- Results screen: a sidebar with the tenant, Summary, All and the six statuses with their counts; the list of checks; the detail of one check. The results open on Summary, with the counts and up to five checks to look at first. In a window narrower than 820 the sidebar becomes one line with a pop-up button. The buttons for the report are in the toolbar, and the line at the foot says where the results are.
- Messages and questions are sheets over the screen, as About is. The default button is at the far end. In the question about stopping a read, the default is to keep reading.
- The HTML report takes its colours and its status shapes from the same place as the window, `Get-UiPalette` and `Get-UiShape`. The second palette and the older shapes are gone. A status is a solid shape beside its word, with no frame round them. A table inside a group has hairlines and no frame of its own, the counts stand side by side with no boxes, and a notice is marked by a shape before its first words in place of a coloured bar. On paper it is still black on white, and there a table keeps its frame.
- The stored English output in `tests/baseline/en` was made again from the two fixtures, with the same helper that the test compares against, `Get-TestBaselineText`. `report.md` is the same byte for byte. In `report.html` the style sheet and the drawn shapes differ, and every word outside them is the same. In `app.txt` the two lines of each check that hold its shape differ, and nothing else.
- The pictures in `docs/images` were drawn again from the window and from the report, with the example data. The folders they show are made up.
- Not checked: a screen reader, real key presses, a dark high-contrast theme, and any display scaling other than 125%.

### After a review of the code before release

This was the project's own review of its code, not a review from outside.

A review of the code found places where a check could pass although the data it rests on was not read, or was read too kindly. A wrong pass is the worst thing this tool can say, so each of these now gives `NotAvailable`, `Manual` or `Warning`. README, "What a check needs before it can pass", lists the rules. On 25 December 2026 we found more such places: see [Limitations](limitations.md#wrong-advice-and-wrong-results-in-versions-020-to-022).

- Check 1: an account that is blocked from signing in no longer counts towards the lower limit of 2. One that still holds the role gives a `Warning`.
- Checks 1 to 4: if the users or the applications could not be read, the role assignments are not read either. Before, every admin was then listed as "not identified in this tenant", which gave a wrong `Fail` on check 1 and a wrong `Warning` on check 3.
- Checks 1 and 2: when the eligible assignments could not be read, the reason is given by its code. Before, every failure was worded as a missing P2 licence.
- Checks 5 and 7: a policy passes only when it leaves out no more than 2 accounts, counted by name and through excluded groups. Unread group members, a condition the tool does not know and a filter for applications each give a `Warning`. The entry for guests in the list of excluded users is read as an exclusion of guests.
- Check 5: a custom authentication strength that allows a single step, or whose methods are not in the snapshot, gives a `Warning`. Before, any strength counted as multi-factor.
- Check 7: the line about the logs says that only interactive sign-ins are read, and says when the read stopped at the item limit.
- Check 11: a broad permission that a single user gave for themselves is listed in its own part and gives a `Warning`. Before, the check said that no broad permission was found.
- Check 12: the read records whether Microsoft Graph returned the setting. `NotAvailable` when it did not, and for an older snapshot with an empty list.
- Check 13: `redirect=` is `Manual`. A very large range, such as `ip4:0.0.0.0/0`, is a `Warning`. An `all` that allows, anywhere in the record, is a `Fail`.
- Check 14: keys in DNS alone no longer pass. Signing must be on in Exchange Online for the domain.
- Check 16: `NotAvailable` when the transport rules could not be read and nothing else was found.
- Check 17: `NotAvailable` when the accounts that bypass auditing could not be read, or when the organisation configuration does not say whether auditing is off. The read fails that step when Exchange Online returns no configuration. A person's or a shared mailbox is never taken for one of Microsoft's own because of its address.
- The example data still gives the same counts. These fixes were tested with the example data and with stand-ins only.

The same review looked at the read-only scan. It found no forbidden call in the source, but it found ways in which one could have slipped past. The scan is now stricter.

- A function of the module is trusted only when it is defined at the top of a file that the module loads. Before, a function defined anywhere, even in code that never runs, made every call to its name pass. A function may not carry the name of a command from outside.
- Every call of `Save-TextFile` is held by a test to four fixed file names in the output folder.
- The arguments of the two sign-ins are held by the syntax tree and by the stand-ins, not by a pattern over the text. `+=`, an index, `Add` and a second name for the same table are all caught.
- In the window code, a property that is set must be on a list, and `Start`, `Stop`, `Close`, `Dispose`, `Clear`, `Activate` and `ShowDialog` may be called only on named values.
- `MainWindow.xaml` is scanned. To pass, one style no longer names a type with `x:Type`. The window looks and works the same.
- The module manifest may hold a fixed list of keys only, and its version must equal the version in the module file.

The snapshot keeps less. No check used these, so they are no longer stored:

- the list of users from Microsoft Entra. Users are still read, to name the holders of roles. The list of all mailboxes is kept, with names and addresses;
- for each sign-in, the user, the IP address, the application and the time. The kind of client, the country and the error code are kept;
- for each user, the registered sign-in methods. Two counts are kept.

A snapshot saved before still evaluates, and gives the same results. README, "Output", now lists what a snapshot keeps and what it does not.

Signing out:

- The tool recorded that it had opened a session only after the sign-in returned. A read that was stopped during a sign-in never reached that line, so a sign-in that then completed could leave a session open until the app was closed. The tool now records that it starts a sign-in when there is no session, and signs out whatever session exists afterwards. Tested with stand-ins only, not with a real sign-in.

The reports:

- Characters that are not shown but change how text is shown are taken out of text from the tenant, in all output: the marks that turn the direction of text round, the zero width space, the soft hyphen and the control characters.
- In the Markdown report a tilde is escaped, and `mailto:` at the start of a word is written `mailto[:]`, so that no viewer makes a link of it.
- `[Microsoft application]` now comes before the name of an application. Square brackets in a name are shown as round ones in that line, so a name cannot imitate the tool's label.
- The four output files are UTF-8 with no byte order mark under both PowerShell versions. Before, Windows PowerShell 5.1 wrote a byte order mark.

Smaller things:

- The tool checks the versions of the two Microsoft modules before it signs in, and says which version it found when one is too old.
- `-TenantId` is compared with the tenant of an open session only when it is an ID. Before, a domain name was compared with an ID, and so never matched.
- The app warns when the output folder is on another computer, such as `\\server\share`, as it does for OneDrive.
- `tools/Invoke-LocalCheck.ps1` no longer ends with "passed" when PSScriptAnalyzer or Pester was skipped. It says "not complete" and names what was skipped. It uses Pester 5 only.
- The README says plainly that the launcher passes `-ExecutionPolicy Bypass`, and what that cannot override.

### The way back to the start screen

- The results screen has a **Back to start** button at the top right, next in the tab order after the summary. Before, the way back was a quiet "Start again" link at the foot. Going back keeps the tenant and the options, reads the line about the remembered tenant again, takes the results out of the window and deletes no file. A second read in the same session works.
- The About sheet opens with the focus on its Close button, with no ring round the title. A screen reader still hears the title and the owner, as the start of the name of that button. F1 and Escape work as before, and the focus goes back to where it was.

### Mail contacts and groups as forwarding targets

A later read placed almost every forwarding target. One was left as "address not resolved", because it was not a mailbox.

- New read: `Get-Recipient`, for mail contacts, mail users, guests, distribution groups, mail-enabled security groups and Microsoft 365 groups. Only names, IDs, addresses and the kind of recipient are kept. The members of a group are not read. The scan holds the command to two exact forms in one file.
- Check 16: a mail contact or a mail user is placed by the address that its mail goes to, and is named as such: "Erin Example (mail contact, erin@example.net)". It counts as outside the business unless that address is on a domain of the tenant.
- Check 16: a group is listed as a group with its address, and counts as inside. The report says that the tool does not read its members, so a member outside the business would not show.
- If this read fails, the rest of the read carries on. The report names the missed part, and such targets stay "not placed", as before. A snapshot from before still evaluates.
- This has been tested with stand-ins only, not yet on a live tenant.

### After the first complete read of a live tenant

In this read the sign-in to Exchange Online worked, so checks 14 and 16 to 18 had real data for the first time. The faults below were all in how that data was reported.

- Check 16: a forwarding target is shown as a name and an address, such as "Dana Example (dana@example.org)". Exchange Online gives some targets as a name, an ID or an older Exchange address. Those are matched to the mailboxes that were read. The older Exchange address is never shown. A target that cannot be matched is said to be not resolved.
- Check 16: a target counts as inside the business only when it is an address on a domain of the tenant, or one of the mailboxes that were read. Before, every target with no address in it counted as inside. Targets that cannot be placed have their own count, and the check is then a `Warning`.
- Check 16: the forwarding mode of an outbound spam policy is said in words.
- Check 17: mailboxes that Microsoft 365 makes for itself, such as the discovery search mailbox, are listed apart and do not cause a `Warning`. The count says how many mailboxes are of each kind. Whether auditing is on for the organisation is a sentence.
- Check 18: settings read "on", "off" or "not set" in place of `True` and `False`. A threshold that was not reported is left out. The "enabled" field of an anti-phishing policy is no longer shown as on or off: Microsoft documents it as reserved for its own use.
- Checks 9 and 11: more permissions count as broad. They include `Directory.AccessAsUser.All`, the shared and whole-mailbox permissions, and the families that manage roles, privileged access and tenant-wide policy.
- The snapshot keeps the display name, alias and Exchange IDs of each mailbox, so that forwarding targets can be matched. A snapshot from before does not hold them, and says so under check 16.
- README: what was seen of the Exchange Online sign-in on one PC, and a first thing to try. The cause is still not known.

### A new look, and whose app it is

Nothing here changes what the tool reads, how it signs in or what a check reports.

- The app window is drawn from one set of named parts: two fonts with Segoe UI to fall back on, one scale of corners, three control heights, line icons with one stroke, hairlines in place of shadows, and short eased motion. When Windows is set to show no animation, the app shows none.
- Start screen: the two actions are two rows of one group, "A live tenant" and "A saved snapshot", each with its button at the end. The folder and Options follow. At 1000 by 680 both buttons, the folder and Options are in view without scrolling.
- The remembered tenant has a strip of its own under "Ready to read", with "Forget" at its end. The long tenant ID no longer wraps in half a card.
- Results screen: the seven tiles are now one filter bar with a large numeral in each segment. The chosen segment is raised, with a border and a bar. The list shows the shape of a status first and its name under the title.
- The header says "by Nexa Core Security" beside the mark. The window icon is the mark.
- New: About, opened with the round i button or F1. It gives the name, the version, "Made and owned by Nexa Core Security", the copyright, the MIT licence and the web address as plain text, and says that the app is not made, endorsed or supported by Microsoft. While it is open, the keys of the screen under it do nothing.
- The HTML report has the same fonts, corners and status shapes, large numerals for the counts, and tables with hairlines. It is still one file with no script and nothing loaded, and still prints in black on white.
- Both reports end with "Made with Microsoft 365 Checklist Reader by Nexa Core Security."
- The border of a button or a box is lighter than before. It still has a contrast of 3 to 1 on every surface it sits on.
- There is no dark theme yet.

### Remembering the tenant

- New in the app: the box "Remember this tenant on this computer" under Options. It is off by default. When it is ticked, a read that got as far as knowing the tenant keeps the tenant ID, its default domain and the name of the account that read it, in one small file under `%LOCALAPPDATA%\M365 Checklist Reader`. No password, token or sign-in is kept. You still sign in each time.
- At the next start the Tenant box is filled from that file, and a line says which tenant was read last, with a "Forget" action. Forgetting, or unticking the box, empties the values in the file. The app deletes nothing.
- The file is checked each time it is read. A file that fails a check is ignored. If the folder cannot be written, the app says so in one line and carries on.
- The account name is not passed to either sign-in.
- `results.json` names the account that made the read, in `signedInAs`. The report and `snapshot.json` already did.
- The command line is not changed. The module commands keep nothing.

### After a second read of a live tenant

In that read the sign-in to Exchange Online ended with "User canceled authentication", although nobody cancelled. The cause is not known. Nothing here is known to fix it.

- The report and the app no longer say that the sign-in was cancelled. They say that it did not finish, that Microsoft's sign-in window reported it as cancelled, and what to try, in order. Older snapshots show the new words too.
- Both sign-ins come at the start of a read, Microsoft Graph and then Exchange Online, before anything is read. The tenant of the Exchange Online session is still checked before anything is read through it.
- New: `-OlderExchangeSignIn`, and the box "Use the older sign-in window for Exchange Online" in the app. It passes `-DisableWAM` to the Exchange Online sign-in when the installed module has that switch. It is something to try. The choice is recorded in the snapshot and shown under "About this read".
- The app shows a lasting notice on the running screen as soon as the sign-in to Exchange Online does not finish, and the same next steps on the results screen. The note about the sign-in window says that there are two sign-ins.
- The account name is no longer passed to the Exchange Online sign-in.
- The report says once when the account that made the read is a Global Administrator. Global Reader is enough for everything except the inbox rules of check 16, as Microsoft documents. We have not tested this.
- "Steps not read" is said once in the run facts. What is out of date has its own line.
- Check 4 lists the cloud-only Global Administrators it counted, and how many sign in on the `onmicrosoft.com` domain.
- Check 7 gives the fact its status rests on first.
- Application table: no full stop inside the brackets after a name, "Consented by ..." in place of a second colon, and no "Last sign-in" column when no sign-in is known. The reason is said once above the table.
- Check 12 knows the built-in policy that Microsoft manages for popular mail applications, under the three spellings of its ID.
- Check 14 says why the signing configuration is missing when Exchange Online was not read.
- A read that fails before anything is written no longer leaves an empty folder. Only a folder that the same run made is removed, and only while it is empty.

### After a review before release

- Exchange Online is read only when its session is for the same tenant as the Microsoft Graph session. Before, a session that was open for another tenant was reused, and its mailboxes could be written into the wrong report. If the tenants differ, or cannot be established, nothing is read from Exchange Online, and the report says so with a next step.
- The Markdown report makes no link out of an address in text from the tenant. `https://` is written as `https[:]//` and `www.` as `www[.]`.
- Names from the tenant are shown as they are. Before, a name such as "Password: reset portal" lost part of its text to the cleaning of secrets. That wider cleaning is now used for error text only, where it also covers an `Authorization` header with `Basic`, and `sig=` and `code=` in an address.
- The run stops when the output folder holds a `report.html` that it would not write, with or without `-Force`. The app shows "Open the report" only when this run wrote the report. Before, a report from an earlier run could be offered beside new results.
- The launcher starts Windows PowerShell and cmd by their full paths. It uses PowerShell 7 only from its usual place under Program Files. When PowerShell cannot run the app, a console that can be seen says so.
- The HTML report carries a Content-Security-Policy that allows its own style sheet and nothing else.
- A next-page link from Microsoft Graph is followed only on the Graph host of the session, and not when its path has a `..` part.
- The read-only scan is stricter. It lists every command by name, checks every type and method the source uses, and holds the Graph request, the DNS lookup and the file commands to one exact form each. It fails when the source uses a command, type or construct that is not on its lists. It is a guard for reviewers, not a proof.
- The example data uses `contoso` and `fabrikam` for made-up tenant names.
- The documents say that DNS lookups go to this computer's DNS server, or the one named, and not through Microsoft's modules.

### After the first read of a live tenant

Faults fixed:

- A failed read no longer puts the raw answer of the service into the report. The report gives the cause in plain words. The service message is kept apart in the snapshot.
- A cancelled sign-in to Exchange Online is reported as cancelled, with what to do, and no longer as "could not be reached".
- Roles, application permissions and user consent policies are named. Where Microsoft Graph gives no name, the report says so and gives a short ID.
- A role held by one of Microsoft's own services is listed apart and is not counted in check 2.
- Permissions are listed once for each resource and are no longer cut off in the middle.
- Two applications with the same name are told apart by the start of their application ID.
- Lists are no longer cut at 25 entries.
- Microsoft's own applications are marked as such, by application ID and not by name. The application that this tool signs in through is named.
- Check 10 no longer calls applications unused when the sign-in activity report is out of date or empty. It is reported as `NotAvailable`, with the reason.
- Check 6 names sign-in methods in plain words and says what the state of the move from the older settings means.
- Checks are shown by number, and statuses in words: "Manual check" and "Not available".

The report:

- The facts of the read at the top: tenant, date and time in UTC, the account that made the read, tool version, options, and steps that were not read.
- The results in one sentence, as in the app window, and a list of what to look at first, with a next step for each failed check and warning.
- A note near the top when part of the read was missed: which part, why, which checks it affects and how to get them.
- One table of applications for checks 9 to 11, with the broadest access and no recent sign-in first. Applications with no permissions are in one line.
- Checks 19 to 24 as one sign-off table.
- A pass on a partly automated check is shown as "Pass: the part the tool can measure", with what is still to confirm beside it. The status values in `results.json` are unchanged.
- The HTML report uses the colours and status shapes of the app window. Rows of the summary link to the checks, and each check links back. It has a print style sheet. It is still one file with no scripts and nothing loaded from outside it.
- Results have new fields: `StatusLabel`, `Finding`, `ToConfirm`, `NextStep`, `ReasonCode` and `Data`. No field was renamed or removed.
- The snapshot records the account that made the read, the DNS server option, a code for each section that could not be read, and more detail on roles, permissions and application sign-ins. Older snapshots still open.
- The app window shows the first 40 evidence lines of a check and says when there are more.

### The tool

- `Invoke-M365ChecklistReader`, which reads a tenant or a saved snapshot and writes the output files.
- A read-only collector for Microsoft Graph, Exchange Online and DNS, which saves one JSON snapshot.
- Offline evaluation of the 24 checks, with one result for each check.
- Statuses `Pass`, `Fail`, `Warning`, `Manual`, `NotAvailable` and `Error`.
- A Markdown report, and an HTML report in one file with nothing loaded from outside it.
- Step names on the information stream of `Invoke-M365ChecklistReader` and `Get-M365ChecklistSnapshot`. They are not shown on the command line unless asked for. The steps come from one list, so that the app can show them before a read starts.
- `-SignOut` on `Invoke-M365ChecklistReader`. When the read ends, fails or is stopped, it signs out of the Microsoft Graph and Exchange Online sessions that the run opened. A session that was open before is left alone. Without `-SignOut` nothing changes.
- `-DnsServer` is checked before sign-in. It must be an IP address or a host name.
- A saved snapshot is loaded before the output folder is made, so a file that is not a snapshot leaves no empty folder behind.

### The app window

- Microsoft 365 Checklist Reader, an app window for people who would rather not type commands. It reads a tenant, or opens a saved snapshot offline, and shows the 24 results.
- `Start-M365ChecklistReader.cmd`, a launcher to double-click. It starts PowerShell for one run and changes no setting of the PC. Its console window starts minimised. It uses Windows PowerShell 5.1, and PowerShell 7 only when the Microsoft Graph module is found there alone. It starts from a folder whose name has brackets, an ampersand, a percent sign or a caret in it, such as `m365-checklist-reader-main (1)`.
- `Show-M365ChecklistReader`, which opens the same window from PowerShell.
- A start screen with the two actions side by side, a line that says whether the PC is ready to read a tenant, and the set-up steps when it is not. The app installs nothing itself.
- A default folder for the report that is not inside OneDrive. If Documents is kept in OneDrive, the app suggests a folder in the user folder and says so.
- Options for the tenant, the days of sign-in logs, the most sign-in entries and the DNS server. A value that cannot be used is marked beside its box before anything is read.
- A running screen that lists the steps, marks each as it finishes, and says when a step could not read everything. Cancel stops the read. Closing the window during a read asks first.
- A results screen with the results in one sentence, tiles that filter the list by status, the checks in groups, and the detail of each check in sections. The detail can be copied.
- Sign-out when a read ends, of the sessions the app opened. The results screen says so.
- Messages in plain words, with a button for the next step where there is one. The technical message is kept under "Technical details", cleaned of anything token-like.
- Its own light colours, each named once. In a high-contrast theme the colours of Windows are used in their place.

### Tests and checks

- Pester 5 tests, including a scan of the source. The scan fails when the source uses a command, type, method or construct that is not on its lists.
- The scan allows the two sign-out commands in one file and one form only. For the app window it allows text to be put on the clipboard in one file, and never read.
- Tests for the app window: its logic, the contrast of every pair of colours it uses, the names that screen readers use, and access keys that are not used twice on a screen.
- Tests for the HTML report: it is well formed, it has no script, no event handler and nothing that loads a file, every link points to a place in the file, text from the tenant is escaped in the application table, and every pair of colours has enough contrast.
- A GitHub Actions workflow that runs the parser check, PSScriptAnalyzer and Pester.
