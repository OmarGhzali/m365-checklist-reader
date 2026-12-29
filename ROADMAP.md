# Roadmap

What is planned for Microsoft 365 Checklist Reader, with dates, and what is not planned. Last updated 30 December 2026.

The dates are targets, set by one maintainer. A date that slips is changed here, with the reason.

## Done

- **0.2.3**, 30 December 2026. Not planned: it corrects four next steps that were unsafe to follow word for word, and eleven checks that could show a `Pass` that is wrong or incomplete. We found these ourselves, with made-up data. What stays open is under [Known gaps](docs/limitations.md#known-gaps).
- **0.2.2**, 24 December 2026. Not planned: the newest versions of Microsoft's two modules break the sign-in to Exchange Online in Windows PowerShell 5.1. The app now uses versions that were tested together, by loading and not by a live sign-in. It also corrects more next steps.
- **0.2.1**, 23 December 2026. Not planned: it corrects advice in check 6 that could lock an administrator out. It also adds an example to open, a way to copy the counts and a page for the administrator who approves.
- **0.2.0, the first release**, 23 December 2026. The target was 15 January 2027. A signed tag, a ZIP with its SHA-256 and a list of what it contains. One more complete read of the live tenant was made before it.

## Planned

| Target | Milestone | What it means |
| --- | --- | --- |
| 31 March 2027 | **Outside review** | A security practitioner from outside Nexa Core Security reviews the code, the read-only scan and the [threat model](docs/threat-model.md). The [review guide](docs/review-guide.md) says what is asked. The findings are published here, with what was done about each. |
| 31 March 2027 | **A second native reader** for the French and the Arabic text | Neither has been reviewed by a second native reader yet. |
| 30 April 2027 | **0.3.0** | The fixes from the review and from the first reports of faults. Not in it any more: reading hidden inbox rules, because the role we suggest may not read them. The report of check 16 tells a person how to look. Tested with a screen reader, in a high-contrast theme, at 200% display scaling and in PowerShell 7. |
| 30 June 2027 | **Tried on a new tenant** | The first read of a tenant where nothing was approved before, so that [Step 3 of the README](README.md#step-3-before-the-first-read) rests on what we saw and not only on Microsoft's documentation. |

## Looked at later, with no date

- A dark theme for the app window.
- Signing the scripts with a code-signing certificate.
- Publishing the module to the PowerShell Gallery.
- Reading the older per-user multi-factor settings, which check 5 leaves to a person today.

## Not planned

- **Changing a tenant.** The tool will never create, change or remove anything in a tenant. It will not offer to fix what it finds.
- **Sign-in without a person.** No application secret, no certificate and no stored sign-in. A person signs in each time.
- **Usage data, an update check or any connection of the tool's own.**
- **A hosted service.** The tool runs on your own PC.
- **macOS or Linux.** The app window needs Windows.
- **A score.** A tenant gets 24 results, not a number.
- **A full mapping to a CIS benchmark, or any claim that a tenant meets a standard.** The CIS numbers in the reports are related references.
- **Reading the backup.** Checks 19 to 24 are confirmed by a person.

## How to ask for something

Open an issue: see [Getting help and reporting a fault](README.md#getting-help-and-reporting-a-fault). Say what you need and why. A request that would break one of the lines under "Not planned" will be closed with a pointer to this page.
