param(
    [string[]]$AlertPhones,
    [string]$CallPhone,
    [string[]]$ReplyContactNames,
    [string]$CallContactName,
    [Nullable[int]]$LowThreshold,
    [Nullable[int]]$HighThreshold,
    [Nullable[int]]$CriticalThreshold,
    [Nullable[int]]$PollSeconds,
    [Nullable[int]]$ReplyTimeoutSeconds,
    [Nullable[int]]$CallHoldSeconds,
    [string]$ConfigPath = "",
    [switch]$Gui,
    [switch]$DryRun,
    [switch]$Once,
    [switch]$TestAlert,
    [ValidateSet("LOW", "HIGH", "CRITICAL")][string]$TestKind = "HIGH",
    [switch]$Status,
    [switch]$Doctor,
    [switch]$Health,
    [switch]$ExportCsv,
    [switch]$TestWebhook
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$BaseDir = Split-Path -Parent $MyInvocation.MyCommand.Path
. (Join-Path $BaseDir "src\Core.ps1")
. (Join-Path $BaseDir "src\AudioControl.ps1")
. (Join-Path $BaseDir "src\WhatsApp.ps1")
. (Join-Path $BaseDir "src\Notifiers.ps1")
. (Join-Path $BaseDir "src\BatteryIntel.ps1")
. (Join-Path $BaseDir "src\MonitorEngine.ps1")

$Paths = Get-AppPaths -BaseDir $BaseDir

if ($Status) {
    $cfg = Get-AppConfig -Paths $Paths -ExplicitPath $ConfigPath
    $st  = Get-AppState -Paths $Paths
    $snap = Get-BatterySnapshot
    $samples = @(Get-BatteryTelemetrySamples -Paths $Paths -MaxSamples ([int]$cfg.telemetry.max_samples))
    $ins = Get-BatteryInsights -Snapshot $snap -Config $cfg -Samples $samples
    $procs = @(Get-MonitorProcessInfo)
    $mic = Get-MicMuteState
    $wa = Test-WhatsAppDesktopRunning
    $act = Get-UserActivityState
    Write-Host "`n  BatteryPulse v$($script:AppVersion) — Live Status" -ForegroundColor Cyan
    Write-Host "  ----------------------------------------"
    Write-Host ("  Battery   : {0}% ({1}, {2})" -f $snap.Percent, $snap.PowerLineStatus, $snap.ChargeStatus)
    Write-Host ("  Rate/ETA  : {0} | {1}" -f $ins.RateText, $ins.TargetEtaText)
    Write-Host ("  Longevity : {0}/100 ({1})" -f $ins.LongevityScore, $ins.LongevityGrade)
    Write-Host ("  Limits    : Low <= {0}% | High > {1}% | Critical <= {2}%" -f $cfg.thresholds.low, $cfg.thresholds.high, $cfg.thresholds.critical)
    Write-Host ("  Monitor   : {0}" -f $(if ($procs.Count -gt 0) { "RUNNING (PID $($procs[0].ProcessId))" } else { "STOPPED" }))
    Write-Host ("  WhatsApp  : {0}" -f $(if ($wa.Running) { "OPEN ($($wa.ProcessName))" } else { "NOT DETECTED" }))
    Write-Host ("  Mic-Guard : {0}{1}" -f $(if ($mic.Available) { if ($mic.Muted) { "MUTED" } else { "ACTIVE" } } else { "UNAVAILABLE" }), $(if ($st.mic_safety_hold) { " [SAFETY HOLD]" } else { "" }))
    Write-Host ("  Activity  : {0}" -f $act.Name)
    Write-Host ("  LastAlert : {0}" -f $(if ($st.last_alert) { $st.last_alert } else { "None" }))
    Write-Host ""
    exit 0
}

if ($Doctor) {
    $cfg = Get-AppConfig -Paths $Paths -ExplicitPath $ConfigPath
    $val = Test-AppConfig -Config $cfg
    $snap = Get-BatterySnapshot
    $wa = Test-WhatsAppDesktopRunning
    $mic0 = Get-MicMuteState -Role 0
    $mic2 = Get-MicMuteState -Role 2
    $task = Test-AutostartTaskExists
    Write-Host "`n  BatteryPulse v$($script:AppVersion) — System Doctor" -ForegroundColor Cyan
    Write-Host "  ----------------------------------------"
    $checks = @(
        @{ Name = "PowerShell >= 5.1"; Ok = ($PSVersionTable.PSVersion.Major -ge 5); Info = "$($PSVersionTable.PSVersion)" },
        @{ Name = "Battery Sensor";    Ok = $snap.HasBattery; Info = "$($snap.Percent)% ($($snap.ChargeStatus))" },
        @{ Name = "Config Valid";      Ok = $val.IsValid; Info = $(if ($val.IsValid) { if ($val.HasPlaceholders) { "Valid (PLACEHOLDER NUMBERS — edit config.local.json)" } else { "Valid" } } else { $val.Errors -join "; " }) },
        @{ Name = "WhatsApp Desktop";  Ok = $wa.Running; Info = $(if ($wa.Running) { "Open ($($wa.ProcessName))" } else { "Not open" }) },
        @{ Name = "Mic (Console)";     Ok = $mic0.Available; Info = $(if ($mic0.Available) { "Muted=$($mic0.Muted)" } else { $mic0.Error }) },
        @{ Name = "Mic (Comms)";       Ok = $mic2.Available; Info = $(if ($mic2.Available) { "Muted=$($mic2.Muted)" } else { "Same/unavailable" }) },
        @{ Name = "Autostart Task";    Ok = $task; Info = $(if ($task) { $script:TaskName } else { "Not installed (run setup_autostart.bat)" }) }
    )
    foreach ($c in $checks) {
        $badge = if ($c.Ok) { "[PASS]" } else { "[WARN]" }
        $col   = if ($c.Ok) { "Green" } else { "Yellow" }
        Write-Host ("  {0} {1,-18} {2}" -f $badge, $c.Name, $c.Info) -ForegroundColor $col
    }
    Write-Host ""
    exit $(if ($val.IsValid) { 0 } else { 1 })
}

if ($Health) {
    $rep = Get-BatteryHealthReport
    $cfg = Get-AppConfig -Paths $Paths -ExplicitPath $ConfigPath
    $snap = Get-BatterySnapshot
    $samples = @(Get-BatteryTelemetrySamples -Paths $Paths -MaxSamples ([int]$cfg.telemetry.max_samples))
    $ins = Get-BatteryInsights -Snapshot $snap -Config $cfg -Samples $samples -HealthReport $rep
    Write-Host "`n  BatteryPulse v$($script:AppVersion) — Battery Health Report" -ForegroundColor Cyan
    Write-Host "  ----------------------------------------"
    if ($rep.Available) {
        Write-Host "  Manufacturer : $($rep.Manufacturer)"
        Write-Host "  Chemistry    : $($rep.Chemistry)"
        Write-Host "  Design Cap   : $($rep.DesignCapacityMWh) mWh"
        Write-Host "  Full Charge  : $($rep.FullChargeCapMWh) mWh"
        Write-Host "  Health / Wear: $($rep.HealthPercent)% / $($rep.WearPercent)%"
        Write-Host "  Cycle Count  : $($rep.CycleCount)"
    } else {
        Write-Host "  $($rep.Message)" -ForegroundColor Yellow
    }
    Write-Host "  Longevity    : $($ins.LongevityScore)/100 ($($ins.LongevityGrade))"
    Write-Host ""
    exit 0
}

if ($ExportCsv) {
    $out = Export-EventHistoryCsv -Paths $Paths
    Write-Host "Exported sanitized event history to: $out" -ForegroundColor Green
    exit 0
}

if ($TestWebhook) {
    $cfg = Get-AppConfig -Paths $Paths -ExplicitPath $ConfigPath
    $snap = Get-BatterySnapshot
    $msg = Format-AlertMessage -Kind $TestKind -BatteryPct $snap.Percent -Config $cfg
    $res = @(Invoke-ExternalChannels -Kind $TestKind -BatteryPct $snap.Percent -Charging $snap.Charging -MessageText $msg -Config $cfg -Paths $Paths -DryRun:$DryRun)
    if ($res.Count -eq 0) {
        Write-Host "No external webhook/Discord/Telegram channels configured in config." -ForegroundColor Yellow
    } else {
        foreach ($r in $res) {
            Write-Host ("  [{0}] {1} {2}" -f $(if ($r.Success) { "OK" } else { "FAIL" }), $r.Channel, $r.Error) -ForegroundColor $(if ($r.Success) { "Green" } else { "Red" })
        }
    }
    exit 0
}

$hasOverrides = (
    $PSBoundParameters.ContainsKey("AlertPhones") -or
    $PSBoundParameters.ContainsKey("CallPhone") -or
    $PSBoundParameters.ContainsKey("ReplyContactNames") -or
    $PSBoundParameters.ContainsKey("CallContactName") -or
    $PSBoundParameters.ContainsKey("LowThreshold") -or
    $PSBoundParameters.ContainsKey("HighThreshold") -or
    $PSBoundParameters.ContainsKey("CriticalThreshold") -or
    $PSBoundParameters.ContainsKey("PollSeconds") -or
    $PSBoundParameters.ContainsKey("ReplyTimeoutSeconds") -or
    $PSBoundParameters.ContainsKey("CallHoldSeconds")
)

if ($Gui) {
    . (Join-Path $BaseDir "src\Dashboard.ps1")
    Start-BatteryDashboard -Paths $Paths -ConfigPath $ConfigPath
    exit 0
}

if ($TestAlert) {
    $cfg = Get-AppConfig -Paths $Paths -ExplicitPath $ConfigPath
    $state = Get-AppState -Paths $Paths
    $snap = Get-BatterySnapshot
    $null = Invoke-AlertWorkflow -Kind $TestKind -BatteryPct $snap.Percent -Charging $snap.Charging -AllowVoiceCall $false -Config $cfg -Paths $Paths -State $state -DryRun:$DryRun
    exit 0
}

if ($hasOverrides) {
    $cfg = Get-AppConfig -Paths $Paths -ExplicitPath $ConfigPath
    if ($PSBoundParameters.ContainsKey("AlertPhones"))         { $cfg.alert_phones = @($AlertPhones) }
    if ($PSBoundParameters.ContainsKey("CallPhone"))           { $cfg.call_phone = $CallPhone }
    if ($PSBoundParameters.ContainsKey("ReplyContactNames"))   { $cfg.reply_contact_names = @($ReplyContactNames) }
    if ($PSBoundParameters.ContainsKey("CallContactName"))     { $cfg.call_contact_name = $CallContactName }
    if ($PSBoundParameters.ContainsKey("LowThreshold"))        { $cfg.thresholds.low = [int]$LowThreshold }
    if ($PSBoundParameters.ContainsKey("HighThreshold"))       { $cfg.thresholds.high = [int]$HighThreshold }
    if ($PSBoundParameters.ContainsKey("CriticalThreshold"))   { $cfg.thresholds.critical = [int]$CriticalThreshold }
    if ($PSBoundParameters.ContainsKey("PollSeconds"))         { $cfg.timing.poll_seconds = [int]$PollSeconds }
    if ($PSBoundParameters.ContainsKey("ReplyTimeoutSeconds")) { $cfg.timing.reply_timeout_seconds = [int]$ReplyTimeoutSeconds }
    if ($PSBoundParameters.ContainsKey("CallHoldSeconds"))     { $cfg.timing.call_hold_seconds = [int]$CallHoldSeconds }

    $tmpCfg = Join-Path $env:TEMP ("batterypulse_override_" + $PID + ".json")
    try {
        Save-AppConfig -Paths $Paths -Config $cfg -TargetPath $tmpCfg | Out-Null
        Start-MonitorLoop -Paths $Paths -ConfigPath $tmpCfg -DryRun:$DryRun -Once:$Once
    } finally {
        if (Test-Path $tmpCfg) { Remove-Item -Path $tmpCfg -Force -ErrorAction SilentlyContinue }
    }
    exit 0
}

Start-MonitorLoop -Paths $Paths -ConfigPath $ConfigPath -DryRun:$DryRun -Once:$Once
