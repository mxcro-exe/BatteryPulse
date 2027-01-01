<p align="center">
  <img src="docs/assets/banner.svg" alt="BatteryPulse v3.0 — Zero-Dependency Windows Battery Guard" width="100%"/>
</p>

<p align="center">
  <a href="https://github.com/mxcro-exe/BatteryPulse/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/mxcro-exe/BatteryPulse/ci.yml?branch=main&style=flat-square&label=CI" alt="CI Status"/></a>
  <img src="https://img.shields.io/badge/Windows-10%20%7C%2011-0078D6?style=flat-square&logo=windows&logoColor=white" alt="Windows 10/11"/>
  <img src="https://img.shields.io/badge/PowerShell-5.1%2B-5391FE?style=flat-square&logo=powershell&logoColor=white" alt="PowerShell 5.1+"/>
  <img src="https://img.shields.io/badge/Dependencies-Zero-30D158?style=flat-square" alt="Zero Dependencies"/>
  <img src="https://img.shields.io/badge/Version-3.0.0-6FB3FF?style=flat-square" alt="Version 3.0.0"/>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-F59E0B?style=flat-square" alt="MIT License"/></a>
</p>

<p align="center">
  <b>Keep your laptop battery in the healthy 25%–78% sweet spot automatically.</b><br/>
  Native Windows WPF dashboard · Multi-channel alerts (WhatsApp, Discord, Telegram, Webhooks) · Predictive ETA · Dual-Role CoreAudio Mic-Guard.
</p>

---

## Dashboard Showcase

<p align="center">
  <img src="docs/screenshots/overview-light.png" alt="BatteryPulse Overview Light Mode" width="49%"/>
  <img src="docs/screenshots/overview-dark.png" alt="BatteryPulse Overview Dark Mode" width="49%"/>
</p>

<details>
<summary><b>More views (Alerts &amp; Templates, Safety &amp; Multi-Channel, History &amp; Health, Settings)</b></summary>
<br/>
<p align="center">
  <img src="docs/screenshots/alerts-dark.png" alt="Alerts and Contacts View" width="49%"/>
  <img src="docs/screenshots/safety-light.png" alt="Safety, Quiet Hours and Multi-Channel Routing" width="49%"/>
</p>
<p align="center">
  <img src="docs/screenshots/history-light.png" alt="History, Breakdown and Battery Health View" width="49%"/>
  <img src="docs/screenshots/settings-dark.png" alt="Settings and Keyboard Shortcuts View" width="49%"/>
</p>
</details>

---

## Why BatteryPulse?

Most laptop battery scripts are either brittle one-liners, require Python/Node runtimes, spam you while gaming, or blindly unmute your microphone after an automated call. **BatteryPulse** is built like a real native desktop utility — **zero installs, zero cloud servers, privacy by design**:

| Feature | Basic Scripts | BatteryPulse v3.0 |
|---|---|---|
| Runtime / Dependencies | Python / Node / Electron | **Zero** (native PowerShell 5.1 + .NET 4.8 WPF) |
| Desktop UI | Console window only | **Light/Dark/System WPF app + Tray + `Ctrl+K`** |
| Alert Channels | Single channel | **WhatsApp + Discord + Telegram + Webhook (`ntfy.sh`, Slack, Home Assistant)** |
| Unanswered Escalation | None or risky live mic | **Dual-Role Mic-Guard (`eConsole` + `eCommunications`) + Auto Hang-Up + Crash Recovery** |
| Gaming / Full-Screen | Steals window focus | **`SHQueryUserNotificationState` guard** defers UI automation |
| Battery Intelligence | Raw percentage only | **Charge rate (`%/hr`), predictive ETA, live sparkline, Longevity Score** |
| Restart Safety | Duplicate alerts | **Atomic state commit + anti-flap cooldown + hysteresis** |
| Privacy & Secrets | Hardcoded in scripts | **Gitignored config + automatic masking in logs, UI, CSV & diagnostics** |

---

## Key Features

- **Multi-Channel Alert Dispatcher** — Fan out alerts simultaneously to WhatsApp Desktop, Discord rich embeds, Telegram bots, or any HTTP endpoint (`ntfy.sh`, Slack, Pushover, Home Assistant, Power Automate) with TLS 1.2 enforced.
- **Smart Reply ACK Recognition (English + Tanglish)** — Watches WhatsApp chat previews for `ok`, `okay`, `mm`, `m`, `kk`, `k`, `done`, `seri`, `sari`, `plugged`, `unplugged`, `aama` (plus elongated forms like `okkk`/`mmm` and friendly suffixes like `ok da` / `done bro`). Strips timestamps, `Read`, `Delivered`, `Unread <N>`, media labels, and ignores bot echoes.
- **Dual-Role CoreAudio Mic-Guard** — Persists original mute states for **both** Default Console and Default Communications capture devices *before* muting. Auto-recovers after crashes/forced kills, attempts call hang-up *before* unmuting, and enforces a separate **`mic_safety_hold`** flag if hang-up cannot be confirmed (won't silently unmute on restart!).
- **Battery Intelligence Engine** — Rolling local telemetry powers a **live charge/discharge rate (`%/hr`)**, **predictive ETA to your target limit**, **0–100 Longevity Score**, and a **smooth WPF sparkline chart** with dashed threshold lines.
- **Full-Screen / Presentation Guard** — Detects games, movies, and presentations via Win32 `SHQueryUserNotificationState` and routes alerts silently through background webhooks + desktop notification instead of stealing focus.
- **Quiet Hours & Critical Override** — Suppresses voice calls (or non-critical messages) overnight while guaranteeing `CRITICAL` battery alerts always break through.
- **Anti-Flap Cooldown & External Auto-Reload** — Prevents spam from loose charger cables (`cooldown_minutes`) and hot-reloads whenever `config/config.local.json` changes externally.
- **First-Run Placeholder Guard** — Blocks accidental live WhatsApp sends while `config.example.json` placeholder numbers remain configured.
- **Rich CLI Suite** — `-Status`, `-Doctor`, `-Health`, `-ExportCsv`, `-TestWebhook`, `-TestAlert -DryRun`, plus full v1/v2 compatibility flags.

---

## Architecture

```mermaid
flowchart LR
    UI["Dashboard.ps1 (WPF)\nRing · Sparkline · Tray · Ctrl+K"] -->|"Save & Signal Reload"| CFG["config/config.local.json\n(gitignored)"]
    UI -->|"Reads Live State"| STATE["battery_state.json\n(Atomic Write)"]
    BAT["Windows PowerStatus\n& powercfg XML"] --> INTEL["BatteryIntel.ps1\nRate · ETA · Longevity"]
    INTEL --> ENG["MonitorEngine.ps1\nCooldown · Quiet · Fullscreen Guard"]
    CFG --> ENG
    ENG --> STATE
    ENG --> LOG["Locked Rotating Log\n+ JSONL Events"]
    ENG --> WA["WhatsApp.ps1\nUIA · Retry · ACK Parser"]
    ENG --> EXT["Notifiers.ps1\nDiscord · Telegram · Webhook"]
    WA -->|"Unanswered Timeout"| AUD["AudioControl.ps1\nDual-Role Mic-Guard"]
    WA -.->|"Fallback"| TOAST["Desktop Notification\n+ Sound Chime"]
```

### Project Layout

```text
BatteryPulse/
├── battery_alert.ps1            # Entry point (headless monitor, -Gui, -Status, -Doctor, -Health, -ExportCsv)
├── launch_dashboard.bat         # Opens the Light/Dark WPF Desktop Dashboard
├── start_monitor.bat            # Starts background monitor silently
├── stop_monitor.bat             # Graceful EventWaitHandle stop (polls exit before fallback)
├── setup_autostart.bat          # Registers Windows logon task (BatteryPulseAutoStart)
├── remove_autostart.bat         # Stops monitor & removes scheduled task cleanly
├── config/
│   └── config.example.json      # Safe v3 template (copy to config.local.json — gitignored)
├── src/
│   ├── Core.ps1                 # Config validation, atomic state, locked rotating logs, Win32 helpers
│   ├── AudioControl.ps1         # Dual-Role CoreAudio COM Mic-Guard (eConsole + eCommunications)
│   ├── WhatsApp.ps1             # Hardened WhatsApp Desktop UIA, templates, ACK parser & auto hang-up
│   ├── Notifiers.ps1            # Discord, Telegram & custom webhook dispatcher
│   ├── BatteryIntel.ps1         # Telemetry, %/hr rate regression, predictive ETA & Longevity Score
│   ├── MonitorEngine.ps1        # Pure testable decision logic, cooldown, fullscreen guard & loop
│   └── Dashboard.ps1            # Native WPF Desktop UI (5 views, sparkline, themes, command palette)
├── tests/
│   └── run_tests.ps1            # Zero-dependency automated test suite (PS 5.1 StrictMode)
├── docs/
│   ├── assets/banner.svg        # Repository hero banner
│   └── screenshots/             # Light & Dark mode showcase captures (synthetic demo data only)
└── .github/
    ├── workflows/ci.yml         # Automated Windows CI tests + secret hygiene scan
    └── ISSUE_TEMPLATE/          # Bug & feature report templates
```

---

## Quick Start

### 1. Clone & Configure (30 seconds)
```powershell
git clone https://github.com/mxcro-exe/BatteryPulse.git
cd BatteryPulse
Copy-Item config\config.example.json config\config.local.json
```

### 2. Launch the Dashboard
Double-click **`launch_dashboard.bat`** (or run `.\battery_alert.ps1 -Gui`).
- While placeholder numbers remain, **Setup Mode** safely pauses live WhatsApp sends.
- Open **Alerts & Contacts**, enter your real WhatsApp numbers (or add a Discord/Telegram/`ntfy.sh` webhook in **Safety & Schedule**), and click **Save & Reload Monitor**.

### 3. Run Automatically in the Background
- **Manual:** double-click `start_monitor.bat` (or click **Start Monitor** inside the Dashboard).
- **Graceful stop:** double-click `stop_monitor.bat`.
- **Start at Windows logon:** double-click `setup_autostart.bat` (or click **Enable Autostart** in Settings).

---

## CLI Power Commands

```powershell
.\battery_alert.ps1 -Status                 # Live battery %, rate, ETA, longevity, monitor & mic status
.\battery_alert.ps1 -Doctor                 # Full pass/warn environment check (PS, WhatsApp, dual mics, task)
.\battery_alert.ps1 -Health                 # Windows powercfg wear report + Longevity Score
.\battery_alert.ps1 -ExportCsv              # Sanitized CSV export of event history (numbers masked)
.\battery_alert.ps1 -TestAlert -DryRun      # Safe dry-run alert preview (sends nothing)
.\battery_alert.ps1 -TestWebhook -DryRun    # Validate Discord / Telegram / custom webhook JSON payloads
.\battery_alert.ps1 -Gui                    # Launch the WPF Desktop Dashboard
```

---

## Optional Multi-Channel Examples

No extra SDKs required — add any URL/token to `config/config.local.json` (gitignored):

- **ntfy.sh (instant phone push in 10 seconds):**
  ```json
  "custom_webhook_url": "https://ntfy.sh/your-private-topic-name"
  ```
- **Discord (rich color-coded embeds):**
  ```json
  "discord_webhook_url": "https://discord.com/api/webhooks/YOUR_ID/YOUR_TOKEN"
  ```
- **Telegram Bot:**
  ```json
  "telegram_bot_token": "123456789:YOUR_BOT_TOKEN",
  "telegram_chat_id": "YOUR_CHAT_ID"
  ```

---

## Keyboard Shortcuts

| Shortcut | Action |
|---|---|
| `Ctrl + 1` … `Ctrl + 5` | Switch views (Overview, Alerts & Contacts, Safety & Schedule, History & Health, Settings) |
| `Ctrl + K` | Open Quick Command Palette (fuzzy search actions & views) |
| `Ctrl + S` | Validate, save settings & live-reload running monitor |
| `Ctrl + R` | Refresh battery sensor, sparkline, readiness & history |
| `Ctrl + T` | Run a safe Dry-Run alert test |
| `Esc` | Close Command Palette overlay |

---

## Testing & Quality

Runs cleanly in **PowerShell 5.1 STA** with `Set-StrictMode -Version Latest` using isolated temp directories (never sends real messages/calls or touches your files):

```powershell
powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File .\tests\run_tests.ps1
```

Verified automatically on every push via [GitHub Actions CI](.github/workflows/ci.yml) (`windows-latest`), including a secret/webhook hygiene scan.

---

## Privacy & Security

- **100% Local** — Zero telemetry, zero analytics, zero third-party cloud servers.
- **Gitignored Secrets** — `config/config.local.json`, `config/config.json`, logs, state, telemetry, CSVs, and diagnostics are excluded from git.
- **Automatic Secret Redaction** — `Mask-TextSecrets` masks phone numbers, Discord webhook URLs, and Telegram bot tokens across logs, UI views, CSV exports, and diagnostic bundles.
- **Dual-Role Mic-Guard** — Protects microphone privacy even across crashes, forced stops, and unconfirmed call hang-ups.

See [SECURITY.md](SECURITY.md) and [CONTRIBUTING.md](CONTRIBUTING.md) for details.

---

## License

Licensed under the [MIT License](LICENSE). Built with zero bloat for Windows 10 & 11.
