@echo off
rem Opens the Microsoft 365 Checklist Reader window.
rem It starts PowerShell for this one run only. No setting of the computer is changed.
rem
rem Windows PowerShell 5.1 is used. It is part of Windows, and the two Microsoft
rem modules are most often installed there. PowerShell 7 is used only when it is
rem installed in its usual place under Program Files, and the Microsoft Graph
rem module is found there and not in Windows PowerShell.
rem
rem Every program is started by its full path. A bare name such as powershell.exe
rem would be looked for in the current folder first.
rem
rem The console window is needed while the app runs. It starts minimised, so that
rem it stays out of the way.
rem
rem No line that holds a path is inside a bracketed block, and the path of this
rem file is handed on in a variable, so that a folder name with a bracket, an
rem ampersand or a caret in it still works. "Downloads\m365-checklist-reader-main (1)"
rem is such a name.
setlocal

set "APPSCRIPT=%~dp0tools\Start-M365ChecklistReaderApp.ps1"
set "CMDEXE=%SystemRoot%\System32\cmd.exe"
rem Windows PowerShell reads a square bracket in a path as a pattern, and can then
rem start the script of a folder beside this one. So nothing is started from there.
if /i not "%APPSCRIPT%"=="%APPSCRIPT:[=%" goto brackets
if not exist "%APPSCRIPT%" goto missing

if /i "%~1"=="/minimised" goto minimised
set "M365READER_SELF=%~f0"
start "Microsoft 365 Checklist Reader console" /min "%CMDEXE%" /c ""%%M365READER_SELF%%" /minimised"
exit /b 0

:brackets
echo The name of this folder, or of a folder above it, holds a square bracket.
echo Windows PowerShell could then start files from another folder. Nothing was started.
echo Rename the folder, or move it to one without square brackets, and start again.
echo.
pause
exit /b 1

:missing
echo The file tools\Start-M365ChecklistReaderApp.ps1 was not found.
echo Extract the whole ZIP file first, then start this file from the extracted folder.
echo.
pause
exit /b 1

:minimised
title Microsoft 365 Checklist Reader console

set "PS5EXE=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
set "PS7EXE=%ProgramFiles%\PowerShell\7\pwsh.exe"
set "PSEXE=%PS5EXE%"
set "FINDGRAPH=if (Get-Module -ListAvailable -Name Microsoft.Graph.Authentication) { exit 0 } else { exit 3 }"
if not exist "%PS7EXE%" goto run
"%PS5EXE%" -NoProfile -Command "%FINDGRAPH%" >nul 2>nul
if not errorlevel 3 goto run
"%PS7EXE%" -NoProfile -Command "%FINDGRAPH%" >nul 2>nul
if errorlevel 3 goto run
set "PSEXE=%PS7EXE%"

:run
echo Microsoft 365 Checklist Reader is running.
echo Keep this window open. It closes when you close the app.
echo.

"%PSEXE%" -NoProfile -ExecutionPolicy Bypass -STA -File "%APPSCRIPT%"
if not errorlevel 1 goto done

rem The app script ends with 10 when it has shown the reason in a message box
rem itself. For anything else, such as PowerShell that cannot start or a script
rem that is blocked by policy, nobody has seen a message yet, and this console is
rem minimised. So a second console is opened where it can be seen.
if errorlevel 10 if not errorlevel 11 goto told
start "Microsoft 365 Checklist Reader could not start" "%CMDEXE%" /k "echo Microsoft 365 Checklist Reader could not start.&echo.&echo The reason is in the other console window. It is minimised on the taskbar.&echo See the README file, section: If the app does not start.&echo.&echo You can close this window."

:told
echo.
echo The app stopped because of a problem. The message above says why.
echo See the README file, section "If the app does not start".
echo.
pause
exit /b 1

:done
endlocal
exit /b 0