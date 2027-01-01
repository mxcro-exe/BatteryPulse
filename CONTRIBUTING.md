# Contributing to BatteryPulse

Thank you for helping make **BatteryPulse** better!

## Principles
1. **Zero External Dependencies** — Everything must run natively on Windows 10/11 with PowerShell 5.1 and .NET Framework 4.8+. Do not add `npm`, `pip`, or binary packages.
2. **Privacy First** — Never commit phone numbers, contact names, webhook URLs, Telegram tokens, logs, or runtime JSON files. Always run tests with isolated temp directories.
3. **StrictMode Clean** — Every script and test runs under `Set-StrictMode -Version Latest`.
4. **PowerShell 5.1 Compatible** — Avoid PS 7-only syntax (`??`, `?:`, `&&`, `ConvertFrom-Json -AsHashtable`).

## Local Setup & Testing
```powershell
git clone https://github.com/mxcro-exe/BatteryPulse.git
cd BatteryPulse

# Run the full automated test suite (never sends real alerts or calls)
powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File .\tests\run_tests.ps1

# Check environment diagnostics
.\battery_alert.ps1 -Doctor
```

## Pull Request Checklist
- [ ] All PowerShell files pass AST syntax parsing and `tests\run_tests.ps1` with 0 failures.
- [ ] No personal phone numbers, tokens, webhook URLs, or logs are staged.
- [ ] New config keys are added to `New-DefaultConfig`, `config/config.example.json`, `Test-AppConfig`, and `README.md`.
- [ ] UI changes are visually checked in **both** Light and Dark modes.
