# src/MonitorEngine.ps1 — Smart decision engine, anti-flap cooldown, full-screen guard, multi-channel dispatch & graceful loop

function Test-InQuietHours {
    param(
        [Parameter(Mandatory)]$QuietHours,
        [datetime]$Now = (Get-Date)
    )
    if (-not [bool]$QuietHours.enabled) { return $false }
    $startTs = [TimeSpan]::Zero
    $endTs = [TimeSpan]::Zero
    if (-not [TimeSpan]::TryParse([string]$QuietHours.start, [ref]$startTs)) { return $false }
    if (-not [TimeSpan]::TryParse([string]$QuietHours.end, [ref]$endTs)) { return $false }
    $cur = $Now.TimeOfDay
    if ($startTs -eq $endTs) { return $false }
    if ($startTs -lt $endTs) {
        return ($cur -ge $startTs -and $cur -lt $endTs)
    }
    return ($cur -ge $startTs -or $cur -lt $endTs)
}

function Test-IsSnoozed {
    param(
        [Parameter(Mandatory)]$State,
        [datetime]$Now = (Get-Date)
    )
    if ([string]::IsNullOrWhiteSpace([string]$State.snooze_until)) { return $false }
    try {
        $until = [datetime]::Parse([string]$State.snooze_until).ToLocalTime()
        return ($Now -lt $until)
    } catch {
        return $false
    }
}

function Test-InCooldown {
    param(
        [Parameter(Mandatory)][ValidateSet("LOW", "HIGH", "CRITICAL")][string]$Kind,
        [Parameter(Mandatory)]$State,
        [int]$CooldownMinutes = 10,
        [datetime]$Now = (Get-Date)
    )
    if ($CooldownMinutes -le 0) { return $false }
    $field = switch ($Kind) {
        "LOW"      { "last_low_sent_utc" }
        "HIGH"     { "last_high_sent_utc" }
        "CRITICAL" { "last_crit_sent_utc" }
    }
    $val = [string]$State.$field
    if ([string]::IsNullOrWhiteSpace($val)) { return $false }
    try {
        $sentLocal = [datetime]::Parse($val).ToLocalTime()
        return (($Now - $sentLocal).TotalMinutes -lt $CooldownMinutes)
    } catch {
        return $false
    }
}

function Resolve-BatteryDecision {
    param(
        [Parameter(Mandatory)]$Snapshot,
        [Parameter(Mandatory)]$Config,
        [Parameter(Mandatory)]$State,
        [datetime]$Now = (Get-Date)
    )
    $low  = [int]$Config.thresholds.low
    $high = [int]$Config.thresholds.high
    $crit = [int]$Config.thresholds.critical
    $hyst = [int]$Config.thresholds.hysteresis
    $cool = [int]$Config.timing.cooldown_minutes
    $pct  = [int]$Snapshot.Percent
    $charging = [bool]$Snapshot.Charging

    $resetLow = $false
    $resetHigh = $false
    $resetCrit = $false

    if (-not $Snapshot.HasBattery) {
        return [PSCustomObject]@{
            Action         = "NONE"
            Reason         = "No battery detected"
            ResetLow       = $false
            ResetHigh      = $false
            ResetCritical  = $false
            InQuietHours   = $false
            AllowVoiceCall = $false
        }
    }

    if ($State.low_alerted -and ($charging -or $pct -ge ($low + $hyst))) {
        $resetLow = $true
    }
    if ($State.critical_alerted -and ($charging -or $pct -ge ($crit + $hyst))) {
        $resetCrit = $true
    }
    if ($State.high_alerted -and ((-not $charging) -or $pct -le ($high - $hyst))) {
        $resetHigh = $true
    }

    $effLowAlerted  = [bool]$State.low_alerted -and (-not $resetLow)
    $effHighAlerted = [bool]$State.high_alerted -and (-not $resetHigh)
    $effCritAlerted = [bool]$State.critical_alerted -and (-not $resetCrit)

    if ([bool]$State.paused) {
        return [PSCustomObject]@{
            Action         = "NONE"
            Reason         = "Monitoring paused"
            ResetLow       = $resetLow
            ResetHigh      = $resetHigh
            ResetCritical  = $resetCrit
            InQuietHours   = $false
            AllowVoiceCall = $false
        }
    }

    if (Test-IsSnoozed -State $State -Now $Now) {
        return [PSCustomObject]@{
            Action         = "NONE"
            Reason         = "Alerts snoozed"
            ResetLow       = $resetLow
            ResetHigh      = $resetHigh
            ResetCritical  = $resetCrit
            InQuietHours   = $false
            AllowVoiceCall = $false
        }
    }

    $inQuiet = Test-InQuietHours -QuietHours $Config.quiet_hours -Now $Now
    $allowCall = [bool]$Config.channels.whatsapp_enabled -and [bool]$Config.call_safety.enable_voice_call -and (-not ($inQuiet -and [bool]$Config.quiet_hours.suppress_voice_call))

    # Critical overrides quiet hours (still respects brief cooldown if already alerted)
    if ((-not $charging) -and ($pct -le $crit) -and (-not $effCritAlerted)) {
        if (-not (Test-InCooldown -Kind "CRITICAL" -State $State -CooldownMinutes ([Math]::Min(5, $cool)) -Now $Now)) {
            return [PSCustomObject]@{
                Action         = "CRITICAL"
                Reason         = "Battery critical ($pct% <= $crit%)"
                ResetLow       = $resetLow
                ResetHigh      = $resetHigh
                ResetCritical  = $resetCrit
                InQuietHours   = $inQuiet
                AllowVoiceCall = ([bool]$Config.channels.whatsapp_enabled -and [bool]$Config.call_safety.enable_voice_call)
            }
        }
    }

    if ((-not $charging) -and ($pct -le $low) -and (-not $effLowAlerted)) {
        if ($inQuiet -and [bool]$Config.quiet_hours.suppress_non_critical_alerts) {
            return [PSCustomObject]@{
                Action         = "NONE"
                Reason         = "Suppressed by quiet hours"
                ResetLow       = $resetLow
                ResetHigh      = $resetHigh
                ResetCritical  = $resetCrit
                InQuietHours   = $true
                AllowVoiceCall = $false
            }
        }
        if (Test-InCooldown -Kind "LOW" -State $State -CooldownMinutes $cool -Now $Now) {
            return [PSCustomObject]@{
                Action         = "NONE"
                Reason         = "Anti-flap cooldown active"
                ResetLow       = $resetLow
                ResetHigh      = $resetHigh
                ResetCritical  = $resetCrit
                InQuietHours   = $inQuiet
                AllowVoiceCall = $false
            }
        }
        return [PSCustomObject]@{
            Action         = "LOW"
            Reason         = "Battery low ($pct% <= $low%)"
            ResetLow       = $resetLow
            ResetHigh      = $resetHigh
            ResetCritical  = $resetCrit
            InQuietHours   = $inQuiet
            AllowVoiceCall = $allowCall
        }
    }

    if ($charging -and ($pct -gt $high) -and (-not $effHighAlerted)) {
        if ($inQuiet -and [bool]$Config.quiet_hours.suppress_non_critical_alerts) {
            return [PSCustomObject]@{
                Action         = "NONE"
                Reason         = "Suppressed by quiet hours"
                ResetLow       = $resetLow
                ResetHigh      = $resetHigh
                ResetCritical  = $resetCrit
                InQuietHours   = $true
                AllowVoiceCall = $false
            }
        }
        if (Test-InCooldown -Kind "HIGH" -State $State -CooldownMinutes $cool -Now $Now) {
            return [PSCustomObject]@{
                Action         = "NONE"
                Reason         = "Anti-flap cooldown active"
                ResetLow       = $resetLow
                ResetHigh      = $resetHigh
                ResetCritical  = $resetCrit
                InQuietHours   = $inQuiet
                AllowVoiceCall = $false
            }
        }
        return [PSCustomObject]@{
            Action         = "HIGH"
            Reason         = "Battery high ($pct% > $high%)"
            ResetLow       = $resetLow
            ResetHigh      = $resetHigh
            ResetCritical  = $resetCrit
            InQuietHours   = $inQuiet
            AllowVoiceCall = $allowCall
        }
    }

    return [PSCustomObject]@{
        Action         = "NONE"
        Reason         = "Within healthy limits"
        ResetLow       = $resetLow
        ResetHigh      = $resetHigh
        ResetCritical  = $resetCrit
        InQuietHours   = $inQuiet
        AllowVoiceCall = $allowCall
    }
}

function Invoke-AlertWorkflow {
    param(
        [Parameter(Mandatory)][ValidateSet("LOW", "HIGH", "CRITICAL")][string]$Kind,
        [Parameter(Mandatory)][int]$BatteryPct,
        [Parameter(Mandatory)][bool]$Charging,
        [Parameter(Mandatory)][bool]$AllowVoiceCall,
        [Parameter(Mandatory)]$Config,
        [Parameter(Mandatory)]$Paths,
        [Parameter(Mandatory)]$State,
        [string]$EtaText = "N/A",
        [string]$RateText = "—",
        [switch]$DryRun,
        $StopEvent = $null
    )
    $effectiveDryRun = [bool]$DryRun
    if (-not $effectiveDryRun -and [bool]$Config.smart_rules.block_live_send_on_placeholders -and (Test-HasPlaceholderPhones -Config $Config) -and [bool]$Config.channels.whatsapp_enabled) {
        $effectiveDryRun = $true
        Write-AppLog -Paths $Paths -Level "WARN" -Message "Placeholder phone numbers detected — forcing Dry-Run safety mode. Configure your real numbers in Alerts & Contacts."
        if ($Config.notifications.desktop_fallback_enabled) {
            Show-DesktopNotification -Title "BatteryPulse Setup Required" -Message "Battery $Kind ($BatteryPct%). Replace placeholder phone numbers in Settings to enable live WhatsApp alerts." -Icon "Warning" -PlaySound $false | Out-Null
        }
    }

    $msg = Format-AlertMessage -Kind $Kind -BatteryPct $BatteryPct -Config $Config -EtaText $EtaText -RateText $RateText
    $maskedList = (@($Config.alert_phones) | ForEach-Object { Mask-PhoneNumber $_ }) -join ", "
    Write-AppLog -Paths $Paths -Level "INFO" -Message "Triggering $Kind alert at ${BatteryPct}% to $maskedList (DryRun=$effectiveDryRun)"
    Write-AppEvent -Paths $Paths -Type "ALERT_TRIGGERED" -Kind $Kind -BatteryPct $BatteryPct -Charging $Charging -Detail "Targets: $maskedList (DryRun=$effectiveDryRun)"

    if ($effectiveDryRun) {
        $null = Invoke-ExternalChannels -Kind $Kind -BatteryPct $BatteryPct -Charging $Charging -MessageText $msg -Config $Config -Paths $Paths -EtaText $EtaText -DryRun
        Write-AppLog -Paths $Paths -Level "INFO" -Message "[DRY-RUN] Preview rendered for $Kind ($BatteryPct%)."
        return [PSCustomObject]@{ Sent = $true; DryRun = $true; AckReceived = $false; CallPlaced = $false }
    }

    # Check Full-Screen / Game / Presentation guard so WhatsApp UIA doesn't hijack focus!
    $skipWhatsAppForFullscreen = $false
    if ([bool]$Config.smart_rules.respect_fullscreen_apps -and $Kind -ne "CRITICAL") {
        $act = Get-UserActivityState
        if ($act.IsFullScreenOrDnd) {
            $skipWhatsAppForFullscreen = $true
            Write-AppLog -Paths $Paths -Level "INFO" -Message "Full-screen / presentation detected ($($act.Name)) — skipping WhatsApp UI focus steal, using background channels."
            Write-AppEvent -Paths $Paths -Type "FULLSCREEN_SKIP" -Kind $Kind -BatteryPct $BatteryPct -Charging $Charging -Detail "Deferred UI automation ($($act.Name))"
        }
    }

    $anySent = $false
    $waSuccessCount = 0
    $waFailCount = 0
    $lastWaErr = ""

    # 1. Dispatch external background webhooks (Discord, Telegram, Custom Webhook)
    $extResults = @(Invoke-ExternalChannels -Kind $Kind -BatteryPct $BatteryPct -Charging $Charging -MessageText $msg -Config $Config -Paths $Paths -EtaText $EtaText)
    foreach ($er in $extResults) {
        if ($er.Success) { $anySent = $true }
    }

    # 2. Dispatch WhatsApp Desktop alerts
    if ([bool]$Config.channels.whatsapp_enabled -and -not $skipWhatsAppForFullscreen) {
        foreach ($num in @($Config.alert_phones)) {
            $sendRes = Send-WhatsAppTextWithRetry `
                -TargetPhone $num `
                -Text $msg `
                -ButtonWaitSeconds ([int]$Config.timing.whatsapp_button_wait_seconds) `
                -MaxAttempts ([int]$Config.timing.retry_max_attempts) `
                -BackoffSeconds ([int]$Config.timing.retry_backoff_seconds) `
                -Paths $Paths `
                -StopEvent $StopEvent

            if ($sendRes.Success) {
                $anySent = $true
                $waSuccessCount++
                Write-AppLog -Paths $Paths -Level "INFO" -Message "$Kind alert sent to $(Mask-PhoneNumber $num) (attempt $($sendRes.Attempts))"
                Write-AppEvent -Paths $Paths -Type "ALERT_SENT" -Kind $Kind -BatteryPct $BatteryPct -Charging $Charging -Detail "Sent to $(Mask-PhoneNumber $num) on attempt $($sendRes.Attempts)"
            } else {
                $waFailCount++
                $lastWaErr = $sendRes.Error
                Write-AppLog -Paths $Paths -Level "ERROR" -Message "Failed to send $Kind alert to $(Mask-PhoneNumber $num): $($sendRes.Error)"
                Write-AppEvent -Paths $Paths -Type "ERROR" -Kind $Kind -BatteryPct $BatteryPct -Charging $Charging -Level "ERROR" -Detail "Send failed: $($sendRes.Error)"
            }
            if (Wait-Interruptible -Milliseconds 1500 -StopEvent $StopEvent) { break }
        }
    } elseif ($skipWhatsAppForFullscreen -and $Config.notifications.desktop_fallback_enabled) {
        $title = "Battery $Kind ($BatteryPct%)"
        $body = if ($Kind -eq "HIGH") { "Please unplug the charger soon." } else { "Please plug in the charger." }
        Show-DesktopNotification -Title $title -Message $body -Icon "Warning" -PlaySound $Config.notifications.sound_enabled | Out-Null
        $anySent = $true
    }

    if (-not $anySent) {
        $State.last_error = $lastWaErr
        $State.total_alerts_failed = [int]$State.total_alerts_failed + 1
        Save-AppState -Paths $Paths -State $State
        if ($Config.notifications.desktop_fallback_enabled) {
            $title = "Battery $Kind ($BatteryPct%)"
            $body = if ($Kind -eq "HIGH") { "Alert channels unavailable. Please unplug the charger!" } else { "Alert channels unavailable. Please plug in the charger!" }
            Show-DesktopNotification -Title $title -Message $body -Icon "Warning" -PlaySound $Config.notifications.sound_enabled | Out-Null
        }
        return [PSCustomObject]@{ Sent = $false; DryRun = $false; AckReceived = $false; CallPlaced = $false }
    }

    # CRITICAL FIX: Persist alert flag & cooldown timestamp IMMEDIATELY after send — BEFORE the reply wait!
    $stamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $nowUtcIso = (Get-Date).ToUniversalTime().ToString("o")
    switch ($Kind) {
        "LOW"      { $State.low_alerted = $true; $State.last_low_sent_utc = $nowUtcIso }
        "HIGH"     { $State.high_alerted = $true; $State.last_high_sent_utc = $nowUtcIso }
        "CRITICAL" { $State.critical_alerted = $true; $State.low_alerted = $true; $State.last_crit_sent_utc = $nowUtcIso; $State.last_low_sent_utc = $nowUtcIso }
    }
    $State.last_alert = "$stamp $Kind ${BatteryPct}%"
    $State.last_alert_kind = $Kind
    $State.last_alert_pct = $BatteryPct
    $State.last_alert_time = $stamp
    $State.last_error = ""
    $State.last_partial_error = if ($waFailCount -gt 0) { "Partial WhatsApp failure ($waSuccessCount delivered, $waFailCount failed): $lastWaErr" } else { "" }
    $State.total_alerts_sent = [int]$State.total_alerts_sent + 1
    Save-AppState -Paths $Paths -State $State

    if (-not $AllowVoiceCall -or $skipWhatsAppForFullscreen -or $waSuccessCount -eq 0 -or @($Config.reply_contact_names).Count -eq 0) {
        return [PSCustomObject]@{ Sent = $true; DryRun = $false; AckReceived = $false; CallPlaced = $false }
    }

    if (Wait-Interruptible -Milliseconds 2000 -StopEvent $StopEvent) {
        return [PSCustomObject]@{ Sent = $true; DryRun = $false; AckReceived = $false; CallPlaced = $false; Cancelled = $true }
    }
    $baselines = @{}
    foreach ($name in $Config.reply_contact_names) {
        $baselines[$name] = Get-ContactChatPreview -Name $name
    }

    $timeoutSec = [int]$Config.timing.reply_timeout_seconds
    Write-AppLog -Paths $Paths -Level "INFO" -Message "Waiting up to ${timeoutSec}s for ACK reply ($($Config.reply_keywords -join '/'))..."
    $ack = Wait-ForWhatsAppAck `
        -Names $Config.reply_contact_names `
        -TimeoutSeconds $timeoutSec `
        -Baselines $baselines `
        -Config $Config `
        -Paths $Paths `
        -State $State `
        -Kind $Kind `
        -BatteryPct $BatteryPct `
        -StopEvent $StopEvent

    if ($ack.Cancelled) {
        Write-AppLog -Paths $Paths -Level "INFO" -Message "ACK wait interrupted by graceful stop signal."
        return [PSCustomObject]@{ Sent = $true; DryRun = $false; AckReceived = $false; CallPlaced = $false; Cancelled = $true }
    }

    if ($ack.Received) {
        $State.total_acks_received = [int]$State.total_acks_received + 1
        Save-AppState -Paths $Paths -State $State
        Write-AppLog -Paths $Paths -Level "INFO" -Message "Valid ACK received ($($ack.Detail)) — skipping voice call."
        Write-AppEvent -Paths $Paths -Type "ACK_RECEIVED" -Kind $Kind -BatteryPct $BatteryPct -Charging $Charging -Detail $ack.Detail
        return [PSCustomObject]@{ Sent = $true; DryRun = $false; AckReceived = $true; CallPlaced = $false }
    }

    Write-AppLog -Paths $Paths -Level "INFO" -Message "No valid ACK within ${timeoutSec}s — placing guarded voice call to $(Mask-PhoneNumber $Config.call_phone)..."
    $callRes = Start-GuardedVoiceCall -TargetPhone $Config.call_phone -Config $Config -Paths $Paths -State $State -StopEvent $StopEvent
    return [PSCustomObject]@{ Sent = $true; DryRun = $false; AckReceived = $false; CallPlaced = [bool]$callRes.Placed }
}

function Invoke-MonitorCycle {
    param(
        [Parameter(Mandatory)]$Paths,
        [Parameter(Mandatory)]$Config,
        [switch]$DryRun,
        $StopEvent = $null
    )
    $state = Get-AppState -Paths $Paths
    $snap = Get-BatterySnapshot

    if ([bool]$Config.telemetry.enabled) {
        $null = Record-BatterySample -Paths $Paths -Snapshot $snap -MaxSamples ([int]$Config.telemetry.max_samples)
    }
    $samples = @(Get-BatteryTelemetrySamples -Paths $Paths -MaxSamples ([int]$Config.telemetry.max_samples))
    $insights = Get-BatteryInsights -Snapshot $snap -Config $Config -Samples $samples

    $state.monitor_heartbeat = (Get-Date).ToUniversalTime().ToString("o")
    $state.monitor_pid = $PID
    $state.last_battery_pct = $snap.Percent
    $state.last_charging = $snap.Charging

    if (-not [string]::IsNullOrWhiteSpace([string]$state.snooze_until) -and -not (Test-IsSnoozed -State $state)) {
        $state.snooze_until = ""
    }

    $decision = Resolve-BatteryDecision -Snapshot $snap -Config $Config -State $state
    if ($decision.ResetLow)      { $state.low_alerted = $false }
    if ($decision.ResetHigh)     { $state.high_alerted = $false }
    if ($decision.ResetCritical) { $state.critical_alerted = $false }
    Save-AppState -Paths $Paths -State $state

    if ($decision.Action -ne "NONE") {
        $null = Invoke-AlertWorkflow `
            -Kind $decision.Action `
            -BatteryPct $snap.Percent `
            -Charging $snap.Charging `
            -AllowVoiceCall $decision.AllowVoiceCall `
            -Config $Config `
            -Paths $Paths `
            -State $state `
            -EtaText $insights.TargetEtaText `
            -RateText $insights.RateText `
            -DryRun:$DryRun `
            -StopEvent $StopEvent
    }

    return [PSCustomObject]@{ Snapshot = $snap; Decision = $decision; Insights = $insights }
}

function Start-MonitorLoop {
    param(
        [Parameter(Mandatory)]$Paths,
        [string]$ConfigPath = "",
        [switch]$DryRun,
        [switch]$Once
    )
    $createdNew = $false
    $mutex = New-Object System.Threading.Mutex($true, $script:MonitorMutexName, [ref]$createdNew)
    if (-not $createdNew) { return }

    $stopEvent = New-Object System.Threading.EventWaitHandle($false, [System.Threading.EventResetMode]::AutoReset, $script:StopEventName)
    $reloadEvent = New-Object System.Threading.EventWaitHandle($false, [System.Threading.EventResetMode]::AutoReset, $script:ReloadEventName)
    $handles = [System.Threading.WaitHandle[]]@($stopEvent, $reloadEvent)

    try {
        $resolvedCfgPath = if (-not [string]::IsNullOrWhiteSpace($ConfigPath)) { $ConfigPath } else { Resolve-ConfigPath -Paths $Paths }
        $lastCfgMtime = if (Test-Path $resolvedCfgPath) { (Get-Item $resolvedCfgPath).LastWriteTimeUtc } else { [datetime]::MinValue }

        $cfg = Get-AppConfig -Paths $Paths -ExplicitPath $ConfigPath
        $val = Test-AppConfig -Config $cfg
        if (-not $val.IsValid) {
            $errText = $val.Errors -join " | "
            Write-AppLog -Paths $Paths -Level "ERROR" -Message "Configuration invalid: $errText"
            if ($cfg.notifications.desktop_fallback_enabled) {
                Show-DesktopNotification -Title "BatteryPulse Config Error" -Message $val.Errors[0] -Icon "Error" -PlaySound $false | Out-Null
            }
            return
        }

        $state = Get-AppState -Paths $Paths
        $null = Invoke-MicGuardRecover -Paths $Paths -State $state

        $maskedAlerts = (@($cfg.alert_phones) | ForEach-Object { Mask-PhoneNumber $_ }) -join ","
        Write-AppLog -Paths $Paths -Level "INFO" -Message "Monitor v$($script:AppVersion) started (PID=$PID, Alerts=$maskedAlerts, Low<=$($cfg.thresholds.low)%, High>$($cfg.thresholds.high)%, Crit<=$($cfg.thresholds.critical)%, Cooldown=$($cfg.timing.cooldown_minutes)m, Poll=$($cfg.timing.poll_seconds)s, Quiet=$($cfg.quiet_hours.enabled), DryRun=$DryRun)"
        Write-AppEvent -Paths $Paths -Type "MONITOR_STARTED" -Detail "v$($script:AppVersion) started (Low<=$($cfg.thresholds.low)%, High>$($cfg.thresholds.high)%, Poll=$($cfg.timing.poll_seconds)s)"

        while ($true) {
            try {
                # Auto-reload when config file is edited externally
                if ([bool]$cfg.smart_rules.auto_reload_external_config -and (Test-Path $resolvedCfgPath)) {
                    $curMtime = (Get-Item $resolvedCfgPath).LastWriteTimeUtc
                    if ($curMtime -ne $lastCfgMtime) {
                        $lastCfgMtime = $curMtime
                        $newCfg = Get-AppConfig -Paths $Paths -ExplicitPath $ConfigPath
                        if ((Test-AppConfig -Config $newCfg).IsValid) {
                            $cfg = $newCfg
                            Write-AppLog -Paths $Paths -Level "INFO" -Message "Detected external config change — reloaded automatically."
                        }
                    }
                }
                $null = Invoke-MonitorCycle -Paths $Paths -Config $cfg -DryRun:$DryRun -StopEvent $stopEvent
            } catch {
                Write-AppLog -Paths $Paths -Level "ERROR" -Message "Unhandled monitor cycle error: $($_.Exception.Message)"
                Write-AppEvent -Paths $Paths -Type "ERROR" -Level "ERROR" -Detail "Cycle error: $($_.Exception.Message)"
            }

            if ($Once) { break }

            $waitMs = [Math]::Max(5, [int]$cfg.timing.poll_seconds) * 1000
            $sigIdx = [System.Threading.WaitHandle]::WaitAny($handles, $waitMs)
            if ($sigIdx -eq 0) {
                Write-AppLog -Paths $Paths -Level "INFO" -Message "Graceful stop signal received — shutting down monitor."
                Write-AppEvent -Paths $Paths -Type "MONITOR_STOPPED" -Detail "Stopped gracefully"
                break
            }
            if ($sigIdx -eq 1) {
                try {
                    $cfg = Get-AppConfig -Paths $Paths -ExplicitPath $ConfigPath
                    $resolvedCfgPath = if (-not [string]::IsNullOrWhiteSpace($ConfigPath)) { $ConfigPath } else { Resolve-ConfigPath -Paths $Paths }
                    if (Test-Path $resolvedCfgPath) { $lastCfgMtime = (Get-Item $resolvedCfgPath).LastWriteTimeUtc }
                    Write-AppLog -Paths $Paths -Level "INFO" -Message "Configuration reloaded dynamically (Low<=$($cfg.thresholds.low)%, High>$($cfg.thresholds.high)%, Quiet=$($cfg.quiet_hours.enabled))."
                } catch {
                    Write-AppLog -Paths $Paths -Level "ERROR" -Message "Failed to reload config: $($_.Exception.Message)"
                }
            }
        }
    } finally {
        try {
            $finalState = Get-AppState -Paths $Paths
            $finalState.monitor_pid = 0
            $finalState.pending_reply = $null
            Save-AppState -Paths $Paths -State $finalState
        } catch {}
        $stopEvent.Dispose()
        $reloadEvent.Dispose()
        try { $mutex.ReleaseMutex() | Out-Null } catch {}
        $mutex.Dispose()
    }
}
