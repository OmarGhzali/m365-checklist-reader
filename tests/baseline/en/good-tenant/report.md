# Microsoft 365 checklist report

Example Trading Ltd. Read on 30 November 2026, 09:00 UTC.

## In plain words

No check failed. 14 still need a person to check.

14 checks are for a person to confirm. They are listed under "Still to do by hand".

**This report holds details of the tenant. Store it privately.**

A passing report does not mean that the tenant is secure. The checklist is a procedure, not a result. The tool reads settings at one moment. It cannot see everything, and it does not show whether someone has already got in.

## About this read

- Tenant: Example Trading Ltd
- Default domain: example.com
- Tenant ID: 00000000-0000-0000-0000-00000000aaaa
- Data read on: 30 November 2026, 09:00 UTC
- Read by: not recorded
- Tool: Microsoft 365 Checklist Reader. Read with version 0.1.0. Evaluated with version 0.2.3 on DATE.
- Options: Sign-in logs: the last 30 days, up to 5000 entries. Exchange Online: included. DNS lookups: included.
- Steps not read: None. Every step was read.

## Summary

No check failed. 14 still need a person to check.

| Status | Checks | Meaning |
| --- | --- | --- |
| Fail | 0 | The tool found a setting that does not meet the check. |
| Warning | 0 | The tool found something that needs a person to look at it. |
| Error | 0 | The check could not be evaluated because of a fault in the tool. Tell the person who ran the tool. |
| Not available | 0 | The data could not be read, for example because of a missing permission or licence, or a skipped step. |
| Manual check | 14 | The tool cannot prove this. A person must check it. Any facts the tool could read are listed. |
| Pass | 10 | The part the tool can measure meets the check. Read the detail for what a person must still confirm. |

## Still to do by hand

The tool cannot prove these. A person confirms each one. The detail of each check says what to confirm.

- 2. Every other admin role is listed and cut to need.
- 3. Standing access held by an IT provider or reseller is listed, and removed where unjustified.
- 4. An emergency account is created and handed to the business.
- 8. Sign-in logs are read for the period the licence covers.
- 9. Every registered application is listed with its permissions.
- 11. Permissions are cut to what each app uses.
- 16. Every forwarding rule on every mailbox is listed, and suspicious ones are removed.
- 18. Anti-phishing and link protection are reviewed.
- 19. Every mailbox is copied every 15 minutes to locked storage outside Microsoft.
- 20. The storage account is in the business's name, and its country is written in the scope.
- 21. The time that copies are kept is set, and the key that writes them cannot read or delete them.
- 22. SharePoint and OneDrive are covered the same way.
- 23. A daily signal and any failures are sent to an address outside Microsoft 365.
- 24. One mailbox is restored with the business, and the date is recorded.

## All 24 checks

| Check | Status | Title |
| --- | --- | --- |
| 1 | Pass: the part the tool can measure | Everyone with full admin rights is listed, and cut to the people who should hold them. |
| 2 | Manual check | Every other admin role is listed and cut to need. |
| 3 | Manual check | Standing access held by an IT provider or reseller is listed, and removed where unjustified. |
| 4 | Manual check | An emergency account is created and handed to the business. |
| 5 | Pass | Multi-factor sign-in is required for everyone. |
| 6 | Pass | Text-message codes are off, and an authenticator app or passkey is on. |
| 7 | Pass | Older sign-in methods that skip multi-factor are blocked. |
| 8 | Manual check | Sign-in logs are read for the period the licence covers. |
| 9 | Manual check | Every registered application is listed with its permissions. |
| 10 | Pass: the part the tool can measure | Unused applications are removed. |
| 11 | Manual check | Permissions are cut to what each app uses. |
| 12 | Pass | User consent to new apps is restricted. |
| 13 | Pass | The domain lists which servers may send its mail (SPF). |
| 14 | Pass | Outgoing mail is signed (DKIM). |
| 15 | Pass | Fake email in the business's name is rejected, switched on in stages (DMARC). |
| 16 | Manual check | Every forwarding rule on every mailbox is listed, and suspicious ones are removed. |
| 17 | Pass | A record is kept of who opens each mailbox. |
| 18 | Manual check | Anti-phishing and link protection are reviewed. |
| 19 | Manual check | Every mailbox is copied every 15 minutes to locked storage outside Microsoft. |
| 20 | Manual check | The storage account is in the business's name, and its country is written in the scope. |
| 21 | Manual check | The time that copies are kept is set, and the key that writes them cannot read or delete them. |
| 22 | Manual check | SharePoint and OneDrive are covered the same way. |
| 23 | Manual check | A daily signal and any failures are sent to an address outside Microsoft 365. |
| 24 | Manual check | One mailbox is restored with the business, and the date is recorded. |

## A. Accounts and sign-in

### 1. Everyone with full admin rights is listed, and cut to the people who should hold them.

- Status: **Pass: the part the tool can measure**
- Still to confirm: The tool cannot tell whether each person should hold the role. Review the list with the business.

The number of users is within the range 2 to 4.

Evidence:

- Users holding Global Administrator: 2.
  - Ada Example (ada@example.com) \[active\]
  - Emergency Access (emergency@contoso.onmicrosoft.com) \[active\]

- How it is checked: Partly automated. Microsoft Graph: directory role assignments and eligible assignments.
- Related CIS reference: CIS 1.1.3

### 2. Every other admin role is listed and cut to need.

- Status: **Manual check**
- Still to confirm: The tool cannot tell whether a role is still needed. Confirm each holder with the business. Do not take a role from an application, or from an account that no person uses, before you know what it does: the service behind it can stop. Leave the role Directory Synchronization Accounts alone if you synchronise your directory from a server in the office. Then remove the roles that are no longer needed, one at a time, and write down each one, so that you can give it back.

The tool lists the roles.

Evidence:

- Other admin roles held by people, groups or applications of this tenant: 1. Assignments: 1.
  - Exchange Administrator: Ben Example (ben@example.com) \[active\]

- How it is checked: Partly automated. Microsoft Graph: directory role assignments and eligible assignments.

### 3. Standing access held by an IT provider or reseller is listed, and removed where unjustified.

- Status: **Manual check**
- Still to confirm: The tool cannot read every kind of partner access. In the Microsoft 365 admin centre, open Settings, then Partner relationships. List each partner and the roles it holds, and agree any change with the provider.

No sign of provider access was found in the data the tool can read. This does not show that there is none.

Evidence:

- Cross-tenant partners marked as a service provider: 0.
- Role assignments held by a principal that is not in this tenant: 0.

- How it is checked: Partly automated. Microsoft Graph: cross-tenant access policy partners, and role assignments held by principals outside the tenant.

### 4. An emergency account is created and handed to the business.

- Status: **Manual check**
- Still to confirm: The tool cannot prove that an emergency account exists, is stored safely or has been handed to the business. Confirm this by hand. CIS recommends two such accounts.

These accounts look like emergency accounts, because they are cloud-only Global Administrators excluded from the policies that require multi-factor sign-in. This is an inference, not proof. An excluded account needs strong sign-in protection of its own.

Evidence:

- Cloud-only users with an active Global Administrator assignment: 2.
  - Ada Example (ada@example.com) \[active\]
  - Emergency Access (emergency@contoso.onmicrosoft.com) \[active\]
- Of these, signing in on the tenant's onmicrosoft.com domain: 1.
- Possible emergency accounts: 1.
  - Possible emergency account: Emergency Access (emergency@contoso.onmicrosoft.com) \[active\]

- How it is checked: Partly automated. Microsoft Graph: Global Administrator assignments and Conditional Access exclusions. Inferred only.
- Related CIS reference: CIS 1.1.2

### 5. Multi-factor sign-in is required for everyone.

- Status: **Pass**
- Still to confirm: Any account left out is a gap. Review each exclusion, and confirm that it is recorded and protected in another way. The tool does not read the older per-user multi-factor settings. Look at those by hand.

An enabled policy requires multi-factor sign-in for all users and all apps.

Evidence:

- Security defaults are off.
- Conditional Access policies read: 2.
- Enabled policy for all users and all apps: 'Require MFA for all users', excludes 1 user.

- How it is checked: Automated. Microsoft Graph: security defaults and Conditional Access policies.
- Related CIS reference: CIS 5.2.2
- Licence: Conditional Access needs Microsoft Entra ID P1. Without it, security defaults are the option that is available.

### 6. Text-message codes are off, and an authenticator app or passkey is on.

- Status: **Pass**

Text-message codes are off, and an authenticator app or passkey is on. Authenticator codes and prompts can still be shared or approved by mistake. Passkeys resist fake sign-in pages.

Evidence:

- Text-message codes (SMS): disabled.
- Voice calls: disabled.
- Microsoft Authenticator app: enabled.
- Passkeys (FIDO2 security keys): enabled.
- Move from the older method settings: complete. Only this policy decides which methods are allowed.
- Users with a mobile phone registered as a sign-in method: 0 of 3.

- How it is checked: Automated. Microsoft Graph: authentication methods policy and the user registration report.
- Related CIS reference: CIS 5.2.3
- Licence: The registration report needs Microsoft Entra ID P1. The policy itself can be read without it.

### 7. Older sign-in methods that skip multi-factor are blocked.

- Status: **Pass**
- Still to confirm: Review any excluded account, such as one used by an office scanner.

An enabled Conditional Access policy blocks older sign-in methods for all users and all apps.

Evidence:

- Security defaults are off.
- Enabled blocking policy: 'Block legacy authentication', client types exchangeActiveSync, other, no exclusions.
- Interactive sign-ins with an older method in the logs read: 0, of which successful: 0. Sign-ins that are not interactive are not read.

- How it is checked: Automated. Microsoft Graph: security defaults, Conditional Access policies and sign-in logs.
- Related CIS reference: CIS 5.2.2.3
- Licence: Conditional Access and sign-in logs need Microsoft Entra ID P1. Without it, security defaults block older sign-in methods.

### 8. Sign-in logs are read for the period the licence covers.

- Status: **Manual check**
- Still to confirm: A person must read the logs and look for sign-ins from unexpected places or apps. Finding nothing does not prove that nothing happened. If you find a sign-in that nobody can explain, download the logs the same day, because Microsoft deletes them after 30 days, or after seven without Microsoft Entra ID P1 or P2. Do not delete the account.

The tool gives a summary of interactive sign-ins only.

Evidence:

- Period requested: 2026-10-31T09:00:00Z to 2026-11-30T09:00:00Z.
- Interactive sign-ins read: 3. Ended with an error code: 1.
- Countries seen: GB (3).
- Sign-ins with an older method: 0.

- How it is checked: Partly automated. Microsoft Graph: interactive sign-in logs. Summary only.
- Licence: Reading sign-in logs through Microsoft Graph needs Microsoft Entra ID P1 or P2. How far back the logs go depends on the licence.

## B. Applications

### 9. Every registered application is listed with its permissions.

- Status: **Manual check**
- Still to confirm: The tool does not show who approved each application. Record that with the business. A person must judge whether each application should be there. The tool does not read the application permissions of Microsoft's own applications. It lists only what they may do in the name of a user.

The tool lists the applications and what they can reach.

Evidence:

- App registrations created in this tenant: 1.
- Applications listed: 1. Of these, Microsoft's own: 0. Other Microsoft applications, with no delegated permissions, are not listed: 212.
- Applications with application permissions: 0.
- Applications with delegated permissions for all users: 1. With delegated permissions for single users: 0.

Each application is in the table "Applications in this tenant".

- How it is checked: Partly automated. Microsoft Graph: app registrations, service principals, application permissions and delegated permission grants.
- Related CIS reference: CIS 5.1.5 (related section, not an exact match)

### Applications in this tenant

Checks 9, 10 and 11 all use this table. Applications with broad access across the tenant and no recent sign-in come first. A permission in bold is on the tool's list of broad permissions. The short ID is the start of the application ID. It tells two applications with one name apart.

| Application | Short ID | Publisher | Application permissions | Delegated permissions, and who consented | Last sign-in |
| --- | --- | --- | --- | --- | --- |
| Invoice Sync | cccccccc | This tenant | None | Microsoft Graph: User.Read, openid, profile. Consented by an administrator, for all users | 25 November 2026 |


### 10. Unused applications are removed.

- Status: **Pass: the part the tool can measure**
- Still to confirm: A recent sign-in does not show that the application is still wanted. Confirm that each one is.

Every enabled application not owned by Microsoft has signed in during the last 90 days, or was created during that time.

Evidence:

- Enabled applications not owned by Microsoft: 1.
- With no sign-in in the last 90 days: 0.
- The date is the newest of every kind of sign-in the report gives: for a person or as the application itself, and as the client or as the resource.

Each application is in the table "Applications in this tenant".

- How it is checked: Partly automated. Microsoft Graph: service principal sign-in activity (beta endpoint) and app registration credential dates.
- Related CIS reference: CIS 5.1.5 (related section, not an exact match)
- Licence: Application sign-in activity needs Microsoft Entra ID P1 or P2. It is read from a beta Microsoft Graph endpoint, which can change.

### 11. Permissions are cut to what each app uses.

- Status: **Manual check**
- Still to confirm: The tool cannot see which permissions an application uses. A person must compare what each application has with what it needs. The tool does not read the application permissions of Microsoft's own applications. It lists only what they may do in the name of a user.

No permission on the tool's list of broad permissions was found. The list is not complete.

Evidence:

- Applications with a broad tenant-wide permission: 0. Of these, Microsoft's own: 0.
- Applications with a broad permission that single users gave for themselves: 0.

Each application is in the table "Applications in this tenant".

- How it is checked: Partly automated. Microsoft Graph: application permissions and delegated permission grants.
- Related CIS reference: CIS 5.1.5 (related section, not an exact match)

### 12. User consent to new apps is restricted.

- Status: **Pass**
- Still to confirm: Restricting new consent does not remove access already given. See checks 9 to 11.

Users cannot approve an application for themselves.

Evidence:

- User consent policies assigned: none.
- Users can ask an administrator to approve an application: yes. The admin consent request workflow is on.

- How it is checked: Automated. Microsoft Graph: authorization policy and admin consent request policy.
- Related CIS reference: CIS 5.1.5 (related section, not an exact match)

## C. Mail

### 13. The domain lists which servers may send its mail (SPF).

- Status: **Pass**
- Still to confirm: The tool cannot tell whether the record lists every service the business uses to send email. SPF alone does not protect the sender address that people see. The tool does not open the records that this one includes. A fault in one of them, or more than 10 DNS lookups in all, can make receivers treat the whole record as an error.

Every domain that was checked has one SPF record, and the record tells receivers to distrust other servers.

Evidence:

- \[Pass\] example.com: v=spf1 include:spf.protection.outlook.com -all

- How it is checked: Automated. DNS: TXT records of each verified domain. The tool checks that each domain has one SPF record that ends in -all or \~all, that the record holds no mistake that receivers treat as an error, and that it does not allow a very large range of addresses.

### 14. Outgoing mail is signed (DKIM).

- Status: **Pass**
- Still to confirm: A domain that sends through another service may sign with other selectors, which the tool does not see. A signature does not prove that a message is safe.

Outgoing mail is signed for every domain that was checked: both Microsoft 365 selectors publish a key, and signing is switched on.

Evidence:

- \[Pass\] example.com: selector1 and selector2 each publish a key. Signing is switched on in Exchange Online.

- How it is checked: Automated. DNS: selector1 and selector2 records of each verified domain. Exchange Online: DKIM signing configuration. The tool looks only for the two Microsoft 365 selectors, selector1 and selector2. A domain passes only when both publish a key that receivers use and Exchange Online says that signing is switched on for it.

### 15. Fake email in the business's name is rejected, switched on in stages (DMARC).

- Status: **Pass**
- Still to confirm: Fix genuine senders before asking receivers to reject. DMARC does not stop lookalike domains, and each receiver decides how to act on it.

Every domain that was checked tells receivers to reject fake mail: the DMARC policy is reject for all mail.

Evidence:

- \[Pass\] example.com: p=reject. Record: v=DMARC1; p=reject; rua=mailto:dmarc@example.com

- How it is checked: Automated. DNS: \_dmarc TXT record of each verified domain. The check passes only when the policy is reject for all mail, for every subdomain, and the record is not in test mode. A policy of none or quarantine is a step on the way, so it is reported as a warning.

### 16. Every forwarding rule on every mailbox is listed, and suspicious ones are removed.

- Status: **Manual check**
- Still to confirm: The tool does not ask Exchange Online for hidden inbox rules, so it does not see them. Microsoft documents that the command for inbox rules does not work with the Global Reader role. With that role, an empty answer does not show that there are no rules. To look, a person with the Exchange Administrator role can run this in Exchange Online PowerShell for each mailbox, with its own address: Get-InboxRule -Mailbox person@example.com -IncludeHidden \| Format-List Name, Enabled, ForwardTo, ForwardAsAttachmentTo, RedirectTo. It only reads. A hidden rule is not by itself a sign of an attack: look at where it sends mail. Record a suspicious rule as evidence before removing it.

No forwarding was found in the mailbox settings, inbox rules or transport rules that the tool read. Inbox rules can be hidden, and the tool does not read those, so this is not a pass.

Evidence:

- Mailboxes read: 4.
- Forwarding to an address outside the business: 0.
- Forwarding to a recipient the tool could not place: 0.
- Forwarding inside the business: 0.
- Outbound spam policy 'Default': automatic forwarding to outside addresses is blocked by this policy (mode Off).

- How it is checked: Partly automated. Exchange Online: mailbox forwarding settings, inbox rules, transport rules and outbound spam policy.
- Related CIS reference: CIS 6.2.1

### 17. A record is kept of who opens each mailbox.

- Status: **Pass**
- Still to confirm: The tool does not check which actions are recorded, or how long the records are kept. Microsoft does not support this record for room and equipment mailboxes.

Mailbox auditing is on for the organisation, no mailbox of the business that the tool read has it switched off, and no account bypasses it.

Evidence:

- Mailbox auditing is on for the organisation.
- Mailboxes read: 4. Mailboxes of the business, such as people's and shared ones: 3. Mailboxes that Microsoft 365 makes for itself: 1.
- Mailboxes of the business with auditing switched off on the mailbox: 0 of 3.
- Mailboxes that Microsoft 365 makes for itself with auditing switched off on the mailbox: 1 of 1. These do not count against this check.
  - DiscoverySearchMailbox\{BBBBBBBB-1111-2222-3333-444444444444\}@contoso.onmicrosoft.com (discovery search mailbox)
- Accounts whose mailbox access is not recorded (audit bypass): 0.

- How it is checked: Automated. Exchange Online: organisation configuration, mailbox audit settings and audit bypass associations.
- Related CIS reference: CIS 6.1
- Licence: Which actions are recorded, and for how long, depend on the licence and settings.

### 18. Anti-phishing and link protection are reviewed.

- Status: **Manual check**
- Still to confirm: A person must review them against what the licence offers, and say if something needs a different one. No filter catches everything.

Spoof intelligence is on in the default anti-phishing policy, and at least one Safe Links policy has email on. This does not show that everybody is covered: a custom or preset policy comes before the default one, and the tool does not read to whom a policy applies. Look at each policy in the list that has one of the two off.

Evidence:

- Anti-phishing policies: 1.
  - Anti-phishing policy 'Office365 AntiPhish Default' (the default policy): spoof intelligence on, mailbox intelligence on, phishing threshold 1 (standard).
- Mailbox intelligence and the phishing threshold are used only with Microsoft Defender for Office 365.
- Safe Links policies: 1.
  - Safe Links policy 'Built-In Protection Policy': email on, Teams on, Office apps on, people may not open the original address from the warning page.

- How it is checked: Partly automated. Exchange Online: anti-phishing policies, Safe Links policies and rules. The tool lists the settings. It tests two of them: whether spoof intelligence is on in the default anti-phishing policy, and whether a Safe Links policy covers email.
- Related CIS reference: CIS 2.1
- Licence: Safe Links and the stronger anti-phishing options need Microsoft Defender for Office 365. The basic anti-phishing policy is part of every Exchange Online licence.

## D. Backup and recovery

### Sign-off

The tool reads nothing for these checks, because the backup is outside the tenant. A person confirms each one and writes down who, when and what they saw.

To sign this table on paper, print the HTML report, report.html. It prints the table with room to write in.

| Check | Status | What to confirm | Confirmed by | Date | Note |
| --- | --- | --- | --- | --- | --- |
| 19. Every mailbox is copied every 15 minutes to locked storage outside Microsoft. | Manual check | In the backup product, confirm that every mailbox is included, that copies run every 15 minutes, that the storage is outside Microsoft, and that a lock period is set on the storage. If there is no lock yet, ask the maker of the backup product first how to set it: some products cannot write to locked storage. After the change, confirm that the next copy finished. |  |  |  |
| 20. The storage account is in the business's name, and its country is written in the scope. | Manual check | Confirm with the storage provider that the account belongs to the business. Confirm that the scope document names the country where the copies are kept. |  |  |  |
| 21. The time that copies are kept is set, and the key that writes them cannot read or delete them. | Manual check | In the storage settings, confirm the time that copies are kept. Confirm that the key used to write copies has no right to read or delete them. Confirm that the storage administrator account has strong sign-in protection. Do not take rights away from a key that is in use before the maker of the backup product says that it can work without them. Do not shorten the time that copies are kept before you know which copies that deletes, and before you have restored one mailbox, to a separate place, from a copy that stays. After any change, confirm that the next copy finished, and restore one mailbox to a separate place, never over the live mailbox, as in check 24. |  |  |  |
| 22. SharePoint and OneDrive are covered the same way. | Manual check | In the backup product, confirm that SharePoint sites and OneDrive accounts are included, that their copies are locked like those of mail, and that they are kept at least as long. If they are kept longer than mail, leave that as it is. |  |  |  |
| 23. A daily signal and any failures are sent to an address outside Microsoft 365. | Manual check | Confirm that the daily signal and failure messages go to an address that is not hosted in this Microsoft 365 tenant. Confirm that someone reads them. |  |  |  |
| 24. One mailbox is restored with the business, and the date is recorded. | Manual check | Restore one mailbox with the business to a separate place, never over the live mailbox. Open some messages to see that they are complete, and record the date. A restore test covers that mailbox on that date only, so repeat it. |  |  |  |

## About the CIS references

CIS numbers refer to the CIS Microsoft 365 Foundations Benchmark. They are related references, not a full mapping. A related number does not mean that a check meets the whole recommendation. Numbers can change between versions of the benchmark.

---

Made with Microsoft 365 Checklist Reader by Nexa Core Security. Not made or endorsed by Microsoft. The 24-point checklist is by Nexa Core Security.
