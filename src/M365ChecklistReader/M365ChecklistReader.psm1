# M365ChecklistReader
# Reads a Microsoft 365 tenant and reports it against a 24-point checklist.
# The module only reads. It never creates, changes or removes anything in a tenant.

$script:ModuleRoot = $PSScriptRoot
$script:ToolName = 'm365-checklist-reader'
# The name people know the tool by. The reports and the app window show this one.
$script:ProductName = 'Microsoft 365 Checklist Reader'
$script:ToolVersion = '0.2.3'
$script:SnapshotSchemaVersion = 1
# How deep results.json is written. A message can hold a list of messages that
# hold values, so the results are deeper than they look.
$script:ResultJsonDepth = 30
# The words for a permission that has no name any more, each with its message.
$script:UnnamedPermission = @{}
# Tag on the information stream messages that say which step has started.
$script:StepNoteTag = 'M365ChecklistReaderStep'
# Tag on the messages that say part of the current step could not be read.
$script:StepProblemTag = 'M365ChecklistReaderStepProblem'
# Tag on the messages that name something the person should know at once.
$script:StepNoticeTag = 'M365ChecklistReaderStepNotice'
# Which sessions this tool opened itself. Only those are ended by -SignOut.
# Graph and Exchange: the tool opened that session. GraphStarted and ExchangeStarted:
# the tool started that sign-in in this run, when there was no session.
$script:SessionOpened = @{ Graph = $false; Exchange = $false; GraphStarted = $false; ExchangeStarted = $false }
# The Microsoft Graph host of the session. Set at sign-in. A next-page link is
# followed only on this host.
$script:GraphHost = 'graph.microsoft.com'

# The Ui folder holds the desktop window. It is loaded last and has its own rules in the read-only scan.
foreach ($folder in @('Private', 'Public', 'Ui')) {
    $folderPath = Join-Path -Path $PSScriptRoot -ChildPath $folder
    $files = Get-ChildItem -LiteralPath $folderPath -Filter '*.ps1' -Recurse | Sort-Object -Property FullName
    foreach ($file in $files) {
        . $file.FullName
    }
}

Export-ModuleMember -Function @(
    'Invoke-M365ChecklistReader'
    'Get-M365ChecklistSnapshot'
    'Test-M365Checklist'
    'ConvertTo-M365ChecklistReport'
    'Get-M365ChecklistDefinition'
    'Get-M365ChecklistPermission'
    'Show-M365ChecklistReader'
)
