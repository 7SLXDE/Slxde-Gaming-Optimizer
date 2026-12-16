# =====================================================
# Power.ps1
# Power plan tools
# =====================================================

function Get-PowerPlan {
    try {
        $Output = powercfg /getactivescheme
        if ($Output -match '\((.+)\)') { return $Matches[1] }
        return "Unknown"
    }
    catch { return "Unknown" }
}

function Save-OrbitPreviousPowerPlan {
    try {
        $Dir = Join-Path $env:ProgramData 'Orbit Tune\Backups'
        $Path = Join-Path $Dir 'power-plan-before-orbit.txt'
        if (Test-Path $Path) { return }
        $Active = powercfg /getactivescheme
        if ($Active -match '([a-fA-F0-9\-]{36})') {
            New-Item -ItemType Directory -Path $Dir -Force | Out-Null
            Set-Content -Path $Path -Value $Matches[1] -Encoding ASCII
        }
    } catch {}
}

function Restore-GuiPowerPlanSelection {
    if (!(Assert-Admin)) { return 'Failed - run the app as Administrator' }
    try {
        $Path = Join-Path $env:ProgramData 'Orbit Tune\Backups\power-plan-before-orbit.txt'
        if (!(Test-Path $Path)) { return 'No Orbit Tune power-plan change is active.' }
        $Guid = (Get-Content $Path -Raw).Trim()
        if ($Guid -notmatch '^[a-fA-F0-9\-]{36}$') { return 'Failed - saved power plan is invalid' }
        powercfg /setactive $Guid | Out-Null
        Remove-Item $Path -Force -ErrorAction SilentlyContinue
        return 'Previous power plan restored.'
    } catch { return "Failed: $($_.Exception.Message)" }
}

function Test-UltimatePerformance {
    try {
        $Plans = powercfg /list
        return ($Plans -match "Ultimate Performance")
    }
    catch { return $false }
}

function Get-SlxdePowerPlanGuid {
    try {
        $Plans = powercfg /list
        $Line = ($Plans | Select-String "Optimal Power Plan" | Select-Object -First 1).Line

        if ($Line -match '([a-fA-F0-9\-]{36})') {
            return $Matches[1]
        }

        return $null
    }
    catch {
        return $null
    }
}

function Set-SlxdePowerPlanSettings {
    param(
        [string]$Guid
    )

    try {
        if (!$Guid) { return "Failed" }

        # Only settings that affect responsiveness while plugged in. Display, sleep,
        # hibernate and disk timeouts keep the High performance plan's defaults:
        # "never turn the screen off" gains nothing in games, wastes power and risks
        # OLED burn-in. Battery (DC) behaviour is left alone for laptops.
        cmd /c "powercfg -setacvalueindex $Guid SUB_USB USBSELECTIVE 0 >nul 2>nul"
        cmd /c "powercfg -setacvalueindex $Guid SUB_PCIEXPRESS ASPM 0 >nul 2>nul"

        & powercfg /setactive $Guid 2>$null | Out-Null

        Write-Log "Orbit Tune power plan settings applied"
        return "Success"
    }
    catch {
        Write-Log "Failed to apply Orbit Tune power plan settings: $($_.Exception.Message)" "ERROR"
        return "Failed"
    }
}

function Set-BalancedPowerPlan {
    if (!(Assert-Admin)) { return "Failed - run the app as Administrator" }

    try {
        Save-OrbitPreviousPowerPlan
        # Only switch plans. Earlier builds also rewrote display/sleep/hibernate
        # timeouts, wake timers and USB selective suspend without saving them, which
        # silently undid the "Disable USB power saving" control.
        & powercfg /setactive SCHEME_BALANCED 2>$null | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "powercfg could not activate the Balanced plan (exit code $LASTEXITCODE)." }

        Write-Log "Balanced power plan activated"
        return "Success - Windows Balanced plan activated. Your display, sleep and USB settings were not changed."
    }
    catch {
        Write-Log "Failed to activate Balanced power plan: $($_.Exception.Message)" "ERROR"
        return "Failed: $($_.Exception.Message)"
    }
}

# Power plan switches. Windows only lets SYSTEM write the power plan registry keys, so values
# are read and written through the power API and powercfg, never by editing the registry.
function Get-OrbitPowerSetting {
    # The value a plan really uses, whether it was set explicitly or is the Windows default.
    # Returns nothing when this PC does not have the setting.
    param([string]$Scheme, [string]$SubGroup, [string]$Setting, [ValidateSet('AC','DC')][string]$Source = 'AC')
    if (!('OrbitPowerApi' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class OrbitPowerApi {
    [DllImport("powrprof.dll")] public static extern uint PowerReadACValueIndex(IntPtr root, ref Guid scheme, ref Guid sub, ref Guid setting, out uint value);
    [DllImport("powrprof.dll")] public static extern uint PowerReadDCValueIndex(IntPtr root, ref Guid scheme, ref Guid sub, ref Guid setting, out uint value);
}
'@
    }
    $s = [guid]$Scheme; $g = [guid]$SubGroup; $k = [guid]$Setting; [uint32]$value = 0
    $code = if ($Source -eq 'AC') { [OrbitPowerApi]::PowerReadACValueIndex([IntPtr]::Zero, [ref]$s, [ref]$g, [ref]$k, [ref]$value) }
            else { [OrbitPowerApi]::PowerReadDCValueIndex([IntPtr]::Zero, [ref]$s, [ref]$g, [ref]$k, [ref]$value) }
    if ($code -eq 0) { return [int64]$value }
}

function Set-OrbitPowerSetting {
    param([string]$Scheme, [string]$SubGroup, [string]$Setting, [string]$Source, [int64]$Value)
    $verb = if ($Source -eq 'DC') { '/setdcvalueindex' } else { '/setacvalueindex' }
    & powercfg $verb $Scheme $SubGroup $Setting $Value 2>$null | Out-Null
}

function Get-OrbitPowerSchemes {
    return @(powercfg /list 2>$null | ForEach-Object { if ($_ -match '([0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12})') { $Matches[1].ToLowerInvariant() } })
}

function Get-OrbitPowerSwitchBackupPath {
    param([string]$Name)
    $dir = Join-Path $env:ProgramData 'Orbit Tune\Backups'
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    return Join-Path $dir "power-$Name.json"
}

function Enable-OrbitPowerSwitch {
    # Settings: objects with SubGroup, Setting, Source (AC/DC) and Value. Applied to every plan,
    # so the switch keeps working when the user changes plan.
    param([string]$Name, [object[]]$Settings, [string[]]$Schemes = (Get-OrbitPowerSchemes))
    $path = Get-OrbitPowerSwitchBackupPath $Name
    $current = @(foreach ($scheme in $Schemes) {
        foreach ($item in $Settings) {
            $old = Get-OrbitPowerSetting $scheme $item.SubGroup $item.Setting $item.Source
            if ($null -ne $old) { [pscustomobject]@{ Scheme = $scheme; SubGroup = $item.SubGroup; Setting = $item.Setting; Source = $item.Source; Old = $old; New = $item.Value } }
        }
    })
    if ($current.Count -eq 0) { throw 'this PC does not have this power setting.' }
    if (!(Test-Path -LiteralPath $path)) { ConvertTo-Json -InputObject $current -Depth 4 | Set-Content -LiteralPath $path -Encoding UTF8 }
    foreach ($item in $current) { Set-OrbitPowerSetting $item.Scheme $item.SubGroup $item.Setting $item.Source $item.New }
    & powercfg /setactive SCHEME_CURRENT 2>$null | Out-Null
    $wrong = @($current | Where-Object { (Get-OrbitPowerSetting $_.Scheme $_.SubGroup $_.Setting $_.Source) -ne $_.New })
    if ($wrong.Count -gt 0) { throw "Windows did not accept $($wrong.Count) of $($current.Count) power plan values." }
}

function Restore-OrbitPowerSwitch {
    # Returns $false when there is nothing saved to put back.
    param([string]$Name)
    $path = Get-OrbitPowerSwitchBackupPath $Name
    if (!(Test-Path -LiteralPath $path)) { return $false }
    $saved = @(Get-Content -LiteralPath $path -Raw | ConvertFrom-Json | ForEach-Object { $_ })
    $wrong = 0
    foreach ($item in $saved) {
        # A plan may have been deleted since; then there is nothing to put back.
        if ($null -eq (Get-OrbitPowerSetting $item.Scheme $item.SubGroup $item.Setting $item.Source)) { continue }
        Set-OrbitPowerSetting $item.Scheme $item.SubGroup $item.Setting $item.Source $item.Old
        if ((Get-OrbitPowerSetting $item.Scheme $item.SubGroup $item.Setting $item.Source) -ne $item.Old) { $wrong++ }
    }
    & powercfg /setactive SCHEME_CURRENT 2>$null | Out-Null
    if ($wrong -gt 0) { throw "$wrong power plan value(s) could not be put back." }
    Remove-Item -LiteralPath $path -Force
    return $true
}

function New-OrbitPowerValue {
    param([string]$SubGroup, [string]$Setting, [int64]$Value, [string]$Source = 'AC')
    return [pscustomobject]@{ SubGroup = $SubGroup; Setting = $Setting; Source = $Source; Value = $Value }
}

function Disable-GuiDriveSleep {
    if (!(Assert-Admin)) { return 'Failed - run the app as Administrator' }
    try {
        $disk = '0012ee47-9041-4b5d-9b77-535fba8b1442'
        Enable-OrbitPowerSwitch 'drive-sleep' @(
            (New-OrbitPowerValue $disk '6738e2c4-e8a5-4a42-b16a-e040e769756e' 0)   # turn off hard disk: never
            (New-OrbitPowerValue $disk '0b2d69d7-a2a1-449c-9680-f91c70521c60' 0)   # SATA link power: active
            (New-OrbitPowerValue $disk 'dab60367-53fe-4fbc-825e-521d069d2456' 0)   # SATA adaptive sleep: off
        )
        Write-Log 'Drive sleep turned off in every power plan'
        return 'Success - hard drives and SATA SSDs stay awake while your PC is plugged in.'
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Restore-GuiDriveSleep {
    if (!(Assert-Admin)) { return 'Failed - run the app as Administrator' }
    try {
        if (!(Restore-OrbitPowerSwitch 'drive-sleep')) { return 'Failed - no saved drive settings were found.' }
        return 'Success - your previous drive sleep settings are back.'
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Disable-GuiPciePowerSaving {
    if (!(Assert-Admin)) { return 'Failed - run the app as Administrator' }
    try {
        Enable-OrbitPowerSwitch 'pcie' @(New-OrbitPowerValue '501a4d13-42af-4429-9fd1-a8218c268e20' 'ee12f906-d277-404b-b6da-e5fa1a576df5' 0)
        Write-Log 'PCIe link power saving turned off in every power plan'
        return 'Success - PCIe power saving is off while your PC is plugged in.'
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Restore-GuiPciePowerSaving {
    if (!(Assert-Admin)) { return 'Failed - run the app as Administrator' }
    try {
        if (!(Restore-OrbitPowerSwitch 'pcie')) { return 'Failed - no saved PCIe settings were found.' }
        return 'Success - your previous PCIe power settings are back.'
    }
    catch { return "Failed: $($_.Exception.Message)" }
}
