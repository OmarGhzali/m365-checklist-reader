function Show-M365ChecklistReader {
    <#
    .SYNOPSIS
    Opens the app window, for people who would rather not type commands.

    .DESCRIPTION
    Opens a Windows desktop window that does the same work as
    Invoke-M365ChecklistReader. From the window you can read a tenant, or open a
    saved snapshot offline, and look at the 24 results.

    The window only reads. It never creates, changes or removes anything in a
    tenant. It installs nothing, makes no update check and sends no usage data.
    Sign-in happens in Microsoft's own window. The app never sees a password or
    a token.

    When a read ends, or the window is closed during a read, the app signs out
    of the Microsoft Graph and Exchange Online sessions that it opened.

    The window needs Windows. The command returns when the window is closed.
    Most people start it by double-clicking Start-M365ChecklistReader.cmd.

    .EXAMPLE
    Show-M365ChecklistReader
    #>
    [CmdletBinding()]
    param()

    if ([string][System.Environment]::OSVersion.Platform -ne 'Win32NT') {
        throw 'The app window needs Windows. On other systems, use Invoke-M365ChecklistReader with -SnapshotPath.'
    }
    if ([string][System.Threading.Thread]::CurrentThread.GetApartmentState() -ne 'STA') {
        throw 'The app window needs a single-threaded PowerShell session. Start it with Start-M365ChecklistReader.cmd, or start PowerShell with the -STA option.'
    }
    if ($null -ne $script:UiState) {
        throw 'The app window is already open in this PowerShell session.'
    }

    # The window is built from parts of Windows itself. Nothing is downloaded or compiled.
    Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml, System.Windows.Forms

    $window = Initialize-UiWindow
    try {
        [void]$window.ShowDialog()
    }
    finally {
        Close-UiSession
    }
}
