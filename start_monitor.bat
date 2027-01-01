@echo off
cd /d "%~dp0"
start "" /min powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "%~dp0battery_alert.ps1"
echo BatteryPulse background monitor started.
timeout /t 2 >nul
