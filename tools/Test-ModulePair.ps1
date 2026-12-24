<#
.SYNOPSIS
Tests whether two versions of Microsoft's modules can sign in to Exchange Online
together, as far as that can be tested without a sign-in.

.DESCRIPTION
A read needs Microsoft.Graph.Authentication and ExchangeOnlineManagement in one
PowerShell. Some versions do not work together: the second cannot sign in once the
first is loaded. See docs/exchange-sign-in.md.

The script saves both versions from the PowerShell Gallery into a temporary folder.
It loads them in a new PowerShell of the same kind as this one, Microsoft Graph
first, as the tool does. It then asks .NET to compile the method of the Exchange
module that starts the sign-in. The method is compiled and never run. The temporary
folder is removed at the end, also after a fault.

It proves one thing: whether that method can be compiled with that pair, in this
kind of PowerShell. It does not prove that a sign-in works. Nobody signs in, no
tenant is reached, and no other command of the modules is tried.

It installs nothing on this PC. It does download Microsoft's code and run it, with
the rights of the person who starts the script. It does not check the signature. Do
not run it as administrator. It needs the internet, for the PowerShell Gallery.
Run it in Windows PowerShell 5.1 and in PowerShell 7: the answers can differ.

Exit codes:
0  The method compiles.
1  The method does not compile, and the tool does not name this pair yet.
2  The test did not finish. It says nothing about the pair.
3  The method does not compile, and the tool names this pair already.

.PARAMETER GraphVersion
The version of Microsoft.Graph.Authentication, such as 2.41.2. "Newest" takes the
newest in the PowerShell Gallery. "Tested" takes the version that the tool names.

.PARAMETER ExchangeVersion
The version of ExchangeOnlineManagement, such as 3.11.1, or "Newest" or "Tested".

.EXAMPLE
.\tools\Test-ModulePair.ps1 -GraphVersion 2.42.0 -ExchangeVersion 3.11.1

.EXAMPLE
.\tools\Test-ModulePair.ps1 -GraphVersion Newest -ExchangeVersion Newest
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][ValidatePattern('^(\d+\.\d+\.\d+(\.\d+)?|Newest|Tested)$')][string]$GraphVersion,
    [Parameter(Mandatory = $true)][ValidatePattern('^(\d+\.\d+\.\d+(\.\d+)?|Newest|Tested)$')][string]$ExchangeVersion
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

function Get-ModulePairResult {
    # The words and the exit code for an answer of the probe. Everything that is not
    # one of the two clear answers is "not finished", never "works".
    param(
        [AllowEmptyString()][string]$Answer,
        [switch]$Named
    )

    if ($Answer -ceq 'COMPILES') {
        $line = 'Result: the sign-in method compiles with this pair.'
        if ($Named) { $line += ' The tool names this pair as one that fails. Look at the list in Connect.ps1.' }
        return [pscustomobject]@{ Line = $line; ExitCode = 0 }
    }
    if ($Answer -cmatch '^BREAKS ') {
        $line = "Result: this pair breaks. The sign-in method does not compile: $($Answer.Substring(7))"
        if ($Named) { return [pscustomobject]@{ Line = "$line The tool names this pair already."; ExitCode = 3 } }
        return [pscustomobject]@{ Line = "$line The tool does not name this pair yet."; ExitCode = 1 }
    }
    $reason = $Answer -replace '^UNKNOWN ', ''
    if ([string]::IsNullOrWhiteSpace($reason)) { $reason = 'The second PowerShell gave no answer.' }
    return [pscustomobject]@{ Line = "Result: not finished. This says nothing about the pair. $reason"; ExitCode = 2 }
}

function Invoke-ModulePairProbe {
    # Loads the two modules from the folder in a new PowerShell and compiles the
    # method. The new PowerShell sees that folder and the modules of PowerShell
    # itself, and nothing that is installed on this PC. Returns one line.
    param(
        [Parameter(Mandatory = $true)][string]$Folder,
        [Parameter(Mandatory = $true)][version]$Graph,
        [Parameter(Mandatory = $true)][version]$Exchange
    )

    $probe = {
        param($Folder, $Graph, $Exchange)
        $ErrorActionPreference = 'Stop'
        $ProgressPreference = 'SilentlyContinue'
        $WarningPreference = 'SilentlyContinue'
        $env:PSModulePath = "$Folder;$PSHOME\Modules"
        try {
            Import-Module -Name 'Microsoft.Graph.Authentication' -RequiredVersion $Graph
            $null = Get-MgContext
            Import-Module -Name 'ExchangeOnlineManagement' -RequiredVersion $Exchange
            $null = Get-ConnectionInformation
            $typeName = 'Microsoft.Exchange.Management.AdminApiProvider.Authentication.MSALTokenProvider'
            $types = @([System.AppDomain]::CurrentDomain.GetAssemblies() | ForEach-Object { $_.GetType($typeName, $false) } | Where-Object { $null -ne $_ })
            $flags = [System.Reflection.BindingFlags]'Public, NonPublic, Instance, Static, DeclaredOnly'
            $methods = @($types | ForEach-Object { $_.GetMethods($flags) } | Where-Object { $_.Name -eq 'GetPublicClientInstance' })
        }
        catch {
            return ('ANSWER UNKNOWN The modules did not load: ' + ($_.Exception.Message -replace '\s+', ' '))
        }
        if ($methods.Count -eq 0) {
            return 'ANSWER UNKNOWN The Exchange module no longer has the method that this test compiles. The test needs a new look.'
        }
        foreach ($method in $methods) {
            try { [System.Runtime.CompilerServices.RuntimeHelpers]::PrepareMethod($method.MethodHandle) }
            catch {
                $fault = $_.Exception
                while ($null -ne $fault.InnerException) { $fault = $fault.InnerException }
                return ('ANSWER BREAKS ' + ($fault.Message -replace '\s+', ' '))
            }
        }
        return 'ANSWER COMPILES'
    }

    $call = "& { $probe } '$($Folder.Replace("'", "''"))' '$Graph' '$Exchange'"
    $encoded = [System.Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($call))
    $shell = (Get-Process -Id $PID).Path
    if (@('powershell', 'pwsh') -notcontains [System.IO.Path]::GetFileNameWithoutExtension($shell)) {
        return 'UNKNOWN Run this script in powershell.exe or pwsh.exe.'
    }
    # Only the answer line counts. Without it the test is not finished, so what the
    # second PowerShell writes beside it, such as progress, is left out.
    $ErrorActionPreference = 'Continue'
    $output = @(& $shell -NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand $encoded 2>$null)
    $answer = @($output | ForEach-Object { [string]$_ } | Where-Object { $_.StartsWith('ANSWER ', [System.StringComparison]::Ordinal) })
    if ($answer.Count -ne 1) { return '' }
    return $answer[0].Substring(7)
}

function Resolve-ModulePairVersion {
    param([string]$Name, [string]$Version, [string]$Tested)

    if ($Version -eq 'Tested') { return $Tested }
    if ($Version -eq 'Newest') { return [string](Find-Module -Name $Name -Repository PSGallery).Version }
    return $Version
}

# The versions and the failing pairs that the tool itself names. The file only
# defines functions and lists.
$root = Split-Path -Path $PSScriptRoot -Parent
. (Join-Path -Path $root -ChildPath 'src\M365ChecklistReader\Private\Collect\Connect.ps1')

$folder = Join-Path -Path ([System.IO.Path]::GetTempPath()) -ChildPath ('module-pair-' + [guid]::NewGuid().ToString('N'))
$answer = ''
$named = $false
try {
    # The PowerShell Gallery takes no older protocol. This is for this process only.
    [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor [System.Net.SecurityProtocolType]::Tls12
    # Without it, PowerShell would offer to install the provider. This script installs nothing.
    if ($null -eq (Get-PackageProvider -ListAvailable -Name NuGet -ErrorAction SilentlyContinue)) {
        throw 'The NuGet provider of PowerShell is missing, and this script installs nothing.'
    }
    $graph = Resolve-ModulePairVersion -Name 'Microsoft.Graph.Authentication' -Version $GraphVersion -Tested $script:TestedModule.Graph
    $exchange = Resolve-ModulePairVersion -Name 'ExchangeOnlineManagement' -Version $ExchangeVersion -Tested $script:TestedModule.Exchange
    $edition = Get-PowerShellEdition
    $named = ((Get-ModulePairState -GraphVersion $graph -ExchangeVersion $exchange -Edition $edition) -eq 'Fails')
    Write-Output "Pair: Microsoft.Graph.Authentication $graph and ExchangeOnlineManagement $exchange"
    Write-Output "PowerShell: $($PSVersionTable.PSVersion) ($edition)"
    [void](New-Item -ItemType Directory -Path $folder)
    Save-Module -Name 'Microsoft.Graph.Authentication' -RequiredVersion $graph -Repository PSGallery -Path $folder
    Save-Module -Name 'ExchangeOnlineManagement' -RequiredVersion $exchange -Repository PSGallery -Path $folder
    $answer = Invoke-ModulePairProbe -Folder $folder -Graph $graph -Exchange $exchange
}
catch {
    $answer = 'UNKNOWN ' + ($_.Exception.Message -replace '\s+', ' ')
}
finally {
    # A file can stay in use for a moment after the second PowerShell has ended.
    foreach ($try in 1..5) {
        if (-not (Test-Path -LiteralPath $folder)) { break }
        Remove-Item -LiteralPath $folder -Recurse -Force -ErrorAction SilentlyContinue
        if (Test-Path -LiteralPath $folder) { Start-Sleep -Seconds $try }
    }
    if (Test-Path -LiteralPath $folder) { Write-Warning "The temporary folder could not be removed: $folder" }
}

$result = Get-ModulePairResult -Answer $answer -Named:$named
Write-Output $result.Line
if ($result.ExitCode -ne 2) {
    Write-Output 'What this shows: whether .NET can compile the method that starts the Exchange Online sign-in, with this Microsoft Graph version loaded first, in this kind of PowerShell.'
    Write-Output 'What this does not show: that a sign-in works. Nobody signed in, no tenant was reached, and no other command was tried.'
}
exit $result.ExitCode
