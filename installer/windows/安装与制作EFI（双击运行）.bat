@echo off
chcp 65001 >nul
setlocal
set "SCRIPT_DIR=%~dp0"
set "PS1=%SCRIPT_DIR%OMEN-8F06-Wizard.ps1"

if not exist "%PS1%" (
    echo [ERROR] Cannot find OMEN-8F06-Wizard.ps1 in "%SCRIPT_DIR%".
    echo Please extract the full repository archive before running.
    pause
    exit /b 1
)

powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "%PS1%"
if errorlevel 1 (
    powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File "%PS1%"
    pause
)
endlocal
