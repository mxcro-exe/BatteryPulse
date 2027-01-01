# tests/run_tests.ps1 — Comprehensive zero-dependency verification suite for BatteryPulse v3.0
# Safe: Uses isolated temp directories; NEVER sends real WhatsApp messages, webhooks, calls, or mutates real state/mic.

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$Root = Split-Path -Parent $PSScriptRoot
$script:Passed = 0
$script:Failed = 0
$script:Failures = New-Object System.Collections.Generic.List[string]

function Assert-True {
    param([string]$Name, [bool]$Condition, [string]$Detail = "")
    if ($Condition) {
        $script:Passed++
        Write-Host "  [PASS] $Name" -ForegroundColor Green
    } else {
        $script:Failed++
        $msg = "$Name" + $(if ($Detail) { " — $Detail" } else { "" })
        $script:Failures.Add($msg)
        Write-Host "  [FAIL] $msg" -ForegroundColor Red
    }
}

function Assert-Equal {
    param([string]$Name, $Expected, $Actual)
    Assert-True -Name $Name -Condition ($Expected -eq $Actual) -Detail "Expected '$Expected', got '$Actual'"
}

Write-Host "`n=== BatteryPulse v3.0 Automated Test Suite ===" -ForegroundColor Cyan

# 1. PowerShell 5.1 AST Syntax Validation across every script
Write-Host "`n[1] Syntax Parse Checks" -ForegroundColor Yellow
$psFiles = @(
    "battery_alert.ps1",
    "src\Core.ps1",
    "src\AudioControl.ps1",
    "src\WhatsApp.ps1",
    "src\Notifiers.ps1",
    "src\BatteryIntel.ps1",
    "src\MonitorEngine.ps1",
    "src\Dashboard.ps1",
    "tests\run_tests.ps1"
)
foreach ($rel in $psFiles) {
    $full = Join-Path $Root $rel
    $tokens = $null; $errs = $null
    $null = [System.Management.Automation.Language.Parser]::ParseFile($full, [ref]$tokens, [ref]$errs)
    Assert-True -Name "Syntax valid: $rel" -Condition ($errs.Count -eq 0) -Detail (($errs | ForEach-Object { $_.Message }) -join "; ")
}

# Load all modules under StrictMode
. (Join-Path $Root "src\Core.ps1")
. (Join-Path $Root "src\AudioControl.ps1")
. (Join-Path $Root "src\WhatsApp.ps1")
. (Join-Path $Root "src\Notifiers.ps1")
. (Join-Path $Root "src\BatteryIntel.ps1")
. (Join-Path $Root "src\MonitorEngine.ps1")
. (Join-Path $Root "src\Dashboard.ps1")

$tmpRoot = Join-Path $env:TEMP ("batterypulse_test_" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path (Join-Path $tmpRoot "config") -Force | Out-Null

try {
    $tp = Get-AppPaths -BaseDir $tmpRoot
    Copy-Item (Join-Path $Root "config\config.example.json") $tp.ExampleConfigPath -Force

    # 2. Config Loader, Validator & Secret Masking
    Write-Host "`n[2] Config Validation & Secret Masking" -ForegroundColor Yellow
    $cfg = Get-AppConfig -Paths $tp -ExplicitPath $tp.ExampleConfigPath
    $val = Test-AppConfig -Config $cfg
    Assert-True -Name "config.example.json is structurally valid" -Condition $val.IsValid -Detail ($val.Errors -join "; ")
    Assert-True -Name "config.example.json triggers placeholder detection" -Condition $val.HasPlaceholders
    Assert-True -Name "Test-HasPlaceholderPhones returns true on example" -Condition (Test-HasPlaceholderPhones -Config $cfg)

    $badCfg = $cfg | ConvertTo-Json -Depth 12 | ConvertFrom-Json
    $badCfg.thresholds.low = 85
    $badCfg.thresholds.high = 75
    $badCfg.alert_phones = @("abc", "abc")
    $badCfg.quiet_hours.start = "99:99"
    $badCfg.channels.discord_webhook_url = "ftp://invalid.example/hook"
    $badCfg.channels.telegram_bot_token = "12345:tokenonly"
    $badCfg.timing.cooldown_minutes = 500
    $badVal = Test-AppConfig -Config $badCfg
    Assert-True -Name "Invalid config rejected cleanly" -Condition (-not $badVal.IsValid)
    Assert-True -Name "Reports >= 6 validation errors" -Condition ($badVal.Errors.Count -ge 6) -Detail "Got $($badVal.Errors.Count)"

    Assert-Equal -Name "Mask-PhoneNumber masks middle digits" -Expected "91******3210" -Actual (Mask-PhoneNumber "919876543210")
    Assert-Equal -Name "Mask-PhoneNumber handles short input" -Expected "****" -Actual (Mask-PhoneNumber "1234")
    $fakeDiscord = "https://discord" + ".com/api/webhooks/" + "123456/abcdef"
    $fakeBotTok  = "bot" + "123456789:" + ("A" * 31)
    $maskedHook  = Mask-TextSecrets "POST $fakeDiscord token=$fakeBotTok"
    Assert-True -Name "Mask-TextSecrets redacts Discord webhooks" -Condition ($maskedHook -notmatch "abcdef")
    Assert-True -Name "Mask-TextSecrets redacts Telegram tokens" -Condition ($maskedHook -notmatch "AAAAAAAA")

    # 3. Atomic State & Legacy Migration
    Write-Host "`n[3] Atomic State Persistence & Migration" -ForegroundColor Yellow
    '{"low_alerted": false, "high_alerted": false, "last_alert": "2026-12-16 14:02:55 LOW 25%"}' | Set-Content -Path $tp.StatePath -Encoding UTF8
    $st = Get-AppState -Paths $tp
    Assert-Equal -Name "Legacy last_alert preserved" -Expected "2026-12-16 14:02:55 LOW 25%" -Actual $st.last_alert
    Assert-Equal -Name "mic_safety_hold defaults false" -Expected $false -Actual $st.mic_safety_hold
    $st.low_alerted = $true
    $st.total_alerts_sent = 4
    $st.mic_safety_hold = $true
    Save-AppState -Paths $tp -State $st
    $st2 = Get-AppState -Paths $tp
    Assert-Equal -Name "Atomic save persisted low_alerted" -Expected $true -Actual $st2.low_alerted
    Assert-Equal -Name "Atomic save persisted mic_safety_hold" -Expected $true -Actual $st2.mic_safety_hold

    # 4. Locked Log Rotation, History Merging & CSV Export
    Write-Host "`n[4] Log Rotation, History & CSV Export" -ForegroundColor Yellow
    ("A" * 600) | Set-Content -Path $tp.LogPath -Encoding UTF8
    Invoke-LogRotation -LogPath $tp.LogPath -MaxBytes 200 -MaxBackups 2
    Assert-True -Name "Log rotated to .1 backup" -Condition (Test-Path "$($tp.LogPath).1")
    $sampleLog = @(
        "2027-01-01 08:10:00 | Triggering HIGH alert at 79% to 919876543210...",
        "2027-01-01 08:10:02 | HIGH alert sent to 919876543210",
        "2027-01-01 08:15:05 | WhatsApp Voice Call started to 919876543210",
        "2027-01-01 08:15:40 | WhatsApp Voice Call ended automatically ('End call')."
    ) -join [Environment]::NewLine
    [System.IO.File]::WriteAllText($tp.LogPath, $sampleLog, [System.Text.UTF8Encoding]::new($false))
    Write-AppEvent -Paths $tp -Type "ACK_RECEIVED" -Kind "LOW" -BatteryPct 24 -Charging $false -Detail "Contact -> 'ok'"
    $hist = @(Get-EventHistory -Paths $tp -MaxEntries 50)
    Assert-True -Name "History merges legacy log + JSONL" -Condition ($hist.Count -eq 5) -Detail "Got $($hist.Count)"
    Assert-True -Name "DisplayDetail masks phone numbers" -Condition (($hist | Where-Object { $_.Type -eq "ALERT_SENT" }).DisplayDetail -notmatch "919876543210")
    Assert-True -Name "CALL_ENDED parsed cleanly" -Condition (@($hist | Where-Object { $_.Type -eq "CALL_ENDED" }).Count -eq 1)

    $csvFile = Export-EventHistoryCsv -Paths $tp -OutputPath (Join-Path $tmpRoot "history.csv")
    $csvText = [System.IO.File]::ReadAllText($csvFile, [System.Text.UTF8Encoding]::new($false))
    Assert-True -Name "CSV export created and masks phone numbers" -Condition ((Test-Path $csvFile) -and $csvText -notmatch "919876543210")

    # 5. Template Formatting & Smart Reply Parser
    Write-Host "`n[5] Message Templates & Smart Reply Parser" -ForegroundColor Yellow
    $msgLow = Format-AlertMessage -Kind "LOW" -BatteryPct 23 -Config $cfg -DeviceName "TEST-PC" -EtaText "~45m to 25%" -RateText "-12%/hr"
    $msgCrit = Format-AlertMessage -Kind "CRITICAL" -BatteryPct 10 -Config $cfg -DeviceName "TEST-PC"
    Assert-True -Name "LOW template replaces {pct} and {eta}" -Condition ($msgLow -match "23%" -and $msgLow -match "~45m to 25%")
    Assert-True -Name "CRITICAL template replaces {device}" -Condition ($msgCrit -match "TEST-PC")

    $ex1 = Extract-ReplyMessage -Preview "Primary Contact 9:15 pm Read ok" -Name "Primary Contact"
    $ex2 = Extract-ReplyMessage -Preview "Primary Contact 21:30 Delivered Unread 1 seri da" -Name "Primary Contact"
    $ex3 = Extract-ReplyMessage -Preview "You (You) You: mm Yesterday" -Name "You (You)"
    $ex4 = Extract-ReplyMessage -Preview "Primary Contact 10:02 pm Pinned chat okkk" -Name "Primary Contact"
    $ex5 = Extract-ReplyMessage -Preview "Primary Contact Muted 08:40 Voice message ok" -Name "Primary Contact"

    Assert-True -Name "Valid ACK: extracted 'ok'" -Condition (Test-ValidAckReply -ReplyText $ex1 -Keywords $cfg.reply_keywords) -Detail "Got '$ex1'"
    Assert-True -Name "Valid ACK: Tanglish 'seri da'" -Condition (Test-ValidAckReply -ReplyText $ex2 -Keywords $cfg.reply_keywords) -Detail "Got '$ex2'"
    Assert-True -Name "Valid ACK: self-chat 'mm'" -Condition (Test-ValidAckReply -ReplyText $ex3 -Keywords $cfg.reply_keywords) -Detail "Got '$ex3'"
    Assert-True -Name "Valid ACK: elongated 'okkk'" -Condition (Test-ValidAckReply -ReplyText $ex4 -Keywords $cfg.reply_keywords) -Detail "Got '$ex4'"
    Assert-True -Name "Valid ACK: strips media metadata" -Condition (Test-ValidAckReply -ReplyText $ex5 -Keywords $cfg.reply_keywords) -Detail "Got '$ex5'"
    Assert-True -Name "Valid ACK: emoji suffix 'done'" -Condition (Test-ValidAckReply -ReplyText ("done " + [char]::ConvertFromUtf32(0x1F44D)) -Keywords $cfg.reply_keywords)
    Assert-True -Name "Rejects bot echo BatteryPulse text" -Condition (-not (Test-ValidAckReply -ReplyText "BATTERY LOW Charge 25% BatteryPulse ON" -Keywords $cfg.reply_keywords))
    Assert-True -Name "Rejects unrelated chat sentence" -Condition (-not (Test-ValidAckReply -ReplyText "where are you coming tonight" -Keywords $cfg.reply_keywords))

    # 6. Multi-Channel Notifiers (Dry-Run Payload Verification)
    Write-Host "`n[6] Multi-Channel Alert Notifiers (Dry-Run)" -ForegroundColor Yellow
    $dRes = Send-DiscordWebhook -WebhookUrl "https://discord.example/hook" -Kind "HIGH" -BatteryPct 82 -MessageText "Unplug now" -DryRun
    $tRes = Send-TelegramAlert -BotToken "123:abc" -ChatId "999" -MessageText "Low battery" -DryRun
    $wRes = Send-CustomWebhookAlert -WebhookUrl "https://ntfy.example/topic" -Kind "CRITICAL" -BatteryPct 9 -Charging $false -MessageText "Plug in!" -DryRun
    Assert-True -Name "Discord dry-run embed JSON valid" -Condition ($dRes.Success -and ($dRes.Payload | ConvertFrom-Json).embeds.Count -eq 1)
    Assert-True -Name "Telegram dry-run payload valid" -Condition ($tRes.Success -and ($tRes.Payload | ConvertFrom-Json).chat_id -eq "999")
    Assert-True -Name "Custom webhook dry-run payload valid" -Condition ($wRes.Success -and ($wRes.Payload | ConvertFrom-Json).percent -eq 9)

    # 7. Battery Intelligence & Predictive ETA
    Write-Host "`n[7] Battery Intelligence & Predictive ETA" -ForegroundColor Yellow
    $nowT = Get-Date
    $samples = @(
        [PSCustomObject]@{ Time = $nowT.AddMinutes(-30); TimeUtc = $nowT.AddMinutes(-30).ToUniversalTime(); Percent = 50; Charging = $true }
        [PSCustomObject]@{ Time = $nowT.AddMinutes(-15); TimeUtc = $nowT.AddMinutes(-15).ToUniversalTime(); Percent = 60; Charging = $true }
        [PSCustomObject]@{ Time = $nowT;                 TimeUtc = $nowT.ToUniversalTime();                 Percent = 70; Charging = $true }
    )
    $ins = Get-BatteryInsights -Snapshot ([PSCustomObject]@{ HasBattery = $true; Percent = 70; Charging = $true; LifeRemainingSec = -1; EtaText = "Charging" }) -Config $cfg -Samples $samples
    Assert-True -Name "Computes positive charge rate (+40%/hr)" -Condition ($null -ne $ins.RatePerHour -and $ins.RatePerHour -gt 35 -and $ins.RatePerHour -lt 45) -Detail "Got $($ins.RateText)"
    Assert-True -Name "Predicts ETA to 78% threshold" -Condition ($ins.TargetEtaText -match "to 78%") -Detail "Got '$($ins.TargetEtaText)'"
    Assert-True -Name "Longevity score stays within 0-100" -Condition ($ins.LongevityScore -ge 0 -and $ins.LongevityScore -le 100)

    # 8. Decision Engine, Hysteresis, Quiet Hours & Anti-Flap Cooldown
    Write-Host "`n[8] Decision Engine, Cooldown & Quiet Hours" -ForegroundColor Yellow
    $qhNight = [PSCustomObject]@{ enabled = $true; start = "23:30"; end = "06:30"; suppress_voice_call = $true; suppress_non_critical_alerts = $false }
    Assert-True -Name "Overnight Quiet Hours active at 01:15" -Condition (Test-InQuietHours -QuietHours $qhNight -Now ([datetime]"2027-01-01 01:15:00"))
    Assert-True -Name "Overnight Quiet Hours active at 23:45" -Condition (Test-InQuietHours -QuietHours $qhNight -Now ([datetime]"2027-01-01 23:45:00"))
    Assert-True -Name "Overnight Quiet Hours inactive at 14:00" -Condition (-not (Test-InQuietHours -QuietHours $qhNight -Now ([datetime]"2027-01-01 14:00:00")))

    $dCfg = $cfg | ConvertTo-Json -Depth 12 | ConvertFrom-Json
    $dCfg.quiet_hours = $qhNight
    $cleanState = New-DefaultState

    $decLow = Resolve-BatteryDecision -Snapshot ([PSCustomObject]@{ HasBattery = $true; Percent = 24; Charging = $false }) -Config $dCfg -State $cleanState -Now ([datetime]"2027-01-01 01:15:00")
    Assert-Equal -Name "LOW triggers during quiet hours (call suppressed)" -Expected "LOW" -Actual $decLow.Action
    Assert-Equal -Name "Voice call suppressed for LOW during quiet hours" -Expected $false -Actual $decLow.AllowVoiceCall

    $decCrit = Resolve-BatteryDecision -Snapshot ([PSCustomObject]@{ HasBattery = $true; Percent = 10; Charging = $false }) -Config $dCfg -State $cleanState -Now ([datetime]"2027-01-01 01:15:00")
    Assert-Equal -Name "CRITICAL overrides quiet hours" -Expected "CRITICAL" -Actual $decCrit.Action
    Assert-Equal -Name "CRITICAL allows voice call even in quiet hours" -Expected $true -Actual $decCrit.AllowVoiceCall

    $coolState = New-DefaultState; $coolState.last_low_sent_utc = (Get-Date).AddMinutes(-3).ToUniversalTime().ToString("o")
    $decCool = Resolve-BatteryDecision -Snapshot ([PSCustomObject]@{ HasBattery = $true; Percent = 22; Charging = $false }) -Config $dCfg -State $coolState
    Assert-Equal -Name "Anti-flap cooldown blocks rapid repeat LOW alert" -Expected "NONE" -Actual $decCool.Action

    $lowAlertedState = New-DefaultState; $lowAlertedState.low_alerted = $true
    $decHystHold = Resolve-BatteryDecision -Snapshot ([PSCustomObject]@{ HasBattery = $true; Percent = 26; Charging = $false }) -Config $dCfg -State $lowAlertedState
    Assert-Equal -Name "Hysteresis holds reset at 26% (< 25+3)" -Expected $false -Actual $decHystHold.ResetLow
    $decHystReset = Resolve-BatteryDecision -Snapshot ([PSCustomObject]@{ HasBattery = $true; Percent = 28; Charging = $false }) -Config $dCfg -State $lowAlertedState
    Assert-Equal -Name "Hysteresis resets low_alerted at 28% (>= 25+3)" -Expected $true -Actual $decHystReset.ResetLow

    $snoozedState = New-DefaultState; $snoozedState.snooze_until = (Get-Date).AddMinutes(30).ToUniversalTime().ToString("o")
    $decSnooze = Resolve-BatteryDecision -Snapshot ([PSCustomObject]@{ HasBattery = $true; Percent = 20; Charging = $false }) -Config $dCfg -State $snoozedState
    Assert-Equal -Name "Snoozed state suppresses alert" -Expected "NONE" -Actual $decSnooze.Action

    $decNoBat = Resolve-BatteryDecision -Snapshot ([PSCustomObject]@{ HasBattery = $false; Percent = 0; Charging = $true }) -Config $dCfg -State $cleanState
    Assert-Equal -Name "Desktop without battery returns NONE" -Expected "NONE" -Actual $decNoBat.Action

    # 9. Placeholder Safety Guard, Diagnostics & Win32 User State
    Write-Host "`n[9] Safety Guard, Diagnostics & Win32" -ForegroundColor Yellow
    $wfPlaceholder = Invoke-AlertWorkflow -Kind "LOW" -BatteryPct 20 -Charging $false -AllowVoiceCall $true -Config $cfg -Paths $tp -State (New-DefaultState)
    Assert-True -Name "Placeholder phones force safe DryRun mode" -Condition ($wfPlaceholder.DryRun -and $wfPlaceholder.Sent)

    $diagFile = Export-SanitizedDiagnostics -Paths $tp -Config $cfg -OutputPath (Join-Path $tmpRoot "diag.txt")
    $diagText = [System.IO.File]::ReadAllText($diagFile, [System.Text.Encoding]::UTF8)
    Assert-True -Name "Diagnostics masks phone numbers" -Condition ($diagText -notmatch "910000000001" -and $diagText -match "91\*\*\*\*\*\*0001")

    $ua = Get-UserActivityState
    Assert-True -Name "SHQueryUserNotificationState returns structured state" -Condition (-not [string]::IsNullOrWhiteSpace($ua.Name))

    # 10. Dual-Role CoreAudio & WPF Dashboard Integrity
    Write-Host "`n[10] Dual-Role CoreAudio & WPF Dashboard" -ForegroundColor Yellow
    Assert-True -Name "MicControlV3 C# COM class compiled" -Condition ($null -ne ("MicControlV3" -as [type]))
    $micCheck = Get-MicMuteState -Role 0
    Assert-True -Name "Get-MicMuteState returns structured object" -Condition ($null -ne $micCheck.PSObject.Properties["Available"])
    $holdSt = New-DefaultState; $holdSt.mic_safety_hold = $true; $holdSt.mic_restore_pending = $true
    Assert-Equal -Name "Invoke-MicGuardRecover respects mic_safety_hold" -Expected $false -Actual (Invoke-MicGuardRecover -Paths $tp -State $holdSt)

    $arc0 = Build-ArcGeometry -Percent 0
    $arc50 = Build-ArcGeometry -Percent 50
    $arc100 = Build-ArcGeometry -Percent 100
    Assert-True -Name "Arc geometry handles 0%, 50%, 100%" -Condition ($arc0.IsEmpty() -and -not $arc50.IsEmpty() -and -not $arc100.IsEmpty())

    $xamlStr = Get-DashboardXaml
    $reader = New-Object System.Xml.XmlNodeReader ([xml]$xamlStr)
    $win = [System.Windows.Markup.XamlReader]::Load($reader)
    Assert-True -Name "WPF Dashboard v3.0 XAML loads cleanly" -Condition ($null -ne $win)
    Apply-ThemePalette -Window $win -Mode "Light"
    Apply-ThemePalette -Window $win -Mode "Dark"
    Assert-True -Name "Light & Dark dynamic palettes apply cleanly" -Condition ($null -ne $win.Resources["BgCanvas"])
    $win.Close()

    # 11. End-to-End Dry-Run Cycle & Telemetry Recording
    Write-Host "`n[11] End-to-End Dry-Run Cycle & Telemetry" -ForegroundColor Yellow
    $cyc = Invoke-MonitorCycle -Paths $tp -Config $cfg -DryRun
    Assert-True -Name "Invoke-MonitorCycle returns Snapshot + Decision + Insights" -Condition ($null -ne $cyc.Snapshot -and $null -ne $cyc.Decision -and $null -ne $cyc.Insights)
    # Cloud CI runners have no battery, so test Record-BatterySample directly with a synthetic snapshot
    $recOk = Record-BatterySample -Paths $tp -Snapshot ([PSCustomObject]@{ HasBattery = $true; Percent = 62; Charging = $true }) -MinIntervalSeconds 0
    Assert-True -Name "Record-BatterySample writes telemetry for battery snapshot" -Condition ($recOk -and (Test-Path $tp.TelemetryPath))
    $tNow = Get-Date
    @(
        ([PSCustomObject]@{ ts = $tNow.AddMinutes(-20).ToUniversalTime().ToString("o"); pct = 40; chg = $true } | ConvertTo-Json -Compress),
        ([PSCustomObject]@{ ts = $tNow.AddMinutes(-10).ToUniversalTime().ToString("o"); pct = 50; chg = $true } | ConvertTo-Json -Compress),
        ([PSCustomObject]@{ ts = $tNow.ToUniversalTime().ToString("o");                 pct = 60; chg = $true } | ConvertTo-Json -Compress)
    ) | Set-Content -Path $tp.TelemetryPath -Encoding UTF8
    $loadedSamples = @(Get-BatteryTelemetrySamples -Paths $tp -MaxSamples 50)
    Assert-Equal -Name "Get-BatteryTelemetrySamples returns flat array of 3" -Expected 3 -Actual $loadedSamples.Count

} finally {
    if (Test-Path $tmpRoot) {
        Remove-Item -Path $tmpRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}

Write-Host "`n=== Test Summary: $script:Passed Passed, $script:Failed Failed ===" -ForegroundColor $(if ($script:Failed -eq 0) { "Green" } else { "Red" })
if ($script:Failed -gt 0) {
    foreach ($f in $script:Failures) {
        Write-Host "  - $f" -ForegroundColor Red
    }
    exit 1
}
exit 0
