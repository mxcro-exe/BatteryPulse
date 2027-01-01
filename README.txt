BATTERYPULSE v3.0.0 — ZERO-DEPENDENCY WINDOWS BATTERY GUARD
===========================================================
See README.md for full documentation, screenshots, webhooks & troubleshooting.

Quick Start:
  1. Copy config\config.example.json to config\config.local.json
     (or configure directly inside Dashboard -> Alerts & Contacts).
  2. Double-click launch_dashboard.bat to open the Light/Dark WPF Dashboard.
  3. Double-click start_monitor.bat to run silently in the background.

Scripts:
  - launch_dashboard.bat  : Open Light/Dark WPF Dashboard + System Tray
  - start_monitor.bat     : Start background monitor (zero dependencies)
  - stop_monitor.bat      : Gracefully stop monitor (polls clean exit)
  - setup_autostart.bat   : Install Windows logon auto-start task
  - remove_autostart.bat  : Stop monitor + remove auto-start task
  - tests\run_tests.ps1   : Run automated verification suite

CLI Commands:
  .\battery_alert.ps1 -Status
  .\battery_alert.ps1 -Doctor
  .\battery_alert.ps1 -Health
  .\battery_alert.ps1 -ExportCsv
  .\battery_alert.ps1 -TestWebhook -DryRun
