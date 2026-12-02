# Changelog

All notable changes to this tool are listed here.

## 0.2.0 (unreleased)

No version has been released yet. This is the first version, with the app window. Not yet run against a live tenant.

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
- `Start-M365ChecklistReader.cmd`, a launcher to double-click. It starts PowerShell for one run and changes no setting of the PC. Its console window starts minimised. It uses Windows PowerShell 5.1, and PowerShell 7 only when the Microsoft Graph module is found there alone.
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

- Pester 5 tests, including a scan of the source that fails if anything could change a tenant.
- The scan allows the two sign-out commands in one file and one form only. For the app window it allows text to be put on the clipboard in one file, and never read.
- Tests for the app window: its logic, the contrast of every pair of colours it uses, the names that screen readers use, and access keys that are not used twice on a screen.
- A GitHub Actions workflow that runs the parser check, PSScriptAnalyzer and Pester.
