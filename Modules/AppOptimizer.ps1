# =====================================================
# AppOptimizer.ps1
# Transparent per-application gaming profiles.
# =====================================================

function Get-OrbitAppBackupDir {
    $dir = Join-Path $env:ProgramData 'Orbit Tune\Backups\Apps'
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    return $dir
}

function Backup-OrbitRunValue {
    param([string]$Name)
    $file = Join-Path (Get-OrbitAppBackupDir) "$Name-run.json"
    if (Test-Path $file) { return }
    $path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
    $key = Get-Item $path -ErrorAction SilentlyContinue
    $exists = $key -and ($key.GetValueNames() -contains $Name)
    $value = if ($exists) { $key.GetValue($Name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames) } else { $null }
    [pscustomobject]@{ Name=$Name; Exists=[bool]$exists; Value=$value } | ConvertTo-Json |
        Set-Content $file -Encoding UTF8
}

function Disable-OrbitRunValue {
    param([string]$Name)
    Backup-OrbitRunValue $Name
    Remove-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name $Name -ErrorAction SilentlyContinue
}

function Restore-OrbitRunValue {
    param([string]$Name)
    $file = Join-Path (Get-OrbitAppBackupDir) "$Name-run.json"
    if (!(Test-Path $file)) { return $false }
    $item = Get-Content $file -Raw | ConvertFrom-Json
    $existed = if ($null -ne $item.Exists) { [bool]$item.Exists } else { $null -ne $item.Value }
    if ($existed) {
        if (!(Test-Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run')) { New-Item 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Force | Out-Null }
        New-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name $Name -Value $item.Value -PropertyType String -Force | Out-Null
    }
    else {
        Remove-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name $Name -ErrorAction SilentlyContinue
    }
    Remove-Item $file -Force -ErrorAction SilentlyContinue
    return $true
}

# Startup entries live in the user's Run key and the machine-wide Run keys, and some apps
# use generated names (Firefox: "Mozilla-Firefox-<hash>"). Match by wildcard across all three,
# back each found value up exactly, and report how many were really found.
$script:OrbitRunKeys = @(
    'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run',
    'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run',
    'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run'
)

function Get-OrbitStartupBackupPath {
    param([Parameter(Mandatory=$true)][string]$Id)
    return (Join-Path (Get-OrbitAppBackupDir) "$Id-startup.json")
}

function Disable-OrbitStartupMatches {
    param([Parameter(Mandatory=$true)][string]$Id, [Parameter(Mandatory=$true)][string[]]$Patterns)
    $file = Get-OrbitStartupBackupPath $Id
    $saved = @()
    if (Test-Path -LiteralPath $file) { $saved = @((Get-Content -LiteralPath $file -Raw | ConvertFrom-Json)) }
    $found = 0
    foreach ($runKey in $script:OrbitRunKeys) {
        $key = Get-Item -LiteralPath $runKey -ErrorAction SilentlyContinue
        if (!$key) { continue }
        foreach ($name in @($key.GetValueNames())) {
            if (!(@($Patterns | Where-Object { $name -like $_ }).Count)) { continue }
            if (!(@($saved | Where-Object { $_.Key -eq $runKey -and $_.Name -eq $name }).Count)) {
                $saved += [pscustomobject]@{
                    Key = $runKey; Name = $name
                    Value = $key.GetValue($name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
                    Kind = [string]$key.GetValueKind($name)
                }
            }
            try { Remove-ItemProperty -LiteralPath $runKey -Name $name -ErrorAction Stop; $found++ } catch {}
        }
    }
    if ($saved.Count) { ConvertTo-Json -InputObject @($saved) -Depth 4 | Set-Content -LiteralPath $file -Encoding UTF8 }
    return $found
}

function Restore-OrbitStartupMatches {
    param([Parameter(Mandatory=$true)][string]$Id)
    $file = Get-OrbitStartupBackupPath $Id
    if (!(Test-Path -LiteralPath $file)) { return 0 }
    $restored = 0
    foreach ($item in @((Get-Content -LiteralPath $file -Raw | ConvertFrom-Json))) {
        try {
            if (!(Test-Path -LiteralPath $item.Key)) { New-Item -Path $item.Key -Force | Out-Null }
            $kind = if ($item.Kind -eq 'ExpandString') { 'ExpandString' } else { 'String' }
            New-ItemProperty -LiteralPath $item.Key -Name $item.Name -Value $item.Value -PropertyType $kind -Force | Out-Null
            $restored++
        } catch {}
    }
    Remove-Item -LiteralPath $file -Force -ErrorAction SilentlyContinue
    return $restored
}

function Format-OrbitStartupResult {
    param([int]$Count, [string]$App)
    if ($Count -gt 0) { return "Disabled $Count $App startup entr$(if ($Count -eq 1) {'y'} else {'ies'})" }
    return "No $App startup entry was found, so Windows startup was already clear"
}

function Get-OrbitAppPolicyBackupPath {
    param([Parameter(Mandatory=$true)][string]$Id)
    return (Join-Path (Get-OrbitAppBackupDir) "$Id-policies.json")
}

function Set-OrbitReversiblePolicies {
    param(
        [Parameter(Mandatory=$true)][string]$Id,
        [Parameter(Mandatory=$true)][object[]]$Targets
    )
    $file = Get-OrbitAppPolicyBackupPath $Id
    $existing = @()
    if (Test-Path -LiteralPath $file) { $existing = @((Get-Content -LiteralPath $file -Raw | ConvertFrom-Json)) }
    # Back up every target not already saved (newer builds add settings to existing profiles).
    $missing = @($Targets | Where-Object { $t = $_; !(@($existing | Where-Object { $_.Path -eq $t.Path -and $_.Name -eq $t.Name }).Count) })
    if ($missing.Count) {
        $backup = @($existing) + @(foreach ($target in $missing) {
            $key = Get-Item $target.Path -ErrorAction SilentlyContinue
            $exists = $key -and ($key.GetValueNames() -contains $target.Name)
            [pscustomobject]@{
                Path = $target.Path
                Name = $target.Name
                Exists = [bool]$exists
                Value = if ($exists) { $key.GetValue($target.Name) } else { $null }
                Kind = if ($exists) { [string]$key.GetValueKind($target.Name) } else { 'DWord' }
            }
        })
        ConvertTo-Json -InputObject @($backup) -Depth 4 | Set-Content -LiteralPath $file -Encoding UTF8
    }
    foreach ($target in $Targets) {
        if (!(Test-Path $target.Path)) { New-Item $target.Path -Force | Out-Null }
        New-ItemProperty -Path $target.Path -Name $target.Name -Value $target.Value -PropertyType DWord -Force | Out-Null
    }
}

function Restore-OrbitReversiblePolicies {
    param([Parameter(Mandatory=$true)][string]$Id)
    $file = Get-OrbitAppPolicyBackupPath $Id
    if (!(Test-Path -LiteralPath $file)) { return $false }
    foreach ($item in @((Get-Content -LiteralPath $file -Raw | ConvertFrom-Json))) {
        if ($item.Exists) {
            if (!(Test-Path $item.Path)) { New-Item $item.Path -Force | Out-Null }
            $kind = if ($item.Kind -in @('String','ExpandString','Binary','DWord','MultiString','QWord')) { $item.Kind } else { 'DWord' }
            New-ItemProperty -Path $item.Path -Name $item.Name -Value $item.Value -PropertyType $kind -Force | Out-Null
        }
        else {
            Remove-ItemProperty -Path $item.Path -Name $item.Name -ErrorAction SilentlyContinue
        }
    }
    Remove-Item -LiteralPath $file -Force -ErrorAction SilentlyContinue
    return $true
}

function Get-OrbitBrowserPolicyBackupPath {
    return (Join-Path (Get-OrbitAppBackupDir) 'browser-policies.json')
}

function Backup-OrbitBrowserPolicies {
    $file = Get-OrbitBrowserPolicyBackupPath
    if (Test-Path $file) { return }
    $targets = @(
        @{ Path='HKCU:\Software\Policies\Google\Chrome'; Name='BackgroundModeEnabled' },
        @{ Path='HKCU:\Software\Policies\Google\Chrome'; Name='HardwareAccelerationModeEnabled' },
        @{ Path='HKCU:\Software\Policies\Microsoft\Edge'; Name='BackgroundModeEnabled' },
        @{ Path='HKCU:\Software\Policies\Microsoft\Edge'; Name='StartupBoostEnabled' },
        @{ Path='HKCU:\Software\Policies\Microsoft\Edge'; Name='HardwareAccelerationModeEnabled' },
        @{ Path='HKCU:\Software\Policies\BraveSoftware\Brave'; Name='BackgroundModeEnabled' }
    )
    $backup = foreach ($target in $targets) {
        $key = Get-Item $target.Path -ErrorAction SilentlyContinue
        $exists = $key -and ($key.GetValueNames() -contains $target.Name)
        [pscustomobject]@{
            Path = $target.Path
            Name = $target.Name
            Exists = [bool]$exists
            Value = if ($exists) { $key.GetValue($target.Name) } else { $null }
            Kind = if ($exists) { [string]$key.GetValueKind($target.Name) } else { 'DWord' }
        }
    }
    $backup | ConvertTo-Json -Depth 4 | Set-Content $file -Encoding UTF8
}

function Get-OrbitDiscordPriorityBackupPath {
    return (Join-Path (Get-OrbitAppBackupDir) 'discord-priority.json')
}

function Set-OrbitDiscordSessionPriority {
    $file = Get-OrbitDiscordPriorityBackupPath
    $backup = @()
    if (Test-Path -LiteralPath $file) {
        $backup = @((Get-Content -LiteralPath $file -Raw | ConvertFrom-Json))
    }
    $changed = 0
    foreach ($process in @(Get-Process -Name Discord -ErrorAction SilentlyContinue)) {
        try {
            $started = $process.StartTime.ToUniversalTime().Ticks
            if (!(@($backup | Where-Object { $_.Id -eq $process.Id -and $_.Started -eq $started }).Count)) {
                $backup += [pscustomobject]@{ Id=$process.Id; Started=$started; Priority=[string]$process.PriorityClass }
            }
            if ($process.PriorityClass -ne [System.Diagnostics.ProcessPriorityClass]::BelowNormal) {
                $process.PriorityClass = [System.Diagnostics.ProcessPriorityClass]::BelowNormal
                $changed++
            }
        }
        catch { continue }
    }
    if ($backup.Count) {
        ConvertTo-Json -InputObject @($backup) -Depth 4 | Set-Content -LiteralPath $file -Encoding UTF8
    }
    return $changed
}

function Restore-OrbitDiscordSessionPriority {
    $file = Get-OrbitDiscordPriorityBackupPath
    if (!(Test-Path -LiteralPath $file)) { return 0 }
    $restored = 0
    $pending = @()
    foreach ($entry in @((Get-Content -LiteralPath $file -Raw | ConvertFrom-Json))) {
        $process = Get-Process -Id $entry.Id -ErrorAction SilentlyContinue
        if (!$process) { continue }
        try {
            if ($process.ProcessName -ne 'Discord' -or $process.StartTime.ToUniversalTime().Ticks -ne $entry.Started) { continue }
            $process.PriorityClass = [Enum]::Parse([System.Diagnostics.ProcessPriorityClass], [string]$entry.Priority)
            $restored++
        }
        catch { $pending += $entry }
    }
    if ($pending.Count) {
        ConvertTo-Json -InputObject @($pending) -Depth 4 | Set-Content -LiteralPath $file -Encoding UTF8
    }
    else { Remove-Item -LiteralPath $file -Force }
    return $restored
}

function Optimize-GuiDiscord {
    $startup = Disable-OrbitStartupMatches 'discord' @('Discord','com.squirrel.Discord.Discord')
    $changed = Set-OrbitDiscordSessionPriority
    return "Discord profile applied:`n`n- $(Format-OrbitStartupResult $startup 'Discord')`n- $changed running Discord process(es) set to Below Normal priority for this session`n- For Overlay and Clips, turn them off inside Discord User Settings; Orbit shows the steps on the Discord card`n- Voice, updates and Discord's private settings files were left untouched`n- If voice becomes choppy under heavy CPU load, switch this profile off"
}

function Restore-GuiDiscord {
    $older = Restore-OrbitRunValue 'Discord'
    $ok = ((Restore-OrbitStartupMatches 'discord') -gt 0) -or $older
    $priorityCount = Restore-OrbitDiscordSessionPriority
    # Restore a settings backup left by an older Orbit Tune build, if one exists.
    $settings = Join-Path $env:APPDATA 'discord\settings.json'
    $settingsBackup = Join-Path (Get-OrbitAppBackupDir) 'discord-settings.json.bak'
    if (Test-Path -LiteralPath $settingsBackup) {
        Copy-Item -LiteralPath $settingsBackup -Destination $settings -Force
        Remove-Item -LiteralPath $settingsBackup -Force -ErrorAction SilentlyContinue
    }
    return "Discord profile restored. Startup restored: $ok. Running process priorities restored: $priorityCount. Overlay and Clips remain under your Discord settings."
}

function Set-OrbitAppIniValue {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [Parameter(Mandatory=$true)][string]$Section,
        [Parameter(Mandatory=$true)][string]$Key,
        [Parameter(Mandatory=$true)][string]$Value
    )
    $lines = [System.Collections.ArrayList]::new()
    foreach ($line in @(Get-Content -LiteralPath $Path -ErrorAction Stop)) { [void]$lines.Add([string]$line) }
    $sectionIndex = -1
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i].Trim() -ieq "[$Section]") { $sectionIndex = $i; break }
    }
    if ($sectionIndex -lt 0) {
        if ($lines.Count -gt 0 -and $lines[$lines.Count - 1] -ne '') { [void]$lines.Add('') }
        [void]$lines.Add("[$Section]")
        [void]$lines.Add("$Key=$Value")
    }
    else {
        $insert = $lines.Count
        $keyIndex = -1
        for ($i = $sectionIndex + 1; $i -lt $lines.Count; $i++) {
            if ($lines[$i].Trim().StartsWith('[')) { $insert = $i; break }
            if ($lines[$i] -match "^\s*$([regex]::Escape($Key))\s*=") { $keyIndex = $i; break }
        }
        if ($keyIndex -ge 0) { $lines[$keyIndex] = "$Key=$Value" }
        else { $lines.Insert($insert, "$Key=$Value") }
    }
    [IO.File]::WriteAllLines($Path, [string[]]$lines, (New-Object System.Text.UTF8Encoding $false))
}

function Optimize-GuiObs {
    if (Get-Process obs64,obs32 -ErrorAction SilentlyContinue) {
        return 'Close OBS Studio before applying its maximum-game-FPS profile.'
    }
    $file = Join-Path $env:APPDATA 'obs-studio\global.ini'
    if (!(Test-Path $file)) { return 'OBS Studio configuration was not found. Launch OBS once, then try again.' }
    $backup = Join-Path (Get-OrbitAppBackupDir) 'obs-global.ini.bak'
    if (!(Test-Path $backup)) { Copy-Item $file $backup -Force }
    $text = Get-Content $file -Raw
    if ($text -match '(?m)^ProcessPriority=') { $text = $text -replace '(?m)^ProcessPriority=.*$', 'ProcessPriority=BelowNormal' }
    elseif ($text -match '(?m)^\[General\]') { $text = $text -replace '(?m)^\[General\]\s*$', "[General]`r`nProcessPriority=BelowNormal" }
    else { $text = "[General]`r`nProcessPriority=BelowNormal`r`n" + $text }
    [IO.File]::WriteAllText($file, $text, (New-Object System.Text.UTF8Encoding $false))

    return "OBS game-priority profile applied:`n`n- Backed up global.ini`n- Set OBS to Below Normal process priority so the game wins CPU scheduling`n- Encoder, output mode, recording quality, replay buffer, bitrate, resolution, scenes and audio were preserved"
}

function Restore-GuiObs {
    $file = Join-Path $env:APPDATA 'obs-studio\global.ini'
    $backup = Join-Path (Get-OrbitAppBackupDir) 'obs-global.ini.bak'
    if (!(Test-Path $backup)) { return 'No OBS profile backup was found.' }
    Copy-Item $backup $file -Force
    Remove-Item $backup -Force -ErrorAction SilentlyContinue
    $profileRoot = Join-Path $env:APPDATA 'obs-studio\basic\profiles'
    $profileBackupRoot = Join-Path (Get-OrbitAppBackupDir) 'obs-profile-files'
    $restoredProfiles = 0
    foreach ($profileBackup in @(Get-ChildItem -LiteralPath $profileBackupRoot -Directory -ErrorAction SilentlyContinue)) {
        $source = Join-Path $profileBackup.FullName 'basic.ini'
        $target = Join-Path (Join-Path $profileRoot $profileBackup.Name) 'basic.ini'
        if (Test-Path -LiteralPath $source) {
            New-Item -ItemType Directory -Path (Split-Path $target -Parent) -Force | Out-Null
            Copy-Item -LiteralPath $source -Destination $target -Force
            $restoredProfiles++
        }
    }
    if (Test-Path -LiteralPath $profileBackupRoot) { Remove-Item -LiteralPath $profileBackupRoot -Recurse -Force -ErrorAction SilentlyContinue }
    return "Original OBS global configuration and $restoredProfiles profile(s) restored."
}

function Optimize-GuiBrowsers {
    Backup-OrbitBrowserPolicies
    # Older Orbit Tune builds forced browser hardware acceleration off. Restore
    # its exact saved state because moving browser video work onto the CPU can
    # be worse for a game and is not a universal optimisation.
    $savedPolicies = Get-OrbitBrowserPolicyBackupPath
    if (Test-Path -LiteralPath $savedPolicies) {
        foreach ($item in @((Get-Content -LiteralPath $savedPolicies -Raw | ConvertFrom-Json)) |
            Where-Object { $_.Name -eq 'HardwareAccelerationModeEnabled' }) {
            if ($item.Exists) {
                if (!(Test-Path $item.Path)) { New-Item $item.Path -Force | Out-Null }
                New-ItemProperty -Path $item.Path -Name $item.Name -Value $item.Value -PropertyType DWord -Force | Out-Null
            }
            else {
                Remove-ItemProperty -Path $item.Path -Name $item.Name -ErrorAction SilentlyContinue
            }
        }
    }
    foreach ($path in @('HKCU:\Software\Policies\Google\Chrome','HKCU:\Software\Policies\Microsoft\Edge','HKCU:\Software\Policies\BraveSoftware\Brave')) {
        if (!(Test-Path $path)) { New-Item $path -Force | Out-Null }
        New-ItemProperty -Path $path -Name 'BackgroundModeEnabled' -Value 0 -PropertyType DWord -Force | Out-Null
    }
    New-ItemProperty -Path 'HKCU:\Software\Policies\Microsoft\Edge' -Name 'StartupBoostEnabled' -Value 0 -PropertyType DWord -Force | Out-Null
    return "Browser gaming profile applied:`n`n- Disabled Chrome, Edge and Brave background mode`n- Disabled Edge Startup Boost`n- Hardware acceleration, security and updates were left unchanged`n- Restart the browsers to apply"
}

function Restore-GuiBrowsers {
    $file = Get-OrbitBrowserPolicyBackupPath
    if (!(Test-Path $file)) { return 'No browser policy backup was found.' }
    $items = @((Get-Content $file -Raw | ConvertFrom-Json))
    foreach ($item in $items) {
        if ($item.Exists) {
            if (!(Test-Path $item.Path)) { New-Item $item.Path -Force | Out-Null }
            $kind = if ($item.Kind -in @('String','ExpandString','Binary','DWord','MultiString','QWord')) { $item.Kind } else { 'DWord' }
            New-ItemProperty -Path $item.Path -Name $item.Name -Value $item.Value -PropertyType $kind -Force | Out-Null
        }
        else {
            Remove-ItemProperty -Path $item.Path -Name $item.Name -ErrorAction SilentlyContinue
        }
    }
    Remove-Item $file -Force -ErrorAction SilentlyContinue
    return 'Browser background policies restored to their saved values.'
}

function Optimize-GuiChrome {
    Set-OrbitReversiblePolicies 'chrome' @(
        @{ Path='HKCU:\Software\Policies\Google\Chrome'; Name='BackgroundModeEnabled'; Value=0 },
        @{ Path='HKCU:\Software\Policies\Google\Chrome'; Name='MetricsReportingEnabled'; Value=0 }
    )
    return 'Chrome background mode and usage reporting disabled. Hardware acceleration, browser data, security and updates were preserved.'
}

function Restore-GuiChrome {
    $ok = Restore-OrbitReversiblePolicies 'chrome'
    return "Chrome background policy restored: $ok."
}

function Optimize-GuiBrave {
    Set-OrbitReversiblePolicies 'brave' @(
        @{ Path='HKCU:\Software\Policies\BraveSoftware\Brave'; Name='BackgroundModeEnabled'; Value=0 },
        @{ Path='HKCU:\Software\Policies\BraveSoftware\Brave'; Name='MetricsReportingEnabled'; Value=0 },
        @{ Path='HKCU:\Software\Policies\BraveSoftware\Brave'; Name='BraveRewardsDisabled'; Value=1 },
        @{ Path='HKCU:\Software\Policies\BraveSoftware\Brave'; Name='BraveWalletDisabled'; Value=1 },
        @{ Path='HKCU:\Software\Policies\BraveSoftware\Brave'; Name='BraveVPNDisabled'; Value=1 }
    )
    return 'Brave background mode, usage reporting, Rewards, Wallet and VPN disabled. Hardware acceleration, browser data, security and updates were preserved.'
}

function Restore-GuiBrave {
    $ok = Restore-OrbitReversiblePolicies 'brave'
    return "Brave background policy restored: $ok."
}

function Optimize-GuiEdge {
    Set-OrbitReversiblePolicies 'edge' @(
        @{ Path='HKCU:\Software\Policies\Microsoft\Edge'; Name='BackgroundModeEnabled'; Value=0 },
        @{ Path='HKCU:\Software\Policies\Microsoft\Edge'; Name='StartupBoostEnabled'; Value=0 },
        @{ Path='HKCU:\Software\Policies\Microsoft\Edge'; Name='HubsSidebarEnabled'; Value=0 },
        @{ Path='HKCU:\Software\Policies\Microsoft\Edge'; Name='DiagnosticData'; Value=0 }
    )
    return 'Edge background mode, Startup Boost, the sidebar and optional diagnostic data disabled. Hardware acceleration, browser data, security and updates were preserved.'
}

function Restore-GuiEdge {
    $ok = Restore-OrbitReversiblePolicies 'edge'
    return "Edge background policies restored: $ok."
}

function Optimize-GuiAdobe {
    $count = Disable-OrbitStartupMatches 'adobe' @('Adobe Creative Cloud*','CCXProcess*','Adobe CCXProcess*','AdobeGCInvoker*','AdobeAAMUpdater*')
    return "$(Format-OrbitStartupResult $count 'Adobe'). Creative Cloud apps, licensing, file associations and update services were preserved."
}

function Restore-GuiAdobe {
    $count = (Restore-OrbitStartupValues @('Adobe Creative Cloud','CCXProcess')) + (Restore-OrbitStartupMatches 'adobe')
    return "Restored $count Adobe startup value(s)."
}

function Optimize-GuiFirefox {
    $count = Disable-OrbitStartupMatches 'firefox' @('Firefox*','Mozilla Firefox*','Mozilla-Firefox*')
    return "$(Format-OrbitStartupResult $count 'Firefox'). Profiles, extensions, maintenance service and updates were preserved."
}

function Restore-GuiFirefox {
    $count = (Restore-OrbitStartupValues @('Firefox','Mozilla Firefox')) + (Restore-OrbitStartupMatches 'firefox')
    return "Restored $count Firefox startup value(s)."
}

function Optimize-GuiSteam {
    $count = Disable-OrbitStartupMatches 'steam' @('Steam')
    return "$(Format-OrbitStartupResult $count 'Steam'). Games, downloads, updates, library data and cloud saves were preserved."
}

function Restore-GuiSteam {
    $count = (Restore-OrbitStartupValues @('Steam')) + (Restore-OrbitStartupMatches 'steam')
    return "Restored $count Steam startup value(s)."
}

function Optimize-GuiStreamlabs {
    $count = Disable-OrbitStartupMatches 'streamlabs' @('Streamlabs*','Streamlabs OBS*','SLOBS*')
    return "$(Format-OrbitStartupResult $count 'Streamlabs'). Scenes, sources, encoder, account and stream settings were preserved."
}

function Restore-GuiStreamlabs {
    $count = (Restore-OrbitStartupValues @('Streamlabs Desktop','Streamlabs OBS','Streamlabs')) + (Restore-OrbitStartupMatches 'streamlabs')
    return "Restored $count Streamlabs startup value(s)."
}

function Optimize-GuiLaunchers {
    $names = @('Steam','EpicGamesLauncher','OneDrive')
    $run = Get-Item 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -ErrorAction SilentlyContinue
    $found = @($names | Where-Object { $run -and $run.GetValueNames() -contains $_ })
    $alreadyOff = @($names | Where-Object { Test-Path (Join-Path (Get-OrbitAppBackupDir) "$_-run.json") })
    if ($found.Count -eq 0 -and $alreadyOff.Count -eq 0) { return 'No Steam, Epic Games Launcher or OneDrive startup entries were found. Nothing was changed.' }
    foreach ($name in $names) { Disable-OrbitRunValue $name }
    return "Launcher startup profile applied:`n`n- Disabled detected Steam, Epic Games Launcher and OneDrive startup entries`n- Applications were not uninstalled or stopped`n- Cloud sync settings were not changed"
}

function Restore-GuiLaunchers {
    $count = 0
    foreach ($name in @('Steam','EpicGamesLauncher','OneDrive')) { if (Restore-OrbitRunValue $name) { $count++ } }
    return "Restored $count saved launcher startup entries."
}

function Stop-OrbitOptionalProcesses {
    param([string[]]$Names)
    $stopped = 0
    foreach ($name in $Names) {
        foreach ($process in @(Get-Process -Name $name -ErrorAction SilentlyContinue)) {
            try { Stop-Process -Id $process.Id -Force -ErrorAction Stop; $stopped++ } catch {}
        }
    }
    return $stopped
}

function Disable-OrbitStartupValues {
    param([string[]]$Names)
    foreach ($name in $Names) { Disable-OrbitRunValue $name }
}

function Restore-OrbitStartupValues {
    param([string[]]$Names)
    $count = 0
    foreach ($name in $Names) { if (Restore-OrbitRunValue $name) { $count++ } }
    return $count
}

function Optimize-GuiLogitechGHub {
    $startup = Disable-OrbitStartupMatches 'logitech' @('LGHUB*','Logitech G HUB*')
    $stopped = Stop-OrbitOptionalProcesses @('lghub','lghub_agent','lghub_updater','lghub_system_tray')
    return "Logitech G HUB gaming-session profile applied.`n`n- $(Format-OrbitStartupResult $startup 'G HUB')`n- Closed $stopped G HUB interface/agent process(es)`n- Logitech device drivers and Windows services were left installed`n- On-board device profiles continue working where configured"
}

function Restore-GuiLogitechGHub {
    $count = (Restore-OrbitStartupValues @('LGHUB','Logitech G HUB')) + (Restore-OrbitStartupMatches 'logitech')
    return "Restored $count Logitech G HUB startup value(s). Open G HUB manually if you need software-controlled macros or lighting."
}

function Optimize-GuiRazerSynapse {
    $startup = Disable-OrbitStartupMatches 'razer' @('Razer Synapse*','Razer Central*','RazerCentral*','RazerAppEngine*')
    $stopped = Stop-OrbitOptionalProcesses @('Razer Synapse 3','RazerCentral','RazerAppEngine','Razer Synapse')
    return "Razer Synapse gaming-session profile applied.`n`n- $(Format-OrbitStartupResult $startup 'Razer')`n- Closed $stopped Razer interface process(es)`n- Razer drivers and Windows services were preserved`n- Open Synapse again if a game needs software-only macros, profiles or Chroma"
}

function Restore-GuiRazerSynapse {
    $count = (Restore-OrbitStartupValues @('Razer Synapse','Razer Central','RazerAppEngine')) + (Restore-OrbitStartupMatches 'razer')
    return "Restored $count Razer startup value(s)."
}

function Optimize-GuiCorsairIcue {
    $startup = Disable-OrbitStartupMatches 'corsair' @('Corsair Utility Engine*','iCUE*','CORSAIR iCUE*')
    $stopped = Stop-OrbitOptionalProcesses @('iCUE','iCUE Launcher','iCUEDevicePluginHost')
    return "Corsair iCUE gaming-session profile applied.`n`n- $(Format-OrbitStartupResult $startup 'iCUE')`n- Closed $stopped iCUE interface/plugin process(es)`n- Corsair device services were preserved for hardware communication"
}

function Restore-GuiCorsairIcue {
    $count = (Restore-OrbitStartupValues @('Corsair Utility Engine','iCUE','CORSAIR iCUE5 Software')) + (Restore-OrbitStartupMatches 'corsair')
    return "Restored $count Corsair iCUE startup value(s)."
}

function Optimize-GuiSteelSeriesGg {
    $startup = Disable-OrbitStartupMatches 'steelseries' @('SteelSeries GG*','SteelSeriesGG*')
    $stopped = Stop-OrbitOptionalProcesses @('SteelSeriesGG','SteelSeriesGGClient')
    return "SteelSeries GG gaming-session profile applied.`n`n- $(Format-OrbitStartupResult $startup 'GG')`n- Closed $stopped GG interface process(es)`n- SteelSeries device services and Sonar audio processes were preserved"
}

function Restore-GuiSteelSeriesGg {
    $count = (Restore-OrbitStartupValues @('SteelSeries GG','SteelSeriesGG')) + (Restore-OrbitStartupMatches 'steelseries')
    return "Restored $count SteelSeries GG startup value(s)."
}

function Optimize-GuiSpotify {
    $startup = Disable-OrbitStartupMatches 'spotify' @('Spotify','Spotify Web Helper')
    $lowered = 0
    Get-Process Spotify -ErrorAction SilentlyContinue | ForEach-Object { try { $_.PriorityClass = 'BelowNormal'; $lowered++ } catch {} }
    return "Spotify maximum-game-FPS profile applied.`n`n- $(Format-OrbitStartupResult $startup 'Spotify') (the Microsoft Store version is controlled in Spotify > Settings > Startup)`n- Set $lowered running Spotify process(es) to Below Normal priority`n- Playback, downloads and account settings were preserved"
}

function Restore-GuiSpotify {
    $older = Restore-OrbitRunValue 'Spotify'
    $ok = ((Restore-OrbitStartupMatches 'spotify') -gt 0) -or $older
    Get-Process Spotify -ErrorAction SilentlyContinue | ForEach-Object { try { if ([string]$_.PriorityClass -eq 'BelowNormal') { $_.PriorityClass = 'Normal' } } catch {} }
    return "Spotify startup restored: $ok. Running Spotify is back to Normal priority."
}

function Optimize-GuiCaptureApps {
    $startup = Disable-OrbitStartupMatches 'capture' @('Medal','Medal.tv','electron.app.Medal','Overwolf','Outplayed')
    $stopped = Stop-OrbitOptionalProcesses @('Medal','MedalEncoder','Overwolf','OverwolfBrowser','Outplayed')
    return "Capture-software gaming profile applied.`n`n- $(Format-OrbitStartupResult $startup 'clip app')`n- Closed $stopped optional capture/interface process(es)`n- Game files and Windows capture settings were not changed`n- Reopen your capture app when you want clipping again"
}

function Restore-GuiCaptureApps {
    $count = (Restore-OrbitStartupValues @('Medal','Medal.tv','Overwolf','Outplayed')) + (Restore-OrbitStartupMatches 'capture')
    return "Restored $count saved capture-software startup value(s). Open the app manually to resume clipping now."
}

function Optimize-GuiWallpaperEngine {
    $startup = Disable-OrbitStartupMatches 'wallpaperengine' @('WallpaperEngine','Wallpaper Engine*')
    $stopped = Stop-OrbitOptionalProcesses @('wallpaper32','wallpaper64','webwallpaper32','ui32')
    return "Wallpaper Engine gaming profile applied.`n`n- $(Format-OrbitStartupResult $startup 'Wallpaper Engine')`n- Closed $stopped Wallpaper Engine process(es)`n- Your wallpaper project and application settings were preserved"
}

function Restore-GuiWallpaperEngine {
    $older = Restore-OrbitRunValue 'WallpaperEngine'
    $ok = ((Restore-OrbitStartupMatches 'wallpaperengine') -gt 0) -or $older
    return "Wallpaper Engine startup restored: $ok. Start Wallpaper Engine manually to resume the animated wallpaper now."
}
