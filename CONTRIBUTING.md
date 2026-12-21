# Contributing

Thank you for helping. Please follow these rules. They are there so that the tool stays read-only and says no more than it can show.

## Rules

1. **Read-only.** The tool must never create, change or remove anything in a tenant. Use `Get-` cmdlets and Microsoft Graph GET requests only. A new command, type or method must be added to the lists in `tests/ReadOnlyScan.ps1`, with the reason in the pull request. A change to those lists, or to the scan itself, is reviewed with extra care: the scan is a guard, not a proof. The app window, in `src/M365ChecklistReader/Ui`, follows the same rules, with a short list of additions in the same file. It must call the module's commands and must not reach a tenant in any way of its own.
2. **Honest statuses.** If a script cannot prove something, the status is `Manual`, not `Pass`. A missing permission or licence gives `NotAvailable` with the reason. A check must not crash.
3. **Collection and evaluation stay apart.** Collectors read data into the snapshot. Evaluators are pure functions that read only the snapshot.
4. **No tenant data.** Never commit output from a real tenant. Use made-up data in `tests/fixtures`. Use `example.com`, `example.net` or `example.org` for domains, and `contoso.onmicrosoft.com` or `fabrikam.onmicrosoft.com` for a tenant name.
5. **No secrets.** Do not select, store or print tokens, passwords or application secrets.
6. **CIS numbers.** Do not add or change a CIS reference without a source. The numbers are related references, not a full mapping.
7. **The app window.** Keep logic out of the window code where it can be tested: put it in `UiLogic.ps1` and test it. Every control needs a name that a screen reader can read. Do not show a status by colour alone. Name every colour once, in the palette block of `MainWindow.xaml` and in `Get-UiPalette`, and use it through its brush name. Add each new pair of colours to `Get-UiPalettePair`, so that its contrast is tested. The HTML report draws with the same palette and the same status shapes: give it no colour of its own, and add each new pair it uses to `Get-ReportColourPair`. Give an access key to each new button and box, and do not use a key twice on one screen. The app must not install anything, call the network itself or collect usage data.

## Before you open a pull request

Run the checks:

```powershell
.\tools\Invoke-LocalCheck.ps1
```

Add or update tests for any check you change, with a passing and a failing example.

## Style

- Plain, short sentences in British English.
- Plain ASCII in every file. No long dashes or curly quotes.
- No claims that the tool cannot back up.
- The code must run in Windows PowerShell 5.1 and in PowerShell 7.2 or later.

## Conduct

Everyone who takes part follows the [code of conduct](CODE_OF_CONDUCT.md).

## Security problems

Do not open a public issue for a security problem. See [SECURITY.md](SECURITY.md).
