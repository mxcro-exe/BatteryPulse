# Changelog

All notable changes to **BatteryPulse** are documented in this file.

## [3.0.0] — 2027-01-01
### Added
- **Multi-Channel Alert Dispatcher (`src/Notifiers.ps1`)** — Zero-dependency Discord rich embeds, Telegram Bot API, and custom JSON webhooks (`ntfy.sh`, Slack, Home Assistant, Power Automate).
- **Battery Intelligence Engine (`src/BatteryIntel.ps1`)** — Rolling telemetry, live charge/discharge rate (`%/hr`), predictive ETA to threshold limits, and `0–100` Battery Longevity Score.
- **Live Charge Trend Sparkline** on the Overview dashboard with dashed `Low`/`High` threshold guides.
- **Full-Screen / Gaming / Presentation Guard** using Win32 `SHQueryUserNotificationState` so WhatsApp UI automation never steals focus during games or presentations.
- **Anti-Flap Cooldown (`cooldown_minutes`)** per alert kind and automatic external config reload on file modification.
- **Dual-Role CoreAudio Mic-Guard (`MicControlV3`)** — Mutes and restores **both** `eConsole` and `eCommunications` capture endpoints, deduplicated by device ID.
- **Separated `mic_safety_hold` Flag** — Prevents monitor restarts from silently unmuting a microphone held for privacy after an unconfirmed hang-up.
- **CLI Suite** — Added `-Status`, `-Doctor`, `-Health`, `-ExportCsv`, and `-TestWebhook` flags.
- **Placeholder Phone Safety Guard** — Forces safe Dry-Run mode whenever template placeholder numbers remain configured.
- **First-Run Setup Banner & Partial Delivery Warning Banner** inside the WPF Dashboard.
- **Open-Source Packaging** — MIT License, GitHub Actions CI (`windows-latest`), Issue/PR templates, `CONTRIBUTING.md`, `SECURITY.md`, `CODE_OF_CONDUCT.md`, SVG hero banner, and showcase screenshots.

### Fixed
- Cross-process named Mutex (`Local\BatteryPulseLogLock`) preventing concurrent log write/rotation races.
- Safe `[double]::TryParse` handling in `powercfg` XML battery report parsing.
- Extended WhatsApp protocol URI length guard and post-launch settle delay before clicking `Send`.
- Partial delivery failure tracking (`last_partial_error`) instead of silently clearing errors.
- Dashboard `Save` validation now routes errors cleanly to either the `Alerts` or `Safety` view.
- Dashboard history search now matches masked `DisplayDetail` consistently.
- Graceful shutdown polling (up to 5s) in `stop_monitor.bat` and `Dashboard.ps1`.
- Complete removal of legacy personal handles from IPC mutex/task names (`Mxcro*` → `BatteryPulse*`).
- `SystemEvents.SessionEnding` cleanup handler for clean Windows shutdown/logoff.

## [2.0.0] — 2026-12-27
### Added
- Modular PowerShell architecture (`Core.ps1`, `AudioControl.ps1`, `WhatsApp.ps1`, `MonitorEngine.ps1`, `Dashboard.ps1`).
- Apple-inspired WPF Desktop Dashboard with Light/Dark/System themes, concentric battery ring gauge, `Ctrl+K` command palette, system tray icon, and 5 navigation views.
- Crash-safe `mic_restore_pending` persistence and auto hang-up attempt before unmuting.
- Immediate atomic state save after sending (eliminated duplicate alerts on restart).
- Quiet Hours with overnight wraparound and `CRITICAL` override.
- Automated zero-dependency test suite (`tests/run_tests.ps1`).

## [1.0.0] — 2026-12-16
### Added
- Initial single-file PowerShell battery monitor with WhatsApp Desktop alerts, reply ACK wait, and CoreAudio mic mute.
