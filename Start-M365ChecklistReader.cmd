@echo off
rem Opens the Microsoft 365 Checklist Reader window.
rem It starts PowerShell for this one run only. No setting of the computer is changed.
rem
rem Windows PowerShell 5.1 is used. It is part of Windows, and the two Microsoft
rem modules are most often installed there. PowerShell 7 is used only when the
rem Microsoft Graph module is found there and not in Windows PowerShell.
rem
rem The console window is needed while the app runs. It starts minimised, so that
rem it stays out of the way.
setlocal

set "APPSCRIPT=%~dp0tools\Start-M365ChecklistReaderApp.ps1"
if not exist "%APPSCRIPT%" (
    echo The file tools\Start-M365ChecklistReaderApp.ps1 was not found.
    echo Extract the whole ZIP file first, then start this file from the extracted folder.
    echo.
    pause
    exit /b 1
)

rem The path of this file is handed on in a variable, and this line is outside any
rem bracketed block, so that a folder name with a bracket, an ampersand, a percent
rem sign or a caret in it still works. "Downloads\m365-checklist-reader-main (1)"
rem is such a name.
if /i "%~1"=="/minimised" goto minimised
set "M365READER_SELF=%~f0"
start "Microsoft 365 Checklist Reader console" /min "%ComSpec%" /c ""%%M365READER_SELF%%" /minimised"
exit /b 0

:minimised
title Microsoft 365 Checklist Reader console

set "PSEXE=powershell.exe"
set "FINDGRAPH=if (Get-Module -ListAvailable -Name Microsoft.Graph.Authentication) { exit 0 } else { exit 3 }"
where pwsh.exe >nul 2>nul
if errorlevel 1 goto run
powershell.exe -NoProfile -Command "%FINDGRAPH%" >nul 2>nul
if not errorlevel 3 goto run
pwsh.exe -NoProfile -Command "%FINDGRAPH%" >nul 2>nul
if errorlevel 3 goto run
set "PSEXE=pwsh.exe"

:run
echo Microsoft 365 Checklist Reader is running.
echo Keep this window open. It closes when you close the app.
echo.

"%PSEXE%" -NoProfile -ExecutionPolicy Bypass -STA -File "%APPSCRIPT%"
if errorlevel 1 (
    echo.
    echo The app stopped because of a problem. The message above says why.
    echo See the README file, section "If the app does not start".
    echo.
    pause
    exit /b 1
)
endlocal
exit /b 0
