@echo off
rem Opens the Microsoft 365 Checklist Reader window.
rem It starts PowerShell for this one run only. No setting of the computer is changed.
rem PowerShell 7 is used if it is installed. Otherwise Windows PowerShell is used.
setlocal
title Microsoft 365 Checklist Reader

set "APPSCRIPT=%~dp0tools\Start-M365ChecklistReaderApp.ps1"
if not exist "%APPSCRIPT%" (
    echo The file tools\Start-M365ChecklistReaderApp.ps1 was not found.
    echo Extract the whole ZIP file first, then start this file from the extracted folder.
    echo.
    pause
    exit /b 1
)

set "PSEXE=powershell.exe"
where pwsh.exe >nul 2>nul
if not errorlevel 1 set "PSEXE=pwsh.exe"

echo Microsoft 365 Checklist Reader is starting.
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
