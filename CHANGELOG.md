# Changelog

All notable changes to this tool are listed here.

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
