# src/Notifiers.ps1 — Multi-channel zero-dependency alert dispatcher (Discord, Telegram, Custom Webhook / ntfy.sh / Slack / Home Assistant)

function Enable-Tls12 {
    try {
        [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor [System.Net.SecurityProtocolType]::Tls12
    } catch {}
}

function Send-DiscordWebhook {
    param(
        [Parameter(Mandatory)][string]$WebhookUrl,
        [Parameter(Mandatory)][ValidateSet("LOW", "HIGH", "CRITICAL")][string]$Kind,
        [Parameter(Mandatory)][int]$BatteryPct,
        [Parameter(Mandatory)][string]$MessageText,
        [string]$DeviceName = $env:COMPUTERNAME,
        [switch]$DryRun
    )
    if ([string]::IsNullOrWhiteSpace($WebhookUrl)) {
        return [PSCustomObject]@{ Channel = "Discord"; Skipped = $true; Success = $false; Error = "" }
    }
    $color = switch ($Kind) {
        "CRITICAL" { 14427686 } # #DC2626
        "LOW"      { 14251782 } # #D97706
        "HIGH"     { 1483594 }  # #16A34A
    }
    $payload = @{
        username = "BatteryPulse"
        embeds   = @(
            @{
                title       = "Battery $Kind — $BatteryPct% ($DeviceName)"
                description = $MessageText
                color       = $color
                timestamp   = (Get-Date).ToUniversalTime().ToString("o")
                footer      = @{ text = "BatteryPulse v$($script:AppVersion)" }
            }
        )
    } | ConvertTo-Json -Depth 6

    if ($DryRun) {
        return [PSCustomObject]@{ Channel = "Discord"; Skipped = $false; Success = $true; DryRun = $true; Payload = $payload; Error = "" }
    }

    try {
        Enable-Tls12
        $null = Invoke-RestMethod -Uri $WebhookUrl -Method Post -ContentType "application/json; charset=utf-8" -Body ([System.Text.Encoding]::UTF8.GetBytes($payload)) -TimeoutSec 10
        return [PSCustomObject]@{ Channel = "Discord"; Skipped = $false; Success = $true; DryRun = $false; Error = "" }
    } catch {
        return [PSCustomObject]@{ Channel = "Discord"; Skipped = $false; Success = $false; DryRun = $false; Error = $_.Exception.Message }
    }
}

function Send-TelegramAlert {
    param(
        [Parameter(Mandatory)][string]$BotToken,
        [Parameter(Mandatory)][string]$ChatId,
        [Parameter(Mandatory)][string]$MessageText,
        [switch]$DryRun
    )
    if ([string]::IsNullOrWhiteSpace($BotToken) -or [string]::IsNullOrWhiteSpace($ChatId)) {
        return [PSCustomObject]@{ Channel = "Telegram"; Skipped = $true; Success = $false; Error = "" }
    }
    $payload = @{
        chat_id = $ChatId
        text    = $MessageText
    } | ConvertTo-Json -Depth 4

    if ($DryRun) {
        return [PSCustomObject]@{ Channel = "Telegram"; Skipped = $false; Success = $true; DryRun = $true; Payload = $payload; Error = "" }
    }

    try {
        Enable-Tls12
        $uri = "https://api.telegram.org/bot$BotToken/sendMessage"
        $null = Invoke-RestMethod -Uri $uri -Method Post -ContentType "application/json; charset=utf-8" -Body ([System.Text.Encoding]::UTF8.GetBytes($payload)) -TimeoutSec 10
        return [PSCustomObject]@{ Channel = "Telegram"; Skipped = $false; Success = $true; DryRun = $false; Error = "" }
    } catch {
        return [PSCustomObject]@{ Channel = "Telegram"; Skipped = $false; Success = $false; DryRun = $false; Error = (Mask-TextSecrets $_.Exception.Message) }
    }
}

function Send-CustomWebhookAlert {
    param(
        [Parameter(Mandatory)][string]$WebhookUrl,
        [Parameter(Mandatory)][ValidateSet("LOW", "HIGH", "CRITICAL")][string]$Kind,
        [Parameter(Mandatory)][int]$BatteryPct,
        [Parameter(Mandatory)][bool]$Charging,
        [Parameter(Mandatory)][string]$MessageText,
        [string]$DeviceName = $env:COMPUTERNAME,
        [string]$EtaText = "",
        [switch]$DryRun
    )
    if ([string]::IsNullOrWhiteSpace($WebhookUrl)) {
        return [PSCustomObject]@{ Channel = "Webhook"; Skipped = $true; Success = $false; Error = "" }
    }
    $payload = @{
        source    = "BatteryPulse"
        version   = $script:AppVersion
        event     = "battery_alert"
        kind      = $Kind
        percent   = $BatteryPct
        charging  = $Charging
        eta       = $EtaText
        device    = $DeviceName
        message   = $MessageText
        timestamp = (Get-Date).ToUniversalTime().ToString("o")
    } | ConvertTo-Json -Depth 5

    if ($DryRun) {
        return [PSCustomObject]@{ Channel = "Webhook"; Skipped = $false; Success = $true; DryRun = $true; Payload = $payload; Error = "" }
    }

    try {
        Enable-Tls12
        $null = Invoke-RestMethod -Uri $WebhookUrl -Method Post -ContentType "application/json; charset=utf-8" -Body ([System.Text.Encoding]::UTF8.GetBytes($payload)) -TimeoutSec 10
        return [PSCustomObject]@{ Channel = "Webhook"; Skipped = $false; Success = $true; DryRun = $false; Error = "" }
    } catch {
        return [PSCustomObject]@{ Channel = "Webhook"; Skipped = $false; Success = $false; DryRun = $false; Error = $_.Exception.Message }
    }
}

function Invoke-ExternalChannels {
    param(
        [Parameter(Mandatory)][ValidateSet("LOW", "HIGH", "CRITICAL")][string]$Kind,
        [Parameter(Mandatory)][int]$BatteryPct,
        [Parameter(Mandatory)][bool]$Charging,
        [Parameter(Mandatory)][string]$MessageText,
        [Parameter(Mandatory)]$Config,
        [Parameter(Mandatory)]$Paths,
        [string]$EtaText = "",
        [switch]$DryRun
    )
    $results = New-Object System.Collections.Generic.List[object]

    $dUrl = [string]$Config.channels.discord_webhook_url
    if (-not [string]::IsNullOrWhiteSpace($dUrl)) {
        $r = Send-DiscordWebhook -WebhookUrl $dUrl -Kind $Kind -BatteryPct $BatteryPct -MessageText $MessageText -DryRun:$DryRun
        $results.Add($r)
        if ($r.Success) {
            Write-AppLog -Paths $Paths -Level "INFO" -Message "Discord alert dispatched (DryRun=$DryRun)."
        } else {
            Write-AppLog -Paths $Paths -Level "ERROR" -Message "Discord dispatch failed: $($r.Error)"
        }
    }

    $tTok = [string]$Config.channels.telegram_bot_token
    $tCid = [string]$Config.channels.telegram_chat_id
    if (-not [string]::IsNullOrWhiteSpace($tTok) -and -not [string]::IsNullOrWhiteSpace($tCid)) {
        $r = Send-TelegramAlert -BotToken $tTok -ChatId $tCid -MessageText $MessageText -DryRun:$DryRun
        $results.Add($r)
        if ($r.Success) {
            Write-AppLog -Paths $Paths -Level "INFO" -Message "Telegram alert dispatched (DryRun=$DryRun)."
        } else {
            Write-AppLog -Paths $Paths -Level "ERROR" -Message "Telegram dispatch failed: $($r.Error)"
        }
    }

    $wUrl = [string]$Config.channels.custom_webhook_url
    if (-not [string]::IsNullOrWhiteSpace($wUrl)) {
        $r = Send-CustomWebhookAlert -WebhookUrl $wUrl -Kind $Kind -BatteryPct $BatteryPct -Charging $Charging -MessageText $MessageText -EtaText $EtaText -DryRun:$DryRun
        $results.Add($r)
        if ($r.Success) {
            Write-AppLog -Paths $Paths -Level "INFO" -Message "Custom webhook alert dispatched (DryRun=$DryRun)."
        } else {
            Write-AppLog -Paths $Paths -Level "ERROR" -Message "Custom webhook dispatch failed: $($r.Error)"
        }
    }

    if ($results.Count -eq 0) { return @() }
    return $results.ToArray()
}
