# =====================================================
# Restore.ps1
# Restore / undo gaming tweaks
# =====================================================

function Restore-RegistryDword {
    param(
        [string]$Path,
        [string]$Name,
        [int]$Value
    )

    if (!(Test-Path $Path)) {
        Confirm-OrbitRegKey -Path $Path
    }

    New-ItemProperty -Path $Path -Name $Name -Value $Value -PropertyType DWord -Force | Out-Null
}

function Restore-RegistryString {
    param(
        [string]$Path,
        [string]$Name,
        [string]$Value
    )

    if (!(Test-Path $Path)) {
        Confirm-OrbitRegKey -Path $Path
    }

    New-ItemProperty -Path $Path -Name $Name -Value $Value -PropertyType String -Force | Out-Null
}

function Restore-GameModeDefault {
    param([switch]$OnlyIfBackedUp)
    try {
        return Invoke-OrbitSettingRestore -Name 'game-mode' -Label 'Game Mode' -OnlyIfBackedUp:$OnlyIfBackedUp -Fallback {
            Restore-RegistryDword -Path "HKCU:\Software\Microsoft\GameBar" -Name "AutoGameModeEnabled" -Value 1
        }
    }
    catch { Write-Log "Restore Game Mode failed: $($_.Exception.Message)" "ERROR"; return "Failed: $($_.Exception.Message)" }
}

function Restore-GameDVRDefault {
    param([switch]$OnlyIfBackedUp)
    try {
        return Invoke-OrbitSettingRestore -Name 'game-dvr' -Label 'Game DVR / Xbox capture' -OnlyIfBackedUp:$OnlyIfBackedUp -Fallback {
            Restore-RegistryDword -Path "HKCU:\System\GameConfigStore" -Name "GameDVR_Enabled" -Value 1
            Restore-RegistryDword -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR" -Name "AppCaptureEnabled" -Value 1
        }
    }
    catch { Write-Log "Restore Game DVR failed: $($_.Exception.Message)" "ERROR"; return "Failed: $($_.Exception.Message)" }
}

function Restore-HAGSDefault {
    param([switch]$OnlyIfBackedUp)
    try {
        return Invoke-OrbitSettingRestore -Name 'hags' -Label 'hardware-accelerated GPU scheduling' -OnlyIfBackedUp:$OnlyIfBackedUp -Fallback {
            Remove-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers" -Name "HwSchMode" -ErrorAction SilentlyContinue
        }
    }
    catch { Write-Log "Restore HAGS failed: $($_.Exception.Message)" "ERROR"; return "Failed: $($_.Exception.Message)" }
}

function Restore-WindowedOptimizationsDefault {
    try {
        Write-Log "Restoring Windowed Optimisations to the exact pre-Orbit state"
        $Path = "HKCU:\Software\Microsoft\DirectX\UserGpuPreferences"
        $Name = "DirectXUserGlobalSettings"
        $BackupDir = Join-Path $env:LOCALAPPDATA 'Orbit Tune\Backups'
        $BackupPath = Join-Path $BackupDir 'windowed-optimisations.json'

        if (!(Test-Path -LiteralPath $BackupPath)) {
            return "Failed - no Orbit Tune windowed optimisations backup was found."
        }

        $State = Get-Content -LiteralPath $BackupPath -Raw | ConvertFrom-Json
        Confirm-OrbitRegKey -Path $Path
        if ([bool]$State.ValueExisted) {
            New-ItemProperty -Path $Path -Name $Name -Value ([string]$State.Value) -PropertyType String -Force | Out-Null
        }
        else {
            Remove-ItemProperty -Path $Path -Name $Name -ErrorAction SilentlyContinue
        }

        Remove-Item -LiteralPath $BackupPath -Force -ErrorAction SilentlyContinue
        return "Success - exact pre-Orbit windowed optimisation state restored."
    }
    catch { Write-Log "Restore Windowed Optimisations failed: $($_.Exception.Message)" "ERROR"; return "Failed: $($_.Exception.Message)" }
}

function Restore-MouseAccelerationDefault {
    param([switch]$OnlyIfBackedUp)
    try {
        return Invoke-OrbitSettingRestore -Name 'mouse-acceleration' -Label 'mouse acceleration' -OnlyIfBackedUp:$OnlyIfBackedUp -Fallback {
            Restore-RegistryString -Path "HKCU:\Control Panel\Mouse" -Name "MouseSpeed" -Value "1"
            Restore-RegistryString -Path "HKCU:\Control Panel\Mouse" -Name "MouseThreshold1" -Value "6"
            Restore-RegistryString -Path "HKCU:\Control Panel\Mouse" -Name "MouseThreshold2" -Value "10"
        }
    }
    catch { Write-Log "Restore Mouse Acceleration failed: $($_.Exception.Message)" "ERROR"; return "Failed: $($_.Exception.Message)" }
}
