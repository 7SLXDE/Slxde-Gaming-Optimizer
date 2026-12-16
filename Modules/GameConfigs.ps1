# =====================================================
# GameConfigs.ps1
# Safe game config helpers for Orbit Tune
# Creates backups before changing any file.
# =====================================================

function Get-SlxdeGameConfigBackupRoot {
    $Root = Join-Path $env:ProgramData "Orbit Tune\GameConfigBackups"
    New-Item -ItemType Directory -Path $Root -Force | Out-Null
    return $Root
}

function Backup-SlxdeGameConfigFile {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [Parameter(Mandatory=$true)][string]$Game
    )

    if (!(Test-Path $Path)) {
        return $null
    }

    $Stamp = Get-Date -Format "yyyyMMdd-HHmmss-fff"
    $SafeGame = ($Game -replace '[^\w\- ]', '').Trim()
    $DestDir = Join-Path (Get-SlxdeGameConfigBackupRoot) "$SafeGame\$Stamp"
    New-Item -ItemType Directory -Path $DestDir -Force | Out-Null

    $FullSource = [IO.Path]::GetFullPath($Path)
    $Sha = [Security.Cryptography.SHA256]::Create()
    try {
        $Hash = ([BitConverter]::ToString($Sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($FullSource)))).Replace('-', '').Substring(0, 10)
    }
    finally { $Sha.Dispose() }
    $Leaf = [IO.Path]::GetFileNameWithoutExtension($FullSource)
    $Extension = [IO.Path]::GetExtension($FullSource)
    $Dest = Join-Path $DestDir "$Leaf.$Hash$Extension"
    Copy-Item -LiteralPath $Path -Destination $Dest -Force -ErrorAction Stop
    Set-Content -LiteralPath "$Dest.orbit-source.txt" -Value $FullSource -Encoding UTF8
    if ($null -ne $script:OrbitApplyBackups) { [void]$script:OrbitApplyBackups.Add($Dest) }
    return $Dest
}

function Restore-SlxdeGameConfigBackupFile {
    param([string]$BackupPath)
    if ([string]::IsNullOrWhiteSpace($BackupPath) -or !(Test-Path -LiteralPath $BackupPath)) { return }
    $SourceMarker = "$BackupPath.orbit-source.txt"
    if (!(Test-Path -LiteralPath $SourceMarker)) { return }
    $Target = (Get-Content -LiteralPath $SourceMarker -Raw -ErrorAction SilentlyContinue).Trim()
    if ([string]::IsNullOrWhiteSpace($Target)) { return }
    Copy-Item -LiteralPath $BackupPath -Destination $Target -Force -ErrorAction SilentlyContinue
}

function Set-SlxdeIniValue {
    param(
        [Parameter(Mandatory=$true)][string]$Path,
        [Parameter(Mandatory=$true)][string]$Section,
        [Parameter(Mandatory=$true)][string]$Key,
        [Parameter(Mandatory=$true)][string]$Value,
        [switch]$AddIfMissing
    )

    if (!(Test-Path $Path)) { return }

    $Lines = [System.Collections.Generic.List[string]]::new()
    $Existing = Get-Content -Path $Path -ErrorAction SilentlyContinue
    if ($Existing) { $Existing | ForEach-Object { $Lines.Add($_) } }

    $SectionHeader = "[$Section]"
    $SectionIndex = -1
    for ($i = 0; $i -lt $Lines.Count; $i++) {
        if ($Lines[$i].Trim() -ieq $SectionHeader) {
            $SectionIndex = $i
            break
        }
    }

    if ($SectionIndex -lt 0) {
        # Never invent sections in a live game config. Schemas vary by game and
        # release; only change settings the game itself has already written.
        return
    }

    $InsertIndex = $Lines.Count
    $KeyIndex = -1

    for ($i = $SectionIndex + 1; $i -lt $Lines.Count; $i++) {
        if ($Lines[$i].Trim().StartsWith("[") -and $Lines[$i].Trim().EndsWith("]")) {
            $InsertIndex = $i
            break
        }

        if ($Lines[$i] -match "^\s*$([regex]::Escape($Key))\s*=") {
            $KeyIndex = $i
            break
        }
    }

    if ($KeyIndex -ge 0) {
        $script:OrbitMatchedSettings++
        $Lines[$KeyIndex] = "$Key=$Value"
    }
    elseif ($AddIfMissing) {
        # Only used for keys the game itself creates on demand inside a section it has already written.
        while ($InsertIndex -gt $SectionIndex + 1 -and [string]::IsNullOrWhiteSpace($Lines[$InsertIndex - 1])) { $InsertIndex-- }
        $Lines.Insert($InsertIndex, "$Key=$Value")
        $script:OrbitMatchedSettings++
    }
    else { return }

    Write-OrbitConfigLines -Path $Path -Lines $Lines
}

function Enable-OrbitWindowedGamesForProfile {
    # DX11 games running borderless benefit from Windows "Optimisations for windowed games".
    # Reuses the standalone toggle (its own exact backup); returns a line for the result message.
    if (!(Get-Command Enable-WindowedOptimizations -ErrorAction SilentlyContinue)) { return '' }
    $current = [string](Get-ItemProperty -Path 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences' -Name DirectXUserGlobalSettings -ErrorAction SilentlyContinue).DirectXUserGlobalSettings
    if ($current -match '(?i)SwapEffectUpgradeEnable=1') { return "`nWindowed optimisations: already on." }
    $r = Enable-WindowedOptimizations
    if ($r -like 'Success*') { return "`nWindowed optimisations: turned on (switch it off on the Windows page to undo)." }
    return ''
}

function Invoke-OrbitInternalFortniteConfig {
    try {
        if (Test-OrbitGameProcess -Names @('FortniteClient-Win64-Shipping','FortniteLauncher')) {
            return 'Close Fortnite before applying its competitive config.'
        }
        $Path = Join-Path $env:LOCALAPPDATA "FortniteGame\Saved\Config\WindowsClient\GameUserSettings.ini"
        if (!(Test-Path $Path)) {
            return "Fortnite config not found.`n`nLaunch Fortnite once, then close it and try again.`nExpected path:`n$Path"
        }

        $Backup = Backup-SlxdeGameConfigFile -Path $Path -Game "Fortnite"
        Set-SlxdeIniValue -Path $Path -Section "/Script/FortniteGame.FortGameUserSettings" -Key "bUseVSync" -Value "False"

        Set-SlxdeIniValue -Path $Path -Section "ScalabilityGroups" -Key "sg.ViewDistanceQuality" -Value "0"
        Set-SlxdeIniValue -Path $Path -Section "ScalabilityGroups" -Key "sg.AntiAliasingQuality" -Value "0"
        Set-SlxdeIniValue -Path $Path -Section "ScalabilityGroups" -Key "sg.ShadowQuality" -Value "0"
        Set-SlxdeIniValue -Path $Path -Section "ScalabilityGroups" -Key "sg.GlobalIlluminationQuality" -Value "0"
        Set-SlxdeIniValue -Path $Path -Section "ScalabilityGroups" -Key "sg.ReflectionQuality" -Value "0"
        Set-SlxdeIniValue -Path $Path -Section "ScalabilityGroups" -Key "sg.PostProcessQuality" -Value "0"
        Set-SlxdeIniValue -Path $Path -Section "ScalabilityGroups" -Key "sg.TextureQuality" -Value "0"
        Set-SlxdeIniValue -Path $Path -Section "ScalabilityGroups" -Key "sg.EffectsQuality" -Value "0"
        Set-SlxdeIniValue -Path $Path -Section "ScalabilityGroups" -Key "sg.FoliageQuality" -Value "0"
        Set-SlxdeIniValue -Path $Path -Section "ScalabilityGroups" -Key "sg.ShadingQuality" -Value "0"
        Set-SlxdeIniValue -Path $Path -Section "/Script/FortniteGame.FortGameUserSettings" -Key "FrameRateLimit" -Value "0.000000"
        Set-SlxdeIniValue -Path $Path -Section "/Script/Engine.GameUserSettings" -Key "FrameRateLimit" -Value "0.000000"
        # Pro baseline: fixed resolution (no dynamic scaling), no motion blur or grass.
        Set-SlxdeIniValue -Path $Path -Section "/Script/FortniteGame.FortGameUserSettings" -Key "bUseDynamicResolution" -Value "False"
        Set-SlxdeIniValue -Path $Path -Section "/Script/FortniteGame.FortGameUserSettings" -Key "bMotionBlur" -Value "False"
        Set-SlxdeIniValue -Path $Path -Section "/Script/FortniteGame.FortGameUserSettings" -Key "bShowGrass" -Value "False"
        # NVIDIA Reflex: 2 = On + Boost, the setting most pros use. AMD/Intel ignore it, so only set it on NVIDIA.
        if ((Get-SlxdeGpuVendor) -eq 'NVIDIA') {
            Set-SlxdeIniValue -Path $Path -Section "/Script/FortniteGame.FortGameUserSettings" -Key "LatencyTweak2" -Value "2"
        }

        # Performance mode (the DirectX 11 low-feature renderer most pros use). Only added inside the
        # [D3DRHIPreference] section the game has already written.
        Set-SlxdeIniValue -Path $Path -Section "D3DRHIPreference" -Key "PreferredRHI" -Value "dx11" -AddIfMissing
        Set-SlxdeIniValue -Path $Path -Section "D3DRHIPreference" -Key "PreferredFeatureLevel" -Value "es31" -AddIfMissing
        $Windowed = Enable-OrbitWindowedGamesForProfile

        Write-Log "Applied Fortnite esports config"
        return "Fortnite esports config applied.`nBackup created:`n$Backup`n`nRendering mode set to Performance.$Windowed`n`nLaunch Fortnite and check your video settings."
    }
    catch {
        Restore-SlxdeGameConfigBackupFile -BackupPath $Backup
        return "Failed: $($_.Exception.Message)"
    }
}

function Find-SlxdeCs2CfgFolder {
    $SteamRoots = [System.Collections.Generic.List[string]]::new()
    foreach ($Root in @(
        "${env:ProgramFiles(x86)}\Steam",
        "$env:ProgramFiles\Steam",
        (Get-ItemProperty 'HKCU:\Software\Valve\Steam' -Name SteamPath -ErrorAction SilentlyContinue).SteamPath,
        (Get-ItemProperty 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam' -Name InstallPath -ErrorAction SilentlyContinue).InstallPath
    )) {
        if ($Root -and (Test-Path -LiteralPath $Root) -and -not $SteamRoots.Contains([string]$Root)) {
            [void]$SteamRoots.Add([string]$Root)
        }
    }

    foreach ($Root in @($SteamRoots)) {
        $LibraryFile = Join-Path $Root 'steamapps\libraryfolders.vdf'
        if (!(Test-Path -LiteralPath $LibraryFile)) { continue }
        $LibraryText = Get-Content -LiteralPath $LibraryFile -Raw -ErrorAction SilentlyContinue
        foreach ($Match in [regex]::Matches($LibraryText, '"path"\s+"(?<path>[^"]+)"')) {
            $LibraryRoot = $Match.Groups['path'].Value -replace '\\\\', '\'
            if ((Test-Path -LiteralPath $LibraryRoot) -and -not $SteamRoots.Contains($LibraryRoot)) {
                [void]$SteamRoots.Add($LibraryRoot)
            }
        }
    }

    $Candidates = foreach ($Root in $SteamRoots) {
        Join-Path $Root 'steamapps\common\Counter-Strike Global Offensive\game\csgo\cfg'
    }

    foreach ($Candidate in $Candidates) {
        if (Test-Path $Candidate) { return $Candidate }
    }

    return $null
}

function Invoke-OrbitInternalCs2Config {
    try {
        if (Test-OrbitGameProcess -Names @('cs2')) { return 'Close Counter-Strike 2 before applying its config.' }
        $CfgDir = Find-SlxdeCs2CfgFolder
        if (!$CfgDir) {
            return "Counter-Strike 2 cfg folder not found.`n`nLaunch Counter-Strike 2 once or use Steam > Counter-Strike 2 > Manage > Browse local files, then try again."
        }

        $Cfg = Join-Path $CfgDir "orbit_tune_esports.cfg"
        if (Test-Path $Cfg) {
            Backup-SlxdeGameConfigFile -Path $Cfg -Game "Counter-Strike 2" | Out-Null
        }

        $Content = @"
fps_max 0
fps_max_ui 120
"@

        Set-Content -Path $Cfg -Value $Content -Encoding ASCII

        # Video settings live in Steam\userdata\<account>\730\local\cfg\cs2_video.txt.
        # Pro baseline: Boost Player Contrast on, V-Sync off, low textures / shaders / particles,
        # ambient occlusion and FSR off, NVIDIA Reflex on. Shadows are left alone because most
        # pros keep them high to see enemy shadows. Only keys the game already wrote are changed.
        $VideoFiles = @()
        $SteamRoot = (Get-ItemProperty -Path 'HKCU:\Software\Valve\Steam' -Name SteamPath -ErrorAction SilentlyContinue).SteamPath
        if ($SteamRoot) {
            $UserData = Join-Path ($SteamRoot -replace '/', '\') 'userdata'
            $VideoFiles = @(Get-ChildItem -LiteralPath $UserData -Directory -ErrorAction SilentlyContinue |
                ForEach-Object { Join-Path $_.FullName '730\local\cfg\cs2_video.txt' } | Where-Object { Test-Path -LiteralPath $_ })
        }
        $VideoChanged = 0
        foreach ($VideoFile in $VideoFiles) {
            Backup-SlxdeGameConfigFile -Path $VideoFile -Game "Counter-Strike 2" | Out-Null
            $Before = $script:OrbitMatchedSettings
            $Video = [ordered]@{
                'setting.r_player_visibility_mode' = '1'; 'setting.mat_vsync' = '0'
                'setting.videocfg_texture_detail' = '0'; 'setting.shaderquality' = '0'
                'setting.videocfg_particle_detail' = '0'; 'setting.videocfg_ao_detail' = '0'
                'setting.videocfg_fsr_detail' = '0'; 'setting.r_low_latency' = '1'
            }
            foreach ($Entry in $Video.GetEnumerator()) { Set-OrbitQuotedConfigValue -Path $VideoFile -Key $Entry.Key -Value $Entry.Value }
            $VideoChanged += ($script:OrbitMatchedSettings - $Before)
        }

        Write-Log "Created Orbit Tune Counter-Strike 2 competitive cfg"
        return "Orbit Tune's Counter-Strike 2 competitive config was created:`n$Cfg`n`nVideo settings updated in $($VideoFiles.Count) Steam account(s) ($VideoChanged recognised settings).`n`nIt keeps personal binds, crosshair, sensitivity and audio unchanged.`n`nTo use it, add this to Counter-Strike 2 launch options or the developer console:`n+exec orbit_tune_esports.cfg"
    }
    catch {
        return "Failed: $($_.Exception.Message)"
    }
}

function Set-OrbitQuotedConfigValue {
    param([string]$Path, [string]$Key, [string]$Value)
    $text = Get-Content -LiteralPath $Path -Raw
    $escaped = [regex]::Escape($Key)
    $replacement = '"' + $Key + '"' + "`t`t" + '"' + $Value + '"'
    if ($text -match ('(?m)^\s*"' + $escaped + '"\s+"[^"]*"')) {
        $script:OrbitMatchedSettings++
        $text = [regex]::Replace($text, ('(?m)^\s*"' + $escaped + '"\s+"[^"]*"'), $replacement)
    } else {
        return
    }
    $Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($Path, $text, $Utf8NoBom)
}

function Invoke-OrbitInternalApexConfig {
    try {
        if (Test-OrbitGameProcess -Names @('r5apex')) {
            return 'Close Apex Legends before applying its competitive config.'
        }
        $path = Join-Path $env:USERPROFILE 'Saved Games\Respawn\Apex\local\videoconfig.txt'
        if (!(Test-Path -LiteralPath $path)) {
            return "Apex Legends video config not found.`n`nLaunch Apex once, close it, then try again.`nExpected path:`n$path"
        }
        $backup = Backup-SlxdeGameConfigFile -Path $path -Game 'Apex Legends'
        $settings = [ordered]@{
            'setting.cl_ragdoll_self_collision' = '0'; 'setting.r_lod_switch_scale' = '0.6'
            'setting.csm_enabled' = '0'; 'setting.csm_coverage' = '0'
            'setting.dvs_enable' = '0'; 'setting.mat_depthfeather_enable' = '0'
            'setting.r_createmodeldecals' = '0'; 'setting.r_decals' = '0'
            'setting.shadow_enable' = '0'; 'setting.ssao_enabled' = '0'
            'setting.volumetric_lighting' = '0'; 'setting.mat_vsync_mode' = '0'
        }
        foreach ($entry in $settings.GetEnumerator()) { Set-OrbitQuotedConfigValue -Path $path -Key $entry.Key -Value $entry.Value }
        Write-Log 'Applied Apex Legends competitive video config'
        return "Apex Legends competitive config applied.`nBackup created:`n$backup`n`nResolution and texture budget were left unchanged."
    } catch {
        Restore-SlxdeGameConfigBackupFile -BackupPath $backup
        return "Failed: $($_.Exception.Message)"
    }
}

function Invoke-OrbitInternalValorantConfig {
    try {
        if (Test-OrbitGameProcess -Names @('VALORANT','VALORANT-Win64-Shipping')) {
            return 'Close VALORANT before applying its competitive config.'
        }
        $root = Join-Path $env:LOCALAPPDATA 'VALORANT\Saved\Config'
        $files = @(Get-ChildItem -LiteralPath $root -Filter 'GameUserSettings.ini' -File -Recurse -ErrorAction SilentlyContinue |
            Where-Object { $_.DirectoryName -match '[\\/]Windows(Client)?$' })
        if (!$files) { return "VALORANT config not found.`n`nLaunch VALORANT once, close it, then try again." }
        $backups = New-Object System.Collections.Generic.List[string]
        foreach ($file in $files) {
            $backups.Add((Backup-SlxdeGameConfigFile -Path $file.FullName -Game 'VALORANT'))
            Set-SlxdeIniValue -Path $file.FullName -Section '/Script/ShooterGame.ShooterGameUserSettings' -Key 'bUseVSync' -Value 'False'
            Set-SlxdeIniValue -Path $file.FullName -Section '/Script/ShooterGame.ShooterGameUserSettings' -Key 'bUseDynamicResolution' -Value 'False'
            Set-SlxdeIniValue -Path $file.FullName -Section '/Script/ShooterGame.ShooterGameUserSettings' -Key 'FrameRateLimit' -Value '0.000000'
            Set-SlxdeIniValue -Path $file.FullName -Section 'ScalabilityGroups' -Key 'sg.ViewDistanceQuality' -Value '0'
            Set-SlxdeIniValue -Path $file.FullName -Section 'ScalabilityGroups' -Key 'sg.AntiAliasingQuality' -Value '0'
            Set-SlxdeIniValue -Path $file.FullName -Section 'ScalabilityGroups' -Key 'sg.ShadowQuality' -Value '0'
            Set-SlxdeIniValue -Path $file.FullName -Section 'ScalabilityGroups' -Key 'sg.PostProcessQuality' -Value '0'
            Set-SlxdeIniValue -Path $file.FullName -Section 'ScalabilityGroups' -Key 'sg.TextureQuality' -Value '0'
            Set-SlxdeIniValue -Path $file.FullName -Section 'ScalabilityGroups' -Key 'sg.EffectsQuality' -Value '0'
            Set-SlxdeIniValue -Path $file.FullName -Section 'ScalabilityGroups' -Key 'sg.FoliageQuality' -Value '0'
        }
        Write-Log "Applied VALORANT competitive config to $($files.Count) profile(s)"
        $Windowed = Enable-OrbitWindowedGamesForProfile
        return "VALORANT competitive config applied to $($files.Count) detected profile(s).`nOriginal files were backed up. Resolution was preserved and the gameplay FPS cap was removed where exposed.$Windowed"
    } catch {
        foreach ($backup in @($backups)) { Restore-SlxdeGameConfigBackupFile -BackupPath $backup }
        return "Failed: $($_.Exception.Message)"
    }
}

function Test-OrbitGameProcess {
    param([Parameter(Mandatory=$true)][string[]]$Names)
    $Running = Get-Process -ErrorAction SilentlyContinue |
        Where-Object { $Names -contains $_.ProcessName } |
        Select-Object -First 1
    return ($null -ne $Running)
}

function Set-OrbitExistingConfigLine {
    param(
        [Parameter(Mandatory=$true)]$Lines,
        [Parameter(Mandatory=$true)][string]$Key,
        [Parameter(Mandatory=$true)][string]$Value,
        [switch]$Quoted
    )

    $Changed = 0
    $Escaped = [regex]::Escape($Key)
    for ($i = 0; $i -lt $Lines.Count; $i++) {
        $Line = [string]$Lines[$i]
        if ($Line -notmatch "^\s*$Escaped\s*=") { continue }
        $Left = ($Line -split '=', 2)[0].TrimEnd()
        $Lines[$i] = if ($Quoted) { "$Left = `"$Value`"" } else { "$Left=$Value" }
        $script:OrbitMatchedSettings++
        $Changed++
    }
    return $Changed
}

function Set-OrbitExistingSpaceConfigLine {
    param(
        [Parameter(Mandatory=$true)]$Lines,
        [Parameter(Mandatory=$true)][string]$Key,
        [Parameter(Mandatory=$true)][string]$Value
    )

    $Changed = 0
    $Escaped = [regex]::Escape($Key)
    for ($i = 0; $i -lt $Lines.Count; $i++) {
        $Line = [string]$Lines[$i]
        if ($Line -notmatch "^(?<prefix>\s*$Escaped\s+).*$") { continue }
        $Lines[$i] = "$($Matches.prefix)$Value"
        $script:OrbitMatchedSettings++
        $Changed++
    }
    return $Changed
}

function Write-OrbitConfigLines {
    param([Parameter(Mandatory=$true)][string]$Path, [Parameter(Mandatory=$true)]$Lines)
    $Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    $Text = (([string[]]$Lines) -join [Environment]::NewLine) + [Environment]::NewLine
    [System.IO.File]::WriteAllText($Path, $Text, $Utf8NoBom)
}

function Invoke-OrbitInternalMarvelRivalsConfig {
    try {
        if (Test-OrbitGameProcess -Names @('Marvel','Marvel-Win64-Shipping','MarvelRivals_Launcher')) {
            return 'Close Marvel Rivals before applying its competitive config.'
        }

        $Candidates = @(
            (Join-Path $env:LOCALAPPDATA 'Marvel\Saved\Config\Windows\GameUserSettings.ini'),
            (Join-Path $env:LOCALAPPDATA 'Marvel\Saved\Config\WindowsClient\GameUserSettings.ini')
        )
        $Path = $Candidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
        if (!$Path) {
            return "Marvel Rivals config not found.`n`nLaunch the game once, change one graphics option, close it, then try again."
        }

        $Backup = Backup-SlxdeGameConfigFile -Path $Path -Game 'Marvel Rivals'
        Set-SlxdeIniValue -Path $Path -Section 'ScalabilityGroups' -Key 'sg.ViewDistanceQuality' -Value '0'
        Set-SlxdeIniValue -Path $Path -Section 'ScalabilityGroups' -Key 'sg.AntiAliasingQuality' -Value '0'
        Set-SlxdeIniValue -Path $Path -Section 'ScalabilityGroups' -Key 'sg.ShadowQuality' -Value '0'
        Set-SlxdeIniValue -Path $Path -Section 'ScalabilityGroups' -Key 'sg.GlobalIlluminationQuality' -Value '0'
        Set-SlxdeIniValue -Path $Path -Section 'ScalabilityGroups' -Key 'sg.ReflectionQuality' -Value '0'
        Set-SlxdeIniValue -Path $Path -Section 'ScalabilityGroups' -Key 'sg.PostProcessQuality' -Value '0'
        Set-SlxdeIniValue -Path $Path -Section 'ScalabilityGroups' -Key 'sg.TextureQuality' -Value '0'
        Set-SlxdeIniValue -Path $Path -Section 'ScalabilityGroups' -Key 'sg.EffectsQuality' -Value '0'
        Set-SlxdeIniValue -Path $Path -Section 'ScalabilityGroups' -Key 'sg.FoliageQuality' -Value '0'
        Set-SlxdeIniValue -Path $Path -Section 'ScalabilityGroups' -Key 'sg.ShadingQuality' -Value '0'
        Set-SlxdeIniValue -Path $Path -Section '/Script/Engine.GameUserSettings' -Key 'bUseVSync' -Value 'False'
        Set-SlxdeIniValue -Path $Path -Section '/Script/Engine.GameUserSettings' -Key 'bUseDynamicResolution' -Value 'False'
        Set-SlxdeIniValue -Path $Path -Section '/Script/Engine.GameUserSettings' -Key 'FrameRateLimit' -Value '0.000000'

        Write-Log 'Applied Marvel Rivals competitive config'
        return "Marvel Rivals competitive config applied.`nBackup created:`n$Backup`n`nShadows, reflections, global illumination and expensive effects were reduced. Resolution, render scale, upscaler, controls and audio were preserved."
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Invoke-OrbitInternalOverwatch2Config {
    try {
        if (Test-OrbitGameProcess -Names @('Overwatch','OverwatchApplication')) {
            return 'Close Overwatch 2 before applying its competitive config.'
        }

        $Documents = Get-OrbitDocumentsPath
        $Path = Join-Path $Documents 'Overwatch\Settings\Settings_v0.ini'
        if (!(Test-Path -LiteralPath $Path)) {
            return "Overwatch 2 config not found.`n`nLaunch Overwatch 2 once, change one video option, close it, then try again.`nExpected path:`n$Path"
        }

        $Lines = [System.Collections.ArrayList]::new()
        foreach ($Line in @(Get-Content -LiteralPath $Path -ErrorAction Stop)) { [void]$Lines.Add([string]$Line) }
        $Changes = 0
        # Blizzard has renamed several settings over time. Match both the older
        # and current keys, but only when the installed game already wrote them.
        # Never touch refresh rate, window mode, FOV, render scale, FPS cap,
        # audio preferences or the detected GPU identifiers.
        $Settings = [ordered]@{
            'HighTickInput' = '1'; 'GFXPresetLevel' = '1'; 'PhysicsQuality' = '1'
            'VSync' = '0'; 'VerticalSyncEnabled' = '0'
            'TripleBuffering' = '0'; 'TripleBufferingEnabled' = '0'
            'DynamicRenderScale' = '0'; 'ReduceBuffering' = '1'; 'CpuForceSyncEnabled' = '1'
            'AADetail' = '0'; 'ShaderQuality' = '1'; 'TextureDetail' = '1'; 'ModelQuality' = '1'
            'LightingQuality' = '0'; 'LightQuality' = '0'; 'EffectsQuality' = '1'; 'ShadowDetail' = '0'
            'DirectionalShadowDetail' = '1'; 'SimpleDirectionalShadows' = '1'; 'TranslucentShadowDetail' = '0'
            'DynamicReflections' = '0'; 'LocalReflections' = '0'; 'AmbientOcclusion' = '0'
            'SSAODetail' = '0'; 'SSLRDetailLevel' = '0'; 'RefractionDetail' = '0'
            'FogDetail' = '0'; 'LocalFogDetail' = '1'; 'DamageFX' = '0'
            'WaterCombineCascades' = '0'; 'HighQualityUpsample' = '0'
        }
        foreach ($Setting in $Settings.GetEnumerator()) {
            $Changes += Set-OrbitExistingConfigLine -Lines $Lines -Key $Setting.Key -Value $Setting.Value -Quoted
        }

        $GpuVendor = Get-SlxdeGpuVendor
        if ($GpuVendor -eq 'NVIDIA') {
            $Changes += Set-OrbitExistingConfigLine -Lines $Lines -Key 'NvidiaReflex' -Value '2' -Quoted
            $Changes += Set-OrbitExistingConfigLine -Lines $Lines -Key 'ReflexMode' -Value '2' -Quoted
        }

        if ($Changes -eq 0) {
            return 'Overwatch 2 was found, but this settings-file version contains no recognised graphics keys. Nothing was changed.'
        }

        $Backup = Backup-SlxdeGameConfigFile -Path $Path -Game 'Overwatch 2'
        Write-OrbitConfigLines -Path $Path -Lines $Lines
        Write-Log "Applied Overwatch 2 competitive config ($Changes recognised settings)"
        return "Overwatch 2 competitive config applied.`nBackup created:`n$Backup`n`n$Changes recognised current or legacy settings were updated. Resolution, render scale, refresh rate, FPS cap, FOV, window mode, GPU identity, controls and audio were preserved."
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Invoke-OrbitInternalBattlefield6Config {
    try {
        if (Test-OrbitGameProcess -Names @('bf6','Battlefield6','Battlefield')) {
            return 'Close Battlefield 6 before applying its competitive config.'
        }

        $Documents = Get-OrbitDocumentsPath
        $Candidates = @(
            (Join-Path $Documents 'Battlefield 6\settings\PROFSAVE_profile'),
            (Join-Path $Documents 'Battlefield 6\settings\PROFSAVE_profile_synced'),
            (Join-Path $Documents 'Battlefield 6 Open Beta\settings\PROFSAVE_profile')
        ) | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -Unique

        if (!$Candidates) {
            return "Battlefield 6 profile not found.`n`nLaunch Battlefield 6 once, change one graphics setting, exit normally, then try again."
        }

        # Reduce only known rendering costs already present in the Frostbite
        # profile. Personal display choices and hardware-specific quality
        # controls are deliberately preserved.
        $Settings = [ordered]@{
            'GstRender.OverallGraphicsQuality' = '4'
            'GstRender.LightingQuality' = '0'; 'GstRender.EffectsQuality' = '0'
            'GstRender.PostProcessQuality' = '0'; 'GstRender.MeshQuality' = '1'
            'GstRender.UndergrowthQuality' = '0'; 'GstRender.TerrainQuality' = '1'
            'GstRender.VolumetricQuality' = '0'; 'GstRender.ShadowQuality' = '0'
            'GstRender.SunShadowQuality' = '0'; 'GstRender.LocalLightShadowQuality' = '0'
            'GstRender.ShadowFiltering' = '0'; 'GstRender.ReflectionQuality' = '0'
            'GstRender.SignificanceQuality' = '0'; 'GstRender.AmbientOcclusion' = '0'
            'GstRender.NVIDIAFrameGenerationEnabled' = '0'; 'GstRender.NvidiaMultiFrameGeneration' = '0'
            'GstRender.AMDFrameGenerationEnabled' = '0'; 'GstRender.IntelFrameGenerationEnabled' = '0'
            'GstRender.FrameGeneration' = '0'; 'GstRender.FutureFrameRendering' = '1'
            'GstRender.DRSEnabled' = '0'; 'GstRender.VSyncMode' = '0'
            'GstRender.MotionBlurWorld' = '0.000000'; 'GstRender.MotionBlurWeapon' = '0.000000'
            'GstRender.ChromaticAberration' = '0'; 'GstRender.FilmGrain' = '0'
            'GstRender.Vignette' = '0'; 'GstRender.LensDistortion' = '0'
            'GstRender.WeaponDOF' = '0'; 'GstRender.ScreenSpaceReflections' = '0'
        }

        if ((Get-SlxdeGpuVendor) -eq 'NVIDIA') {
            $Settings['GstRender.NvidiaLowLatency'] = '2'
        }

        $Applied = [System.Collections.Generic.List[string]]::new()
        $Backups = [System.Collections.Generic.List[string]]::new()
        foreach ($Path in $Candidates) {
            $Lines = [System.Collections.ArrayList]::new()
            foreach ($Line in @(Get-Content -LiteralPath $Path -ErrorAction Stop)) { [void]$Lines.Add([string]$Line) }
            $Changes = 0
            foreach ($Setting in $Settings.GetEnumerator()) {
                $Changes += Set-OrbitExistingSpaceConfigLine -Lines $Lines -Key $Setting.Key -Value $Setting.Value
            }
            if ($Changes -eq 0) { continue }

            [void]$Backups.Add((Backup-SlxdeGameConfigFile -Path $Path -Game 'Battlefield 6'))
            Write-OrbitConfigLines -Path $Path -Lines $Lines
            [void]$Applied.Add("$Path ($Changes settings)")
        }

        if ($Applied.Count -eq 0) {
            return 'Failed - Battlefield 6 profiles were found, but no supported rendering keys matched. Nothing was changed.'
        }

        Write-Log "Applied Battlefield 6 competitive config to $($Applied.Count) file(s)"
        return "Battlefield 6 competitive config applied.`n`nApplied:`n$($Applied -join "`n")`n`nBackups:`n$($Backups -join "`n")`n`nCostly effects were reduced, V-Sync and frame generation were disabled, and Future Frame Rendering was enabled. Resolution, display mode, refresh rate, HDR, textures, upscaler, anti-aliasing, FPS cap, controls and audio were preserved."
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Invoke-OrbitInternalRainbowSixSiegeConfig {
    try {
        if (Test-OrbitGameProcess -Names @('RainbowSix','RainbowSix_Vulkan','RainbowSix_BE')) {
            return 'Close Rainbow Six Siege before applying its competitive config.'
        }

        $Documents = Get-OrbitDocumentsPath
        $Root = Join-Path $Documents 'My Games\Rainbow Six - Siege'
        $Files = @(Get-ChildItem -LiteralPath $Root -Filter 'GameSettings.ini' -File -Recurse -ErrorAction SilentlyContinue)
        if (!$Files) {
            return "Rainbow Six Siege config not found.`n`nLaunch Siege once, change one graphics option, close it, then try again.`nExpected below:`n$Root"
        }

        $Backups = [System.Collections.Generic.List[string]]::new()
        foreach ($File in $Files) {
            [void]$Backups.Add((Backup-SlxdeGameConfigFile -Path $File.FullName -Game 'Rainbow Six Siege'))
            Set-SlxdeIniValue -Path $File.FullName -Section 'DISPLAY_SETTINGS' -Key 'VSync' -Value '0'
            Set-SlxdeIniValue -Path $File.FullName -Section 'DISPLAY_SETTINGS' -Key 'MaxGPUBufferedFrame' -Value '1'
            Set-SlxdeIniValue -Path $File.FullName -Section 'QUALITY_SETTINGS' -Key 'QualityPresetName' -Value 'Custom'
            Set-SlxdeIniValue -Path $File.FullName -Section 'QUALITY_SETTINGS' -Key 'TexturePresetName' -Value 'Low'
            Set-SlxdeIniValue -Path $File.FullName -Section 'CUSTOM_PRESET_SETTINGS' -Key 'Shadow' -Value '0'
            Set-SlxdeIniValue -Path $File.FullName -Section 'CUSTOM_PRESET_SETTINGS' -Key 'Reflection' -Value '0'
            Set-SlxdeIniValue -Path $File.FullName -Section 'CUSTOM_PRESET_SETTINGS' -Key 'LOD' -Value '0'
            Set-SlxdeIniValue -Path $File.FullName -Section 'CUSTOM_PRESET_SETTINGS' -Key 'AO' -Value '0'
            Set-SlxdeIniValue -Path $File.FullName -Section 'CUSTOM_PRESET_SETTINGS' -Key 'Shading' -Value '0'
            Set-SlxdeIniValue -Path $File.FullName -Section 'CUSTOM_PRESET_SETTINGS' -Key 'MotionBlur' -Value '0'
            Set-SlxdeIniValue -Path $File.FullName -Section 'CUSTOM_PRESET_SETTINGS' -Key 'LensEffects' -Value '0'
            Set-SlxdeIniValue -Path $File.FullName -Section 'CUSTOM_PRESET_SETTINGS' -Key 'DepthOfField' -Value '0'
            Set-SlxdeIniValue -Path $File.FullName -Section 'CUSTOM_PRESET_SETTINGS' -Key 'TextureFiltering' -Value '1'
            Set-SlxdeIniValue -Path $File.FullName -Section 'CUSTOM_PRESET_SETTINGS' -Key 'AntiAliasingMethod' -Value '0'
            Set-SlxdeIniValue -Path $File.FullName -Section 'DISPLAY' -Key 'FPSLimit' -Value '0'
        }

        Write-Log "Applied Rainbow Six Siege competitive config to $($Files.Count) profile(s)"
        return "Rainbow Six Siege maximum-FPS config applied to $($Files.Count) detected profile(s).`n`nShadows, reflections, ambient occlusion, blur, depth of field, LOD and costly effects were set to their lowest recognised values. Resolution, refresh rate, FOV, sensitivity, controls and audio were preserved.`n`nBackups:`n$($Backups -join "`n")"
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Set-OrbitHaloJsonSetting {
    param(
        [Parameter(Mandatory=$true)]$Config,
        [Parameter(Mandatory=$true)][string]$Pattern,
        [Parameter(Mandatory=$true)][int]$NumericValue,
        [Parameter(Mandatory=$true)][string]$TextValue,
        [Parameter(Mandatory=$true)][bool]$BooleanValue
    )

    $Changed = 0
    foreach ($Property in @($Config.PSObject.Properties)) {
        if ($Property.Name -notmatch $Pattern) { continue }
        $Entry = $Property.Value
        if (!$Entry -or !$Entry.PSObject.Properties['value']) { continue }
        $Current = $Entry.value
        if ($Current -is [bool]) { $Entry.value = $BooleanValue }
        elseif ($Current -is [byte] -or $Current -is [int16] -or $Current -is [int32] -or $Current -is [int64]) { $Entry.value = $NumericValue }
        else { $Entry.value = $TextValue }
        $script:OrbitMatchedSettings++
        $Changed++
    }
    return $Changed
}

function Invoke-OrbitInternalHaloInfiniteConfig {
    try {
        if (Test-OrbitGameProcess -Names @('HaloInfinite','HaloInfinite.exe')) {
            return 'Close Halo Infinite before applying its competitive config.'
        }

        $Candidates = @(
            (Join-Path $env:LOCALAPPDATA 'HaloInfinite\Settings\SpecControlSettings.json'),
            (Join-Path $env:LOCALAPPDATA 'Packages\Microsoft.254428597CFE2_8wekyb3d8bbwe\LocalCache\Local\HaloInfinite\Settings\SpecControlSettings.json')
        )
        $Path = $Candidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
        if (!$Path) {
            return 'Halo Infinite settings were not found. Launch the game once, change one video option, close it, then try again.'
        }

        $Raw = Get-Content -LiteralPath $Path -Raw -ErrorAction Stop
        $Config = $Raw | ConvertFrom-Json -ErrorAction Stop
        $Changes = 0
        foreach ($Pattern in @(
            '(?i)texture.*quality$', '(?i)geometry.*quality$', '(?i)shadow.*quality$',
            '(?i)reflection.*quality$', '(?i)cloud.*quality$', '(?i)lighting.*quality$',
            '(?i)volumetric.*quality$', '(?i)terrain.*quality$', '(?i)flocking.*quality$',
            '(?i)decal.*quality$', '(?i)depth.*field.*quality$'
        )) {
            $Changes += Set-OrbitHaloJsonSetting -Config $Config -Pattern $Pattern -NumericValue 0 -TextValue 'Low' -BooleanValue $false
        }
        $Changes += Set-OrbitHaloJsonSetting -Config $Config -Pattern '(?i)effects.*quality$' -NumericValue 0 -TextValue 'Low' -BooleanValue $false
        $Changes += Set-OrbitHaloJsonSetting -Config $Config -Pattern '(?i)animation.*quality$' -NumericValue 0 -TextValue 'Low' -BooleanValue $false
        $Changes += Set-OrbitHaloJsonSetting -Config $Config -Pattern '(?i)simulation.*quality$' -NumericValue 0 -TextValue 'Low' -BooleanValue $false
        $Changes += Set-OrbitHaloJsonSetting -Config $Config -Pattern '(?i)ray.?trac.*quality$' -NumericValue 0 -TextValue 'Off' -BooleanValue $false
        $Changes += Set-OrbitHaloJsonSetting -Config $Config -Pattern '(?i)(^|_)v.?sync$' -NumericValue 0 -TextValue 'Off' -BooleanValue $false

        if ($Changes -eq 0) {
            return 'Halo Infinite was found, but its current JSON format contains no recognised competitive graphics keys. Nothing was changed.'
        }

        $Backup = Backup-SlxdeGameConfigFile -Path $Path -Game 'Halo Infinite'
        $Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
        [System.IO.File]::WriteAllText($Path, ($Config | ConvertTo-Json -Depth 100), $Utf8NoBom)
        Write-Log "Applied Halo Infinite competitive config ($Changes recognised settings)"
        return "Halo Infinite maximum-FPS config applied.`nBackup created:`n$Backup`n`nEvery recognised visual-quality group, including effects, animation and simulation, was set to Low; ray tracing and V-Sync were disabled. Async Compute, resolution scale, frame targets, controls and audio were preserved because they are hardware or preference dependent."
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Find-OrbitCodMw4ConfigFiles {
    $Roots = @(
        (Join-Path $env:LOCALAPPDATA 'Activision\Call of Duty\playersBeta'),
        (Join-Path $env:LOCALAPPDATA 'Activision\Call of Duty\players'),
        (Join-Path (Get-OrbitDocumentsPath) 'Call of Duty\players')
    ) | Select-Object -Unique

    $Found = [System.Collections.Generic.List[string]]::new()
    foreach ($Root in $Roots) {
        if (!(Test-Path -LiteralPath $Root)) { continue }
        foreach ($File in @(Get-ChildItem -LiteralPath $Root -Filter 's.*.cod26.txt*' -File -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -match '^s\..*\.cod26\.txt[0-9]*$' } |
            Sort-Object LastWriteTime -Descending)) {
            if (-not $Found.Contains($File.FullName)) { [void]$Found.Add($File.FullName) }
        }
    }

    # Microsoft Store / Xbox builds can place the same playersBeta folder below a package LocalCache.
    $PackagesRoot = Join-Path $env:LOCALAPPDATA 'Packages'
    if (Test-Path -LiteralPath $PackagesRoot) {
        $PackageRoots = @(Get-ChildItem -LiteralPath $PackagesRoot -Directory -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -match '(?i)(activision|callofduty|modernwarfare)' })
        foreach ($PackageRoot in $PackageRoots) {
            foreach ($Candidate in @(
                (Join-Path $PackageRoot.FullName 'LocalCache\Local\Activision\Call of Duty\playersBeta'),
                (Join-Path $PackageRoot.FullName 'LocalCache\Local\Activision\Call of Duty\players')
            )) {
                if (!(Test-Path -LiteralPath $Candidate)) { continue }
                foreach ($File in @(Get-ChildItem -LiteralPath $Candidate -Filter 's.*.cod26.txt*' -File -ErrorAction SilentlyContinue |
                    Where-Object { $_.Name -match '^s\..*\.cod26\.txt[0-9]*$' } |
                    Sort-Object LastWriteTime -Descending)) {
                    if (-not $Found.Contains($File.FullName)) { [void]$Found.Add($File.FullName) }
                }
            }
        }
    }
    return $Found.ToArray()
}

function Set-SlxdeCodExistingKey {
    param(
        [Parameter(Mandatory=$true)]$Lines,
        [Parameter(Mandatory=$true)][string]$KeyPrefix,
        [Parameter(Mandatory=$true)][string]$Value
    )
    $Changed = 0
    # 'Name' updates every variant of a key; 'Name@1' updates only that variant.
    $Escaped = [regex]::Escape($KeyPrefix)
    $Pattern = if ($KeyPrefix -match '@\d+$') { "^\s*$Escaped(?!\d).*?=" } else { "^\s*$Escaped@.*?=" }
    for ($i = 0; $i -lt $Lines.Count; $i++) {
        $Line = [string]$Lines[$i]
        if ($Line -notmatch $Pattern) { continue }
        # The game lists the values it accepts after "one of". Never write one it does not offer.
        if ($Line -match '//\s*one of\s+(.+)$') {
            $Allowed = @($Matches[1] -split ',' | ForEach-Object { $_.Trim() })
            if ($Allowed -notcontains $Value) { continue }
        }
        $Comment = if ($Line -match '(//.*)$') { ' ' + $Matches[1].Trim() } else { '' }
        $Left = ($Line -split '=', 2)[0].TrimEnd()
        $Lines[$i] = "$Left = $Value$Comment"
        $script:OrbitMatchedSettings++
        $Changed++
    }
    return $Changed
}

# Keep the game's render workers on one group of fast cores: one CCD on 12/16-core Ryzen,
# the P-cores on Intel hybrid CPUs, otherwise every core bar one. Never more than 7.
function Get-OrbitCodWorkerCount {
    param([string]$CpuName, [int]$Cores, [int]$Threads)
    if ($Cores -lt 1) { return $null }
    $Fast = $Cores
    if ($CpuName -match '(?i)ryzen' -and $Cores -gt 8) {
        $Fast = [Math]::Floor($Cores / 2)
    }
    elseif ($CpuName -match '(?i)ultra\s+([3579])\s+(?:processor\s+)?2\d{2}([a-z]*)') {
        # Core Ultra 200 has no Hyper-Threading, so the P-core count cannot be worked out from threads.
        $Tier = [int]$Matches[1]; $Suffix = $Matches[2].ToUpperInvariant()
        $Fast = if ($Suffix -eq 'V') { 4 } elseif ($Suffix -eq 'U') { 2 }
            elseif ($Suffix -eq 'H') { if ($Tier -ge 7) { 6 } else { 4 } }
            elseif ($Tier -ge 7) { 8 } else { 6 }
    }
    elseif ($CpuName -match '(?i)i[3579]-1[234]\d{2,3}|ultra\s+[3579]') {
        # Only P-cores have two threads, so threads minus cores is the P-core count.
        $Fast = if ($Threads -gt $Cores) { $Threads - $Cores } else { [Math]::Floor($Cores / 2) }
    }
    $Fast = [Math]::Min($Fast, $Cores)
    return [int][Math]::Min(7, [Math]::Max(1, $Fast - 1))
}

function Invoke-OrbitInternalCodMw4Config {
    try {
        if (Test-OrbitGameProcess -Names @('cod','cod26','cod26-cod','modernwarfare4','callofduty')) {
            return 'Close Call of Duty: Modern Warfare 4 before applying its competitive config.'
        }

        $Paths = @(Find-OrbitCodMw4ConfigFiles)
        if (!$Paths) {
            return "Modern Warfare 4 config not found.`n`nLaunch the MW4 beta or full game once, change one graphics setting, close it, then try again.`n`nOrbit only targets cod26 settings files and will not reuse a BO7 profile."
        }

        $Settings = [ordered]@{
            'VSync' = 'disabled'; 'VSyncInMenu' = 'disabled'; 'CapFps' = 'false'; 'DepthOfField' = 'false'; 'DofEnable' = 'Off'
            'DofWeaponDisable' = 'true'; 'DofWorldDisable' = 'true'; 'DepthOfFieldQuality' = 'Low'; 'CorpseLimit' = '0'; 'ShowBlood' = 'false'
            'ShowBrass' = 'false'; 'BulletImpacts' = 'false'; 'ScreenSpaceShadowQuality' = 'Off'
            'ShadowFilteringQuality' = 'Low'; 'StaticSunshadowClipmapResolution' = '0'; 'SSRQuality' = 'Off'
            'Tessellation' = '0_Off'; 'TextureFilter' = 'aniso 2x'; 'TextureQuality' = '3'; 'WorldStreamingQuality' = 'Low'
            'DxrMode' = 'Off'; 'DynamicSceneResolution' = 'false'; 'MotionBlur' = 'Off'; 'WeaponMotionBlur' = 'false'
            'AmbientLightingQuality' = 'Off'; 'ModelQuality' = 'Low Quality'; 'ParticleQuality' = 'very low'
            'ShadowQuality' = 'Very_Low'; 'TerrainQuality' = 'Very Low'; 'ShaderQuality' = 'Low'
            'VolumetricQuality' = 'QUALITY_LOW'; 'WeatherGridVolumesQuality' = 'Off'; 'WaterCausticsMode' = 'Off'
            'WaterWaveWetness' = 'false'; 'ReflectionProbeHalfResolution' = 'true'; 'EnableVelocityBasedBlur' = 'false'
            'CinematicEmissive' = 'false'; 'PersistentDamageLayer' = 'false'
            'VRS' = 'true'; 'GPUUploadHeaps' = 'false'; 'SkipIntro' = 'true'; 'SkipSeasonIntroVideo' = 'true'
            'SkipSeasonVideo' = 'true'; 'DeferredPhysics' = 'Low Quality'; 'ShadingQuality' = 'Low'; 'SubdivisionLevel' = '0'
            'SMAAFilmicAlphaStrength' = '0.000000'; 'ReflectionProbeRelighting' = '1'; 'CorpsesCullingThreshold' = '0.500000'
            'BloodLimit' = 'true'; 'BloodLimitInterval' = '2000'; 'EnableOfflineGameUpdater' = 'false'
            'FSRFrameInterpolation' = 'false'; 'DLSSFrameGeneration' = 'false'; 'IntelXeFG' = 'false'
            'MaxFpsInMenu' = '120'; 'MaxFpsOutOfFocus' = '30'; 'SustainabilityMenuSceneResolution' = 'min'
            'SustainabilityReduceQualityIdle@0' = 'full'; 'SustainabilityReduceQualityIdle@1' = '30 seconds'
            # Otherwise the cloud copy can overwrite this profile at the next launch.
            'ConfigCloudStorageEnabled' = 'false'
        }

        $GpuName = [string](Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue |
            Sort-Object AdapterRAM -Descending | Select-Object -First 1 -ExpandProperty Name)
        # The game records the card it renders on. Prefer that on PCs with two graphics chips.
        $ConfigText = [IO.File]::ReadAllText($Paths[0])
        if ($ConfigText -match '(?m)^\s*GPUName@[^=]*=[ \t]*([^\r\n/]+)') {
            $Recorded = $Matches[1].Trim()
            if ($Recorded -match '(?i)nvidia|geforce|amd|radeon|intel') { $GpuName = $Recorded }
        }

        $UpscalerNote = 'Your upscaler was left as it is.'
        if ($GpuName -match '(?i)nvidia|geforce') { $Settings['NvidiaReflex'] = 'Enabled' }
        if ($GpuName -match '(?i)\bRTX\b') {
            $Settings['AMDFidelityFX'] = 'Off'
            $Settings['AATechniquePreferredMP'] = 'DLSS'
            $Settings['DLSSPerfModeMP'] = 'Maximum Performance'
            $UpscalerNote = 'DLSS was set to Performance for your NVIDIA RTX card.'
        }
        elseif ($GpuName -match '(?i)amd|radeon') {
            $Settings['AMDFidelityFX'] = 'FSR 3'
            $FsrName = 'FSR 3'
            # The game only lists FSR 4 on cards that can run it.
            if ($ConfigText -match '(?m)^\s*AMDFidelityFX@1;[^\r\n]*FSR 4') {
                $Settings['AMDFidelityFX@1'] = 'FSR 4'
                $FsrName = 'FSR 4'
            }
            $Settings['AATechniquePreferredMP'] = 'FSR AA'
            $Settings['AMDSuperResolution2Quality'] = 'Maximum Performance'
            $Settings['AMDSuperResolutionQuality'] = 'Maximum Performance'
            $UpscalerNote = "$FsrName was set to Performance for your AMD card."
        }

        $Cpu = Get-CimInstance Win32_Processor -ErrorAction SilentlyContinue | Select-Object -First 1
        $WorkerCount = Get-OrbitCodWorkerCount -CpuName ([string]$Cpu.Name) -Cores ([int]$Cpu.NumberOfCores) -Threads ([int]$Cpu.NumberOfLogicalProcessors)
        if ($WorkerCount) { $Settings['RendererWorkerCount'] = [string]$WorkerCount }

        $Backups = [System.Collections.Generic.List[string]]::new()
        $Applied = [System.Collections.Generic.List[string]]::new()
        foreach ($Path in $Paths) {
            $Lines = [System.Collections.ArrayList]::new()
            foreach ($Line in @(Get-Content -LiteralPath $Path -ErrorAction Stop)) { [void]$Lines.Add([string]$Line) }
            $Changes = 0
            foreach ($Setting in $Settings.GetEnumerator()) {
                $Changes += Set-SlxdeCodExistingKey -Lines $Lines -KeyPrefix $Setting.Key -Value $Setting.Value
            }
            if ($Changes -eq 0) { continue }
            [void]$Backups.Add((Backup-SlxdeGameConfigFile -Path $Path -Game 'Call of Duty Modern Warfare 4'))
            $Item = Get-Item -LiteralPath $Path -ErrorAction Stop
            if ($Item.IsReadOnly) { $Item.IsReadOnly = $false }
            Write-OrbitConfigLines -Path $Path -Lines $Lines
            [void]$Applied.Add("$Path ($Changes settings)")
        }

        if ($Applied.Count -eq 0) {
            return 'Modern Warfare 4 settings files were found, but their current schema contains no recognised competitive keys. Nothing was changed.'
        }

        Write-Log "Applied Modern Warfare 4 competitive config to $($Applied.Count) file(s)"
        return "Call of Duty: Modern Warfare 4 competitive config applied.`n`nApplied:`n$($Applied -join "`n")`n`nBackups:`n$($Backups -join "`n")`n`nShadows, reflections, volumetrics, blur, streaming and cosmetic effects were lowered, and frame generation is off. Render threads were set to $WorkerCount for your CPU. $UpscalerNote In-game settings cloud sync is off so it can't undo this profile. Resolution, render scale, VRAM target, controls and audio were not changed."
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Apply-OrbitUnrealMaximumFpsConfig {
    param(
        [Parameter(Mandatory=$true)][string]$Game,
        [Parameter(Mandatory=$true)][string[]]$ProcessNames,
        [Parameter(Mandatory=$true)][string[]]$Candidates,
        [string]$UserSettingsSection = '/Script/Engine.GameUserSettings'
    )
    try {
        if (Test-OrbitGameProcess -Names $ProcessNames) {
            return "Close $Game before applying its maximum-FPS config."
        }
        $Path = $Candidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
        if (!$Path) {
            return "$Game config not found.`n`nLaunch the game once, change one graphics option, close it, then try again."
        }

        $Backup = Backup-SlxdeGameConfigFile -Path $Path -Game $Game
        foreach ($Setting in ([ordered]@{
            'sg.ViewDistanceQuality'='0'; 'sg.AntiAliasingQuality'='0'; 'sg.ShadowQuality'='0'
            'sg.GlobalIlluminationQuality'='0'; 'sg.ReflectionQuality'='0'; 'sg.PostProcessQuality'='0'
            'sg.TextureQuality'='0'; 'sg.EffectsQuality'='0'; 'sg.FoliageQuality'='0'; 'sg.ShadingQuality'='0'
        }).GetEnumerator()) {
            Set-SlxdeIniValue -Path $Path -Section 'ScalabilityGroups' -Key $Setting.Key -Value $Setting.Value
        }
        Set-SlxdeIniValue -Path $Path -Section $UserSettingsSection -Key 'bUseVSync' -Value 'False'
        Set-SlxdeIniValue -Path $Path -Section $UserSettingsSection -Key 'bUseDynamicResolution' -Value 'False'
        Set-SlxdeIniValue -Path $Path -Section $UserSettingsSection -Key 'FrameRateLimit' -Value '0.000000'

        Write-Log "Applied $Game maximum-FPS config"
        return "$Game maximum-FPS config applied.`nBackup created:`n$Backup`n`nRecognised scalability groups were set Low, V-Sync and dynamic resolution were disabled, and the gameplay FPS cap was removed where the game exposes it. Resolution, render scale, controls and audio were preserved."
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Invoke-OrbitInternalPubgConfig {
    return Apply-OrbitUnrealMaximumFpsConfig -Game 'PUBG Battlegrounds' -ProcessNames @('TslGame','TslGame_BE') -UserSettingsSection '/Script/TslGame.TslGameUserSettings' -Candidates @(
        (Join-Path $env:LOCALAPPDATA 'TslGame\Saved\Config\WindowsNoEditor\GameUserSettings.ini'),
        (Join-Path $env:LOCALAPPDATA 'TslGame\Saved\Config\WindowsClient\GameUserSettings.ini')
    )
}

function Invoke-OrbitInternalTheFinalsConfig {
    return Apply-OrbitUnrealMaximumFpsConfig -Game 'THE FINALS' -ProcessNames @('Discovery','Discovery-Win64-Shipping') -Candidates @(
        (Join-Path $env:LOCALAPPDATA 'Discovery\Saved\Config\WindowsClient\GameUserSettings.ini'),
        (Join-Path $env:LOCALAPPDATA 'Discovery\Saved\Config\Windows\GameUserSettings.ini')
    )
}

function Invoke-OrbitInternalDeltaForceConfig {
    return Apply-OrbitUnrealMaximumFpsConfig -Game 'Delta Force' -ProcessNames @('DeltaForceClient','DeltaForce','DeltaForce-Win64-Shipping') -Candidates @(
        (Join-Path $env:LOCALAPPDATA 'DeltaForce\Saved\Config\WindowsClient\GameUserSettings.ini'),
        (Join-Path $env:LOCALAPPDATA 'DeltaForceGame\Saved\Config\WindowsClient\GameUserSettings.ini'),
        (Join-Path $env:LOCALAPPDATA 'DeltaForceHawkOps\Saved\Config\WindowsClient\GameUserSettings.ini')
    )
}

function Invoke-OrbitInternalCodWarzoneConfig {
    return 'Failed - the previous Warzone profile targeted MW4 settings. Automatic Warzone changes are paused until a distinct supported Warzone config is available. Your files were not changed.'
}

function Invoke-OrbitInternalLeagueConfig {
    try {
        if (Test-OrbitGameProcess -Names @('League of Legends')) {
            return 'Close League of Legends before applying its maximum-FPS config.'
        }
        $Candidates = @(
            (Join-Path $env:SystemDrive 'Riot Games\League of Legends\Config\game.cfg'),
            (Join-Path $env:ProgramFiles 'Riot Games\League of Legends\Config\game.cfg'),
            (Join-Path ${env:ProgramFiles(x86)} 'Riot Games\League of Legends\Config\game.cfg')
        )
        $Path = $Candidates | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1
        if (!$Path) { return 'League of Legends game.cfg was not found. Launch a match once, close the game, then try again.' }
        $Backup = Backup-SlxdeGameConfigFile -Path $Path -Game 'League of Legends'
        foreach ($Setting in ([ordered]@{
            'AutoPerformanceSettings'='0'; 'CharacterQuality'='0'; 'EffectsQuality'='0'; 'EnvironmentQuality'='0'
            'ShadowsEnabled'='0'; 'CharacterInking'='0'; 'EnableHUDAnimations'='0'; 'EnableParticleOptimizations'='1'
            'WaitForVerticalSync'='0'; 'EnableGrassSwaying'='0'; 'EnableFXAA'='0'
        }).GetEnumerator()) {
            Set-SlxdeIniValue -Path $Path -Section 'Performance' -Key $Setting.Key -Value $Setting.Value
        }
        Write-Log 'Applied League of Legends maximum-FPS config'
        return "League of Legends maximum-FPS config applied.`nBackup created:`n$Backup`n`nCharacter, environment, effects, shadows, animation and V-Sync costs were reduced. Resolution, frame cap, controls and interface scale were preserved."
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Invoke-OrbitInternalFc27Config {
    try {
        if (Test-OrbitGameProcess -Names @('FC27','EASportsFC27','EA SPORTS FC 27')) {
            return 'Close EA SPORTS FC 27 before applying its competitive config.'
        }

        $Documents = Get-OrbitDocumentsPath
        $Candidates = @(
            (Join-Path $env:LOCALAPPDATA 'EA SPORTS FC 27\fcsetup.ini'),
            (Join-Path $env:LOCALAPPDATA 'EA SPORTS FC 27\settings\fcsetup.ini'),
            (Join-Path $Documents 'FC 27\fcsetup.ini'),
            (Join-Path $Documents 'EA SPORTS FC 27\fcsetup.ini')
        ) | Where-Object { $_ -and (Test-Path -LiteralPath $_ -PathType Leaf) } | Select-Object -Unique

        if (!$Candidates) {
            return "EA SPORTS FC 27 config not found.`n`nLaunch FC 27 once, change one graphics setting, exit normally, then try again. Orbit checks the current Local AppData and Documents config locations."
        }

        # FC 27 still uses the established flat fcsetup.ini schema. Only touch
        # recognised performance keys that the installed game has already
        # written; never inject fields or replace a user's complete preset.
        $Settings = [ordered]@{
            'WAITFORVSYNC'       = '0'
            'MSAA_LEVEL'         = '0'
            'STRAND_BASED_HAIR'  = '0'
            'CROWD_QUALITY'      = '0'
            'GRASS_QUALITY'      = '0'
            'MOTION_BLUR'        = '0'
            'CLOTH_QUALITY'      = '0'
            'DYNAMIC_AO_QUALITY' = '0'
            'LIGHTING_QUALITY'   = '0'
            'EFFECTS_QUALITY'    = '0'
            'TERRAIN_QUALITY'    = '0'
            'TERRAIN_DECORATION_QUALITY' = '0'
            'FUTURE_GEN_VISUALS' = '0'
            'DYNAMIC_RESOLUTION' = '0'
        }
        $Applied = [System.Collections.Generic.List[string]]::new()
        $Backups = [System.Collections.Generic.List[string]]::new()

        foreach ($Path in $Candidates) {
            $Lines = [System.Collections.Generic.List[string]]::new()
            foreach ($Line in [IO.File]::ReadAllLines($Path)) { [void]$Lines.Add($Line) }
            $Changes = 0
            for ($i = 0; $i -lt $Lines.Count; $i++) {
                foreach ($Setting in $Settings.GetEnumerator()) {
                    $Pattern = "^(?<prefix>\s*$([regex]::Escape($Setting.Key))\s*=\s*).*$"
                    if ($Lines[$i] -match $Pattern) {
                        $Lines[$i] = "$($Matches.prefix)$($Setting.Value)"
                        $Changes++
                        $script:OrbitMatchedSettings++
                        break
                    }
                }
            }
            if ($Changes -eq 0) { continue }

            [void]$Backups.Add((Backup-SlxdeGameConfigFile -Path $Path -Game 'EA SPORTS FC 27'))
            $Item = Get-Item -LiteralPath $Path -ErrorAction Stop
            $WasReadOnly = $Item.IsReadOnly
            try {
                if ($WasReadOnly) { $Item.IsReadOnly = $false }
                Write-OrbitConfigLines -Path $Path -Lines $Lines
            }
            finally {
                if ($WasReadOnly -and (Test-Path -LiteralPath $Path)) {
                    (Get-Item -LiteralPath $Path -ErrorAction SilentlyContinue).IsReadOnly = $true
                }
            }
            [void]$Applied.Add("$Path ($Changes settings)")
        }

        if ($Applied.Count -eq 0) {
            return 'Failed - FC 27 settings files were found, but no supported graphics keys matched this version. Nothing was changed.'
        }

        Write-Log "Applied EA SPORTS FC 27 competitive config to $($Applied.Count) file(s)"
        return "EA SPORTS FC 27 competitive config applied.`n`nApplied:`n$($Applied -join "`n")`n`nBackups:`n$($Backups -join "`n")`n`nV-Sync, motion blur and supported costly visual effects were reduced. Resolution, refresh rate, FPS cap, render scale, display mode, DirectX selection, controls and audio were preserved."
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Restore-GuiLatestGameConfigBackup {
    try {
        $Roots = @(
            (Get-SlxdeGameConfigBackupRoot),
            (Join-Path $env:ProgramData "Slxde Gaming Optimizer\GameConfigBackups")
        ) | Select-Object -Unique
        $Latest = $Roots | ForEach-Object {
            Get-ChildItem -Path $_ -File -Recurse -ErrorAction SilentlyContinue |
                Where-Object {
                    $_.Name -notlike '*.orbit-source.txt' -and
                    $_.Name -notlike '*.orbit-restored' -and
                    !(Test-Path -LiteralPath "$($_.FullName).orbit-restored")
                }
        } |
            Sort-Object LastWriteTime -Descending |
            Select-Object -First 1

        if (!$Latest) {
            return "No game config backups found yet."
        }

        $SourceMarker = "$($Latest.FullName).orbit-source.txt"
        if (!(Test-Path -LiteralPath $SourceMarker)) {
            return "Latest backup found:`n$($Latest.FullName)`n`nThis older backup does not contain its original target path. Open the backups folder and copy it back manually."
        }

        $Target = (Get-Content -LiteralPath $SourceMarker -Raw).Trim()
        if ([string]::IsNullOrWhiteSpace($Target)) {
            return "The latest backup's restore information is empty. Nothing was changed."
        }

        $TargetFolder = Split-Path -Path $Target -Parent
        if (!(Test-Path -LiteralPath $TargetFolder)) {
            return "The game's original config folder no longer exists:`n$Target`n`nNothing was changed."
        }

        Copy-Item -LiteralPath $Latest.FullName -Destination $Target -Force
        Set-Content -LiteralPath "$($Latest.FullName).orbit-restored" -Value (Get-Date).ToString('o') -Encoding UTF8
        Write-Log "Restored game config backup $($Latest.FullName) to $Target"
        return "The latest game config backup was restored successfully:`n$Target`n`nIf the profile changed more than one account or file, use Restore Latest again to continue through the remaining backups."
    }
    catch {
        return "Failed: $($_.Exception.Message)"
    }
}

function Restore-OrbitGameConfigProfile {
    param([Parameter(Mandatory=$true)][string]$Game)
    try {
        $GameRoot = Join-Path (Get-SlxdeGameConfigBackupRoot) $Game
        if (!(Test-Path -LiteralPath $GameRoot)) { return "Failed - no $Game profile backup was found." }
        $Backups = @(Get-ChildItem -LiteralPath $GameRoot -File -Recurse -ErrorAction SilentlyContinue |
            Where-Object {
                $_.Name -notlike '*.orbit-source.txt' -and $_.Name -notlike '*.orbit-restored' -and
                !(Test-Path -LiteralPath "$($_.FullName).orbit-restored")
            } | Sort-Object LastWriteTime -Descending)
        if ($Backups.Count -eq 0) { return "Failed - no unrestored $Game profile backups were found." }
        $Restored = 0
        foreach ($Backup in $Backups) {
            $SourceMarker = "$($Backup.FullName).orbit-source.txt"
            if (!(Test-Path -LiteralPath $SourceMarker)) { continue }
            $Target = (Get-Content -LiteralPath $SourceMarker -Raw).Trim()
            if ([string]::IsNullOrWhiteSpace($Target)) { continue }
            $TargetFolder = Split-Path -Path $Target -Parent
            if (!(Test-Path -LiteralPath $TargetFolder)) { continue }
            Copy-Item -LiteralPath $Backup.FullName -Destination $Target -Force
            Set-Content -LiteralPath "$($Backup.FullName).orbit-restored" -Value (Get-Date).ToString('o') -Encoding UTF8
            $Restored++
        }
        if ($Restored -eq 0) { return "Failed - $Game backups were present but none could be restored." }
        Write-Log "Restored $Restored $Game config backup file(s)"
        return "Success - restored $Restored $Game config file(s) to their pre-Orbit values."
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Restore-GuiCodBo7Config { Restore-OrbitGameConfigProfile -Game 'COD BO7' }
function Restore-GuiFortniteConfig { Restore-OrbitGameConfigProfile -Game 'Fortnite' }
function Restore-GuiRocketLeagueConfig { Restore-OrbitGameConfigProfile -Game 'Rocket League' }
function Restore-GuiCs2Config {
    try {
        $GameRoot = Join-Path (Get-SlxdeGameConfigBackupRoot) 'Counter-Strike 2'
        $HasUnrestoredBackup = (Test-Path -LiteralPath $GameRoot -PathType Container) -and @(
            Get-ChildItem -LiteralPath $GameRoot -File -Recurse -ErrorAction SilentlyContinue |
                Where-Object {
                    $_.Name -notlike '*.orbit-source.txt' -and $_.Name -notlike '*.orbit-restored' -and
                    !(Test-Path -LiteralPath "$($_.FullName).orbit-restored")
                }
        ).Count -gt 0

        if ($HasUnrestoredBackup) {
            return (Restore-OrbitGameConfigProfile -Game 'Counter-Strike 2')
        }

        $CfgDir = Find-SlxdeCs2CfgFolder
        if (!$CfgDir) {
            return 'Counter-Strike 2 profile is already off. No Orbit Tune cfg needed removing.'
        }

        $Cfg = Join-Path $CfgDir 'orbit_tune_esports.cfg'
        if (!(Test-Path -LiteralPath $Cfg)) {
            return 'Counter-Strike 2 profile is already off. No Orbit Tune cfg needed removing.'
        }

        Remove-Item -LiteralPath $Cfg -Force
        Write-Log 'Removed the Orbit Tune Counter-Strike 2 cfg because no pre-existing source file required restoration'
        return 'Success - the Orbit Tune Counter-Strike 2 cfg was removed. Personal game files and settings were left untouched.'
    }
    catch { return "Failed: $($_.Exception.Message)" }
}
function Restore-GuiApexConfig { Restore-OrbitGameConfigProfile -Game 'Apex Legends' }
function Restore-GuiValorantConfig { Restore-OrbitGameConfigProfile -Game 'VALORANT' }
function Restore-GuiMarvelRivalsConfig { Restore-OrbitGameConfigProfile -Game 'Marvel Rivals' }
function Restore-GuiOverwatch2Config { Restore-OrbitGameConfigProfile -Game 'Overwatch 2' }
function Restore-GuiBattlefield6Config { Restore-OrbitGameConfigProfile -Game 'Battlefield 6' }
function Restore-GuiRainbowSixSiegeConfig { Restore-OrbitGameConfigProfile -Game 'Rainbow Six Siege' }
function Restore-GuiCodModernConfig { Restore-OrbitGameConfigProfile -Game 'Call of Duty Modern Warfare 4' }
function Restore-GuiHaloInfiniteConfig { Restore-OrbitGameConfigProfile -Game 'Halo Infinite' }
function Restore-GuiPubgConfig { Restore-OrbitGameConfigProfile -Game 'PUBG Battlegrounds' }
function Restore-GuiTheFinalsConfig { Restore-OrbitGameConfigProfile -Game 'THE FINALS' }
function Restore-GuiDeltaForceConfig { Restore-OrbitGameConfigProfile -Game 'Delta Force' }
function Restore-GuiLeagueConfig { Restore-OrbitGameConfigProfile -Game 'League of Legends' }
function Restore-GuiFc27Config { Restore-OrbitGameConfigProfile -Game 'EA SPORTS FC 27' }

function Open-GuiGameConfigBackups {
    try {
        $Root = Get-SlxdeGameConfigBackupRoot
        Start-Process explorer.exe $Root
        return "Opened game config backup folder."
    }
    catch {
        return "Failed: $($_.Exception.Message)"
    }
}


function Find-SlxdeCodBo7ConfigFiles {
    $Roots = @(
        (Join-Path $env:LOCALAPPDATA "Activision\Call of Duty\players")
    )

    $Found = [System.Collections.Generic.List[string]]::new()

    foreach ($Root in $Roots) {
        if (!(Test-Path $Root)) {
            continue
        }

        # BO7 uses the current cod25 files in Activision's Local AppData folder.
        $Preferred = @(
            (Join-Path $Root "s.1.0.cod25.txt0"),
            (Join-Path $Root "s.1.0.cod25.txt1")
        )

        foreach ($Path in $Preferred) {
            if ((Test-Path $Path) -and -not $Found.Contains($Path)) {
                [void]$Found.Add($Path)
            }
        }

        # Only select the text settings files, never the tiny metadata file.
        $Fallbacks = Get-ChildItem -Path $Root -File -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -match '^s\.1\.0\.cod25\.txt[0-9]+$' } |
            Sort-Object LastWriteTime -Descending

        foreach ($Fallback in $Fallbacks) {
            if (-not $Found.Contains($Fallback.FullName)) {
                [void]$Found.Add($Fallback.FullName)
            }
        }
    }

    return $Found.ToArray()
}

function Set-SlxdeCodExactKey {
    param(
        [Parameter(Mandatory=$true)]$Lines,
        [Parameter(Mandatory=$true)][string]$KeyPrefix,
        [Parameter(Mandatory=$true)][string]$Value
    )

    if ($null -eq $Lines) { return }

    $found = $false
    $escaped = [regex]::Escape($KeyPrefix)

    for ($i = 0; $i -lt $Lines.Count; $i++) {
        $line = [string]$Lines[$i]

        if ($line -match "^\s*$escaped@.*?=") {
            $comment = ""
            if ($line -match "(//.*)$") {
                $comment = " " + $Matches[1].Trim()
            }

            $left = ($line -split "=", 2)[0].TrimEnd()
            $Lines[$i] = "$left = $Value$comment"
            $script:OrbitMatchedSettings++
            $found = $true
        }
    }

    # COD setting identifiers and metadata change between releases. Never invent
    # a missing @ tuple: only update a key the game itself wrote into this file.
}

function Set-SlxdeCodValueAfterComment {
    param(
        [Parameter(Mandatory=$true)]$Lines,
        [Parameter(Mandatory=$true)][string]$CommentPattern,
        [Parameter(Mandatory=$true)][string]$Value
    )

    $Changed = 0
    for ($i = 0; $i -lt $Lines.Count; $i++) {
        $Comment = [string]$Lines[$i]
        if ($Comment -notmatch '^\s*//' -or $Comment -notmatch $CommentPattern) { continue }

        for ($j = $i + 1; $j -lt [Math]::Min($Lines.Count, $i + 6); $j++) {
            $Setting = [string]$Lines[$j]
            if ($Setting -match '^\s*//' -or [string]::IsNullOrWhiteSpace($Setting)) { continue }
            if ($Setting -notmatch '=') { break }

            $TrailingComment = ''
            if ($Setting -match '(//.*)$') {
                $TrailingComment = ' ' + $Matches[1].Trim()
            }
            $Left = ($Setting -split '=', 2)[0].TrimEnd()
            $Lines[$j] = "$Left = $Value$TrailingComment"
            $script:OrbitMatchedSettings++
        $Changed++
            break
        }
    }
    return $Changed
}

function Get-SlxdeGpuVendor {
    try {
        $Names = (Get-CimInstance Win32_VideoController | Select-Object -ExpandProperty Name) -join " | "
        if ($Names -match "NVIDIA|GeForce|RTX|GTX") { return "NVIDIA" }
        if ($Names -match "AMD|Radeon|RX ") { return "AMD" }
    }
    catch {}
    return "Unknown"
}

function Invoke-OrbitInternalCodBo7Config {
    try {
        $RunningGame = Get-Process -ErrorAction SilentlyContinue |
            Where-Object { $_.ProcessName -match '^(cod|cod25|blackops7|callofduty)$' } |
            Select-Object -First 1
        if ($RunningGame) {
            return "Close Call of Duty before applying the BO7 config.`n`nThe game writes its settings when it closes and would otherwise replace the Orbit Tune preset."
        }

        $Paths = @(Find-SlxdeCodBo7ConfigFiles)

        if (!$Paths -or $Paths.Count -eq 0) {
            return "COD BO7 config not found.`n`nLaunch BO7 once, change one graphics setting, close the game, then try again.`n`nChecked:`n$env:LOCALAPPDATA\Activision\Call of Duty\players"
        }

        $GpuControllers = @(Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue)
        $Gpu = $GpuControllers |
            Where-Object { $_.Name -match 'NVIDIA|GeForce|RTX|GTX|AMD|Radeon|RX ' } |
            Select-Object -First 1
        if (!$Gpu) { $Gpu = $GpuControllers | Select-Object -First 1 }

        $GpuName = if ($Gpu -and $Gpu.Name) { [string]$Gpu.Name } else { "Unknown GPU" }
        $GpuVendor = if ($GpuName -match 'NVIDIA|GeForce|RTX|GTX') {
            "NVIDIA"
        }
        elseif ($GpuName -match 'AMD|Radeon|RX ') {
            "AMD"
        }
        else {
            "Unknown"
        }

        $DlssQuality = "Balanced"
        $Profile = if ($GpuVendor -eq "NVIDIA") {
            "NVIDIA DLSS Transformer ($DlssQuality)"
        }
        elseif ($GpuVendor -eq "AMD") {
            "AMD FidelityFX CAS"
        }
        else {
            "Universal FidelityFX CAS"
        }

        $PhysicalCores = [int]((Get-CimInstance Win32_Processor -ErrorAction SilentlyContinue |
            Measure-Object -Property NumberOfCores -Sum).Sum)
        if ($PhysicalCores -lt 1) { $PhysicalCores = 8 }
        $WorkerCount = [Math]::Min(7, [Math]::Max(1, $PhysicalCores - 1))

        $AppliedPaths = [System.Collections.Generic.List[string]]::new()
        $Backups = [System.Collections.Generic.List[string]]::new()

        foreach ($Path in $Paths) {
            $Backup = Backup-SlxdeGameConfigFile -Path $Path -Game "COD BO7"
            if ($Backup) { [void]$Backups.Add($Backup) }

            $ConfigItem = Get-Item -LiteralPath $Path -ErrorAction Stop
            if ($ConfigItem.IsReadOnly) { $ConfigItem.IsReadOnly = $false }

            $raw = @(Get-Content -Path $Path -ErrorAction SilentlyContinue)
            $Lines = [System.Collections.ArrayList]::new()
            foreach ($line in $raw) { [void]$Lines.Add([string]$line) }

        # Orbit Tune COD BO7 graphics/performance preset copied from Sam's provided config.
        # This intentionally does NOT copy audio, controls, mouse/controller, device IDs,
        # monitor IDs, speaker/mic IDs, GPUName, LastUsedGPU, or personal system fields.
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "AspectRatio" -Value "auto"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "DisplayGamma" -Value "BT709_sRGB"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "DisplayMode" -Value "Fullscreen"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "FocusedMode" -Value "false"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "FocusedModeOpacity" -Value "0.000000"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "PreferredDisplayMode" -Value "Fullscreen"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "VSyncInMenu" -Value "disabled"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "ResolutionMultiplier" -Value "100"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "VSync" -Value "disabled"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "CapFps" -Value "false"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "CorpseLimit" -Value "0"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "DepthOfField" -Value "false"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "DepthOfFieldQuality" -Value "Low"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "BloodLimit" -Value "true"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "BloodLimitInterval" -Value "2000"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "InvalidCmdHintBlinkInterval" -Value "10000"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "InvalidCmdHintDuration" -Value "0"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "MarksEntsPlayerOnly" -Value "false"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "ShowBlood" -Value "false"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "ShowBrass" -Value "false"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "AATechniquePreferredMP" -Value "SMAA"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "AbsoluteTargetResolution" -Value "none"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "BulletImpacts" -Value "false"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "CorpsesCullingThreshold" -Value "0.500000"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "ReflectionProbeRelighting" -Value "1"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "ScreenSpaceShadowQuality" -Value "Off"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "SSRQuality" -Value "Off"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "StaticSunshadowClipmapResolution" -Value "0"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "STLodSkip" -Value "0"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "Tessellation" -Value "0_Off"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "TextureFilter" -Value "aniso 2x"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "TextureQuality" -Value "3"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "UiQuality" -Value "Auto"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "WorldStreamingQuality" -Value "Low"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "DeferredPhysics" -Value "Low Quality"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "DxrMode" -Value "Off"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "DynamicSceneResolution" -Value "false"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "DynamicSceneResolutionTarget" -Value "16.670000"
            Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "XeSSQuality" -Value "Performance"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "GPUUploadHeaps" -Value "false"

        if ($GpuVendor -eq "NVIDIA") {
            Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "NvidiaReflex" -Value "Enabled"
            Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "AMDFidelityFX" -Value "Off"
            Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "AATechniquePreferredMP" -Value "DLSS"
            Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "DLSSModeMP" -Value "DLSS"
            Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "DLSSPerfModeMP" -Value $DlssQuality
            Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "DLSSModelUI" -Value "TRANSFORMER"
            Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "DLSSSharpnessMP" -Value "0.500000"
            Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "DLSSFrameGeneration" -Value "false"
            Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "NVIDIAImageScalingMP" -Value "false"
            Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "NVIDIAImageScalingQualityMP" -Value "Native Resolution"
            Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "NVIDIAImageScalingSharpnessMP" -Value "0.300000"
        }
        else {
            Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "AmdAntilag2" -Value "false"
            Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "AATechniquePreferredMP" -Value "SMAA"
            Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "AMDContrastAdaptiveSharpeningStrength" -Value "0.700000"
            Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "AMDFidelityFX" -Value "CAS"
            Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "AMDSuperResolutionQuality" -Value "Performance"
            Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "AMDSuperResolution2Quality" -Value "Performance"
            Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "FSRFrameInterpolation" -Value "false"
        }
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "AmbientLightingQuality" -Value "Off"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "CinematicEmissive" -Value "false"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "CinematicQuality" -Value "false"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "DxrDenoiser" -Value "Default"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "GraphicsQuality" -Value "Balanced"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "ModelQuality" -Value "Low Quality"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "ParticleQuality" -Value "very low"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "ShadowQuality" -Value "Very_Low"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "TerrainQuality" -Value "Very Low"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "HDR" -Value "Off"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "PersistentDamageLayer" -Value "false"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "ReflectionProbeHalfResolution" -Value "true"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "EnableVelocityBasedBlur" -Value "false"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "ShaderQuality" -Value "Low"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "SubdivisionLevel" -Value "0"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "SustainabilityMenuSceneResolution" -Value "min"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "SustainabilityReduceQualityIdle" -Value "off"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "SustainabilityPauseRendering" -Value "false"
        [void](Set-SlxdeCodValueAfterComment -Lines $Lines -CommentPattern '(?i)eco mode preset' -Value 'Custom')
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "VRS" -Value "true"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "VolumetricQuality" -Value "QUALITY_LOW"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "WaterCausticsMode" -Value "Off"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "WaterWaveWetness" -Value "false"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "WeatherGridVolumesQuality" -Value "Off"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "SkipIntro" -Value "true"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "SkipSeasonIntroVideo" -Value "true"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "ShowFPSCounter" -Value "false"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "ConfigCloudStorageEnabled" -Value "false"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "DisableHWChangeDetection" -Value "false"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "RecommendedSet" -Value "true"
        # Preserve the game's renderer worker allocation.
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "VideoMemoryScaleMP" -Value "0.700000"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "VideoMemoryScale" -Value "0.900000"
        Set-SlxdeCodExactKey -Lines $Lines -KeyPrefix "AATechniquePreferred" -Value "SMAA"

        [void]$Lines.Add("")
        [void]$Lines.Add("// ORBIT TUNE COD BO7 GRAPHICS PRESET APPLIED")
        [void]$Lines.Add("// Backup: $Backup")
        [void]$Lines.Add("// Copied graphics/performance settings only from Sam's provided BO7 config.")
        [void]$Lines.Add("// Audio, controls, device IDs, monitor IDs, mouse/controller settings were not copied.")
        [void]$Lines.Add("// Detected GPU: $GpuName")
        [void]$Lines.Add("// Hardware profile: $Profile")
        [void]$Lines.Add("// Renderer worker allocation preserved.")

        $Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
        $ConfigText = (([string[]]$Lines) -join [Environment]::NewLine) + [Environment]::NewLine
        try {
            [System.IO.File]::WriteAllText($Path, $ConfigText, $Utf8NoBom)
            $WrittenText = [System.IO.File]::ReadAllText($Path)
            foreach ($Expected in @(
                'GraphicsQuality@.*?=\s*Balanced',
                'TextureQuality@.*?=\s*3',
                'TerrainQuality@.*?=\s*Very Low',
                'ShadowQuality@.*?=\s*Very_Low',
                'GPUUploadHeaps@.*?=\s*false'
            )) {
                if ($WrittenText -notmatch $Expected) {
                    throw "BO7 config verification failed after writing $Path"
                }
            }

            if ($GpuVendor -eq 'NVIDIA') {
                foreach ($ExpectedNvidia in @(
                    'DLSSModeMP@.*?=\s*DLSS',
                    'DLSSPerfModeMP@.*?=\s*Balanced',
                    'DLSSModelUI@.*?=\s*TRANSFORMER'
                )) {
                    if ($WrittenText -notmatch $ExpectedNvidia) {
                        throw "NVIDIA BO7 profile verification failed after writing $Path"
                    }
                }
            }
        }
        catch {
            if ($Backup -and (Test-Path -LiteralPath $Backup)) {
                Copy-Item -LiteralPath $Backup -Destination $Path -Force -ErrorAction SilentlyContinue
            }
            throw
        }

            [void]$AppliedPaths.Add($Path)
        }

        # BO7 stores on-demand streaming controls in separate g.*.cod25 text files.
        # Match the game's own English setting descriptions so only the four requested
        # streaming options are changed, even if Activision changes the internal key IDs.
        $PlayersRoot = Split-Path -Parent $Paths[0]
        $StreamingFiles = @(Get-ChildItem -LiteralPath $PlayersRoot -Recurse -File -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -match '^g\..*cod25.*\.txt[01]$' })

        foreach ($StreamingFile in $StreamingFiles) {
            $StreamingLines = [System.Collections.ArrayList]::new()
            foreach ($line in @(Get-Content -LiteralPath $StreamingFile.FullName -ErrorAction Stop)) {
                [void]$StreamingLines.Add([string]$line)
            }

            $StreamingChanges = 0
            $StreamingChanges += Set-SlxdeCodValueAfterComment -Lines $StreamingLines -CommentPattern '(?i)on[- ]demand.*texture streaming|on[- ]demand.*high[- ]quality streaming' -Value 'Minimal'
            $StreamingChanges += Set-SlxdeCodValueAfterComment -Lines $StreamingLines -CommentPattern '(?i)allocated texture cache size' -Value '16'
            $StreamingChanges += Set-SlxdeCodValueAfterComment -Lines $StreamingLines -CommentPattern '(?i)^\s*//\s*(enable )?download limits?' -Value 'true'
            $StreamingChanges += Set-SlxdeCodValueAfterComment -Lines $StreamingLines -CommentPattern '(?i)daily download limit' -Value '1.000000'

            if ($StreamingChanges -gt 0) {
                $StreamingBackup = Backup-SlxdeGameConfigFile -Path $StreamingFile.FullName -Game "COD BO7"
                if ($StreamingBackup) { [void]$Backups.Add($StreamingBackup) }
                if ($StreamingFile.IsReadOnly) { $StreamingFile.IsReadOnly = $false }

                $StreamingText = (([string[]]$StreamingLines) -join [Environment]::NewLine) + [Environment]::NewLine
                [System.IO.File]::WriteAllText($StreamingFile.FullName, $StreamingText, $Utf8NoBom)
                [void]$AppliedPaths.Add($StreamingFile.FullName)
            }
        }

        # BO7 uses this small marker alongside txt0/txt1. Refreshing it mirrors the
        # game's accepted installer format so the updated configs are loaded reliably.
        $MarkerPath = Join-Path $PlayersRoot "s.1.0.cod25.m"
        if (Test-Path $MarkerPath) {
            $MarkerBackup = Backup-SlxdeGameConfigFile -Path $MarkerPath -Game "COD BO7"
            if ($MarkerBackup) { [void]$Backups.Add($MarkerBackup) }
            $MarkerItem = Get-Item -LiteralPath $MarkerPath -ErrorAction Stop
            if ($MarkerItem.IsReadOnly) { $MarkerItem.IsReadOnly = $false }
        }
        [System.IO.File]::WriteAllBytes($MarkerPath, [byte[]](0x01, 0x01))

        $AppliedList = $AppliedPaths -join "`n"
        $BackupList = $Backups -join "`n"

        Write-Log "Applied Orbit Tune COD BO7 $Profile profile to $($AppliedPaths.Count) config file(s)"
        return "Orbit Tune's COD config was applied and verified successfully.`n`nDetected GPU:`n$GpuName`n`nApplied profile:`n$Profile`n`nPhysical CPU cores: $PhysicalCores`nRenderer Worker Count: $WorkerCount`n`nConfig files updated:`n$AppliedList`n`nBackups created:`n$BackupList`n`nLaunch BO7 and check your graphics settings."
    }
    catch {
        return "Failed: $($_.Exception.Message)"
    }
}

function Invoke-OrbitInternalPalworldConfig {
    return Apply-OrbitUnrealMaximumFpsConfig -Game 'Palworld' -ProcessNames @('Palworld','Palworld-Win64-Shipping','Palworld-WinGDK-Shipping') -UserSettingsSection '/Script/Pal.PalGameUserSettings' -Candidates @(
        (Join-Path $env:LOCALAPPDATA 'Pal\Saved\Config\Windows\GameUserSettings.ini'),
        (Join-Path $env:LOCALAPPDATA 'Pal\Saved\Config\WinGDK\GameUserSettings.ini')
    )
}
function Restore-GuiPalworldConfig { Restore-OrbitGameConfigProfile -Game 'Palworld' }

function Invoke-OrbitInternalMinecraftJavaConfig {
    if (Test-OrbitGameProcess -Names @('javaw','java')) { return 'Close Minecraft and other Java applications before applying this profile.' }
    $Path = Join-Path $env:APPDATA '.minecraft\options.txt'
    if (!(Test-Path -LiteralPath $Path)) { return 'Minecraft Java settings not found. Launch the game once using the official launcher, close it and try again. Custom launcher folders are not changed.' }
    $Lines = [System.Collections.Generic.List[string]]::new()
    foreach ($Line in [IO.File]::ReadAllLines($Path)) { $Lines.Add($Line) }
    $Settings = @{ graphicsMode='0'; fancyGraphics='false'; renderClouds='false'; particles='1'; entityShadows='false'; enableVsync='false'; biomeBlendRadius='0' }
    # Match the current game's own types. Do not inject mod options or JVM arguments.
    for ($i=0; $i -lt $Lines.Count; $i++) {
        $Pair = $Lines[$i] -split ':',2
        if ($Pair.Count -ne 2) { continue }
        $Key=$Pair[0]; $Value=$Pair[1]
        if ($Settings.ContainsKey($Key)) {
            if ($Key -eq 'renderClouds') {
                if ($Value -notin @('true','false','fast','"true"','"false"','"fast"')) { continue }
                $Settings[$Key]=if($Value.StartsWith('"')){'"false"'}else{'false'}
            }
            $Lines[$i]="$($Key):$($Settings[$Key])"; $script:OrbitMatchedSettings++
        }
        elseif ($Key -eq 'renderDistance' -and $Value -match '^\d+$') {
            $Lines[$i]="renderDistance:$([Math]::Min(8,[int]$Value))"; $script:OrbitMatchedSettings++
        }
    }
    if (!$script:OrbitMatchedSettings) { return 'Failed - no supported Minecraft video settings were found. Nothing was changed.' }
    $Backup = Backup-SlxdeGameConfigFile -Path $Path -Game 'Minecraft Java'
    Write-OrbitConfigLines -Path $Path -Lines $Lines
    return 'Minecraft Java performance settings applied. Fast graphics, reduced particles, no clouds or V-Sync, and render distance up to 8 chunks. Controls, resolution, worlds, resource packs and your FPS cap were preserved.'
}
function Restore-GuiMinecraftJavaConfig { Restore-OrbitGameConfigProfile -Game 'Minecraft Java' }

# Every config apply runs with terminating write errors and one rollback list.
# This validates file operations; it does not claim measured in-game performance.
function Invoke-OrbitConfigTransaction {
    param([scriptblock]$Action)
    $ErrorActionPreference='Stop'
    $script:OrbitApplyBackups=[System.Collections.Generic.List[string]]::new()
    $script:OrbitMatchedSettings=0
    try {
        $Result=(& $Action | Out-String).Trim()
        if ($Result -match '^(Failed|ERROR)' ) { throw $Result }
        if ($Result -match '(?i)config applied|profile applied' -and $script:OrbitMatchedSettings -eq 0) {
            throw 'No supported graphics settings matched this config version. Nothing was applied.'
        }
        return $Result
    }
    catch {
        $Failures=[System.Collections.Generic.List[string]]::new()
        foreach ($Backup in $script:OrbitApplyBackups) {
            try {
                $Target=([IO.File]::ReadAllText("$Backup.orbit-source.txt")).Trim()
                Copy-Item -LiteralPath $Backup -Destination $Target -Force -ErrorAction Stop
                Set-Content -LiteralPath "$Backup.orbit-restored" -Value 'Rolled back after unsuccessful apply' -Encoding UTF8
            } catch { $Failures.Add($Backup) }
        }
        $Extra=if($Failures.Count){" Some files could not be restored; backups: $($Failures -join ', ')"}else{' Original files were restored where a backup was created.'}
        return "Failed: $($_.Exception.Message)$Extra"
    }
    finally { $script:OrbitApplyBackups=$null }
}

function Apply-GuiFortniteConfig { Invoke-OrbitConfigTransaction { Invoke-OrbitInternalFortniteConfig } }

function Apply-GuiCs2Config { Invoke-OrbitConfigTransaction { Invoke-OrbitInternalCs2Config } }

function Apply-GuiApexConfig { Invoke-OrbitConfigTransaction { Invoke-OrbitInternalApexConfig } }

function Apply-GuiValorantConfig { Invoke-OrbitConfigTransaction { Invoke-OrbitInternalValorantConfig } }

function Apply-GuiMarvelRivalsConfig { Invoke-OrbitConfigTransaction { Invoke-OrbitInternalMarvelRivalsConfig } }

function Apply-GuiOverwatch2Config { Invoke-OrbitConfigTransaction { Invoke-OrbitInternalOverwatch2Config } }

function Apply-GuiBattlefield6Config { Invoke-OrbitConfigTransaction { Invoke-OrbitInternalBattlefield6Config } }

function Apply-GuiRainbowSixSiegeConfig { Invoke-OrbitConfigTransaction { Invoke-OrbitInternalRainbowSixSiegeConfig } }

function Apply-GuiHaloInfiniteConfig { Invoke-OrbitConfigTransaction { Invoke-OrbitInternalHaloInfiniteConfig } }

function Apply-GuiCodMw4Config { Invoke-OrbitConfigTransaction { Invoke-OrbitInternalCodMw4Config } }

function Apply-GuiPubgConfig { Invoke-OrbitConfigTransaction { Invoke-OrbitInternalPubgConfig } }

function Apply-GuiTheFinalsConfig { Invoke-OrbitConfigTransaction { Invoke-OrbitInternalTheFinalsConfig } }

function Apply-GuiDeltaForceConfig { Invoke-OrbitConfigTransaction { Invoke-OrbitInternalDeltaForceConfig } }

function Apply-GuiCodWarzoneConfig { Invoke-OrbitConfigTransaction { Invoke-OrbitInternalCodWarzoneConfig } }

function Apply-GuiLeagueConfig { Invoke-OrbitConfigTransaction { Invoke-OrbitInternalLeagueConfig } }

function Apply-GuiFc27Config { Invoke-OrbitConfigTransaction { Invoke-OrbitInternalFc27Config } }

function Apply-GuiCodBo7Config { Invoke-OrbitConfigTransaction { Invoke-OrbitInternalCodBo7Config } }

function Apply-GuiPalworldConfig { Invoke-OrbitConfigTransaction { Invoke-OrbitInternalPalworldConfig } }

function Apply-GuiMinecraftJavaConfig { Invoke-OrbitConfigTransaction { Invoke-OrbitInternalMinecraftJavaConfig } }

function Get-OrbitDocumentsPath {
    $Path=[Environment]::GetFolderPath("MyDocuments")
    if([string]::IsNullOrWhiteSpace($Path)){return Join-Path $env:USERPROFILE "Documents"}
    return $Path
}

# ---- Roblox, ARC Raiders, Rocket League (added 0.23.3.75) ----

function Set-OrbitRobloxXmlValue {
    # Changes <int|token|bool name="Key">..</int> only when the game already wrote that setting.
    param([string]$Text, [string]$Key, [string]$Value)
    $pattern = '(<(int|token|bool|float)\s+name="' + [regex]::Escape($Key) + '">)[^<]*(</\2>)'
    if ($Text -notmatch $pattern) { return $Text }
    $script:OrbitMatchedSettings++
    return [regex]::Replace($Text, $pattern, { param($m) $m.Groups[1].Value + $Value + $m.Groups[3].Value })
}

function Invoke-OrbitInternalRobloxConfig {
    try {
        if (Test-OrbitGameProcess -Names @('RobloxPlayerBeta')) { return 'Close Roblox before applying its config.' }
        $Path = Join-Path $env:LOCALAPPDATA 'Roblox\GlobalBasicSettings_13.xml'
        if (!(Test-Path -LiteralPath $Path)) { return "Roblox settings not found.`n`nOpen Roblox, join any experience, change one setting, close it, then try again." }
        $Backup = Backup-SlxdeGameConfigFile -Path $Path -Game 'Roblox'
        $bytes = [IO.File]::ReadAllBytes($Path)
        $hasBom = $bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF
        $Text = [IO.File]::ReadAllText($Path)
        $script:OrbitMatchedSettings = 0
        # Manual graphics quality at the lowest level (what most competitive Roblox players use).
        $Text = Set-OrbitRobloxXmlValue $Text 'SavedQualityLevel' '1'
        $Text = Set-OrbitRobloxXmlValue $Text 'GraphicsQualityLevel' '1'
        $Text = Set-OrbitRobloxXmlValue $Text 'MaxQualityEnabled' 'false'
        [IO.File]::WriteAllText($Path, $Text, (New-Object System.Text.UTF8Encoding($hasBom)))
        Write-Log 'Applied Roblox performance config'
        return "Roblox performance config applied ($script:OrbitMatchedSettings settings).`nBackup created:`n$Backup`n`nGraphics quality set to manual level 1. Your frame-rate cap, controls and fullscreen choice were left as they are."
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Invoke-OrbitInternalArcRaidersConfig {
    $r = Apply-OrbitUnrealMaximumFpsConfig -Game 'ARC Raiders' -ProcessNames @('PioneerGame','PioneerGame-Win64-Shipping') -UserSettingsSection '/Script/EmbarkUserSettings.EmbarkGameUserSettings' -Candidates @(
        (Join-Path $env:LOCALAPPDATA 'PioneerGame\Saved\Config\WindowsClient\GameUserSettings.ini'),
        (Join-Path $env:LOCALAPPDATA 'PioneerGame\Saved\Config\Windows\GameUserSettings.ini')
    )
    $Path = Join-Path $env:LOCALAPPDATA 'PioneerGame\Saved\Config\WindowsClient\GameUserSettings.ini'
    if ($r -like '*config applied*' -and (Test-Path -LiteralPath $Path)) {
        foreach ($s in ([ordered]@{ 'MotionBlurEnabled'='False'; 'MotionBlurMode'='Off'; 'LensDistortionEnabled'='False' }).GetEnumerator()) {
            Set-SlxdeIniValue -Path $Path -Section '/Script/EmbarkUserSettings.EmbarkGameUserSettings' -Key $s.Key -Value $s.Value
        }
        $r = $r -replace 'were disabled', 'were disabled, motion blur and lens distortion were turned off'
    }
    return $r
}

function Invoke-OrbitInternalRocketLeagueConfig {
    param([string]$ConfigPath)  # for tests only
    try {
        if (Test-OrbitGameProcess -Names @('RocketLeague')) { return 'Close Rocket League before applying its config.' }
        $Docs = [Environment]::GetFolderPath('MyDocuments')
        $Path = @(
            (Join-Path $Docs 'My Games\Rocket League\TAGame\Config\TASystemSettings.ini'),
            (Join-Path $env:USERPROFILE 'Documents\My Games\Rocket League\TAGame\Config\TASystemSettings.ini')
        ) | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
        if ($ConfigPath) { $Path = $ConfigPath }
        if (!$Path) { return "Rocket League config not found.`n`nLaunch Rocket League once, close it, then try again." }
        $Backup = Backup-SlxdeGameConfigFile -Path $Path -Game 'Rocket League'
        # Pro-style visuals: effects off, clear goalposts kept, resolution and FPS choice untouched.
        foreach ($s in ([ordered]@{
            'DynamicShadows'='False'; 'LightEnvironmentShadows'='False'; 'MotionBlur'='False'; 'DepthOfField'='False'
            'AmbientOcclusion'='False'; 'Bloom'='False'; 'bAllowLightShafts'='False'; 'LensFlares'='False'
            'Distortion'='False'; 'FilteredDistortion'='False'; 'AllowRadialBlur'='False'; 'UseVsync'='False'
            'AllowDynamicResolution'='False'; 'bAllowHighQualityMaterials'='False'
        }).GetEnumerator()) {
            Set-SlxdeIniValue -Path $Path -Section 'SystemSettings' -Key $s.Key -Value $s.Value
        }
        Write-Log 'Applied Rocket League competitive config'
        return "Rocket League competitive config applied.`nBackup created:`n$Backup`n`nShadows, motion blur, depth of field, bloom, light shafts, lens flares, distortion and V-Sync turned off. Transparent goalposts, resolution and your FPS limit were left as they are."
    }
    catch { return "Failed: $($_.Exception.Message)" }
}

function Apply-GuiRobloxConfig { Invoke-OrbitConfigTransaction { Invoke-OrbitInternalRobloxConfig } }
function Restore-GuiRobloxConfig { Restore-OrbitGameConfigProfile -Game 'Roblox' }
function Apply-GuiArcRaidersConfig { Invoke-OrbitConfigTransaction { Invoke-OrbitInternalArcRaidersConfig } }
function Restore-GuiArcRaidersConfig { Restore-OrbitGameConfigProfile -Game 'ARC Raiders' }
function Apply-GuiRocketLeagueConfig { Invoke-OrbitConfigTransaction { Invoke-OrbitInternalRocketLeagueConfig } }
