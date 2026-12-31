# Reporting a security problem

Please report a security problem in this tool privately. A check that says `Pass` and should not counts as one, always. Do not open a public issue for it.

## How to report

Use one of these two ways.

1. **GitHub private vulnerability reporting.** Open <https://github.com/OmarGhzali/m365-checklist-reader/security/advisories/new>. You need a GitHub account. The report is not public. Besides you, we give nobody else access to it. GitHub runs the service.
2. **Email.** Write to the contact in our security.txt file: <https://www.nexa-coresolutions.com/.well-known/security.txt>. At the time of writing, that contact is `security@nexa-coresolutions.com`. If the file and this page differ, the file is right.

You can write in English, French or Arabic. Our wider policy is at <https://www.nexa-coresolutions.com/en/security>. We confirm within 5 working days that we have your message, and tell you within 30 days what we found and what we will do.

## What to include

- What you found, and which version or commit you looked at.
- How to reproduce it, in steps.
- What you think the effect is.

For a wrong `Pass`, this is enough: the number of the check, the version, and in one sentence what Microsoft's own page shows, without names. If the form asks for more, write "none".

## Keep tenant data out of the report

The output of this tool holds details of a Microsoft 365 tenant. Do not send a snapshot, a results file or a report from a real tenant. Do not send passwords, tokens or secrets. If an example is needed, use made-up data, such as the files in `tests/fixtures`.

## What counts

Examples of problems we want to hear about:

- any way the tool could change, create or remove something in a tenant;
- a token, secret or password that ends up in an output file;
- text from a tenant that is not escaped in a report, so that it could run as script or mislead the reader;
- a check that reports `Pass` when the data does not support it.

A wrong `Fail` or `Warning`, or a missing check, can go in a normal issue. Leave out any tenant details.

## Supported versions

Only the latest version is supported.
