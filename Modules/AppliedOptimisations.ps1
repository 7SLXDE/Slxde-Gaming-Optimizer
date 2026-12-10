# =====================================================
# AppliedOptimisations.ps1
# Focused, reversible controls added in Orbit Tune 0.20.1.
# =====================================================

function Get-OrbitFastStartupBackupPath {
    $dir = Join-Path $env:ProgramData 'Orbit Tune\Backups'
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    return (Join-Path $dir 'fast-startup.json')
}

function Get-OrbitDiagTrackBackupPath {
    $dir = Join-Path $env:ProgramData 'Orbit Tune\Backups'
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    return (Join-Path $dir 'diagtrack-service.json')
}

function Disable-GuiDiagTrack {
    try {
        if (!(Assert-Admin)) { return 'Failed - run Orbit Tune as Administrator.' }
        $service = Get-Service -Name 'DiagTrack' -ErrorAction SilentlyContinue
        if (!$service) { return 'Failed - the Windows telemetry service was not found on this PC.' }

        $backupPath = Get-OrbitDiagTrackBackupPath
        if (!(Test-Path -LiteralPath $backupPath)) {
            $servicePath = 'HKLM:\SYSTEM\CurrentControlSet\Services\DiagTrack'
            $serviceKey = Get-Item -LiteralPath $servicePath -ErrorAction Stop
            $delayedExists = $serviceKey.GetValueNames() -contains 'DelayedAutoStart'
            [pscustomobject]@{
                Start = [int]$serviceKey.GetValue('Start')
                DelayedAutoStartExisted = [bool]$delayedExists
                DelayedAutoStart = if ($delayedExists) { [int]$serviceKey.GetValue('DelayedAutoStart') } else { $null }
                WasRunning = ($service.Status -eq [System.ServiceProcess.ServiceControllerStatus]::Running)
                Created = (Get-Date).ToString('o')
            } | ConvertTo-Json | Set-Content -LiteralPath $backupPath -Encoding UTF8
        }

        Stop-Service -Name 'DiagTrack' -Force -ErrorAction Stop
        Set-Service -Name 'DiagTrack' -StartupType Disabled -ErrorAction Stop

        $current = Get-Service -Name 'DiagTrack' -ErrorAction Stop
        $startValue = (Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Services\DiagTrack' -Name Start -ErrorAction Stop).Start
        if ($current.Status -ne [System.ServiceProcess.ServiceControllerStatus]::Stopped -or [int]$startValue -ne 4) {
            throw 'Windows did not leave DiagTrack stopped and disabled.'
        }

        return 'Windows telemetry service disabled. DiagTrack was stopped and its original startup and running state were saved for exact restoration. Windows Update remains enabled.'
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Restore-GuiDiagTrack {
    try {
        if (!(Assert-Admin)) { return 'Failed - run Orbit Tune as Administrator.' }
        $backupPath = Get-OrbitDiagTrackBackupPath
        if (!(Test-Path -LiteralPath $backupPath)) { return 'Failed - no saved DiagTrack service state exists yet.' }

        $saved = Get-Content -LiteralPath $backupPath -Raw | ConvertFrom-Json
        $startMode = switch ([int]$saved.Start) {
            2 { if ($saved.DelayedAutoStartExisted -and [int]$saved.DelayedAutoStart -eq 1) { 'delayed-auto' } else { 'auto' } }
            3 { 'demand' }
            4 { 'disabled' }
            default { throw "Unsupported saved DiagTrack startup value: $($saved.Start)" }
        }

        & sc.exe config DiagTrack start= $startMode | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "Windows could not restore the DiagTrack startup mode (sc.exe exit code $LASTEXITCODE)." }

        $servicePath = 'HKLM:\SYSTEM\CurrentControlSet\Services\DiagTrack'
        if ($saved.DelayedAutoStartExisted) {
            New-ItemProperty -LiteralPath $servicePath -Name DelayedAutoStart -Value ([int]$saved.DelayedAutoStart) -PropertyType DWord -Force | Out-Null
        }
        else {
            Remove-ItemProperty -LiteralPath $servicePath -Name DelayedAutoStart -ErrorAction SilentlyContinue
        }

        if ($saved.WasRunning -and [int]$saved.Start -ne 4) { Start-Service -Name 'DiagTrack' -ErrorAction Stop }
        else { Stop-Service -Name 'DiagTrack' -Force -ErrorAction SilentlyContinue }

        $restoredStart = (Get-ItemProperty -LiteralPath $servicePath -Name Start -ErrorAction Stop).Start
        if ([int]$restoredStart -ne [int]$saved.Start) { throw 'The saved DiagTrack startup mode was not restored.' }

        Remove-Item -LiteralPath $backupPath -Force
        return 'Windows telemetry service restored to the startup and running state saved before Orbit Tune changed it.'
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Get-GuiFastStartupStatus {
    try {
        $path = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power'
        $value = (Get-ItemProperty $path -Name HiberbootEnabled -ErrorAction SilentlyContinue).HiberbootEnabled
        if ($value -eq 0) { return 'Fast Startup is disabled. Windows performs a full shutdown.' }
        return 'Fast Startup is enabled. Windows uses a partial hibernation shutdown.'
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Disable-GuiFastStartup {
    try {
        if (!(Assert-Admin)) { return 'Failed - run Orbit Tune as Administrator.' }
        $path = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power'
        $backupPath = Get-OrbitFastStartupBackupPath
        if (!(Test-Path $backupPath)) {
            $key = Get-Item $path -ErrorAction Stop
            $exists = $key.GetValueNames() -contains 'HiberbootEnabled'
            [pscustomobject]@{
                Exists = [bool]$exists
                Value = if ($exists) { [int]$key.GetValue('HiberbootEnabled') } else { $null }
            } | ConvertTo-Json | Set-Content -LiteralPath $backupPath -Encoding UTF8
        }
        New-ItemProperty -Path $path -Name HiberbootEnabled -Value 0 -PropertyType DWord -Force | Out-Null
        return "Fast Startup disabled.`n`nWindows will perform a full shutdown, which can avoid stale driver state. Hibernate itself was not disabled. The previous value was saved for restoration."
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Restore-GuiFastStartup {
    try {
        if (!(Assert-Admin)) { return 'Failed - run Orbit Tune as Administrator.' }
        $backupPath = Get-OrbitFastStartupBackupPath
        if (!(Test-Path $backupPath)) { return 'Failed - no Fast Startup backup exists yet.' }
        $saved = Get-Content -LiteralPath $backupPath -Raw | ConvertFrom-Json
        $path = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power'
        if ($saved.Exists) {
            New-ItemProperty -Path $path -Name HiberbootEnabled -Value ([int]$saved.Value) -PropertyType DWord -Force | Out-Null
        }
        else {
            Remove-ItemProperty -Path $path -Name HiberbootEnabled -ErrorAction SilentlyContinue
        }
        Remove-Item -LiteralPath $backupPath -Force
        return 'Fast Startup was restored to the exact value saved before Orbit Tune changed it.'
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Get-OrbitGameQosPolicyName {
    param([Parameter(Mandatory)][string]$ExecutablePath)
    $normalised = [IO.Path]::GetFullPath($ExecutablePath).ToUpperInvariant()
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $bytes = [Text.Encoding]::UTF8.GetBytes($normalised)
        $hash = ([BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-', '').Substring(0, 12)
    }
    finally { $sha.Dispose() }
    return "Orbit Tune Game $hash"
}

function Get-GuiGameQosProfile {
    param([Parameter(Mandatory)][string]$ExecutablePath)
    try {
        if (!(Get-Command Get-NetQosPolicy -ErrorAction SilentlyContinue)) { return 'QoS policy support is not available on this Windows edition.' }
        $name = Get-OrbitGameQosPolicyName -ExecutablePath $ExecutablePath
        $policy = Get-NetQosPolicy -Name $name -ErrorAction SilentlyContinue
        if (!$policy) { return 'No Orbit Tune game-traffic policy is applied.' }
        return "Applied: DSCP $($policy.DSCPValue) for $($policy.AppPathNameMatchCondition)"
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Enable-GuiGameQosProfile {
    param([Parameter(Mandatory)][string]$ExecutablePath)
    try {
        if (!(Assert-Admin)) { return 'Failed - run Orbit Tune as Administrator.' }
        if (!(Test-Path -LiteralPath $ExecutablePath -PathType Leaf)) { return 'Failed - choose a valid game executable.' }
        if (!(Get-Command New-NetQosPolicy -ErrorAction SilentlyContinue)) { return 'Failed - Windows QoS policy support is not available.' }
        $name = Get-OrbitGameQosPolicyName -ExecutablePath $ExecutablePath
        Get-NetQosPolicy -Name $name -ErrorAction SilentlyContinue | Remove-NetQosPolicy -Confirm:$false -ErrorAction SilentlyContinue
        New-NetQosPolicy -Name $name -AppPathNameMatchCondition $ExecutablePath -IPProtocol Both -NetworkProfile All -DSCPAction 46 -ErrorAction Stop | Out-Null
        return "Game traffic policy applied.`n`nExecutable: $ExecutablePath`nDSCP marking: 46`nProtocols: TCP and UDP`n`nThis marks outbound traffic; priority improves only when the router or access point honours DSCP and the connection is under load. It cannot reduce ISP or game-server distance."
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Restore-GuiGameQosProfile {
    param([Parameter(Mandatory)][string]$ExecutablePath)
    try {
        if (!(Assert-Admin)) { return 'Failed - run Orbit Tune as Administrator.' }
        if (!(Get-Command Get-NetQosPolicy -ErrorAction SilentlyContinue)) { return 'Failed - Windows QoS policy support is not available.' }
        $name = Get-OrbitGameQosPolicyName -ExecutablePath $ExecutablePath
        $policy = Get-NetQosPolicy -Name $name -ErrorAction SilentlyContinue
        if (!$policy) { return 'No Orbit Tune game-traffic policy exists for this executable.' }
        $policy | Remove-NetQosPolicy -Confirm:$false -ErrorAction Stop
        return 'The Orbit Tune game-traffic policy was removed. Other Windows and administrator QoS policies were left unchanged.'
    }
    catch { return "Failed: $($_.Exception.Message)" }
}
