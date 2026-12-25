# Architecture

How the tool is put together, for someone who wants to read the code or change it. The rules that keep it read-only are in [How read-only is kept](read-only.md).

## The four stages

A run goes through four stages, in this order. Each stage hands one thing to the next.

| Stage | Folder | Takes | Gives |
| --- | --- | --- | --- |
| Collect | `Private/Collect` | A signed-in session | The snapshot |
| Evaluate | `Private/Evaluate` | The snapshot | 24 results |
| Report | `Private/Report` | The snapshot and the results | Markdown and HTML text |
| Save | `Private/Save-TextFile.ps1` | Text | Up to four files in the output folder |

All paths in this page are under `src/M365ChecklistReader`.

- **Collect.** `Connect.ps1` signs in to Microsoft Graph and to Exchange Online. `Graph.ps1`, `Exchange.ps1` and `Dns.ps1` read. Every Microsoft Graph request goes through one function, `Invoke-GraphGetRequest`, with `GET` only. Each read is a step, run by `Invoke-CollectorStep`: a step that fails is recorded with its reason and the run carries on. `Invoke-SessionSignOut.ps1` ends the sessions that the tool opened itself.
- **Evaluate.** One function for each check, in `GroupA.ps1` to `GroupD.ps1` and `Applications.ps1`. An evaluator reads only the snapshot. It never reaches a tenant. So a saved snapshot can be evaluated again later, offline, by a newer version.
- **Report.** `ReportModel.ps1` puts the results in the order and the words of the report. `ReportMarkdown.ps1` and `ReportHtml.ps1` write it out. `ReportText.ps1` cleans and escapes text that came from the tenant.
- **Save.** `Save-TextFile` is the one place where the module writes a file. The four files are `snapshot.json`, `results.json`, `report.md` and `report.html`.

## The snapshot

The snapshot is the only thing that passes from Collect to Evaluate. It is one object, written as JSON, with a schema version. It holds what was read, which steps were not read and why, and the facts of the read. It holds no token, password or secret of the tool's own. One that stands in a name in the tenant can stay in it. [Output and privacy](output-and-privacy.md) lists what it keeps and what it drops.

This split has three uses.

- The checks can be tested with made-up snapshots, in `tests/fixtures`, with no tenant.
- A check cannot make a request of its own, so every request is in one folder.
- A snapshot from an earlier read can be opened again and evaluated with the current checks.

## When a read fails

Each part of the snapshot is a section with a status: `Ok`, `Unavailable` or `Skipped`. A section that is not `Ok` has a reason in the tool's own words and a short code. The words that the service sent are kept apart from them, and no check or report uses those. The check then says `NotAvailable`, `Manual` or `Warning`. A fault in a check itself gives `Error` for that check, and the others go on.

## Where text is cleaned

| Moment | What is done |
| --- | --- |
| Before `snapshot.json` is saved | Two shapes of token are taken out |
| When a check makes a result | The same, and characters that are not shown |
| When a report is written | The same again, then the text is escaped for HTML or Markdown |

A report cleans again because a snapshot may come from someone else. Where trust ends, and what is left over, is in the [threat model](threat-model.md).

## Data files

`Examples/poor-tenant.json` is the made-up tenant that "See an Example" opens. It is the same file as the one in `tests/fixtures`, so that the module folder is complete on its own.

`Data` holds what is not code.

- `Checklist.psd1`: the 24 checks, their groups, their order of importance and their related CIS references.
- `GraphScopes.psd1`: the four Microsoft Graph scopes, each with its reason and the checks that need it.
- `MicrosoftApps.psd1`: application IDs that belong to Microsoft, so that the report can tell Microsoft's applications from others by ID and never by name.
- `Strings/en.json`, `fr.json`, `ar.json`: every sentence of the reports and of the app window. `Private/Strings.ps1` reads them.

## The commands

`Public` holds the commands of the module. [Use the command line](command-line.md) describes them.

- `Invoke-M365ChecklistReader` runs all four stages.
- `Get-M365ChecklistSnapshot` runs Collect only.
- `Test-M365Checklist` runs Evaluate only.
- `ConvertTo-M365ChecklistReport` runs Report only.
- `Get-M365ChecklistDefinition` and `Get-M365ChecklistPermission` return the checklist and the scopes.
- `Show-M365ChecklistReader` opens the app window.

## The app window

`Ui` holds the desktop window. It is a WPF window, drawn from `MainWindow.xaml` and driven by PowerShell.

- `UiWindow.ps1` loads the markup, connects the buttons and shows the screens.
- `UiLogic.ps1` holds the logic that can be tested without a window.
- `UiRun.ps1` runs a read in a second runspace, so that the window stays usable and a read can be stopped. It calls `Invoke-M365ChecklistReader`, as the command line does. The window has no way of its own to reach a tenant.
- `UiMemory.ps1` and `UiSettings.ps1` each write one small file under `%LOCALAPPDATA%`, and only when the person asks.
- `Open-UiLocalPath.ps1` opens the output folder or `report.html`, and nothing else.

`Start-M365ChecklistReader.cmd`, in the top folder, starts PowerShell by its full path and runs `tools/Start-M365ChecklistReaderApp.ps1`, which loads the module and opens the window.

## What the tool depends on

- Windows PowerShell 5.1 or PowerShell 7.2 or later.
- For a read: Microsoft's modules `Microsoft.Graph.Authentication` and `ExchangeOnlineManagement`. The person installs them. The tool does not install or update anything.
- For the window: WPF, which is part of Windows.
- Nothing else. The repository has no package file and bundles no code from others.

For the checks of the code itself, `tools/Invoke-LocalCheck.ps1` uses Pester 5 and PSScriptAnalyzer. They are not needed to run the tool. `tools/Test-ModulePair.ps1` tests two versions of Microsoft's modules together, without a sign-in. See [New versions of Microsoft's two modules](module-versions.md).

## The tests

`tests` holds the Pester tests. [Use the command line](command-line.md) says how to run them.

- `Evaluation.Tests.ps1` and `Checklist.Tests.ps1`: each check, with made-up snapshots.
- `Collector.Tests.ps1`: the reads, against stand-ins for Microsoft Graph, Exchange Online and DNS in `CollectorStubs.ps1`.
- `Report.Tests.ps1`: the reports, compared with the stored output in `tests/baseline`.
- `ReadOnly.Tests.ps1` and `ReadOnlyScan.ps1`: the scan that holds the source to its lists of commands, types and methods.
- `Ui.Tests.ps1`: the window, loaded but not shown.
- `Language.Tests.ps1` and `Translation.Tests.ps1`: the three languages.
- `Syntax.Tests.ps1`: every file parses, and holds plain ASCII where it must.

No test reaches a real tenant.

[Back to the README](../README.md)
