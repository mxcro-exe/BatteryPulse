# Security Policy

## Privacy & Security Guarantees
- **100% Local Execution** — BatteryPulse runs solely on your Windows machine. There are no telemetry endpoints, analytics, or hosted servers.
- **Gitignored Secrets** — `.gitignore` excludes `config/config.local.json`, `config/config.json`, `config/secrets*.json`, logs, runtime state, telemetry, and CSV/diagnostics exports.
- **Automatic Masking** — `Mask-TextSecrets` redacts 10–15 digit phone numbers, Discord webhook URLs, and Telegram bot tokens inside logs, UI history views, CSV exports, and diagnostic bundles.
- **Dual-Role Mic-Guard** — Persists original capture endpoint mute states (`eConsole` + `eCommunications`) *before* muting, auto-recovers after crashes, and keeps microphones muted (`mic_safety_hold`) if call hang-up cannot be confirmed.
- **Placeholder Safety Guard** — Blocks live WhatsApp sends when template placeholder numbers are still configured.

## Supported Versions
| Version | Supported |
|---|---|
| `3.x` | Yes |
| `< 3.0` | Upgrade recommended |

## Reporting a Vulnerability
Please **do not** open a public issue for security vulnerabilities. Use GitHub's private **Security Advisories** feature on this repository with reproduction steps and affected file/line details.
