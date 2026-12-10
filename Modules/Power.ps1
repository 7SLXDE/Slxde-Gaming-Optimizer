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
