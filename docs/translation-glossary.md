# Translation glossary

This page is for whoever writes or reviews a language file in `src/M365ChecklistReader/Data/Strings`. It says which words are fixed, which follow Microsoft, and which are ours. The French and Arabic forms of the terms are in [translation-glossary.json](translation-glossary.json), because this page, like every page here, is written in plain ASCII.

The French file, `fr.json`, and the Arabic file, `ar.json`, are written. Not all of the French and Arabic has been read by a native speaker yet. The window takes all its words from the same table: its entries start with `ui.`, and the steps of a read start with `step.`.

## How a language file works

- One file for each language: `en.json`, `fr.json`, `ar.json`. JSON, UTF-8. The file is data and is never run.
- An entry is one whole sentence with numbered places: `{0}`, `{1}`. Keep every place. The order may change. A place may be used twice.
- A literal brace is written twice: `{{` and `}}`.
- Where the wording depends on a number, the entry holds one sentence for each plural form of the language: `one` and `other` in English and French, and `zero`, `one`, `two`, `few`, `many` and `other` in Arabic. French uses `one` for 0 and 1. Every form of an entry has the same places. `other` must be there.
- An ID that a language file does not have is shown in English. The tests in `tests/Language.Tests.ps1` and `tests/Translation.Tests.ps1` hold the table and the code together.
- The IDs, the status values (`Pass`, `Fail`, `Warning`, `Manual`, `NotAvailable`, `Error`), the field names of `results.json` and the automation values (`Automated`, `Partly automated`, `Manual`) are data. They stay in English in the files. Only the words shown for them are translated.

## Adding a language file

1. Copy `en.json` to `fr.json` or `ar.json`, in the same folder, and translate the text of each entry. Keep every ID as it is.
2. Set `language.name` to the name of the language in its own words. The language pop-up button of the app window shows that name.
3. Nothing else is needed. The app window offers a language as soon as its file is there, and `-Language` then gives it on the command line. For Arabic the window turns round to run right to left by itself.

## The words of the app window

- An underscore marks the access key of a button, a box or a heading: `_Read a tenant` is pressed with Alt and R. Each language chooses its own letters. Keep one underscore in every entry that has one in English, and put it before a letter that no other entry on the same screen uses. A test checks every language that has a file. `ar.json` does it another way, as Arabic versions of Windows do: the label is all Arabic, and the access key is the Latin letter of the English entry, in brackets at the end, as in `(_R)`. Where the label ends in a Latin word, U+200F stands before the bracket, so that the brackets stay round the letter.
- An entry that ends in `.name` or `.help` is not shown. A screen reader reads it. It has no underscore.
- The entries that the window file shows as they are have no numbered place. Do not add one.
- `ui.summary.days`, `ui.summary.max`, `ui.step.total`, `ui.tile.name` and `ui.evidence.more` have plural forms.
- The name of the app, Microsoft 365 Checklist Reader, and the names of the two Microsoft modules are not in the table. They are the same in every language.

## Rules for every sentence

1. Translate the whole sentence. Do not keep the English order of words if the language has its own.
2. Do not add a claim. The English never says that a tenant is safe or that it meets a standard, and no translation may.
3. A value in a numbered place is put in by the tool. Do not put words around a place that only fit one gender or number, unless the entry has plural forms.
4. Digits are the Western ones, 0 to 9, in every language. Dates are written by the tool from `date.long` and the twelve `date.month` entries.
5. Lists are joined by the tool from the `list.` entries: `list.two`, `list.start`, `list.middle` and `list.end` for 'a, b and c', `list.comma` and `list.semicolon` for rows of names. Arabic uses its own comma and semicolon there.
6. Some lines of evidence are a label, a colon, a number and a full stop, such as `Forwarding inside the business: 3.` The reports put the lines that follow under such a line. Keep that shape: the label, then a colon and a space, then the number in its place, then a full stop. French may put its space before the colon. A line such as `Holders: 1 of 3.` keeps one word between the two numbers.
7. What is wrong with a check, `check.<ID>.headline.<status>`, is read after `Check 5 failed:`. It starts in lower case where the language has cases, and ends with a full stop.
8. Short names of what was not read, `report.section.`, are put into a list after `Not read:`. Write each as a noun phrase that can stand in a list.

## Text that runs left to right inside Arabic

The tool marks these values itself, so a translator does nothing for them: addresses, domain names, IDs, names of permissions, DNS records, and names of roles and of commands. In Markdown they are put between the Unicode marks U+2066 and U+2069. In HTML they are put in `<bdi dir="ltr">`. In the app window they are put between U+202A and U+202C, the older pair, which is the one the window draws correctly, with U+200F on each side.

A name that a person typed in the tenant, such as the name of a policy, a rule, an application, a person or the organisation, is not forced either way: it takes the direction of its own first letter and is kept apart from the sentence round it, so that its brackets and full stops stay with it. In Markdown it stands between U+2068 and U+2069, and in HTML in `<bdi>`. In the window it stands between U+202A or U+202B, by its first letter, and U+202C. This is done in a language that runs right to left, and in any language for a name that holds Arabic or Hebrew letters. Other names are left as they are, so English and French reports do not change.

A Microsoft name that stands in the sentence itself, such as `Disconnect-ExchangeOnline` or `-OlderExchangeSignIn`, is typed by the translator. In Arabic, put U+2066 before it and U+2069 after it in the language file.

## Terms that are never translated

They are written as in English, in Latin letters, in every language.

| Term | Why |
| --- | --- |
| Microsoft 365, Microsoft Entra ID, Microsoft Entra ID P1, P2, Exchange Online, SharePoint, OneDrive, Microsoft Graph, Microsoft Teams | Product names |
| Microsoft 365 Checklist Reader | The name of this tool |
| Nexa Core Security | Our name in English text. See the house terms for French and Arabic. |
| SPF, DKIM, DMARC, DNS, TXT, CIS, UTC, JSON, HTML, ID | Standards and short forms |
| CIS Microsoft 365 Foundations Benchmark | The title of a document |
| Names of permissions, such as `Mail.ReadWrite` and `Directory.ReadWrite.All` | Microsoft shows them in English everywhere |
| Names of commands, modules and switches, such as `Update-Module`, `ExchangeOnlineManagement`, `-Force`, `-Html`, `-SkipExchange` | They are typed as they are |
| Names of files, such as `snapshot.json`, `results.json`, `report.md`, `report.html` | They are typed as they are |
| Values of DNS records, such as `-all`, `~all`, `p=none`, `p=reject`, `selector1`, `selector2`, `_dmarc` | They are typed as they are |
| IDs of Microsoft's consent policies, such as `microsoft-user-default-low` | They are read from the tenant |

## Terms that follow Microsoft's own wording

Use the word that Microsoft uses in its own admin centres and on Microsoft Learn in that language, so that a reader finds the same word on the screen. Where the tool reads a name from the tenant, such as the name of a role, it shows what Microsoft Graph gave, which is English. Where the name stands in a sentence of the table, use Microsoft's translated name.

In the JSON file, `checked` says for each language whether a form was found on a Microsoft page. The French forms were looked up on Microsoft Learn in French in December 2026. Each one that was found has `"fr": true`, the page it was found on, and a note where Microsoft's pages do not agree with each other. Those pages are translated by machine in places: on one page a passkey has four French names. So a check in the Microsoft Entra admin centre, the Exchange admin centre and the Microsoft Defender portal set to French is still worth doing. The Arabic forms were looked up on Microsoft Learn in Arabic (ar-sa) in December 2026. Each one that was found has `"ar": true`, with `arSource` and `arNote` as for French. The Microsoft Entra, Exchange and Microsoft Purview pages under ar-sa were served in English, so many terms of those products could not be checked there: they are proposals with `"ar": false`. Check each of those in an admin centre set to Arabic, then set `"ar"` to `true`.

Where the English of the tool uses a plain word in place of Microsoft's term, the French does the same, except for one: the English says 'multi-factor sign-in', and the French uses Microsoft's own term for multi-factor authentication, because that is the word on the screen.

| English | Where Microsoft shows it |
| --- | --- |
| tenant | Everywhere |
| Global Administrator, Global Reader | Roles in Microsoft Entra ID |
| admin role, role assignment, eligible assignment, active assignment | Roles in Microsoft Entra ID, Privileged Identity Management |
| Conditional Access, Conditional Access policy | Microsoft Entra admin centre |
| security defaults | Microsoft Entra admin centre, Properties |
| multi-factor authentication. The English of the tool says 'multi-factor sign-in' | Microsoft Entra admin centre |
| authentication methods policy | Microsoft Entra admin centre |
| authenticator app, passkey, text message, voice call | Authentication methods |
| sign-in logs | Microsoft Entra admin centre |
| guest | Users in Microsoft Entra ID |
| app registration, enterprise application, service principal | Microsoft Entra admin centre |
| application permission, delegated permission, admin consent, user consent, admin consent request | Enterprise applications, Consent and permissions |
| verified publisher | Enterprise applications |
| cross-tenant access settings | External Identities |
| mailbox, shared mailbox, inbox rule, forwarding, mail contact, mail user | Exchange admin centre |
| transport rule. Microsoft now says 'mail flow rule' | Exchange admin centre |
| accepted domain | Exchange admin centre |
| outbound spam policy, anti-phishing policy, spoof intelligence, Safe Links | Microsoft Defender portal |
| mailbox auditing, audit bypass | Microsoft Purview and Exchange Online |
| licence | Microsoft 365 admin centre |
| Microsoft Entra admin centre, Exchange admin centre | Names of the portals |

## House terms

These are ours. They follow the wording of the Nexa Core Security website in each language, so that the tool and the site read as one voice.

| English | Note |
| --- | --- |
| Nexa Core Security | The site has a form of the name for French and for Arabic. In the footer of a report, use the form of the language. `fr.json` and `ar.json` keep the English name for now, until the owner says which form the tool shows. |
| check | One of the 24. Not 'test' and not 'control' in the sense of a rule. |
| checklist | The 24 checks as a whole |
| read (the read, to read a tenant) | The tool reads and changes nothing. Choose a word that cannot mean 'scan' or 'audit'. |
| snapshot | The saved data of one read |
| evidence | The facts under a check |
| finding | What the tool found for a check |
| still to confirm, to confirm by hand | What a person must check |
| needs a look | The words for a warning. Plain, not alarming. |
| backup, restore test, storage, scope | As on the site |
| emergency account | Microsoft says 'emergency access account' or 'break-glass account'. The checklist says 'emergency account'. |
| the business | The client organisation. Not 'the company' where the site says otherwise. |
| sign-off | The table a person signs |

## Tone

- Plain, short sentences. One fact in each.
- French: address the reader as 'vous'. Do not write a sentence that only fits a man or only a woman: say that the session is open, not that the reader is signed in. `fr.json` puts a no-break space, U+00A0, before a colon, a semicolon, a question mark and an exclamation mark, and inside the angle quotation marks, which it uses where the English has quotation marks. The reports and the app window show it, and the lines of evidence that end in a number are still read as such. It uses the straight apostrophe throughout. Use the straight apostrophe or the typographic one, but the same one throughout a file.
- Arabic: Modern Standard Arabic, addressed to more than one reader, as the site does. Latin letters for product names, Western digits, and the month names January to December in their Arabic spelling, as used in Egypt and the Gulf. The Arabic comma, semicolon and question mark, and the Latin full stop. No lengthening stroke between letters. A vowel mark only where a word could be read two ways without it, such as the mark of the passive on 'is read'. `ar.json` writes the forms for one and for two without a digit, as Arabic does.
- Say what was found and what to do. Do not say how serious it feels.

## Before a language file is merged

1. Run `tools/Invoke-LocalCheck.ps1`. The tests check that every place of every entry is kept and that plural forms are complete.
2. Make both reports from `tests/fixtures/poor-tenant.json` with `-Language` set, and read them from top to bottom.
3. For Arabic, open `report.html` in a browser and check that addresses, domain names and permission names read left to right.
4. Start the app, choose the language in the toolbar and look at each screen at its smallest size: the start screen with Options open, a read in progress, the results and the About sheet. Nothing may be cut off, and each access key must work.
