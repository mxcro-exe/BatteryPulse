# src/Core.ps1 — Shared paths, config validation, atomic state, locked rotating logger, telemetry & Win32 helpers

$script:MonitorMutexName   = "Local\BatteryPulseMonitor"
$script:DashboardMutexName = "Local\BatteryPulseDashboard"
$script:LogMutexName       = "Local\BatteryPulseLogLock"
$script:StopEventName      = "Local\BatteryPulseStop"
$script:ReloadEventName    = "Local\BatteryPulseReload"
$script:TaskName           = "BatteryPulseAutoStart"
$script:AppVersion         = "3.0.0"

if (-not ("ShellStateNative" -as [type])) {
    Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;

public static class ShellStateNative {
    [DllImport("shell32.dll")]
    public static extern int SHQueryUserNotificationState(out int pquns);
}
"@
}

function Get-AppPaths {
    param([string]$BaseDir)
    if ([string]::IsNullOrWhiteSpace($BaseDir)) {
        $BaseDir = Split-Path -Parent $PSScriptRoot
        if (-not (Test-Path (Join-Path $BaseDir "battery_alert.ps1"))) {
            $BaseDir = $PSScriptRoot
        }
    }
    return [PSCustomObject]@{
        BaseDir           = $BaseDir
        ConfigDir         = Join-Path $BaseDir "config"
        LocalConfigPath   = Join-Path $BaseDir "config\config.local.json"
        ConfigPath        = Join-Path $BaseDir "config\config.json"
        ExampleConfigPath = Join-Path $BaseDir "config\config.example.json"
        StatePath         = Join-Path $BaseDir "battery_state.json"
        LogPath           = Join-Path $BaseDir "battery_monitor.log"
        EventsPath        = Join-Path $BaseDir "battery_events.jsonl"
        TelemetryPath     = Join-Path $BaseDir "battery_telemetry.jsonl"
        EntryScriptPath   = Join-Path $BaseDir "battery_alert.ps1"
    }
}

function Write-Utf8FileAtomic {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Content
    )
    $dir = Split-Path -Parent $Path
    if (-not [string]::IsNullOrWhiteSpace($dir) -and -not (Test-Path $dir)) {
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
    }
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    $tmp = "$Path.tmp.$PID.$([guid]::NewGuid().ToString('N').Substring(0, 8))"
    try {
        [System.IO.File]::WriteAllText($tmp, $Content, $utf8NoBom)
        if (Test-Path $Path) {
            try {
                [System.IO.File]::Replace($tmp, $Path, $null, $true)
                return
            } catch {
                Move-Item -Path $tmp -Destination $Path -Force
                return
            }
        }
        Move-Item -Path $tmp -Destination $Path -Force
    } finally {
        if (Test-Path $tmp) {
            Remove-Item -Path $tmp -Force -ErrorAction SilentlyContinue
        }
    }
}

function Invoke-WithNamedLock {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][scriptblock]$Action,
        [int]$TimeoutMs = 2000
    )
    $mtx = New-Object System.Threading.Mutex($false, $Name)
    $acquired = $false
    try {
        try {
            $acquired = $mtx.WaitOne($TimeoutMs)
        } catch [System.Threading.AbandonedMutexException] {
            $acquired = $true
        }
        if ($acquired) {
            return (& $Action)
        }
        return $null
    } finally {
        if ($acquired) {
            try { $mtx.ReleaseMutex() } catch {}
        }
        $mtx.Dispose()
    }
}

function Get-DefaultTemplates {
    $redDot   = [char]::ConvertFromUtf32(0x1F534)
    $greenDot = [char]::ConvertFromUtf32(0x1F7E2)
    $siren    = [char]::ConvertFromUtf32(0x1F6A8)
    $lowBat   = [char]::ConvertFromUtf32(0x1FAAB)
    $fullBat  = [char]::ConvertFromUtf32(0x1F50B)
    $chartDn  = [char]::ConvertFromUtf32(0x1F4C9)
    $chartUp  = [char]::ConvertFromUtf32(0x1F4C8)
    $bolt     = [char]::ConvertFromUtf32(0x26A1)
    $plug     = [char]::ConvertFromUtf32(0x1F50C)
    $warn     = [char]::ConvertFromUtf32(0x26A0) + [char]0xFE0F
    $robot    = [char]::ConvertFromUtf32(0x1F916)
    $le       = [char]0x2264
    $sep      = ([string][char]0x2501) * 18

    return [PSCustomObject]@{
        low      = @("$redDot BATTERY LOW", $sep, "$lowBat Charge  :  {pct}% ({eta})", "$chartDn Limit   :  {threshold}% or below", "$bolt Action  :  Plug in the charger", $sep, "$robot BatteryPulse ON (${le}{low}% | >{high}%)") -join "`n"
        high     = @("$greenDot BATTERY ALERT", $sep, "$fullBat Charge  :  {pct}% ({eta})", "$chartUp Limit   :  Above {threshold}%", "$plug Action  :  Unplug the charger", $sep, "$robot BatteryPulse ON (${le}{low}% | >{high}%)") -join "`n"
        critical = @("$siren BATTERY CRITICAL", $sep, "$lowBat Charge  :  {pct}% ({eta})", "$warn Limit   :  {threshold}% or below", "$bolt Action  :  Plug in IMMEDIATELY", $sep, "$robot Device: {device} | {time}") -join "`n"
    }
}

function New-DefaultConfig {
    return [PSCustomObject]@{
        schema_version      = 3
        profile_name        = "Balanced"
        alert_phones        = @()
        call_phone          = ""
        reply_contact_names = @()
        call_contact_name   = ""
        thresholds          = [PSCustomObject]@{
            low        = 25
            high       = 78
            critical   = 12
            hysteresis = 3
        }
        timing              = [PSCustomObject]@{
            poll_seconds                 = 30
            reply_timeout_seconds        = 300
            call_hold_seconds            = 35
            retry_max_attempts           = 3
            retry_backoff_seconds        = 20
            whatsapp_button_wait_seconds = 20
            cooldown_minutes             = 10
        }
        call_safety         = [PSCustomObject]@{
            enable_voice_call              = $true
            mute_mic_before_call           = $true
            mute_both_audio_roles          = $true
            attempt_hangup_before_unmute   = $true
            keep_mic_muted_if_hangup_fails = $true
        }
        smart_rules         = [PSCustomObject]@{
            respect_fullscreen_apps        = $true
            auto_reload_external_config    = $true
            block_live_send_on_placeholders = $true
        }
        quiet_hours         = [PSCustomObject]@{
            enabled                      = $false
            start                        = "23:30"
            end                          = "06:30"
            suppress_voice_call          = $true
            suppress_non_critical_alerts = $false
        }
        channels            = [PSCustomObject]@{
            whatsapp_enabled    = $true
            discord_webhook_url = ""
            telegram_bot_token  = ""
            telegram_chat_id    = ""
            custom_webhook_url  = ""
        }
        reply_keywords      = @("m", "mm", "ok", "okay", "k", "kk", "done", "seri", "sari", "plugged", "unplugged", "aama")
        notifications       = [PSCustomObject]@{
            desktop_fallback_enabled = $true
            sound_enabled            = $true
        }
        telemetry           = [PSCustomObject]@{
            enabled     = $true
            max_samples = 288
        }
        logging             = [PSCustomObject]@{
            max_log_bytes   = 2097152
            max_log_backups = 3
        }
        ui                  = [PSCustomObject]@{
            theme              = "System"
            reduced_motion     = $false
            minimize_to_tray   = $true
            start_with_monitor = $false
        }
        templates           = Get-DefaultTemplates
    }
}

function Merge-ConfigObject {
    param($Defaults, $Override)
    if ($null -eq $Override) { return $Defaults }
    foreach ($prop in $Defaults.PSObject.Properties) {
        $name = $prop.Name
        $overrideProp = $Override.PSObject.Properties[$name]
        if ($null -eq $overrideProp) { continue }
        $defVal = $prop.Value
        $ovrVal = $overrideProp.Value
        if ($null -eq $ovrVal) { continue }
        if ($defVal -is [PSCustomObject] -and $ovrVal -is [PSCustomObject]) {
            Merge-ConfigObject -Defaults $defVal -Override $ovrVal | Out-Null
        } else {
            $Defaults.$name = $ovrVal
        }
    }
    return $Defaults
}

function Resolve-ConfigPath {
    param([Parameter(Mandatory)]$Paths)
    if (Test-Path $Paths.LocalConfigPath) { return $Paths.LocalConfigPath }
    if (Test-Path $Paths.ConfigPath) { return $Paths.ConfigPath }
    return $Paths.ExampleConfigPath
}

function Get-AppConfig {
    param(
        [Parameter(Mandatory)]$Paths,
        [string]$ExplicitPath = ""
    )
    $defaults = New-DefaultConfig
    $chosen = if (-not [string]::IsNullOrWhiteSpace($ExplicitPath)) { $ExplicitPath } else { Resolve-ConfigPath -Paths $Paths }
    if (Test-Path $chosen) {
        try {
            $raw = [System.IO.File]::ReadAllText($chosen, [System.Text.Encoding]::UTF8)
            $parsed = $raw | ConvertFrom-Json
            $defaults = Merge-ConfigObject -Defaults $defaults -Override $parsed
        } catch {
            throw "Failed to parse configuration file '$chosen': $($_.Exception.Message)"
        }
    }
    $defaults.alert_phones = @($defaults.alert_phones | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) } | ForEach-Object { ([string]$_).Trim() })
    $defaults.reply_contact_names = @($defaults.reply_contact_names | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) } | ForEach-Object { ([string]$_).Trim() })
    $defaults.reply_keywords = @($defaults.reply_keywords | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) } | ForEach-Object { ([string]$_).Trim().ToLowerInvariant() })
    return $defaults
}

function Save-AppConfig {
    param(
        [Parameter(Mandatory)]$Paths,
        [Parameter(Mandatory)]$Config,
        [string]$TargetPath = ""
    )
    $dest = if (-not [string]::IsNullOrWhiteSpace($TargetPath)) { $TargetPath } else { $Paths.LocalConfigPath }
    $json = $Config | ConvertTo-Json -Depth 12
    Write-Utf8FileAtomic -Path $dest -Content $json
    return $dest
}

function Test-HasPlaceholderPhones {
    param([Parameter(Mandatory)]$Config)
    foreach ($p in @($Config.alert_phones)) {
        if ([string]$p -match "^91000000000\d$") { return $true }
    }
    if ([string]$Config.call_phone -match "^91000000000\d$") { return $true }
    return $false
}

function Test-HttpUrlValid {
    param([string]$Url)
    if ([string]::IsNullOrWhiteSpace($Url)) { return $true }
    $uri = $null
    if ([System.Uri]::TryCreate($Url.Trim(), [System.UriKind]::Absolute, [ref]$uri)) {
        return ($uri.Scheme -in @("https", "http"))
    }
    return $false
}

function Test-AppConfig {
    param([Parameter(Mandatory)]$Config)
    $errors = New-Object System.Collections.Generic.List[string]
    $warnings = New-Object System.Collections.Generic.List[string]

    $waEnabled = [bool]$Config.channels.whatsapp_enabled
    $hasDiscord = -not [string]::IsNullOrWhiteSpace([string]$Config.channels.discord_webhook_url)
    $hasTelegram = (-not [string]::IsNullOrWhiteSpace([string]$Config.channels.telegram_bot_token)) -and (-not [string]::IsNullOrWhiteSpace([string]$Config.channels.telegram_chat_id))
    $hasWebhook = -not [string]::IsNullOrWhiteSpace([string]$Config.channels.custom_webhook_url)

    $phones = @($Config.alert_phones)
    if ($waEnabled) {
        if ($phones.Count -eq 0 -and -not ($hasDiscord -or $hasTelegram -or $hasWebhook)) {
            $errors.Add("At least one alert phone number (or an external webhook/Telegram/Discord channel) is required.")
        }
        $seenPhones = New-Object 'System.Collections.Generic.HashSet[string]'
        foreach ($p in $phones) {
            if ($p -notmatch "^\d{8,15}$") {
                $errors.Add("Invalid alert phone number '$p' (use 8-15 digits with country code, no '+' or spaces).")
            } elseif ($p -match "^91000000000\d$") {
                $warnings.Add("Placeholder phone number detected; replace with your real WhatsApp number in Alerts & Contacts.")
            }
            if (-not $seenPhones.Add($p)) {
                $warnings.Add("Duplicate alert phone number '$p' found; consider removing duplicates.")
            }
        }
    }

    if ($waEnabled -and [bool]$Config.call_safety.enable_voice_call) {
        if ([string]::IsNullOrWhiteSpace($Config.call_phone)) {
            $errors.Add("Voice call phone number is required when voice call fallback is enabled.")
        } elseif ($Config.call_phone -notmatch "^\d{8,15}$") {
            $errors.Add("Invalid call phone number '$($Config.call_phone)' (digits only, 8-15 length).")
        }
    }

    if (-not (Test-HttpUrlValid ([string]$Config.channels.discord_webhook_url))) {
        $errors.Add("Discord webhook URL must start with https:// or http://.")
    }
    if (-not (Test-HttpUrlValid ([string]$Config.channels.custom_webhook_url))) {
        $errors.Add("Custom webhook URL must start with https:// or http://.")
    }
    $hasTok = -not [string]::IsNullOrWhiteSpace([string]$Config.channels.telegram_bot_token)
    $hasCid = -not [string]::IsNullOrWhiteSpace([string]$Config.channels.telegram_chat_id)
    if ($hasTok -xor $hasCid) {
        $errors.Add("Telegram requires both bot token and chat ID.")
    }

    $low  = [int]$Config.thresholds.low
    $high = [int]$Config.thresholds.high
    $crit = [int]$Config.thresholds.critical
    $hyst = [int]$Config.thresholds.hysteresis

    if ($low -lt 5 -or $low -gt 90) { $errors.Add("Low threshold must be between 5% and 90%.") }
    if ($high -lt 10 -or $high -gt 100) { $errors.Add("High threshold must be between 10% and 100%.") }
    if ($low -ge $high) { $errors.Add("Low threshold ($low%) must be strictly lower than high threshold ($high%).") }
    if ($crit -lt 1 -or $crit -ge $low) { $errors.Add("Critical threshold ($crit%) must be between 1% and strictly below low threshold ($low%).") }
    if ($hyst -lt 1 -or $hyst -gt 15) { $errors.Add("Hysteresis must be between 1% and 15%.") }

    if ([int]$Config.timing.poll_seconds -lt 5 -or [int]$Config.timing.poll_seconds -gt 600) {
        $errors.Add("Poll interval must be between 5 and 600 seconds.")
    }
    if ([int]$Config.timing.reply_timeout_seconds -lt 10 -or [int]$Config.timing.reply_timeout_seconds -gt 3600) {
        $errors.Add("Reply wait timeout must be between 10 and 3600 seconds.")
    }
    if ([int]$Config.timing.call_hold_seconds -lt 5 -or [int]$Config.timing.call_hold_seconds -gt 180) {
        $errors.Add("Call hold duration must be between 5 and 180 seconds.")
    }
    if ([int]$Config.timing.retry_max_attempts -lt 1 -or [int]$Config.timing.retry_max_attempts -gt 10) {
        $errors.Add("Max retries must be between 1 and 10.")
    }
    if ([int]$Config.timing.retry_backoff_seconds -lt 5 -or [int]$Config.timing.retry_backoff_seconds -gt 300) {
        $errors.Add("Retry backoff must be between 5 and 300 seconds.")
    }
    if ([int]$Config.timing.whatsapp_button_wait_seconds -lt 5 -or [int]$Config.timing.whatsapp_button_wait_seconds -gt 60) {
        $errors.Add("WhatsApp button wait must be between 5 and 60 seconds.")
    }
    if ([int]$Config.timing.cooldown_minutes -lt 0 -or [int]$Config.timing.cooldown_minutes -gt 180) {
        $errors.Add("Cooldown minutes must be between 0 and 180.")
    }
    if ([int]$Config.logging.max_log_bytes -lt 65536) {
        $errors.Add("Max log size must be at least 65536 bytes (64 KB).")
    }
    if ([int]$Config.logging.max_log_backups -lt 1 -or [int]$Config.logging.max_log_backups -gt 20) {
        $errors.Add("Max log backups must be between 1 and 20.")
    }

    foreach ($timeKey in @("start", "end")) {
        $tVal = [string]$Config.quiet_hours.$timeKey
        $parsedTs = [TimeSpan]::Zero
        if ($tVal -notmatch "^\d{2}:\d{2}$" -or -not [TimeSpan]::TryParse($tVal, [ref]$parsedTs)) {
            $errors.Add("Quiet hours '$timeKey' must use 24-hour HH:mm format (got '$tVal').")
        }
    }

    foreach ($tplKey in @("low", "high", "critical")) {
        if ([string]::IsNullOrWhiteSpace([string]$Config.templates.$tplKey)) {
            $warnings.Add("Template '$tplKey' is empty; default template will be used at runtime.")
        }
    }

    if ($Config.ui.theme -notin @("System", "Light", "Dark")) {
        $errors.Add("UI theme must be 'System', 'Light', or 'Dark'.")
    }

    if ($waEnabled -and @($Config.reply_keywords).Count -eq 0) {
        $warnings.Add("No reply ACK keywords configured; every alert will escalate to a voice call if unanswered.")
    }

    return [PSCustomObject]@{
        IsValid           = ($errors.Count -eq 0)
        HasPlaceholders   = (Test-HasPlaceholderPhones -Config $Config)
        Errors            = @($errors)
        Warnings          = @($warnings)
    }
}

function Mask-PhoneNumber {
    param([string]$Phone)
    if ([string]::IsNullOrWhiteSpace($Phone)) { return "" }
    $digits = $Phone -replace "\D", ""
    if ($digits.Length -le 4) { return "****" }
    $prefixLen = if ($digits.Length -ge 10) { 2 } else { 1 }
    $suffixLen = 4
    $stars = "*" * [Math]::Max(2, $digits.Length - $prefixLen - $suffixLen)
    return $digits.Substring(0, $prefixLen) + $stars + $digits.Substring($digits.Length - $suffixLen)
}

function Mask-TextSecrets {
    param([string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return "" }
    $s = [regex]::Replace($Text, "\b\d{10,15}\b", { param($m) Mask-PhoneNumber $m.Value })
    $s = [regex]::Replace($s, "https://discord(?:app)?\.com/api/webhooks/[^\s""]+", "https://discord.com/api/webhooks/***")
    $s = [regex]::Replace($s, "bot\d+:[A-Za-z0-9_-]{20,}", "bot***:***")
    return $s
}

function New-DefaultState {
    return [PSCustomObject]@{
        low_alerted          = $false
        high_alerted         = $false
        critical_alerted     = $false
        last_alert           = ""
        last_alert_kind      = ""
        last_alert_pct       = 0
        last_alert_time      = ""
        last_low_sent_utc    = ""
        last_high_sent_utc   = ""
        last_crit_sent_utc   = ""
        mic_restore_pending  = $false
        mic_safety_hold      = $false
        mic_original_mute    = $false
        mic_saved_endpoints  = @()
        paused               = $false
        snooze_until         = ""
        pending_reply        = $null
        monitor_heartbeat    = ""
        monitor_pid          = 0
        last_battery_pct     = 0
        last_charging        = $false
        last_error           = ""
        last_partial_error   = ""
        total_alerts_sent    = 0
        total_acks_received  = 0
        total_calls_placed   = 0
        total_alerts_failed  = 0
    }
}

function Get-AppState {
    param([Parameter(Mandatory)]$Paths)
    $state = New-DefaultState
    if (Test-Path $Paths.StatePath) {
        try {
            $raw = [System.IO.File]::ReadAllText($Paths.StatePath, [System.Text.Encoding]::UTF8)
            if (-not [string]::IsNullOrWhiteSpace($raw)) {
                $parsed = $raw | ConvertFrom-Json
                foreach ($prop in $state.PSObject.Properties) {
                    $existing = $parsed.PSObject.Properties[$prop.Name]
                    if ($null -ne $existing) {
                        $state.($prop.Name) = $existing.Value
                    }
                }
            }
        } catch {
            Write-AppLog -Paths $Paths -Level "WARN" -Message "State file could not be parsed, using defaults: $($_.Exception.Message)"
        }
    }
    $state.mic_saved_endpoints = @($state.mic_saved_endpoints | Where-Object { $null -ne $_ })
    return $state
}

function Save-AppState {
    param(
        [Parameter(Mandatory)]$Paths,
        [Parameter(Mandatory)]$State
    )
    $json = $State | ConvertTo-Json -Depth 10
    Write-Utf8FileAtomic -Path $Paths.StatePath -Content $json
}

function Invoke-LogRotation {
    param(
        [Parameter(Mandatory)][string]$LogPath,
        [int]$MaxBytes = 2097152,
        [int]$MaxBackups = 3
    )
    if (-not (Test-Path $LogPath)) { return }
    try {
        $info = Get-Item -Path $LogPath -ErrorAction Stop
        if ($info.Length -lt $MaxBytes) { return }
        for ($i = $MaxBackups; $i -ge 1; $i--) {
            $src = if ($i -eq 1) { $LogPath } else { "$LogPath.$($i - 1)" }
            $dst = "$LogPath.$i"
            if (Test-Path $dst) { Remove-Item -Path $dst -Force -ErrorAction SilentlyContinue }
            if (Test-Path $src) { Move-Item -Path $src -Destination $dst -Force -ErrorAction SilentlyContinue }
        }
    } catch {}
}

function Write-AppLog {
    param(
        [Parameter(Mandatory)]$Paths,
        [Parameter(Mandatory)][string]$Message,
        [ValidateSet("INFO", "WARN", "ERROR", "DEBUG")][string]$Level = "INFO",
        [int]$MaxBytes = 2097152,
        [int]$MaxBackups = 3
    )
    try {
        Invoke-WithNamedLock -Name $script:LogMutexName -Action {
            Invoke-LogRotation -LogPath $Paths.LogPath -MaxBytes $MaxBytes -MaxBackups $MaxBackups
            $stamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
            $line = "$stamp | [$Level] $(Mask-TextSecrets $Message)"
            $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
            [System.IO.File]::AppendAllText($Paths.LogPath, $line + [Environment]::NewLine, $utf8NoBom)
        } | Out-Null
    } catch {}
}

function Write-AppEvent {
    param(
        [Parameter(Mandatory)]$Paths,
        [Parameter(Mandatory)][string]$Type,
        [string]$Kind = "",
        [int]$BatteryPct = -1,
        [bool]$Charging = $false,
        [string]$Detail = "",
        [string]$Level = "INFO"
    )
    try {
        Invoke-WithNamedLock -Name $script:LogMutexName -Action {
            $evt = [PSCustomObject]@{
                timestamp = (Get-Date).ToString("o")
                type      = $Type
                kind      = $Kind
                pct       = $BatteryPct
                charging  = $Charging
                level     = $Level
                detail    = (Mask-TextSecrets $Detail)
            }
            $json = $evt | ConvertTo-Json -Compress
            $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
            [System.IO.File]::AppendAllText($Paths.EventsPath, $json + [Environment]::NewLine, $utf8NoBom)
        } | Out-Null
    } catch {}
}

function Get-BatterySnapshot {
    Add-Type -AssemblyName System.Windows.Forms
    $ps = [System.Windows.Forms.SystemInformation]::PowerStatus
    $chargeStatus = $ps.BatteryChargeStatus.ToString()
    $hasBattery = ($ps.BatteryChargeStatus -band [System.Windows.Forms.BatteryChargeStatus]::NoSystemBattery) -eq 0
    $isUnknown = ($ps.BatteryChargeStatus -band [System.Windows.Forms.BatteryChargeStatus]::Unknown) -ne 0
    $pct = [int][math]::Round([double]$ps.BatteryLifePercent * 100.0)
    if ($pct -lt 0) { $pct = 0 }
    if ($pct -gt 100) { $pct = 100 }
    $charging = ($ps.PowerLineStatus -eq [System.Windows.Forms.PowerLineStatus]::Online)
    $lifeSec = [int]$ps.BatteryLifeRemaining
    $etaText = ""
    if ($lifeSec -gt 0 -and -not $charging) {
        $ts = [TimeSpan]::FromSeconds($lifeSec)
        $etaText = if ($ts.TotalHours -ge 1) {
            "$([int][math]::Floor($ts.TotalHours))h $($ts.Minutes)m left"
        } else {
            "$($ts.Minutes)m left"
        }
    } elseif ($charging -and $pct -ge 100) {
        $etaText = "Fully charged"
    } elseif ($charging) {
        $etaText = "Charging"
    } elseif (-not $hasBattery) {
        $etaText = "No battery detected"
    }

    return [PSCustomObject]@{
        HasBattery       = $hasBattery
        IsUnknown        = $isUnknown
        Percent          = $pct
        Charging         = $charging
        PowerLineStatus  = $ps.PowerLineStatus.ToString()
        ChargeStatus     = $chargeStatus
        LifeRemainingSec = $lifeSec
        EtaText          = $etaText
        CapturedAt       = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
    }
}

function Get-BatteryHealthReport {
    param([string]$TempDir = $env:TEMP)
    $xmlPath = Join-Path $TempDir ("battery_report_" + [guid]::NewGuid().ToString("N") + ".xml")
    try {
        $p = Start-Process -FilePath "powercfg.exe" -ArgumentList "/batteryreport", "/xml", "/output", "`"$xmlPath`"" -Wait -PassThru -WindowStyle Hidden -ErrorAction Stop
        if ($p.ExitCode -ne 0 -or -not (Test-Path $xmlPath)) {
            return [PSCustomObject]@{ Available = $false; Message = "Windows battery report unavailable (exit code $($p.ExitCode))." }
        }
        [xml]$doc = [System.IO.File]::ReadAllText($xmlPath, [System.Text.Encoding]::UTF8)
        $batteriesNode = $doc.BatteryReport.PSObject.Properties["Batteries"]
        if ($null -eq $batteriesNode -or $null -eq $batteriesNode.Value) {
            return [PSCustomObject]@{ Available = $false; Message = "No battery metadata section found in report." }
        }
        $bat = $batteriesNode.Value.Battery | Select-Object -First 1
        if ($null -eq $bat) {
            return [PSCustomObject]@{ Available = $false; Message = "No battery metadata found in report." }
        }
        [double]$design = 0
        [double]$full = 0
        $null = [double]::TryParse([string]$bat.DesignCapacity, [ref]$design)
        $null = [double]::TryParse([string]$bat.FullChargeCapacity, [ref]$full)
        $cycles = [string]$bat.CycleCount
        $healthPct = if ($design -gt 0 -and $full -gt 0) { [math]::Round(($full / $design) * 100.0, 1) } else { $null }
        $wearPct = if ($null -ne $healthPct) { [math]::Round([math]::Max(0.0, 100.0 - $healthPct), 1) } else { $null }
        return [PSCustomObject]@{
            Available          = $true
            Manufacturer       = [string]$bat.Manufacturer
            Chemistry          = [string]$bat.Chemistry
            DesignCapacityMWh  = [int]$design
            FullChargeCapMWh   = [int]$full
            CycleCount         = if ([string]::IsNullOrWhiteSpace($cycles) -or $cycles -eq "0") { "Not reported" } else { $cycles }
            HealthPercent      = $healthPct
            WearPercent        = $wearPct
            Message            = "Scanned successfully"
        }
    } catch {
        return [PSCustomObject]@{ Available = $false; Message = "Could not run powercfg battery report: $($_.Exception.Message)" }
    } finally {
        if (Test-Path $xmlPath) {
            Remove-Item -Path $xmlPath -Force -ErrorAction SilentlyContinue
        }
    }
}

function Get-UserActivityState {
    # QUNS: 1=NOT_PRESENT, 2=BUSY, 3=RUNNING_D3D_FULL_SCREEN, 4=PRESENTATION_MODE, 5=ACCEPTS_NOTIFICATIONS, 6=QUIET_TIME, 7=APP
    try {
        $state = 0
        $hr = [ShellStateNative]::SHQueryUserNotificationState([ref]$state)
        if ($hr -ne 0) {
            return [PSCustomObject]@{ State = 5; Name = "NORMAL"; IsFullScreenOrDnd = $false }
        }
        $name = switch ($state) {
            1 { "AWAY" }
            2 { "BUSY_FULLSCREEN" }
            3 { "GAME_FULLSCREEN" }
            4 { "PRESENTATION" }
            5 { "NORMAL" }
            6 { "QUIET_TIME" }
            7 { "STORE_APP" }
            default { "UNKNOWN" }
        }
        $isFs = ($state -in @(2, 3, 4))
        return [PSCustomObject]@{ State = $state; Name = $name; IsFullScreenOrDnd = $isFs }
    } catch {
        return [PSCustomObject]@{ State = 5; Name = "NORMAL"; IsFullScreenOrDnd = $false }
    }
}

function Get-EventHistory {
    param(
        [Parameter(Mandatory)]$Paths,
        [int]$MaxEntries = 250
    )
    $items = New-Object System.Collections.Generic.List[object]

    if (Test-Path $Paths.EventsPath) {
        try {
            $lines = [System.IO.File]::ReadAllLines($Paths.EventsPath, [System.Text.Encoding]::UTF8)
            foreach ($line in $lines) {
                if ([string]::IsNullOrWhiteSpace($line)) { continue }
                try {
                    $obj = $line | ConvertFrom-Json
                    $ts = $null
                    try { $ts = [datetime]::Parse($obj.timestamp).ToLocalTime() } catch { $ts = Get-Date }
                    $rawDetail = [string]$obj.detail
                    $items.Add([PSCustomObject]@{
                        TimeText      = $ts.ToString("yyyy-MM-dd HH:mm:ss")
                        Time          = $ts
                        Type          = [string]$obj.type
                        Kind          = [string]$obj.kind
                        Pct           = if ($obj.pct -ge 0) { "$($obj.pct)%" } else { "—" }
                        PctNum        = [int]$obj.pct
                        Level         = if ($obj.level) { [string]$obj.level } else { "INFO" }
                        Detail        = $rawDetail
                        DisplayDetail = Mask-TextSecrets $rawDetail
                        Source        = "events"
                    })
                } catch {}
            }
        } catch {}
    }

    if (Test-Path $Paths.LogPath) {
        try {
            $logLines = [System.IO.File]::ReadAllLines($Paths.LogPath, [System.Text.Encoding]::UTF8)
            $existingStamps = New-Object 'System.Collections.Generic.HashSet[string]'
            foreach ($e in $items) { [void]$existingStamps.Add($e.TimeText + "|" + $e.Detail) }

            foreach ($line in $logLines) {
                if ($line -notmatch "^(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2})\s*\|\s*(?:\[(INFO|WARN|ERROR|DEBUG)\]\s*)?(.*)$") { continue }
                $stamp = $Matches[1]
                $lvl = if ($Matches[2]) { $Matches[2] } else { "INFO" }
                $msg = $Matches[3].Trim()
                $key = "$stamp|$msg"
                if ($existingStamps.Contains($key)) { continue }

                $type = "LOG"
                $kind = ""
                $pctNum = -1
                if ($msg -match "Triggering (LOW|HIGH|CRITICAL) alert at (\d+)%") {
                    $type = "ALERT_TRIGGERED"; $kind = $Matches[1]; $pctNum = [int]$Matches[2]
                } elseif ($msg -match "(LOW|HIGH|CRITICAL) alert sent") {
                    $type = "ALERT_SENT"; $kind = $Matches[1]
                } elseif ($msg -match "Valid ACK received") {
                    $type = "ACK_RECEIVED"
                } elseif ($msg -match "WhatsApp Voice Call started") {
                    $type = "CALL_PLACED"
                } elseif ($msg -match "WhatsApp Voice Call ended") {
                    $type = "CALL_ENDED"
                } elseif ($msg -match "microphone muted") {
                    $type = "MIC_MUTED"
                } elseif ($msg -match "microphone restored") {
                    $type = "MIC_RESTORED"
                } elseif ($msg -match "Recovered microphone") {
                    $type = "MIC_RECOVERED"
                } elseif ($msg -match "Safety hold:") {
                    $type = "MIC_SAFETY_HOLD"
                } elseif ($msg -match "Monitor .*started") {
                    $type = "MONITOR_STARTED"
                } elseif ($msg -match "stopped gracefully|Graceful stop") {
                    $type = "MONITOR_STOPPED"
                } elseif ($msg -match "ERROR:|Failed to send") {
                    $type = "ERROR"; $lvl = "ERROR"
                } elseif ($msg -match "WARN:") {
                    $lvl = "WARN"
                }

                $dt = [datetime]::ParseExact($stamp, "yyyy-MM-dd HH:mm:ss", $null)
                $items.Add([PSCustomObject]@{
                    TimeText      = $stamp
                    Time          = $dt
                    Type          = $type
                    Kind          = $kind
                    Pct           = if ($pctNum -ge 0) { "$pctNum%" } else { "—" }
                    PctNum        = $pctNum
                    Level         = $lvl
                    Detail        = $msg
                    DisplayDetail = Mask-TextSecrets $msg
                    Source        = "log"
                })
            }
        } catch {}
    }

    return @($items | Sort-Object Time -Descending | Select-Object -First $MaxEntries)
}

function Export-EventHistoryCsv {
    param(
        [Parameter(Mandatory)]$Paths,
        [string]$OutputPath = ""
    )
    if ([string]::IsNullOrWhiteSpace($OutputPath)) {
        $OutputPath = Join-Path $Paths.BaseDir ("battery_history_" + (Get-Date -Format "yyyyMMdd_HHmmss") + ".csv")
    }
    $rows = @(Get-EventHistory -Paths $Paths -MaxEntries 5000 | ForEach-Object {
        [PSCustomObject]@{
            Timestamp = $_.TimeText
            Event     = $_.Type
            Kind      = $_.Kind
            Charge    = $_.Pct
            Level     = $_.Level
            Detail    = $_.DisplayDetail
        }
    })
    $csv = ($rows | ConvertTo-Csv -NoTypeInformation) -join [Environment]::NewLine
    Write-Utf8FileAtomic -Path $OutputPath -Content $csv
    return $OutputPath
}

function Get-BatteryThresholdPresets {
    return @(
        [PSCustomObject]@{ Name = "Longevity"; Low = 25; High = 80; Critical = 15; Description = "Best for long-term battery health (25%–80%)" }
        [PSCustomObject]@{ Name = "Balanced";  Low = 25; High = 78; Critical = 12; Description = "Balanced daily window (25%–78%)" }
        [PSCustomObject]@{ Name = "Travel";    Low = 20; High = 95; Critical = 10; Description = "Maximum runtime away from desk (20%–95%)" }
    )
}

function Get-MonitorProcessInfo {
    param([int]$ExcludePid = $PID)
    try {
        $procs = Get-CimInstance Win32_Process -Filter "Name='powershell.exe' OR Name='pwsh.exe'" -ErrorAction SilentlyContinue |
            Where-Object {
                $_.ProcessId -ne $ExcludePid -and
                $_.CommandLine -like "*battery_alert.ps1*" -and
                $_.CommandLine -notlike "*-Gui*" -and
                $_.CommandLine -notlike "*-Status*" -and
                $_.CommandLine -notlike "*-Doctor*" -and
                $_.CommandLine -notlike "*-Health*" -and
                $_.CommandLine -notlike "*-ExportCsv*"
            }
        return @($procs | Select-Object ProcessId, CreationDate, CommandLine)
    } catch {
        return @()
    }
}

function Send-MonitorSignal {
    param([ValidateSet("Stop", "Reload")][string]$Signal)
    $name = if ($Signal -eq "Stop") { $script:StopEventName } else { $script:ReloadEventName }
    try {
        $handle = [System.Threading.EventWaitHandle]::OpenExisting($name)
        try {
            $handle.Set() | Out-Null
            return $true
        } finally {
            $handle.Dispose()
        }
    } catch {
        return $false
    }
}

function Test-AutostartTaskExists {
    try {
        $null = schtasks /query /tn $script:TaskName 2>$null
        return ($LASTEXITCODE -eq 0)
    } catch {
        return $false
    }
}

function Get-SystemDarkModePreference {
    try {
        $val = Get-ItemPropertyValue -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize" -Name "AppsUseLightTheme" -ErrorAction Stop
        return ($val -eq 0)
    } catch {
        return $false
    }
}

function Get-ReducedMotionPreference {
    try {
        Add-Type -AssemblyName PresentationFramework
        return (-not [System.Windows.SystemParameters]::ClientAreaAnimation)
    } catch {
        return $false
    }
}

function Export-SanitizedDiagnostics {
    param(
        [Parameter(Mandatory)]$Paths,
        [Parameter(Mandatory)]$Config,
        [string]$OutputPath = ""
    )
    if ([string]::IsNullOrWhiteSpace($OutputPath)) {
        $OutputPath = Join-Path $Paths.BaseDir ("diagnostics_" + (Get-Date -Format "yyyyMMdd_HHmmss") + ".txt")
    }
    $bat = Get-BatterySnapshot
    $state = Get-AppState -Paths $Paths
    $procs = @(Get-MonitorProcessInfo)
    $activity = Get-UserActivityState
    $maskedPhones = @($Config.alert_phones | ForEach-Object { Mask-PhoneNumber $_ })
    $maskedCall = Mask-PhoneNumber $Config.call_phone
    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add("BatteryPulse v$($script:AppVersion) — Sanitized Diagnostics")
    $lines.Add("Generated: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')")
    $lines.Add("PS Version: $($PSVersionTable.PSVersion)")
    $lines.Add("OS: $([System.Environment]::OSVersion.VersionString)")
    $lines.Add("Battery: $($bat.Percent)% | $($bat.PowerLineStatus) | $($bat.ChargeStatus) | HasBattery=$($bat.HasBattery)")
    $lines.Add("User Activity State: $($activity.Name) (FullScreenOrDnd=$($activity.IsFullScreenOrDnd))")
    $lines.Add("Monitor Running: $($procs.Count -gt 0) (PIDs: $(($procs | ForEach-Object { $_.ProcessId }) -join ', '))")
    $lines.Add("Autostart Task: $(Test-AutostartTaskExists)")
    $lines.Add("Config Alert Phones (masked): $($maskedPhones -join ', ')")
    $lines.Add("Config Call Phone (masked): $maskedCall")
    $lines.Add("Channels: WhatsApp=$($Config.channels.whatsapp_enabled), Discord=$(-not [string]::IsNullOrWhiteSpace($Config.channels.discord_webhook_url)), Telegram=$(-not [string]::IsNullOrWhiteSpace($Config.channels.telegram_bot_token)), Webhook=$(-not [string]::IsNullOrWhiteSpace($Config.channels.custom_webhook_url))")
    $lines.Add("Thresholds: Low=$($Config.thresholds.low)%, High=$($Config.thresholds.high)%, Critical=$($Config.thresholds.critical)%, Hyst=$($Config.thresholds.hysteresis)%")
    $lines.Add("Quiet Hours: Enabled=$($Config.quiet_hours.enabled), $($Config.quiet_hours.start)-$($Config.quiet_hours.end)")
    $lines.Add("State: low_alerted=$($state.low_alerted), high_alerted=$($state.high_alerted), mic_restore_pending=$($state.mic_restore_pending), mic_safety_hold=$($state.mic_safety_hold), paused=$($state.paused)")
    $lines.Add("")
    $lines.Add("--- Last 40 Log Lines (secrets & phone numbers masked) ---")
    if (Test-Path $Paths.LogPath) {
        $tail = Get-Content -Path $Paths.LogPath -Tail 40 -Encoding UTF8
        foreach ($t in $tail) {
            $lines.Add((Mask-TextSecrets $t))
        }
    } else {
        $lines.Add("(No log file found)")
    }
    Write-Utf8FileAtomic -Path $OutputPath -Content ($lines -join [Environment]::NewLine)
    return $OutputPath
}

function Show-DesktopNotification {
    param(
        [Parameter(Mandatory)][string]$Title,
        [Parameter(Mandatory)][string]$Message,
        [ValidateSet("Info", "Warning", "Error")][string]$Icon = "Info",
        [bool]$PlaySound = $false
    )
    try {
        Add-Type -AssemblyName System.Windows.Forms, System.Drawing
        if ($PlaySound) {
            switch ($Icon) {
                "Error"   { [System.Media.SystemSounds]::Hand.Play() }
                "Warning" { [System.Media.SystemSounds]::Exclamation.Play() }
                default   { [System.Media.SystemSounds]::Asterisk.Play() }
            }
        }
        $ni = New-Object System.Windows.Forms.NotifyIcon
        $ni.Icon = switch ($Icon) {
            "Error"   { [System.Drawing.SystemIcons]::Error }
            "Warning" { [System.Drawing.SystemIcons]::Warning }
            default   { [System.Drawing.SystemIcons]::Information }
        }
        $ni.Visible = $true
        $tipIcon = [System.Windows.Forms.ToolTipIcon]::$Icon
        $ni.ShowBalloonTip(6000, $Title, $Message, $tipIcon)
        Start-Sleep -Milliseconds 1200
        $ni.Visible = $false
        $ni.Dispose()
        return $true
    } catch {
        return $false
    }
}
