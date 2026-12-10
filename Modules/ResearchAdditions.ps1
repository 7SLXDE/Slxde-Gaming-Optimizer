# =====================================================
# ResearchAdditions.ps1
# Hardware-aware, additive gaming checks and session tools.
# Every diagnostic in this module is read-only unless its name explicitly
# says Open, Pause or Resume.
# =====================================================

function Format-OrbitStatusLine {
    param([string]$Label, [object]$Value)
    $text = if ($null -eq $Value -or [string]::IsNullOrWhiteSpace([string]$Value)) { 'Unknown' } else { [string]$Value }
    return ('{0}: {1}' -f $Label, $text)
}

function Get-GuiDisplayHealth {
    try {
        $lines = New-Object System.Collections.Generic.List[string]
        $lines.Add('Display Health')
        $lines.Add('')

        $controllers = @(Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue)
        foreach ($gpu in $controllers) {
            $name = if ($gpu.Name) { $gpu.Name } else { 'Display adapter' }
            $resolution = if ($gpu.CurrentHorizontalResolution -and $gpu.CurrentVerticalResolution) {
                "$($gpu.CurrentHorizontalResolution) x $($gpu.CurrentVerticalResolution)"
            } else { 'Not reported' }
            $refresh = if ($gpu.CurrentRefreshRate) { "$($gpu.CurrentRefreshRate) Hz" } else { 'Not reported' }
            $lines.Add("$name")
            $lines.Add("  Active mode: $resolution at $refresh")
            if ($gpu.DriverVersion) { $lines.Add("  Driver: $($gpu.DriverVersion)") }
        }

        $graphicsPath = 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers'
        $hags = (Get-ItemProperty $graphicsPath -Name HwSchMode -ErrorAction SilentlyContinue).HwSchMode
        $hagsText = switch ($hags) { 2 { 'Enabled' } 1 { 'Disabled' } default { 'Windows / driver default' } }

        $userGpuPath = 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'
        $global = (Get-ItemProperty $userGpuPath -Name DirectXUserGlobalSettings -ErrorAction SilentlyContinue).DirectXUserGlobalSettings
        $windowed = if ($global -match 'SwapEffectUpgradeEnable=1') { 'Enabled' } elseif ($global -match 'SwapEffectUpgradeEnable=0') { 'Disabled' } else { 'Windows default / not explicitly set' }
        $vrr = if ($global -match 'VRROptimizeEnable=1') { 'Windows compatibility toggle enabled' } elseif ($global -match 'VRROptimizeEnable=0') { 'Windows compatibility toggle disabled' } else { 'Windows default / driver controlled' }
        $autoHdr = if ($global -match 'AutoHDREnable=1') { 'Enabled' } elseif ($global -match 'AutoHDREnable=0') { 'Disabled' } else { 'Not explicitly set' }

        $lines.Add('')
        $lines.Add((Format-OrbitStatusLine 'HAGS' $hagsText))
        $lines.Add((Format-OrbitStatusLine 'Windowed game optimisations' $windowed))
        $lines.Add((Format-OrbitStatusLine 'Windows VRR compatibility setting' $vrr))
        $lines.Add((Format-OrbitStatusLine 'Auto HDR preference' $autoHdr))
        $lines.Add('')
        $lines.Add('Driver-level G-SYNC/FreeSync must still be checked in NVIDIA App/Control Panel or AMD Software. Orbit does not assume the Windows compatibility toggle is the driver master switch.')
        return ($lines -join "`n")
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Get-GuiFrameCapRecommendation {
    try {
        $refresh = @(Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue |
            Where-Object { $_.CurrentRefreshRate -gt 0 } |
            Select-Object -ExpandProperty CurrentRefreshRate |
            Sort-Object -Descending |
            Select-Object -First 1)
        if (!$refresh) { return 'Windows did not report an active refresh rate. Open Advanced display and confirm it manually.' }

        $hz = [int]$refresh[0]
        $suggested = if ($hz -ge 100) { [Math]::Max(30, $hz - 3) } else { [Math]::Max(30, $hz - 2) }
        return @"
Frame-cap starting point

Detected refresh rate: $hz Hz
Suggested VRR starting cap: $suggested FPS

This is guidance, not a universal rule. Prefer a stable in-game limiter, keep the cap inside the monitor's VRR range, and benchmark the game. Competitive players who accept tearing may prefer uncapped FPS.
"@
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Get-GuiHybridGpuStatus {
    try {
        $gpus = @(Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue |
            Where-Object { $_.Name } |
            Select-Object -ExpandProperty Name -Unique)
        $prefPath = 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'
        $preferenceCount = 0
        if (Test-Path $prefPath) {
            $props = Get-ItemProperty $prefPath -ErrorAction SilentlyContinue
            if ($props) {
                $preferenceCount = @($props.PSObject.Properties | Where-Object { $_.Name -notmatch '^PS' -and $_.Name -ne 'DirectXUserGlobalSettings' }).Count
            }
        }
        $type = if ($gpus.Count -gt 1) { 'Multiple GPUs detected - per-game GPU assignment is useful.' } else { 'One display GPU reported - per-game assignment may not change performance.' }
        return "GPU configuration`n`n$type`n`nDetected adapters:`n- $($gpus -join "`n- ")`n`nSaved Windows per-game GPU preferences: $preferenceCount"
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Get-GuiDriverHealth {
    try {
        $lines = New-Object System.Collections.Generic.List[string]
        $lines.Add('Driver and motherboard information')
        $lines.Add('')
        $board = Get-CimInstance Win32_BaseBoard -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($board) { $lines.Add("Motherboard: $($board.Manufacturer) $($board.Product)") }
        $lines.Add('')
        foreach ($gpu in @(Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue)) {
            if (!$gpu.Name) { continue }
            $driverDate = if ($gpu.DriverDate) {
                try { ([datetime]$gpu.DriverDate).ToString('yyyy-MM-dd') } catch { 'Unknown' }
            } else { 'Unknown' }
            $lines.Add("GPU: $($gpu.Name)")
            $lines.Add("  Driver: $($gpu.DriverVersion) ($driverDate)")
        }
        $lines.Add('')
        $lines.Add('Orbit reports installed versions only. Compare them with the official GPU, motherboard or system-manufacturer support page. Clean-driver installation is a troubleshooting step, not mandatory routine maintenance.')
        return ($lines -join "`n")
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Get-OrbitResizableBarStatus {
    try {
        $nvidia = Get-Command nvidia-smi.exe -ErrorAction SilentlyContinue
        if ($nvidia) {
            $query = (& $nvidia.Source -q 2>$null | Out-String)
            if ($query -match '(?im)^\s*Resizable BAR\s*:\s*(Enabled|Disabled)') { return "NVIDIA reported Resizable BAR: $($Matches[1])" }
        }
        $gpuNames = @((Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue).Name) -join ', '
        if ($gpuNames -match 'AMD|Radeon') { return 'AMD GPU detected. Verify Smart Access Memory in AMD Software; this build does not infer SAM from undocumented registry values.' }
        return 'Windows did not expose a trustworthy Resizable BAR state. Verify it in the GPU vendor panel. Orbit will not guess from registry folklore.'
    }
    catch { return 'Resizable BAR status could not be queried safely.' }
}

function Get-GuiMemoryProfileReadiness {
    try {
        $memory = @(Get-CimInstance Win32_PhysicalMemory -ErrorAction Stop)
        if (!$memory) { return 'No physical memory modules were reported.' }
        $lines = $memory | ForEach-Object {
            $label = @($_.Manufacturer, $_.PartNumber) -join ' '
            "- $($label.Trim()): configured $($_.ConfiguredClockSpeed) MT/s; reported speed $($_.Speed) MT/s; $([Math]::Round($_.Capacity / 1GB)) GB"
        }
        return "Memory profile readiness`n`n$($lines -join "`n")`n`nWindows cannot reliably prove the active memory profile on every board. Compare the configured speed with the kit's rated specification."
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Get-GuiResizableBarReadiness { return Get-OrbitResizableBarStatus }

function Get-GuiCpuTopologyGuidance {
    try {
        $cpu = Get-CimInstance Win32_Processor -ErrorAction Stop | Select-Object -First 1
        $name = [string]$cpu.Name
        $guidance = New-Object System.Collections.Generic.List[string]
        if ($name -match 'X3D') {
            $guidance.Add('Ryzen X3D detected. Keep AMD chipset drivers and Windows Game Mode current. Do not apply blanket core-parking changes; dual-CCD models rely on hardware-aware scheduling.')
        }
        elseif ($name -match '(12th|13th|14th) Gen Intel|Intel.*Core Ultra|Intel.*Ultra') {
            $guidance.Add('Intel hybrid architecture is likely. Leave P-core/E-core placement to Windows Thread Director and avoid universal affinity or core-parking scripts.')
        }
        else {
            $guidance.Add('No special X3D or recognised Intel hybrid warning was triggered. Test power settings in your own games instead of assuming one plan wins.')
        }
        return "CPU topology guidance`n`nCPU: $name`nCores / logical processors: $($cpu.NumberOfCores) / $($cpu.NumberOfLogicalProcessors)`n`n$($guidance -join "`n")"
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Get-GuiPageFileHealth {
    try {
        $system = Get-CimInstance Win32_ComputerSystem -ErrorAction Stop
        $usage = @(Get-CimInstance Win32_PageFileUsage -ErrorAction SilentlyContinue)
        if (!$usage) {
            return "Page-file health`n`nNo active page file was reported. Disabling virtual memory can cause game crashes even on high-RAM systems. Orbit recommends Windows System Managed unless a specific application vendor says otherwise."
        }
        $lines = $usage | ForEach-Object { "- $($_.Name): allocated $($_.AllocatedBaseSize) MB; current use $($_.CurrentUsage) MB; peak $($_.PeakUsage) MB" }
        return "Page-file health`n`nAutomatic management: $($system.AutomaticManagedPagefile)`n$($lines -join "`n")`n`nOrbit does not use the outdated 1.5x/3x RAM formula."
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Get-GuiGameDriveReadiness {
    try {
        $paths = New-Object System.Collections.Generic.List[string]
        foreach ($steamKey in @('HKCU:\Software\Valve\Steam','HKLM:\SOFTWARE\WOW6432Node\Valve\Steam','HKLM:\SOFTWARE\Valve\Steam')) {
            $steam = Get-ItemProperty $steamKey -ErrorAction SilentlyContinue
            $root = @($steam.SteamPath, $steam.InstallPath) | Where-Object { $_ } | Select-Object -First 1
            if ($root) {
                $paths.Add((Join-Path $root 'steamapps'))
                $vdf = Join-Path $root 'steamapps\libraryfolders.vdf'
                if (Test-Path $vdf) {
                    foreach ($match in [regex]::Matches((Get-Content $vdf -Raw), '"path"\s+"([^"]+)"')) {
                        $paths.Add((Join-Path ($match.Groups[1].Value -replace '\\\\','\') 'steamapps'))
                    }
                }
            }
        }
        $epicManifest = Join-Path $env:ProgramData 'Epic\EpicGamesLauncher\Data\Manifests'
        if (Test-Path $epicManifest) {
            Get-ChildItem $epicManifest -Filter '*.item' -ErrorAction SilentlyContinue | ForEach-Object {
                try { $item = Get-Content $_.FullName -Raw | ConvertFrom-Json; if ($item.InstallLocation) { $paths.Add([string]$item.InstallLocation) } } catch {}
            }
        }
        if (Test-Path 'C:\XboxGames') { $paths.Add('C:\XboxGames') }

        $valid = @($paths | Where-Object { Test-Path $_ } | Sort-Object -Unique)
        if (!$valid) { return 'No Steam, Epic or Xbox game-library paths were detected. Install or launch a supported launcher, then scan again.' }

        $lines = New-Object System.Collections.Generic.List[string]
        $lines.Add('Game-drive readiness')
        $lines.Add('')
        foreach ($path in $valid) {
            $root = [IO.Path]::GetPathRoot($path).TrimEnd('\')
            $letter = $root.TrimEnd(':')
            $volume = Get-Volume -DriveLetter $letter -ErrorAction SilentlyContinue
            $disk = $null
            try { $disk = Get-Partition -DriveLetter $letter -ErrorAction Stop | Get-Disk -ErrorAction Stop } catch {}
            $free = if ($volume.Size -gt 0) { [Math]::Round(($volume.SizeRemaining / $volume.Size) * 100, 1) } else { 0 }
            $lines.Add("$path")
            $lines.Add("  Drive: $root  Type: $($disk.BusType) / $($disk.MediaType)  Free: $free%")
        }
        $lines.Add('')
        $lines.Add('For DirectStorage readiness, prefer NVMe, keep Windows and GPU drivers current, and verify support in the game itself. Orbit does not claim unsupported games use DirectStorage.')
        return ($lines -join "`n")
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Get-GuiMouseGamingStatus {
    try {
        $mouse = Get-ItemProperty 'HKCU:\Control Panel\Mouse' -ErrorAction Stop
        $epp = if ($mouse.MouseSpeed -eq '0' -and $mouse.MouseThreshold1 -eq '0' -and $mouse.MouseThreshold2 -eq '0') { 'Disabled' } else { 'Enabled' }
        $devices = @(Get-CimInstance Win32_PointingDevice -ErrorAction SilentlyContinue | Where-Object { $_.Name } | Select-Object -ExpandProperty Name -Unique)
        return "Mouse gaming status`n`nEnhanced Pointer Precision / Windows acceleration: $epp`nPointer speed value: $($mouse.MouseSensitivity)`n`nDetected pointing devices:`n- $($devices -join "`n- ")`n`nRaw-input games normally bypass Windows acceleration. Orbit does not guess USB polling rate when the device driver does not expose it reliably."
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Get-GuiGamingResourceSnapshot {
    try {
        $items = @(Get-Process -ErrorAction SilentlyContinue |
            Where-Object { $_.Id -ne $PID -and $_.ProcessName -notin @('Idle','System') } |
            Sort-Object CPU -Descending |
            Select-Object -First 10)
        $lines = $items | ForEach-Object {
            $cpu = if ($null -eq $_.CPU) { 0 } else { [Math]::Round($_.CPU, 1) }
            $ram = [Math]::Round($_.WorkingSet64 / 1MB)
            "- $($_.ProcessName): CPU time ${cpu}s, memory ${ram} MB"
        }
        return "Gaming resource snapshot`n`nTop processes by accumulated CPU time:`n$($lines -join "`n")`n`nThis is a snapshot, not an automatic kill list. Use Task Manager to confirm live CPU/GPU/disk/network usage before closing anything."
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Get-OrbitOneDrivePath {
    $candidates = New-Object System.Collections.Generic.List[string]
    if ($env:LOCALAPPDATA) { $candidates.Add((Join-Path $env:LOCALAPPDATA 'Microsoft\OneDrive\OneDrive.exe')) }
    if ($env:ProgramFiles) { $candidates.Add((Join-Path $env:ProgramFiles 'Microsoft OneDrive\OneDrive.exe')) }
    if (${env:ProgramFiles(x86)}) { $candidates.Add((Join-Path ${env:ProgramFiles(x86)} 'Microsoft OneDrive\OneDrive.exe')) }
    foreach ($candidate in $candidates) { if (Test-Path $candidate) { return $candidate } }
    return $null
}

function Pause-GuiOneDriveGamingSession {
    try {
        $running = @(Get-Process OneDrive -ErrorAction SilentlyContinue)
        if (!$running) { return 'OneDrive is not currently running. Nothing was stopped.' }
        $path = Get-OrbitOneDrivePath
        $dir = Join-Path $env:ProgramData 'Orbit Tune\Session'
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        if ($path) { Set-Content (Join-Path $dir 'onedrive-path.txt') $path -Encoding UTF8 }
        $running | Stop-Process -Force -ErrorAction Stop
        return 'OneDrive was closed for this gaming session. Sync resumes only after you choose Resume OneDrive or sign in again. Check sync status before shutting down the PC.'
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Resume-GuiOneDriveGamingSession {
    try {
        if (Get-Process OneDrive -ErrorAction SilentlyContinue) { return 'OneDrive is already running.' }
        $marker = Join-Path $env:ProgramData 'Orbit Tune\Session\onedrive-path.txt'
        $path = if (Test-Path $marker) { (Get-Content $marker -Raw).Trim() } else { Get-OrbitOneDrivePath }
        if (!$path -or !(Test-Path $path)) { return 'OneDrive executable was not found. Open OneDrive from the Start menu.' }
        Start-Process $path | Out-Null
        return 'OneDrive started. Confirm that sync reports Up to date before relying on cloud files.'
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Get-GuiDeliveryOptimizationStatus {
    try {
        $svc = Get-Service DoSvc -ErrorAction SilentlyContinue
        $policyPath = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization'
        $downloadMode = (Get-ItemProperty $policyPath -Name DODownloadMode -ErrorAction SilentlyContinue).DODownloadMode
        $mode = switch ($downloadMode) { 0 { 'HTTP only' } 1 { 'LAN peers' } 3 { 'Internet and LAN peers' } 99 { 'Simple mode' } 100 { 'Bypass' } default { 'Windows managed / not explicitly set' } }
        return "Delivery Optimization`n`nService: $($svc.Status)`nPolicy download mode: $mode`n`nUse Active Hours and Delivery Optimization settings to avoid heavy downloads during play. Orbit keeps Windows Update enabled."
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Get-GuiTweakAudit {
    try {
        $findings = New-Object System.Collections.Generic.List[string]
        $bcd = (& bcdedit /enum '{current}' 2>$null | Out-String)
        foreach ($name in @('useplatformclock','disabledynamictick','useplatformtick','tscsyncpolicy')) {
            if ($bcd -match "(?im)^$name\s+") { $findings.Add("BCD timer override detected: $name") }
        }
        try { if (!(Get-MMAgent -ErrorAction Stop).MemoryCompression) { $findings.Add('Memory Compression is disabled') } } catch {}
        try { if (!(Get-CimInstance Win32_PageFileUsage -ErrorAction Stop)) { $findings.Add('No active page file was reported') } } catch {}
        try { if ((Get-Service SysMain -ErrorAction Stop).StartType -eq 'Disabled') { $findings.Add('SysMain is disabled') } } catch {}
        try {
            $mmcss = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile' -ErrorAction Stop
            if ($null -ne $mmcss.SystemResponsiveness) { $findings.Add("SystemResponsiveness is explicitly set to $($mmcss.SystemResponsiveness)") }
            if ($null -ne $mmcss.NetworkThrottlingIndex) { $findings.Add("NetworkThrottlingIndex is explicitly set to $($mmcss.NetworkThrottlingIndex)") }
        } catch {}
        if ($findings.Count -eq 0) { return "Tweak audit complete.`n`nNo common timer, memory, page-file or MMCSS overrides were detected by this focused scan. No settings were changed." }
        return "Tweak audit complete.`n`nDetected non-default or noteworthy states:`n- $($findings -join "`n- ")`n`nThis scan is informational. Existing Orbit Tune features are not removed or reverted automatically."
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Open-GuiAdvancedDisplaySettings { Start-Process 'ms-settings:display-advanced'; return 'Opened Advanced display settings.' }
function Open-GuiGraphicsSettings { Start-Process 'ms-settings:display-advancedgraphics'; return 'Opened Windows Graphics settings.' }
function Open-GuiHdrSettings { Start-Process 'ms-settings:display-advancedcolor'; return 'Opened HDR settings.' }
function Open-GuiBackgroundAppsSettings { Start-Process 'ms-settings:appsfeatures'; return 'Opened Installed apps. Select an app with Advanced options to review background permissions.' }
function Open-GuiDeliveryOptimizationSettings { Start-Process 'ms-settings:delivery-optimization'; return 'Opened Delivery Optimization settings.' }
function Open-GuiActiveHoursSettings { Start-Process 'ms-settings:windowsupdate-activehours'; return 'Opened Windows Update Active Hours.' }
function Open-GuiDeviceSecuritySettings { Start-Process 'windowsdefender://devicesecurity'; return 'Opened Windows Device Security.' }
