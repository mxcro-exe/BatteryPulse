# src/WhatsApp.ps1 — Hardened WhatsApp Desktop UIA, smart ACK parser, templates & guarded voice calls

Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes

function Format-AlertMessage {
    param(
        [Parameter(Mandatory)][ValidateSet("LOW", "HIGH", "CRITICAL")][string]$Kind,
        [Parameter(Mandatory)][int]$BatteryPct,
        [Parameter(Mandatory)]$Config,
        [string]$DeviceName = $env:COMPUTERNAME,
        [string]$EtaText = "N/A",
        [string]$RateText = "—"
    )
    $key = $Kind.ToLowerInvariant()
    $tpl = [string]$Config.templates.$key
    if ([string]::IsNullOrWhiteSpace($tpl)) {
        $defaults = Get-DefaultTemplates
        $tpl = [string]$defaults.$key
    }
    $threshold = switch ($Kind) {
        "LOW"      { [int]$Config.thresholds.low }
        "HIGH"     { [int]$Config.thresholds.high }
        "CRITICAL" { [int]$Config.thresholds.critical }
    }
    $action = switch ($Kind) {
        "LOW"      { "Plug in the charger" }
        "HIGH"     { "Unplug the charger" }
        "CRITICAL" { "Plug in IMMEDIATELY" }
    }
    $nowText = Get-Date -Format "hh:mm tt"
    $msg = $tpl
    $msg = $msg.Replace("{pct}", [string]$BatteryPct)
    $msg = $msg.Replace("{threshold}", [string]$threshold)
    $msg = $msg.Replace("{low}", [string]$Config.thresholds.low)
    $msg = $msg.Replace("{high}", [string]$Config.thresholds.high)
    $msg = $msg.Replace("{critical}", [string]$Config.thresholds.critical)
    $msg = $msg.Replace("{action}", $action)
    $msg = $msg.Replace("{device}", $DeviceName)
    $msg = $msg.Replace("{time}", $nowText)
    $msg = $msg.Replace("{eta}", $(if ([string]::IsNullOrWhiteSpace($EtaText)) { "N/A" } else { $EtaText }))
    $msg = $msg.Replace("{rate}", $(if ([string]::IsNullOrWhiteSpace($RateText)) { "—" } else { $RateText }))
    return $msg
}

function Test-WhatsAppDesktopRunning {
    try {
        $candidates = Get-Process -ErrorAction SilentlyContinue |
            Where-Object {
                $_.MainWindowHandle -ne 0 -and
                $_.MainWindowTitle -like "*WhatsApp*" -and
                ($_.ProcessName -match "msedgewebview2|WhatsApp|ApplicationFrameHost")
            }
        $proc = $candidates | Select-Object -First 1
        if ($null -ne $proc) {
            return [PSCustomObject]@{
                Running     = $true
                ProcessName = $proc.ProcessName
                WindowTitle = $proc.MainWindowTitle
                Handle      = $proc.MainWindowHandle
            }
        }
        return [PSCustomObject]@{ Running = $false; ProcessName = ""; WindowTitle = ""; Handle = [IntPtr]::Zero }
    } catch {
        return [PSCustomObject]@{ Running = $false; ProcessName = ""; WindowTitle = ""; Handle = [IntPtr]::Zero }
    }
}

function Get-WhatsAppRoot {
    $info = Test-WhatsAppDesktopRunning
    if (-not $info.Running) { return $null }
    try {
        return [System.Windows.Automation.AutomationElement]::FromHandle($info.Handle)
    } catch {
        return $null
    }
}

function Wait-Interruptible {
    param(
        [int]$Milliseconds,
        $StopEvent = $null
    )
    if ($Milliseconds -le 0) { return $false }
    if ($null -ne $StopEvent) {
        return [bool]$StopEvent.WaitOne($Milliseconds)
    }
    Start-Sleep -Milliseconds $Milliseconds
    return $false
}

function Invoke-WhatsAppButtonAny {
    param(
        [Parameter(Mandatory)][string[]]$ButtonNames,
        [int]$WaitSeconds = 20,
        $StopEvent = $null
    )
    $deadline = (Get-Date).AddSeconds($WaitSeconds)
    $btnType = New-Object System.Windows.Automation.PropertyCondition(
        [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
        [System.Windows.Automation.ControlType]::Button
    )
    while ((Get-Date) -lt $deadline) {
        if (Wait-Interruptible -Milliseconds 800 -StopEvent $StopEvent) {
            return [PSCustomObject]@{ Clicked = $false; MatchedName = ""; Cancelled = $true }
        }
        $root = Get-WhatsAppRoot
        if ($null -eq $root) { continue }
        try {
            foreach ($name in $ButtonNames) {
                $nameCond = New-Object System.Windows.Automation.PropertyCondition(
                    [System.Windows.Automation.AutomationElement]::NameProperty,
                    $name
                )
                $cond = New-Object System.Windows.Automation.AndCondition($btnType, $nameCond)
                $btn = $root.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $cond)
                if ($null -ne $btn) {
                    $inv = $btn.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern)
                    $inv.Invoke()
                    Start-Sleep -Milliseconds 600
                    return [PSCustomObject]@{ Clicked = $true; MatchedName = $name; Cancelled = $false }
                }
            }
        } catch {}
    }
    return [PSCustomObject]@{ Clicked = $false; MatchedName = ""; Cancelled = $false }
}

function Send-WhatsAppText {
    param(
        [Parameter(Mandatory)][string]$TargetPhone,
        [Parameter(Mandatory)][string]$Text,
        [int]$ButtonWaitSeconds = 20,
        $StopEvent = $null
    )
    try {
        $encoded = [uri]::EscapeDataString($Text)
        $uri = "whatsapp://send?phone=$TargetPhone&text=$encoded"
        if ($uri.Length -gt 1900) {
            # Guard Windows ShellExecute URI limit by trimming overly long template text safely
            $shortText = $Text.Substring(0, [Math]::Min($Text.Length, 480))
            $uri = "whatsapp://send?phone=$TargetPhone&text=" + [uri]::EscapeDataString($shortText)
        }
        Start-Process $uri | Out-Null
    } catch {
        return [PSCustomObject]@{ Success = $false; Error = "Failed to launch whatsapp:// protocol: $($_.Exception.Message)" }
    }
    # Give WhatsApp Desktop time to navigate to the target chat so we don't click a stale 'Send' button from a draft!
    if (Wait-Interruptible -Milliseconds 1200 -StopEvent $StopEvent) {
        return [PSCustomObject]@{ Success = $false; Error = "Cancelled by stop signal." }
    }
    $res = Invoke-WhatsAppButtonAny -ButtonNames @("Send") -WaitSeconds $ButtonWaitSeconds -StopEvent $StopEvent
    if ($res.Clicked) {
        return [PSCustomObject]@{ Success = $true; Error = "" }
    }
    if ($res.Cancelled) {
        return [PSCustomObject]@{ Success = $false; Error = "Cancelled by stop signal." }
    }
    return [PSCustomObject]@{ Success = $false; Error = "Could not locate/click 'Send' button in WhatsApp Desktop within ${ButtonWaitSeconds}s." }
}

function Send-WhatsAppTextWithRetry {
    param(
        [Parameter(Mandatory)][string]$TargetPhone,
        [Parameter(Mandatory)][string]$Text,
        [int]$ButtonWaitSeconds = 20,
        [int]$MaxAttempts = 3,
        [int]$BackoffSeconds = 20,
        $Paths = $null,
        $StopEvent = $null
    )
    if ($MaxAttempts -lt 1) { $MaxAttempts = 1 }
    $lastError = ""
    for ($attempt = 1; $attempt -le $MaxAttempts; $attempt++) {
        $res = Send-WhatsAppText -TargetPhone $TargetPhone -Text $Text -ButtonWaitSeconds $ButtonWaitSeconds -StopEvent $StopEvent
        if ($res.Success) {
            return [PSCustomObject]@{ Success = $true; Attempts = $attempt; Error = "" }
        }
        $lastError = $res.Error
        if ($lastError -eq "Cancelled by stop signal.") {
            break
        }
        if ($attempt -lt $MaxAttempts) {
            $waitSec = $BackoffSeconds * $attempt
            if ($null -ne $Paths) {
                Write-AppLog -Paths $Paths -Level "WARN" -Message "Send attempt $attempt/$MaxAttempts to $(Mask-PhoneNumber $TargetPhone) failed ($lastError). Retrying in ${waitSec}s..."
            }
            if (Wait-Interruptible -Milliseconds ($waitSec * 1000) -StopEvent $StopEvent) {
                $lastError = "Cancelled by stop signal."
                break
            }
        }
    }
    return [PSCustomObject]@{ Success = $false; Attempts = $MaxAttempts; Error = $lastError }
}

function Get-ContactChatPreview {
    param([Parameter(Mandatory)][string]$Name)
    $root = Get-WhatsAppRoot
    if ($null -eq $root) { return "" }
    try {
        $cond = New-Object System.Windows.Automation.PropertyCondition(
            [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
            [System.Windows.Automation.ControlType]::DataItem
        )
        $items = $root.FindAll([System.Windows.Automation.TreeScope]::Descendants, $cond)
        foreach ($it in $items) {
            $val = [string]$it.Current.Name
            if ($val -like "*$Name*") {
                return $val
            }
        }
    } catch {}
    return ""
}

function Extract-ReplyMessage {
    param(
        [string]$Preview,
        [string]$Name
    )
    if ([string]::IsNullOrWhiteSpace($Preview)) { return "" }
    $txt = $Preview
    if (-not [string]::IsNullOrWhiteSpace($Name)) {
        $txt = $txt -replace [regex]::Escape($Name), " "
    }
    $txt = $txt -replace "\b\d{1,2}:\d{2}\s*(?:am|pm)\b", " "
    $txt = $txt -replace "\b\d{1,2}:\d{2}\b", " "
    $txt = $txt -replace "\b\d{1,2}/\d{1,2}/\d{2,4}\b", " "
    $txt = $txt -replace "\b(?:Today|Yesterday|Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday)\b", " "
    $txt = $txt -replace "\bPinned chat\b", " "
    $txt = $txt -replace "\bMuted chat\b", " "
    $txt = $txt -replace "\bMuted\b", " "
    $txt = $txt -replace "\b\d*\s*unread\s*(?:messages?|chats?)?\s*\d*\b", " "
    $txt = $txt -replace "\b(?:Read|Delivered|Sent|Pending|Draft:|Typing\.\.\.)\b", " "
    $txt = $txt -replace "\b(?:Voice message|Missed voice call|Photo|Video|Sticker|GIF|Document|Audio)\b", " "
    $txt = $txt -replace "\bYou:\s*", " "
    $txt = $txt -replace "[\u200E\u200F\u202A-\u202E]", ""
    $txt = $txt -replace "\s+", " "
    return $txt.Trim(" ", ":", ",", "-", "|", [char]0x2022)
}

function Test-ValidAckReply {
    param(
        [string]$ReplyText,
        [string[]]$Keywords = @("m", "mm", "ok", "okay", "k", "kk", "done", "seri", "sari", "plugged", "unplugged", "aama")
    )
    if ([string]::IsNullOrWhiteSpace($ReplyText)) { return $false }
    if ($ReplyText -match "BATTERY\s+(LOW|ALERT|CRITICAL)|BatteryPulse|Auto-Monitor|Plug in|Unplug the charger") { return $false }
    $clean = ($ReplyText -replace "[^\p{L}\p{N}\s]", " ").Trim().ToLowerInvariant()
    $clean = ($clean -replace "\s+", " ")
    if ([string]::IsNullOrWhiteSpace($clean)) { return $false }

    $validKw = @($Keywords | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | ForEach-Object { [regex]::Escape($_.Trim().ToLowerInvariant()) })
    if ($validKw.Count -eq 0) { return $false }

    $kwGroup = ($validKw | ForEach-Object {
        $last = $_[$_.Length - 1]
        if ($last -match "[a-z]") { "$_+" } else { $_ }
    }) -join "|"
    $suffixGroup = "da|bro|pa|ma|ah|la|machan|machi|broski|done|now|thanks|thx"
    $pattern = "^(?:$kwGroup)(?:\s+(?:$kwGroup|$suffixGroup)){0,3}$"
    return ($clean -match $pattern)
}

function Wait-ForWhatsAppAck {
    param(
        [Parameter(Mandatory)][string[]]$Names,
        [Parameter(Mandatory)][int]$TimeoutSeconds,
        [Parameter(Mandatory)][hashtable]$Baselines,
        [Parameter(Mandatory)]$Config,
        [Parameter(Mandatory)]$Paths,
        [Parameter(Mandatory)]$State,
        [string]$Kind = "ALERT",
        [int]$BatteryPct = 0,
        $StopEvent = $null
    )
    $startUtc = (Get-Date).ToUniversalTime()
    $deadlineLocal = (Get-Date).AddSeconds($TimeoutSeconds)
    $deadlineUtc = $deadlineLocal.ToUniversalTime()

    $State.pending_reply = [PSCustomObject]@{
        kind         = $Kind
        pct          = $BatteryPct
        started_utc  = $startUtc.ToString("o")
        deadline_utc = $deadlineUtc.ToString("o")
        contacts     = @($Names)
    }
    Save-AppState -Paths $Paths -State $State

    try {
        while ((Get-Date) -lt $deadlineLocal) {
            if (Wait-Interruptible -Milliseconds 3000 -StopEvent $StopEvent) {
                return [PSCustomObject]@{ Received = $false; Cancelled = $true; Detail = "Cancelled by stop signal." }
            }
            foreach ($name in $Names) {
                $preview = Get-ContactChatPreview -Name $name
                if ([string]::IsNullOrWhiteSpace($preview)) { continue }
                if ($Baselines.ContainsKey($name) -and ($preview -eq $Baselines[$name])) { continue }
                if ($name -eq $Config.call_contact_name -and ($preview -match "\bYou:\s*")) { continue }
                $reply = Extract-ReplyMessage -Preview $preview -Name $name
                if (Test-ValidAckReply -ReplyText $reply -Keywords $Config.reply_keywords) {
                    return [PSCustomObject]@{ Received = $true; Cancelled = $false; Detail = "$name -> '$reply'" }
                }
            }
        }
        return [PSCustomObject]@{ Received = $false; Cancelled = $false; Detail = "" }
    } finally {
        $State.pending_reply = $null
        Save-AppState -Paths $Paths -State $State
    }
}

function Start-GuardedVoiceCall {
    param(
        [Parameter(Mandatory)][string]$TargetPhone,
        [Parameter(Mandatory)]$Config,
        [Parameter(Mandatory)]$Paths,
        [Parameter(Mandatory)]$State,
        $StopEvent = $null
    )
    $guard = [PSCustomObject]@{ Active = $false; OriginalMute = $false; Endpoints = @(); Error = "" }
    $hangupConfirmed = $false
    $callStarted = $false

    try {
        if ([bool]$Config.call_safety.mute_mic_before_call) {
            $bothRoles = [bool]$Config.call_safety.mute_both_audio_roles
            $guard = Enter-MicMuteGuard -Paths $Paths -State $State -BothRoles $bothRoles
        }

        try {
            Start-Process "whatsapp://send?phone=$TargetPhone" | Out-Null
        } catch {
            Write-AppLog -Paths $Paths -Level "ERROR" -Message "Failed to open WhatsApp chat for call: $($_.Exception.Message)"
            return [PSCustomObject]@{ Placed = $false; HangupConfirmed = $false }
        }

        if (Wait-Interruptible -Milliseconds 2000 -StopEvent $StopEvent) {
            return [PSCustomObject]@{ Placed = $false; HangupConfirmed = $false; Cancelled = $true }
        }

        $callBtn = Invoke-WhatsAppButtonAny -ButtonNames @("Voice call", "Audio call") -WaitSeconds 15 -StopEvent $StopEvent
        if ($callBtn.Clicked) {
            $callStarted = $true
            $State.total_calls_placed = [int]$State.total_calls_placed + 1
            Save-AppState -Paths $Paths -State $State
            Write-AppLog -Paths $Paths -Level "INFO" -Message "WhatsApp Voice Call started to $(Mask-PhoneNumber $TargetPhone) (Video OFF, Mic MUTED=$($guard.Active), hold=$($Config.timing.call_hold_seconds)s)"
            Write-AppEvent -Paths $Paths -Type "CALL_PLACED" -Detail "Voice call placed (mic muted=$($guard.Active), hold=$($Config.timing.call_hold_seconds)s)"

            $null = Wait-Interruptible -Milliseconds ([int]$Config.timing.call_hold_seconds * 1000) -StopEvent $StopEvent

            if ([bool]$Config.call_safety.attempt_hangup_before_unmute) {
                $endBtn = Invoke-WhatsAppButtonAny -ButtonNames @("End call", "Hang up", "Leave call", "Disconnect") -WaitSeconds 6
                if ($endBtn.Clicked) {
                    $hangupConfirmed = $true
                    Write-AppLog -Paths $Paths -Level "INFO" -Message "WhatsApp Voice Call ended automatically ('$($endBtn.MatchedName)')."
                    Write-AppEvent -Paths $Paths -Type "CALL_ENDED" -Detail "Ended via '$($endBtn.MatchedName)'"
                } else {
                    Write-AppLog -Paths $Paths -Level "WARN" -Message "Could not confirm call hang-up button in WhatsApp Desktop."
                    if ($Config.notifications.desktop_fallback_enabled -and $Config.call_safety.keep_mic_muted_if_hangup_fails) {
                        Show-DesktopNotification -Title "BatteryPulse — Mic Kept Muted" -Message "Could not confirm WhatsApp call ended. Your laptop mic remains muted for privacy." -Icon "Warning" -PlaySound $Config.notifications.sound_enabled | Out-Null
                    }
                }
            } else {
                $hangupConfirmed = $true
            }
        } else {
            Write-AppLog -Paths $Paths -Level "ERROR" -Message "Could not find/click 'Voice call' button in WhatsApp Desktop."
            Write-AppEvent -Paths $Paths -Type "ERROR" -Level "ERROR" -Detail "Voice call button not found in WhatsApp Desktop."
            $hangupConfirmed = $true
        }
    } finally {
        $keepMuted = ($callStarted -and -not $hangupConfirmed -and [bool]$Config.call_safety.keep_mic_muted_if_hangup_fails)
        Exit-MicMuteGuard -Paths $Paths -State $State -Guard $guard -KeepMutedForSafety $keepMuted | Out-Null
    }

    return [PSCustomObject]@{ Placed = $callStarted; HangupConfirmed = $hangupConfirmed }
}
