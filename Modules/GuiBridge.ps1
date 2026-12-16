# =====================================================
# GuiBridge.ps1
# GUI-safe wrapper functions
# These avoid console-only menu functions that pause or ask for typed input.
# =====================================================

function Get-GuiGamingAnalysis {
    try {
        $Info = Get-HardwareInfo
        $GameMode  = Get-GameModeStatus
        $GameDVR   = Get-GameDVRStatus
        $Xbox      = Get-XboxCaptureStatus
        $HAGS      = Get-HAGSStatus
        $WinOpt    = Get-WindowedOptimizationsStatus
        $PowerPlan = Get-PowerPlan
        $Ultimate  = Test-UltimatePerformance
        $MsiStatus = Get-GuiGpuMsiStatusShort
        $ChecksPassed = @(
            $GameMode -eq 'Enabled'
            $GameDVR -eq 'Disabled'
            $Xbox -eq 'Disabled'
            $WinOpt -eq 'Enabled'
        ).Where({ $_ }).Count

        Write-Log "GUI analysis completed. Core checks passed: $ChecksPassed/4"

        return @"
Gaming analysis complete.

Core Checks Passed: $ChecksPassed / 4

Game Mode: $GameMode
Game DVR: $GameDVR
Xbox Capture: $Xbox
HAGS: $HAGS
Windowed Optimisations: $WinOpt
Power Plan: $PowerPlan
Ultimate Plan Available: $Ultimate
GPU MSI Mode: $MsiStatus
"@
    }
    catch {
        Write-Log "GUI analysis failed: $($_.Exception.Message)" "ERROR"
        return "Failed: $($_.Exception.Message)"
    }
}

function Set-GuiSlxdePowerPlan {
    if (!(Assert-Admin)) { return "Failed - run the app as Administrator" }

    try {
        Save-OrbitPreviousPowerPlan
        Write-Log "GUI creating or loading the Orbit Tune power plan"

        $ExistingGuid = Get-SlxdePowerPlanGuid

        if ($ExistingGuid) {
            powercfg /setactive $ExistingGuid | Out-Null
            Set-SlxdePowerPlanSettings -Guid $ExistingGuid | Out-Null
            Write-Log "GUI existing Orbit Tune power plan activated and optimised"
            return "Success - Optimal Power Plan activated and optimised"
        }

        $DuplicateOutput = powercfg -duplicatescheme SCHEME_MIN
        $Guid = $null

        if ($DuplicateOutput -match '([a-fA-F0-9\-]{36})') {
            $Guid = $Matches[1]
        }

        if (!$Guid) {
            Write-Log "GUI could not create the Orbit Tune power plan GUID" "ERROR"
            return "Failed - could not create power plan"
        }

        powercfg -changename $Guid "Optimal Power Plan" "Created by Orbit Tune" | Out-Null
        powercfg /setactive $Guid | Out-Null
        Set-SlxdePowerPlanSettings -Guid $Guid | Out-Null

        Write-Log "GUI Orbit Tune power plan created, optimised and activated"
        return "Success - Optimal Power Plan created and activated"
    }
    catch {
        Write-Log "GUI failed creating the Orbit Tune power plan: $($_.Exception.Message)" "ERROR"
        return "Failed: $($_.Exception.Message)"
    }
}

function Get-GuiLatestLog {
    try {
        $Candidates = @()

        $RepoRoot = Split-Path -Parent $PSScriptRoot
        $Candidates += Join-Path $RepoRoot "Logs"
        $Candidates += Join-Path $env:ProgramData "Orbit Tune\Logs"
        $Candidates += Join-Path $env:ProgramData "Slxde Gaming Optimizer\Logs"
        $Candidates += Join-Path $env:ProgramData "Slxde's Gaming Opti\Logs"

        foreach ($Dir in $Candidates) {
            if (!(Test-Path $Dir)) { continue }

            $Latest = Get-ChildItem -Path $Dir -File -ErrorAction SilentlyContinue |
                Where-Object { $_.Extension -in ".log", ".txt" } |
                Sort-Object LastWriteTime -Descending |
                Select-Object -First 1

            if ($Latest) {
                $Content = Get-Content $Latest.FullName -Tail 80 -ErrorAction Stop | Out-String
                return "Latest log: $($Latest.Name)`n`n$Content"
            }
        }

        return "No log file found yet. Run a tweak first, then try View Latest Log again."
    }
    catch {
        return "Failed: $($_.Exception.Message)"
    }
}

function Open-GuiBackupFolder {
    return Open-SlxdeBackupFolder
}

function Restore-GuiLatestBackup {
    return Restore-SlxdeLatestBackup -SkipConfirmation
}


function Get-OrbitNetworkPackBackupPath {
    $folder = Join-Path $env:ProgramData 'Orbit Tune\Network'
    New-Item -ItemType Directory -Path $folder -Force | Out-Null
    return (Join-Path $folder 'network-pack-backup.json')
}

function Invoke-GuiNetworkPack {
    if (!(Assert-Admin)) { return "Failed - run the app as Administrator" }

    try {
        $Messages = New-Object System.Collections.Generic.List[string]

        ipconfig /flushdns | Out-Null
        $Messages.Add("DNS cache flushed")

        $Adapters = @()
        $ActiveAdapter = Get-SlxdeActiveInternetAdapter
        if ($ActiveAdapter) { $Adapters = @($ActiveAdapter) }

        if (!$Adapters) {
            return 'Failed - no active physical network adapter was found, so there was nothing to change.'
        }
        else {
            foreach ($Adapter in $Adapters) {
                $Messages.Add("Adapter: $($Adapter.Name)")

                $SafeProperties = @(
                    @{ Pattern = '(?i)^Energy Efficient Ethernet$|Advanced EEE|EEE Max Support Speed'; Values = @('Disabled','Off'); Label = 'Energy Efficient Ethernet' },
                    @{ Pattern = '(?i)^Green Ethernet$'; Values = @('Disabled','Off'); Label = 'Green Ethernet' },
                    @{ Pattern = '(?i)^Enable PME$|^PME Enable$|Power Management Event'; Values = @('Disabled','Off'); Label = 'Enable PME' },
                    @{ Pattern = '(?i)^Gigabit Lite$'; Values = @('Disabled','Off'); Label = 'Gigabit Lite' },
                    @{ Pattern = '(?i)^Log Link State Event$|Link State Event Logging'; Values = @('Disabled','Off'); Label = 'Log Link State Event' },
                    @{ Pattern = '(?i)^Reduce Speed On Power Down$|Reduce Link Speed.*Power'; Values = @('Disabled','Off'); Label = 'Reduce Speed on Power Down' },
                    @{ Pattern = '(?i)^Power Saving Mode$'; Values = @('Disabled','Off'); Label = 'Power Saving Mode' },
                    @{ Pattern = '(?i)^Ultra Low Power Mode$|^ULP Mode$'; Values = @('Disabled','Off'); Label = 'Ultra Low Power Mode' },
                    @{ Pattern = '(?i)^Wake on Magic Packet$'; Values = @('Disabled','Off'); Label = 'Wake on Magic Packet' },
                    @{ Pattern = '(?i)^Wake on Pattern Match$'; Values = @('Disabled','Off'); Label = 'Wake on Pattern Match' }
                )
                $MatchedProperties = @(Get-OrbitAdapterPropertyMatches -AdapterName $Adapter.Name -Targets $SafeProperties)

                $BackupPath = Get-OrbitNetworkPackBackupPath
                if (Test-Path $BackupPath) {
                    try {
                        $ExistingBackup = Get-Content -LiteralPath $BackupPath -Raw | ConvertFrom-Json
                        if ($ExistingBackup.Adapter -and $ExistingBackup.Adapter -ne $Adapter.Name) {
                            return "Failed - Network Pack has saved restore values for '$($ExistingBackup.Adapter)'. Restore that Network Pack before applying it to '$($Adapter.Name)'."
                        }
                    }
                    catch {
                        return 'Failed - the existing Network Pack restore snapshot could not be read safely. Use Restore Network Pack before applying it again.'
                    }
                }
                if (!(Test-Path $BackupPath)) {
                    $CurrentAdvanced = @(foreach ($Match in $MatchedProperties) {
                        [pscustomobject]@{
                            DisplayName = [string]$Match.Property.DisplayName
                            DisplayValue = [string]$Match.Property.DisplayValue
                            RegistryValue = @($Match.Property.RegistryValue)
                        }
                    })
                    $CurrentPower = Get-NetAdapterPowerManagement -Name $Adapter.Name -ErrorAction SilentlyContinue
                    [pscustomobject]@{
                        Adapter = $Adapter.Name
                        Created = (Get-Date).ToString('o')
                        AdvancedProperties = $CurrentAdvanced
                        PowerManagement = if ($CurrentPower) {
                            $CurrentPower | Select-Object AllowComputerToTurnOffDevice, D0PacketCoalescing, DeviceSleepOnDisconnect, ArpOffload, NSOffload, RsnRekeyOffload, SelectiveSuspend, WakeOnMagicPacket, WakeOnPattern
                        } else { $null }
                    } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $BackupPath -Encoding UTF8
                }

                try {
                    $PowerProps = Get-NetAdapterPowerManagement -Name $Adapter.Name -ErrorAction SilentlyContinue
                    if ($PowerProps) {
                        Disable-NetAdapterPowerManagement -Name $Adapter.Name -NoRestart -ErrorAction SilentlyContinue
                        $Messages.Add("  Power saving disabled where supported")
                    }
                }
                catch {
                    $Messages.Add("  Power saving not supported on this adapter")
                }

                foreach ($Match in $MatchedProperties) {
                    try {
                        Set-NetAdapterAdvancedProperty -Name $Adapter.Name -DisplayName $Match.Property.DisplayName -DisplayValue $Match.TargetValue -NoRestart -ErrorAction Stop
                        $Messages.Add("  $($Match.Label): $($Match.TargetValue)")
                    }
                    catch {
                        # Skip unsupported adapter properties quickly.
                    }
                }
            }
        }

        Write-Log "GUI Network Pack completed"
        return "Network Pack complete.`n`n$($Messages -join "`n")`n`nRestart recommended if adapter settings changed."
    }
    catch {
        Write-Log "GUI Network Pack failed: $($_.Exception.Message)" "ERROR"
        return "Failed: $($_.Exception.Message)"
    }
}

function Restore-GuiNetworkPack {
    if (!(Assert-Admin)) { return 'Failed - run Orbit Tune as Administrator.' }
    try {
        $path = Get-OrbitNetworkPackBackupPath
        if (!(Test-Path $path)) { return 'Failed - no Network Pack backup exists yet.' }
        $backup = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json
        $restored = 0
        foreach ($property in @($backup.AdvancedProperties)) {
            if (!$property.DisplayName) { continue }
            try {
                $registry = @($property.RegistryValue)
                if ($registry.Count -gt 0 -and $null -ne $registry[0]) {
                    Set-NetAdapterAdvancedProperty -Name $backup.Adapter -DisplayName $property.DisplayName -RegistryValue $registry -NoRestart -ErrorAction Stop
                }
                else {
                    Set-NetAdapterAdvancedProperty -Name $backup.Adapter -DisplayName $property.DisplayName -DisplayValue $property.DisplayValue -NoRestart -ErrorAction Stop
                }
                $restored++
            } catch {}
        }
        try {
            if ($backup.PowerManagement) {
                $currentPower = Get-NetAdapterPowerManagement -Name $backup.Adapter -ErrorAction Stop
                foreach ($name in @('AllowComputerToTurnOffDevice','D0PacketCoalescing','DeviceSleepOnDisconnect','ArpOffload','NSOffload','RsnRekeyOffload','SelectiveSuspend','WakeOnMagicPacket','WakeOnPattern')) {
                    $value = [string]$backup.PowerManagement.$name
                    if ($value -in @('Enabled','Disabled')) { $currentPower.$name = $value }
                }
                $currentPower | Set-NetAdapterPowerManagement -NoRestart -ErrorAction Stop | Out-Null
            }
        } catch {}
        Remove-Item -LiteralPath $path -Force
        return "Network Pack restored $restored saved driver properties for $($backup.Adapter). Reconnect or restart if the adapter does not refresh immediately."
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Set-GuiPreferIPv4 {
    if (!(Assert-Admin)) { return "Failed - run the app as Administrator" }

    try {
        $Path = "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip6\Parameters"
        Confirm-OrbitRegKey -Path $Path
        $BackupPath = Join-Path $env:ProgramData 'Orbit Tune\Network\ip-preference-backup.json'
        if (!(Test-Path $BackupPath)) {
            New-Item -ItemType Directory -Path (Split-Path $BackupPath -Parent) -Force | Out-Null
            $Key = Get-Item $Path -ErrorAction Stop
            $Exists = $Key.GetValueNames() -contains 'DisabledComponents'
            [pscustomobject]@{
                Exists = [bool]$Exists
                Value = if ($Exists) { [int]$Key.GetValue('DisabledComponents') } else { $null }
            } | ConvertTo-Json | Set-Content -LiteralPath $BackupPath -Encoding UTF8
        }
        New-ItemProperty -Path $Path -Name "DisabledComponents" -Value 0x20 -PropertyType DWord -Force | Out-Null

        Write-Log "GUI set Windows to prefer IPv4 while keeping IPv6 enabled"
        return "Success - Windows will prefer IPv4 while IPv6 remains enabled. Restart required."
    }
    catch {
        Write-Log "GUI prefer IPv4 failed: $($_.Exception.Message)" "ERROR"
        return "Failed: $($_.Exception.Message)"
    }
}

function Restore-GuiIpPreference {
    if (!(Assert-Admin)) { return "Failed - run the app as Administrator" }

    try {
        $Path = "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip6\Parameters"
        $BackupPath = Join-Path $env:ProgramData 'Orbit Tune\Network\ip-preference-backup.json'
        if (Test-Path $BackupPath) {
            $Saved = Get-Content -LiteralPath $BackupPath -Raw | ConvertFrom-Json
            if ($Saved.Exists) {
                New-ItemProperty -Path $Path -Name 'DisabledComponents' -Value ([int]$Saved.Value) -PropertyType DWord -Force | Out-Null
            }
            else {
                Remove-ItemProperty -Path $Path -Name 'DisabledComponents' -ErrorAction SilentlyContinue
            }
            Remove-Item -LiteralPath $BackupPath -Force
        }
        else {
            Remove-ItemProperty -Path $Path -Name "DisabledComponents" -ErrorAction SilentlyContinue
        }

        Write-Log "GUI restored the default Windows IPv4/IPv6 preference"
        return "Success - default Windows IPv4/IPv6 preference restored. Restart required."
    }
    catch {
        Write-Log "GUI IP preference restore failed: $($_.Exception.Message)" "ERROR"
        return "Failed: $($_.Exception.Message)"
    }
}

function Reset-GuiNetworkStack {
    if (!(Assert-Admin)) { return "Failed - run the app as Administrator" }

    try {
        ipconfig /flushdns | Out-Null
        netsh winsock reset | Out-Null
        netsh int ip reset | Out-Null

        Write-Log "GUI network stack reset"
        return "Success - network stack reset. Restart PC required."
    }
    catch {
        Write-Log "GUI network stack reset failed: $($_.Exception.Message)" "ERROR"
        return "Failed: $($_.Exception.Message)"
    }
}

function Get-GuiActiveAdapterInfo {
    try {
        $Adapter = Get-SlxdeActiveInternetAdapter

        if (!$Adapter) {
            return "No active network adapter found."
        }

        $IP = Get-NetIPConfiguration -InterfaceIndex $Adapter.ifIndex -ErrorAction SilentlyContinue

        return @"
Active adapter info:

Name: $($Adapter.Name)
Interface: $($Adapter.InterfaceDescription)
Status: $($Adapter.Status)
Link Speed: $($Adapter.LinkSpeed)
MAC Address: $($Adapter.MacAddress)
IPv4: $($IP.IPv4Address.IPAddress)
Gateway: $($IP.IPv4DefaultGateway.NextHop)
DNS: $($IP.DNSServer.ServerAddresses -join ', ')
"@
    }
    catch {
        return "Failed: $($_.Exception.Message)"
    }
}


function Open-GuiAdvancedDisplaySettings {
    try {
        Start-Process "ms-settings:display-advanced"
        Write-Log "GUI opened advanced display settings"
        return "Opened Advanced Display Settings"
    }
    catch {
        return "Failed: $($_.Exception.Message)"
    }
}

function Open-GuiRefreshRateSettings {
    try {
        Start-Process "ms-settings:display-advanced"
        Write-Log "GUI opened refresh rate helper"
        return "Opened Advanced Display Settings. Set your display to the highest available refresh rate."
    }
    catch {
        return "Failed: $($_.Exception.Message)"
    }
}

function Open-GuiSystemRestore {
    try {
        Start-Process "rstrui.exe"
        Write-Log "GUI opened Windows System Restore"
        return "Opened Windows System Restore"
    }
    catch {
        return "Failed: $($_.Exception.Message)"
    }
}

function Open-GuiSystemProtection {
    try {
        Start-Process "SystemPropertiesProtection.exe"
        Write-Log "GUI opened System Protection settings"
        return "Opened System Protection / Restore Point settings"
    }
    catch {
        return "Failed: $($_.Exception.Message)"
    }
}


function Open-GuiGameControllers {
    try {
        Start-Process "joy.cpl"
        Write-Log "GUI opened Game Controllers panel"
        return "Opened Game Controllers"
    }
    catch {
        return "Failed: $($_.Exception.Message)"
    }
}

function Open-GuiMouseSettings {
    try {
        Start-Process "ms-settings:mousetouchpad"
        Write-Log "GUI opened Mouse settings"
        return "Opened Mouse Settings"
    }
    catch {
        return "Failed: $($_.Exception.Message)"
    }
}

function Open-GuiMemoryIntegritySettings {
    try {
        Start-Process "windowsdefender://coreisolation"
        Write-Log "GUI opened Core Isolation settings"
        return "Opened Core Isolation / Memory Integrity settings. Only change this if you understand the security trade-off."
    }
    catch {
        try {
            Start-Process "ms-settings:windowsdefender"
            return "Opened Windows Security settings."
        }
        catch {
            return "Failed: $($_.Exception.Message)"
        }
    }
}

function Get-GuiControllerOverclockInfo {
    return @"
Controller overclocking is not applied automatically.

Important:
- It can require third-party drivers/tools.
- It may require Secure Boot / Memory Integrity changes.
- It can reduce Windows security.
- It may cause controller disconnects or driver issues.

Recommended:
Only do this manually if you understand the risk and have a restore point.
"@
}

function Set-GuiInputResponsiveness {
    try {
        # Shortens the hover delay only. Pointer speed and acceleration are left to
        # their own controls so each restore can return its exact previous value.
        Save-OrbitSettingBackup -Name 'input-responsiveness' -Values @('HKCU:\Control Panel\Mouse|MouseHoverTime')
        Set-OrbitRegString 'HKCU:\Control Panel\Mouse' 'MouseHoverTime' '10'
        Update-OrbitLiveSetting 'input-responsiveness'
        Write-Log "GUI input responsiveness (hover time) applied"
        return "Success - hover delay shortened. Pointer speed and acceleration were not changed."
    }
    catch {
        Write-Log "GUI input responsiveness failed: $($_.Exception.Message)" "ERROR"
        return "Failed: $($_.Exception.Message)"
    }
}

function Restore-GuiInputResponsiveness {
    param([switch]$OnlyIfBackedUp)
    try {
        return Invoke-OrbitSettingRestore -Name 'input-responsiveness' -Label 'hover delay' -OnlyIfBackedUp:$OnlyIfBackedUp -Fallback {
            Set-OrbitRegString 'HKCU:\Control Panel\Mouse' 'MouseHoverTime' '400'
        }
    }
    catch { return "Failed: $($_.Exception.Message)" }
}


function Restore-GuiWindowsDefaults {
    if (!(Assert-Admin)) { return "Failed - run the app as Administrator" }

    # Undo only what Orbit Tune recorded changing, using the exact saved values.
    # Settings Orbit has no backup for are left exactly as they are, and any step
    # that fails is reported instead of being silently ignored.
    Write-Log "GUI restoring Orbit-changed settings"
    $restored = New-Object System.Collections.Generic.List[string]
    $failed = New-Object System.Collections.Generic.List[string]

    function Invoke-OrbitRestoreStep {
        param([string]$Label, [scriptblock]$Step)
        try {
            $result = [string](& $Step | Select-Object -Last 1)
            if ($result -match '^(Failed|ERROR)') { $failed.Add("$Label ($result)") }
            elseif ($result -and $result -notmatch '^Skipped') { $restored.Add($Label) }
        }
        catch { $failed.Add("$Label ($($_.Exception.Message))") }
    }

    # Power plan: return to the plan that was active before Orbit changed it.
    $powerBackup = Join-Path $env:ProgramData 'Orbit Tune\Backups\power-plan-before-orbit.txt'
    if (Test-Path -LiteralPath $powerBackup) {
        Invoke-OrbitRestoreStep 'Power plan' { $r = Restore-GuiPowerPlanSelection; if ($r -like 'Previous power plan restored*') { 'Success' } else { $r } }
    }

    Invoke-OrbitRestoreStep 'Game Mode' { Restore-GameModeDefault -OnlyIfBackedUp }
    Invoke-OrbitRestoreStep 'Game DVR' { Restore-GameDVRDefault -OnlyIfBackedUp }
    Invoke-OrbitRestoreStep 'Hardware-accelerated GPU scheduling' { Restore-HAGSDefault -OnlyIfBackedUp }
    Invoke-OrbitRestoreStep 'Mouse acceleration' { Restore-MouseAccelerationDefault -OnlyIfBackedUp }
    Invoke-OrbitRestoreStep 'Hover delay' { Restore-GuiInputResponsiveness -OnlyIfBackedUp }
    if (Test-Path -LiteralPath (Get-OrbitWindowedOptimizationsBackupPath)) {
        Invoke-OrbitRestoreStep 'Windowed optimisations' { Restore-WindowedOptimizationsDefault }
    }
    if (Test-Path -LiteralPath (Get-OrbitUsbPowerBackupPath)) {
        Invoke-OrbitRestoreStep 'USB power saving' { Restore-USBPowerSaving }
    }
    if (Test-Path -LiteralPath (Get-OrbitPowerSwitchBackupPath 'drive-sleep')) {
        Invoke-OrbitRestoreStep 'Drive sleep' { Restore-GuiDriveSleep }
    }
    if (Test-Path -LiteralPath (Get-OrbitPowerSwitchBackupPath 'pcie')) {
        Invoke-OrbitRestoreStep 'PCIe power saving' { Restore-GuiPciePowerSaving }
    }
    if (Test-Path -LiteralPath (Get-OrbitFastStartupBackupPath)) {
        Invoke-OrbitRestoreStep 'Fast Startup' { Restore-GuiFastStartup }
    }
    if (Test-Path -LiteralPath (Get-OrbitPowerThrottlingBackupPath)) {
        Invoke-OrbitRestoreStep 'CPU power throttling' { Restore-GuiPowerThrottling }
    }
    Invoke-OrbitRestoreStep 'Windows Update driver delivery' { Restore-GuiDriverUpdates -OnlyIfBackedUp }
    Invoke-OrbitRestoreStep 'Windows Update restart policy' { Restore-GuiAutoRestart -OnlyIfBackedUp }
    if (Test-Path -LiteralPath (Get-OrbitDiagTrackBackupPath)) {
        Invoke-OrbitRestoreStep 'DiagTrack' { Restore-GuiDiagTrack }
    }

    # Appearance values Orbit individually backed up. Font rendering is never
    # reset here; ClearType and smoothing belong to the user.
    $appearance = [ordered]@{
        'transparency'        = { Restore-GuiTransparencyEffects }
        'taskbar-animations'  = { Restore-GuiTaskbarAnimations }
        'minimise-animations' = { Restore-GuiMinimiseAnimations }
        'aero-peek'           = { Restore-GuiAeroPeek }
    }
    foreach ($appearanceName in $appearance.Keys) {
        if (Test-Path -LiteralPath (Get-OrbitAppearanceSettingBackupPath $appearanceName)) {
            Invoke-OrbitRestoreStep "Appearance: $appearanceName" $appearance[$appearanceName]
        }
    }
    # Exact backups made by Orbit Tune builds up to v0.23.3.26.
    if (Test-Path -LiteralPath (Get-OrbitAppearanceBackupPath)) {
        Invoke-OrbitRestoreStep 'Legacy visual effects' { Restore-GuiLeanVisualEffects }
    }

    if (Test-Path -LiteralPath (Get-OrbitBackgroundAppsBackupPath)) {
        Invoke-OrbitRestoreStep 'Background app permissions' { Restore-GuiBackgroundApps }
    }

    # Location access is deliberately not touched: current builds never change it,
    # and forcing it to "Allow" would override the user's own privacy choice.

    Write-Log "GUI restore finished: $($restored.Count) restored, $($failed.Count) failed"
    if ($failed.Count -gt 0) {
        return "Failed - $($failed.Count) setting(s) could not be restored: $($failed -join '; '). $($restored.Count) other setting(s) were restored."
    }
    if ($restored.Count -eq 0) {
        return "Success - there were no Orbit-changed Windows settings with saved backups to restore."
    }
    return "Success - restored $($restored.Count) Orbit-changed setting(s) to their previous values: $($restored -join ', '). Restart recommended."
}


function Get-GuiPreferredPciGpu {
    $Candidates = @(Get-CimInstance Win32_VideoController |
        Where-Object {
            $_.PNPDeviceID -like "PCI\*" -and
            $_.Name -notmatch "Microsoft Basic|Remote|Parsec|Virtual"
        })

    return $Candidates |
        Sort-Object -Property @{
            Expression = { if ($_.Name -match 'NVIDIA|GeForce|Radeon RX|Intel.*Arc') { 0 } else { 1 } }
        }, @{
            Expression = { [uint64]($_.AdapterRAM) }
            Descending = $true
        } |
        Select-Object -First 1
}

function Enable-GuiGpuMsiMode {
    if (!(Assert-Admin)) { return "Failed - run the app as Administrator" }

    try {
        $Gpu = Get-GuiPreferredPciGpu

        if (!$Gpu) {
            return "Failed - no PCI GPU found"
        }

        $RegPath = "HKLM:\SYSTEM\CurrentControlSet\Enum\$($Gpu.PNPDeviceID)\Device Parameters\Interrupt Management\MessageSignaledInterruptProperties"
        $AffinityPath = "HKLM:\SYSTEM\CurrentControlSet\Enum\$($Gpu.PNPDeviceID)\Device Parameters\Interrupt Management\Affinity Policy"
        $BackupDir = Join-Path $env:ProgramData "Orbit Tune\Backups"
        $BackupPath = Join-Path $BackupDir "gpu-msi-mode.json"
        New-Item -ItemType Directory -Path $BackupDir -Force | Out-Null

        # Older builds may have selected an integrated GPU first. Restore that device
        # before creating a new backup for the preferred discrete GPU.
        if (Test-Path -LiteralPath $BackupPath) {
            $ExistingState = Get-Content -LiteralPath $BackupPath -Raw | ConvertFrom-Json
            if ([string]$ExistingState.PnpDeviceId -ne [string]$Gpu.PNPDeviceID) {
                $OldRegPath = "HKLM:\SYSTEM\CurrentControlSet\Enum\$($ExistingState.PnpDeviceId)\Device Parameters\Interrupt Management\MessageSignaledInterruptProperties"
                $OldAffinityPath = "HKLM:\SYSTEM\CurrentControlSet\Enum\$($ExistingState.PnpDeviceId)\Device Parameters\Interrupt Management\Affinity Policy"
                Confirm-OrbitRegKey -Path $OldRegPath
                if ($ExistingState.MsiExisted) { New-ItemProperty -Path $OldRegPath -Name "MSISupported" -Value ([int]$ExistingState.MsiValue) -PropertyType DWord -Force | Out-Null }
                else { Remove-ItemProperty -Path $OldRegPath -Name "MSISupported" -ErrorAction SilentlyContinue }
                if ($ExistingState.LimitExisted) { New-ItemProperty -Path $OldRegPath -Name "MessageNumberLimit" -Value ([int]$ExistingState.LimitValue) -PropertyType DWord -Force | Out-Null }
                else { Remove-ItemProperty -Path $OldRegPath -Name "MessageNumberLimit" -ErrorAction SilentlyContinue }
                if ($ExistingState.PSObject.Properties.Name -contains 'PriorityExisted') {
                    Confirm-OrbitRegKey -Path $OldAffinityPath
                    if ($ExistingState.PriorityExisted) { New-ItemProperty -Path $OldAffinityPath -Name "DevicePriority" -Value ([int]$ExistingState.PriorityValue) -PropertyType DWord -Force | Out-Null }
                    else { Remove-ItemProperty -Path $OldAffinityPath -Name "DevicePriority" -ErrorAction SilentlyContinue }
                }
                Remove-Item -LiteralPath $BackupPath -Force
            }
        }

        if (!(Test-Path -LiteralPath $BackupPath)) {
            $Key = Get-Item -Path $RegPath -ErrorAction SilentlyContinue
            $Names = if ($Key) { @($Key.GetValueNames()) } else { @() }
            $AffinityKey = Get-Item -Path $AffinityPath -ErrorAction SilentlyContinue
            $AffinityNames = if ($AffinityKey) { @($AffinityKey.GetValueNames()) } else { @() }
            [pscustomobject]@{
                PnpDeviceId = [string]$Gpu.PNPDeviceID
                MsiExisted = $Names -contains 'MSISupported'
                MsiValue = if ($Names -contains 'MSISupported') { $Key.GetValue('MSISupported') } else { $null }
                LimitExisted = $Names -contains 'MessageNumberLimit'
                LimitValue = if ($Names -contains 'MessageNumberLimit') { $Key.GetValue('MessageNumberLimit') } else { $null }
                PriorityExisted = $AffinityNames -contains 'DevicePriority'
                PriorityValue = if ($AffinityNames -contains 'DevicePriority') { $AffinityKey.GetValue('DevicePriority') } else { $null }
            } | ConvertTo-Json | Set-Content -LiteralPath $BackupPath -Encoding UTF8
        }
        else {
            # Migrate backups made by older Orbit builds before changing interrupt priority.
            $State = Get-Content -LiteralPath $BackupPath -Raw | ConvertFrom-Json
            if ($State.PSObject.Properties.Name -notcontains 'PriorityExisted') {
                $AffinityKey = Get-Item -Path $AffinityPath -ErrorAction SilentlyContinue
                $AffinityNames = if ($AffinityKey) { @($AffinityKey.GetValueNames()) } else { @() }
                $State | Add-Member -NotePropertyName PriorityExisted -NotePropertyValue ($AffinityNames -contains 'DevicePriority')
                $State | Add-Member -NotePropertyName PriorityValue -NotePropertyValue $(if ($AffinityNames -contains 'DevicePriority') { $AffinityKey.GetValue('DevicePriority') } else { $null })
                $State | ConvertTo-Json | Set-Content -LiteralPath $BackupPath -Encoding UTF8
            }

            # Undo the old Orbit build's forced one-message cap before applying the corrected profile.
            if ($State.LimitExisted) { New-ItemProperty -Path $RegPath -Name "MessageNumberLimit" -Value ([int]$State.LimitValue) -PropertyType DWord -Force | Out-Null }
            else { Remove-ItemProperty -Path $RegPath -Name "MessageNumberLimit" -ErrorAction SilentlyContinue }
        }

        Confirm-OrbitRegKey -Path $RegPath
        Confirm-OrbitRegKey -Path $AffinityPath

        New-ItemProperty -Path $RegPath -Name "MSISupported" -PropertyType DWord -Value 1 -Force | Out-Null
        New-ItemProperty -Path $AffinityPath -Name "DevicePriority" -PropertyType DWord -Value 3 -Force | Out-Null

        Write-Log "GUI enabled MSI mode and High interrupt priority for GPU: $($Gpu.Name)"
        return "Success - MSI mode and High interrupt priority enabled for $($Gpu.Name). Restart required."
    }
    catch {
        Write-Log "GUI GPU MSI mode failed: $($_.Exception.Message)" "ERROR"
        return "Failed: $($_.Exception.Message)"
    }
}

function Restore-GuiGpuMsiMode {
    if (!(Assert-Admin)) { return "Failed - run the app as Administrator" }
    try {
        $BackupPath = Join-Path $env:ProgramData "Orbit Tune\Backups\gpu-msi-mode.json"
        if (!(Test-Path -LiteralPath $BackupPath)) { return "Failed - no Orbit Tune MSI Mode backup was found." }
        $State = Get-Content -LiteralPath $BackupPath -Raw | ConvertFrom-Json
        $RegPath = "HKLM:\SYSTEM\CurrentControlSet\Enum\$($State.PnpDeviceId)\Device Parameters\Interrupt Management\MessageSignaledInterruptProperties"
        $AffinityPath = "HKLM:\SYSTEM\CurrentControlSet\Enum\$($State.PnpDeviceId)\Device Parameters\Interrupt Management\Affinity Policy"
        if (!(Test-Path -LiteralPath $RegPath)) { New-Item -Path $RegPath -Force | Out-Null }
        if (!(Test-Path -LiteralPath $AffinityPath)) { New-Item -Path $AffinityPath -Force | Out-Null }
        if ($State.MsiExisted) { New-ItemProperty -Path $RegPath -Name "MSISupported" -Value ([int]$State.MsiValue) -PropertyType DWord -Force | Out-Null }
        else { Remove-ItemProperty -Path $RegPath -Name "MSISupported" -ErrorAction SilentlyContinue }
        if ($State.LimitExisted) { New-ItemProperty -Path $RegPath -Name "MessageNumberLimit" -Value ([int]$State.LimitValue) -PropertyType DWord -Force | Out-Null }
        else { Remove-ItemProperty -Path $RegPath -Name "MessageNumberLimit" -ErrorAction SilentlyContinue }
        if ($State.PSObject.Properties.Name -contains 'PriorityExisted') {
            if ($State.PriorityExisted) { New-ItemProperty -Path $AffinityPath -Name "DevicePriority" -Value ([int]$State.PriorityValue) -PropertyType DWord -Force | Out-Null }
            else { Remove-ItemProperty -Path $AffinityPath -Name "DevicePriority" -ErrorAction SilentlyContinue }
        }
        Remove-Item -LiteralPath $BackupPath -Force
        Write-Log "GUI restored the saved GPU MSI mode and interrupt-priority values"
        return "Success - the previous GPU interrupt settings and priority were restored. Restart required."
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Get-GuiGpuMsiStatus {
    try {
        $Gpu = Get-GuiPreferredPciGpu

        if (!$Gpu) {
            return "No PCI GPU found."
        }

        $RegPath = "HKLM:\SYSTEM\CurrentControlSet\Enum\$($Gpu.PNPDeviceID)\Device Parameters\Interrupt Management\MessageSignaledInterruptProperties"
        $AffinityPath = "HKLM:\SYSTEM\CurrentControlSet\Enum\$($Gpu.PNPDeviceID)\Device Parameters\Interrupt Management\Affinity Policy"
        $Value = (Get-ItemProperty -Path $RegPath -Name "MSISupported" -ErrorAction SilentlyContinue).MSISupported
        $Priority = (Get-ItemProperty -Path $AffinityPath -Name "DevicePriority" -ErrorAction SilentlyContinue).DevicePriority

        if ($Value -eq 1 -and $Priority -eq 3) {
            return "MSI mode and High interrupt priority appear enabled for $($Gpu.Name)."
        }
        if ($Value -eq 1) {
            return "MSI mode is enabled for $($Gpu.Name), but interrupt priority is not set to High."
        }

        return "MSI mode does not appear enabled for $($Gpu.Name)."
    }
    catch {
        return "Failed: $($_.Exception.Message)"
    }
}

function Apply-GuiNvidiaBestProfileHelper {
    try {
        $Gpu = Get-CimInstance Win32_VideoController |
            Where-Object { $_.Name -match "NVIDIA" } |
            Select-Object -First 1

        if (!$Gpu) {
            return "No NVIDIA GPU detected. This helper is for NVIDIA systems."
        }

        try { Start-Process "nvcplui.exe" -ErrorAction SilentlyContinue } catch {}

        return @"
NVIDIA GPU detected: $($Gpu.Name)

Opened NVIDIA Control Panel if available.

Recommended global/profile settings for gaming:

Manage 3D settings:
- Power management mode: Prefer maximum performance
- Low Latency Mode: On or Ultra, test both
- Shader Cache Size: Driver Default or Unlimited
- Texture filtering - Quality: High performance
- Threaded optimisation: Auto
- Vertical sync: Off, unless you use G-Sync/FreeSync with a frame cap
- Max Frame Rate: Use only if you want a cap
- Preferred refresh rate: Highest available
- OpenGL rendering GPU: Your NVIDIA GPU

Display:
- Set highest refresh rate
- Use native resolution
- Enable G-Sync if your monitor supports it

Full automatic driver profile applying requires NVIDIA Profile Inspector/NVAPI.
This app does not silently write NVIDIA binary driver profiles yet.
"@
    }
    catch {
        return "Failed: $($_.Exception.Message)"
    }
}


function Set-GuiAllDisplaysMaxRefreshRate {
    try {
        Add-Type @"
using System;
using System.Runtime.InteropServices;
public class SlxdeDisplay {
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Ansi)]
    public struct DEVMODE {
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmDeviceName;
        public short dmSpecVersion; public short dmDriverVersion; public short dmSize; public short dmDriverExtra;
        public int dmFields; public int dmPositionX; public int dmPositionY; public int dmDisplayOrientation; public int dmDisplayFixedOutput;
        public short dmColor; public short dmDuplex; public short dmYResolution; public short dmTTOption; public short dmCollate;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmFormName;
        public short dmLogPixels; public int dmBitsPerPel; public int dmPelsWidth; public int dmPelsHeight; public int dmDisplayFlags; public int dmDisplayFrequency;
        public int dmICMMethod; public int dmICMIntent; public int dmMediaType; public int dmDitherType; public int dmReserved1; public int dmReserved2; public int dmPanningWidth; public int dmPanningHeight;
    }
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Ansi)]
    public struct DISPLAY_DEVICE {
        public int cb;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string DeviceName;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceString;
        public int StateFlags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceID;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceKey;
    }
    [DllImport("user32.dll", CharSet = CharSet.Ansi)] public static extern bool EnumDisplayDevices(string lpDevice, uint iDevNum, ref DISPLAY_DEVICE lpDisplayDevice, uint dwFlags);
    [DllImport("user32.dll", CharSet = CharSet.Ansi)] public static extern bool EnumDisplaySettings(string deviceName, int modeNum, ref DEVMODE devMode);
    [DllImport("user32.dll", CharSet = CharSet.Ansi)] public static extern int ChangeDisplaySettingsEx(string lpszDeviceName, ref DEVMODE lpDevMode, IntPtr hwnd, int dwflags, IntPtr lParam);
}
"@ -ErrorAction SilentlyContinue

        $Changed = @()
        $Notes = @()
        $ENUM_CURRENT_SETTINGS = -1
        $CDS_UPDATEREGISTRY = 1
        $CDS_NORESET = 0x10000000
        $CDS_RESET = 0x40000000

        for ($i = 0; $i -lt 16; $i++) {
            $dev = New-Object SlxdeDisplay+DISPLAY_DEVICE
            $dev.cb = [Runtime.InteropServices.Marshal]::SizeOf($dev)
            if (-not [SlxdeDisplay]::EnumDisplayDevices($null, [uint32]$i, [ref]$dev, 0)) { continue }
            if (($dev.StateFlags -band 1) -ne 1) { continue }

            $cur = New-Object SlxdeDisplay+DEVMODE
            $cur.dmSize = [Runtime.InteropServices.Marshal]::SizeOf($cur)
            if (-not [SlxdeDisplay]::EnumDisplaySettings($dev.DeviceName, $ENUM_CURRENT_SETTINGS, [ref]$cur)) { continue }

            $best = $null
            for ($m = 0; $m -lt 512; $m++) {
                $mode = New-Object SlxdeDisplay+DEVMODE
                $mode.dmSize = [Runtime.InteropServices.Marshal]::SizeOf($mode)
                if (-not [SlxdeDisplay]::EnumDisplaySettings($dev.DeviceName, $m, [ref]$mode)) { break }

                if ($mode.dmPelsWidth -eq $cur.dmPelsWidth -and $mode.dmPelsHeight -eq $cur.dmPelsHeight -and $mode.dmBitsPerPel -eq $cur.dmBitsPerPel) {
                    if ($null -eq $best -or $mode.dmDisplayFrequency -gt $best.dmDisplayFrequency) { $best = $mode }
                }
            }

            if ($null -eq $best -or $best.dmDisplayFrequency -le $cur.dmDisplayFrequency) {
                $Notes += "$($dev.DeviceString): already max/current at $($cur.dmDisplayFrequency)Hz"
                continue
            }

            $result = [SlxdeDisplay]::ChangeDisplaySettingsEx($dev.DeviceName, [ref]$best, [IntPtr]::Zero, $CDS_UPDATEREGISTRY -bor $CDS_NORESET, [IntPtr]::Zero)
            if ($result -eq 0) { $Changed += "$($dev.DeviceString): $($cur.dmDisplayFrequency)Hz -> $($best.dmDisplayFrequency)Hz" }
            else { $Notes += "$($dev.DeviceString): failed code $result" }
        }

        $dummy = New-Object SlxdeDisplay+DEVMODE
        $dummy.dmSize = [Runtime.InteropServices.Marshal]::SizeOf($dummy)
        [void][SlxdeDisplay]::ChangeDisplaySettingsEx($null, [ref]$dummy, [IntPtr]::Zero, $CDS_RESET, [IntPtr]::Zero)

        if ($Changed.Count -eq 0) {
            return "Max refresh check complete. No changes made.`n`n$($Notes -join "`n")"
        }

        Write-Log "GUI max refresh applied: $($Changed -join '; ')"
        return "Max refresh applied:`n`n$($Changed -join "`n")`n`nNotes:`n$($Notes -join "`n")"
    }
    catch {
        return "Failed: $($_.Exception.Message)"
    }
}


function Enable-GuiRightClickEndTask {
    try {
        Save-OrbitSettingBackup -Name 'end-task' -Values @('HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced\TaskbarDeveloperSettings|TaskbarEndTask')
        Set-OrbitRegDword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced\TaskbarDeveloperSettings' 'TaskbarEndTask' 1
        Write-Log "GUI enabled right-click End Task"
        return "Success - right-click End Task enabled. Restart Explorer or restart PC if it does not appear."
    }
    catch {
        Write-Log "GUI right-click End Task failed: $($_.Exception.Message)" "ERROR"
        return "Failed: $($_.Exception.Message)"
    }
}

function Restore-GuiRightClickEndTask {
    param([switch]$OnlyIfBackedUp)
    try {
        return Invoke-OrbitSettingRestore -Name 'end-task' -Label 'right-click End Task' -OnlyIfBackedUp:$OnlyIfBackedUp -Fallback {
            Remove-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced\TaskbarDeveloperSettings" -Name "TaskbarEndTask" -ErrorAction SilentlyContinue
        }
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Set-GuiExplorerThisPC {
    try {
        Save-OrbitSettingBackup -Name 'explorer-launch' -Values @('HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced|LaunchTo')
        Set-OrbitRegDword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' 'LaunchTo' 1
        Write-Log "GUI set Explorer to This PC"
        return "Success - File Explorer now opens to This PC"
    }
    catch {
        Write-Log "GUI Explorer This PC failed: $($_.Exception.Message)" "ERROR"
        return "Failed: $($_.Exception.Message)"
    }
}

function Restore-GuiExplorerHome {
    param([switch]$OnlyIfBackedUp)
    try {
        return Invoke-OrbitSettingRestore -Name 'explorer-launch' -Label 'Explorer start page' -OnlyIfBackedUp:$OnlyIfBackedUp -Fallback {
            Remove-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" -Name "LaunchTo" -ErrorAction SilentlyContinue
        }
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Set-GuiFastMenuDelay {
    try {
        Save-OrbitSettingBackup -Name 'menu-delay' -Values @('HKCU:\Control Panel\Desktop|MenuShowDelay')
        Set-OrbitRegString 'HKCU:\Control Panel\Desktop' 'MenuShowDelay' '50'
        Update-OrbitLiveSetting 'menu-delay'
        Write-Log "GUI reduced menu delay"
        return "Success - menu delay reduced."
    }
    catch {
        Write-Log "GUI menu delay failed: $($_.Exception.Message)" "ERROR"
        return "Failed: $($_.Exception.Message)"
    }
}

function Restore-GuiMenuDelay {
    param([switch]$OnlyIfBackedUp)
    try {
        return Invoke-OrbitSettingRestore -Name 'menu-delay' -Label 'menu delay' -OnlyIfBackedUp:$OnlyIfBackedUp -Fallback {
            Set-OrbitRegString 'HKCU:\Control Panel\Desktop' 'MenuShowDelay' '400'
        }
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Disable-GuiStartupAppsDelay {
    try {
        Save-OrbitSettingBackup -Name 'startup-delay' -Values @('HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Serialize|StartupDelayInMSec')
        Set-OrbitRegDword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Serialize' 'StartupDelayInMSec' 0
        Write-Log "GUI disabled startup apps delay"
        return "Success - startup apps delay disabled"
    }
    catch {
        Write-Log "GUI startup delay failed: $($_.Exception.Message)" "ERROR"
        return "Failed: $($_.Exception.Message)"
    }
}

function Restore-GuiStartupAppsDelay {
    param([switch]$OnlyIfBackedUp)
    try {
        return Invoke-OrbitSettingRestore -Name 'startup-delay' -Label 'startup app delay' -OnlyIfBackedUp:$OnlyIfBackedUp -Fallback {
            Remove-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Serialize" -Name "StartupDelayInMSec" -ErrorAction SilentlyContinue
        }
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Open-GuiStartupAppsSettings {
    try {
        Start-Process "ms-settings:startupapps"
        Write-Log "GUI opened startup apps settings"
        return "Opened Startup Apps settings"
    }
    catch {
        return "Failed: $($_.Exception.Message)"
    }
}

function Restart-GuiExplorer {
    try {
        Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
        Start-Process explorer.exe
        Write-Log "GUI restarted Explorer"
        return "Success - Explorer restarted"
    }
    catch {
        return "Failed: $($_.Exception.Message)"
    }
}


function Get-GuiGpuMsiStatusShort {
    try {
        $Gpu = Get-GuiPreferredPciGpu

        if (!$Gpu) {
            return "Unknown - no PCI GPU found"
        }

        $RegPath = "HKLM:\SYSTEM\CurrentControlSet\Enum\$($Gpu.PNPDeviceID)\Device Parameters\Interrupt Management\MessageSignaledInterruptProperties"
        $AffinityPath = "HKLM:\SYSTEM\CurrentControlSet\Enum\$($Gpu.PNPDeviceID)\Device Parameters\Interrupt Management\Affinity Policy"
        $Value = (Get-ItemProperty -Path $RegPath -Name "MSISupported" -ErrorAction SilentlyContinue).MSISupported
        $Priority = (Get-ItemProperty -Path $AffinityPath -Name "DevicePriority" -ErrorAction SilentlyContinue).DevicePriority

        if ($Value -eq 1 -and $Priority -eq 3) {
            return "Enabled + High priority - $($Gpu.Name)"
        }
        if ($Value -eq 1) {
            return "Enabled - priority default - $($Gpu.Name)"
        }

        return "Not Enabled - $($Gpu.Name)"
    }
    catch {
        return "Unknown"
    }
}


function Apply-GuiNvidiaDriverSettings {
    return Apply-GuiNvidiaControlPanelOptimisation
}

function Get-SlxdeNvidiaProfileInspectorSource {
    $Candidates = @(
        (Join-Path (Split-Path $PSScriptRoot -Parent) "Tools\NvidiaProfileInspector"),
        (Join-Path $PSScriptRoot "Tools\NvidiaProfileInspector")
    )

    foreach ($Candidate in $Candidates) {
        if (Test-Path (Join-Path $Candidate "nvidiaProfileInspector.exe")) {
            return $Candidate
        }
    }

    throw "The NVIDIA profile component is missing. Re-extract the complete Orbit Tune package and try again."
}

function Initialize-SlxdeNvidiaProfileInspector {
    $Source = Get-SlxdeNvidiaProfileInspectorSource
    $SourceExe = Join-Path $Source "nvidiaProfileInspector.exe"
    $ExpectedHash = "1ebd8129b3c564bf226291fb3344819fd59668066f0c5e03334a69a04a62859e"
    $ActualHash = (Get-FileHash -LiteralPath $SourceExe -Algorithm SHA256).Hash.ToLowerInvariant()

    if ($ActualHash -ne $ExpectedHash) {
        throw "The NVIDIA profile component failed its integrity check. Re-download the official Orbit Tune package."
    }

    $WorkDir = Join-Path $env:ProgramData "Orbit Tune\NvidiaProfileInspector\3.0.2.1"
    New-Item -ItemType Directory -Path $WorkDir -Force | Out-Null

    foreach ($Name in @(
        "nvidiaProfileInspector.exe",
        "nvidiaProfileInspector.exe.config",
        "Reference.xml",
        "SlxdeCompetitiveProfile.nip",
        "ResetBaseProfile.nip",
        "LICENSE.txt",
        "THIRD-PARTY-NOTICE.txt"
    )) {
        $SourceFile = Join-Path $Source $Name
        if (!(Test-Path -LiteralPath $SourceFile)) {
            throw "Required NVIDIA profile file is missing: $Name"
        }

        Copy-Item -LiteralPath $SourceFile -Destination (Join-Path $WorkDir $Name) -Force
    }

    return $WorkDir
}

function Invoke-SlxdeNvidiaProfileInspector {
    param(
        [Parameter(Mandatory = $true)][string]$WorkDir,
        [Parameter(Mandatory = $true)][string]$Arguments,
        [int]$TimeoutMilliseconds = 60000
    )

    $Exe = Join-Path $WorkDir "nvidiaProfileInspector.exe"
    $Process = Start-Process -FilePath $Exe -ArgumentList $Arguments -WorkingDirectory $WorkDir -PassThru -WindowStyle Hidden

    if (!$Process.WaitForExit($TimeoutMilliseconds)) {
        try { Stop-Process -Id $Process.Id -Force -ErrorAction SilentlyContinue } catch {}
        throw "NVIDIA Profile Inspector timed out before the driver profile was saved."
    }

    if ($Process.ExitCode -ne 0) {
        throw "NVIDIA Profile Inspector returned exit code $($Process.ExitCode)."
    }
}

function Export-SlxdeNvidiaProfileSnapshot {
    param(
        [Parameter(Mandatory = $true)][string]$WorkDir,
        [Parameter(Mandatory = $true)][string]$Destination
    )

    Get-ChildItem -LiteralPath $WorkDir -Filter "CustomProfiles_*.nip" -File -ErrorAction SilentlyContinue |
        ForEach-Object { Remove-Item -LiteralPath $_.FullName -Force -ErrorAction SilentlyContinue }

    Invoke-SlxdeNvidiaProfileInspector -WorkDir $WorkDir -Arguments "-exportCustomized"

    $Export = Get-ChildItem -LiteralPath $WorkDir -Filter "CustomProfiles_*.nip" -File -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTimeUtc -Descending |
        Select-Object -First 1

    if (!$Export) {
        throw "The current NVIDIA driver profile could not be backed up. Nothing was changed."
    }

    $DestinationDir = Split-Path $Destination -Parent
    New-Item -ItemType Directory -Path $DestinationDir -Force | Out-Null
    Copy-Item -LiteralPath $Export.FullName -Destination $Destination -Force
    Remove-Item -LiteralPath $Export.FullName -Force -ErrorAction SilentlyContinue
}

function Test-SlxdeNvidiaCompetitiveProfile {
    param([Parameter(Mandatory = $true)][string]$SnapshotPath)

    [xml]$Xml = Get-Content -LiteralPath $SnapshotPath -Raw
    $Expected = @(
        @{ Id = "274197361"; Value = "1" },
        @{ Id = "6600001"; Value = "1" },
        @{ Id = "13510289"; Value = "20" },
        @{ Id = "1675263"; Value = "1" },
        @{ Id = "11306135"; Value = "4294967295" },
        @{ Id = "277041154"; Value = "0" },
        @{ Id = "15151633"; Value = "1" },
        @{ Id = "3066610"; Value = "1" }
    )

    $BaseProfile = @($Xml.ArrayOfProfile.Profile) |
        Where-Object { [string]$_.ProfileName -eq "Base Profile" } |
        Select-Object -First 1

    if (!$BaseProfile) {
        return $false
    }

    $WrittenSettings = @($BaseProfile.Settings.ProfileSetting)
    foreach ($Setting in $Expected) {
        $Match = $WrittenSettings | Where-Object {
            [string]$_.SettingID -eq $Setting.Id -and
            [string]$_.SettingValue -eq $Setting.Value
        } | Select-Object -First 1

        if (!$Match) {
            return $false
        }
    }

    return $true
}

function Apply-GuiNvidiaControlPanelOptimisation {
    try {
        $Json = Set-GuiNvidiaGamingProfileState -Enabled $true
        $Result = $Json | ConvertFrom-Json
        return [string]$Result.message
    }
    catch {
        return "NVIDIA optimisation failed: $($_.Exception.Message)"
    }
}

function Restore-GuiNvidiaControlPanelProfile {
    try {
        $Json = Set-GuiNvidiaGamingProfileState -Enabled $false
        $Result = $Json | ConvertFrom-Json
        return [string]$Result.message
    }
    catch {
        return "NVIDIA profile restore failed: $($_.Exception.Message)"
    }
}

function Get-OrbitNvidiaControlDefinitions {
    return @(
        [pscustomobject]@{ id='power-management'; name='Maximum performance power mode'; description='Keeps the NVIDIA GPU at higher clocks while 3D applications are running. Best used on desktops or manually per game on hot laptops.'; icon='bolt'; settingName='Power management mode'; settingId='274197361'; targetValue='1'; targetLabel='Prefer maximum performance' },
        [pscustomobject]@{ id='refresh-rate'; name='Highest available refresh rate'; description='Makes the NVIDIA driver prefer the highest refresh rate exposed for each game.'; icon='monitor'; settingName='Preferred refresh rate'; settingId='6600001'; targetValue='1'; targetLabel='Highest available' },
        [pscustomobject]@{ id='texture-quality'; name='High-performance texture filtering'; description="Uses NVIDIA's performance texture-filtering preset globally. Image quality can be slightly reduced."; icon='gpu'; settingName='Texture filtering - Quality'; settingId='13510289'; targetValue='20'; targetLabel='High performance' },
        [pscustomobject]@{ id='shader-cache'; name='Enable shader cache'; description='Allows compiled shaders to be cached so supported games can avoid repeated compilation stutter.'; icon='disk'; settingName='Shader Cache'; settingId='1675263'; targetValue='1'; targetLabel='Enabled' },
        [pscustomobject]@{ id='shader-cache-size'; name='Unlimited shader cache size'; description='Removes the NVIDIA driver cache-size cap. Use Driver Default instead if storage space is tight.'; icon='disk'; settingName='Shader disk cache maximum size'; settingId='11306135'; targetValue='4294967295'; targetLabel='Unlimited' },
        [pscustomobject]@{ id='fps-limiter'; name='Disable NVIDIA driver FPS cap'; description='Leaves frame limiting to the game, Reflex, or a dedicated per-game limiter.'; icon='games'; settingName='Frame Rate Limiter'; settingId='277041154'; targetValue='0'; targetLabel='Disabled' },
        [pscustomobject]@{ id='vsync'; name='Force V-Sync off'; description='Forces the global NVIDIA profile to keep V-Sync off. Leave this unmanaged if you use a G-SYNC setup that relies on driver V-Sync.'; icon='monitor'; settingName='Vertical Sync'; settingId='11041231'; targetValue='138504007'; targetLabel='Off' },
        [pscustomobject]@{ id='anisotropic-sample'; name='Anisotropic sample optimisation'; description='Reduces some texture-filtering work for a small performance gain with a possible quality trade-off.'; icon='gpu'; settingName='Texture filtering - Anisotropic sample optimization'; settingId='15151633'; targetValue='1'; targetLabel='Enabled' },
        [pscustomobject]@{ id='trilinear-optimisation'; name='Trilinear optimisation'; description='Allows the NVIDIA driver to use performance-oriented trilinear filtering optimisations.'; icon='gpu'; settingName='Texture filtering - Trilinear optimization'; settingId='3066610'; targetValue='1'; targetLabel='Enabled' }
    )
}

function Test-OrbitNvidiaLaptop {
    if (Get-Command Test-IsLaptop -ErrorAction SilentlyContinue) {
        try { return [bool](Test-IsLaptop) } catch { }
    }

    try {
        $Chassis = @(Get-CimInstance -ClassName Win32_SystemEnclosure -ErrorAction Stop).ChassisTypes
        if (@($Chassis | Where-Object { $_ -in @(8,9,10,14,30,31,32) }).Count -gt 0) { return $true }
    }
    catch { }

    try {
        if (Get-CimInstance -ClassName Win32_Battery -ErrorAction SilentlyContinue) { return $true }
    }
    catch { }

    return $false
}

function Get-OrbitNvidiaGamingProfileIds {
    param([bool]$IsLaptop)

    # Leave Low Latency Mode / max pre-rendered frames, V-Sync, DLSS, G-SYNC
    # and ReBAR game-controlled. NVIDIA Reflex should win where supported.
    $Ids = @(
        'refresh-rate',
        'texture-quality',
        'shader-cache',
        'shader-cache-size',
        'fps-limiter',
        'anisotropic-sample',
        'trilinear-optimisation'
    )
    if (!$IsLaptop) {
        $Ids = @('power-management') + $Ids
    }
    return $Ids
}

function Get-OrbitNvidiaGamingProfileMarkerPath {
    return (Join-Path (Get-OrbitNvidiaManagedRoot) 'gaming-profile.json')
}

function Get-OrbitNvidiaGamingProfileAddedIds {
    $Path = Get-OrbitNvidiaGamingProfileMarkerPath
    if (!(Test-Path -LiteralPath $Path)) { return @() }
    try {
        $Data = Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json
        return @($Data.addedIds | ForEach-Object { [string]$_ })
    }
    catch { return @() }
}

function Save-OrbitNvidiaGamingProfileMarker {
    param(
        [Parameter(Mandatory=$true)][string[]]$AddedIds,
        [Parameter(Mandatory=$true)][bool]$IsLaptop
    )
    $Data = [pscustomobject]@{
        addedIds = @($AddedIds | Select-Object -Unique)
        device = if ($IsLaptop) { 'laptop' } else { 'desktop' }
        savedUtc = (Get-Date).ToUniversalTime().ToString('o')
    }
    [System.IO.File]::WriteAllText(
        (Get-OrbitNvidiaGamingProfileMarkerPath),
        ($Data | ConvertTo-Json -Depth 4 -Compress),
        [System.Text.UTF8Encoding]::new($false)
    )
}

function Get-OrbitNvidiaManagedRoot {
    $Root = Join-Path $env:ProgramData 'Orbit Tune\ManagedStates\Nvidia'
    New-Item -ItemType Directory -Path $Root -Force | Out-Null
    return $Root
}

function Get-OrbitNvidiaManagedIds {
    $Path = Join-Path (Get-OrbitNvidiaManagedRoot) 'managed.json'
    if (!(Test-Path -LiteralPath $Path)) { return @() }
    try { return @((Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json) | ForEach-Object { [string]$_ }) }
    catch { return @() }
}

function Get-OrbitNvidiaBaseSettingMap {
    param([Parameter(Mandatory=$true)][string]$SnapshotPath)
    $Map = @{}
    if (!(Test-Path -LiteralPath $SnapshotPath)) { return $Map }
    [xml]$Xml = Get-Content -LiteralPath $SnapshotPath -Raw
    $Base = @($Xml.ArrayOfProfile.Profile) | Where-Object { [string]$_.ProfileName -eq 'Base Profile' } | Select-Object -First 1
    if ($Base) {
        foreach ($Setting in @($Base.Settings.ProfileSetting)) {
            if ($null -ne $Setting -and ![string]::IsNullOrWhiteSpace([string]$Setting.SettingID)) {
                $Map[[string]$Setting.SettingID] = [string]$Setting.SettingValue
            }
        }
    }
    return $Map
}

function New-OrbitNvidiaManagedProfile {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [Parameter(Mandatory=$true)][string[]]$ManagedIds
    )
    $Definitions = @(Get-OrbitNvidiaControlDefinitions | Where-Object { $ManagedIds -contains $_.id })
    $Lines = [System.Collections.Generic.List[string]]::new()
    [void]$Lines.Add('<?xml version="1.0" encoding="utf-8"?>')
    [void]$Lines.Add('<ArrayOfProfile><Profile><ProfileName>Base Profile</ProfileName><Executeables /><Settings>')
    foreach ($Definition in $Definitions) {
        $Name = [System.Security.SecurityElement]::Escape([string]$Definition.settingName)
        [void]$Lines.Add("<ProfileSetting><SettingNameInfo>$Name</SettingNameInfo><SettingID>$($Definition.settingId)</SettingID><SettingValue>$($Definition.targetValue)</SettingValue><ValueType>Dword</ValueType></ProfileSetting>")
    }
    [void]$Lines.Add('</Settings><ExecutableFindFiles /></Profile></ArrayOfProfile>')
    [System.IO.File]::WriteAllText($Path, ($Lines -join [Environment]::NewLine), [System.Text.UTF8Encoding]::new($false))
}

function Restore-OrbitNvidiaManagedBaseline {
    param(
        [Parameter(Mandatory=$true)][string]$WorkDir,
        [Parameter(Mandatory=$true)][string]$BaselinePath
    )
    $ResetPath = Join-Path $WorkDir 'ResetBaseProfile.nip'
    Invoke-SlxdeNvidiaProfileInspector -WorkDir $WorkDir -Arguments ('-silentImport -replaceImport "' + $ResetPath + '"')
    Invoke-SlxdeNvidiaProfileInspector -WorkDir $WorkDir -Arguments ('-silentImport -replaceImport "' + $BaselinePath + '"')
}

function Apply-OrbitNvidiaManagedIds {
    param(
        [Parameter(Mandatory=$true)][string]$WorkDir,
        [Parameter(Mandatory=$true)][string]$BaselinePath,
        [Parameter(Mandatory=$true)][string[]]$ManagedIds
    )
    Restore-OrbitNvidiaManagedBaseline -WorkDir $WorkDir -BaselinePath $BaselinePath
    if ($ManagedIds.Count -eq 0) { return }
    $ProfilePath = Join-Path (Get-OrbitNvidiaManagedRoot) 'managed-profile.nip'
    New-OrbitNvidiaManagedProfile -Path $ProfilePath -ManagedIds $ManagedIds
    Invoke-SlxdeNvidiaProfileInspector -WorkDir $WorkDir -Arguments ('-silentImport -mergeImport "' + $ProfilePath + '"')
}

function Test-OrbitNvidiaManagedState {
    param(
        [Parameter(Mandatory=$true)][string]$SnapshotPath,
        [Parameter(Mandatory=$true)][string]$BaselinePath,
        [Parameter(Mandatory=$true)][string[]]$ManagedIds
    )
    $Current = Get-OrbitNvidiaBaseSettingMap -SnapshotPath $SnapshotPath
    $Baseline = Get-OrbitNvidiaBaseSettingMap -SnapshotPath $BaselinePath
    foreach ($Definition in Get-OrbitNvidiaControlDefinitions) {
        $SettingId = [string]$Definition.settingId
        if ($ManagedIds -contains [string]$Definition.id) {
            if (!$Current.ContainsKey($SettingId) -or $Current[$SettingId] -ne [string]$Definition.targetValue) { return $false }
        }
        elseif ($Baseline.ContainsKey($SettingId)) {
            if (!$Current.ContainsKey($SettingId) -or $Current[$SettingId] -ne $Baseline[$SettingId]) { return $false }
        }
        elseif ($Current.ContainsKey($SettingId)) { return $false }
    }
    return $true
}

function Get-GuiNvidiaControlStateJson {
    param([string]$Message='NVIDIA driver controls scanned.')
    try {
        $Gpu = Get-CimInstance Win32_VideoController | Where-Object { $_.Name -match 'NVIDIA|GeForce|RTX|GTX' } | Select-Object -First 1
        if (!$Gpu) { return ([pscustomobject]@{ success=$false; available=$false; gpu=''; items=@(); profileEnabled=$false; isLaptop=$false; profileName=''; profileDescription=''; message='No NVIDIA GPU was detected.' } | ConvertTo-Json -Depth 6 -Compress) }
        $WorkDir = Initialize-SlxdeNvidiaProfileInspector
        $Root = Get-OrbitNvidiaManagedRoot
        $Snapshot = Join-Path $Root 'current-scan.nip'
        Export-SlxdeNvidiaProfileSnapshot -WorkDir $WorkDir -Destination $Snapshot
        $Map = Get-OrbitNvidiaBaseSettingMap -SnapshotPath $Snapshot
        $Managed = @(Get-OrbitNvidiaManagedIds)
        $IsLaptop = [bool](Test-OrbitNvidiaLaptop)
        $ProfileIds = @(Get-OrbitNvidiaGamingProfileIds -IsLaptop $IsLaptop)
        $MissingProfileIds = @($ProfileIds | Where-Object { $Managed -notcontains $_ })
        $ProfileEnabled = ($ProfileIds.Count -gt 0 -and $MissingProfileIds.Count -eq 0)
        $ProfileName = if ($IsLaptop) { 'Laptop gaming profile' } else { 'Desktop gaming profile' }
        $ProfileDescription = if ($IsLaptop) {
            'Applies the useful NVIDIA gaming defaults without globally forcing maximum-performance clocks, helping avoid unnecessary laptop heat.'
        }
        else {
            'Applies the useful NVIDIA gaming defaults including Prefer maximum performance for desktop gaming.'
        }

        $Items = foreach ($Definition in Get-OrbitNvidiaControlDefinitions) {
            $SettingId = [string]$Definition.settingId
            $HasValue = $Map.ContainsKey($SettingId)
            $Value = if ($HasValue) { [string]$Map[$SettingId] } else { '' }
            $Current = if (!$HasValue) { 'Driver default' } elseif ($Value -eq [string]$Definition.targetValue) { [string]$Definition.targetLabel } else { "Custom value ($Value)" }
            [pscustomobject]@{
                id=$Definition.id
                name=$Definition.name
                description=$Definition.description
                icon=$Definition.icon
                current=$Current
                target=$Definition.targetLabel
                managed=($Managed -contains [string]$Definition.id)
                recommended=($ProfileIds -contains [string]$Definition.id)
            }
        }
        Remove-Item -LiteralPath $Snapshot -Force -ErrorAction SilentlyContinue
        return ([pscustomobject]@{
            success=$true
            available=$true
            gpu=[string]$Gpu.Name
            items=@($Items)
            profileEnabled=$ProfileEnabled
            isLaptop=$IsLaptop
            profileName=$ProfileName
            profileDescription=$ProfileDescription
            message=$Message
        } | ConvertTo-Json -Depth 6 -Compress)
    }
    catch {
        return ([pscustomobject]@{ success=$false; available=$false; gpu='NVIDIA GPU'; items=@(); profileEnabled=$false; isLaptop=$false; profileName=''; profileDescription=''; message="NVIDIA driver controls unavailable: $($_.Exception.Message)" } | ConvertTo-Json -Depth 6 -Compress)
    }
}

function Set-GuiNvidiaControlState {
    param(
        [Parameter(Mandatory=$true)][string]$Setting,
        [Parameter(Mandatory=$true)][bool]$Enabled
    )
    $Definitions = @(Get-OrbitNvidiaControlDefinitions)
    $Definition = $Definitions | Where-Object { $_.id -eq $Setting } | Select-Object -First 1
    if (!$Definition) { return ([pscustomobject]@{ success=$false; available=$true; gpu='NVIDIA GPU'; items=@(); message='That NVIDIA control is not supported by this build.' } | ConvertTo-Json -Depth 6 -Compress) }
    try {
        $Gpu = Get-CimInstance Win32_VideoController | Where-Object { $_.Name -match 'NVIDIA|GeForce|RTX|GTX' } | Select-Object -First 1
        if (!$Gpu) { throw 'No NVIDIA GPU was detected.' }
        $WorkDir = Initialize-SlxdeNvidiaProfileInspector
        $Root = Get-OrbitNvidiaManagedRoot
        $BaselinePath = Join-Path $Root 'baseline.nip'
        $StatePath = Join-Path $Root 'managed.json'
        $Previous = @(Get-OrbitNvidiaManagedIds)

        if (!(Test-Path -LiteralPath $BaselinePath)) {
            if (!$Enabled) { return Get-GuiNvidiaControlStateJson -Message 'That NVIDIA setting was not managed by Orbit Tune.' }
            $LegacyMarker = Join-Path $env:ProgramData 'Orbit Tune\Backups\Nvidia\latest-backup.txt'
            $LegacyBackup = if (Test-Path -LiteralPath $LegacyMarker) { (Get-Content -LiteralPath $LegacyMarker -Raw).Trim() } else { '' }
            if ($LegacyBackup -and (Test-Path -LiteralPath $LegacyBackup)) {
                # Migrate the legacy one-click backup into the shared exact baseline, then
                # consume the old marker so it cannot become a stale restore source later.
                Copy-Item -LiteralPath $LegacyBackup -Destination $BaselinePath -Force
                Remove-Item -LiteralPath $LegacyMarker -Force -ErrorAction SilentlyContinue
            }
            else {
                if (Test-Path -LiteralPath $LegacyMarker) {
                    Remove-Item -LiteralPath $LegacyMarker -Force -ErrorAction SilentlyContinue
                }
                Export-SlxdeNvidiaProfileSnapshot -WorkDir $WorkDir -Destination $BaselinePath
                $BackupDir = Join-Path $env:ProgramData 'Orbit Tune\Backups\Nvidia'
                New-Item -ItemType Directory -Path $BackupDir -Force | Out-Null
                Copy-Item -LiteralPath $BaselinePath -Destination (Join-Path $BackupDir ("NvidiaProfile-Before-PerSetting-{0}.nip" -f (Get-Date -Format 'yyyyMMdd-HHmmss'))) -Force
            }
        }

        $Next = @($Previous | Where-Object { $_ -ne $Setting })
        if ($Enabled) { $Next += $Setting }
        $Next = @($Next | Select-Object -Unique)
        try {
            Apply-OrbitNvidiaManagedIds -WorkDir $WorkDir -BaselinePath $BaselinePath -ManagedIds $Next
            $VerifyPath = Join-Path $Root 'verify.nip'
            Export-SlxdeNvidiaProfileSnapshot -WorkDir $WorkDir -Destination $VerifyPath
            if (!(Test-OrbitNvidiaManagedState -SnapshotPath $VerifyPath -BaselinePath $BaselinePath -ManagedIds $Next)) { throw 'The NVIDIA driver did not retain the requested value.' }
            Remove-Item -LiteralPath $VerifyPath -Force -ErrorAction SilentlyContinue
        }
        catch {
            Apply-OrbitNvidiaManagedIds -WorkDir $WorkDir -BaselinePath $BaselinePath -ManagedIds $Previous
            throw
        }

        if ($Next.Count -gt 0) {
            [System.IO.File]::WriteAllText($StatePath, ($Next | ConvertTo-Json -Compress), [System.Text.UTF8Encoding]::new($false))
        }
        else {
            Remove-Item -LiteralPath $StatePath -Force -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath (Join-Path $Root 'managed-profile.nip') -Force -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath (Get-OrbitNvidiaGamingProfileMarkerPath) -Force -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $BaselinePath -Force -ErrorAction SilentlyContinue
        }
        $ResultMessage = if ($Enabled) { "$($Definition.name) applied and verified." } else { "$($Definition.name) restored to its saved baseline." }
        return Get-GuiNvidiaControlStateJson -Message $ResultMessage
    }
    catch {
        return ([pscustomobject]@{ success=$false; available=$true; gpu='NVIDIA GPU'; items=@(); message="NVIDIA setting failed: $($_.Exception.Message)" } | ConvertTo-Json -Depth 6 -Compress)
    }
}


function Set-GuiNvidiaGamingProfileState {
    param([Parameter(Mandatory=$true)][bool]$Enabled)

    try {
        $Gpu = Get-CimInstance Win32_VideoController |
            Where-Object { $_.Name -match 'NVIDIA|GeForce|RTX|GTX' } |
            Select-Object -First 1
        if (!$Gpu) { throw 'No NVIDIA GPU was detected.' }

        $WorkDir = Initialize-SlxdeNvidiaProfileInspector
        $Root = Get-OrbitNvidiaManagedRoot
        $BaselinePath = Join-Path $Root 'baseline.nip'
        $StatePath = Join-Path $Root 'managed.json'
        $Previous = @(Get-OrbitNvidiaManagedIds)
        $IsLaptop = [bool](Test-OrbitNvidiaLaptop)
        $ProfileIds = @(Get-OrbitNvidiaGamingProfileIds -IsLaptop $IsLaptop)

        if (!(Test-Path -LiteralPath $BaselinePath)) {
            $LegacyMarker = Join-Path $env:ProgramData 'Orbit Tune\Backups\Nvidia\latest-backup.txt'
            $LegacyBackup = if (Test-Path -LiteralPath $LegacyMarker) {
                (Get-Content -LiteralPath $LegacyMarker -Raw).Trim()
            }
            else { '' }

            if (!$Enabled) {
                # v0.23.3.48 and earlier could leave a legacy full-profile backup marker.
                # Honour it once so an upgrade never strands the user's old restore path.
                if ($LegacyBackup -and (Test-Path -LiteralPath $LegacyBackup)) {
                    Restore-OrbitNvidiaManagedBaseline -WorkDir $WorkDir -BaselinePath $LegacyBackup
                    Remove-Item -LiteralPath $LegacyMarker -Force -ErrorAction SilentlyContinue
                    return Get-GuiNvidiaControlStateJson -Message 'Your previous NVIDIA driver profile was restored from the legacy Orbit Tune backup.'
                }
                if (Test-Path -LiteralPath $LegacyMarker) {
                    Remove-Item -LiteralPath $LegacyMarker -Force -ErrorAction SilentlyContinue
                }
                return Get-GuiNvidiaControlStateJson -Message 'The NVIDIA gaming profile was not managed by Orbit Tune.'
            }

            if ($LegacyBackup -and (Test-Path -LiteralPath $LegacyBackup)) {
                # Migrate the old full-profile backup into the new shared baseline, then
                # consume the marker so future sessions capture a fresh baseline.
                Copy-Item -LiteralPath $LegacyBackup -Destination $BaselinePath -Force
                Remove-Item -LiteralPath $LegacyMarker -Force -ErrorAction SilentlyContinue
            }
            else {
                if (Test-Path -LiteralPath $LegacyMarker) {
                    Remove-Item -LiteralPath $LegacyMarker -Force -ErrorAction SilentlyContinue
                }
                Export-SlxdeNvidiaProfileSnapshot -WorkDir $WorkDir -Destination $BaselinePath
                $BackupDir = Join-Path $env:ProgramData 'Orbit Tune\Backups\Nvidia'
                New-Item -ItemType Directory -Path $BackupDir -Force | Out-Null
                Copy-Item -LiteralPath $BaselinePath -Destination (
                    Join-Path $BackupDir ("NvidiaProfile-Before-GamingProfile-{0}.nip" -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
                ) -Force
            }
        }

        if ($Enabled) {
            $ExistingAdded = @(Get-OrbitNvidiaGamingProfileAddedIds)
            $AddedNow = @($ProfileIds | Where-Object { $Previous -notcontains $_ })
            $ProfileAdded = @($ExistingAdded + $AddedNow | Select-Object -Unique)
            $Next = @($Previous + $ProfileIds | Select-Object -Unique)
        }
        else {
            $ProfileAdded = @(Get-OrbitNvidiaGamingProfileAddedIds)
            if ($ProfileAdded.Count -eq 0) {
                # Compatibility fallback for a profile applied before the marker existed.
                $ProfileAdded = @($ProfileIds)
            }
            $Next = @($Previous | Where-Object { $ProfileAdded -notcontains $_ })
        }

        try {
            Apply-OrbitNvidiaManagedIds -WorkDir $WorkDir -BaselinePath $BaselinePath -ManagedIds $Next
            $VerifyPath = Join-Path $Root 'verify-profile.nip'
            Export-SlxdeNvidiaProfileSnapshot -WorkDir $WorkDir -Destination $VerifyPath
            if (!(Test-OrbitNvidiaManagedState -SnapshotPath $VerifyPath -BaselinePath $BaselinePath -ManagedIds $Next)) {
                throw 'The NVIDIA driver did not retain the complete gaming profile.'
            }
            Remove-Item -LiteralPath $VerifyPath -Force -ErrorAction SilentlyContinue
        }
        catch {
            Apply-OrbitNvidiaManagedIds -WorkDir $WorkDir -BaselinePath $BaselinePath -ManagedIds $Previous
            throw
        }

        if ($Next.Count -gt 0) {
            [System.IO.File]::WriteAllText(
                $StatePath,
                ($Next | ConvertTo-Json -Compress),
                [System.Text.UTF8Encoding]::new($false)
            )
        }
        else {
            Remove-Item -LiteralPath $StatePath -Force -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath (Join-Path $Root 'managed-profile.nip') -Force -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $BaselinePath -Force -ErrorAction SilentlyContinue
        }

        if ($Enabled) {
            Save-OrbitNvidiaGamingProfileMarker -AddedIds $ProfileAdded -IsLaptop $IsLaptop
        }
        else {
            Remove-Item -LiteralPath (Get-OrbitNvidiaGamingProfileMarkerPath) -Force -ErrorAction SilentlyContinue
        }

        if ($Enabled) {
            $Mode = if ($IsLaptop) { 'laptop-aware' } else { 'desktop maximum-performance' }
            $Message = "NVIDIA gaming optimisation applied and verified ($Mode profile)."
        }
        else {
            $Message = 'NVIDIA gaming optimisation restored to the saved driver baseline.'
        }

        return Get-GuiNvidiaControlStateJson -Message $Message
    }
    catch {
        return ([pscustomobject]@{
            success=$false
            available=$true
            gpu='NVIDIA GPU'
            items=@()
            profileEnabled=$false
            isLaptop=$false
            profileName=''
            profileDescription=''
            message="NVIDIA gaming optimisation failed: $($_.Exception.Message)"
        } | ConvertTo-Json -Depth 6 -Compress)
    }
}
