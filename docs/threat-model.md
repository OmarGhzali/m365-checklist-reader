# Threat model

What could go wrong with this tool, what the tool does about it, and what is left to the person who runs it. Written for version 0.2.3.

**No outside practitioner has reviewed this tool or this page yet.** That review is planned: see the [roadmap](../ROADMAP.md). Until then, read this as the maker's own account. The [review guide](review-guide.md) says where to start.

To report a problem that this page misses, see [SECURITY.md](../SECURITY.md).

## What is worth protecting

1. **The tenant.** The tool must not change it.
2. **The sign-in.** The session that the person opens with Microsoft, and the tokens that Microsoft's modules hold for it.
3. **The output.** `snapshot.json`, `results.json`, `report.md` and `report.html` hold details of the tenant: admin accounts, policies, applications, mailboxes and forwarding.
4. **The reader's trust in a result.** A wrong `Pass` is the worst thing the tool can say.
5. **The PC that runs the tool.**

## Who and what is trusted

- **Trusted:** Windows, PowerShell, Microsoft's two modules, and Microsoft's services. The tool cannot check them.
- **Trusted with care:** the person who runs the tool, and the account they sign in with.
- **Not trusted:** every value read from the tenant. A user or an attacker in the tenant can choose the name of an application, a mailbox, a rule or a policy. DNS answers. A snapshot file that someone else made. The copy of the tool itself, until the person has checked where it came from.

## Where data crosses a line

- From the PC to Microsoft Graph and Exchange Online, through Microsoft's modules, over their own connections.
- From the PC to a DNS server, with `Resolve-DnsName`, for the tenant's own domains, and for a domain without a DMARC record also the names above it.
- From the tenant into the snapshot, and from the snapshot into the reports and the app window.
- From the tool to the disk: the output folder, and two small files under `%LOCALAPPDATA%` when the person asks for them.
- From a saved snapshot file back into the tool.
- From the internet to the PC: the download of the tool, and of Microsoft's modules from the PowerShell Gallery.

Our code makes no other connection, has no update check and sends no usage data. We have not looked at what Microsoft's modules send to Microsoft. The script `tools/Test-ModulePair.ps1`, for maintainers, connects to the PowerShell Gallery when a person starts it.

## What the tool can reach

| What | How | Limit |
| --- | --- | --- |
| Microsoft Graph | `GET`, through Microsoft's module, on the host of the session | When the tool signs in, it asks for four read scopes, and the session may hold more from an earlier approval. An open session keeps the scopes that it has |
| Exchange Online | 11 `Get-` cmdlets, and one that says which sessions are open | The roles of the account. There are no scopes here |
| DNS | TXT lookups of the tenant's own domains, of three names under each, and for a domain without a DMARC record also of the names above it | The DNS server of the PC, or the one you name |
| Files it writes | Up to four in the output folder, and two small ones under `%LOCALAPPDATA%` | It replaces a report or a snapshot only with `-Force` |
| Files it reads | Its own folder, a snapshot that you choose, and its two small files | The rights of the person |
| The PC | It runs as the person, and never asks for more rights | None. PowerShell does not put a script in a sandbox |

The tool holds no token itself. But it runs in the same process as Microsoft's modules, which do. So any code that runs in that process can use the session. The scopes and roles of the account are the real limit, not our code.

## If something is hostile

A short way into the list below.

| Hostile | Worst case | What stops it | What does not |
| --- | --- | --- | --- |
| **A value in the tenant**, such as the name of an application | It runs in the report, or misleads the reader | Cleaning, escaping, and a content policy that allows no script (T4) | A name that looks like another one in ordinary letters |
| **Settings in the tenant**, made to look good | A wrong `Pass` | A part that the tool sees is missing gives no pass. For what it does not see, read [Known gaps](limitations.md#known-gaps) (T5) | A combination that we did not think of |
| **An answer from the service** | The token goes to another host through a next-page link | Only the Graph host of the session is asked (T1) | An answer that never ends. There is no limit on pages, so the person must cancel |
| **A snapshot file** | The same as a value in the tenant | It is read as data, and cleaned like a tenant (T6) | The report is made up, like the file |
| **A Microsoft module** that is not Microsoft's | Everything that the account may do, and everything that the person may do on the PC | Nothing in the tool, which only names the exact versions (T11) | The tool does not check the signature |
| **A changed ZIP, or a file added to the folder** | The same | The SHA-256 of the ZIP and the signed tag, if you check them (T10) | Nothing checks the folder later |
| **The PC** | The same, before the tool starts | Nothing (T11) | A module path or another program can change what runs |

## Threats

Each threat has what the tool does, and what is left over. "Accepted" means that the tool does nothing more about it in this version, and says so here.

### T1. The tool changes something in the tenant

- **How:** a fault, or a later change to the code, adds a request that writes.
- **Controls:** Microsoft Graph is called in one function with `GET` only. Exchange Online is read with `Get-` cmdlets only. A next-page link is followed only on the Graph host of the session. The sign-in asks for four read scopes, and a test fails if a scope is not a read scope. A scan of the source fails when the code uses a command, type or method that is not on its lists. See [How read-only is kept](read-only.md).
- **Left over:** the scan is a guard, not a proof. It reads the source as text, and it does not read Microsoft's modules. What we know that it lets through is in the [review guide](review-guide.md#weak-points-that-we-know). If the session holds scopes that may allow more than reading, from an earlier sign-in or an earlier approval, the tool uses that session, names those scopes in a warning, and does not use them; it cannot remove them. Use an account with read-only roles, such as Global Reader.

### T2. A token, password or secret ends up in the output

- **How:** a value read from the tenant, or an error message from a service, holds a secret.
- **Controls:** the tool never asks for a token, password or application secret, and stores none of its own. For an application credential it keeps the name, kind and end date only. Text from the tenant loses the shapes of a JSON Web Token and of a bearer value, in all four files. The words that a service or a Microsoft module sends with a failure stay in the snapshot and are not shown in a report. Error text is cleaned further, by a list of names such as `password` and `access_token`.
- **Left over:** this is pattern matching and cannot know every shape of a secret. A password in the name of an application stays. A snapshot from version 0.2.2 or earlier did not lose the two shapes. `Get-M365ChecklistSnapshot`, used by itself, returns what was read. Read a snapshot before sharing it. Accepted.

### T3. The output reaches someone it should not

- **How:** the output folder is in OneDrive or on a share, a report is sent by email, or output is committed to a repository or attached to an issue.
- **Controls:** the output folder is on the PC unless the person chooses another, and the app warns of a folder in OneDrive or on a share, but not of a network drive with a letter. The command line gives no such warning. Each report says that it holds details of the tenant. `.gitignore` leaves out the usual output names. The issue templates and SECURITY.md ask for no tenant data. The snapshot drops what the checks do not need: the list of users from Microsoft Entra (the list of mailboxes stays, with names and addresses), who signed in from where, and each user's sign-in methods.
- **Left over:** the files are plain text and are not encrypted. Anyone who can read the folder can read them. Where the files go after the run is the person's choice. Accepted.

### T4. Text from the tenant runs as code or misleads the reader

- **How:** someone in the tenant gives an application, a rule or a mailbox a name that holds HTML, script, a link, or characters that change how text is shown.
- **Controls:** the HTML report escapes all text from the tenant. It is one file with no scripts, and its content policy allows nothing but its own styles: no script, no picture, no connection and no form. The Markdown report writes addresses so that a viewer should not make a link of them. Characters that are not shown but change the direction or the look of text are removed from the reports, `results.json` and the window. `snapshot.json` keeps them, so that it holds the name as it was read. The words `[Microsoft application]` are decided from the application ID, or from the tenant that owns the application, never from the name, and a name cannot put them there itself. The app window never opens text that was read from a tenant, and its markup can load nothing from an address.
- **Left over:** a Markdown viewer may still make a link of a bare email address. A name can still be chosen to look like another name with ordinary letters. Accepted.

### T5. A check passes when it should not

- **How:** part of the data was not read, or was read in a way that flatters the tenant, and the check passes on what is left.
- **Controls:** a check is written not to pass on data that was not read. In versions 0.2.0 to 0.2.2 that failed in checks 1, 5, 6, 7, 10, 16 and 17, and checks 5, 12, 13, 14 and 15 could pass on something that was read wrongly: see [Wrong advice and wrong results](limitations.md#wrong-advice-and-wrong-results-in-versions-020-to-022). A test now starts from a pass of each check, adds each value that Microsoft or the standard allows, and looks at the result. A missing part should give `NotAvailable`, `Manual` or `Warning`, with the reason. In check 16 the reason is not always there: see [Known gaps](limitations.md#known-gaps). Several checks never pass by themselves. The README, [Limitations](limitations.md) and each report say that a passing report does not mean that a tenant is secure.
- **Left over:** others may remain. The cases that we know are under [Known gaps](limitations.md#known-gaps). The tool has been run against one live tenant. The checks were tested with made-up data and stand-ins. Expect faults. This is the largest open risk in this version, and the reason for the outside review.

### T6. A snapshot or a settings file made by someone else

- **How:** the person opens a `snapshot.json` that an attacker wrote, or an attacker with access to the Windows profile changes `remembered-tenant.json` or `settings.json`.
- **Controls:** a snapshot is read as JSON data and is never run. Its values go through the same cleaning and escaping as values from a tenant. The two small files are checked each time they are read, and a file that is not exactly what the app writes is ignored as a whole. The remembered account name is only shown; it is not passed to a sign-in.
- **Left over:** a made-up snapshot gives a made-up report. A report is only as true as its snapshot, and the tool cannot tell where a snapshot came from. A changed tenant ID in the remembered file would start the sign-in for another tenant, which the sign-in window then shows. Accepted.

### T7. Reading the wrong tenant, or two tenants at once

- **How:** the two sign-ins end in different tenants, or an earlier session in the same PowerShell is for another tenant.
- **Controls:** Exchange Online is read only when its session is for the same tenant as the Microsoft Graph session. If the tool cannot establish that, it reads nothing from Exchange Online and the report says so. The report names the tenant and the account that made the read.
- **Left over:** when a Microsoft Graph session is open already and the person gave a domain name, the tool cannot compare the two. It warns, and reads the tenant of the session. With no tenant given, it reads the tenant of the open session. The refusal of another tenant's Exchange Online session was tested with stand-ins, never with two real tenants. Look at the name of the tenant at the top of the report.

### T8. The session outlives the run

- **How:** the tool leaves the person signed in, and something else in the same PowerShell uses the session.
- **Controls:** the tool asks Microsoft Graph to keep its sign-in inside the PowerShell process. We have not confirmed this with a live sign-in. After a read, and when a read is cancelled, the app asks Microsoft's modules to end the sessions that the tool opened itself, and warns you if that fails. We tested this with stand-ins only. The command line does so only with `-SignOut`. It does not end a session that was there before it.
- **Left over:** the token caches belong to Microsoft's modules and to Windows, and the tool does not manage them. A session that the person opened before the run stays open. So does one that the command line opened without `-SignOut`, until that PowerShell window is closed. Accepted.

### T9. DNS answers that are false

- **How:** the DNS server that the PC uses gives wrong records for the tenant's domains.
- **Controls:** the lookups are for the tenant's own domains, and for a domain without a DMARC record also the names above it. The evidence of each mail check shows the records that were read. The person can name another DNS server.
- **Left over:** the tool does not validate DNSSEC. A false answer can turn a mail check either way. Accepted.

### T10. A copy of the tool that has been changed

- **How:** someone gives the person a ZIP that is not the published one, or the download is changed on the way.
- **Controls:** a release has a signed tag, and the ZIP of a release has a published SHA-256. The launcher starts PowerShell by its full path, never asks for an administrator password, and does not change the script setting of the PC. The module manifest loads one module file and nothing else, and the source folder may hold only scripts, data files and the window markup.
- **Left over:** the scripts are not signed with a code-signing certificate in this version, so Windows shows its warning for a file from the internet, and cannot tell a changed copy from the real one. Check the SHA-256 before the first run. It covers the ZIP, not the folder after it is extracted. The module loads every script in its folders `Private`, `Public` and `Ui`, so a script that someone puts there later runs with the rest. Keep the tool in a folder where only you can write. The launcher uses `-ExecutionPolicy Bypass` for its own run, so the usual script setting of the PC does not stop a changed copy. If the folder has square brackets in its name, a copy in a folder beside it that matches the name as a pattern can be started in its place. Accepted for now.

### T11. Microsoft's modules, or the PC, are compromised

- **How:** a bad version of `Microsoft.Graph.Authentication` or `ExchangeOnlineManagement` is installed, or the PC already runs hostile code.
- **Controls:** the tool installs and updates nothing. It loads the version of each module that was tested, when it is installed. Otherwise it takes the version that PowerShell finds, and says so if its major version is too old.
- **Left over:** the tool chooses a module by its name and version. It does not check that the files are Microsoft's, and cannot defend a PC that is already lost. Install the modules from the PowerShell Gallery on a PC you trust. Accepted.
- **One script for maintainers downloads code:** `tools/Test-ModulePair.ps1` downloads the two modules from the PowerShell Gallery into a temporary folder and runs them, without checking their signature. The app never calls it. It trusts the source that this PC has registered under the name PSGallery. Accepted.
- **The cost of an exact version:** while the tested version is installed, a newer one is not used, even if it holds a security fix. So a fix from Microsoft can reach a read later than it should. What we do about it: a [weekly run](module-versions.md) loads the newest versions together, so that the tested version can move soon after a fix. It does not look for security fixes, and a person must move the version. What you can do: load the newer version in the PowerShell window before you call the tool, or remove the tested one. The tool then uses the newer version, says that it was not tried, and goes on, unless the pair is known to fail.

### T12. The account that runs the tool can do more than read

- **How:** the person signs in as a Global Administrator, and the session is then worth more to an attacker than a reader's.
- **Controls:** when the tool signs in to Microsoft Graph itself, it asks for four read scopes only, with delegated permissions. The session may hold more, if more was approved earlier for the same Microsoft application. If a session is open already, the tool uses it with the scopes that it has, and does not check what kind of session it is. In both cases the tool sends `GET` requests only to Microsoft Graph, and the roles of the account still limit a delegated session. So use an account with read-only roles. Exchange Online has no scopes: that session can do whatever the roles of the account allow, and only our code keeps it to reading. The README suggests the Global Reader role.
- **Left over:** the first read of a tenant needs an administrator once, to approve the four scopes for Microsoft's application "Microsoft Graph Command Line Tools". That approval is recorded in the tenant, and it is the administrator's act, not the tool's. It stays until somebody removes it. The sign-ins also stand in Microsoft's sign-in logs, for 7 or 30 days, or longer if the business keeps a copy of them. The README says so.

## What this page does not cover

- Whether the 24 checks are the right checks. See [Limitations](limitations.md).
- Attacks on Microsoft's services or on the sign-in itself.
- Whether someone has already got in to the tenant. The tool reads settings at one moment.

[Back to the README](../README.md)
