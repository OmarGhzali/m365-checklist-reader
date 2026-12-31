# Review guide

For a security practitioner from outside who reads this tool. It says what to look at first, how to run the tests, and where we think the tool is weak.

**No outside practitioner has reviewed this tool yet.** The tool has read one live tenant, and that was with version 0.2.0. The list of weak points on this page is our own. Please doubt that it is complete.

This page belongs to version 0.2.3, tag `v0.2.3`. Name the commit you read in your findings: `git rev-parse "v0.2.3^{commit}"` shows it. The public code is on the [releases page](https://github.com/OmarGhzali/m365-checklist-reader/releases). Paths on this page start at the top of the repository, and `src/` stands for `src/M365ChecklistReader/`.

## The small part

**Ask this first:** for each next step, what happens if a small company does exactly this? The steps are the lines with `.next.` in `src/M365ChecklistReader/Data/Strings/en.json`.

Two questions. If that is too much, take the first one only.

If you have only a few hours, read in this order: `Invoke-GraphGetRequest.ps1`, `Connect.ps1`, `Exchange.ps1`, then `tests/ReadOnlyScan.ps1`. Then change a copy of the good fixture and try to get a wrong `Pass` from check 5, 6 or 12. We do not know how long this takes. Nobody outside has followed this page yet.

**1. Is the tool truly read-only?** Can any path through the code change something in the tenant, or send what was read anywhere but the output folder?

| Read | Why |
| --- | --- |
| `docs/read-only.md` | What we claim |
| `src/Private/Collect/Invoke-GraphGetRequest.ps1` | The one call to Microsoft Graph, and the rule for which addresses it accepts |
| `src/Private/Collect/Connect.ps1` | The two sign-ins, the reuse of an open session, the check that both are for one tenant |
| `src/Private/Collect/Graph.ps1` | Every Graph address that is read |
| `src/Private/Collect/Exchange.ps1`, `Dns.ps1`, `Invoke-SessionSignOut.ps1` | The other reads, and signing out |
| `src/Data/GraphScopes.psd1` | The four scopes |
| `tests/ReadOnlyScan.ps1` | The scan. It is a guard for reviewers, not a proof |

**2. Do checks 1, 5, 6, 7 and 12 reach the right result?** The worst answer is a `Pass` that is wrong.

| Check | Where | Look hardest at |
| --- | --- | --- |
| 1. Number of Global Administrators | `Test-CheckA1` in `src/Private/Evaluate/GroupA.ps1` | Groups, eligible assignments, blocked and guest accounts |
| 5. Multi-factor sign-in for everyone | `Test-CheckA5`, same file | Exclusions, locations, `OR` between controls, report-only policies, authentication strengths |
| 6. Stronger methods | `Test-CheckA6`, same file | Methods that are on for some groups only, the move from the older settings, security defaults |
| 7. Older sign-in blocked | `Test-CheckA7`, same file | Client types, exclusions, security defaults |
| 12. Users cannot approve applications | `Test-CheckB12` in `src/Private/Evaluate/GroupB.ps1` | An empty list that was not really returned, a policy of a kind we do not know |

Several checks could give a wrong or incomplete `Pass` in 0.2.2: see [Limitations](limitations.md#wrong-advice-and-wrong-results-in-versions-020-to-022). `tests/Pass.Tests.ps1` starts from a pass and adds one value at a time. A value that is missing there is the best thing you can find. If you have time for one check more, take 13 or 15.

What each check needs before it can pass is in [Limitations](limitations.md#what-a-check-needs-before-it-can-pass). These five checks read Microsoft Graph only, so `-SkipExchange` leaves out the second sign-in.

## The full part

The small part, and:

- **Text from the tenant:** `ConvertTo-SafeText` and `ConvertTo-SafeMessage` in `src/Private/Common.ps1`, then `src/Private/Report/ReportText.ps1`, `ReportHtml.ps1` and `ReportMarkdown.ps1`. Can a name in the tenant run, make a link, break a table or pass for the tool's own words?
- **Files:** `src/Private/Save-TextFile.ps1`, `src/Public/Invoke-M365ChecklistReader.ps1`, and in `src/Ui` the files `UiMemory.ps1`, `UiSettings.ps1` and `Open-UiLocalPath.ps1`.
- **The app window:** `src/Ui/UiRun.ps1`, which runs a read in a second runspace, and the launcher: `Start-M365ChecklistReader.cmd` and `tools/Start-M365ChecklistReaderApp.ps1`.
- **The other checks:** `GroupA.ps1` to `GroupC.ps1` and `Applications.ps1`. Checks 13 to 18 read mail and DNS.
- **The release:** `tools/New-ReleasePackage.ps1`, `tools/Set-ReleaseDate.ps1`, `.github/workflows` and [Check your download](check-your-download.md).
- **The [threat model](threat-model.md):** what is missing, and what is accepted there that should not be.

Not asked for: a test of Microsoft's modules or services, and a view on whether the 24 checks are the right ones. Say it if you have one.

## Run the tests

You need Windows, Pester 5 and PSScriptAnalyzer. None of these tests signs in, reads a tenant or loads Microsoft's real modules. A separate weekly run loads them, and signs in to nothing.

```powershell
Get-ChildItem -Recurse | Unblock-File
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\Invoke-LocalCheck.ps1 -Strict
```

The last line must say `Result: passed.` The run takes several minutes, and opens the window code without showing the window. Use `pwsh.exe` for PowerShell 7. For one part only:

```powershell
Import-Module Pester -MinimumVersion 5.0 -MaximumVersion 5.99.99
Invoke-Pester -Path .\tests\ReadOnly.Tests.ps1
```

**Without a sign-in you can already do most of it.** `tests/fixtures` holds two made-up tenants. Change a copy of one, and see what the checks say:

```powershell
Import-Module .\src\M365ChecklistReader\M365ChecklistReader.psd1
$snapshot = Get-Content .\tests\fixtures\good-tenant.json -Raw -Encoding UTF8 | ConvertFrom-Json
$snapshot.sections.conditionalAccess.data.policies[0].state = 'disabled'
Test-M365Checklist -Snapshot $snapshot | Format-Table Number, Status, Title
```

To try the scan, add a line that should be refused to a file in `src/Private/Collect` and run `ReadOnly.Tests.ps1`. Do this in a copy of the repository. Put the line inside a function, do not load the module or start the app from that copy, and delete the copy afterwards. A line that does harm and is not refused is a finding.

**With a sign-in,** use a test tenant of your own, never one that belongs to someone else. The first read needs an administrator to approve four read permissions. The [page for the administrator](for-the-administrator.md) says what that leaves in the tenant.

## Weak points that we know

Each was read in the code or tried by us. A finding that goes further than one of these is welcome.

**The scan**

- It reads the source as text. In `Invoke-CollectorStep.ps1`, `Test-M365Checklist.ps1` and the `.psm1` file a command held in a variable may run, so a command name put together from pieces passes there.
- It does not look at `$PSDefaultParameterValues`, which can add an argument to a listed command.
- It does not limit the arguments of most Exchange Online cmdlets, or which Graph address is asked for with `GET`.
- It refuses a path on another computer only when the path is written out in one piece.
- It covers `src` and the script that opens the app. It does not cover the other scripts in `tools` or the tests.

**Sessions**

- A session that is open already is used as it is. The tool warns when it may do more than read, and cannot take that away.
- With an open session and a tenant given by its domain name, the tool cannot compare the two. It warns, and goes on.
- The command line signs out only with `-SignOut`. The app always does so, for sessions that it opened.
- An Exchange Online session for another tenant is refused. That was tested with stand-ins, not with two real tenants.

**Results**

- One live tenant, read with 0.2.0. No live read since, and no comparison of each result with Microsoft's own screens.
- An unusual Conditional Access policy may be read wrongly. We treat a condition that we do not know as a gap.
- Check 10 rests on a beta endpoint of Microsoft Graph.
- Many of our next steps were unsafe to follow word for word, in versions 0.2.0 to 0.2.2. [Limitations](limitations.md#wrong-advice-and-wrong-results-in-versions-020-to-022) names each check and what was corrected. In 0.2.3 [three steps](limitations.md#a-next-step-that-leaves-out-a-test) still leave out a test. Look for others.
- Some results can still be wrong. For example, checks 5 and 7 can pass when a policy leaves out an administrator's everyday account. The list is under [Known gaps](limitations.md#known-gaps).

**Files and the PC**

- `snapshot.json` is plain text. It loses the shapes of two kinds of token, and nothing else: it keeps invisible characters as they were read.
- The scripts are not signed. The published SHA-256 covers the ZIP, not the folder after it is extracted. The module loads every script in three of its folders, so a file put there later runs too.
- The launcher uses `-ExecutionPolicy Bypass` for its own run.
- The app does not start from a folder with square brackets in its name. On the command line, Windows PowerShell 5.1 can still load the module of a folder beside it, when that folder matches the name as a pattern. That happens before our code runs.
- The tool picks Microsoft's modules by name and version. It does not check who signed them.
- The command line does not warn of an output folder in OneDrive or on a share. The app does.

**The process**

- One maintainer. No second person outside the company reads a change before it is published.
- The scan, the tests and the threat model come from the same maker as the code. That is why we ask you.

## Faults that we found while we wrote this page

These are not all the faults of 0.2.2. **Version 0.2.2 has each of them.** They are corrected in 0.2.3, except one part of number 4. Number 2 is corrected for two shapes of token only. Version 0.2.3 has faults of its own that we know: three next steps leave out a test, and a `Pass` can still be wrong. All that we know is in [Limitations](limitations.md#wrong-advice-and-wrong-results-in-versions-020-to-022) and under [Known gaps](limitations.md#known-gaps).

1. The warning about a session that may do more than read missed some scopes, such as `Directory.AccessAsUser.All`.
2. A token that stood in a name was kept in `snapshot.json`. Our privacy page said that it was not.
3. Text from a Microsoft module could be shown in a report as if it were ours.
4. In a folder with square brackets in its name, the tool could load the scripts of another folder. The module is corrected, and the app does not start from such a folder. What is left is the case under "Files and the PC".
5. The short facts of check 10 in `results.json` were not cleaned.
6. **Wrong `Pass`:** check 13, on an SPF record with `?all` before its end.
7. **Wrong `Pass`:** check 12, on a consent policy of an unknown form, and check 10, when no list of applications came back.
8. **Wrong `Pass`:** check 6, with passkeys alone on for everyone while security defaults were on or were not read.

We found number 7 by taking out or changing each field of the two made-up snapshots in turn. We did not try fields in combination. Number 8 is such a combination, and that test did not find it.

## Tell us what you found

- **A security problem:** privately first, as [SECURITY.md](../SECURITY.md) says. That includes a wrong `Pass`.
- **Anything else:** in the form that suits you. For each finding, the file and line, what you did, what happened and how bad you think it is.
- **Leave tenant data out,** your own test tenant's included. Change a fixture to show the fault.
- We publish your findings in your words, with what was done about each beside them. Your name appears only if you agree in writing.

[Back to the README](../README.md)
