# Use the command line

On Windows, PowerShell does not run scripts by default. If `Import-Module` fails with "running scripts is disabled on this system", allow scripts for the current window only, then try again:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy RemoteSigned
```

This lasts until you close the window. It does not change the setting for the computer. If the files were downloaded as a ZIP, also run `Get-ChildItem -Recurse | Unblock-File` in the extracted folder of the tool, and nowhere else.

```powershell
Import-Module .\src\M365ChecklistReader\M365ChecklistReader.psd1

# Read a tenant and write the output files.
Invoke-M365ChecklistReader -OutputPath .\output\example

# The same, with an HTML report, without Exchange Online.
Invoke-M365ChecklistReader -OutputPath .\output\example -Html -SkipExchange

# Evaluate a saved snapshot again. No sign-in, no network.
Invoke-M365ChecklistReader -OutputPath .\output\again -SnapshotPath .\output\example\snapshot.json -Html

# Look at a saved snapshot and write nothing. The results come back as one object.
$document = Invoke-M365ChecklistReader -SnapshotPath .\output\example\snapshot.json -NoFiles
$document.results | Format-Table Number, Status, Title
```

`.\output` is inside the folder of the tool. For a real tenant, name a folder outside it: if you delete the old version later, everything inside it goes too.

| Parameter | Meaning |
| --- | --- |
| `-OutputPath` | Folder to write to. Created if it does not exist. Required, except with `-NoFiles`. |
| `-SnapshotPath` | A saved `snapshot.json` to evaluate. Nothing is read from a tenant. A `results.json` is refused, with a message that says to choose the snapshot. |
| `-NoFiles` | With `-SnapshotPath` only, and without `-OutputPath`. Evaluate the snapshot and return the results as one object, the same as the content of `results.json`. No file and no folder is written. The app uses this to show a saved snapshot. |
| `-SkipExchange` | Do not connect to Exchange Online. Checks 16 to 18 become `NotAvailable`. |
| `-OlderExchangeSignIn` | Ask the ExchangeOnlineManagement module for its older sign-in window, by its `-DisableWAM` switch. Something to try when the Exchange Online sign-in window closes by itself. It is not known to help. A module without that switch signs in as usual, and a warning says so. The choice is shown under "About this read". |
| `-SkipDns` | Do not make DNS lookups. Checks 13 to 15 become `NotAvailable`. |
| `-TenantId` | The tenant to sign in to: its ID or one of its domain names. If a Microsoft Graph session is open already, the tool compares its tenant with an ID that you give, and stops when they differ. It cannot compare a domain name, and says so. |
| `-SignInLogDays` | Days of sign-in logs to read, 1 to 30. Default 30. The licence may keep fewer. |
| `-MaxSignIns` | Stop reading sign-in logs after about this many entries. Default 5000. |
| `-DnsServer` | A DNS server to ask, in place of the one this computer uses. An IP address or a host name. Anything else is refused before sign-in. |
| `-Html` | Also write `report.html`. |
| `-Force` | Replace output files that already exist. A file that this run would not write, such as an older `report.html` when `-Html` is not given, is never replaced or removed: the run stops and asks for another folder. |
| `-Language` | The language of the reports and of the words in `results.json`: `en`, `fr` or `ar`. Default `en`. The French and the Arabic text have not yet been reviewed by a second native reader. The app window has its own choice of language and passes it to this parameter. The snapshot is the same in every language, so a saved snapshot can be evaluated again in another one. |
| `-PassThru` | Return the results as objects. |
| `-SignOut` | When the read ends, sign out of the Microsoft Graph and Exchange Online sessions that this run opened. A session that was open before is left alone. The app always does this. |

Other commands:

| Command | Purpose |
| --- | --- |
| `Get-M365ChecklistSnapshot` | Read a tenant and return the snapshot object. |
| `Test-M365Checklist -Snapshot <object>` | Evaluate a snapshot. Offline. Takes `-Language`. |
| `ConvertTo-M365ChecklistReport` | Turn results into Markdown or HTML text. Takes `-Language`. |
| `Get-M365ChecklistDefinition` | List the 24 checks. |
| `Get-M365ChecklistPermission` | List the Microsoft Graph scopes and why each is needed. |
| `Show-M365ChecklistReader` | Open the app window. Windows only. |

While it works, the tool writes the name of each step to the information stream. Add `-InformationAction Continue` to see the steps, or `-Verbose` as before. The app window reads the same messages to show progress.

Without `-SignOut`, the tool leaves you signed in, as it did before. When you have finished, close the sessions yourself:

```powershell
Disconnect-MgGraph
Disconnect-ExchangeOnline -Confirm:$false
```

## Prerequisites

- Windows PowerShell 5.1, or PowerShell 7.2 or later. The app launcher uses Windows PowerShell 5.1 unless the Microsoft Graph module is found only in a PowerShell 7 that is installed in its usual place.
- To read a live tenant: the `Microsoft.Graph.Authentication` module, version 2.37.0 or later. From 23 February 2027, Microsoft no longer lets an older one sign in through a browser.
- For checks 16 to 18: the `ExchangeOnlineManagement` module, version 3.10.1 or later. Microsoft asks for that from 31 March 2027.
- The tool checks both versions before it signs in. With an older Microsoft Graph module it stops and says which version it found. With an older Exchange Online module it reads the rest and reports the mail checks as not read, with the reason.
- For checks 13 to 15: Windows, because the tool uses `Resolve-DnsName`.
- To evaluate a saved snapshot: nothing else. No modules, no sign-in, no network.

The tool does not install anything. Install the modules yourself if you need them:

```powershell
Install-Module Microsoft.Graph.Authentication -RequiredVersion 2.41.2 -Repository PSGallery -Scope CurrentUser
Install-Module ExchangeOnlineManagement -RequiredVersion 3.11.1 -Repository PSGallery -Scope CurrentUser
```

PowerShell may say that the repository PSGallery is untrusted. Answer Yes: it is the PowerShell Gallery, where Microsoft publishes these modules. If PowerShell cannot find the repository PSGallery, type `Register-PSRepository -Default` first. On a work computer, ask your IT administrator before you do.

Use these exact versions in Windows PowerShell 5.1. They were tested by loading, not by a live sign-in. The newest Microsoft Graph module on 23 December 2026, 2.42.0, breaks the sign-in to Exchange Online there. See [Method not found](exchange-sign-in.md#if-the-message-says-method-not-found).

If another version is installed already, add `-Force`: without it, the command stops with an error. The version is then installed beside it, and nothing is removed. The tool loads these versions when they are installed, unless the PowerShell window has loaded another one already. With versions that nobody has tried, it says so in a warning and goes on.

## Output

| File | Content |
| --- | --- |
| `snapshot.json` | The raw data that was read. Not written when `-SnapshotPath` is used. |
| `results.json` | One result for each of the 24 checks. `language` names the language of its words. Each result has `Messages`: for every sentence, the ID of the message and the values put into it, so that the same result can be worded in another language. Statuses, IDs and field names are the same in every language. A file from an older version has neither, and still opens. |
| `report.md` | A readable report. |
| `report.html` | The same report as one HTML file, with no scripts and nothing loaded from outside the file. Written with `-Html`. |

Each file is UTF-8 with no byte order mark, under Windows PowerShell 5.1 and under PowerShell 7 alike. Before, Windows PowerShell 5.1 put a byte order mark at the start. If you open a file in a program that guesses the encoding, and a name with an accent looks wrong, tell the program that the file is UTF-8.

What the reports hold, what the snapshot keeps and how text from the tenant is cleaned: see [Output and privacy](output-and-privacy.md).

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

## Tests

```powershell
.\tools\Invoke-LocalCheck.ps1
```

This parses every PowerShell file, runs PSScriptAnalyzer if it is installed, and runs the tests if Pester 5 is installed. The tests are written for Pester 5, and another major version is not used. The last line says `Result: passed.` only when all three parts ran and passed. When a part was skipped it says `Result: not complete.` and names the part. The exit code is then still 0, so that a PC without Pester is not a failure. With `-Strict` a missing part is a failure, and the exit code is 1. The tests never need a tenant. They cover:

- every automated check, with a passing and a failing example;
- one result, and only one, for each of the 24 checks;
- the read-only scan of the source;
- output files with no token-like strings;
- the collector, run against stand-ins that record every call;
- signing out: only when the tool connected, and never when a session was open already;
- the app window: its logic, the names that screen readers use, the contrast of every pair of colours it uses, access keys that are not used twice on a screen, and opening a saved snapshot through the window code;
- the look of the app and of the report: the named fonts, corners and lengths of motion, no motion when Windows shows none, and the owner in the toolbar, in About and at the foot of both reports.

[Back to the README](../README.md)
