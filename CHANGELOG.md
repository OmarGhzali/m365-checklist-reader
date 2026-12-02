# Changelog

All notable changes to this tool are listed here.

## 0.2.0 (unreleased)

Adds a Windows app window. Not yet run against a live tenant.

### Added

- Microsoft 365 Checklist Reader, an app window for people who would rather not type commands. It reads a tenant, or opens a saved snapshot offline, and shows the 24 results with a status filter.
- `Start-M365ChecklistReader.cmd`, a launcher to double-click. It starts PowerShell for one run and changes no setting of the PC.
- `Show-M365ChecklistReader`, which opens the same window from PowerShell.
- A check for the two Microsoft modules, with the install command to copy. The app installs nothing itself.
- Progress while a tenant is read, with a Cancel button. The read runs off the window's thread.
- Failures shown in plain words, with what to do next. The technical message is kept under "Technical details", cleaned of anything token-like.
- Step names on the information stream of `Invoke-M365ChecklistReader` and `Get-M365ChecklistSnapshot`. They are not shown on the command line unless asked for.
- Tests for the app window, and rules for its code in the read-only scan.

### Changed

- The README starts with a "Use the app" section. The command-line section is now called "Use the command line".
- The read-only scan allows `Write-Information`, which is used for the step names.

## 0.1.0 (unreleased)

First version. Not yet run against a live tenant.

### Added

- `Invoke-M365ChecklistReader`, which reads a tenant or a saved snapshot and writes the output files.
- A read-only collector for Microsoft Graph, Exchange Online and DNS, which saves one JSON snapshot.
- Offline evaluation of the 24 checks, with one result for each check.
- Statuses `Pass`, `Fail`, `Warning`, `Manual`, `NotAvailable` and `Error`.
- A Markdown report, and an HTML report in one file with nothing loaded from outside it.
- Pester 5 tests, including a scan of the source that fails if anything could change a tenant.
- A GitHub Actions workflow that runs the parser check, PSScriptAnalyzer and Pester.
