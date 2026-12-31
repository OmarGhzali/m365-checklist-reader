# Output and privacy

**The output holds details of the tenant.** Store it privately. Do not commit it to a repository, attach it to a public issue or send it by unprotected email. The `.gitignore` file in this repository leaves out the usual output folders, but that is a safety net, not a control.

## What the report holds

The Markdown and HTML reports hold the same content, in this order.

1. "In plain words": three to five sentences for someone who reads no further. They give the counts, the first two things to do, and whether a whole step of the read was missed.
2. A line that says the report holds details of the tenant, and that a passing report does not mean the tenant is secure.
3. The facts of the read: the tenant, the date and time in UTC, the account that made the read, the tool, the options, and any step that was not read. The "Tool" line names the product, the version that read the tenant, and the version that worked out the results and on which day. The two versions differ when a saved snapshot is evaluated again later. A snapshot saved by an older version does not hold the account, so the report says "not recorded".
4. The results in one sentence, the same sentence as in the app window, and the number of checks with each status.
5. "What to look at first": the checks that failed or need a look, in a fixed order of importance. Sign-in and admin checks and mail forwarded outside the business come first. The first five have their next step beside them. The rest follow under "Also needs attention". Each entry says what is wrong, for example "Check 5 failed: multi-factor sign-in is not required for everyone." The order is in `Data/Checklist.psd1`, as `Priority`. When nothing failed and nothing needs a look, this part is "Still to do by hand" and lists the manual checks.
6. If a whole step of the read was missed, a note that says which step, why, which checks it affects and how to get them. A step that was read only in part is not always named: see [Known gaps](limitations.md#known-gaps).
7. A table of all 24 checks. In the HTML report each row links to its check, and each check links back.
8. The checks, group by group. Each check leads with what was found. How the check works is under "How it is checked". Evidence lines that belong to a count are listed under that count. Checks 9 to 11 share one table of applications. It gives each application's name, the start of its application ID, its publisher, its application permissions, its delegated permissions with who consented, and its last sign-in. Applications with broad access across the tenant and no recent sign-in come first. Applications with no permissions are in one line.
9. Checks 19 to 24 as one sign-off table, with room to write who confirmed each one, the date and a note. To sign it on paper, print the HTML report.
10. One last line: "Made with Microsoft 365 Checklist Reader by Nexa Core Security. Not made or endorsed by Microsoft. The 24-point checklist is by Nexa Core Security." It says whose tool made the report. The report itself is yours.

When a check ends in `Error`, the report says to tell the person who ran the tool. That person can report the fault: see [Getting help and reporting a fault](../README.md#getting-help-and-reporting-a-fault).

The HTML report uses the same fonts, corners, status shapes and colours as the app window. It can be printed. It prints in black on white, and a status is told by its shape and its words. Dates in sentences are written in one way, such as 6 December 2026.

## What the output keeps

What the snapshot keeps, and the reports show:

- The tenant: its ID, name and verified domains, and the name of the account that made the read.
- Each holder of an admin role: display name, sign-in name, kind of account, whether sign-in is blocked, and the group that gives the role, if any.
- Conditional Access policies: name, state, conditions and controls, the IDs of the members of excluded groups, and whether such a group hides its members. The reports show the names of the policies and counts. When a policy leaves out an account that does not hold Global Administrator at the moment of the read, they also name that account, by its address, or by its ID if the address was not read.
- Sign-in methods: the state of each in the policy, whether it is on for everyone, and how many groups are included and left out. Not which groups.
- Applications: name, IDs, publisher, permissions, and the sign-in name of a user who gave a permission for themselves. For a secret or a certificate, only its name, kind and end date.
- Mailboxes: address, display name, alias, Exchange IDs, kind, forwarding and the auditing setting. Inbox rules and transport rules that forward mail, with their targets.
- Mail contacts, mail users and groups: display name, Exchange IDs, address, kind and, for a contact, the outside address that its mail goes to.
- The mail protection settings, and the DNS records of the tenant's domains. For a domain without a DMARC record of its own, also the DMARC records of the names above it.

What the snapshot does not keep:

- Not the list of users from Microsoft Entra. Users are read to name the holders of roles, and the list is then dropped. **But the list of all mailboxes is kept, with names and addresses.** In many businesses that is nearly the same list.
- Not who signed in, when, from which IP address or to which application. Of each sign-in it keeps the kind of client, the country and the error code, which is all that checks 7 and 8 use.
- Not which sign-in methods each user has registered. It keeps two numbers: how many users are in that report, and how many have a mobile phone registered.

A snapshot saved by an earlier version does hold those three things. It still evaluates. Treat it with more care. Read the tenant again first, if it belongs to your own business, and delete the old file only when you are sure that you do not need it. If you suspect a break-in, keep it in a safe place: Microsoft deletes sign-in logs after 7 or 30 days, and this file may be the only record that is left.

The tool never asks for a token, password or application secret, and stores none of its own. **But a token, password or secret that someone typed into a name in the tenant is read with that name, and can stand in the saved files.** The file for the remembered tenant holds a tenant ID, a domain and an account name, and nothing that could sign anyone in. For application credentials it keeps only the name, type and end date. Two kinds of cleaning are done before text is stored or shown.

- Names and facts read from the tenant, such as the name of an application, lose only two shapes: a JSON Web Token, and the word `Bearer` followed by a long value. Each is replaced by `[removed]`. Nothing else in a name is changed, so an application called "Password: reset portal" is shown under that name.
- Error text and messages from a service are cleaned further. The value after an `Authorization` header is removed. So is the value after `password`, `pwd`, `secret`, `client_secret`, `client_assertion`, `access_token`, `refresh_token`, `id_token` or `api_key`, when it is followed by `=` or `:`. In an address, the values of `sig=` and `code=` are removed.

This is pattern matching. It cannot know every shape a secret may take. Read a snapshot before you share it.

### Files from versions 0.2.0 to 0.2.2

**Until version 0.2.2, this page was wrong on one point.** It said that a token in a name is taken out before text is stored. That was true of the two reports. It was not true of `snapshot.json`, nor of the names of expired applications in `results.json`. Version 0.2.3 takes the two shapes named above out of all four files. If you shared a file from an earlier version, see [how to look for a token](limitations.md#a-token-can-stay-in-a-saved-file).

### How names are shown

In the Markdown report, an address in text from the tenant is written so that a viewer should not make a link of it: `https://example.org` becomes `https[:]//example.org`, and `www.example.org` becomes `www[.]example.org`. `mailto:` at the start of a word becomes `mailto[:]`. A tilde is escaped, so that a name cannot strike text through. An email address is left as it is, and some viewers make a link of it that opens a new message to that same address.

In the reports, in `results.json` and in the app window, characters that are not shown but change how text is shown are taken out of text from the tenant: the Unicode format characters, such as the marks that turn the direction of text round and the zero width space, and the control characters. With them a name could read as one thing and be another. So a name in the report can differ from the name in the tenant by such a character. `snapshot.json` keeps these characters, so that it holds each name as it was read.

The words `[Microsoft application]` come before the name of an application and are the tool's own. The tool decides this from the application ID, or from the tenant that owns the application, never from the name. Square brackets in the name of an application are shown as round ones in that line, so a name cannot put those words there itself.

## Remembering the tenant

The app keeps nothing between runs unless you ask it to. The Tenant box is empty at each start, and you choose the tenant when you sign in.

If you read the same tenant often, tick **Remember this tenant on this computer** under Options. It is off by default.

- **What is kept:** three values, after a read that got as far as knowing the tenant. They are the tenant ID, the tenant's default domain and the name of the account that read it. The tick itself is kept too.
- **What is not kept:** no password, no token and no sign-in. You still sign in each time, and after each read the app still asks Microsoft's modules to end the sessions that it opened itself.
- **Where:** one small file, `remembered-tenant.json`, in the folder `M365 Checklist Reader` under `%LOCALAPPDATA%`. It is in your own Windows profile, in a folder that OneDrive does not normally copy. An administrator of the PC can read it, and a backup may copy it. It is plain text, UTF-8 with no byte order mark. A file with one, written by an earlier version, is still read. Anyone who can read your Windows profile can read it.
- **What it does:** at the next start the Tenant box holds the tenant ID, and a strip under "Ready to read" says which tenant was read last and by which account. The tenant ID is given to the Microsoft Graph sign-in, as a tenant that you type is. The account name is only shown. It is not passed to either sign-in.
- **How to forget:** choose **Forget** at the end of that strip, or untick the box. Both empty the values in the file at once. The app does not delete the file: you can delete it, or the folder, yourself at any time. Look at the address before you delete: a folder with the same name in Documents, or in your user folder, holds your reports.

If the app cannot write to that folder, it says so in one line under the box and carries on. The read and the report are not affected.

The app checks the file each time it reads it. A file that is not exactly what the app writes is ignored as a whole. The command line never reads or writes this file: `Invoke-M365ChecklistReader` keeps nothing.

## The language you chose

The app window has a language pop-up button in its toolbar: English, French and Arabic. Until you choose a language there, nothing is kept.

- **What is kept:** the code of the language you chose, such as `fr`, and the number of the file format. Nothing about a tenant, an account or a report.
- **Where:** one small file, `settings.json`, in the folder `M365 Checklist Reader` under `%LOCALAPPDATA%`, beside the remembered tenant and apart from it. Plain text, UTF-8 with no byte order mark.
- **When:** only when you choose a language there. Starting the app writes nothing.
- **How to remove it:** delete the file. Look at the address before you delete: a folder with the same name in Documents, or in your user folder, holds your reports. The app then starts in the display language of Windows when that is one of its languages, and in English otherwise.

The app checks the file each time it reads it. A file that is not exactly what the app writes is ignored as a whole. If the app cannot write to the folder, the choice lasts until the window is closed. The command line never reads or writes this file: there the language is `-Language`.

[Back to the README](../README.md)
