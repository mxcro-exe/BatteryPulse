# src/AudioControl.ps1 — Dual-role Windows CoreAudio COM Mic-Guard (eConsole + eCommunications) with crash recovery

if (-not ("MicControlV3" -as [type])) {
    Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;

public class MicEndpointSnapshot {
    public int Role { get; set; }
    public string DeviceId { get; set; }
    public bool WasMuted { get; set; }
}

public class MicControlV3 {
    [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")]
    private class MMDeviceEnumerator {}

    [Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IMMDeviceEnumerator {
        int NotImpl1();
        int GetDefaultAudioEndpoint(int dataFlow, int role, out IMMDevice ppDevice);
    }

    [Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IMMDevice {
        int Activate(ref Guid iid, int dwClsCtx, IntPtr pActivationParams, [MarshalAs(UnmanagedType.IUnknown)] out object ppInterface);
        int OpenPropertyStore(int stgmAccess, out IntPtr ppProperties);
        int GetId([MarshalAs(UnmanagedType.LPWStr)] out string ppstrId);
    }

    [Guid("5CDF2C82-841E-4546-9722-0CF74078229A"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IAudioEndpointVolume {
        int RegisterControlChangeNotify(IntPtr pNotify);
        int UnregisterControlChangeNotify(IntPtr pNotify);
        int GetChannelCount(out uint pnChannelCount);
        int SetMasterVolumeLevel(float fLevelDB, Guid pguidEventContext);
        int SetMasterVolumeLevelScalar(float fLevel, Guid pguidEventContext);
        int GetMasterVolumeLevel(out float pfLevelDB);
        int GetMasterVolumeLevelScalar(out float pfLevel);
        int SetChannelVolumeLevel(uint nChannel, float fLevelDB, Guid pguidEventContext);
        int SetChannelVolumeLevelScalar(uint nChannel, float fLevel, Guid pguidEventContext);
        int GetChannelVolumeLevel(uint nChannel, out float pfLevelDB);
        int GetChannelVolumeLevelScalar(uint nChannel, out float pfLevel);
        int SetMute([MarshalAs(UnmanagedType.Bool)] bool bMute, Guid pguidEventContext);
        int GetMute(out bool pbMute);
    }

    private static IAudioEndpointVolume GetEndpointVolume(int role, out string deviceId) {
        var enumerator = (IMMDeviceEnumerator)(new MMDeviceEnumerator());
        IMMDevice dev;
        // dataFlow: 1 = eCapture (microphone); role: 0 = eConsole, 2 = eCommunications
        Marshal.ThrowExceptionForHR(enumerator.GetDefaultAudioEndpoint(1, role, out dev));
        Marshal.ThrowExceptionForHR(dev.GetId(out deviceId));
        Guid iid = typeof(IAudioEndpointVolume).GUID;
        object obj;
        Marshal.ThrowExceptionForHR(dev.Activate(ref iid, 23, IntPtr.Zero, out obj));
        return (IAudioEndpointVolume)obj;
    }

    public static bool GetMicMute(int role) {
        string id;
        var vol = GetEndpointVolume(role, out id);
        bool muted;
        Marshal.ThrowExceptionForHR(vol.GetMute(out muted));
        return muted;
    }

    public static void SetMicMute(int role, bool mute) {
        string id;
        var vol = GetEndpointVolume(role, out id);
        Marshal.ThrowExceptionForHR(vol.SetMute(mute, Guid.Empty));
    }

    public static MicEndpointSnapshot[] MuteRoles(bool bothRoles) {
        var roles = bothRoles ? new[] { 0, 2 } : new[] { 0 };
        var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        var snaps = new List<MicEndpointSnapshot>();
        foreach (int role in roles) {
            try {
                string id;
                var vol = GetEndpointVolume(role, out id);
                if (!seen.Add(id)) continue;
                bool muted;
                Marshal.ThrowExceptionForHR(vol.GetMute(out muted));
                snaps.Add(new MicEndpointSnapshot { Role = role, DeviceId = id, WasMuted = muted });
            } catch {
                // Skip unavailable role (e.g., no separate communications mic)
            }
        }
        return snaps.ToArray();
    }

    public static void ApplyMuteToRoles(int[] roles, bool mute) {
        foreach (int role in roles) {
            try {
                SetMicMute(role, mute);
            } catch {
                // Ignore if device disappeared mid-call
            }
        }
    }
}
"@
}

function Get-MicMuteState {
    param([int]$Role = 0)
    try {
        $muted = [MicControlV3]::GetMicMute($Role)
        return [PSCustomObject]@{ Available = $true; Muted = [bool]$muted; Role = $Role; Error = "" }
    } catch {
        return [PSCustomObject]@{ Available = $false; Muted = $false; Role = $Role; Error = $_.Exception.Message }
    }
}

function Set-MicMuteState {
    param(
        [Parameter(Mandatory)][bool]$Mute,
        [int]$Role = 0,
        [bool]$BothRoles = $true
    )
    try {
        if ($BothRoles) {
            [MicControlV3]::ApplyMuteToRoles(@(0, 2), $Mute)
        } else {
            [MicControlV3]::SetMicMute($Role, $Mute)
        }
        return [PSCustomObject]@{ Success = $true; Muted = $Mute; Error = "" }
    } catch {
        return [PSCustomObject]@{ Success = $false; Muted = $false; Error = $_.Exception.Message }
    }
}

function Invoke-MicGuardRecover {
    param(
        [Parameter(Mandatory)]$Paths,
        [Parameter(Mandatory)]$State
    )
    # Do NOT auto-unmute if explicitly held for privacy after an unconfirmed hang-up!
    if ($State.mic_safety_hold) {
        Write-AppLog -Paths $Paths -Level "WARN" -Message "Mic safety hold is active — keeping microphone muted until you click 'Restore Mic' in the Dashboard."
        return $false
    }
    if (-not $State.mic_restore_pending) {
        return $false
    }
    $saved = @($State.mic_saved_endpoints | Where-Object { $null -ne $_ })
    $restoredCount = 0
    if ($saved.Count -gt 0) {
        foreach ($ep in $saved) {
            $r = Set-MicMuteState -Mute ([bool]$ep.was_muted) -Role ([int]$ep.role) -BothRoles $false
            if ($r.Success) { $restoredCount++ }
        }
    } else {
        $r = Set-MicMuteState -Mute ([bool]$State.mic_original_mute) -BothRoles $true
        if ($r.Success) { $restoredCount = 1 }
    }

    if ($restoredCount -gt 0) {
        $State.mic_restore_pending = $false
        $State.mic_saved_endpoints = @()
        Save-AppState -Paths $Paths -State $State
        Write-AppLog -Paths $Paths -Level "WARN" -Message "Recovered $restoredCount microphone endpoint(s) after interrupted session."
        Write-AppEvent -Paths $Paths -Type "MIC_RECOVERED" -Level "WARN" -Detail "Restored $restoredCount mic endpoint(s) after crash/forced stop."
        return $true
    }
    Write-AppLog -Paths $Paths -Level "ERROR" -Message "Failed to recover microphone mute state."
    return $false
}

function Enter-MicMuteGuard {
    param(
        [Parameter(Mandatory)]$Paths,
        [Parameter(Mandatory)]$State,
        [bool]$BothRoles = $true
    )
    try {
        $snaps = @([MicControlV3]::MuteRoles($BothRoles))
    } catch {
        Write-AppLog -Paths $Paths -Level "WARN" -Message "CoreAudio mic unavailable — cannot auto-mute: $($_.Exception.Message)"
        return [PSCustomObject]@{ Active = $false; OriginalMute = $false; Endpoints = @(); Error = $_.Exception.Message }
    }
    if ($snaps.Count -eq 0) {
        Write-AppLog -Paths $Paths -Level "WARN" -Message "No capture audio endpoints available for Mic-Guard."
        return [PSCustomObject]@{ Active = $false; OriginalMute = $false; Endpoints = @(); Error = "No capture endpoints found" }
    }

    $saved = @($snaps | ForEach-Object {
        [PSCustomObject]@{
            role      = [int]$_.Role
            device_id = [string]$_.DeviceId
            was_muted = [bool]$_.WasMuted
        }
    })

    # Persist intent BEFORE changing hardware state so any crash/kill recovers on next launch
    $State.mic_original_mute = [bool]$saved[0].was_muted
    $State.mic_saved_endpoints = $saved
    $State.mic_restore_pending = $true
    $State.mic_safety_hold = $false
    Save-AppState -Paths $Paths -State $State

    $rolesToMute = @($saved | ForEach-Object { [int]$_.role })
    [MicControlV3]::ApplyMuteToRoles($rolesToMute, $true)

    $roleText = ($rolesToMute | ForEach-Object { if ($_ -eq 2) { "Communications" } else { "Console" } }) -join "+"
    Write-AppLog -Paths $Paths -Level "INFO" -Message "Laptop microphone muted ($roleText, count=$($saved.Count), primary was: $($saved[0].was_muted))"
    Write-AppEvent -Paths $Paths -Type "MIC_MUTED" -Detail "Muted $roleText endpoint(s) (primary was=$($saved[0].was_muted))"
    return [PSCustomObject]@{ Active = $true; OriginalMute = [bool]$saved[0].was_muted; Endpoints = $saved; Error = "" }
}

function Exit-MicMuteGuard {
    param(
        [Parameter(Mandatory)]$Paths,
        [Parameter(Mandatory)]$State,
        [Parameter(Mandatory)]$Guard,
        [bool]$KeepMutedForSafety = $false
    )
    if (-not $Guard.Active) { return $false }
    if ($KeepMutedForSafety) {
        # Persist safety hold flag separately so restarting the monitor won't silently unmute a live call!
        $State.mic_safety_hold = $true
        Save-AppState -Paths $Paths -State $State
        Write-AppLog -Paths $Paths -Level "WARN" -Message "Safety hold: keeping laptop microphone MUTED because call hang-up could not be confirmed."
        Write-AppEvent -Paths $Paths -Type "MIC_SAFETY_HOLD" -Level "WARN" -Detail "Mic stayed muted because hang-up button was not found."
        return $false
    }
    $ok = $true
    foreach ($ep in @($Guard.Endpoints)) {
        $r = Set-MicMuteState -Mute ([bool]$ep.was_muted) -Role ([int]$ep.role) -BothRoles $false
        if (-not $r.Success) { $ok = $false }
    }
    if ($ok) {
        $State.mic_restore_pending = $false
        $State.mic_safety_hold = $false
        $State.mic_saved_endpoints = @()
        Save-AppState -Paths $Paths -State $State
        Write-AppLog -Paths $Paths -Level "INFO" -Message "Laptop microphone restored ($(@($Guard.Endpoints).Count) endpoint(s))."
        Write-AppEvent -Paths $Paths -Type "MIC_RESTORED" -Detail "Restored $(@($Guard.Endpoints).Count) mic endpoint(s)."
        return $true
    }
    Write-AppLog -Paths $Paths -Level "ERROR" -Message "Failed to restore one or more microphone endpoints."
    return $false
}

function Restore-MicFromSafetyHold {
    param(
        [Parameter(Mandatory)]$Paths,
        [Parameter(Mandatory)]$State
    )
    $saved = @($State.mic_saved_endpoints | Where-Object { $null -ne $_ })
    $ok = $false
    if ($saved.Count -gt 0) {
        $any = $false
        foreach ($ep in $saved) {
            $r = Set-MicMuteState -Mute ([bool]$ep.was_muted) -Role ([int]$ep.role) -BothRoles $false
            if ($r.Success) { $any = $true }
        }
        $ok = $any
    } else {
        $res = Set-MicMuteState -Mute ([bool]$State.mic_original_mute) -BothRoles $true
        $ok = $res.Success
    }
    if ($ok) {
        $State.mic_restore_pending = $false
        $State.mic_safety_hold = $false
        $State.mic_saved_endpoints = @()
        Save-AppState -Paths $Paths -State $State
        Write-AppLog -Paths $Paths -Level "INFO" -Message "User cleared microphone safety hold and restored mic endpoint(s)."
        Write-AppEvent -Paths $Paths -Type "MIC_RESTORED" -Detail "User cleared mic safety hold."
    }
    return $ok
}
