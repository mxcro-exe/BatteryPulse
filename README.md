    <div align="center">

    <img src="./assets/live-banner.svg" alt="BATTERYPULSE Live Animated Banner" width="100%"/>

    <br/>

    [![Download](https://img.shields.io/badge/PACKAGE-DOWNLOAD-22C55E?style=for-the-badge&logo=github)](./Battery_WhatsApp_Alert.zip)
    [![Owner](https://img.shields.io/badge/MAINTAINER-mxcro--exe-0F172A?style=for-the-badge&logo=github)](https://github.com/mxcro-exe)
    [![Status](https://img.shields.io/badge/STATUS-ZERO_DEPENDENCY-10B981?style=for-the-badge)]()

    </div>

    ---

    ## Overview

    Zero-dependency Windows 10/11 battery monitor written natively in **PowerShell 5.1 + .NET WPF**. Sends automated WhatsApp alerts with natural **English + Tanglish** reply recognition, animated circular battery ring dashboard, `Ctrl+K` command palette, quiet hours, and crash-safe muted voice-call fallback (**Mic-Guard**).

    > **Package Download:** [Download `Battery_WhatsApp_Alert.zip` (1.02 MB)](./Battery_WhatsApp_Alert.zip)

    ## Key Highlights

    - **100% Native Windows** — No Python, Node.js, browser extension, or paid cloud API needed.
- **Crash-Safe Mic-Guard** — Persists mute state before calling & confirms hang-up before unmuting.
- **Zero Duplicate Alerts** — Atomic flag persistence + named `EventWaitHandle` IPC reload.
- **Complete Release** — Source files and `Battery_WhatsApp_Alert.zip` packaged side-by-side.

    ## Architecture

    ```mermaid
    flowchart LR
  BAT["PowerStatus + powercfg"] --> ENG["MonitorEngine.ps1"]
  ENG --> UI["WPF Dashboard + Tray"]
  ENG --> WA["WhatsApp UIA + ACK"]
  WA -->|"No reply"| MIC["CoreAudio Mic-Guard Call"]
    ```

    ## Structure

    | Component | Details |
    |---|---|
    | **Contents** | `battery_alert.ps1`, `src/`, `config/config.example.json`, `tests/`, `Battery_WhatsApp_Alert.zip` |
    | **Visuals** | `assets/live-banner.svg` & `assets/footer-wave.svg` |
    | **Release Package** | [Download `Battery_WhatsApp_Alert.zip` (1.02 MB)](./Battery_WhatsApp_Alert.zip) |

    ## Quick Start

    ```powershell
launch_dashboard.bat
# or background monitor:
start_monitor.bat
```

    ## Notes

    > Personal phone numbers belong only inside gitignored `config/config.local.json`.

    <div align="center">
    <br/>
    <img src="./assets/footer-wave.svg" alt="BATTERYPULSE Footer" width="100%"/>
    </div>
