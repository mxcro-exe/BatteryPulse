@echo off
cd /d "%~dp0"
set "TASK_NAME=BatteryPulseAutoStart"
set "SCRIPT_PATH=%~dp0battery_alert.ps1"
set "TASK_CMD=powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File \"%SCRIPT_PATH%\""

schtasks /create /tn "%TASK_NAME%" /tr "%TASK_CMD%" /sc onlogon /rl limited /f >nul 2>&1
if %ERRORLEVEL% EQU 0 (
    echo Auto-start task '%TASK_NAME%' installed successfully.
) else (
    echo ERROR: Could not install scheduled task '%TASK_NAME%'. Try running as Administrator.
)
if /i not "%~1"=="--quiet" pause
