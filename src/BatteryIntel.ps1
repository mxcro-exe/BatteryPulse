# src/BatteryIntel.ps1 — Rolling battery telemetry, charge/discharge rate regression, predictive ETA & longevity score

function Get-BatteryTelemetrySamples {
    param(
        [Parameter(Mandatory)]$Paths,
        [int]$MaxSamples = 288
    )
    if (-not (Test-Path $Paths.TelemetryPath)) { return @() }
    $items = New-Object System.Collections.Generic.List[object]
    try {
        $lines = [System.IO.File]::ReadAllLines($Paths.TelemetryPath, [System.Text.Encoding]::UTF8)
        foreach ($line in $lines) {
            if ([string]::IsNullOrWhiteSpace($line)) { continue }
            try {
                $obj = $line | ConvertFrom-Json
                $ts = [datetime]::Parse([string]$obj.ts).ToLocalTime()
                $items.Add([PSCustomObject]@{
                    Time     = $ts
                    TimeUtc  = $ts.ToUniversalTime()
                    Percent  = [int]$obj.pct
                    Charging = [bool]$obj.chg
                })
            } catch {}
        }
    } catch {}
    if ($items.Count -eq 0) { return @() }
    if ($items.Count -gt $MaxSamples) {
        return @($items | Select-Object -Last $MaxSamples)
    }
    return $items.ToArray()
}

function Record-BatterySample {
    param(
        [Parameter(Mandatory)]$Paths,
        [Parameter(Mandatory)]$Snapshot,
        [int]$MaxSamples = 288,
        [int]$MinIntervalSeconds = 120
    )
    if (-not $Snapshot.HasBattery) { return $false }
    try {
        $existing = @(Get-BatteryTelemetrySamples -Paths $Paths -MaxSamples $MaxSamples)
        $nowUtc = (Get-Date).ToUniversalTime()
        if ($existing.Count -gt 0 -and $MinIntervalSeconds -gt 0) {
            $last = $existing[$existing.Count - 1]
            $elapsed = ($nowUtc - $last.TimeUtc).TotalSeconds
            $stateChanged = ($last.Charging -ne $Snapshot.Charging) -or ([Math]::Abs($last.Percent - $Snapshot.Percent) -ge 2)
            if ($elapsed -lt $MinIntervalSeconds -and -not $stateChanged) {
                return $false
            }
        }
        $entry = [PSCustomObject]@{
            ts  = $nowUtc.ToString("o")
            pct = [int]$Snapshot.Percent
            chg = [bool]$Snapshot.Charging
        }
        Invoke-WithNamedLock -Name $script:LogMutexName -Action {
            $json = $entry | ConvertTo-Json -Compress
            $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
            [System.IO.File]::AppendAllText($Paths.TelemetryPath, $json + [Environment]::NewLine, $utf8NoBom)
            if ($existing.Count -ge $MaxSamples) {
                $lines = [System.IO.File]::ReadAllLines($Paths.TelemetryPath, [System.Text.Encoding]::UTF8)
                if ($lines.Count -gt $MaxSamples) {
                    $keep = $lines | Select-Object -Last $MaxSamples
                    Write-Utf8FileAtomic -Path $Paths.TelemetryPath -Content ($keep -join [Environment]::NewLine)
                }
            }
        } | Out-Null
        return $true
    } catch {
        return $false
    }
}

function Format-DurationCompact {
    param([double]$Minutes)
    if ($Minutes -le 0 -or [double]::IsNaN($Minutes) -or [double]::IsInfinity($Minutes)) { return "—" }
    $totalMin = [int][Math]::Round($Minutes)
    if ($totalMin -lt 1) { return "<1m" }
    if ($totalMin -lt 60) { return "${totalMin}m" }
    $h = [int][Math]::Floor($totalMin / 60)
    $m = $totalMin % 60
    if ($m -eq 0) { return "${h}h" }
    return "${h}h ${m}m"
}

function Get-BatteryInsights {
    param(
        [Parameter(Mandatory)]$Snapshot,
        [Parameter(Mandatory)]$Config,
        [array]$Samples = @(),
        $HealthReport = $null
    )
    $low  = [int]$Config.thresholds.low
    $high = [int]$Config.thresholds.high
    $curPct = [int]$Snapshot.Percent
    $curChg = [bool]$Snapshot.Charging

    # Filter recent contiguous segment matching current charging state
    $sameState = New-Object System.Collections.Generic.List[object]
    $list = @($Samples)
    for ($i = $list.Count - 1; $i -ge 0; $i--) {
        if ([bool]$list[$i].Charging -eq $curChg) {
            $sameState.Insert(0, $list[$i])
        } else {
            break
        }
    }

    $ratePerHour = $null
    $rateText = "Calibrating..."
    $targetEtaText = $Snapshot.EtaText

    if ($sameState.Count -ge 2) {
        $first = $sameState[0]
        $last  = $sameState[$sameState.Count - 1]
        $hours = ($last.TimeUtc - $first.TimeUtc).TotalHours
        $delta = [double]($last.Percent - $first.Percent)
        if ($hours -ge 0.05 -and [Math]::Abs($delta) -ge 1.0) {
            $ratePerHour = [Math]::Round($delta / $hours, 1)
            $sign = if ($ratePerHour -gt 0) { "+" } else { "" }
            $rateText = "${sign}${ratePerHour}%/hr"

            if ($curChg -and $ratePerHour -gt 0.5 -and $curPct -lt $high) {
                $minsToHigh = (($high - $curPct) / $ratePerHour) * 60.0
                $targetEtaText = "~$(Format-DurationCompact $minsToHigh) to ${high}%"
            } elseif (-not $curChg -and $ratePerHour -lt -0.5 -and $curPct -gt $low) {
                $minsToLow = (($curPct - $low) / [Math]::Abs($ratePerHour)) * 60.0
                $targetEtaText = "~$(Format-DurationCompact $minsToLow) to ${low}%"
            }
        }
    } elseif ($Snapshot.LifeRemainingSec -gt 0 -and -not $curChg) {
        $targetEtaText = $Snapshot.EtaText
    }

    # Longevity Score (0-100): rewards staying inside healthy window + low wear
    $score = 100
    if ($list.Count -gt 0) {
        $highStress = @($list | Where-Object { $_.Charging -and $_.Percent -gt [Math]::Max(85, $high) }).Count
        $lowStress  = @($list | Where-Object { (-not $_.Charging) -and $_.Percent -lt [Math]::Min(15, $low) }).Count
        $stressPenalty = [Math]::Min(25, [int][Math]::Round((($highStress + ($lowStress * 1.5)) / [double]$list.Count) * 40))
        $score -= $stressPenalty
    }
    if ($null -ne $HealthReport -and $HealthReport.Available -and $null -ne $HealthReport.WearPercent) {
        $wearPenalty = [Math]::Min(40, [int][Math]::Round([double]$HealthReport.WearPercent * 0.8))
        $score -= $wearPenalty
    }
    $score = [Math]::Max(0, [Math]::Min(100, $score))
    $grade = if ($score -ge 90) { "Excellent" } elseif ($score -ge 75) { "Good" } elseif ($score -ge 55) { "Fair" } else { "Needs Care" }

    return [PSCustomObject]@{
        SampleCount    = $list.Count
        RatePerHour    = $ratePerHour
        RateText       = $rateText
        TargetEtaText  = $targetEtaText
        LongevityScore = $score
        LongevityGrade = $grade
    }
}
