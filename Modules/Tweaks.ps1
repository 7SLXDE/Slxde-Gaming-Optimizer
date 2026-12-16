# =====================================================
# Tweaks.ps1
# Gaming tweak actions
# =====================================================

function Enable-GameMode {
    try {
        Save-OrbitSettingBackup -Name 'game-mode' -Values @('HKCU:\Software\Microsoft\GameBar|AutoGameModeEnabled')
        Confirm-OrbitRegKey -Path "HKCU:\Software\Microsoft\GameBar"
        New-ItemProperty -Path "HKCU:\Software\Microsoft\GameBar" -Name "AutoGameModeEnabled" -Value 1 -PropertyType DWord -Force | Out-Null
        Write-Log "Game Mode enabled"
        return "Success"
    }
    catch {
        Write-Log "Failed to enable Game Mode: $($_.Exception.Message)" "ERROR"
        return "Failed"
    }
}

function Disable-GameMode {
    try {
        Save-OrbitSettingBackup -Name 'game-mode' -Values @('HKCU:\Software\Microsoft\GameBar|AutoGameModeEnabled')
        Confirm-OrbitRegKey -Path "HKCU:\Software\Microsoft\GameBar"
        New-ItemProperty -Path "HKCU:\Software\Microsoft\GameBar" -Name "AutoGameModeEnabled" -Value 0 -PropertyType DWord -Force | Out-Null
        Write-Log "Game Mode disabled"
        return "Success"
    }
    catch {
        Write-Log "Failed to disable Game Mode: $($_.Exception.Message)" "ERROR"
        return "Failed"
    }
}

function Disable-GameDVR {
    try {
        Save-OrbitSettingBackup -Name 'game-dvr' -Values @(
            'HKCU:\System\GameConfigStore|GameDVR_Enabled',
            'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR|AppCaptureEnabled')
        Confirm-OrbitRegKey -Path "HKCU:\System\GameConfigStore"
        New-ItemProperty -Path "HKCU:\System\GameConfigStore" -Name "GameDVR_Enabled" -Value 0 -PropertyType DWord -Force | Out-Null

        Confirm-OrbitRegKey -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR"
        New-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR" -Name "AppCaptureEnabled" -Value 0 -PropertyType DWord -Force | Out-Null

        Write-Log "Game DVR / Xbox Capture disabled"
        return "Success"
    }
    catch {
        Write-Log "Failed to disable Game DVR: $($_.Exception.Message)" "ERROR"
        return "Failed"
    }
}

function Enable-HAGS {
    try {
        if (!(Assert-Admin)) { return "Failed" }

        Save-OrbitSettingBackup -Name 'hags' -Values @('HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers|HwSchMode')

        if (!(Test-Path "HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers")) {
            New-Item -Path "HKLM:\SYSTEM\CurrentControlSet\Control" -Name "GraphicsDrivers" -Force | Out-Null
        }

        New-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers" -Name "HwSchMode" -Value 2 -PropertyType DWord -Force | Out-Null

        Write-Log "HAGS enabled"
        return "Success"
    }
    catch {
        Write-Log "Failed to enable HAGS: $($_.Exception.Message)" "ERROR"
        return "Failed"
    }
}

function Get-OrbitWindowedOptimizationsBackupPath {
    $Dir = Join-Path $env:LOCALAPPDATA 'Orbit Tune\Backups'
    New-Item -ItemType Directory -Path $Dir -Force | Out-Null
    return Join-Path $Dir 'windowed-optimisations.json'
}

function Enable-WindowedOptimizations {
    try {
        $Path = "HKCU:\Software\Microsoft\DirectX\UserGpuPreferences"
        $Name = "DirectXUserGlobalSettings"
        $BackupPath = Get-OrbitWindowedOptimizationsBackupPath

        Confirm-OrbitRegKey -Path $Path

        if (!(Test-Path -LiteralPath $BackupPath)) {
            $Key = Get-Item -Path $Path -ErrorAction Stop
            $Names = @($Key.GetValueNames())
            $Exists = $Names -contains $Name
            $Original = if ($Exists) { [string]$Key.GetValue($Name) } else { $null }
            [pscustomobject]@{
                ValueExisted = $Exists
                Value = $Original
                SavedUtc = [DateTimeOffset]::UtcNow.ToString('O')
            } | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $BackupPath -Encoding UTF8
        }

        $Current = (Get-ItemProperty -Path $Path -Name $Name -ErrorAction SilentlyContinue).$Name
        if ($null -eq $Current) { $Current = '' }
        $Updated = [regex]::Replace([string]$Current, '(?i)SwapEffectUpgradeEnable=[^;]*;?', '')
        if ($Updated.Length -gt 0 -and !$Updated.EndsWith(';')) { $Updated += ';' }
        $Updated += 'SwapEffectUpgradeEnable=1;'

        New-ItemProperty -Path $Path -Name $Name -Value $Updated -PropertyType String -Force | Out-Null

        Write-Log "Windowed optimisations enabled without overwriting unrelated DirectX global preferences"
        return "Success - windowed optimisations enabled for supported DX10/DX11 windowed and borderless games. Existing DirectX preferences were preserved."
    }
    catch {
        Write-Log "Failed to enable windowed optimisations: $($_.Exception.Message)" "ERROR"
        return "Failed: $($_.Exception.Message)"
    }
}

function Disable-MouseAcceleration {
    try {
        Save-OrbitSettingBackup -Name 'mouse-acceleration' -Values @(
            'HKCU:\Control Panel\Mouse|MouseSpeed',
            'HKCU:\Control Panel\Mouse|MouseThreshold1',
            'HKCU:\Control Panel\Mouse|MouseThreshold2')
        New-ItemProperty -Path "HKCU:\Control Panel\Mouse" -Name "MouseSpeed" -Value "0" -PropertyType String -Force | Out-Null
        New-ItemProperty -Path "HKCU:\Control Panel\Mouse" -Name "MouseThreshold1" -Value "0" -PropertyType String -Force | Out-Null
        New-ItemProperty -Path "HKCU:\Control Panel\Mouse" -Name "MouseThreshold2" -Value "0" -PropertyType String -Force | Out-Null

        Update-OrbitLiveSetting 'mouse-acceleration'
        Write-Log "Mouse acceleration disabled"
        return "Success - mouse acceleration is off."
    }
    catch {
        Write-Log "Failed to disable mouse acceleration: $($_.Exception.Message)" "ERROR"
        return "Failed"
    }
}

function Uninstall-GuiGameBar {
    try {
        $Packages=@(Get-AppxPackage -Name 'Microsoft.XboxGamingOverlay' -ErrorAction Stop)
        if(!$Packages.Count){return 'Success - Game Bar is already uninstalled for your Windows account.'}
        foreach($Package in $Packages) {
            if($Package.Name -ne 'Microsoft.XboxGamingOverlay'){throw 'Unexpected package identity. Nothing was removed.'}
            Remove-AppxPackage -Package $Package.PackageFullName -ErrorAction Stop
        }
        if(@(Get-AppxPackage -Name 'Microsoft.XboxGamingOverlay' -ErrorAction Stop).Count){throw 'Windows still reports Game Bar installed.'}
        return 'Success - Game Bar was uninstalled for your Windows account. The Xbox app, Gaming Services and installed games were not removed. Game Bar widgets and recording are no longer available.'
    } catch { return "Failed: $($_.Exception.Message)" }
}
function Open-GuiGameBarStore {
    Start-Process 'ms-windows-store://pdp/?ProductId=9NZKPSTSNW4P' -ErrorAction Stop
    return 'Opened Game Bar in Microsoft Store. Select Install to get it back.'
}
