# Microsoft 365 checklist report

Example Supplies Ltd. Read on 30 November 2026, 09:00 UTC.

## In plain words

9 checks failed, 6 need a look, 1 could not be read and 8 need a person to check.

First, check 5: Before you change anything, test that every administrator, and the emergency account, can sign in with a second step. If there is no emergency account, set one up first. Move anything that signs in with an older method, such as an office scanner. Look also for devices and programs where you type a code on another device to sign in. Security defaults block both. A backup or a script that signs in with a person's account and password stops too, whichever way you choose. Then choose one way. If you already have Conditional Access policies, stay with Conditional Access: do not switch them off for security defaults. Security defaults, which need no extra licence: make sure that the Microsoft Authenticator app is on for everyone, and leave every other method on. Tell people that they must set up a second step at their next sign-in. Then switch security defaults on. They cover the emergency account too. Or a Conditional Access policy, which needs Microsoft Entra ID P1: leave out the emergency account, and the account that synchronises your directory if you have one. Start in report-only mode, look at the result, and only then switch the policy on.

Then, check 1: Bring the number of Global Administrators to between 2 and 4. Emergency accounts count, and they stay: Microsoft recommends two. If there is none, set one up first. Before you take the role from anyone, find out what the account is used for: a backup or your IT provider may depend on it, and a smaller role may be enough. Test that you and the emergency account can sign in, and that both hold the role. Then change one account at a time.

13 more checks need attention. They are listed under "What to look at first".

Parts of the read were missed, so this report is not complete.

**This report holds details of the tenant. Store it privately.**

A passing report does not mean that the tenant is secure. The checklist is a procedure, not a result. The tool reads settings at one moment. It cannot see everything, and it does not show whether someone has already got in.

## About this read

- Tenant: Example Supplies Ltd
- Default domain: example.org
- Tenant ID: 00000000-0000-0000-0000-00000000bbbb
- Data read on: 30 November 2026, 09:00 UTC
- Read by: not recorded
- Tool: Microsoft 365 Checklist Reader. Read with version 0.1.0. Evaluated with version 0.2.3 on DATE.
- Options: Sign-in logs: the last 30 days, up to 5000 entries. Exchange Online: included. DNS lookups: included.
- Steps not read: the report of registered sign-in methods and sign-in logs; eligible (just in time) role assignments.

## Summary

9 checks failed, 6 need a look, 1 could not be read and 8 need a person to check.

| Status | Checks | Meaning |
| --- | --- | --- |
| Fail | 9 | The tool found a setting that does not meet the check. |
| Warning | 6 | The tool found something that needs a person to look at it. |
| Error | 0 | The check could not be evaluated because of a fault in the tool. Tell the person who ran the tool. |
| Not available | 1 | The data could not be read, for example because of a missing permission or licence, or a skipped step. |
| Manual check | 8 | The tool cannot prove this. A person must check it. Any facts the tool could read are listed. |
| Pass | 0 | The part the tool can measure meets the check. Read the detail for what a person must still confirm. |

## What to look at first

- **Check 5 failed: multi-factor sign-in is not required for everyone.** Before you change anything, test that every administrator, and the emergency account, can sign in with a second step. If there is no emergency account, set one up first. Move anything that signs in with an older method, such as an office scanner. Look also for devices and programs where you type a code on another device to sign in. Security defaults block both. A backup or a script that signs in with a person's account and password stops too, whichever way you choose. Then choose one way. If you already have Conditional Access policies, stay with Conditional Access: do not switch them off for security defaults. Security defaults, which need no extra licence: make sure that the Microsoft Authenticator app is on for everyone, and leave every other method on. Tell people that they must set up a second step at their next sign-in. Then switch security defaults on. They cover the emergency account too. Or a Conditional Access policy, which needs Microsoft Entra ID P1: leave out the emergency account, and the account that synchronises your directory if you have one. Start in report-only mode, look at the result, and only then switch the policy on.
- **Check 1 failed: the number of Global Administrators is outside the range the tool uses.** Bring the number of Global Administrators to between 2 and 4. Emergency accounts count, and they stay: Microsoft recommends two. If there is none, set one up first. Before you take the role from anyone, find out what the account is used for: a backup or your IT provider may depend on it, and a smaller role may be enough. Test that you and the emergency account can sign in, and that both hold the role. Then change one account at a time.
- **Check 7 failed: older sign-in methods that skip multi-factor are not blocked.** Move what still uses an older sign-in method to a newer one. Look in the sign-in logs, and ask about scanners and about programs that send or fetch mail. Microsoft starts to switch off password sign-in for devices and programs that send mail (SMTP AUTH) at the end of January 2027, so a scanner can stop without anyone changing a setting: look for such devices now. Then block the older methods in one of two ways. A Conditional Access policy: leave the emergency account out, as Microsoft recommends, start in report-only mode, read the result, test that the emergency account can sign in, and only then switch it on. Or security defaults: they also ask everyone for a second step, so follow the steps of check 5 first.
- **Check 16 needs a look: mail is forwarded outside the business, or to a place the tool could not identify.** Ask the owner of each mailbox, by phone or in person, not by email, whether the forwarding is wanted. If it is not, or if nobody knows, treat it as a possible break-in and work in this order. 1. Record the rule or setting, for example with a screenshot. 2. Block sign-in for that account, but first test that a Global Administrator can still sign in without it. If not, see below. A program or a scanner that signs in with it will stop. 3. Sign it out of every session. 4. Switch the rule off, but do not delete it. 5. Save the sign-in logs and get help. Look again the same day and the next day whether the forwarding has come back. Delete nothing until you have help. If no Global Administrator can sign in without this account, do not block it, or you may lock yourselves out. If you have an emergency account that works, first sign in with that one, and then block the other. If not, use a device you trust: change the password, record and then remove the sign-in methods and app passwords you do not know, sign the account out of every session, and then switch the rule off. Look for administrators and applications you do not know, and get help the same day. A transport rule belongs to no mailbox: record it, look in the audit log who made or changed it, check who holds an administrator role, and then switch it off.
- **Check 2 needs a look: a guest or an unidentified holder has an admin role.** Find out who the guest or unidentified holder of an admin role is, and what the role is used for. It may be your IT provider. Take a role away only after that, one at a time, and write down which one it was.

### Also needs attention

- Check 3 needs a look: there are signs that an IT provider or reseller has standing access.
- Check 6 failed: text-message codes are still on, or no authenticator app or passkey is on.
- Check 12 failed: users can approve new applications on their own.
- Check 11 needs a look: some applications hold broad permissions.
- Check 17 failed: mailbox auditing is switched off for the organisation.
- Check 15 failed: a domain has no usable DMARC record.
- Check 13 failed: a domain has no usable SPF record.
- Check 14 failed: outgoing mail is not signed (DKIM) for a domain.
- Check 18 needs a look: an anti-phishing or link protection setting needs attention.
- Check 10 needs a look: some applications have had no sign-in for a long time.

## Parts of the read that were missed

The report is not complete. These parts were not read, so the checks named here are missing or say less than they could.

- **Not read: the report of registered sign-in methods and sign-in logs.** The tenant licence does not include this data. Microsoft Entra ID P1 or P2 is needed. This affects checks 6, 7 and 8.
- **Not read: eligible (just in time) role assignments.** They need Microsoft Entra ID P2. The lists show active assignments only. This affects checks 1 and 2.

## All 24 checks

| Check | Status | Title |
| --- | --- | --- |
| 1 | Fail | Everyone with full admin rights is listed, and cut to the people who should hold them. |
| 2 | Warning | Every other admin role is listed and cut to need. |
| 3 | Warning | Standing access held by an IT provider or reseller is listed, and removed where unjustified. |
| 4 | Manual check | An emergency account is created and handed to the business. |
| 5 | Fail | Multi-factor sign-in is required for everyone. |
| 6 | Fail | Text-message codes are off, and an authenticator app or passkey is on. |
| 7 | Fail | Older sign-in methods that skip multi-factor are blocked. |
| 8 | Not available | Sign-in logs are read for the period the licence covers. |
| 9 | Manual check | Every registered application is listed with its permissions. |
| 10 | Warning | Unused applications are removed. |
| 11 | Warning | Permissions are cut to what each app uses. |
| 12 | Fail | User consent to new apps is restricted. |
| 13 | Fail | The domain lists which servers may send its mail (SPF). |
| 14 | Fail | Outgoing mail is signed (DKIM). |
| 15 | Fail | Fake email in the business's name is rejected, switched on in stages (DMARC). |
| 16 | Warning | Every forwarding rule on every mailbox is listed, and suspicious ones are removed. |
| 17 | Fail | A record is kept of who opens each mailbox. |
| 18 | Warning | Anti-phishing and link protection are reviewed. |
| 19 | Manual check | Every mailbox is copied every 15 minutes to locked storage outside Microsoft. |
| 20 | Manual check | The storage account is in the business's name, and its country is written in the scope. |
| 21 | Manual check | The time that copies are kept is set, and the key that writes them cannot read or delete them. |
| 22 | Manual check | SharePoint and OneDrive are covered the same way. |
| 23 | Manual check | A daily signal and any failures are sent to an address outside Microsoft 365. |
| 24 | Manual check | One mailbox is restored with the business, and the date is recorded. |

## A. Accounts and sign-in

### 1. Everyone with full admin rights is listed, and cut to the people who should hold them.

- Status: **Fail**

Fewer than 2 users hold Global Administrator. Losing one account could lock the business out. The tool uses the range 2 to 4, as in the related CIS recommendation.

Next step: Bring the number of Global Administrators to between 2 and 4. Emergency accounts count, and they stay: Microsoft recommends two. If there is none, set one up first. Before you take the role from anyone, find out what the account is used for: a backup or your IT provider may depend on it, and a smaller role may be enough. Test that you and the emergency account can sign in, and that both hold the role. Then change one account at a time.

Evidence:

- Users holding Global Administrator: 1.
  - Cara Example (cara@example.org) \[active\]
- Eligible assignments were not read.

- How it is checked: Partly automated. Microsoft Graph: directory role assignments and eligible assignments.
- Related CIS reference: CIS 1.1.3
- Licence: Eligible (just in time) role assignments need Microsoft Entra ID P2. They were not read, so the list shows active assignments only.

### 2. Every other admin role is listed and cut to need.

- Status: **Warning**
- Still to confirm: The tool cannot tell whether a role is still needed. A person must confirm each one.

A guest or another outside account, or a principal the tool could not identify, holds an admin role. Review these first.

Next step: Find out who the guest or unidentified holder of an admin role is, and what the role is used for. It may be your IT provider. Take a role away only after that, one at a time, and write down which one it was.

Evidence:

- Other admin roles held by people, groups or applications of this tenant: 2. Assignments: 2.
  - Helpdesk Administrator: 99999999-9999-9999-9999-999999999999 \[active, not identified in this tenant\]
  - User Administrator: Outside Helper (helper\_example.net\#EXT\#@fabrikam.onmicrosoft.com) \[active, guest\]
- Roles held by Microsoft's own services: 2. Microsoft sets these up so that its services work. They are not counted above.
  - A role that Microsoft Graph gives no name for (ID ffffffff): Example Portal Service \[Microsoft service\]
  - Directory Readers: Example Sync Service \[Microsoft service\]
- Eligible assignments were not read.

- How it is checked: Partly automated. Microsoft Graph: directory role assignments and eligible assignments.
- Licence: Eligible (just in time) role assignments need Microsoft Entra ID P2. They were not read, so the list shows active assignments only.

### 3. Standing access held by an IT provider or reseller is listed, and removed where unjustified.

- Status: **Warning**
- Still to confirm: The tool cannot read every kind of partner access. In the Microsoft 365 admin centre, open Settings, then Partner relationships. List each partner and the roles it holds, and agree any change with the provider.

Signs of provider access were found. Confirm that each one is justified.

Next step: Ask the business what each provider does, and whether that is still wanted. Before you remove any access, make sure that at least one person in the business holds a Global Administrator account, and test that this account can sign in. Agree the date with the provider, and ask what stops when its access ends. Only then remove it.

Evidence:

- Cross-tenant partners marked as a service provider: 1.
  - Service provider tenant: 00000000-0000-0000-0000-00000000cccc
- Role assignments held by a principal that is not in this tenant: 1.
  - Helpdesk Administrator: held by a principal with the ID 99999999-9999-9999-9999-999999999999.

- How it is checked: Partly automated. Microsoft Graph: cross-tenant access policy partners, and role assignments held by principals outside the tenant.

### 4. An emergency account is created and handed to the business.

- Status: **Manual check**
- Still to confirm: The tool cannot prove that an emergency account exists, is stored safely or has been handed to the business. Confirm this by hand. CIS recommends two such accounts.

The tool infers an emergency account from Conditional Access exclusions. That is not possible in this tenant.

Evidence:

- Cloud-only users with an active Global Administrator assignment: 1.
  - Cara Example (cara@example.org) \[active\]
- Of these, signing in on the tenant's onmicrosoft.com domain: 0.
- No enabled Conditional Access policy requires multi-factor sign-in for all users, so there is no exclusion to look for.

- How it is checked: Partly automated. Microsoft Graph: Global Administrator assignments and Conditional Access exclusions. Inferred only.
- Related CIS reference: CIS 1.1.2

### 5. Multi-factor sign-in is required for everyone.

- Status: **Fail**
- Still to confirm: The tool does not read the older per-user multi-factor settings. Look at those by hand.

Security defaults are off, and no enabled Conditional Access policy requires multi-factor sign-in for all users and all apps. A report-only policy does not require anything.

Next step: Before you change anything, test that every administrator, and the emergency account, can sign in with a second step. If there is no emergency account, set one up first. Move anything that signs in with an older method, such as an office scanner. Look also for devices and programs where you type a code on another device to sign in. Security defaults block both. A backup or a script that signs in with a person's account and password stops too, whichever way you choose. Then choose one way. If you already have Conditional Access policies, stay with Conditional Access: do not switch them off for security defaults. Security defaults, which need no extra licence: make sure that the Microsoft Authenticator app is on for everyone, and leave every other method on. Tell people that they must set up a second step at their next sign-in. Then switch security defaults on. They cover the emergency account too. Or a Conditional Access policy, which needs Microsoft Entra ID P1: leave out the emergency account, and the account that synchronises your directory if you have one. Start in report-only mode, look at the result, and only then switch the policy on.

Evidence:

- Security defaults are off.
- Conditional Access policies read: 1.
  - Report-only policy, not enforced: 'MFA for everyone (testing)'.

- How it is checked: Automated. Microsoft Graph: security defaults and Conditional Access policies.
- Related CIS reference: CIS 5.2.2
- Licence: Conditional Access needs Microsoft Entra ID P1. Without it, security defaults are the option that is available.

### 6. Text-message codes are off, and an authenticator app or passkey is on.

- Status: **Fail**
- Still to confirm: Microsoft starts to end its own text-message and voice codes on 1 February 2027, in stages, and on 1 July 2027 for Global Administrators and external users. Guest accounts made inside the tenant, and people who may become Global Administrator but have not switched the role on, belong to the February group. Help people to register another method before then. When the change has reached a tenant, the codes stop counting for a forgotten password after 50 days. Dates as published in December 2026: check them with Microsoft.

Text-message codes are enabled in the authentication methods policy. Move people to an authenticator app or passkey in groups, and test that the emergency account can sign in, so that nobody is locked out. Switch text messages off only after that, and only if security defaults will stay off.

Next step: Move people to an authenticator app or a passkey. A passkey can also be a security key, for a person with no smartphone. Look in the policy that the new method is on for that person, or for a group that the person is in. Test that each person, and each emergency account, can sign in with it everywhere they work: also the VPN and Remote Desktop, where a passkey may not work. Test that people can still reset a forgotten password. Only then switch text-message codes off, and only if security defaults will stay off. From 1 February 2027, Microsoft ends its own codes in stages. After that, leave the setting on while anyone has only a phone number: they need it to register a passkey. If you switch security defaults on, leave every method on.

Evidence:

- Text-message codes (SMS): enabled.
- Voice calls: enabled.
- Microsoft Authenticator app: enabled.
- Passkeys (FIDO2 security keys): disabled.
- Move from the older method settings: not started. The older multi-factor and password reset settings still apply as well, so a method that is off in this policy may still be allowed there.
- The registration report was not read. The tenant licence does not include this data. Microsoft Entra ID P1 or P2 is needed.
- Security defaults are off.

- How it is checked: Automated. Microsoft Graph: authentication methods policy and the user registration report.
- Related CIS reference: CIS 5.2.3
- Licence: The registration report needs Microsoft Entra ID P1. The policy itself can be read without it.

### 7. Older sign-in methods that skip multi-factor are blocked.

- Status: **Fail**

Security defaults are off, and no enabled Conditional Access policy blocks both Exchange ActiveSync and other older clients for all users. Before blocking, look for anything that still uses them, such as an office scanner.

Next step: Move what still uses an older sign-in method to a newer one. Look in the sign-in logs, and ask about scanners and about programs that send or fetch mail. Microsoft starts to switch off password sign-in for devices and programs that send mail (SMTP AUTH) at the end of January 2027, so a scanner can stop without anyone changing a setting: look for such devices now. Then block the older methods in one of two ways. A Conditional Access policy: leave the emergency account out, as Microsoft recommends, start in report-only mode, read the result, test that the emergency account can sign in, and only then switch it on. Or security defaults: they also ask everyone for a second step, so follow the steps of check 5 first.

Evidence:

- Security defaults are off.
- Sign-in logs were not read, so the tool could not look for sign-ins with an older method. The tenant licence does not include this data. Microsoft Entra ID P1 or P2 is needed.

- How it is checked: Automated. Microsoft Graph: security defaults, Conditional Access policies and sign-in logs.
- Related CIS reference: CIS 5.2.2.3
- Licence: Conditional Access and sign-in logs need Microsoft Entra ID P1. Without it, security defaults block older sign-in methods.

### 8. Sign-in logs are read for the period the licence covers.

- Status: **Not available**

Sign-in logs could not be read, so this check was not evaluated. The tenant licence does not include this data. Microsoft Entra ID P1 or P2 is needed.

- How it is checked: Partly automated. Microsoft Graph: interactive sign-in logs. Summary only.
- Licence: Reading sign-in logs through Microsoft Graph needs Microsoft Entra ID P1 or P2. How far back the logs go depends on the licence.

## B. Applications

### 9. Every registered application is listed with its permissions.

- Status: **Manual check**
- Still to confirm: The tool does not show who approved each application. Record that with the business. A person must judge whether each application should be there. The tool does not read the application permissions of Microsoft's own applications. It lists only what they may do in the name of a user.

The tool lists the applications and what they can reach.

Evidence:

- App registrations created in this tenant: 1.
- Applications listed: 9. Of these, Microsoft's own: 2. Other Microsoft applications, with no delegated permissions, are not listed: 180.
- Applications with application permissions: 2.
- Applications with delegated permissions for all users: 5. With delegated permissions for single users: 1.

Each application is in the table "Applications in this tenant".

- How it is checked: Partly automated. Microsoft Graph: app registrations, service principals, application permissions and delegated permission grants.
- Related CIS reference: CIS 5.1.5 (related section, not an exact match)

### Applications in this tenant

Checks 9, 10 and 11 all use this table. Applications with broad access across the tenant and no recent sign-in come first. A permission in bold is on the tool's list of broad permissions. The short ID is the start of the application ID. It tells two applications with one name apart.

| Application | Short ID | Publisher | Application permissions | Delegated permissions, and who consented | Last sign-in |
| --- | --- | --- | --- | --- | --- |
| Graph Explorer (Microsoft application) | de8bc8b5 | Microsoft | None | Microsoft Graph: openid, profile, **Sites.ReadWrite.All**. Consented by an administrator, for all users | 10 January 2025, more than 90 days ago |
| Old Mail Migration | cccccccc | This tenant | Microsoft Graph: **Mail.ReadWrite**; Office 365 Exchange Online: **full\_access\_as\_app** | None | 1 February 2023, more than 90 days ago |
| Microsoft Graph Command Line Tools (Microsoft application. This tool signs in through it) | 14d82eec | Microsoft | None | Microsoft Graph: User.Read, offline\_access, openid, Directory.Read.All, **Directory.AccessAsUser.All**, **Directory.ReadWrite.All**, Policy.Read.All. Consented by an administrator, for all users | 29 November 2026 |
| Microsoft Graph Explorer Helper | cccc0008 | Another organisation | None | Microsoft Graph: **Files.Read.All**, offline\_access. Consented by an administrator, for all users | 21 November 2026 |
| Sales Connector | cccc0005 | Another organisation | Microsoft Graph: **Mail.Send**, User.Read.All; Office 365 Exchange Online: **Mail.Send**, **full\_access\_as\_app**; Windows Azure Active Directory: a permission the resource no longer names (ID eeeeeeee) | Microsoft Graph: User.Read, openid, profile, offline\_access, Calendars.Read, Calendars.Read.Shared, Contacts.Read, Contacts.Read.Shared, Tasks.Read, Tasks.Read.Shared, People.Read, Notes.Read, Notes.Read.All, Group.Read.All, Team.ReadBasic.All, Channel.ReadBasic.All, Chat.ReadBasic, Presence.Read, Presence.Read.All, MailboxSettings.Read, OnlineMeetings.Read, Place.Read.All, Reports.Read.All, Organization.Read.All. Consented by an administrator, for all users | 28 November 2026 |
| Sales Connector | cccccccc | Another organisation | None | Microsoft Graph: User.Read, openid. Consented by an administrator, for all users | 27 November 2026 |
| Calendar Helper | cccccccc | Another organisation | None | Microsoft Graph: Mail.Read, offline\_access. Consented by 2 users, each for themselves | 20 November 2026 |

No permissions granted (2): Old Notes Tool (ID cccc0006); Team Wiki (ID cccc0007)

### 10. Unused applications are removed.

- Status: **Warning**
- Still to confirm: Before removing one, confirm that nothing depends on it, switch its sign-in off first and wait. Some applications work without signing in.

Some applications show no recent sign-in. They may be unused.

Next step: Confirm that nothing depends on each application with no recent sign-in. Switch its sign-in off first, and wait at least a month, or longer if it may run once a quarter or once a year. Then remove it.

Evidence:

- Enabled applications not owned by Microsoft: 7.
- With no sign-in in the last 90 days: 2.
  - Old Mail Migration (ID cccccccc): last sign-in 1 February 2023.
  - Old Notes Tool (ID cccc0006): no sign-in recorded.
- The date is the newest of every kind of sign-in the report gives: for a person or as the application itself, and as the client or as the resource.
- App registrations whose secrets and certificates have all expired: Old Mail Migration (ID cccccccc).

Each application is in the table "Applications in this tenant".

- How it is checked: Partly automated. Microsoft Graph: service principal sign-in activity (beta endpoint) and app registration credential dates.
- Related CIS reference: CIS 5.1.5 (related section, not an exact match)
- Licence: Application sign-in activity needs Microsoft Entra ID P1 or P2. It is read from a beta Microsoft Graph endpoint, which can change.

### 11. Permissions are cut to what each app uses.

- Status: **Warning**
- Still to confirm: The tool cannot see which permissions an application uses. A person must compare what each application has with what it needs. The tool does not read the application permissions of Microsoft's own applications. It lists only what they may do in the name of a user.

Some applications hold permissions that reach mail, files or the directory across the whole tenant. Review these first. Some also hold a broad permission that single users gave for themselves.

Next step: Start at the top of the application table. First ask the supplier of each application what it needs, and compare. Before you take a permission away, record all the permissions that the application has: the admin center takes one away with a click, but cannot put it back. Take away one at a time, and test the application afterwards. A backup or a business program can stop without a message. If nobody knows the application, treat it as a possible break-in: record it, switch its sign-in off and get help. Do not delete it.

Evidence:

- Applications with a broad tenant-wide permission: 5. Of these, Microsoft's own: 2.
- A Microsoft application is listed when it holds a broad permission for all users. The application is Microsoft's, but the grant was made in this tenant, and anyone who signs in through the application can use it.
- Applications with a broad permission that single users gave for themselves: 1.

Each application is in the table "Applications in this tenant".

- How it is checked: Partly automated. Microsoft Graph: application permissions and delegated permission grants.
- Related CIS reference: CIS 5.1.5 (related section, not an exact match)

### 12. User consent to new apps is restricted.

- Status: **Fail**
- Still to confirm: Restricting new consent does not remove access already given. See checks 9 to 11.

Users can give any application access to their own data without an administrator.

Next step: First switch on requests to an administrator, and name who answers them. Then stop users approving applications on their own.

Evidence:

- User consent policies assigned: 3.
  - Users may approve any application, for any permission that does not need an administrator. (Microsoft policy 'microsoft-user-default-legacy')
  - A policy that Microsoft ships, which this tool does not know. It lets users approve some applications. (Microsoft policy 'microsoft-user-default-future-example')
  - A custom policy made in this tenant. The tool cannot tell what it allows. To see it, open the Microsoft Entra admin centre, then Enterprise applications, then Consent and permissions. (Policy 'example-consent-policy-v1')
- Policies that let the owner of a team or a chat approve an application for it: 1. This check does not cover them.
  - Users can ask an administrator to approve an application: no. The admin consent request workflow is off.

- How it is checked: Automated. Microsoft Graph: authorization policy and admin consent request policy.
- Related CIS reference: CIS 5.1.5 (related section, not an exact match)

## C. Mail

### 13. The domain lists which servers may send its mail (SPF).

- Status: **Fail**
- Still to confirm: The tool cannot tell whether the record lists every service the business uses to send email. SPF alone does not protect the sender address that people see. The tool does not open the records that this one includes. A fault in one of them, or more than 10 DNS lookups in all, can make receivers treat the whole record as an error.

SPF is missing, holds a mistake, or allows any server, for: example.org.

Next step: Each domain needs exactly one SPF record. First list every service that sends mail for the domain. If there is no record, publish one. If there is one, change it. If there are several, put everything into one and remove the others. Do not add a second record: receivers treat two as an error, and mail can be rejected. The record names every service and ends in -all or \~all. Use \~all until you are sure that no service is missing. Keep it to 10 DNS lookups or fewer.

Evidence:

- \[Fail\] example.org: no SPF record.

- How it is checked: Automated. DNS: TXT records of each verified domain. The tool checks that each domain has one SPF record that ends in -all or \~all, that the record holds no mistake that receivers treat as an error, and that it does not allow a very large range of addresses.

### 14. Outgoing mail is signed (DKIM).

- Status: **Fail**
- Still to confirm: A domain that sends through another service may sign with other selectors, which the tool does not see. A signature does not prove that a message is safe.

DKIM signing is not in place for: example.org.

Next step: For each domain that sends mail, open the Microsoft Defender portal and copy the two DKIM records that it shows. Publish both, wait until they can be found, and then switch signing on.

Evidence:

- \[Fail\] example.org: DKIM signing is switched off in Exchange Online. Selectors with a key in DNS: 0.

- How it is checked: Automated. DNS: selector1 and selector2 records of each verified domain. Exchange Online: DKIM signing configuration. The tool looks only for the two Microsoft 365 selectors, selector1 and selector2. A domain passes only when both publish a key that receivers use and Exchange Online says that signing is switched on for it.

### 15. Fake email in the business's name is rejected, switched on in stages (DMARC).

- Status: **Fail**
- Still to confirm: Fix genuine senders before asking receivers to reject. DMARC does not stop lookalike domains, and each receiver decides how to act on it.

There is no usable DMARC record for: example.org.

Next step: If this is a subdomain, look first at the DMARC record of the main domain. It covers the subdomain too, so do not add a weaker record here. If there is no record for either, publish one for the main domain. Start with p=none and a report address.

Evidence:

- \[Fail\] example.org: no DMARC record.

- How it is checked: Automated. DNS: \_dmarc TXT record of each verified domain. The check passes only when the policy is reject for all mail, for every subdomain, and the record is not in test mode. A policy of none or quarantine is a step on the way, so it is reported as a warning.

### 16. Every forwarding rule on every mailbox is listed, and suspicious ones are removed.

- Status: **Warning**
- Still to confirm: The tool does not ask Exchange Online for hidden inbox rules, so it does not see them. Microsoft documents that the command for inbox rules does not work with the Global Reader role. With that role, an empty answer does not show that there are no rules. To look, a person with the Exchange Administrator role can run this in Exchange Online PowerShell for each mailbox, with its own address: Get-InboxRule -Mailbox person@example.com -IncludeHidden \| Format-List Name, Enabled, ForwardTo, ForwardAsAttachmentTo, RedirectTo. It only reads. A hidden rule is not by itself a sign of an attack: look at where it sends mail. Record a suspicious rule as evidence before removing it.

Mail is forwarded outside the business. Confirm with the owner of each mailbox that the forwarding is wanted. Some mail is also forwarded to a recipient that the tool could not place. Find out where each one leads.

Next step: Ask the owner of each mailbox, by phone or in person, not by email, whether the forwarding is wanted. If it is not, or if nobody knows, treat it as a possible break-in and work in this order. 1. Record the rule or setting, for example with a screenshot. 2. Block sign-in for that account, but first test that a Global Administrator can still sign in without it. If not, see below. A program or a scanner that signs in with it will stop. 3. Sign it out of every session. 4. Switch the rule off, but do not delete it. 5. Save the sign-in logs and get help. Look again the same day and the next day whether the forwarding has come back. Delete nothing until you have help. If no Global Administrator can sign in without this account, do not block it, or you may lock yourselves out. If you have an emergency account that works, first sign in with that one, and then block the other. If not, use a device you trust: change the password, record and then remove the sign-in methods and app passwords you do not know, sign the account out of every session, and then switch the rule off. Look for administrators and applications you do not know, and get help the same day. A transport rule belongs to no mailbox: record it, look in the audit log who made or changed it, check who holds an administrator role, and then switch it off.

Evidence:

- Mailboxes read: 4.
- Forwarding to an address outside the business: 3.
  - Mailbox cara@example.org forwards all mail to cara.private@example.net.
  - Inbox rule '.' on sales@example.org sends mail to Archive (collector@example.net).
  - Inbox rule 'Old supplier' on dana@example.org sends mail to Erin Example (mail contact, erin@example.net) (rule is disabled).
- Forwarding to a recipient the tool could not place: 1.
  - Mailbox dana@example.org forwards all mail to a recipient the tool could not name (ID 11111111).
- A recipient is placed only when it is an address, or when it matches a mailbox, a mail contact, a mail user or a group that was read. A recipient listed here matched none of them. It may have been deleted.
- Forwarding inside the business: 3.
  - Mailbox sales@example.org forwards all mail to Dana Example (dana@example.org).
  - Inbox rule 'Copy to Cara' on dana@example.org sends mail to Cara Example (cara@example.org).
  - Inbox rule 'Orders' on cara@example.org sends mail to Warehouse (mail contact, warehouse@example.org), All Staff (group, staff@example.org).
- A group is counted as inside the business. The tool does not read the members of a group, so a member outside the business would not show here.
- Outbound spam policy 'Default': automatic forwarding to outside addresses is not blocked by this policy (mode On).
- Outbound spam policy 'Finance': automatic forwarding to outside addresses is left to Microsoft (mode Automatic). Microsoft documents that this acts as Off, which blocks it, in most tenants, but that it can still act as On in a tenant that already used it before 2021. The tool cannot tell which applies here. Microsoft advises setting On or Off. Off sends mail that is forwarded outside back to its sender. So first find each mailbox whose forwarding is wanted, and give those mailboxes a policy of their own with On. Then set the default policy to Off.

- How it is checked: Partly automated. Exchange Online: mailbox forwarding settings, inbox rules, transport rules and outbound spam policy.
- Related CIS reference: CIS 6.2.1

### 17. A record is kept of who opens each mailbox.

- Status: **Fail**

Mailbox auditing is switched off for the whole organisation. After an incident, there would be no record of what was opened. The logs must be on beforehand.

Next step: Switch mailbox auditing on for the organisation.

Evidence:

- Mailbox auditing is switched off for the organisation.
- Mailboxes read: 4. Mailboxes of the business, such as people's and shared ones: 3. Mailboxes that Microsoft 365 makes for itself: 1.
- Mailboxes of the business with auditing switched off on the mailbox: 2 of 3.
  - cara@example.org
  - sales@example.org
- Mailboxes that Microsoft 365 makes for itself with auditing switched off on the mailbox: 1 of 1. These do not count against this check.
  - DiscoverySearchMailbox\{AAAAAAAA-1111-2222-3333-444444444444\}@fabrikam.onmicrosoft.com (discovery search mailbox)
- Accounts whose mailbox access is not recorded (audit bypass): 1.
  - svc-archive

- How it is checked: Automated. Exchange Online: organisation configuration, mailbox audit settings and audit bypass associations.
- Related CIS reference: CIS 6.1
- Licence: Which actions are recorded, and for how long, depend on the licence and settings.

### 18. Anti-phishing and link protection are reviewed.

- Status: **Warning**
- Still to confirm: A person must review the settings against what the licence offers, and say if something needs a different one. No filter catches everything.

Spoof intelligence is off in the default anti-phishing policy.

Next step: Look at who each policy covers, because only the first policy that covers a person counts. If spoof intelligence is off, ask why before you switch it on. When mail passes another filter before Microsoft 365, set up Enhanced Filtering for Connectors first, and test it with a few people. With a mail server of your own, ask whoever runs it before you start. After you switch spoof intelligence on, look in the Junk folders for genuine mail. If your licence does not include Safe Links, there is nothing to switch on.

Evidence:

- Anti-phishing policies: 1.
  - Anti-phishing policy 'Office365 AntiPhish Default' (the default policy): spoof intelligence off, mailbox intelligence off. Its own 'enabled' field reads off. Microsoft documents that field as reserved for its own use, and that the default policy cannot be switched off, so the tool does not count it as off.
- Mailbox intelligence and the phishing threshold are used only with Microsoft Defender for Office 365.
- Safe Links commands are not available in this tenant. The licence may not include Microsoft Defender for Office 365.
- Spoof intelligence is off in the default anti-phishing policy.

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
