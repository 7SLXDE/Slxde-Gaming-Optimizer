# =====================================================
# SimpleGamingTweaks.ps1
# Beginner-friendly Orbit Tune controls added in v0.23.3.45.
# Technical implementation stays behind clear one-click actions.
# =====================================================

function Get-OrbitSimpleBackupDir {
    $dir = Join-Path $env:ProgramData 'Orbit Tune\Backups\SimpleTweaks'
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    return $dir
}

function Backup-OrbitSimpleRegValue {
    param([Parameter(Mandatory)][string]$FileName,[Parameter(Mandatory)][string]$Path,[Parameter(Mandatory)][string]$Name)
    $file = Join-Path (Get-OrbitSimpleBackupDir) $FileName
    if (Test-Path -LiteralPath $file) { return $file }
    $key = Get-Item -LiteralPath $Path -ErrorAction SilentlyContinue
    $exists = $key -and ($key.GetValueNames() -contains $Name)
    [pscustomobject]@{
        Path=$Path; Name=$Name; Exists=[bool]$exists
        Value=if($exists){$key.GetValue($Name)}else{$null}
        Kind=if($exists){[string]$key.GetValueKind($Name)}else{'DWord'}
    } | ConvertTo-Json | Set-Content -LiteralPath $file -Encoding UTF8
    return $file
}

function Restore-OrbitSimpleRegValue {
    param([Parameter(Mandatory)][string]$FileName)
    $file = Join-Path (Get-OrbitSimpleBackupDir) $FileName
    if (!(Test-Path -LiteralPath $file)) { return $false }
    $item = Get-Content -LiteralPath $file -Raw | ConvertFrom-Json
    if ($item.Exists) {
        if (!(Test-Path -LiteralPath $item.Path)) { New-Item -Path $item.Path -Force | Out-Null }
        $kind = if ($item.Kind -eq 'String') {'String'} elseif ($item.Kind -eq 'QWord') {'QWord'} else {'DWord'}
        New-ItemProperty -Path $item.Path -Name $item.Name -Value $item.Value -PropertyType $kind -Force | Out-Null
    } else {
        Remove-ItemProperty -Path $item.Path -Name $item.Name -ErrorAction SilentlyContinue
    }
    Remove-Item -LiteralPath $file -Force -ErrorAction SilentlyContinue
    return $true
}

function Invoke-OrbitCheckedPowerCfg {
    param([string[]]$Arguments)
    $result = (& powercfg @Arguments 2>&1 | Out-String)
    if ($LASTEXITCODE -ne 0) { throw "Windows could not update the power setting: $result" }
    return $result
}

function Get-OrbitCpuBoostAcValue {
    param([Parameter(Mandatory)][string]$Scheme)
    $query = Invoke-OrbitCheckedPowerCfg -Arguments @('/QH', $Scheme, 'SUB_PROCESSOR', 'PERFBOOSTMODE')
    # AC and DC indices are the final two hexadecimal values, independent of display language.
    $indices = [regex]::Matches($query, '0x([0-9a-fA-F]+)')
    if ($indices.Count -lt 2) { throw 'Windows did not report the current CPU boost setting.' }
    return [Convert]::ToInt32($indices[$indices.Count-2].Groups[1].Value,16)
}

function Move-OrbitLegacyCpuBoostBackup {
    param([Parameter(Mandatory)][string]$File)
    if (!(Test-Path -LiteralPath $File)) { return }
    $dir = Split-Path -Parent $File
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $legacy = Join-Path $dir "cpu-boost-mode-legacy-$stamp.json"
    Move-Item -LiteralPath $File -Destination $legacy -Force -ErrorAction Stop
}

function Test-OrbitCpuBoostLaptop {
    # Reuse Orbit's existing chassis/battery detection when available, but keep
    # this feature self-contained in case the module is loaded independently.
    if (Get-Command Test-IsLaptop -ErrorAction SilentlyContinue) {
        try { return [bool](Test-IsLaptop) } catch { }
    }

    try {
        $enclosures = @(Get-CimInstance -ClassName Win32_SystemEnclosure -ErrorAction SilentlyContinue)
        foreach ($enclosure in $enclosures) {
            foreach ($type in @($enclosure.ChassisTypes)) {
                if ([int]$type -in @(8,9,10,14,30,31,32)) { return $true }
            }
        }
        if (Get-CimInstance -ClassName Win32_Battery -ErrorAction SilentlyContinue) { return $true }
    } catch { }

    return $false
}

function Get-OrbitCpuBoostTarget {
    # Windows PERFBOOSTMODE: 2 = Aggressive, 4 = Efficient Aggressive.
    # Desktops favour maximum boost response; laptops keep responsive boosting
    # while using the efficiency-aware policy to reduce needless heat/power.
    if (Test-OrbitCpuBoostLaptop) {
        return [pscustomobject]@{ Value = 4; Name = 'Efficient Aggressive'; Device = 'laptop' }
    }
    return [pscustomobject]@{ Value = 2; Name = 'Aggressive'; Device = 'desktop' }
}

function Enable-GuiCpuBoostMode {
    try {
        $scheme = Invoke-OrbitCheckedPowerCfg -Arguments @('/GETACTIVESCHEME')
        if ($scheme -notmatch '([0-9a-fA-F-]{36})') { throw 'Windows did not report an active power plan.' }
        $guid = $Matches[1]
        $backupFile = Join-Path (Get-OrbitSimpleBackupDir) 'cpu-boost-mode.json'
        $needFreshBackup = $true

        if (Test-Path -LiteralPath $backupFile) {
            try {
                $saved = Get-Content -LiteralPath $backupFile -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
                if ($saved.Scheme -and $null -ne $saved.AC) {
                    if ($saved.Scheme -ne $guid) { throw 'Restore CPU Boost Mode before applying it to a different power plan.' }
                    $needFreshBackup = $false
                } else {
                    Move-OrbitLegacyCpuBoostBackup -File $backupFile
                }
            } catch {
                if ($_.Exception.Message -like 'Restore CPU Boost Mode before*') { throw }
                # Old builds could leave an unreadable/incomplete backup. Preserve it, then self-heal.
                if (Test-Path -LiteralPath $backupFile) { Move-OrbitLegacyCpuBoostBackup -File $backupFile }
            }
        }

        if ($needFreshBackup) {
            $ac = Get-OrbitCpuBoostAcValue -Scheme $guid
            [pscustomobject]@{ Scheme=$guid; AC=$ac; Captured=(Get-Date).ToString('o') } |
                ConvertTo-Json | Set-Content -LiteralPath $backupFile -Encoding UTF8 -ErrorAction Stop
        }

        $target = Get-OrbitCpuBoostTarget
        Invoke-OrbitCheckedPowerCfg -Arguments @('/SETACVALUEINDEX',$guid,'SUB_PROCESSOR','PERFBOOSTMODE',([string][int]$target.Value)) | Out-Null
        Invoke-OrbitCheckedPowerCfg -Arguments @('/S',$guid) | Out-Null
        return "CPU Boost Mode enabled using $($target.Name) for this $($target.Device) while plugged in. Battery settings are unchanged."
    } catch { return "ERROR: $($_.Exception.Message)" }
}

function Restore-GuiCpuBoostMode {
    try {
        $file = Join-Path (Get-OrbitSimpleBackupDir) 'cpu-boost-mode.json'
        if (!(Test-Path -LiteralPath $file)) { return 'CPU Boost Mode is already off.' }

        try {
            $b = Get-Content -LiteralPath $file -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
        } catch {
            Move-OrbitLegacyCpuBoostBackup -File $file
            return 'CPU Boost Mode was reset in Orbit. An old unreadable backup was preserved and Windows was left unchanged.'
        }

        if (!$b.Scheme -or $null -eq $b.AC) {
            Move-OrbitLegacyCpuBoostBackup -File $file
            return 'CPU Boost Mode was reset in Orbit. An old incomplete backup was preserved and Windows was left unchanged.'
        }

        Invoke-OrbitCheckedPowerCfg -Arguments @('/SETACVALUEINDEX',$b.Scheme,'SUB_PROCESSOR','PERFBOOSTMODE',([string][int]$b.AC)) | Out-Null
        $active = Invoke-OrbitCheckedPowerCfg -Arguments @('/GETACTIVESCHEME')
        if ($active -match [regex]::Escape($b.Scheme)) { Invoke-OrbitCheckedPowerCfg -Arguments @('/S',$b.Scheme) | Out-Null }
        Remove-Item -LiteralPath $file -Force -ErrorAction Stop
        return 'CPU Boost Mode restored. Your current power-plan selection and battery settings were retained.'
    } catch { return "ERROR: $($_.Exception.Message)" }
}

function Enable-GuiProgramScheduling {
    try {
        $path='HKLM:\SYSTEM\CurrentControlSet\Control\PriorityControl'
        Backup-OrbitSimpleRegValue -FileName 'program-scheduling.json' -Path $path -Name 'Win32PrioritySeparation' | Out-Null
        if (!(Test-Path $path)) { New-Item $path -Force | Out-Null }
        # 0x26 is Windows' normal foreground/program scheduling profile.
        New-ItemProperty -Path $path -Name 'Win32PrioritySeparation' -Value 0x26 -PropertyType DWord -Force | Out-Null
        return 'Windows is set to favour foreground programs such as games. Restart recommended.'
    } catch { return "Failed - $($_.Exception.Message)" }
}

function Restore-GuiProgramScheduling {
    if (Restore-OrbitSimpleRegValue -FileName 'program-scheduling.json') { return 'Processor scheduling restored to its saved value. Restart recommended.' }
    return 'No processor-scheduling backup was found.'
}

function Disable-GuiDeliveryPeerSharing {
    try {
        $path='HKLM:\SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization'
        Backup-OrbitSimpleRegValue -FileName 'delivery-peer-sharing.json' -Path $path -Name 'DODownloadMode' | Out-Null
        if (!(Test-Path $path)) { New-Item $path -Force | Out-Null }
        New-ItemProperty -Path $path -Name 'DODownloadMode' -Value 0 -PropertyType DWord -Force | Out-Null
        return 'Windows Update peer sharing is off. Windows Update still works normally and downloads directly from Microsoft.'
    } catch { return "Failed - $($_.Exception.Message)" }
}

function Restore-GuiDeliveryPeerSharing {
    if (Restore-OrbitSimpleRegValue -FileName 'delivery-peer-sharing.json') { return 'Delivery Optimisation peer-sharing policy restored to its saved value.' }
    return 'No Delivery Optimisation backup was found.'
}

function Get-GuiSimpleDisplayCheck {
    try {
        $gpu = Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue |
            Where-Object { $_.CurrentRefreshRate -gt 0 } | Sort-Object CurrentRefreshRate -Descending | Select-Object -First 1
        if (!$gpu) { return 'Display check could not read the active refresh rate. Open Advanced display to verify it.' }
        $refresh = "$($gpu.CurrentRefreshRate) Hz"
        $resolution = if ($gpu.CurrentHorizontalResolution -and $gpu.CurrentVerticalResolution) { "$($gpu.CurrentHorizontalResolution) × $($gpu.CurrentVerticalResolution)" } else { 'Unknown' }
        $rebar = Get-OrbitResizableBarStatus
        return "Gaming display check`n`nActive display: $resolution at $refresh`n`n$rebar`n`nFor FreeSync/G-SYNC, Orbit leaves the driver setting alone because the GPU control panel is the reliable source of truth."
    } catch { return "Failed - $($_.Exception.Message)" }
}

function Get-GuiSimpleDriverCheck {
    try {
        $lines = New-Object System.Collections.Generic.List[string]
        foreach ($gpu in @(Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue | Where-Object Name)) {
            $lines.Add("$($gpu.Name): driver $($gpu.DriverVersion)")
        }
        $cpu = Get-CimInstance Win32_Processor -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($cpu) { $lines.Add("CPU: $($cpu.Name)") }
        return "Installed gaming drivers`n`n$($lines -join "`n")`n`nUse NVIDIA App, AMD Software, Intel Driver & Support Assistant or your motherboard/laptop support app to install current drivers. Orbit does not install unverified driver packages."
    } catch { return "Failed - $($_.Exception.Message)" }
}

function Get-GuiVirtualizationSimpleStatus {
    try {
        $features = @('Microsoft-Hyper-V-All','VirtualMachinePlatform','Microsoft-Windows-Subsystem-Linux')
        $enabled = New-Object System.Collections.Generic.List[string]
        foreach ($name in $features) {
            $f = Get-WindowsOptionalFeature -Online -FeatureName $name -ErrorAction SilentlyContinue
            if ($f -and $f.State -eq 'Enabled') { $enabled.Add($name) }
        }
        if ($enabled.Count -eq 0) { return 'Virtualisation features checked: Hyper-V, Virtual Machine Platform and WSL are not enabled.' }
        return "Virtualisation features are active.`n`nOnly disable them if you do not use WSL, virtual machines, Docker or emulators. Orbit keeps this optional because disabling them can break apps that rely on them."
    } catch { return 'Virtualisation status could not be checked on this Windows edition.' }
}

function Open-GuiAudioEnhancements {
    try { Start-Process 'ms-settings:sound'; return 'Opened Sound settings. Select your headset or microphone, then set Audio enhancements to Off if you are troubleshooting processing or distortion.' }
    catch { return "Failed - $($_.Exception.Message)" }
}

function Get-GuiAppUpdates {
    try {
        $winget = Get-Command winget.exe -ErrorAction SilentlyContinue
        if (!$winget) { return 'Windows Package Manager (winget) is not installed on this PC.' }
        $out = (& $winget.Source upgrade --accept-source-agreements --disable-interactivity 2>&1 | Out-String).Trim()
        if ([string]::IsNullOrWhiteSpace($out)) { return 'No app updates were reported.' }
        return "Available app updates`n`n$out`n`nOrbit only checks here; it does not update everything automatically."
    } catch { return "Failed - $($_.Exception.Message)" }
}
