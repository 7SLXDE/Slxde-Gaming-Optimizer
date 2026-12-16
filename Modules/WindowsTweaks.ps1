# =====================================================
# WindowsTweaks.ps1
# Requested Windows tweak actions
# =====================================================

function Get-OrbitBackgroundAppsBackupPath {
    $Dir = Join-Path $env:ProgramData 'Orbit Tune\Backups'
    New-Item -ItemType Directory -Path $Dir -Force | Out-Null
    return Join-Path $Dir 'background-app-permissions.json'
}

function Get-OrbitRegistryValueState {
    param([string]$Path, [string]$Name)
    if (!(Test-Path -LiteralPath $Path)) {
        return [pscustomobject]@{ Exists = $false; Value = $null }
    }
    $Key = Get-Item -LiteralPath $Path -ErrorAction SilentlyContinue
    if (!$Key -or !($Key.GetValueNames() -contains $Name)) {
        return [pscustomobject]@{ Exists = $false; Value = $null }
    }
    return [pscustomobject]@{ Exists = $true; Value = $Key.GetValue($Name) }
}

function Disable-BackgroundApps {
    try {
        $Root = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications'
        $BackupPath = Get-OrbitBackgroundAppsBackupPath

        # Only target well-known non-essential Store apps. Core gaming, sign-in,
        # security and Windows infrastructure packages are deliberately excluded.
        $TargetPatterns = @(
            'Microsoft.BingWeather*',
            'Microsoft.BingNews*',
            'Microsoft.WindowsMaps*',
            'Microsoft.GetHelp*',
            'Microsoft.Getstarted*',
            'Microsoft.WindowsFeedbackHub*',
            'Microsoft.MicrosoftSolitaireCollection*',
            'Microsoft.People*',
            'Microsoft.WindowsAlarms*',
            'Microsoft.WindowsCalculator*',
            'Microsoft.WindowsCamera*',
            'Microsoft.WindowsNotepad*',
            'Microsoft.WindowsSoundRecorder*',
            'Microsoft.XboxApp*',
            'Microsoft.GamingApp*'
        )

        Confirm-OrbitRegKey -Path $Root
        $Global = Get-OrbitRegistryValueState -Path $Root -Name 'GlobalUserDisabled'
        $Entries = @()
        $Changed = 0
        # Keep what was saved the first time; a second apply would otherwise save Orbit's own values.
        $Saved = if (Test-Path -LiteralPath $BackupPath) { Get-Content -LiteralPath $BackupPath -Raw | ConvertFrom-Json } else { $null }

        foreach ($Key in @(Get-ChildItem -LiteralPath $Root -ErrorAction SilentlyContinue)) {
            $Name = $Key.PSChildName
            $Match = $false
            foreach ($Pattern in $TargetPatterns) {
                if ($Name -like $Pattern) { $Match = $true; break }
            }
            if (!$Match) { continue }

            $Disabled = Get-OrbitRegistryValueState -Path $Key.PSPath -Name 'Disabled'
            $DisabledByUser = Get-OrbitRegistryValueState -Path $Key.PSPath -Name 'DisabledByUser'
            $Earlier = if ($Saved) { $Saved.Entries | Where-Object { $_.Name -eq $Name } | Select-Object -First 1 }
            $Entries += if ($Earlier) { $Earlier } else { [pscustomobject]@{
                Name = $Name
                DisabledExisted = [bool]$Disabled.Exists
                DisabledValue = $Disabled.Value
                DisabledByUserExisted = [bool]$DisabledByUser.Exists
                DisabledByUserValue = $DisabledByUser.Value
            } }

            New-ItemProperty -LiteralPath $Key.PSPath -Name 'Disabled' -Value 1 -PropertyType DWord -Force | Out-Null
            New-ItemProperty -LiteralPath $Key.PSPath -Name 'DisabledByUser' -Value 1 -PropertyType DWord -Force | Out-Null
            $Changed++
        }

        [pscustomobject]@{
            Version = 1
            CapturedAt = (Get-Date).ToString('o')
            GlobalUserDisabledExisted = if ($Saved) { [bool]$Saved.GlobalUserDisabledExisted } else { [bool]$Global.Exists }
            GlobalUserDisabledValue = if ($Saved) { $Saved.GlobalUserDisabledValue } else { $Global.Value }
            Entries = $Entries
        } | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $BackupPath -Encoding UTF8

        # Do not force the global kill-switch. This keeps core Store apps and gaming
        # infrastructure under their existing Windows-managed permissions.
        if ($Global.Exists -and [int]$Global.Value -eq 1) {
            Write-Log "Background app restriction already globally enabled before Orbit; left unchanged"
        }

        Write-Log "Restricted background activity for $Changed supported non-essential Store app registrations"
        if ($Changed -eq 0) {
            Remove-Item -LiteralPath $BackupPath -Force -ErrorAction SilentlyContinue
            return 'No matching Store apps were found on this PC, so there was nothing to restrict. Nothing was changed.'
        }
        return "Success - restricted background activity for $Changed supported non-essential Store app registrations."
    }
    catch {
        Write-Log "Failed to restrict background apps: $($_.Exception.Message)" "ERROR"
        return "Failed: $($_.Exception.Message)"
    }
}

function Restore-GuiBackgroundApps {
    try {
        $Root = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications'
        $BackupPath = Get-OrbitBackgroundAppsBackupPath
        if (!(Test-Path -LiteralPath $BackupPath)) {
            return 'Success - no Orbit background-app backup was found; nothing to restore.'
        }

        $Backup = Get-Content -LiteralPath $BackupPath -Raw | ConvertFrom-Json
        foreach ($Entry in @($Backup.Entries)) {
            $Path = Join-Path $Root ([string]$Entry.Name)
            if (!(Test-Path -LiteralPath $Path)) { continue }

            if ([bool]$Entry.DisabledExisted) {
                New-ItemProperty -LiteralPath $Path -Name 'Disabled' -Value ([int]$Entry.DisabledValue) -PropertyType DWord -Force | Out-Null
            } else {
                Remove-ItemProperty -LiteralPath $Path -Name 'Disabled' -ErrorAction SilentlyContinue
            }

            if ([bool]$Entry.DisabledByUserExisted) {
                New-ItemProperty -LiteralPath $Path -Name 'DisabledByUser' -Value ([int]$Entry.DisabledByUserValue) -PropertyType DWord -Force | Out-Null
            } else {
                Remove-ItemProperty -LiteralPath $Path -Name 'DisabledByUser' -ErrorAction SilentlyContinue
            }
        }

        # This feature no longer changes GlobalUserDisabled, but restore its captured
        # state anyway so backups remain exact if a future implementation touches it.
        if ([bool]$Backup.GlobalUserDisabledExisted) {
            New-ItemProperty -Path $Root -Name 'GlobalUserDisabled' -Value ([int]$Backup.GlobalUserDisabledValue) -PropertyType DWord -Force | Out-Null
        } else {
            Remove-ItemProperty -Path $Root -Name 'GlobalUserDisabled' -ErrorAction SilentlyContinue
        }

        Remove-Item -LiteralPath $BackupPath -Force -ErrorAction SilentlyContinue
        Write-Log 'Background app permissions restored to their captured pre-Orbit values'
        return 'Success - background app permissions restored to their previous values.'
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Repair-GuiWindowsMediaPlayback {
    try {
        $Root = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications'
        $BackupPath = Get-OrbitBackgroundAppsBackupPath
        $MediaPatterns = @('Microsoft.Windows.Photos*','Microsoft.Clipchamp*','Microsoft.ZuneVideo*','Microsoft.ZuneMusic*')
        $Restored = 0

        if (Test-Path -LiteralPath $BackupPath) {
            $Backup = Get-Content -LiteralPath $BackupPath -Raw | ConvertFrom-Json
            foreach ($Entry in @($Backup.Entries)) {
                $MatchesMedia = $false
                foreach ($Pattern in $MediaPatterns) {
                    if ([string]$Entry.Name -like $Pattern) { $MatchesMedia = $true; break }
                }
                if (!$MatchesMedia) { continue }

                $Path = Join-Path $Root ([string]$Entry.Name)
                if (!(Test-Path -LiteralPath $Path)) { continue }
                if ([bool]$Entry.DisabledExisted) {
                    New-ItemProperty -LiteralPath $Path -Name 'Disabled' -Value ([int]$Entry.DisabledValue) -PropertyType DWord -Force | Out-Null
                } else {
                    Remove-ItemProperty -LiteralPath $Path -Name 'Disabled' -ErrorAction SilentlyContinue
                }
                if ([bool]$Entry.DisabledByUserExisted) {
                    New-ItemProperty -LiteralPath $Path -Name 'DisabledByUser' -Value ([int]$Entry.DisabledByUserValue) -PropertyType DWord -Force | Out-Null
                } else {
                    Remove-ItemProperty -LiteralPath $Path -Name 'DisabledByUser' -ErrorAction SilentlyContinue
                }
                $Restored++
            }
        }

        Write-Log "Restored background permissions for $Restored Orbit-managed Windows media app registrations"
        return "Windows media app permissions restored for $Restored registrations. Restart Windows, then test Media Player or Films & TV again."
    }
    catch {
        Write-Log "Failed to restore Windows media app permissions: $($_.Exception.Message)" "ERROR"
        return "Failed: $($_.Exception.Message)"
    }
}

function Get-OrbitUsbPowerBackupPath {
    $Dir = Join-Path $env:ProgramData 'Orbit Tune\Backups'
    New-Item -ItemType Directory -Path $Dir -Force | Out-Null
    return Join-Path $Dir 'usb-input-power.json'
}

function Get-OrbitActivePowerSchemeGuid {
    try {
        $Text = (& powercfg /getactivescheme 2>$null | Out-String)
        $Match = [regex]::Match($Text, '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}')
        if ($Match.Success) { return $Match.Value.ToLowerInvariant() }
    } catch {}
    return $null
}

function Get-OrbitUsbSelectiveSuspendState {
    $SchemeGuid = Get-OrbitActivePowerSchemeGuid
    if (!$SchemeGuid) { return $null }
    $SubGroup = '2a737441-1930-4402-8d77-b2bebba308a3'
    $Setting = '48e6b7a6-50f5-4782-a5d4-53bb8f07e226'
    $RegPath = "HKLM:\SYSTEM\CurrentControlSet\Control\Power\User\PowerSchemes\$SchemeGuid\$SubGroup\$Setting"
    $AcExists = $false; $DcExists = $false; $AcValue = $null; $DcValue = $null
    if (Test-Path $RegPath) {
        $Key = Get-Item -Path $RegPath -ErrorAction SilentlyContinue
        if ($Key) {
            $Names = @($Key.GetValueNames())
            $AcExists = $Names -contains 'ACSettingIndex'
            $DcExists = $Names -contains 'DCSettingIndex'
            if ($AcExists) { $AcValue = [int]$Key.GetValue('ACSettingIndex') }
            if ($DcExists) { $DcValue = [int]$Key.GetValue('DCSettingIndex') }
        }
    }
    # Windows refuses to delete these values again, so when the plan was using its default,
    # save that default and write it back on restore.
    if (!$AcExists) { $AcValue = Get-OrbitPowerSetting $SchemeGuid $SubGroup $Setting 'AC'; $AcExists = $null -ne $AcValue }
    if (!$DcExists) { $DcValue = Get-OrbitPowerSetting $SchemeGuid $SubGroup $Setting 'DC'; $DcExists = $null -ne $DcValue }
    return [pscustomobject]@{ SchemeGuid=$SchemeGuid; RegistryPath=$RegPath; AcExisted=$AcExists; AcValue=$AcValue; DcExisted=$DcExists; DcValue=$DcValue }
}

function Disable-USBPowerSaving {
    try {
        if (!(Assert-Admin)) { return "Failed - run the app as Administrator" }
        $BackupPath = Get-OrbitUsbPowerBackupPath

        if (!(Test-Path -LiteralPath $BackupPath)) {
            $PowerState = Get-OrbitUsbSelectiveSuspendState
            $DeviceStates = @(
                Get-CimInstance MSPower_DeviceEnable -Namespace root\wmi -ErrorAction SilentlyContinue |
                    Where-Object { $_.InstanceName -match '^(USB|HID)\\' } |
                    ForEach-Object { [pscustomobject]@{ InstanceName=[string]$_.InstanceName; Enable=[bool]$_.Enable } }
            )
            [pscustomobject]@{
                Power = $PowerState
                Devices = $DeviceStates
                SavedUtc = [DateTimeOffset]::UtcNow.ToString('O')
            } | ConvertTo-Json -Depth 7 | Set-Content -LiteralPath $BackupPath -Encoding UTF8
        }

        $SubGroup = '2a737441-1930-4402-8d77-b2bebba308a3'
        $Setting = '48e6b7a6-50f5-4782-a5d4-53bb8f07e226'
        & powercfg /setacvalueindex SCHEME_CURRENT $SubGroup $Setting 0 2>$null | Out-Null
        & powercfg /setdcvalueindex SCHEME_CURRENT $SubGroup $Setting 0 2>$null | Out-Null
        & powercfg /setactive SCHEME_CURRENT 2>$null | Out-Null

        $Targets = Get-CimInstance MSPower_DeviceEnable -Namespace root\wmi -ErrorAction SilentlyContinue |
            Where-Object { $_.InstanceName -match '^(USB|HID)\\' }
        foreach ($Device in $Targets) {
            if ($Device.Enable) {
                $Device.Enable = $false
                Set-CimInstance -InputObject $Device -ErrorAction SilentlyContinue | Out-Null
            }
        }

        Write-Log "USB selective suspend and USB/HID device power saving disabled"
        return "Success - USB selective suspend and supported USB/HID input-device power saving disabled."
    }
    catch {
        Write-Log "Failed to disable USB power saving: $($_.Exception.Message)" "ERROR"
        return "Failed: $($_.Exception.Message)"
    }
}

function Restore-USBPowerSaving {
    try {
        if (!(Assert-Admin)) { return "Failed - run the app as Administrator" }
        $BackupPath = Get-OrbitUsbPowerBackupPath
        if (!(Test-Path -LiteralPath $BackupPath)) { return "Failed - no Orbit Tune USB power backup was found." }
        $State = Get-Content -LiteralPath $BackupPath -Raw | ConvertFrom-Json

        if ($State.Power -and $State.Power.SchemeGuid) {
            $SubGroup = '2a737441-1930-4402-8d77-b2bebba308a3'
            $Setting = '48e6b7a6-50f5-4782-a5d4-53bb8f07e226'
            $Scheme = [string]$State.Power.SchemeGuid
            if ([bool]$State.Power.AcExisted) { & powercfg /setacvalueindex $Scheme $SubGroup $Setting ([int]$State.Power.AcValue) 2>$null | Out-Null }
            else { & powercfg /setacvalueindex $Scheme $SubGroup $Setting 1 2>$null | Out-Null }  # older backup: Windows default is on
            if ([bool]$State.Power.DcExisted) { & powercfg /setdcvalueindex $Scheme $SubGroup $Setting ([int]$State.Power.DcValue) 2>$null | Out-Null }
            else { & powercfg /setdcvalueindex $Scheme $SubGroup $Setting 1 2>$null | Out-Null }
            if ((Get-OrbitActivePowerSchemeGuid) -eq $Scheme) { & powercfg /setactive $Scheme 2>$null | Out-Null }
        }

        $CurrentDevices = @(Get-CimInstance MSPower_DeviceEnable -Namespace root\wmi -ErrorAction SilentlyContinue)
        foreach ($Saved in @($State.Devices)) {
            $Current = $CurrentDevices | Where-Object { $_.InstanceName -eq [string]$Saved.InstanceName } | Select-Object -First 1
            if ($Current) {
                $Current.Enable = [bool]$Saved.Enable
                Set-CimInstance -InputObject $Current -ErrorAction SilentlyContinue | Out-Null
            }
        }

        Remove-Item -LiteralPath $BackupPath -Force -ErrorAction SilentlyContinue
        Write-Log "USB/HID power settings restored from exact backup"
        return "Success - exact pre-Orbit USB selective-suspend and USB/HID device power states restored."
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

