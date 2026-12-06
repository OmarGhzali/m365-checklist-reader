# If the sign-in to Exchange Online does not finish

The PowerShell console may show `Error Acquiring Token: User canceled authentication.` although you did not cancel. Microsoft's sign-in window reports the same thing when you close it and when it closes by itself. The read carries on without Exchange Online. Checks 16 to 18 are then `NotAvailable`, and check 14 looks at DNS only.

This is what was seen on one PC. It is not a rule, and the cause is not known.

- The PC ran Windows PowerShell 5.1 with ExchangeOnlineManagement 3.11.1. The account signed in with a passkey.
- Every read from the app ended this way at the Exchange Online sign-in, on several days. The sign-in to Microsoft Graph worked each time.
- Then the same person signed in to Exchange Online once from a plain PowerShell window, with the two commands below. That sign-in worked.
- After that, the app signed in to Exchange Online at the first try. The app had not been changed.

Tests on the same PC ruled some causes out. The sign-in also worked from a minimised console, from a background worker, after the Microsoft Graph sign-in in the same process, and with another window in front. So none of those was the cause. We do not know why the first sign-in from a plain window made the difference, or whether it would on another PC.

Things to try, in this order:

1. Sign in to Exchange Online once from a plain PowerShell window, then sign out again, then read again from the app. Open Windows PowerShell and type:

   ```powershell
   Connect-ExchangeOnline -ShowBanner:$false
   Disconnect-ExchangeOnline
   ```

   The first command opens Microsoft's sign-in window. The second asks you to confirm, and ends the session. Neither changes anything in the tenant. This helped on the one PC above. It is not known to help on any other.
2. Read again.
3. At the Exchange Online sign-in, choose another sign-in method, if the account has one.
4. Tick **Use the older sign-in window for Exchange Online** under Options, or pass `-OlderExchangeSignIn` on the command line. The tool then passes `-DisableWAM` to `Connect-ExchangeOnline`, which Microsoft documents for sign-in problems with the Windows account broker. On the PC above it did not help. It is something to try, not a fix.

The tool signs in to Microsoft Graph first and to Exchange Online second, and that order stays. In a test, signing in to Exchange Online first broke the Microsoft Graph module in the same PowerShell process, because the two modules load different versions of the same library.

If none of these works, the rest of the report is still good. Please tell us what you saw. See [Getting help and reporting a fault](../README.md#getting-help-and-reporting-a-fault) for where, and for what to leave out.

[Back to the README](../README.md)
