<div align="center">

<img src="./assets/live-banner.svg" alt="BatteryPulse v3.0 OLED Power Instrument" width="100%"/>

<br/>

[![Bundle](https://img.shields.io/badge/IN_REPO_BUNDLE-Battery__WhatsApp__Alert.zip_(1.02_MB)-22C55E?style=for-the-badge&logo=github)](./Battery_WhatsApp_Alert.zip)
![Windows](https://img.shields.io/badge/Windows-10_%7C_11-0078D6?style=for-the-badge&logo=windows&logoColor=white)
![PowerShell](https://img.shields.io/badge/PowerShell-5.1%2B_%2B_.NET_4.8_WPF-5391FE?style=for-the-badge&logo=powershell&logoColor=white)
![Dependencies](https://img.shields.io/badge/External_Deps-ZERO-30D158?style=for-the-badge)
![Version](https://img.shields.io/badge/Version-3.0.0-4ADE80?style=for-the-badge)

[![Author](https://img.shields.io/badge/BUILT_BY-mxcro--exe-0F172A?style=for-the-badge&logo=github)](https://github.com/mxcro-exe)
[![License](https://img.shields.io/badge/LICENSE-PROPRIETARY_%C2%A9_mxcro-EF4444?style=for-the-badge)](./LICENSE)

</div>

---

## Keep Your Battery in the Healthy 25%–78% Sweet Spot

No Python. No Node. No Electron. No paid cloud APIs. **BatteryPulse v3.0** runs natively on Windows 10/11 using pure **PowerShell 5.1 + .NET 4.8 WPF**, delivering multi-channel alerts, predictive charge ETA, a live sparkline dashboard, full-screen gaming protection, and crash-safe **Dual-Role CoreAudio Mic-Guard** voice call escalation.

<div align="center">
<img src="./assets/showcase.svg" alt="BatteryPulse Mic-Guard & Multi-Channel Flow" width="100%"/>
</div>

---

## What's Inside v3.0 vs Basic Scripts

| Capability | Typical Scripts | BatteryPulse v3.0 |
| :--- | :--- | :--- |
| **Runtime** | Python / Node / Electron | **Zero dependencies** (PowerShell 5.1 + WPF) |
| **UI & Themes** | Console window | **Light / Dark / System** WPF app + Tray + `Ctrl+K` palette |
| **Alert Channels** | Single channel | **WhatsApp + Discord rich embeds + Telegram Bot + Custom Webhooks** (`ntfy.sh`, Slack, Home Assistant) |
| **Battery Intel** | Raw `%` only | Charge/discharge rate (`%/hr`), predictive **ETA**, sparkline chart & **`0–100` Longevity Score** |
| **Smart Reply ACK** | Exact match only | Natural **English + Tanglish** (`m`, `mm`, `ok`, `okay`, `k`, `kk`, `done`, `seri`, `sari`, `plugged`, `unplugged`, `aama`) |
| **Gaming / Fullscreen** | Steals focus mid-game | Win32 `SHQueryUserNotificationState` defers UI automation |
| **Voice Escalation** | Leaves mic hot on crash | **Dual-Role Mic-Guard (`eConsole` + `eCommunications`)**, persists `mic_safety_hold`, hangs up *before* unmuting |
| **Restart Safety** | Duplicate spam | Atomic state persistence + `cooldown_minutes` anti-flap + hysteresis (`3%`) |

---

## Dashboard Preview (Real App Screenshots)

<p align="center">
<img src="./docs/screenshots/overview-light.png" alt="Overview Light Mode" width="49%"/>
<img src="./docs/screenshots/overview-dark.png" alt="Overview Dark Mode" width="49%"/>
</p>

<details>
<summary><b>More Views — Alerts, Safety, History &amp; Settings</b></summary>
<br/>
<p align="center">
<img src="./docs/screenshots/alerts-dark.png" alt="Alerts View" width="49%"/>
<img src="./docs/screenshots/safety-light.png" alt="Safety View" width="49%"/>
</p>
<p align="center">
<img src="./docs/screenshots/history-light.png" alt="History View" width="49%"/>
<img src="./docs/screenshots/settings-dark.png" alt="Settings View" width="49%"/>
</p>
</details>

---

## Quick Launch Scripts & CLI Flags

### One-Click Batch Launchers
| Script | Action |
| :--- | :--- |
| `launch_dashboard.bat` | Open the WPF Dashboard (`Overview`, `Alerts`, `Safety`, `History`, `Settings`) |
| `start_monitor.bat` | Start background battery monitor engine |
| `stop_monitor.bat` | Gracefully stop monitor (polls up to `5s`) |
| `setup_autostart.bat` | Register automatic launch at Windows login |
| `remove_autostart.bat` | Cleanly remove autostart task |

### CLI Diagnostic Suite (`battery_alert.ps1`)
```powershell
.\battery_alert.ps1 -Status       # Show live charge, ETA, state & Mic-Guard status
.\battery_alert.ps1 -Doctor       # Verify WhatsApp, CoreAudio, config & permissions
.\battery_alert.ps1 -Health       # Parse powercfg XML battery wear & longevity report
.\battery_alert.ps1 -ExportCsv    # Export masked telemetry history to CSV
.\battery_alert.ps1 -TestWebhook  # Test Discord / Telegram / custom webhook routing
```

---

## Configuration Schema (`config/config.example.json`)

Copy `config/config.example.json` to **`config/config.local.json`** (gitignored — placeholder phone numbers automatically force safe Dry-Run mode!). Key sections:
- **`thresholds`:** `low: 25`, `high: 78`, `critical: 12`, `hysteresis: 3`
- **`timing`:** `poll_seconds: 30`, `reply_timeout_seconds: 300`, `call_hold_seconds: 35`, `cooldown_minutes: 10`, `retry_max_attempts: 3`
- **`call_safety`:** `enable_voice_call`, `mute_mic_before_call`, `mute_both_audio_roles`, `attempt_hangup_before_unmute`, `keep_mic_muted_if_hangup_fails`
- **`smart_rules`:** `respect_fullscreen_apps`, `auto_reload_external_config`, `block_live_send_on_placeholders`
- **`quiet_hours`:** Overnight wraparound (`23:30` → `06:30`) with `CRITICAL` override
- **`channels`:** `whatsapp_enabled`, `discord_webhook_url`, `telegram_bot_token`, `telegram_chat_id`, `custom_webhook_url`

---

## Modules, Tests & In-Repo Bundle

- **`src/`** — `Core.ps1`, `BatteryIntel.ps1`, `AudioControl.ps1`, `Notifiers.ps1`, `WhatsApp.ps1`, `MonitorEngine.ps1`, `Dashboard.ps1`
- **Tests:** Run `powershell -ExecutionPolicy Bypass -File tests/run_tests.ps1`
- **Bundle:** [`Battery_WhatsApp_Alert.zip` (1.02 MB)](./Battery_WhatsApp_Alert.zip) right inside repo root · **© mxcro (All Rights Reserved)** · GitHub Actions CI (`windows-latest`).

---

## License & Author

**Built & Maintained by [mxcro (`mxcro-exe`)](https://github.com/mxcro-exe)**  
**Copyright © 2026–2027 mxcro (mxcro-exe). All Rights Reserved.**

This project (*BatteryPulse v3.0 — Zero-Dependency Windows Battery Guard*) is distributed under a **Proprietary Software License — All Rights Reserved**. See [`LICENSE`](./LICENSE) for full terms, third-party exclusions, and authorization contact details.

<div align="center">
<br/>
<img src="./assets/footer-wave.svg" alt="BatteryPulse ECG Footer" width="100%"/>
</div>
