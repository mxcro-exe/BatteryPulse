@echo off
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command ^
  "$signaled = $false; " ^
  "try { $ev = [System.Threading.EventWaitHandle]::OpenExisting('Local\BatteryPulseStop'); $ev.Set() | Out-Null; $ev.Dispose(); $signaled = $true } catch {}; " ^
  "if ($signaled) { Write-Host 'Graceful stop signal sent. Waiting for clean exit...'; for ($i = 0; $i -lt 20; $i++) { Start-Sleep -Milliseconds 250; $rem = @(Get-CimInstance Win32_Process -Filter \"Name='powershell.exe' OR Name='pwsh.exe'\" | Where-Object { $_.CommandLine -like '*battery_alert.ps1*' -and $_.CommandLine -notlike '*-Gui*' }); if ($rem.Count -eq 0) { break } } }; " ^
  "$left = @(Get-CimInstance Win32_Process -Filter \"Name='powershell.exe' OR Name='pwsh.exe'\" | Where-Object { $_.CommandLine -like '*battery_alert.ps1*' -and $_.CommandLine -notlike '*-Gui*' }); " ^
  "foreach ($p in $left) { Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue }"
echo BatteryPulse background monitor stopped.
timeout /t 2 >nul
