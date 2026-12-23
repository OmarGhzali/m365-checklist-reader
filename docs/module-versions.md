# New versions of Microsoft's two modules

For the person who looks after this tool. A read needs `Microsoft.Graph.Authentication` and `ExchangeOnlineManagement` in one PowerShell, and some versions do not work together. [Method not found](exchange-sign-in.md#if-the-message-says-method-not-found) says what a person sees then.

## Test a pair

```powershell
.\tools\Test-ModulePair.ps1 -GraphVersion 2.42.0 -ExchangeVersion 3.11.1
```

Run it in Windows PowerShell 5.1 and in PowerShell 7. The answers can differ. `Newest` takes the newest version in the PowerShell Gallery, and `Tested` takes the version that the tool names.

The script saves both modules into a temporary folder, loads them in a new PowerShell, and removes the folder. It installs nothing and signs in to nothing.

| Exit code | What it means |
| --- | --- |
| 0 | The method that starts the Exchange Online sign-in compiles. |
| 1 | It does not compile, and the tool does not name this pair yet. |
| 2 | The test did not finish. It says nothing about the pair. |
| 3 | It does not compile, and the tool names this pair already. |

**What it shows.** Whether .NET can compile that one method, with Microsoft Graph loaded first. This is the fault of December 2026.

**What it does not show.** That a sign-in works. Another method can fail, and so can the sign-in window or the sign-in itself. Only a live read shows that.

## The weekly run

The workflow `module-pair.yml` tests two pairs each Monday, in both kinds of PowerShell: the pair that the tool names, and the newest of both. It has read permission only, and it opens no issue.

- **The run fails** when a new pair breaks, or when the test did not finish after three tries.
- **The run passes with a warning** when the newest pair is one that the tool names already.
- **Who hears of it.** GitHub notifies the person who last changed the schedule in the file, by [their own notification settings](https://docs.github.com/en/actions/concepts/workflows-and-actions/notifications-for-workflow-runs).
- **It can stop without a word.** GitHub [switches a schedule off](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows#schedule) in a public repository after 60 days with no activity. Look at the date of the last run before you rely on it.

## When a new pair breaks

1. Run the script on your own PC, in both kinds of PowerShell.
2. Add the pair to `$script:FailingModulePair` in `src/M365ChecklistReader/Private/Collect/Connect.ps1`. The tool then names it before the sign-in, in Windows PowerShell 5.1 only. A pair that breaks in PowerShell 7 needs a change to `Get-ModulePairState` too.
3. Leave `$script:TestedModule` as it is, unless a newer pair was tested in both.
