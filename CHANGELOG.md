# Changelog

All notable changes to this tool are listed here.

## Unreleased

- **Check 6 no longer gives advice that can lock an administrator out.** It used to say to switch text-message codes or voice calls off, or to finish the move from the older settings, whatever the state of security defaults. Microsoft [warns against switching methods off](https://learn.microsoft.com/en-us/entra/fundamentals/security-defaults) while security defaults are on. The check now says to leave every method on when they are on, or when their state was not read, and the status is then a `Warning` in place of a `Fail`. When they are off, the advice stays, but people are moved first and the emergency account is tested. When no stronger method is on, the first step is to switch one on.
- **A value that was not read is never taken as "off", and never gives a pass.** In 0.2.0 an answer from Microsoft without its yes or no was stored as no. Security defaults could so be called off when nobody had read them. Checks 1, 4 to 8, 12, 14 and 16 to 18 now keep the difference. Where it matters, they give `NotAvailable` or `Warning`. We have not seen such an answer in a real read. A snapshot saved by 0.2.0 may hold a wrong no, so read the tenant again. [The rules](docs/limitations.md#what-a-check-needs-before-it-can-pass) are written down.
- **Check 1 no longer passes when eligible assignments could not be read,** unless the reason is that the licence does not include them.
- **Check 6 gives the dates on which Microsoft stops sending its own text-message and voice codes,** [as Microsoft published them](https://learn.microsoft.com/en-us/entra/identity/authentication/concept-sms-voice-retirement) in December 2026.
- **Next steps that could cut someone off if followed word for word are corrected.** Check 5 now says to make sure first that administrators can use multi-factor sign-in, and to move what signs in with an older method, because security defaults block that too. It says to keep the emergency account out of a Conditional Access policy. Check 7 says to move what still uses an older method before closing the gap. Check 13 says to list every service that sends mail for the domain before the SPF record is published or tightened, and to stay within 10 DNS lookups.
- **Two limits of check 16 are corrected.** Exchange Online can list hidden inbox rules. The tool does not ask for them. Microsoft also documents that the Global Reader role is not enough to read inbox rules.
- **A page for the administrator who approves:** [what is approved, for whom, how to limit it and how to remove it](docs/for-the-administrator.md). It passes on Microsoft's warning that a new approval may remove earlier ones for the same application.
- **Small corrections to the instructions:** the folder inside the ZIP, a check of the download that answers `True` or `False`, and the labels of the issue forms.
- **The README says when to use another tool:** Microsoft Secure Score, ScubaGear or Maester.
- **See an Example.** The start screen opens the results of a made-up tenant, with no sign-in. The app says that they are made up, offers no report of them and writes nothing.
- **Copy the Counts.** The Summary copies the status of each check and the versions of the app and of PowerShell, to send with a question. It holds nothing about the tenant.

If you ran 0.2.0 and check 6 failed or gave a warning, look at security defaults before you switch any sign-in method off.

## 0.2.0 (23 December 2026)

The first release.

Microsoft 365 Checklist Reader reads a Microsoft 365 tenant and reports it against the 24-point Microsoft 365 checklist used by Nexa Core Security. It only reads. It never creates, changes or removes anything in a tenant.

- **An app for Windows and a PowerShell module.** The app has buttons and no commands to type. The module, `M365ChecklistReader`, does the same work from the command line.
- **What it reads.** Microsoft Graph with four read scopes, Exchange Online with `Get-` cmdlets only, and public DNS for the tenant's own domains. You sign in to Microsoft, not to the tool. It never asks for, reads or stores a password or a token.
- **24 checks in four groups:** admin accounts and sign-in, applications, mail, and the backup. Each check gets one status: Pass, Fail, Warning, Manual check, Not available or Error. Checks 19 to 24, about the backup, are for a person to confirm.
- **A check does not pass on data that was not read.** When part of what a check rests on is missing, the result is Not available, Manual check or Warning, and the evidence says which part.
- **Reports.** A snapshot of what was read, the results as JSON, a Markdown report and one HTML file with no scripts and nothing loaded from outside. The report starts with a few plain sentences, then what to look at first in a fixed order of importance, each with a next step.
- **Saved snapshots.** A snapshot can be opened again later, offline. The app shows it without writing anything, and saves a report only when asked.
- **Ready for other languages.** Every sentence of the reports and of the app window comes from one table of strings, `Data/Strings/en.json`. `results.json` holds, beside each sentence, the ID of its message and the values put into it, and names its language. The rows of the table of applications hold their messages in the same way, so a report made later from `results.json` in another language is in that language throughout. `-Language` takes `en`, `fr` or `ar`. English, French and Arabic are written. The French text, `Data/Strings/fr.json`, and the Arabic text, `Data/Strings/ar.json`, have not yet been reviewed by a second native reader. In Arabic the reports and the window run right to left: addresses, IDs and names of permissions stay left to right, and a name that a person typed in the tenant keeps the direction of its own first letter. The app window has a language pop-up button in its toolbar, on every screen: choosing a language changes the whole window at once, results that are open included, turns the window round for a language that runs right to left, and sets the language of the next report. The choice is kept in one small file, `settings.json`, beside the remembered tenant. See the [translation glossary](docs/translation-glossary.md).
- **One look for the window and the report.** The app window has one toolbar, a start screen in one column, and results in three panes: a sidebar with the number of checks for each status, the list of checks and the detail of one check. The results open on a summary that names the checks to look at first. Messages and questions are sheets over the screen. The HTML report has the same colours, type and status shapes: white groups with hairlines, and each status as a solid shape beside its word. A status is never shown by colour alone, in the window, in the report or on paper. The report looks different from earlier builds of this version. What it says is unchanged.
- **Read-only, held by a test.** A scan of the source fails when the code uses a command, a type or a method that is not on its lists.
- **Nothing kept between runs,** unless you ask the app to remember the tenant. No update check and no usage data.

A passing report does not mean that a tenant is secure. The tool has been run against one live tenant only. See [Limitations](docs/limitations.md).

How the tool got here is in [Development notes](docs/development-notes.md).
