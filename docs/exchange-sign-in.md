# If the sign-in to Exchange Online does not finish

There are two different faults. Look at the message first. If it says `Method not found`, read the next part. If it says that the sign-in was cancelled, go to [the part after it](#if-the-message-says-that-the-sign-in-was-cancelled).

## If the message says Method not found

In Windows PowerShell 5.1, two of Microsoft's modules do not work together in these versions: `Microsoft.Graph.Authentication` 2.42.0 and `ExchangeOnlineManagement` 3.11.1. On 23 December 2026 they were the newest. The sign-in to Microsoft Graph comes first. The one to Exchange Online then stops with `Method not found`, and a name that ends in `WithBroker`. Checks 16 to 18 are `NotAvailable`.

- **What we tested,** by loading, not by a live sign-in: with 2.42.0 loaded first, the part of the Exchange Online module that signs in cannot start. With 2.41.2 it can. In PowerShell 7.6 it can with both.
- **What others report:** the same message at a real sign-in, in [Microsoft's issue 3576](https://github.com/microsoftgraph/msgraph-sdk-powershell/issues/3576). It was open on 23 December 2026.
- **The older sign-in window does not help here.** The fault comes before any window.

What to do:

1. Close the app and every PowerShell window.
2. Open Windows PowerShell and see which versions you have:

   ```powershell
   Get-Module Microsoft.Graph.Authentication, ExchangeOnlineManagement -ListAvailable
   ```

3. If 2.42.0 is in the list, remove it, because PowerShell takes the newest version that it finds. Then install 2.41.2:

   ```powershell
   Uninstall-Module Microsoft.Graph.Authentication -RequiredVersion 2.42.0
   Install-Module Microsoft.Graph.Authentication -RequiredVersion 2.41.2 -Scope CurrentUser -Force
   ```

   Removing it changes this PC only, not the tenant. If other scripts on the PC need 2.42.0, or PowerShell says that another module depends on it, leave it. Tick the option to skip Exchange Online instead, and read the rest.
4. Start the app and read again.

## If the message says that the sign-in was cancelled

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
