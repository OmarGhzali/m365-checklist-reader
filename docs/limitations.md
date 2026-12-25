# Limitations

## Wrong advice and wrong results in versions 0.2.0 to 0.2.2

We found all of this ourselves, by reading the tool and by trying it with made-up data. We do not know whether it has happened in a real tenant. Version 0.2.3 corrects it, except where the [changelog](../CHANGELOG.md) says otherwise.

**If you have a report from one of these versions, read the tenant again with this version.** Do not rely on a report from 0.2.0 at all: it has more cases, which 0.2.1 corrected. They are in the [changelog](../CHANGELOG.md). An old `snapshot.json` opens too, and gives better answers than before. But it does not hold everything that this version reads. If you cannot read the tenant again, go through the points below. Each says whether 0.2.3 corrects it, and how that was tested. All of it was tested with made-up data, not on a real tenant.

### Do not follow four next steps word for word

- **Check 13 (SPF).** If the domain already has an SPF record, change that one. Do not publish a second one: receivers treat two records as an error, and mail can be rejected. **In 0.2.3:** corrected. Tested: a rule in the tests reads every next step in English and looks for the careful step before the risky one.
- **Check 5 (multi-factor sign-in).** Before you switch security defaults on, make sure that the Microsoft Authenticator app is on for everyone, that every other method stays on, and that the emergency account can sign in with a second step. Move what still signs in with an older method, such as an office scanner: security defaults block it. Before you close a gap in a Conditional Access policy, find out why it is there, or a service can stop working. Leave the emergency account out of the policy. **In 0.2.3:** corrected. Tested: a rule in the tests reads every next step in English and looks for the careful step before the risky one.
- **Check 15 (DMARC).** If the domain is a subdomain, such as `mail.example.com`, look first at the DMARC record of the main domain, `example.com`. A subdomain with no record of its own is covered by that one. Those versions do not look there, so their `Fail` for a subdomain can be wrong. Do not add a weaker record for the subdomain: it would count in place of the stronger one. **In 0.2.3:** corrected. The tool looks up the domains above, and the evidence names the record that applies. An old snapshot does not hold that lookup. Tested with 11 records on the main domain, a failed lookup and an old snapshot.
- **Check 24 (restore test, under "Still to confirm").** Restore to a separate place, never over the live mailbox. **In 0.2.3:** corrected, in all three languages. Tested in each.

In version 0.2.0, check 6 also gave unsafe advice: see the [changelog](../CHANGELOG.md). **In 0.2.3:** corrected already in 0.2.1. Tested with security defaults on, off and not read.

**In 0.2.0 and 0.2.1, take care with checks 1, 7 and 10 too.** Keep the emergency account when you remove administrators, and test first that it can sign in. Leave it out of a Conditional Access policy that blocks older sign-in methods, and move what still uses them first. Do not remove an unused application at once: switch its sign-in off, and wait at least a month. **In 0.2.3:** corrected already in 0.2.2, and made clearer. Tested: each text must name the careful step first.

### If you have already followed one of them

Work from the top. Skip what you did not change.

1. **Sign-in (checks 5, 6 and 7).** Do this before any administrator signs out. Keep one administrator window open. In a private browser window, test that every administrator and the emergency account can sign in.
   - If you made or changed a Conditional Access policy, leave the emergency account out of it.
   - If you switched a sign-in method off and security defaults are on, switch the method on again: **Entra ID**, **Authentication methods**, **Policies**.
   - If a scanner or another service stopped, move it to a newer sign-in method. Do not leave security defaults off without Conditional Access policies in their place.
2. **SPF (check 13).** Look whether the domain now has two SPF records. If so, put every sending service from both into one record, with 10 DNS lookups or fewer, and remove the other. If you ended a record in `-all` or `~all`, check that it names every service that sends mail for the domain.
3. **Restore (check 24).** If you restored over a live mailbox, change nothing more in it. Ask the people who run your backup whether the earlier state can be brought back.
4. **Removed applications and accounts (checks 1 and 10).** Microsoft keeps a deleted application or user for 30 days. After that it cannot be restored. Bring back only what you removed because of this report and still need. For an application, follow [Microsoft's steps](https://learn.microsoft.com/en-us/entra/identity/enterprise-apps/restore-application). Conditional Access policies for it do not come back with it, so check them. For a user: **Entra ID**, **Users**, **Deleted users**. If you only took the administrator role away from the emergency account, give it back.
5. **DMARC on a subdomain (check 15).** If you published a record with `p=none` for a subdomain, and the main domain has a stricter one, first make sure that the genuine mail of the subdomain passes DMARC. Then remove the record of the subdomain. The policy of the main domain applies from then on, and mail that does not pass can be rejected.

### A `Pass` that can be wrong

**Checks 5, 6, 10, 12, 13, 14 and 15 can show a wrong `Pass`.** Read only the points for checks that say `Pass` in your report. The others do not concern you:

- **Check 5 (multi-factor sign-in).** Skip this if the evidence says that security defaults are on. Otherwise open each policy that the evidence names, in the Microsoft Entra admin center, and look under **Grant**. If "Require one of the selected controls" is chosen, and terms of use or a custom control is selected too, that policy does not make everyone use multi-factor sign-in. **In 0.2.3:** corrected. Tested from a passing policy, by adding each field and value that Microsoft documents, one at a time.
- **Check 6 (sign-in methods).** Look at the line for the Microsoft Authenticator app in the evidence. If the app is not on for everyone, find out whether security defaults are on. If they are, the `Pass` is wrong. Microsoft warns that switching methods off while security defaults are on may lock you out of your tenant. Do not take this `Pass` as advice to switch the app off. **In 0.2.3:** corrected: it is a `Warning`, or `Manual`. Tested with security defaults on, off and not read, and on both sides of 1 February 2027.
- **Check 10 (unused applications).** If the evidence says "Enabled applications not owned by Microsoft: 0", look at the list of enterprise applications in the Microsoft Entra admin center. The list may not have been read. **In 0.2.3:** corrected: it is `NotAvailable`. Tested with a missing list.
- **Check 12 (users and applications).** The evidence can be wrong too: it can say "none" when a policy is there. Look at the user consent settings for applications in the Microsoft Entra admin center. **In 0.2.3:** corrected: it is a `Warning` and shows the policy. Tested with a form that the tool does not know, and with the full answer in Microsoft's documentation.
- **Check 13 (SPF).** Read the SPF record in the evidence. The `Pass` is wrong if `?all` stands before the end of the record, because a receiver stops reading there. It is also wrong if the record holds a mistake, such as `ipv4:` in place of `ip4:`, or needs more than 10 DNS lookups. Receivers then treat the whole record as an error. Three more kinds of record get a wrong `Pass`. A term with `=` in place of `:`, such as `include=` or `ip4=`: receivers ignore that term, so the servers it names are not allowed, and their mail can be rejected. `exists:` with a fixed name: it allows every server, if that name has an address. Several very large ranges, such as two that end in `/8`: they allow millions of servers. **In 0.2.3:** corrected for the record itself, in every case named here. **Not corrected:** the tool does not open the records that it includes, so a mistake or too many lookups there do not show. Tested with records that keep and break the rules of RFC 7208.
- **Check 14 (DKIM).** The evidence does not show the keys. Look them up in PowerShell, with your own domain: `(Resolve-DnsName selector1._domainkey.example.com -Type TXT).Strings -join ''`, then the same with `selector2`. If a key holds `t=y`, it is in test mode, and receivers should treat the mail as not signed. A key with a mistake in it can also be ignored. The Microsoft Defender portal does not show the key. It shows two CNAME records and a status. Compare those with the CNAME records in your DNS, and do not put the key itself there. **In 0.2.3:** corrected for test mode and for the mistakes that the tool knows. **Not corrected:** a key that is damaged in the middle, or too short, can still pass. Tested with records that keep and break the rules of RFC 6376.
- **Check 15 (DMARC).** Read the DMARC record in the evidence. It must start with `v=DMARC1`, in capitals. If it has `sp=` or `np=`, the word after it must be `reject`. It must not have `t=y`. If one of these is not so, the `Pass` is wrong. **In 0.2.3:** corrected. Tested with records that keep and break the rules of RFC 9989.

**Checks 1, 16 and 17 can say `Pass` without all the data they rest on:**

- **Check 1 (full admin rights).** If the evidence says that someone holds the role through a group, open **Groups** in the Microsoft Entra admin center. Open the group, then **Owners**. An owner can add people to the group, so count the owners too. If the tenant has Microsoft Entra ID P2, also open **ID Governance**, **Privileged Identity Management**, **Groups**. Open the group, then **Assignments**, **Eligible assignments**, and count those people too. The tool counts neither. **In 0.2.3:** the check is `Manual` and says where to look. **Not corrected:** the owners and those people are still not read. Tested with a role held through a group, with and without the licence for eligible assignments.
- **Check 16 (forwarding).** The tool does not ask for hidden inbox rules. In Exchange Online PowerShell, run this for each mailbox, with its own address: `Get-InboxRule -Mailbox person@example.com -IncludeHidden | Format-List Name, Enabled, ForwardTo, ForwardAsAttachmentTo, RedirectTo`. Microsoft documents that the Global Reader role is not enough for this. A hidden rule is not by itself a sign of an attack. Look at where it sends mail. The tool also takes a forwarding setting that Exchange Online did not send back as "no forwarding", and does not say so. So look at the settings themselves: `Get-Mailbox -ResultSize Unlimited | Format-List PrimarySmtpAddress, ForwardingSmtpAddress, ForwardingAddress` for the mailboxes, and `Get-TransportRule | Format-List Name, State, RedirectMessageTo, BlindCopyTo, CopyTo, AddToRecipients` for the rules of the whole business. Any name or address in these forwarding or rule fields is forwarding, or a copy. `PrimarySmtpAddress` is only the mailbox itself. **In 0.2.3:** the check never passes. **Not corrected:** hidden rules are still not read. Tested with a clean tenant, and with mailboxes and rules that came back without their forwarding fields.
- **Checks 16 and 17.** Look at the number of mailboxes in the evidence. If it is lower than the number you have, or if check 17 says that 0 are mailboxes of the business, do not rely on the `Pass`. **In 0.2.3:** corrected for a mailbox that came back without an answer, and for no mailbox of the business. **Not corrected:** the tool cannot tell when Exchange Online leaves a mailbox out of the list. Compare the number yourself. Tested with stand-ins.

**Checks 9 and 11 never pass, but they leave something out without saying so:**

- **Check 9 (list of applications).** The tool does not read the application permissions of Microsoft's own applications. Those versions show "None" for them. This one shows "Not read". The count leaves them out in every version. **In 0.2.3:** the table says "Not read", and the check says what it leaves out. **Not corrected:** they are still not read. Tested in both reports.
- **Check 11 (broad permissions).** So "No permission on the tool's list of broad permissions was found" does not cover the application permissions of Microsoft's own applications. **In 0.2.3:** the check says so. **Not corrected:** they are still not read. Tested as for check 9.

The reasons are under [What a check needs before it can pass](#what-a-check-needs-before-it-can-pass).

### A token can stay in a saved file

**Read `snapshot.json` and `results.json` before you share them.** If someone put a token in a name in the tenant, for example the name of an application, these files can keep it. Our privacy page said that they do not. The tool never stores a token of its own. If you have already shared one of these files, run this in the folder that holds them. It changes nothing and shows no content:

```powershell
Select-String -Path .\snapshot.json, .\results.json -Pattern 'eyJ[\w-]{8,}\.[\w-]{8,}', 'bearer(\s|\\[nrt])+\S{8,}' -Quiet
```

If the answer is `True`, open the file and look at the place. If it is a real token, end it or replace it where it was made, take it out of the name, and ask for the shared file to be deleted. **In 0.2.3:** corrected for those two shapes, before anything is saved. Tested with a token in the names of applications. `False` means that neither shape was found. It does not mean that the file holds no other secret.

## All limits

- **Run against one live tenant only.** The reads were made through the app window. The early reads showed faults in the report, which have been fixed. The fixes were tested with saved example data and with stand-ins for Microsoft Graph, Exchange Online and DNS. The latest read, on 23 December 2026, was made with version 0.2.0 and covered Microsoft Graph, Exchange Online and DNS. No check ended in `Error`. Two parts could not be read, because the tenant does not have the licence for them. That read shows that the tool runs to the end. It does not prove that each result is right. Versions 0.2.1 to 0.2.3 have not been run against a live tenant. One tenant is a small sample. Expect more faults. Please report them: see [Getting help and reporting a fault](../README.md#getting-help-and-reporting-a-fault).
- The tool knows a short list of Microsoft's own applications by their application IDs. An application that is not on the list is marked as Microsoft's only when Microsoft Graph says that a Microsoft tenant owns it.
- Application sign-in activity is often out of date or empty in a tenant without Microsoft Entra ID P1 or P2. When the newest sign-in in the whole report is more than 30 days older than the read, check 10 is reported as `NotAvailable` and no application is called unused.
- Microsoft's modules may keep their own temporary or cache files outside the output folder, for example for sign-in. The tool does not control that and does not remove them.
- Exchange Online is read only when the tool can see that its session is for the same tenant as the Microsoft Graph session. The refusal was tested with stand-ins. In the live reads the sessions matched and Exchange Online was read. A real session for another tenant has not been tried.
- If the output folder holds a `report.html` or a `snapshot.json` that the run would not write, the run stops and asks for another folder. The tool removes no file.
- The printed HTML report was checked as a PDF made by one browser. Other browsers and printers may lay it out differently.
- **The sign-in to Exchange Online has failed on one PC for a reason that is not known.** In the first reads of one tenant, the sign-in to Exchange Online ended each time with "User canceled authentication", although nobody cancelled. It began to work after the same person had signed in to Exchange Online once from a plain PowerShell window. The app was not changed in between. Nothing in this version is known to prevent the fault. See [If the sign-in to Exchange Online does not finish](exchange-sign-in.md#if-the-sign-in-to-exchange-online-does-not-finish).
- **Some versions of Microsoft's two modules do not work together.** In Windows PowerShell 5.1, `Microsoft.Graph.Authentication` 2.42.0 breaks the sign-in of `ExchangeOnlineManagement` 3.11.1. We tested 17 pairs, by loading and not by a live sign-in. 10 failed, and the tool names them. The [development notes](development-notes.md#which-versions-of-microsofts-modules-were-loaded-together) list all 17. A pair that can load can still fail at a real sign-in. Newer versions are loaded together once a week, and not tried at a sign-in. See [Method not found](exchange-sign-in.md#if-the-message-says-method-not-found).
- Both sign-ins now come at the start of a read. A complete live read was made in this order on 23 December 2026. The notice in the app and the older sign-in window were tested with stand-ins only.
- A read that fails before anything is written leaves no empty folder. If the path had parent folders that did not exist, those stay. Nobody has checked progress during a real read, or signing out afterwards, in detail. Everything else was tested by opening saved snapshots, and with a stand-in for a read. The app has not been tested with a screen reader, in a real high-contrast theme, at 200% display scaling or in PowerShell 7. Its look was checked in pictures drawn from the window at 125% scaling, with the example data. Please report what you find.
- The first read of a tenant needs an administrator to approve four read permissions. What the README says about this was taken from Microsoft's documentation. It has not been tried on a tenant where nothing was approved before. See [Step 3](../README.md#step-3-before-the-first-read).
- Looking at a saved snapshot without writing, and saving a report from it afterwards, were tested with the example data only.
- The app has a light theme only. A dark theme is left for later.
- On the taskbar the app can be grouped with PowerShell, because PowerShell runs it. The window itself carries the mark of Nexa Core Security as its icon.
- The app window needs Windows. It checks for the two Microsoft modules, but it cannot tell whether a module that is installed will load.
- Cancel asks the read to stop. A sign-in window that is already open belongs to Microsoft's module, and the app cannot close it.
- Signing out ends the sessions in the app. It does not sign you out of Windows or of your browser. The tool asks Microsoft Graph to keep its sign-in inside its own process, so that other PowerShell windows are not affected. This has not yet been confirmed with a live sign-in.
- If the app is stopped from outside, for example from Task Manager, it cannot sign out first. Its sessions end with it.
- If a read is cancelled while a sign-in window is open, and the sign-in is then completed, the tool is written to sign that session out as soon as the sign-in returns. This was tested with stand-ins only, not with a real sign-in. If you are not sure, close the app: a session of the app does not outlive it.
- The app checks before sign-in that the output folder can be made. It cannot tell in advance whether Windows will refuse to write into a folder that exists already. If that happens, the read is lost and must be run again.
- A snapshot is one moment. Settings can change the next minute.
- Check 3: the tool cannot read every kind of partner access from inside the tenant. It reads cross-tenant partner settings and looks for role assignments held by principals outside the tenant. Confirm partner relationships in the Microsoft 365 admin centre.
- Check 4: inferred only. The tool looks for a cloud-only Global Administrator that is excluded from the Conditional Access policies that require multi-factor sign-in. That suggests an emergency account. It does not prove one.
- Check 5: the older per-user multi-factor settings are not read. Security defaults count as a pass, although they ask ordinary users for a second step only when Microsoft judges that it is needed.
- Check 5 and check 7: the tool reads the main conditions of a Conditional Access policy. It does not model every combination of conditions. An unusual policy may be read wrongly. A condition that the tool does not read gives a `Warning`, not a pass.
- Check 5 and check 7: the limit of 2 accounts left out of a policy is the tool's own choice. A business with good reason to leave out more gets a `Warning` and must judge it. Excluded roles, applications and guests give a `Warning` whatever their number.
- Check 5: whether Microsoft Graph returns the methods of a custom authentication strength with the policy has not been tried on a live tenant. If it does not, such a policy gives a `Warning`.
- Check 6: the tool does not know which method each person uses, or whether the emergency account can sign in. Test both before a method is switched off. When security defaults are on, or their state was not read, a weaker method never gives a `Fail`, because Microsoft warns against switching methods off while they are on.
- Check 6: when passkeys are on for everyone and the authenticator app is not, the check passes only when security defaults were read and are off. Microsoft warns against switching methods off while they are on.
- Check 6: a method can be switched on for some groups only. The tool counts the groups that are included and left out. It does not read which groups they are or who is in them. So the check does not pass when neither the authenticator app nor passkeys are on for everyone, even if the groups together hold every person. A snapshot from version 0.2.1 or earlier does not hold the counts, and the check is then `NotAvailable` where it was a pass. This has been tested with stand-ins only, not on a live tenant.
- Check 7: only interactive sign-ins are read from the logs. A sign-in with an older method that was not interactive does not show. The status rests on the policy, not on the logs.
- Check 8: only interactive user sign-ins are read, and only a summary is given. A person must read the logs.
- Check 10: sign-in activity comes from a beta Microsoft Graph endpoint, which can change without notice. Some applications work without signing in.
- Check 11: the tool cannot see which permissions an application uses. Its list of broad permissions is a starting point and is not complete. It goes by the name of a permission only. Permissions that only read the directory, such as `Directory.Read.All`, are not counted as broad. A broad permission that a user gave for themselves is listed apart from the tenant-wide ones. It reaches that user's own data, and it also gives a `Warning`.
- Check 16: a forwarding target is shown with an address only when it is an address already, or when it matches a mailbox, a mail contact, a mail user or a group that was read. A mail contact or a mail user is placed by the address that its mail goes to, and the report says that it is a contact. A target that matches nothing is listed under "a recipient the tool could not place", and the check is then a `Warning`, because such a target may lead outside the business. The display name of a target is never used to match it, because a contact outside can carry the same name as a colleague.
- Check 16: a group counts as inside the business. The tool does not read the members of a group, so a group with a member outside the business looks the same as any other group. Look at the members of each group that mail is forwarded to.
- Check 16: if the mail contacts and groups cannot be read, the read carries on and the report says so. Targets that are one of them are then listed as not placed. A snapshot saved before this was added does not hold them either.
- Check 16: the read of mail contacts, mail users and groups finished on the one live tenant. How the check judges them has been tested with stand-ins only.
- Check 16: the tool reports the forwarding mode of each outbound spam policy. It does not know what Microsoft does with the mode `Automatic` in a given tenant.
- Check 17: a mailbox that Microsoft 365 makes for itself, such as the discovery search mailbox, is known by its type. The start of its address is used only when the type is not that of a person's or a shared mailbox, because anyone who can make a mailbox can choose its address. Such a mailbox does not count against the check.
- Check 18: the tool does not read the rules of anti-phishing policies, so it cannot say whether a custom policy is applied, or to whom. It does not read the preset security policies, which take the place of these settings for the people they cover.
- Check 13: the tool cannot tell whether the SPF record lists every service that sends mail for the business. It counts the DNS lookups that the record itself asks for. It does not open the records behind `include` and `redirect`, so the real number can be higher. A range is called very large when it is wider than `/8` for IPv4 or `/16` for IPv6. That line is the tool's own choice.
- Check 14: only the Microsoft 365 selectors, `selector1` and `selector2`, are looked up.
- Checks 13 to 15: lookups use the DNS server of the computer that runs the tool, unless `-DnsServer` is given. A filtered or internal DNS server can give a different answer from the public one.
- Check 16: the tool does not see hidden inbox rules. It does not ask for them. Microsoft documents [an option of `Get-InboxRule`](https://learn.microsoft.com/en-us/powershell/module/exchangepowershell/get-inboxrule) that includes them, and this version does not use it.
- Check 16: Microsoft documents that `Get-InboxRule` does not work for an account that holds only Global Reader. With such an account, expect the inbox rules to be missing, and the check to be `NotAvailable` when nothing else shows forwarding. We have not tested this.
- Check 17: the tool checks that mailbox auditing is on. It does not check what is recorded or for how long.
- Checks 19 to 24: not read at all.
- Large tenants: the tool reads mailboxes and inbox rules one by one. It was written for small businesses and has not been tuned for thousands of mailboxes.
- On Windows PowerShell 5.1, a very large snapshot file may not load again. Use PowerShell 7, or lower `-MaxSignIns`.

## What a check needs before it can pass

A check should not pass on data that was not read, or on a value that the tool does not know. In versions 0.2.0 to 0.2.2 ten checks could: see [Wrong advice and wrong results](#wrong-advice-and-wrong-results-in-versions-020-to-022). We found and fixed these, except for the points marked **Not corrected** there. Others may remain. The cases that we know and left open are under [Known gaps](#known-gaps). When part of what a check rests on is missing, the result is `NotAvailable`, `Manual` or `Warning`, and the evidence says which part.

A yes or no that Microsoft's service leaves out is not taken as no. The tool keeps it as not known. The rules below for such values were tested with stand-ins and changed copies of the example data. We do not know whether Microsoft's services ever leave these values out.

- **Check 1** counts an account that is blocked from signing in towards the upper limit of 4, but not towards the lower limit of 2. A blocked account that still holds the role gives a `Warning`. The holders of roles are named from the lists of users and applications. If either list could not be read, checks 1, 2 and 4 are `NotAvailable`. Check 1 is also `NotAvailable`, where it would pass, when an account came back without saying whether it can sign in or whether it is a guest, or when eligible assignments could not be read for a reason other than the licence.
- **Check 1** is `Manual`, where it would pass, when someone holds the role through a group. The tool does not read who owns that group, or who may make themselves a member of it. An owner can add people to it, whatever the licence. An account from outside that was changed to a member, with `#EXT#` in its name, counts as a guest and gives a `Warning`.
- **Checks 5 and 7** pass on a Conditional Access policy only when it leaves out no more than 2 accounts. The tool counts the users excluded by name and the members of excluded groups, each account once. 2 is the number of emergency accounts that CIS recommends. If the members of an excluded group were not read, the result is a `Warning`. A policy that carries a condition the tool does not read, such as an authentication flow or a filter for applications, is treated as a policy with a gap, and the result is a `Warning`. The same goes for any field with a value that the tool does not know. One role may be left out: the one that Microsoft's directory synchronisation uses, as Microsoft recommends. The evidence says so.
- **Checks 5 and 7** are `NotAvailable`, not `Fail`, when no policy is enough and it is not known whether security defaults are on, or a policy that matters came back without its state. A policy that came back without its lists of exclusions or its client types gives a `Warning`.
- **Check 5** counts an authentication strength as multi-factor when it is one of the three that Microsoft ships, or when every combination it allows has two methods or is a method that is multi-factor by itself, such as a passkey. Any other strength gives a `Warning`.
- **Check 6** is `NotAvailable` when it would pass but the state of text messages or voice calls is not known, and when no stronger method is known to be on but the state of the authenticator app or of passkeys is not known. A move from the older settings that did not say that it is complete counts as not complete. With security defaults on and the authenticator app on for everyone, a weaker method gives `Manual`: Microsoft says to leave every method on then. From 1 February 2027, by the date of the read, text messages or voice calls alone also give `Manual`, because Microsoft leaves them on for people who still have to register a passkey.
- **Check 12** passes only when Microsoft Graph returned the setting that says which consent policies apply to users. A snapshot saved by an older version does not record that, so an empty list in it gives `NotAvailable`. Run the read again.
- **Check 13** gives a `Fail` when the record holds a part that receivers treat as an error, such as `ipv4:` for `ip4:`, or one that receivers ignore, such as `include=` for `include:`. It gives a `Warning` when the record needs more than 10 DNS lookups by itself, when `?all` stands before the end, or when the record allows a very large range of addresses, in one part or in all parts together. It gives `Manual` when it hands the decision to another domain with `redirect=`, because the tool does not read that domain's record.
- **Check 14** passes only when both selectors publish a key and Exchange Online says that signing is switched on for the domain. A key in test mode, or a record with a mistake that the tool knows, gives a `Warning`. Keys in DNS alone give `Manual` when the signing settings were not read, and a `Warning` when Exchange Online lists no signing settings for the domain. When one key was found and the lookup of the other failed, the result is `NotAvailable`.
- **Check 15** passes only when the record starts with `v=DMARC1`, the policy is `reject` for the domain, its subdomains and names that do not exist, and the record is not in test mode. A domain with no record of its own is judged by the record of the domain above it, as [RFC 9989](https://www.rfc-editor.org/rfc/rfc9989.txt) says, and the evidence names that record. When that lookup failed, the check is `NotAvailable`.
- **Check 16** never passes. The tool does not read hidden inbox rules, so it is `Manual` when no forwarding was found. It is `NotAvailable` when a mailbox or a rule came back without its forwarding fields and nothing else was found.
- **Check 16** is also `NotAvailable` when the inbox rules or the transport rules could not be read and no forwarding was found in the rest, or when Exchange Online returned no mailbox.
- **Check 17** is `NotAvailable` when the organisation setting or the list of accounts that bypass auditing could not be read, when Exchange Online returned no mailbox of the business, or when a mailbox did not say whether it is audited, unless what was read already gives a `Fail` or a `Warning`.

## Known gaps

We know these cases and left them open in 0.2.3. In each of them a result can be wrong, or say less than you may expect:

- **Check 13:** the tool does not open the records that an SPF record includes. A mistake in one of them, or more than 10 lookups in all, does not show.
- **Check 13:** a record with `-all` before a second, softer `all` gives a `Fail`, although receivers stop at the first.
- **Check 14:** a DKIM key that is damaged in the middle, or shorter than receivers accept, can still pass.
- **Check 15:** a `pct` value that is not a number counts as 100.
- **Check 1:** the owners of a group that holds the role, and people who may make themselves a member of it, are not read. The check is then `Manual`.
- **Check 16:** hidden inbox rules are not read. The check never passes.
- **Check 17:** the list of recorded actions is not read. A mailbox can have auditing on and record too little.
- **Checks 9 and 11:** the application permissions of Microsoft's own applications are not read. The report says so.

## Licences

Some data depends on the tenant's licence. When it is missing, the check is reported as `NotAvailable`, or the result carries a licence note.

| Data | Needs | Checks |
| --- | --- | --- |
| Conditional Access policies | Microsoft Entra ID P1 | A4, A5, A7 |
| Sign-in logs through Microsoft Graph | Microsoft Entra ID P1 or P2 | A7, A8 |
| Authentication method registration report | Microsoft Entra ID P1 or P2 | A6 (evidence only) |
| Application sign-in activity | Microsoft Entra ID P1 or P2 | B10 |
| Eligible role assignments | Microsoft Entra ID P2 | A1, A2 (evidence only) |
| Safe Links | Microsoft Defender for Office 365 | C18 |

These notes were written from Microsoft's public documentation. Licensing changes. Check the current documentation if a result depends on it.

## Relation to CIS

Where a check relates to the CIS Microsoft 365 Foundations Benchmark, a public checklist from the Center for Internet Security, the result gives the number.

- The numbers are related references, not a full mapping. A related number does not mean that a check meets the whole recommendation.
- Several references are to a section, not to one recommendation: 5.2.2, 5.2.3, 6.1, 2.1 and 5.1.5. CIS 5.1.5 covers settings related to checks 9 to 12, but does not match each of those four checks exactly.
- Numbers change between versions of the benchmark. The numbers here were taken from public copies of versions 5.0.0 to 7.0.0. Not all of them have been confirmed against the current official document.
- The checks do not copy the wording of the benchmark, and some go beyond it. Checks 19 to 24 have no CIS number.
- This tool is not a CIS assessment, and CIS has not reviewed it.

[Back to the README](../README.md)
