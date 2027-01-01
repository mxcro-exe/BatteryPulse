@echo off
call "%~dp0stop_monitor.bat"
schtasks /delete /tn "BatteryPulseAutoStart" /f >nul 2>&1
echo Auto-start task removed and monitor stopped.
if /i not "%~1"=="--quiet" pause
