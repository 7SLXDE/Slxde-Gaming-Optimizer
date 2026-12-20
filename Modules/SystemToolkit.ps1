# =====================================================
# SystemToolkit.ps1
# Safe, documented Windows convenience and gaming controls.
# Every apply action has a matching restore action.
# =====================================================

function Set-OrbitRegDword {
    param([string]$Path, [string]$Name, [int]$Value)
    if (!(Test-Path $Path)) { New-Item -Path $Path -Force | Out-Null }
    New-ItemProperty -Path $Path -Name $Name -Value $Value -PropertyType DWord -Force | Out-Null
}

function Set-OrbitRegString {
    param([string]$Path, [string]$Name, [string]$Value)
    if (!(Test-Path $Path)) { New-Item -Path $Path -Force | Out-Null }
    New-ItemProperty -Path $Path -Name $Name -Value $Value -PropertyType String -Force | Out-Null
}

# Save the real user/policy values for optional controls instead of assuming Windows defaults.
function Get-OrbitOptionalControlBackupPath {
    param([ValidateSet('ceip','inking-data','keyboard-repeat')][string]$Name)
    $dir = (Get-OrbitUserBackupDir)
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    Join-Path $dir "optional-$Name.json"
}

function Assert-OrbitOptionalPolicyEdition {
    $edition = [string](Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -Name EditionID -ErrorAction Stop).EditionID
    if ($edition -match '^Core') { throw 'This Windows policy is supported on Pro, Enterprise and Education, not Home. Use the Windows settings link instead.' }
}

function Set-OrbitOptionalRegistryControl {
    param([string]$Name, [string]$Path, [string]$ValueName, [object]$Value, [string]$Kind)
    $file = Get-OrbitOptionalControlBackupPath $Name
    if (!(Test-Path -LiteralPath $file)) {
        $key = Get-Item -LiteralPath $Path -ErrorAction SilentlyContinue
        $exists = [bool]($key -and $key.GetValueNames() -contains $ValueName)
        [pscustomobject]@{ Path=$Path; Name=$ValueName; Exists=$exists; Value=$(if ($exists) { $key.GetValue($ValueName, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames) } else { $null }); Kind=$(if ($exists) { [string]$key.GetValueKind($ValueName) } else { $null }) } |
            ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $file -Encoding UTF8
    }
    if (!(Test-Path -LiteralPath $Path)) { New-Item -Path $Path -Force | Out-Null }
    New-ItemProperty -LiteralPath $Path -Name $ValueName -Value $Value -PropertyType $Kind -Force -ErrorAction Stop | Out-Null
    $written = (Get-Item -LiteralPath $Path -ErrorAction Stop).GetValue($ValueName)
    if ([string]$written -ne [string]$Value) { throw "Windows did not apply $ValueName." }
    Update-OrbitLiveSetting $Name
}

function Restore-OrbitOptionalRegistryControl {
    param([string]$Name)
    $file = Get-OrbitOptionalControlBackupPath $Name
    if (!(Test-Path -LiteralPath $file)) { throw 'No saved previous value was found.' }
    $saved = Get-Content -LiteralPath $file -Raw -ErrorAction Stop | ConvertFrom-Json
    if ($saved.Exists) {
        if (!(Test-Path -LiteralPath $saved.Path)) { New-Item -Path $saved.Path -Force | Out-Null }
        New-ItemProperty -LiteralPath $saved.Path -Name $saved.Name -Value $saved.Value -PropertyType $saved.Kind -Force -ErrorAction Stop | Out-Null
    } else {
        Remove-ItemProperty -LiteralPath $saved.Path -Name $saved.Name -ErrorAction SilentlyContinue
    }
    Remove-Item -LiteralPath $file -Force -ErrorAction Stop
    Update-OrbitLiveSetting $Name
}

function Disable-GuiCeipParticipation {
    try {
        Assert-OrbitOptionalPolicyEdition
        Set-OrbitOptionalRegistryControl 'ceip' 'HKLM:\SOFTWARE\Policies\Microsoft\SQMClient\Windows' 'CEIPEnable' 0 'DWord'
        return 'Success - Windows Customer Experience Improvement Program opt-out enabled. This does not disable required diagnostic data.'
    } catch { return "Failed: $($_.Exception.Message)" }
}

function Restore-GuiCeipParticipation {
    try { Restore-OrbitOptionalRegistryControl 'ceip'; return 'Success - previous CEIP policy restored.' }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Disable-GuiInkingTypingData {
    try {
        Assert-OrbitOptionalPolicyEdition
        Set-OrbitOptionalRegistryControl 'inking-data' 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\TextInput' 'AllowLinguisticDataCollection' 0 'DWord'
        return 'Success - optional inking and typing data collection disabled. Typing and handwriting still work.'
    } catch { return "Failed: $($_.Exception.Message)" }
}

function Restore-GuiInkingTypingData {
    try { Restore-OrbitOptionalRegistryControl 'inking-data'; return 'Success - previous inking and typing data policy restored.' }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Set-GuiFastKeyboardRepeat {
    try {
        # Repeat affects held keys in text fields; it does not change game input polling.
        Set-OrbitOptionalRegistryControl 'keyboard-repeat' 'HKCU:\Control Panel\Keyboard' 'KeyboardSpeed' '31' 'String'
        return 'Success - held keys repeat at the fastest Windows rate.'
    } catch { return "Failed: $($_.Exception.Message)" }
}

function Restore-GuiFastKeyboardRepeat {
    try { Restore-OrbitOptionalRegistryControl 'keyboard-repeat'; return 'Success - previous keyboard repeat speed restored.' }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Open-GuiInkingTypingSettings {
    try { Start-Process 'ms-settings:privacy-speechtyping'; return 'Opened Windows inking and typing privacy settings.' }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Get-OrbitPowerThrottlingBackupPath {
    $dir = Join-Path $env:ProgramData 'Orbit Tune\Backups'
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    return (Join-Path $dir 'power-throttling-latest.json')
}

function Get-OrbitPerformanceModeBackupPath {
    $dir = Join-Path $env:ProgramData 'Orbit Tune'
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    Join-Path $dir 'performance-mode-backup.json'
}

function Get-OrbitPerformanceSessionBackupPath {
    $dir = Join-Path $env:ProgramData 'Orbit Tune'
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    Join-Path $dir 'performance-session-backup.json'
}

function Get-OrbitSupportedGameProcesses {
    $known = @(
        'cod','cod26','BlackOps7','FortniteClient-Win64-Shipping','RocketLeague','cs2','r5apex',
        'VALORANT-Win64-Shipping','Marvel-Win64-Shipping','Marvel','Overwatch','RainbowSix','RainbowSix_Vulkan',
        'HaloInfinite','TslGame','Discovery','DeltaForceClient','destiny2','League of Legends','dota2','Deadlock',
        'bf6','Battlefield6','Battlefield','bf2042','EFT','EscapeFromTarkov','GTA5','FiveM_GTAProcess','Minecraft.Windows','FC27','EASportsFC27','EA SPORTS FC 27'
    )
    $excluded = @('steam','steamwebhelper','EpicGamesLauncher','EpicWebHelper','RiotClientServices','RiotClientUx','RiotClientUxRender')

    @(Get-Process -ErrorAction SilentlyContinue | Where-Object {
        if ($known -contains $_.ProcessName) { return $true }
        if ($excluded -contains $_.ProcessName -or $_.MainWindowHandle -eq 0) { return $false }
        try {
            $path = $_.MainModule.FileName
            return $path -like '*\steamapps\common\*' -or $path -like '*\Epic Games\*' -or $path -like '*\Riot Games\*'
        } catch { return $false }
    })
}

function Start-GuiPerformanceSession {
    try {
        $stateFile = Get-OrbitPerformanceSessionBackupPath
        if (Test-Path -LiteralPath $stateFile) { return 'Performance session is already active.' }

        $games = @(Get-OrbitSupportedGameProcesses)
        if ($games.Count -eq 0) { return 'No supported game is currently running.' }

        $gpuPreferencePath = 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'
        $gpuPreferenceKey = Get-Item -LiteralPath $gpuPreferencePath -ErrorAction SilentlyContinue
        $gameState = foreach ($game in $games) {
            $priority = try { [string]$game.PriorityClass } catch { 'Normal' }
            $path = try { [string]$game.MainModule.FileName } catch { $null }
            $gpuPreferenceExisted = $false
            $gpuPreferenceValue = $null
            if ($path -and $gpuPreferenceKey) {
                $gpuPreferenceExisted = $gpuPreferenceKey.GetValueNames() -contains $path
                if ($gpuPreferenceExisted) { $gpuPreferenceValue = $gpuPreferenceKey.GetValue($path, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames) }
            }
            [pscustomobject]@{
                Id = $game.Id
                Name = $game.ProcessName
                Path = $path
                PriorityClass = $priority
                GpuPreferenceExisted = [bool]$gpuPreferenceExisted
                GpuPreferenceValue = $gpuPreferenceValue
                QosPolicyName = if ($path) { "Orbit Tune Session $($game.Id)" } else { $null }
            }
        }

        $oneDriveProcesses = @(Get-Process -Name 'OneDrive' -ErrorAction SilentlyContinue)
        $oneDrivePaths = @($oneDriveProcesses | ForEach-Object { try { $_.MainModule.FileName } catch { $null } } | Where-Object { $_ } | Select-Object -Unique)
        if ($oneDrivePaths.Count -eq 0) {
            $defaultOneDrive = Join-Path $env:LOCALAPPDATA 'Microsoft\OneDrive\OneDrive.exe'
            if (Test-Path -LiteralPath $defaultOneDrive) { $oneDrivePaths = @($defaultOneDrive) }
        }

        $wallpaperProcesses = @(Get-Process -Name 'wallpaper32','wallpaper64','wallpaper_engine' -ErrorAction SilentlyContinue)
        $wallpaperState = @($wallpaperProcesses | ForEach-Object {
            $path = try { $_.MainModule.FileName } catch { $null }
            [pscustomobject]@{ Name = $_.ProcessName; Path = $path }
        })

        $captureRootNames = @('Medal','Overwolf','Outplayed')
        $captureProcesses = @(Get-Process -Name $captureRootNames -ErrorAction SilentlyContinue)
        $captureState = @($captureProcesses | ForEach-Object {
            [pscustomobject]@{ Name=$_.ProcessName; Path=$(try { $_.MainModule.FileName } catch { $null }) }
        } | Where-Object { $_.Path } | Sort-Object Path -Unique)
        $searchService = Get-Service -Name 'WSearch' -ErrorAction SilentlyContinue

        [pscustomobject]@{
            Created = (Get-Date).ToString('o')
            Games = @($gameState)
            OneDrive = [pscustomobject]@{ WasRunning = ($oneDriveProcesses.Count -gt 0); Paths = @($oneDrivePaths) }
            WallpaperEngine = [pscustomobject]@{ WasRunning = ($wallpaperProcesses.Count -gt 0); Processes = @($wallpaperState) }
            CaptureApps = [pscustomobject]@{ WasRunning = ($captureProcesses.Count -gt 0); Processes = @($captureState) }
            WindowsSearch = [pscustomobject]@{ Exists = ($null -ne $searchService); WasRunning = ($searchService -and $searchService.Status -eq 'Running') }
        } | ConvertTo-Json -Depth 7 | Set-Content -LiteralPath $stateFile -Encoding UTF8

        foreach ($game in $games) {
            try {
                if ([string]$game.PriorityClass -in @('Idle','BelowNormal','Normal')) { $game.PriorityClass = 'AboveNormal' }
            } catch { }
        }

        if (!(Test-Path -LiteralPath $gpuPreferencePath)) { New-Item -Path $gpuPreferencePath -Force | Out-Null }
        foreach ($savedGame in @($gameState)) {
            if (!$savedGame.Path) { continue }
            try { New-ItemProperty -LiteralPath $gpuPreferencePath -Name $savedGame.Path -Value 'GpuPreference=2;' -PropertyType String -Force | Out-Null } catch {}
            if ($savedGame.QosPolicyName -and (Get-Command New-NetQosPolicy -ErrorAction SilentlyContinue)) {
                try {
                    Get-NetQosPolicy -Name $savedGame.QosPolicyName -ErrorAction SilentlyContinue | Remove-NetQosPolicy -Confirm:$false -ErrorAction SilentlyContinue
                    New-NetQosPolicy -Name $savedGame.QosPolicyName -AppPathNameMatchCondition $savedGame.Path -IPProtocol Both -NetworkProfile All -DSCPAction 46 -ErrorAction Stop | Out-Null
                } catch {}
            }
        }

        if ($oneDriveProcesses.Count -gt 0) {
            $oneDriveExe = $oneDrivePaths | Select-Object -First 1
            if ($oneDriveExe) { Start-Process -FilePath $oneDriveExe -ArgumentList '/shutdown' -WindowStyle Hidden -Wait -ErrorAction SilentlyContinue }
            Start-Sleep -Milliseconds 400
            Get-Process -Name 'OneDrive' -ErrorAction SilentlyContinue | Stop-Process -ErrorAction SilentlyContinue
        }
        if ($wallpaperProcesses.Count -gt 0) { $wallpaperProcesses | Stop-Process -ErrorAction SilentlyContinue }
        if ($captureProcesses.Count -gt 0) {
            Get-Process -Name 'Medal','MedalEncoder','Overwolf','OverwolfBrowser','Outplayed' -ErrorAction SilentlyContinue | Stop-Process -ErrorAction SilentlyContinue
        }
        if ($searchService -and $searchService.Status -eq 'Running') {
            try { Stop-Service -Name 'WSearch' -Force -ErrorAction Stop } catch {}
        }

        Write-Log "Performance session started for $($games.Count) supported game process(es)"
        'Performance session active. Game priority, high-performance GPU preference and temporary QoS were applied; supported background activity was paused where found.'
    } catch { "ERROR: $($_.Exception.Message)" }
}

function Restore-GuiPerformanceSession {
    try {
        $stateFile = Get-OrbitPerformanceSessionBackupPath
        if (!(Test-Path -LiteralPath $stateFile)) { return 'Performance session is already restored.' }
        $state = Get-Content -LiteralPath $stateFile -Raw | ConvertFrom-Json

        foreach ($savedGame in @($state.Games)) {
            try {
                $game = Get-Process -Id ([int]$savedGame.Id) -ErrorAction Stop
                if ($game.ProcessName -ne [string]$savedGame.Name) { continue }
                $game.PriorityClass = [System.Enum]::Parse([System.Diagnostics.ProcessPriorityClass], [string]$savedGame.PriorityClass, $true)
            } catch { }
        }

        $gpuPreferencePath = 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'
        foreach ($savedGame in @($state.Games)) {
            if ($savedGame.Path) {
                try {
                    if ($savedGame.GpuPreferenceExisted) {
                        if (!(Test-Path -LiteralPath $gpuPreferencePath)) { New-Item -Path $gpuPreferencePath -Force | Out-Null }
                        New-ItemProperty -LiteralPath $gpuPreferencePath -Name ([string]$savedGame.Path) -Value ([string]$savedGame.GpuPreferenceValue) -PropertyType String -Force | Out-Null
                    }
                    else { Remove-ItemProperty -LiteralPath $gpuPreferencePath -Name ([string]$savedGame.Path) -ErrorAction SilentlyContinue }
                } catch {}
            }
            if ($savedGame.QosPolicyName -and (Get-Command Remove-NetQosPolicy -ErrorAction SilentlyContinue)) {
                try { Get-NetQosPolicy -Name ([string]$savedGame.QosPolicyName) -ErrorAction SilentlyContinue | Remove-NetQosPolicy -Confirm:$false -ErrorAction SilentlyContinue } catch {}
            }
        }

        if ($state.OneDrive.WasRunning -and !(Get-Process -Name 'OneDrive' -ErrorAction SilentlyContinue)) {
            $oneDriveExe = @($state.OneDrive.Paths) | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1
            if ($oneDriveExe) { Start-Process -FilePath $oneDriveExe -ErrorAction SilentlyContinue }
        }

        if ($state.WallpaperEngine.WasRunning) {
            foreach ($wallpaper in @($state.WallpaperEngine.Processes)) {
                if (!$wallpaper.Path -or !(Test-Path -LiteralPath $wallpaper.Path)) { continue }
                if (!(Get-Process -Name ([string]$wallpaper.Name) -ErrorAction SilentlyContinue)) {
                    Start-Process -FilePath ([string]$wallpaper.Path) -ErrorAction SilentlyContinue
                }
            }
        }

        if ($state.CaptureApps.WasRunning) {
            foreach ($capture in @($state.CaptureApps.Processes)) {
                if (!$capture.Path -or !(Test-Path -LiteralPath $capture.Path)) { continue }
                if (!(Get-Process -Name ([string]$capture.Name) -ErrorAction SilentlyContinue)) {
                    Start-Process -FilePath ([string]$capture.Path) -ErrorAction SilentlyContinue
                }
            }
        }

        if ($state.WindowsSearch.Exists -and $state.WindowsSearch.WasRunning) {
            try { Start-Service -Name 'WSearch' -ErrorAction Stop } catch {}
        }

        Remove-Item -LiteralPath $stateFile -Force
        Write-Log 'Performance session ended and previous process state was restored'
        'Performance session restored. Saved priorities, GPU preferences, temporary QoS, Search and supported background apps were returned to their previous state.'
    } catch { "ERROR: $($_.Exception.Message)" }
}

function Get-OrbitAppearanceSettingBackupPath {
    param([Parameter(Mandatory=$true)][string]$Name)
    $dir = (Get-OrbitUserBackupDir)
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    Join-Path $dir ("windows-appearance-{0}.json" -f $Name)
}

function Set-OrbitAppearanceSetting {
    param(
        [Parameter(Mandatory=$true)][string]$BackupName,
        [Parameter(Mandatory=$true)][string]$Path,
        [Parameter(Mandatory=$true)][string]$Name,
        [Parameter(Mandatory=$true)][ValidateSet('DWord','String')][string]$Type,
        [Parameter(Mandatory=$true)]$Value,
        [Parameter(Mandatory=$true)][string]$SuccessMessage
    )
    try {
        $backupPath = Get-OrbitAppearanceSettingBackupPath $BackupName
        if (!(Test-Path -LiteralPath $backupPath)) {
            $existing = Get-ItemProperty -LiteralPath $Path -Name $Name -ErrorAction SilentlyContinue
            [pscustomobject]@{
                Created = (Get-Date).ToString('o')
                Path = $Path
                Name = $Name
                Type = $Type
                Existed = ($null -ne $existing)
                Value = if ($null -ne $existing) { $existing.($Name) } else { $null }
            } | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $backupPath -Encoding UTF8
        }
        if ($Type -eq 'DWord') { Set-OrbitRegDword $Path $Name ([int]$Value) }
        else { Set-OrbitRegString $Path $Name ([string]$Value) }
        Update-OrbitLiveSetting $BackupName
        Write-Log ("Appearance setting applied: {0}" -f $BackupName)
        return $SuccessMessage
    } catch { return "ERROR: $($_.Exception.Message)" }
}

function Restore-OrbitAppearanceSetting {
    param(
        [Parameter(Mandatory=$true)][string]$BackupName,
        [Parameter(Mandatory=$true)][string]$AlreadyMessage,
        [Parameter(Mandatory=$true)][string]$SuccessMessage
    )
    try {
        $backupPath = Get-OrbitAppearanceSettingBackupPath $BackupName
        if (!(Test-Path -LiteralPath $backupPath)) { return $AlreadyMessage }
        $backup = Get-Content -LiteralPath $backupPath -Raw | ConvertFrom-Json
        if ($backup.Existed) {
            if ($backup.Type -eq 'DWord') { Set-OrbitRegDword ([string]$backup.Path) ([string]$backup.Name) ([int]$backup.Value) }
            else { Set-OrbitRegString ([string]$backup.Path) ([string]$backup.Name) ([string]$backup.Value) }
        } else {
            Remove-ItemProperty -LiteralPath ([string]$backup.Path) -Name ([string]$backup.Name) -ErrorAction SilentlyContinue
        }
        Remove-Item -LiteralPath $backupPath -Force
        Update-OrbitLiveSetting $BackupName
        Write-Log ("Appearance setting restored: {0}" -f $BackupName)
        return $SuccessMessage
    } catch { return "ERROR: $($_.Exception.Message)" }
}

function Disable-GuiTransparencyEffects {
    Set-OrbitAppearanceSetting 'transparency' 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' 'EnableTransparency' 'DWord' 0 'Success - transparency effects disabled. No theme, font, ClearType, wallpaper or scaling settings were changed.'
}
function Restore-GuiTransparencyEffects {
    Restore-OrbitAppearanceSetting 'transparency' 'Transparency effects are already using their previous setting.' 'Success - the previous transparency setting was restored exactly.'
}

function Disable-GuiTaskbarAnimations {
    Set-OrbitAppearanceSetting 'taskbar-animations' 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' 'TaskbarAnimations' 'DWord' 0 'Success - taskbar animations disabled. Sign out or restart Explorer if the change is not immediately visible.'
}
function Restore-GuiTaskbarAnimations {
    Restore-OrbitAppearanceSetting 'taskbar-animations' 'Taskbar animations are already using their previous setting.' 'Success - the previous taskbar animation setting was restored exactly.'
}

function Disable-GuiMinimiseAnimations {
    Set-OrbitAppearanceSetting 'minimise-animations' 'HKCU:\Control Panel\Desktop\WindowMetrics' 'MinAnimate' 'String' '0' 'Success - minimise/maximise window animations disabled. Sign out once if the change is not immediately visible.'
}
function Restore-GuiMinimiseAnimations {
    Restore-OrbitAppearanceSetting 'minimise-animations' 'Minimise/maximise animations are already using their previous setting.' 'Success - the previous minimise/maximise animation setting was restored exactly.'
}

function Disable-GuiAeroPeek {
    Set-OrbitAppearanceSetting 'aero-peek' 'HKCU:\Software\Microsoft\Windows\DWM' 'EnableAeroPeek' 'DWord' 0 'Success - Aero Peek disabled. No other desktop visual settings were changed.'
}
function Restore-GuiAeroPeek {
    Restore-OrbitAppearanceSetting 'aero-peek' 'Aero Peek is already using its previous setting.' 'Success - the previous Aero Peek setting was restored exactly.'
}

# Legacy restore support for builds up to v0.23.3.26. New builds never apply this bundled tweak.
function Get-OrbitAppearanceBackupPath {
    $dir = (Get-OrbitUserBackupDir)
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    Join-Path $dir 'windows-appearance-safe-v3.json'
}
function Restore-GuiLeanVisualEffects {
    try {
        $backupPath = Get-OrbitAppearanceBackupPath
        if (!(Test-Path -LiteralPath $backupPath)) { return 'Legacy Windows appearance backup was not found.' }
        $backup = Get-Content -LiteralPath $backupPath -Raw | ConvertFrom-Json
        foreach ($item in @($backup.Values)) {
            if ($item.Existed) {
                if ($item.Type -eq 'DWord') { Set-OrbitRegDword ([string]$item.Path) ([string]$item.Name) ([int]$item.Value) }
                else { Set-OrbitRegString ([string]$item.Path) ([string]$item.Name) ([string]$item.Value) }
            } else {
                Remove-ItemProperty -LiteralPath ([string]$item.Path) -Name ([string]$item.Name) -ErrorAction SilentlyContinue
            }
        }
        Remove-Item -LiteralPath $backupPath -Force
        Write-Log 'Legacy bundled Windows appearance values restored'
        return 'Success - legacy Orbit Tune appearance values were restored from their exact backup.'
    } catch { return "ERROR: $($_.Exception.Message)" }
}

function Enable-GuiPerformanceMode {
    try {
        $stateFile = Get-OrbitPerformanceModeBackupPath
        function Get-OrbitRegValueOrNull([string]$Path, [string]$Name) {
            try { Get-ItemPropertyValue -LiteralPath $Path -Name $Name -ErrorAction Stop } catch { $null }
        }

        if (!(Test-Path -LiteralPath $stateFile)) {
            $schemeText = powercfg /getactivescheme | Out-String
            $scheme = if ($schemeText -match '[0-9a-fA-F-]{36}') { $Matches[0] } else { $null }
            [pscustomobject]@{
                ActivePowerScheme = $scheme
                AutoGameModeEnabled = Get-OrbitRegValueOrNull 'HKCU:\Software\Microsoft\GameBar' 'AutoGameModeEnabled'
                GameDvrEnabled = Get-OrbitRegValueOrNull 'HKCU:\System\GameConfigStore' 'GameDVR_Enabled'
                AppCaptureEnabled = Get-OrbitRegValueOrNull 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR' 'AppCaptureEnabled'
                UseNexusForGameBarEnabled = Get-OrbitRegValueOrNull 'HKCU:\Software\Microsoft\GameBar' 'UseNexusForGameBarEnabled'
            } | ConvertTo-Json | Set-Content -LiteralPath $stateFile -Encoding UTF8
        }

        $cpu = (Get-CimInstance Win32_Processor -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty Name)
        if ($cpu -match 'AMD|Ryzen') { powercfg /setactive SCHEME_BALANCED | Out-Null }
        else { powercfg /setactive SCHEME_MIN | Out-Null }

        Set-OrbitRegDword 'HKCU:\Software\Microsoft\GameBar' 'AutoGameModeEnabled' 1
        Set-OrbitRegDword 'HKCU:\System\GameConfigStore' 'GameDVR_Enabled' 0
        Set-OrbitRegDword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR' 'AppCaptureEnabled' 0
        Set-OrbitRegDword 'HKCU:\Software\Microsoft\GameBar' 'UseNexusForGameBarEnabled' 0
        'Orbit Game Mode is on. The previous power and capture settings were saved.'
    } catch { "ERROR: $($_.Exception.Message)" }
}

function Restore-GuiPerformanceMode {
    try {
        Restore-GuiPerformanceSession | Out-Null
        $stateFile = Get-OrbitPerformanceModeBackupPath
        if (!(Test-Path -LiteralPath $stateFile)) { return 'Orbit Game Mode is already off.' }
        $state = Get-Content -LiteralPath $stateFile -Raw | ConvertFrom-Json

        function Restore-OrbitRegValue([string]$Path, [string]$Name, $Value) {
            if ($null -eq $Value) {
                Remove-ItemProperty -LiteralPath $Path -Name $Name -ErrorAction SilentlyContinue
            } else {
                if (!(Test-Path -LiteralPath $Path)) { New-Item -Path $Path -Force | Out-Null }
                New-ItemProperty -LiteralPath $Path -Name $Name -Value ([int]$Value) -PropertyType DWord -Force | Out-Null
            }
        }

        if ($state.ActivePowerScheme) { powercfg /setactive $state.ActivePowerScheme | Out-Null }
        Restore-OrbitRegValue 'HKCU:\Software\Microsoft\GameBar' 'AutoGameModeEnabled' $state.AutoGameModeEnabled
        Restore-OrbitRegValue 'HKCU:\System\GameConfigStore' 'GameDVR_Enabled' $state.GameDvrEnabled
        Restore-OrbitRegValue 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR' 'AppCaptureEnabled' $state.AppCaptureEnabled
        Restore-OrbitRegValue 'HKCU:\Software\Microsoft\GameBar' 'UseNexusForGameBarEnabled' $state.UseNexusForGameBarEnabled
        Remove-Item -LiteralPath $stateFile -Force
        'Orbit Game Mode is off. The saved power and capture settings were restored.'
    } catch { "ERROR: $($_.Exception.Message)" }
}

function Disable-GuiPowerThrottling {
    try {
        $path = 'HKLM:\SYSTEM\CurrentControlSet\Control\Power\PowerThrottling'
        $backupPath = Get-OrbitPowerThrottlingBackupPath
        if (!(Test-Path -LiteralPath $backupPath)) {
            $existing = Get-ItemProperty -Path $path -Name 'PowerThrottlingOff' -ErrorAction SilentlyContinue
            [pscustomobject]@{
                ValueExisted = ($null -ne $existing)
                Value = if ($null -ne $existing) { [int]$existing.PowerThrottlingOff } else { $null }
                Created = (Get-Date).ToString('o')
            } | ConvertTo-Json | Set-Content -LiteralPath $backupPath -Encoding UTF8
        }
        Set-OrbitRegDword $path 'PowerThrottlingOff' 1
        Write-Log 'Windows power throttling disabled with exact-value backup'
        return 'Success - Windows power throttling disabled. The previous policy value was backed up for exact restoration. Restart recommended.'
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Restore-GuiPowerThrottling {
    try {
        $backupPath = Get-OrbitPowerThrottlingBackupPath
        if (!(Test-Path -LiteralPath $backupPath)) { return 'Failed - no saved power-throttling value exists yet.' }
        $backup = Get-Content -LiteralPath $backupPath -Raw | ConvertFrom-Json
        $path = 'HKLM:\SYSTEM\CurrentControlSet\Control\Power\PowerThrottling'
        if ($backup.ValueExisted) { Set-OrbitRegDword $path 'PowerThrottlingOff' ([int]$backup.Value) }
        else { Remove-ItemProperty -Path $path -Name 'PowerThrottlingOff' -ErrorAction SilentlyContinue }
        Remove-Item -LiteralPath $backupPath -Force
        Write-Log 'Windows power throttling policy restored'
        return 'Success - the previous Windows power-throttling policy was restored. Restart recommended.'
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Enable-GuiFileExtensions {
    try {
        Save-OrbitSettingBackup -Name 'file-extensions' -Values @(
            'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced|HideFileExt')
        Set-OrbitRegDword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' 'HideFileExt' 0
        Update-OrbitLiveSetting 'file-extensions'
        Write-Log 'File extensions enabled'
        return 'Success - File Explorer will show known file extensions. Restart Explorer if the view does not refresh.'
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Restore-GuiFileExtensions {
    param([switch]$OnlyIfBackedUp)
    try {
        return Invoke-OrbitSettingRestore -Name 'file-extensions' -Label 'file extension visibility' -OnlyIfBackedUp:$OnlyIfBackedUp -Fallback {
            Set-OrbitRegDword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' 'HideFileExt' 1
        }
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Disable-GuiSearchHighlights {
    try {
        Save-OrbitSettingBackup -Name 'search-highlights' -Values @(
            'HKCU:\Software\Microsoft\Windows\CurrentVersion\SearchSettings|IsDynamicSearchBoxEnabled',
            'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Search|EnableDynamicContentInWSB')
        Set-OrbitRegDword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\SearchSettings' 'IsDynamicSearchBoxEnabled' 0
        Set-OrbitRegDword 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Search' 'EnableDynamicContentInWSB' 0
        Write-Log 'Search highlights disabled'
        return 'Success - Search highlights and dynamic search-box content disabled.'
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Restore-GuiSearchHighlights {
    param([switch]$OnlyIfBackedUp)
    try {
        return Invoke-OrbitSettingRestore -Name 'search-highlights' -Label 'Search highlights' -OnlyIfBackedUp:$OnlyIfBackedUp -Fallback {
            Set-OrbitRegDword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\SearchSettings' 'IsDynamicSearchBoxEnabled' 1
            Remove-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Search' 'EnableDynamicContentInWSB' -ErrorAction SilentlyContinue
        }
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Disable-GuiAudioDucking {
    try {
        Save-OrbitSettingBackup -Name 'audio-ducking' -Values @(
            'HKCU:\Software\Microsoft\Multimedia\Audio|UserDuckingPreference')
        Set-OrbitRegDword 'HKCU:\Software\Microsoft\Multimedia\Audio' 'UserDuckingPreference' 3
        Write-Log 'Windows communications audio ducking disabled'
        return 'Success - Windows will no longer lower other audio automatically during communications.'
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Restore-GuiAudioDucking {
    param([switch]$OnlyIfBackedUp)
    try {
        return Invoke-OrbitSettingRestore -Name 'audio-ducking' -Label 'audio ducking' -OnlyIfBackedUp:$OnlyIfBackedUp -Fallback {
            Remove-ItemProperty 'HKCU:\Software\Microsoft\Multimedia\Audio' 'UserDuckingPreference' -ErrorAction SilentlyContinue
        }
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

# Loudness Equalisation: Windows' own effect that evens out volume, so quiet game sounds (footsteps)
# come up and loud ones (explosions) come down. It lives on the Enhancements tab, which many sound
# drivers hide. Devices that already carry Microsoft's effects only need the option ticked; devices
# that don't get Microsoft's effects attached (their driver's own effects are backed up and come back
# when the switch is turned off).
$script:OrbitAudioRender = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\MMDevices\Audio\Render'
$script:OrbitLeqValue = '{fc52a749-4be9-4510-896e-966ba6525980},3'
$script:OrbitLeqRelease = '{9c00eeed-edce-4cd8-ae08-cb05e8ef57a0},3'
$script:OrbitSysFxOff = '{1da5d803-d492-4edd-8c23-e0c0ffee7f0e},5'
$script:OrbitMsLfx = @('{62dc1a93-ae24-464c-a43e-452f824c4250}', '{C9453E73-8C5C-4463-9984-AF8BAB2F5447}')
$script:OrbitFx = '{d04e05a6-594b-4fb6-a80d-01af5eed7d1d}'
$script:OrbitFxModes = '{d3993a3f-99c2-4402-b5ec-a92a0367664b}'

function Get-OrbitActiveSpeakers {
    if (!(Test-Path $script:OrbitAudioRender)) { return @() }
    @(Get-ChildItem $script:OrbitAudioRender -ErrorAction SilentlyContinue | Where-Object {
        (Get-ItemProperty -LiteralPath $_.PSPath -Name DeviceState -ErrorAction SilentlyContinue).DeviceState -eq 1
    } | ForEach-Object {
        $fx = Join-Path $script:OrbitAudioRender "$($_.PSChildName)\FxProperties"
        $name = (Get-ItemProperty -LiteralPath (Join-Path $script:OrbitAudioRender "$($_.PSChildName)\Properties") -Name '{a45c254e-df1c-4efd-8020-67d146a850e0},2' -ErrorAction SilentlyContinue).'{a45c254e-df1c-4efd-8020-67d146a850e0},2'
        [pscustomobject]@{ Fx = $fx; Name = $(if ($name) { [string]$name } else { 'Audio device' }) }
    })
}

function Test-OrbitHasMicrosoftEffects([string]$Fx) {
    $key = Get-Item -LiteralPath $Fx -ErrorAction SilentlyContinue
    if (!$key) { return $false }
    foreach ($n in "$($script:OrbitFx),1", "$($script:OrbitFx),5") { if ([string]$key.GetValue($n) -in $script:OrbitMsLfx) { return $true } }
    return $false
}

# Adds values to the backup without overwriting ones saved earlier, so a device plugged in later
# is still backed up, and turning the switch off always returns the very first state.
function Add-OrbitLoudnessBackup([string[]]$Values) {
    $file = Get-OrbitSettingBackupPath -Name 'loudness-equalisation'
    $saved = @()
    if (Test-Path -LiteralPath $file) { $saved = @((Get-Content -LiteralPath $file -Raw | ConvertFrom-Json).Values) }
    $known = @{}; foreach ($s in $saved) { $known["$($s.Path)|$($s.Name)"] = $true }
    $new = @(foreach ($entry in $Values) {
        if ($known[$entry]) { continue }
        $path, $valueName = $entry -split '\|', 2
        $key = Get-Item -LiteralPath $path -ErrorAction SilentlyContinue
        $exists = [bool]($null -ne $key -and ($key.GetValueNames() -contains $valueName))
        [pscustomobject]@{ Path = $path; Name = $valueName; Existed = $exists
            Kind = if ($exists) { [string]$key.GetValueKind($valueName) } else { $null }
            Value = if ($exists) { $key.GetValue($valueName, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames) } else { $null } }
    })
    [pscustomobject]@{ Created = (Get-Date).ToString('o'); Values = @($saved) + $new } | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $file -Encoding UTF8
}

# Windows lets Administrators set and delete values under a sound device's FxProperties key, but
# not create subkeys. PowerShell's registry commands ask for both, so they are refused. These open
# the key asking only for what is allowed.
function Open-OrbitFxKey([string]$Fx) {
    $sub = $Fx -replace '^HKLM:\\', ''
    $key = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($sub, [Microsoft.Win32.RegistryKeyPermissionCheck]::ReadWriteSubTree,
        [System.Security.AccessControl.RegistryRights]'SetValue, QueryValues, ReadKey')
    if (!$key) { throw "Sound device key not found: $Fx" }
    return $key
}

function Set-OrbitFxValue([string]$Fx, [string]$Name, $Value, [string]$Kind) {
    $key = Open-OrbitFxKey $Fx
    try { $key.SetValue($Name, $Value, [Microsoft.Win32.RegistryValueKind]$Kind) } finally { $key.Close() }
}

function Remove-OrbitFxValue([string]$Fx, [string]$Name) {
    $key = Open-OrbitFxKey $Fx
    try { if ($key.GetValueNames() -contains $Name) { $key.DeleteValue($Name) } } finally { $key.Close() }
}

function Restart-OrbitAudio {
    try { Restart-Service -Name Audiosrv -Force -ErrorAction Stop; return $true }
    catch { Write-Log "Could not restart Windows Audio: $($_.Exception.Message)" 'WARN'; return $false }
}

function Enable-GuiLoudnessEqualisation {
    if (!(Assert-Admin)) { return 'Failed - run the app as Administrator' }
    try {
        $devices = Get-OrbitActiveSpeakers
        if (!$devices.Count) { return 'Failed - no headphones or speakers were found. Plug them in and try again.' }
        $done = @(); $added = @(); $failed = @()
        foreach ($d in $devices) {
            try {
                if (!(Test-Path -LiteralPath $d.Fx)) { New-Item -Path $d.Fx -Force -ErrorAction Stop | Out-Null }
                $hidden = !(Test-OrbitHasMicrosoftEffects $d.Fx)
                $names = @($script:OrbitLeqValue, $script:OrbitLeqRelease, $script:OrbitSysFxOff)
                $vendor = @(13, 14, 15, 19, 20, 7 | ForEach-Object { "$($script:OrbitFx),$_" })
                if ($hidden) { $names += @(1, 2, 3, 5, 6 | ForEach-Object { "$($script:OrbitFx),$_" }) + $vendor + "$($script:OrbitFxModes),5" + "$($script:OrbitFxModes),6" }
                Add-OrbitLoudnessBackup @($names | ForEach-Object { "$($d.Fx)|$_" })
                if ($hidden) {
                    # Composite and endpoint effect lists take priority over these, so the driver's own are moved aside.
                    foreach ($v in $vendor) { Remove-OrbitFxValue $d.Fx $v }
                    foreach ($p in @(@(1, '{62dc1a93-ae24-464c-a43e-452f824c4250}'), @(2, '{637c490d-eee3-4c0a-973f-371958802da2}'), @(3, '{5860E1C5-F95C-4a7a-8EC8-8AEF24F379A1}'), @(5, '{62dc1a93-ae24-464c-a43e-452f824c4250}'), @(6, '{637c490d-eee3-4c0a-973f-371958802da2}'))) {
                        Set-OrbitFxValue $d.Fx "$($script:OrbitFx),$($p[0])" $p[1] 'String'
                    }
                    foreach ($n in 5, 6) { Set-OrbitFxValue $d.Fx "$($script:OrbitFxModes),$n" ([string[]]@('{C18E2F7E-933D-4965-B7D1-1EEF228D2AF3}')) 'MultiString' }
                }
                Set-OrbitFxValue $d.Fx $script:OrbitLeqValue ([byte[]](0x0b,0,0,0,1,0,0,0,0xff,0xff,0,0)) 'Binary'
                if (!((Get-Item -LiteralPath $d.Fx).GetValueNames() -contains $script:OrbitLeqRelease)) {
                    Set-OrbitFxValue $d.Fx $script:OrbitLeqRelease ([byte[]](3,0,0,0,1,0,0,0,4,0,0,0)) 'Binary'
                }
                # "Disable all enhancements" would switch it straight back off.
                Set-OrbitFxValue $d.Fx $script:OrbitSysFxOff 0 'DWord'
                if ($hidden) { $added += $d.Name } else { $done += $d.Name }
            }
            catch { $failed += $d.Name; Write-Log "Loudness Equalisation could not be set on $($d.Name): $($_.Exception.Message)" 'WARN' }
        }
        if (!($done.Count + $added.Count)) { return "Failed - Windows would not let Orbit Tune change your sound devices ($($failed -join ', '))." }
        $restarted = Restart-OrbitAudio
        Write-Log "Loudness Equalisation on: $(@($done + $added) -join ', ')$(if ($added) { " (effects added to $($added -join ', '))" })"
        $text = "Success - Loudness Equalisation is on for $(@($done + $added) -join ', ')."
        if ($added) { $text += " Windows' sound effects were added to $($added -join ', ') so the option could be used." }
        if ($failed) { $text += " It could not be set on $($failed -join ', ')." }
        if (!$restarted) { $text += ' Restart your PC to hear it.' }
        return $text
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Restore-GuiLoudnessEqualisation {
    param([switch]$OnlyIfBackedUp)
    if (!(Assert-Admin)) { return 'Failed - run the app as Administrator' }
    try {
        $file = Get-OrbitSettingBackupPath -Name 'loudness-equalisation'
        if (Test-Path -LiteralPath $file) {
            $failed = 0
            foreach ($v in @((Get-Content -LiteralPath $file -Raw | ConvertFrom-Json).Values)) {
                try {
                    if (!(Test-Path -LiteralPath $v.Path)) { continue }   # device no longer exists
                    if ([bool]$v.Existed) {
                        $kind = [string]$v.Kind
                        if ($kind -eq 'Binary') { $value = [byte[]]@($v.Value) }
                        elseif ($kind -eq 'MultiString') { $value = [string[]]@($v.Value) }
                        elseif ($kind -eq 'DWord') { $value = [int]$v.Value }
                        else { $value = [string]$v.Value }
                        Set-OrbitFxValue $v.Path $v.Name $value $v.Kind
                    }
                    else { Remove-OrbitFxValue $v.Path $v.Name }
                }
                catch { $failed++; Write-Log "Could not restore $($v.Name) on $($v.Path): $($_.Exception.Message)" 'WARN' }
            }
            if ($failed) { return "Failed - $failed sound setting(s) could not be put back. Your backup was kept, so you can try again." }
            Remove-Item -LiteralPath $file -Force
            [void](Restart-OrbitAudio)
            return 'Success - Loudness Equalisation is off and your sound devices are back as they were.'
        }
        $result = Invoke-OrbitSettingRestore -Name 'loudness-equalisation' -Label 'sound effects' -OnlyIfBackedUp:$OnlyIfBackedUp -Fallback {
            foreach ($d in Get-OrbitActiveSpeakers) {
                if ((Get-Item -LiteralPath $d.Fx -ErrorAction SilentlyContinue).GetValueNames() -contains $script:OrbitLeqValue) {
                    Set-OrbitFxValue $d.Fx $script:OrbitLeqValue ([byte[]](0x0b,0,0,0,1,0,0,0,0,0,0,0)) 'Binary'
                }
            }
        }
        if ($result -like 'Success*') { [void](Restart-OrbitAudio); return 'Success - Loudness Equalisation is off and your sound devices are back as they were.' }
        return $result
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

# NTFS housekeeping. Last-access updates write a timestamp every time a file or folder is read;
# 8.3 short names (PROGRA~1) are an extra name made for every new file, only old DOS software uses them.
# Both are the values `fsutil behavior set disablelastaccess 1` / `disable8dot3 1` write.
$script:OrbitFileSystem = 'HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem'

function Disable-GuiLastAccessUpdates {
    if (!(Assert-Admin)) { return 'Failed - run the app as Administrator' }
    try {
        Save-OrbitSettingBackup -Name 'ntfs-last-access' -Values @("$($script:OrbitFileSystem)|NtfsDisableLastAccessUpdate")
        Set-OrbitRegDword $script:OrbitFileSystem 'NtfsDisableLastAccessUpdate' ([int]-2147483647)   # 0x80000001: user set, updates off
        Write-Log 'NTFS last-access time updates turned off'
        return 'Success - Windows will stop noting the time every file is opened. Restart your PC to apply.'
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Restore-GuiLastAccessUpdates {
    param([switch]$OnlyIfBackedUp)
    if (!(Assert-Admin)) { return 'Failed - run the app as Administrator' }
    try {
        return Invoke-OrbitSettingRestore -Name 'ntfs-last-access' -Label 'last-access time' -OnlyIfBackedUp:$OnlyIfBackedUp -Fallback {
            Set-OrbitRegDword $script:OrbitFileSystem 'NtfsDisableLastAccessUpdate' ([int]-2147483646)   # 0x80000002: Windows decides
        }
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Disable-GuiShortFileNames {
    if (!(Assert-Admin)) { return 'Failed - run the app as Administrator' }
    try {
        Save-OrbitSettingBackup -Name 'ntfs-8dot3' -Values @("$($script:OrbitFileSystem)|NtfsDisable8dot3NameCreation")
        Set-OrbitRegDword $script:OrbitFileSystem 'NtfsDisable8dot3NameCreation' 1
        Write-Log 'NTFS 8.3 short name creation turned off'
        return 'Success - new files no longer get an old-style short name. Files you already have keep theirs. Restart your PC to apply.'
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Restore-GuiShortFileNames {
    param([switch]$OnlyIfBackedUp)
    if (!(Assert-Admin)) { return 'Failed - run the app as Administrator' }
    try {
        return Invoke-OrbitSettingRestore -Name 'ntfs-8dot3' -Label 'short file name' -OnlyIfBackedUp:$OnlyIfBackedUp -Fallback {
            Set-OrbitRegDword $script:OrbitFileSystem 'NtfsDisable8dot3NameCreation' 2
        }
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Disable-GuiStickyKeyPrompts {
    try {
        Save-OrbitSettingBackup -Name 'sticky-key-prompts' -Values @(
            'HKCU:\Control Panel\Accessibility\StickyKeys|Flags',
            'HKCU:\Control Panel\Accessibility\Keyboard Response|Flags',
            'HKCU:\Control Panel\Accessibility\ToggleKeys|Flags')
        Set-OrbitRegString 'HKCU:\Control Panel\Accessibility\StickyKeys' 'Flags' '506'
        Set-OrbitRegString 'HKCU:\Control Panel\Accessibility\Keyboard Response' 'Flags' '122'
        Set-OrbitRegString 'HKCU:\Control Panel\Accessibility\ToggleKeys' 'Flags' '58'
        Update-OrbitLiveSetting 'sticky-key-prompts'
        Write-Log 'Accessibility shortcut prompts disabled'
        return 'Success - Sticky Keys, Filter Keys and Toggle Keys shortcut prompts disabled.'
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Restore-GuiStickyKeyPrompts {
    param([switch]$OnlyIfBackedUp)
    try {
        return Invoke-OrbitSettingRestore -Name 'sticky-key-prompts' -Label 'accessibility shortcut prompts' -OnlyIfBackedUp:$OnlyIfBackedUp -Fallback {
            Set-OrbitRegString 'HKCU:\Control Panel\Accessibility\StickyKeys' 'Flags' '510'
            Set-OrbitRegString 'HKCU:\Control Panel\Accessibility\Keyboard Response' 'Flags' '126'
            Set-OrbitRegString 'HKCU:\Control Panel\Accessibility\ToggleKeys' 'Flags' '62'
        }
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Disable-GuiDriverUpdates {
    try {
        Save-OrbitSettingBackup -Name 'driver-updates' -Values @(
            'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate|ExcludeWUDriversInQualityUpdate')
        Set-OrbitRegDword 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate' 'ExcludeWUDriversInQualityUpdate' 1
        Write-Log 'Driver delivery through Windows Update disabled'
        return 'Success - quality updates will no longer include drivers. Security and normal Windows updates remain enabled.'
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Restore-GuiDriverUpdates {
    param([switch]$OnlyIfBackedUp)
    try {
        return Invoke-OrbitSettingRestore -Name 'driver-updates' -Label 'Windows Update driver delivery' -OnlyIfBackedUp:$OnlyIfBackedUp -Fallback {
            Remove-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate' 'ExcludeWUDriversInQualityUpdate' -ErrorAction SilentlyContinue
        }
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Enable-GuiNoAutoRestart {
    try {
        Save-OrbitSettingBackup -Name 'no-auto-restart' -Values @(
            'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU|NoAutoRebootWithLoggedOnUsers',
            'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU|AUPowerManagement')
        $path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU'
        Set-OrbitRegDword $path 'NoAutoRebootWithLoggedOnUsers' 1
        Set-OrbitRegDword $path 'AUPowerManagement' 0
        Write-Log 'Automatic update restarts while signed in disabled'
        return 'Success - Windows Update will not automatically restart while a user is signed in. Updates remain enabled.'
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Restore-GuiAutoRestart {
    param([switch]$OnlyIfBackedUp)
    try {
        return Invoke-OrbitSettingRestore -Name 'no-auto-restart' -Label 'Windows Update restart policy' -OnlyIfBackedUp:$OnlyIfBackedUp -Fallback {
            Remove-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU' 'NoAutoRebootWithLoggedOnUsers' -ErrorAction SilentlyContinue
            Remove-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU' 'AUPowerManagement' -ErrorAction SilentlyContinue
        }
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Disable-GuiTailoredExperiences {
    try {
        Save-OrbitSettingBackup -Name 'tailored-experiences' -Values @(
            'HKCU:\Software\Microsoft\Windows\CurrentVersion\Privacy|TailoredExperiencesWithDiagnosticDataEnabled',
            'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager|SubscribedContent-338393Enabled')
        Set-OrbitRegDword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Privacy' 'TailoredExperiencesWithDiagnosticDataEnabled' 0
        Set-OrbitRegDword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager' 'SubscribedContent-338393Enabled' 0
        return 'Success - tailored experiences and diagnostic-data recommendations disabled.'
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Restore-GuiTailoredExperiences {
    param([switch]$OnlyIfBackedUp)
    try {
        return Invoke-OrbitSettingRestore -Name 'tailored-experiences' -Label 'tailored experiences' -OnlyIfBackedUp:$OnlyIfBackedUp -Fallback {
            Set-OrbitRegDword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Privacy' 'TailoredExperiencesWithDiagnosticDataEnabled' 1
            Set-OrbitRegDword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager' 'SubscribedContent-338393Enabled' 1
        }
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Disable-GuiFeedbackPrompts {
    try {
        Save-OrbitSettingBackup -Name 'feedback-prompts' -Values @(
            'HKCU:\Software\Microsoft\Siuf\Rules|NumberOfSIUFInPeriod',
            'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection|DoNotShowFeedbackNotifications')
        Set-OrbitRegDword 'HKCU:\Software\Microsoft\Siuf\Rules' 'NumberOfSIUFInPeriod' 0
        Set-OrbitRegDword 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection' 'DoNotShowFeedbackNotifications' 1
        return 'Success - Windows feedback requests disabled.'
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Restore-GuiFeedbackPrompts {
    param([switch]$OnlyIfBackedUp)
    try {
        return Invoke-OrbitSettingRestore -Name 'feedback-prompts' -Label 'Windows feedback prompts' -OnlyIfBackedUp:$OnlyIfBackedUp -Fallback {
            Remove-ItemProperty 'HKCU:\Software\Microsoft\Siuf\Rules' 'NumberOfSIUFInPeriod' -ErrorAction SilentlyContinue
            Remove-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection' 'DoNotShowFeedbackNotifications' -ErrorAction SilentlyContinue
        }
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Disable-GuiSetupSuggestions {
    try {
        Save-OrbitSettingBackup -Name 'setup-suggestions' -Values @(
            'HKCU:\Software\Microsoft\Windows\CurrentVersion\UserProfileEngagement|ScoobeSystemSettingEnabled',
            'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager|SubscribedContent-310093Enabled')
        Set-OrbitRegDword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\UserProfileEngagement' 'ScoobeSystemSettingEnabled' 0
        Set-OrbitRegDword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager' 'SubscribedContent-310093Enabled' 0
        return 'Success - finish-setting-up and welcome suggestions disabled.'
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Restore-GuiSetupSuggestions {
    param([switch]$OnlyIfBackedUp)
    try {
        return Invoke-OrbitSettingRestore -Name 'setup-suggestions' -Label 'setup suggestions' -OnlyIfBackedUp:$OnlyIfBackedUp -Fallback {
            Set-OrbitRegDword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\UserProfileEngagement' 'ScoobeSystemSettingEnabled' 1
            Set-OrbitRegDword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager' 'SubscribedContent-310093Enabled' 1
        }
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Disable-GuiLockScreenNotifications {
    try {
        Save-OrbitSettingBackup -Name 'lock-screen-notifications' -Values @(
            'HKCU:\Software\Microsoft\Windows\CurrentVersion\Notifications\Settings|NOC_GLOBAL_SETTING_ALLOW_TOASTS_ABOVE_LOCK')
        Set-OrbitRegDword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Notifications\Settings' 'NOC_GLOBAL_SETTING_ALLOW_TOASTS_ABOVE_LOCK' 0
        return 'Success - notification banners on the lock screen disabled.'
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Restore-GuiLockScreenNotifications {
    param([switch]$OnlyIfBackedUp)
    try {
        return Invoke-OrbitSettingRestore -Name 'lock-screen-notifications' -Label 'lock-screen notifications' -OnlyIfBackedUp:$OnlyIfBackedUp -Fallback {
            Remove-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Notifications\Settings' 'NOC_GLOBAL_SETTING_ALLOW_TOASTS_ABOVE_LOCK' -ErrorAction SilentlyContinue
        }
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Enable-GuiHiddenFiles {
    try {
        Save-OrbitSettingBackup -Name 'hidden-files' -Values @(
            'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced|Hidden')
        Set-OrbitRegDword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' 'Hidden' 1
        Update-OrbitLiveSetting 'hidden-files'
        return 'Success - hidden files are now visible in File Explorer.'
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Restore-GuiHiddenFiles {
    param([switch]$OnlyIfBackedUp)
    try {
        return Invoke-OrbitSettingRestore -Name 'hidden-files' -Label 'hidden file visibility' -OnlyIfBackedUp:$OnlyIfBackedUp -Fallback {
            Set-OrbitRegDword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' 'Hidden' 2
        }
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Enable-GuiExplorerFullPath {
    try {
        Save-OrbitSettingBackup -Name 'explorer-full-path' -Values @(
            'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\CabinetState|FullPath')
        Set-OrbitRegDword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\CabinetState' 'FullPath' 1
        Update-OrbitLiveSetting 'explorer-full-path'
        return 'Success - File Explorer title bars will show the full path where supported.'
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Restore-GuiExplorerFullPath {
    param([switch]$OnlyIfBackedUp)
    try {
        return Invoke-OrbitSettingRestore -Name 'explorer-full-path' -Label 'Explorer full path' -OnlyIfBackedUp:$OnlyIfBackedUp -Fallback {
            Set-OrbitRegDword 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\CabinetState' 'FullPath' 0
        }
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Get-OrbitFolderSize {
    param([string]$Path)
    if (!(Test-Path -LiteralPath $Path)) { return 0L }
    return [long]((Get-ChildItem -LiteralPath $Path -File -Recurse -Force -ErrorAction SilentlyContinue |
        Measure-Object -Property Length -Sum).Sum)
}

function Format-OrbitBytes {
    param([long]$Bytes)
    if ($Bytes -ge 1GB) { return ('{0:N2} GB' -f ($Bytes / 1GB)) }
    if ($Bytes -ge 1MB) { return ('{0:N1} MB' -f ($Bytes / 1MB)) }
    if ($Bytes -ge 1KB) { return ('{0:N1} KB' -f ($Bytes / 1KB)) }
    return "$Bytes B"
}

function Get-GuiCleanupScan {
    $categories = [ordered]@{
        'User temporary files' = $env:TEMP
        'Windows temporary files' = "$env:WINDIR\Temp"
        'DirectX shader cache' = "$env:LOCALAPPDATA\D3DSCache"
        'Windows error reports' = "$env:ProgramData\Microsoft\Windows\WER"
        'User crash dumps' = "$env:LOCALAPPDATA\CrashDumps"
        'Thumbnail cache' = "$env:LOCALAPPDATA\Microsoft\Windows\Explorer"
    }
    $total = 0L
    $lines = foreach ($item in $categories.GetEnumerator()) {
        $size = Get-OrbitFolderSize $item.Value
        $total += $size
        '{0}: {1}' -f $item.Key, (Format-OrbitBytes $size)
    }
    return "Clean-up scan complete.`n`n$($lines -join "`n")`n`nPotentially recoverable: $(Format-OrbitBytes $total)`n`nNothing was deleted. Select individual clean-up actions below."
}

function Get-GuiCleanupCatalogue {
    $items = @(
        [ordered]@{ id='userTemp'; title='User temporary files'; description='Unused temporary files for the current account.'; icon='cleanup'; paths=@($env:TEMP); warning=$false }
        [ordered]@{ id='windowsTemp'; title='Windows temporary files'; description='Temporary operating-system files that are not currently in use.'; icon='windows'; paths=@("$env:WINDIR\Temp"); warning=$false }
        [ordered]@{ id='directxCache'; title='DirectX shader cache'; description='Compiled DirectX shaders. Games rebuild them after cleaning.'; icon='gpu'; paths=@("$env:LOCALAPPDATA\D3DSCache"); warning=$true }
        [ordered]@{ id='gpuCaches'; title='AMD / NVIDIA shader caches'; description='Vendor shader caches. The next game launch may briefly compile shaders.'; icon='gpu'; paths=@("$env:LOCALAPPDATA\AMD\DxCache", "$env:LOCALAPPDATA\AMD\GLCache", "$env:LOCALAPPDATA\NVIDIA\DXCache", "$env:LOCALAPPDATA\NVIDIA\GLCache", "$env:ProgramData\NVIDIA Corporation\NV_Cache"); warning=$true }
        [ordered]@{ id='crashReports'; title='Crash reports and dumps'; description='Old Windows Error Reporting files and user crash dumps.'; icon='document'; paths=@("$env:ProgramData\Microsoft\Windows\WER", "$env:LOCALAPPDATA\CrashDumps"); warning=$false }
        [ordered]@{ id='thumbnails'; title='Thumbnail cache'; description='Explorer preview cache; Windows recreates thumbnails as needed.'; icon='apps'; paths=@("$env:LOCALAPPDATA\Microsoft\Windows\Explorer"); pattern='thumbcache_*.db'; warning=$false }
        [ordered]@{ id='deliveryCache'; title='Delivery Optimisation cache'; description='Downloaded Windows Update delivery files that are safe to reacquire.'; icon='network'; paths=@("$env:WINDIR\SoftwareDistribution\DeliveryOptimization"); warning=$false }
    )
    foreach ($item in $items) {
        $bytes = 0L
        foreach ($path in $item.paths) {
            if ($item.pattern) {
                $bytes += [long]((Get-ChildItem -LiteralPath $path -Filter $item.pattern -File -Force -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum)
            } else { $bytes += Get-OrbitFolderSize $path }
        }
        [pscustomobject]@{ id=$item.id; title=$item.title; description=$item.description; icon=$item.icon; bytes=$bytes; size=(Format-OrbitBytes $bytes); warning=$item.warning }
    }
}

function Get-GuiCleanupScanJson {
    $items = @(Get-GuiCleanupCatalogue)
    [pscustomobject]@{ success=$true; scanned=(Get-Date).ToString('o'); total=[long](($items | Measure-Object bytes -Sum).Sum); items=$items } | ConvertTo-Json -Depth 5 -Compress
}

function Invoke-GuiCleanupSelected {
    param([Parameter(Mandatory=$true)][string[]]$Categories)
    $allowed = @('userTemp','windowsTemp','directxCache','gpuCaches','crashReports','thumbnails','deliveryCache')
    if (@($Categories).Count -eq 0 -or @($Categories | Where-Object { $_ -notin $allowed }).Count -gt 0) { return 'ERROR: Choose at least one recognised cleaner category.' }
    $before = @(Get-GuiCleanupCatalogue | Where-Object id -in $Categories)
    foreach ($id in $Categories) {
        switch ($id) {
            'userTemp' { [void](Clear-OrbitFolderContents $env:TEMP) }
            'windowsTemp' { [void](Clear-OrbitFolderContents "$env:WINDIR\Temp") }
            'directxCache' { [void](Clear-OrbitFolderContents "$env:LOCALAPPDATA\D3DSCache") }
            'gpuCaches' { @("$env:LOCALAPPDATA\AMD\DxCache", "$env:LOCALAPPDATA\AMD\GLCache", "$env:LOCALAPPDATA\NVIDIA\DXCache", "$env:LOCALAPPDATA\NVIDIA\GLCache", "$env:ProgramData\NVIDIA Corporation\NV_Cache") | ForEach-Object { [void](Clear-OrbitFolderContents $_) } }
            'crashReports' { @("$env:ProgramData\Microsoft\Windows\WER", "$env:LOCALAPPDATA\CrashDumps") | ForEach-Object { [void](Clear-OrbitFolderContents $_) } }
            'thumbnails' { Get-ChildItem -LiteralPath "$env:LOCALAPPDATA\Microsoft\Windows\Explorer" -Filter 'thumbcache_*.db' -File -Force -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue }
            'deliveryCache' { [void](Clear-OrbitFolderContents "$env:WINDIR\SoftwareDistribution\DeliveryOptimization") }
        }
    }
    $attempted = [long](($before | Measure-Object bytes -Sum).Sum)
    return "Cleaner finished. Attempted to recover $(Format-OrbitBytes $attempted). Files in use were safely kept."
}

function Clear-OrbitFolderContents {
    param([string]$Path)
    if (!(Test-Path -LiteralPath $Path)) { return 0 }
    $before = Get-OrbitFolderSize $Path
    Get-ChildItem -LiteralPath $Path -Force -ErrorAction SilentlyContinue |
        Remove-Item -Force -Recurse -ErrorAction SilentlyContinue
    return $before
}

function Clear-GuiUserTemp {
    $bytes = Clear-OrbitFolderContents $env:TEMP
    return "User temporary files cleaned. Attempted to recover $(Format-OrbitBytes $bytes). Files currently in use were kept."
}

function Clear-GuiWindowsTemp {
    $bytes = Clear-OrbitFolderContents "$env:WINDIR\Temp"
    return "Windows temporary files cleaned. Attempted to recover $(Format-OrbitBytes $bytes). Files currently in use were kept."
}

function Clear-GuiDirectXCache {
    $bytes = Clear-OrbitFolderContents "$env:LOCALAPPDATA\D3DSCache"
    return "DirectX shader cache cleaned ($(Format-OrbitBytes $bytes)). Games may compile shaders again on their next launch."
}

function Clear-GuiCrashReports {
    $a = Clear-OrbitFolderContents "$env:ProgramData\Microsoft\Windows\WER"
    $b = Clear-OrbitFolderContents "$env:LOCALAPPDATA\CrashDumps"
    return "Old crash reports cleaned ($(Format-OrbitBytes ($a + $b)))."
}

function Get-GuiWindowsUpdateStatus {
    $pending = (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired') -or
               (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending')
    $service = Get-Service wuauserv -ErrorAction SilentlyContinue
    $driverPolicy = Get-ItemPropertyValue 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate' 'ExcludeWUDriversInQualityUpdate' -ErrorAction SilentlyContinue
    return "Windows Update status`n`nService: $($service.Status)`nRestart pending: $(if($pending){'Yes'}else{'No'})`nDriver replacement policy: $(if($driverPolicy -eq 1){'Blocked'}else{'Windows default'})"
}

function Start-GuiComponentStoreScan {
    Start-Process cmd.exe -Verb RunAs -ArgumentList '/k DISM /Online /Cleanup-Image /ScanHealth'
    return 'Opened the supported DISM component-store scan. This is diagnostic and does not change files.'
}

function Start-GuiDiskScan {
    Start-Process cmd.exe -Verb RunAs -ArgumentList '/k chkdsk C: /scan'
    return 'Opened an online scan of the Windows drive. No reboot or repair was requested.'
}

function New-GuiBatteryReport {
    $path = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Orbit-Tune-Battery-Report.html'
    powercfg /batteryreport /output $path | Out-Null
    if (Test-Path $path) { Start-Process $path; return "Battery report created on the Desktop: $path" }
    return 'Battery report was not available. Desktop PCs without a battery may not support it.'
}

function Start-GuiEnergyReport {
    $path = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Orbit-Tune-Energy-Report.html'
    Start-Process cmd.exe -Verb RunAs -ArgumentList "/k powercfg /energy /duration 60 /output `"$path`""
    return 'Opened a 60-second Windows energy diagnostic. The report will be saved to the Desktop.'
}

function Start-GuiSleepStudy {
    $path = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Orbit-Tune-SleepStudy.html'
    Start-Process cmd.exe -Verb RunAs -ArgumentList "/k powercfg /sleepstudy /output `"$path`""
    return 'Opened Windows SleepStudy. Supported Modern Standby systems will save the report to the Desktop.'
}

function Open-GuiFocusSettings {
    Start-Process 'ms-settings:quietmomentshome'
    return 'Opened Focus settings.'
}

function Open-GuiDynamicLightingSettings {
    Start-Process 'ms-settings:personalization-lighting'
    return 'Opened Dynamic Lighting settings. Turn it off only when Windows lighting effects and compatible RGB-device control are not wanted.'
}

function Open-GuiPowerSettings {
    Start-Process 'ms-settings:powersleep'
    return 'Opened Power and battery settings.'
}

function Get-OrbitLatencyBackupPath {
    $dir = Join-Path $env:ProgramData 'Orbit Tune\Backups'
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    return (Join-Path $dir 'network-latency-latest.json')
}

function Get-GuiLatencyReadiness {
    $adapter = Get-SlxdeActiveInternetAdapter
    if (!$adapter) { return 'No active physical network adapter was found.' }
    $props = Get-NetAdapterAdvancedProperty -Name $adapter.Name -ErrorAction SilentlyContinue
    $find = { param($pattern) ($props | Where-Object DisplayName -Match $pattern | Select-Object -First 1).DisplayValue }
    $rss = Get-NetAdapterRss -Name $adapter.Name -ErrorAction SilentlyContinue
    return @"
Advanced latency readiness

Adapter: $($adapter.Name)
Link: $($adapter.LinkSpeed)
Interrupt moderation: $(& $find 'Interrupt Moderation')
Energy Efficient / Green Ethernet: $(& $find 'Energy Efficient|Green Ethernet')
Flow control: $(& $find '^Flow Control$')
Receive Side Scaling: $(if($rss){$rss.Enabled}else{'Not exposed by driver'})

These settings are adapter-dependent. Orbit Tune only changes properties exposed by the installed driver.
"@
}

function Enable-GuiNetworkLatencyProfile {
    $adapter = Get-SlxdeActiveInternetAdapter
    if (!$adapter) { return 'Failed - no active physical adapter found.' }
    # Only the settings this profile changes are saved, so undoing it leaves the rest alone.
    $props = @(Get-NetAdapterAdvancedProperty -Name $adapter.Name -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -match '^(Interrupt Moderation|Flow Control)$' })
    $backupPath = Get-OrbitLatencyBackupPath
    if (Test-Path -LiteralPath $backupPath) {
        $saved = Get-Content -LiteralPath $backupPath -Raw | ConvertFrom-Json
        if ($saved.Adapter -ne $adapter.Name) { return "Failed - this profile is still on for '$($saved.Adapter)'. Switch it off first, then on again for '$($adapter.Name)'." }
    }
    else {
        [pscustomobject]@{
            Adapter = $adapter.Name
            Created = (Get-Date).ToString('o')
            Properties = @($props | Select-Object DisplayName, DisplayValue)
            RssEnabled = [bool](Get-NetAdapterRss -Name $adapter.Name -ErrorAction SilentlyContinue).Enabled
        } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $backupPath -Encoding UTF8
    }
    $changes = New-Object System.Collections.Generic.List[string]
    foreach ($target in @(
        @{ Pattern='^Interrupt Moderation$'; Value='Disabled' },
        @{ Pattern='^Flow Control$'; Value='Disabled' }
    )) {
        foreach ($prop in $props | Where-Object DisplayName -Match $target.Pattern) {
            try {
                Set-NetAdapterAdvancedProperty -Name $adapter.Name -DisplayName $prop.DisplayName -DisplayValue $target.Value -NoRestart -ErrorAction Stop
                $changes.Add("$($prop.DisplayName): $($target.Value)")
            } catch { $changes.Add("$($prop.DisplayName): unsupported value") }
        }
    }
    try { Enable-NetAdapterRss -Name $adapter.Name -ErrorAction Stop; $changes.Add('Receive Side Scaling: Enabled') } catch {}
    return "Advanced network latency profile applied to $($adapter.Name).`n`n$($changes -join "`n")`n`nOriginal driver values were backed up. This profile can increase CPU and power use."
}

function Restore-GuiNetworkLatencyProfile {
    $path = Get-OrbitLatencyBackupPath
    if (!(Test-Path $path)) { return 'Failed - no network latency backup exists yet.' }
    $backup = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json
    $restored = 0
    foreach ($prop in $backup.Properties) {
        try {
            Set-NetAdapterAdvancedProperty -Name $backup.Adapter -DisplayName $prop.DisplayName -DisplayValue $prop.DisplayValue -NoRestart -ErrorAction Stop
            $restored++
        } catch {}
    }
    try {
        if ($backup.RssEnabled) { Enable-NetAdapterRss -Name $backup.Adapter -ErrorAction Stop }
        else { Disable-NetAdapterRss -Name $backup.Adapter -ErrorAction Stop }
    } catch {}
    Remove-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue
    return "Restored $restored saved driver properties for $($backup.Adapter). Reconnect or restart if the adapter does not refresh immediately."
}

# Nagle's algorithm: Windows normally holds back small TCP packets to batch them, and delays
# acknowledgements. Turning both off on the active connection sends small packets straight away.
# Helps TCP-based games, launchers and voice; most shooters use UDP and are unaffected.
function Get-OrbitNagleBackupPath {
    $dir = Join-Path $env:ProgramData 'Orbit Tune\Backups'
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    return Join-Path $dir 'nagle-off.json'
}

function Enable-GuiNagleOff {
    if (!(Assert-Admin)) { return 'Failed - run the app as Administrator' }
    try {
        $adapter = Get-SlxdeActiveInternetAdapter
        if (!$adapter) { return 'Failed - no active physical adapter found.' }
        $guid = [string]$adapter.InterfaceGuid
        if ([string]::IsNullOrWhiteSpace($guid)) { return 'Failed - the active adapter has no interface ID.' }
        $path = "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\$guid"
        if (!(Test-Path -LiteralPath $path)) { return "Failed - no TCP/IP settings found for $($adapter.Name)." }
        $backupPath = Get-OrbitNagleBackupPath
        if (!(Test-Path -LiteralPath $backupPath)) {
            $key = Get-Item -LiteralPath $path
            $names = @($key.GetValueNames())
            [pscustomobject]@{
                Adapter = $adapter.Name; InterfaceGuid = $guid; Created = (Get-Date).ToString('o')
                AckExisted = $names -contains 'TcpAckFrequency'; AckValue = if ($names -contains 'TcpAckFrequency') { $key.GetValue('TcpAckFrequency') } else { $null }
                NoDelayExisted = $names -contains 'TCPNoDelay'; NoDelayValue = if ($names -contains 'TCPNoDelay') { $key.GetValue('TCPNoDelay') } else { $null }
            } | ConvertTo-Json | Set-Content -LiteralPath $backupPath -Encoding UTF8
        }
        New-ItemProperty -LiteralPath $path -Name 'TcpAckFrequency' -PropertyType DWord -Value 1 -Force | Out-Null
        New-ItemProperty -LiteralPath $path -Name 'TCPNoDelay' -PropertyType DWord -Value 1 -Force | Out-Null
        Write-Log "Disabled Nagle's algorithm and delayed ACK on $($adapter.Name)"
        return "Success - Nagle's algorithm and delayed acknowledgements are off for $($adapter.Name). Reconnect or restart to apply."
    }
    catch {
        Write-Log "Nagle change failed: $($_.Exception.Message)" 'ERROR'
        return "Failed: $($_.Exception.Message)"
    }
}

function Restore-GuiNagleOff {
    if (!(Assert-Admin)) { return 'Failed - run the app as Administrator' }
    $backupPath = Get-OrbitNagleBackupPath
    if (!(Test-Path -LiteralPath $backupPath)) { return 'Failed - no Nagle backup exists yet.' }
    try {
        $b = Get-Content -LiteralPath $backupPath -Raw | ConvertFrom-Json
        $path = "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\$($b.InterfaceGuid)"
        if (Test-Path -LiteralPath $path) {
            if ($b.AckExisted) { New-ItemProperty -LiteralPath $path -Name 'TcpAckFrequency' -PropertyType DWord -Value ([int]$b.AckValue) -Force | Out-Null }
            else { Remove-ItemProperty -LiteralPath $path -Name 'TcpAckFrequency' -ErrorAction SilentlyContinue }
            if ($b.NoDelayExisted) { New-ItemProperty -LiteralPath $path -Name 'TCPNoDelay' -PropertyType DWord -Value ([int]$b.NoDelayValue) -Force | Out-Null }
            else { Remove-ItemProperty -LiteralPath $path -Name 'TCPNoDelay' -ErrorAction SilentlyContinue }
        }
        Remove-Item -LiteralPath $backupPath -Force
        Write-Log "Restored saved Nagle settings for $($b.Adapter)"
        return "Restored the saved Nagle settings for $($b.Adapter). Reconnect or restart to apply."
    }
    catch {
        Write-Log "Nagle restore failed: $($_.Exception.Message)" 'ERROR'
        return "Failed: $($_.Exception.Message)"
    }
}

# High-resolution timer: since Windows 10 2004 a program's timer request only affects that
# program, unless GlobalTimerResolutionRequests is set (Windows 11). With it set, Orbit Tune
# holds a 0.5 ms timer while it is open (minimised is fine), for steadier game frame pacing.
function Get-OrbitTimerBackupPath {
    $dir = Join-Path $env:ProgramData 'Orbit Tune\Backups'
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    return Join-Path $dir 'timer-resolution.json'
}

function Enable-GuiTimerResolution {
    if (!(Assert-Admin)) { return 'Failed - run the app as Administrator' }
    try {
        $path = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\kernel'
        $backup = Get-OrbitTimerBackupPath
        if (!(Test-Path -LiteralPath $backup)) {
            $key = Get-Item -LiteralPath $path
            $exists = @($key.GetValueNames()) -contains 'GlobalTimerResolutionRequests'
            [pscustomobject]@{ Existed = $exists; Value = if ($exists) { $key.GetValue('GlobalTimerResolutionRequests') } else { $null } } |
                ConvertTo-Json | Set-Content -LiteralPath $backup -Encoding UTF8
        }
        New-ItemProperty -LiteralPath $path -Name 'GlobalTimerResolutionRequests' -PropertyType DWord -Value 1 -Force | Out-Null
        Write-Log 'Enabled global timer resolution requests'
        return 'Success - Orbit Tune now holds a 0.5 ms system timer while it is open (minimised is fine). Restart Windows once for it to apply to games. Uses slightly more power, so leave it off on battery.'
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Restore-GuiTimerResolution {
    if (!(Assert-Admin)) { return 'Failed - run the app as Administrator' }
    $backup = Get-OrbitTimerBackupPath
    if (!(Test-Path -LiteralPath $backup)) { return 'Failed - no timer resolution backup exists yet.' }
    try {
        $b = Get-Content -LiteralPath $backup -Raw | ConvertFrom-Json
        $path = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\kernel'
        if ($b.Existed) { New-ItemProperty -LiteralPath $path -Name 'GlobalTimerResolutionRequests' -PropertyType DWord -Value ([int]$b.Value) -Force | Out-Null }
        else { Remove-ItemProperty -LiteralPath $path -Name 'GlobalTimerResolutionRequests' -ErrorAction SilentlyContinue }
        Remove-Item -LiteralPath $backup -Force
        return 'Restored the saved timer setting. Orbit Tune no longer holds a high-resolution timer.'
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

# Packet coalescing: Windows can merge incoming TCP segments (RSC, per adapter) and UDP
# datagrams (URO, Windows 11) before handing them to apps. That saves CPU on big downloads
# but can hold game packets back a little. Turning both off hands packets over one by one.
function Get-OrbitCoalescingBackupPath {
    $dir = Join-Path $env:ProgramData 'Orbit Tune\Backups'
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    return Join-Path $dir 'packet-coalescing.json'
}

function Get-OrbitUroState {
    $line = (netsh int udp show global 2>$null) | Where-Object { $_ -match 'Receive Offload State' } | Select-Object -First 1
    if ($line -match ':\s*(\w+)') { return $Matches[1].ToLower() }
    return $null
}

function Disable-GuiPacketCoalescing {
    if (!(Assert-Admin)) { return 'Failed - run the app as Administrator' }
    try {
        $adapter = Get-SlxdeActiveInternetAdapter
        if (!$adapter) { return 'Failed - no active physical adapter found.' }
        $backupPath = Get-OrbitCoalescingBackupPath
        $rsc = Get-NetAdapterRsc -Name $adapter.Name -ErrorAction SilentlyContinue
        $uro = Get-OrbitUroState
        if (!(Test-Path -LiteralPath $backupPath)) {
            [pscustomobject]@{
                Adapter = $adapter.Name
                RscSupported = [bool]$rsc
                RscIPv4 = if ($rsc) { [bool]$rsc.IPv4Enabled } else { $null }
                RscIPv6 = if ($rsc) { [bool]$rsc.IPv6Enabled } else { $null }
                Uro = $uro
            } | ConvertTo-Json | Set-Content -LiteralPath $backupPath -Encoding UTF8
        }
        $done = New-Object System.Collections.Generic.List[string]
        if ($rsc) { Disable-NetAdapterRsc -Name $adapter.Name -ErrorAction Stop; $done.Add('TCP receive segment coalescing off') }
        else { $done.Add('TCP receive segment coalescing not exposed by this adapter') }
        if ($uro) {
            netsh int udp set global uro=disabled | Out-Null
            if ((Get-OrbitUroState) -eq 'disabled') { $done.Add('UDP receive offload off') } else { $done.Add('UDP receive offload could not be changed') }
        } else { $done.Add('UDP receive offload not available on this Windows version') }
        Write-Log "Packet coalescing changed on $($adapter.Name): $($done -join '; ')"
        return "Success - $($adapter.Name): $($done -join ', ')."
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Restore-GuiPacketCoalescing {
    if (!(Assert-Admin)) { return 'Failed - run the app as Administrator' }
    $backupPath = Get-OrbitCoalescingBackupPath
    if (!(Test-Path -LiteralPath $backupPath)) { return 'Failed - no packet coalescing backup exists yet.' }
    try {
        $b = Get-Content -LiteralPath $backupPath -Raw | ConvertFrom-Json
        if ($b.RscSupported) {
            if ($b.RscIPv4) { Enable-NetAdapterRsc -Name $b.Adapter -IPv4 -ErrorAction SilentlyContinue } else { Disable-NetAdapterRsc -Name $b.Adapter -IPv4 -ErrorAction SilentlyContinue }
            if ($b.RscIPv6) { Enable-NetAdapterRsc -Name $b.Adapter -IPv6 -ErrorAction SilentlyContinue } else { Disable-NetAdapterRsc -Name $b.Adapter -IPv6 -ErrorAction SilentlyContinue }
        }
        if ($b.Uro -in @('enabled','disabled')) { netsh int udp set global "uro=$($b.Uro)" | Out-Null }
        Remove-Item -LiteralPath $backupPath -Force
        return "Restored the saved packet coalescing settings for $($b.Adapter)."
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

# Bufferbloat mode: a smaller TCP receive window means each download keeps less data waiting in
# the router, so other traffic (game packets) waits less. It costs download speed.
function Get-OrbitAutoTuningLevel {
    $setting = Get-NetTCPSetting -SettingName Internet -ErrorAction SilentlyContinue
    if ($setting -and $setting.AutoTuningLevelLocal) { return ([string]$setting.AutoTuningLevelLocal).ToLowerInvariant() }
    return $null
}

function Get-OrbitBufferbloatBackupPath {
    $dir = Join-Path $env:ProgramData 'Orbit Tune\Backups'
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    return Join-Path $dir 'bufferbloat.json'
}

function Enable-GuiBufferbloatMode {
    if (!(Assert-Admin)) { return 'Failed - run the app as Administrator' }
    try {
        $level = Get-OrbitAutoTuningLevel
        if (!$level) { return 'Failed - Windows did not report its current download window setting.' }
        $path = Get-OrbitBufferbloatBackupPath
        if (!(Test-Path -LiteralPath $path)) { [pscustomobject]@{ Level = $level } | ConvertTo-Json | Set-Content -LiteralPath $path -Encoding UTF8 }
        netsh int tcp set global autotuninglevel=highlyrestricted | Out-Null
        if ((Get-OrbitAutoTuningLevel) -ne 'highlyrestricted') { return 'Failed - Windows did not accept the change.' }
        Write-Log "Bufferbloat mode on (was $level)"
        return "Success - Bufferbloat mode is on. Downloads will be slower. Run the Internet quality test before and after to see if it helps you."
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Restore-GuiBufferbloatMode {
    if (!(Assert-Admin)) { return 'Failed - run the app as Administrator' }
    $path = Get-OrbitBufferbloatBackupPath
    if (!(Test-Path -LiteralPath $path)) { return 'Failed - no saved bufferbloat setting was found.' }
    try {
        $level = [string](Get-Content -LiteralPath $path -Raw | ConvertFrom-Json).Level
        if ($level -notin @('disabled','highlyrestricted','restricted','normal','experimental')) { $level = 'normal' }
        netsh int tcp set global "autotuninglevel=$level" | Out-Null
        if ((Get-OrbitAutoTuningLevel) -ne $level) { return 'Failed - Windows did not accept the change.' }
        Remove-Item -LiteralPath $path -Force
        return "Success - Bufferbloat mode is off and full download speed is back."
    }
    catch { return "Failed: $($_.Exception.Message)" }
}
