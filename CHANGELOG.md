# Changelog

All notable changes to this tool are listed here.

## 0.2.3 (31 December 2026)

**If you used 0.2.2 or earlier, read this first.** Some of the advice was unsafe to follow word for word, and several checks could show a `Pass` that is wrong or incomplete. We found this ourselves, with made-up data. We do not know whether it has happened in a real tenant. If you followed one of its next steps, first read [what to undo](docs/limitations.md#if-you-have-already-followed-one-of-them). **Then read the tenant again with this version, if it belongs to your own business.** An old `snapshot.json` opens, but it does not hold everything that this version reads. [What to look at in an old report](docs/limitations.md#wrong-advice-and-wrong-results-in-versions-020-to-022).

**Next steps that were unsafe:**

- **Check 5 (multi-factor sign-in)** now says to test every administrator and the emergency account first, to have the authenticator app on for everyone before security defaults are switched on, to stay with Conditional Access if you already have policies there, and to try a new policy in report-only mode.
- **Check 13 (SPF)** now says to change the record that is there, and never to add a second one.
- **Check 15 (DMARC)** now looks at the main domain when a subdomain has no record of its own. Before, it gave a `Fail` and could lead you to publish a weaker record.
- **Check 24 (restore test)** now says to restore to a separate place, never over the live mailbox.
- **Check 6 (sign-in methods)** now says to compare the older settings with the new policy before the move is finished, to switch the older methods off one by one, and to test the VPN and Remote Desktop, where a passkey may not work.
- **Check 16 (forwarding)** now says what the setting Off does to wanted forwarding: the mail goes back to its sender. It gives the order of steps when the forwarding is not wanted, says that a program which uses the account stops too, and tells you what to do when no Global Administrator could sign in without that account.
- **Check 18 (link protection)** no longer says that the settings are "in order". A policy that comes before the default one may have them off. It now says what to look at before spoof intelligence is switched on.
- **Checks 1, 2, 3 and 11 (administrators, providers, applications)** now say to find out what depends on a role, an access or a permission before it is taken away. Check 2 names the role of the directory synchronisation as one to leave alone.
- **Check 7 (older methods)** now says to try a change in a copy of the policy, so that the present one stays on.
- **Check 8 (sign-in logs)** now says to download the logs the same day, before Microsoft deletes them.
- **Check 15 (DMARC)** also says to read the reports for some weeks before each step.
- **Checks 19, 21 and 22 (the backup)** now say to ask the maker of the product before storage is locked or a key loses rights, and not to shorten the time that copies are kept.
- **Checks 4, 12 and 14** are clearer about what comes first.
- **The documents** were read with the same question. They now warn before a permission, a synchronisation, a saved file or a folder with reports is lost. The first is in the README, step 3: write down what the application already has before you approve, in either way.

**Results that change:**

- **Check 1 (full admin rights)** is `Manual`, not `Pass`, when someone holds the role through a group. Accounts from outside that were changed to members count as guests. Not corrected: the tool still does not read who owns that group, or who may make themselves a member of it. It is also `NotAvailable`, not `Pass`, for an old snapshot that does not say why eligible assignments were not read.
- **Checks 5 and 7 (multi-factor sign-in, older methods)** no longer pass on a policy with a control, a condition or a value that the tool does not know, or that accepts terms of use or a custom control in place of a second step. They now accept a policy that leaves out the role of Microsoft's directory synchronisation, and count the people in an excluded group without the groups inside it.
- **Checks 5 and 7** give a `Warning`, not a `Pass`, when a policy excludes a group that hides its members. The tool may not list those, and an empty answer counted as "nobody". An empty group in a snapshot from an older version gets a `Warning` too: read the tenant again.
- **Check 5** gives a `Warning`, not a `Pass`, when the policy covers only browsers and modern apps, and nothing that check 7 accepts blocks older mail programs. Those programs were not asked for a second step.
- **Checks 5 and 7** give a `Warning`, not a `Pass`, when a policy leaves out an account that does not hold Global Administrator all the time, such as the account of a scanner. The evidence names it. If the administrator roles were not read, the evidence says so.
- **Check 6 (sign-in methods)** no longer passes when passkeys were on for everyone, the authenticator app was not, and security defaults were on or were not read. With security defaults on and the app on for everyone, a weaker method gives `Manual`: there is nothing to switch off. From 1 February 2027, text messages and voice calls give `Manual` too, because Microsoft ends its own codes and leaves the setting on for people who still have to register a passkey.
- **Check 10 (unused applications)** is `NotAvailable` when the read brought back no list of applications.
- **Check 12 (users approving applications)** warns when the only consent policy is of a form that the tool does not know, and shows it.
- **Check 13 (SPF)** gives a `Fail` on a record with a mistake that makes receivers ignore all of it, such as `ipv4:`, or a part of it, such as `include=`. It warns on `?all` before the end, on more than 10 DNS lookups in the record itself, on very large ranges together, and on `exists:` with a fixed name. Not corrected: the tool does not open the records that this one includes.
- **Check 14 (DKIM)** warns on a key in test mode and on a record with a mistake. Not corrected: a damaged or too short key can still pass.
- **Check 15 (DMARC)** no longer passes on a record that does not start with `v=DMARC1`, that is in test mode, or that is weaker for subdomains or for names that do not exist.
- **Check 16 (forwarding)** never passes now. The tool does not read hidden inbox rules, so it is `Manual` when nothing was found, and `NotAvailable` when Exchange Online did not say whether a mailbox forwards. The Global Reader role, the one we suggest, cannot read inbox rules at all, as Microsoft documents. So the tool will not read hidden rules. The report gives the command with which a person can look at the inbox rules. It does not always say what was not read: see [Known gaps](docs/limitations.md#known-gaps).
- **Check 17 (mailbox records)** no longer passes when no mailbox of the business came back, or only room and equipment mailboxes. Not corrected: the tool does not read which actions are recorded.
- **Checks 9 and 11 (applications)** say "Not read", not "None", for the application permissions of Microsoft's own applications. They are still not read.
- **Check 18 (link protection)** says how many of its two settings were read.

We found and fixed these. Others may remain. Some next steps still leave out a test: see [A next step that leaves out a test](docs/limitations.md#a-next-step-that-leaves-out-a-test). Nobody outside has reviewed the tool, and it has read one real tenant, with version 0.2.0. The cases that we know and have not corrected are listed under [Known gaps](docs/limitations.md#known-gaps).

**If you shared a `snapshot.json` or a `results.json`, look for a token in it.** The privacy page said that a token standing in a name, such as the name of an application, is taken out before anything is stored. In versions 0.2.0 to 0.2.2 that was not true of `snapshot.json`, nor of one part of `results.json`. Version 0.2.3 takes out the two shapes of token that it knows. The tool never stored a token of its own: this is about a token that someone typed into a name. [How to look, and what to do](docs/limitations.md#a-token-can-stay-in-a-saved-file).

**Older versions of Microsoft's modules are no longer accepted.** The tool now asks for `Microsoft.Graph.Authentication` 2.37.0 and `ExchangeOnlineManagement` 3.10.1, or later. Microsoft says that Graph PowerShell 2.36.0 and older [cannot sign in through a browser](https://devblogs.microsoft.com/microsoft365dev/upcoming-security-change-to-microsoft-graph-powershell-interactive-sign-in/) from 23 February 2027, and that Exchange Online [needs 3.10.1](https://techcommunity.microsoft.com/blog/exchange/action-required-upgrade-exchangeonlinemanagement-powershell-module-to-version-3-/4561418) from 31 March 2027. The message gives the exact command. The versions to install are still 2.41.2 and 3.11.1.

Also corrected:

- **The warning about a session that may do more than read names every such scope.** The tool looked for words such as `ReadWrite`, so it said nothing about `Directory.AccessAsUser.All`, `User.Invite.All` and others. It now names every scope that is not known to be for reading. It never used them.
- **Text that a Microsoft module throws no longer reaches a report.** Some of its failures were taken for the tool's own words. The report now says that the read failed, and the text stays in the snapshot.
- **The tool loads its scripts from its own folder only.** In a folder with square brackets in its name, such as `tool[1]`, it could load the scripts of a folder named `tool1` beside it. The app now says so and does not start from such a folder. On the command line, use a folder without square brackets.
- **Check 13 does not end in `Error` on an address range with an impossible size.**
- **Version 0.2.2 gave wrong advice in some messages.** When a module was too old, the command line said to type `Update-Module`. That takes the newest version, and in Windows PowerShell 5.1 the newest Microsoft Graph module breaks the sign-in to Exchange Online. Checks 16 to 18 are then not read. If you followed it, install the tested version beside the newer one: see [Method not found](docs/exchange-sign-in.md#if-the-message-says-method-not-found). Nothing has to be removed. The message now gives the command for the tested version, and says to read again in a new window. Three other messages said to update or install a module without naming a version. They now give the exact command too. A fourth said to keep the modules up to date. It now points to the versions in the README.
- **Two more pairs of Microsoft's modules are named as failing** in Windows PowerShell 5.1: `Microsoft.Graph.Authentication` 2.36.1 and 2.38.0, each with `ExchangeOnlineManagement` 3.11.1. With 0.2.2 the app says that they were not tried, and goes on. Tested by loading, not by a live sign-in.
- **The install commands name the PowerShell Gallery,** with `-Repository PSGallery`. Before this, a PC with a repository of its own could take the modules from there. The app and the documents also say what to do when PowerShell does not find the Gallery.
- **"See an Example" works from a copy of the module alone.** The made-up tenant is now inside the module folder, with the licence. Before this, a copy without the rest of the download did not offer the example.
- **The SBOM of a release names the lowest versions of Microsoft's modules that the tool accepts.** Before, it said "2 or later" and "3 or later".
- **The module's own description is complete,** so that it can be published in the PowerShell Gallery. It is not there yet.
- **Steps to remove the approval of one person,** and of nobody else: [Remove the approval of one person](docs/remove-one-approval.md). For an administrator, to run by hand. The tool does not hold these commands. Not tried on a tenant yet.
- **New: a [review guide](docs/review-guide.md)** for someone who checks the code, with the weak points that we know. The [threat model](docs/threat-model.md) now lists what the tool can reach and what a hostile value, module, ZIP or PC could do. The README names M365-Assess among the other tools.
- **A test for new versions of Microsoft's two modules,** by hand and once a week. See [New versions of Microsoft's two modules](docs/module-versions.md). For people who work on the tool.

## 0.2.2 (24 December 2026)

**If the sign-in to Exchange Online stopped with `Method not found`, this version is for you.** It is a fault between Microsoft's two modules, and it reaches anyone who installed the newest of both for Windows PowerShell 5.1.

- **What was wrong.** The app gave install commands without a version, so PowerShell took the newest: `Microsoft.Graph.Authentication` 2.42.0 and `ExchangeOnlineManagement` 3.11.1. In Windows PowerShell 5.1 the second cannot sign in once the first is loaded. Checks 16 to 18 were then not read. Others report the same in [Microsoft's issue 3576](https://github.com/microsoftgraph/msgraph-sdk-powershell/issues/3576).
- **What the app does now.** The install commands name exact versions, 2.41.2 and 3.11.1. The app uses those when they are installed, also beside newer ones. Nothing has to be removed. It names a pair that is known to fail before any sign-in, and offers to skip the mail checks. With versions that nobody has tried it says so and goes on.
- **How this was tested.** By loading the modules, not by a live sign-in. See [Method not found](docs/exchange-sign-in.md#if-the-message-says-method-not-found).

Also changed:

- **Check 6 no longer passes when the authenticator app and passkeys are on for some groups only.** It counts the groups and does not say which. A snapshot from an earlier version does not hold the counts, so check 6 can be `NotAvailable` where it passed before. Read the tenant again for an answer.
- **Next steps are safer to follow word for word.** Check 1 says to keep the emergency account, and to test it before anyone is removed. Check 7 says to move people before the older methods are blocked, and to leave the emergency account out of a Conditional Access policy. Check 10 says to switch the sign-in of an application off, and to wait at least a month before it is removed. Check 15 goes through `p=quarantine`. When a domain has several records it says to keep one, and to set that one to `p=none` first, because it starts to count when the others are gone. Check 6 says to switch the authenticator app on for everyone before people are asked to register it. Some next steps were still unsafe: see 0.2.3.
- **A form for people who tried the app:** [tester feedback](https://github.com/OmarGhzali/m365-checklist-reader/issues/new?template=feedback.yml), about two minutes.

## 0.2.1 (23 December 2026)

**If you used 0.2.0, read this first.** Check 6 in that version could give advice that locks an administrator out of the tenant.

- **What was wrong.** Check 6 said to switch text-message codes or voice calls off, or to finish the move from the older method settings. It did not look at Microsoft's security defaults. While they are on, Microsoft [warns against switching methods off](https://learn.microsoft.com/en-us/entra/fundamentals/security-defaults), because that may lock you out of your tenant.
- **Who is affected.** Anyone who has a report or a results screen from 0.2.0 in which check 6 is `Fail` or `Warning`. The tool itself changed nothing in the tenant.
- **What to do.** Do not follow that next step. Look first whether security defaults are on: in the Microsoft Entra admin center, **Entra ID**, **Overview**, **Properties**. If they are on, leave every sign-in method on. If you already switched a method off, make sure that every administrator can still sign in, before anyone signs out. Then make a new read with this version. A snapshot that 0.2.0 saved may say that security defaults are off when they were not read.
- **What check 6 says now.** When security defaults are on, or were not read, it says to leave every method on, and the status is `Warning` where it could be `Fail` before. When they are off, it says to move people first and to test the emergency account, and only then to switch a method off, and only if security defaults will stay off. When the state of a method was not read, the check is `NotAvailable`. When no stronger method is on, the first step is to switch one on.

Also changed:

- **A value that was not read is never taken as "off", and never gives a pass.** In 0.2.0 an answer from Microsoft without its yes or no was stored as no. Security defaults could so be called off when nobody had read them. Checks 1, 4 to 8, 12, 14 and 16 to 18 now keep the difference. Where it matters, they give `NotAvailable` or `Warning`. We have not seen such an answer in a real read. A snapshot saved by 0.2.0 may hold a wrong no, so read the tenant again. [The rules](docs/limitations.md#what-a-check-needs-before-it-can-pass) are written down. This was not true of every check: see 0.2.3.
- **Check 1 no longer passes when eligible assignments could not be read,** unless the reason is that the licence does not include them.
- **Check 6 gives the dates on which Microsoft stops sending its own text-message and voice codes,** [as Microsoft published them](https://learn.microsoft.com/en-us/entra/identity/authentication/concept-sms-voice-retirement) in December 2026.
- **Next steps that could cut someone off if followed word for word are corrected.** Check 5 now says to make sure first that administrators can use multi-factor sign-in, and to move what signs in with an older method, because security defaults block that too. It says to keep the emergency account out of a Conditional Access policy. Check 7 says to move what still uses an older method before closing the gap. Check 13 says to list every service that sends mail for the domain before the SPF record is published or tightened, and to stay within 10 DNS lookups. Some next steps were still unsafe: see 0.2.3.
- **Two limits of check 16 are corrected.** Exchange Online can list hidden inbox rules. The tool does not ask for them. Microsoft also documents that the Global Reader role is not enough to read inbox rules. The app, the reports and the documents used to say that the role is enough. We have not tested it.
- **A page for the administrator who approves:** [what is approved, for whom, how to limit it and how to remove it](docs/for-the-administrator.md). It passes on Microsoft's warning that a new approval may remove earlier ones for the same application.
- **Small corrections to the instructions:** the folder inside the ZIP, a check of the download that answers `True` or `False`, and the labels of the issue forms.
- **The README says when to use another tool:** Microsoft Secure Score, ScubaGear or Maester.
- **See an Example.** The start screen opens the results of a made-up tenant, with no sign-in. The app says that they are made up, offers no report of them and writes nothing.
- **Copy the Counts.** The Summary copies the status of each check and the versions of the app and of PowerShell, to send with a question. It holds nothing about the tenant.

## 0.2.0 (23 December 2026)

The first release.

Microsoft 365 Checklist Reader reads a Microsoft 365 tenant and reports it against the 24-point Microsoft 365 checklist used by Nexa Core Security. It only reads. Nothing in its code asks Microsoft 365 to change anything.

- **An app for Windows and a PowerShell module.** The app has buttons and no commands to type. The module, `M365ChecklistReader`, does the same work from the command line.
- **What it reads.** Microsoft Graph with four read scopes, Exchange Online with `Get-` cmdlets only, and public DNS for the tenant's own domains. You sign in to Microsoft, not to the tool. It never asks for, reads or stores a password or a token. A token that someone put in a name in the tenant can stay in a saved file: see [Limitations](docs/limitations.md#a-token-can-stay-in-a-saved-file).
- **24 checks in four groups:** admin accounts and sign-in, applications, mail, and the backup. Each check gets one status: Pass, Fail, Warning, Manual check, Not available or Error. Checks 19 to 24, about the backup, are for a person to confirm.
- **A check does not pass on data that was not read.** When part of what a check rests on is missing, the result is Not available, Manual check or Warning, and the evidence says which part. This was not true of every check: see 0.2.3.
- **Reports.** A snapshot of what was read, the results as JSON, a Markdown report and one HTML file with no scripts and nothing loaded from outside. The report starts with a few plain sentences, then what to look at first in a fixed order of importance, each with a next step.
- **Saved snapshots.** A snapshot can be opened again later, offline. The app shows it without writing anything, and saves a report only when asked.
- **Ready for other languages.** Every sentence of the reports and of the app window comes from one table of strings, `Data/Strings/en.json`. `results.json` holds, beside each sentence, the ID of its message and the values put into it, and names its language. The rows of the table of applications hold their messages in the same way, so a report made later from `results.json` in another language is in that language throughout. `-Language` takes `en`, `fr` or `ar`. English, French and Arabic are written. The French text is in `Data/Strings/fr.json`, the Arabic text in `Data/Strings/ar.json`. Not all of the French and Arabic has been read by a native speaker yet. In Arabic the reports and the window run right to left: addresses, IDs and names of permissions stay left to right, and a name that a person typed in the tenant keeps the direction of its own first letter. The app window has a language pop-up button in its toolbar, on every screen: choosing a language changes the whole window at once, results that are open included, turns the window round for a language that runs right to left, and sets the language of the next report. The choice is kept in one small file, `settings.json`, beside the remembered tenant. See the [translation glossary](docs/translation-glossary.md).
- **One look for the window and the report.** The app window has one toolbar, a start screen in one column, and results in three panes: a sidebar with the number of checks for each status, the list of checks and the detail of one check. The results open on a summary that names the checks to look at first. Messages and questions are sheets over the screen. The HTML report has the same colours, type and status shapes: white groups with hairlines, and each status as a solid shape beside its word. A status is never shown by colour alone, in the window, in the report or on paper. The report looks different from earlier builds of this version. What it says is unchanged.
- **Read-only, held by a test.** A scan of the source fails when the code uses a command, a type or a method that is not on its lists.
- **Nothing kept between runs,** unless you ask the app to remember the tenant. No update check and no usage data.

A passing report does not mean that a tenant is secure. The tool has been run against one live tenant only. See [Limitations](docs/limitations.md).

How the tool got here is in [Development notes](docs/development-notes.md).
