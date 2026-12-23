# Check your download

Each release on the [Releases page](https://github.com/OmarGhzali/m365-checklist-reader/releases) has a ZIP file, its SHA-256, a list of every file in it and a list of what it needs (an SBOM). The release is made from a signed tag. You can check both. Neither check is needed to use the tool.

The scripts themselves are not signed with a code-signing certificate, so Windows may still ask before it runs them.

## The ZIP file

The SHA-256 is a number made from the content of a file. If one byte of the file changes, the number changes. This shows that your copy is the file on the Releases page.

1. Open PowerShell in the folder with the ZIP file.
2. On the Releases page, find the SHA-256 of the version you downloaded: 64 letters and digits, in the text of the release and in its `.sha256` file. Copy it.
3. Run this, with your version in the name of the file and the number you copied between the quotes:

```powershell
(Get-FileHash .\m365-checklist-reader-0.2.1.zip -Algorithm SHA256).Hash -eq 'PASTE THE NUMBER HERE'
```

If the answer is `True`, your copy is the file on the Releases page. Capital and small letters do not matter.

If the answer is `False`, look first for a space or a missing letter in the number you pasted. If it stays `False`, do not use the file. Download it again, and if it is still `False`, tell us as described in [SECURITY.md](../SECURITY.md).

## The signature of the release

The tag of each release is signed with a key that only the maintainer holds. This shows that the release was made by the holder of that key, and not only by someone with access to the GitHub account.

On GitHub, the tag is marked **Verified**. To check it yourself, you need Git 2.34 or later. In a clone of this repository:

```powershell
Set-Content -Path .\nexa-signers -Encoding ascii -Value 'omar.ghzali@nexa-coresolutions.com ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIE3jw/ajC0Yis4iHXr57WNgH2CZBHd1Hr/+qDa/9WPBx'
git -c gpg.ssh.allowedSignersFile=./nexa-signers verify-tag v0.2.1
```

Git answers `Good "git" signature` and names this key:

```text
SHA256:dZhMHK3wDKfP4YNajKf8fo0QYzoPoxFUKNgrhbBbPpo
```

The first command made a small file, `nexa-signers`, in the clone. Delete it when you have finished:

```powershell
Remove-Item .\nexa-signers
```

If the key is ever changed, this page will say so, with the date and the reason.
