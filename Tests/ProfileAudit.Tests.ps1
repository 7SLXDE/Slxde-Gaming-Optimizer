$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot '../Modules/GameConfigs.ps1')
function Write-Log { param($Message) }
function Test-OrbitGameProcess { param($Names) return $false }
function Get-CimInstance { param($ClassName) if($ClassName -eq 'Win32_Processor'){[pscustomobject]@{NumberOfCores=12}}else{[pscustomobject]@{Name='AMD Radeon RX 9070 XT';AdapterRAM=8589934592}} }
$Root=Join-Path ([IO.Path]::GetTempPath()) ('orbit-audit-'+[guid]::NewGuid().ToString('N'))
$Original=@{};foreach($Name in @('USERPROFILE','LOCALAPPDATA','APPDATA','ProgramData','SystemDrive','ProgramFiles','ProgramFiles(x86)')){$Original[$Name]=[Environment]::GetEnvironmentVariable($Name);[Environment]::SetEnvironmentVariable($Name,$Root)}
function Get-OrbitDocumentsPath { return Join-Path $Root 'Documents' }
function Fixture($Relative,$Content){$Path=Join-Path $Root $Relative;New-Item -ItemType Directory -Path (Split-Path $Path) -Force|Out-Null;[IO.File]::WriteAllText($Path,$Content);return $Path}
function Check($Condition,$Message){if(!$Condition){throw $Message}}
$Quality="[ScalabilityGroups]`nsg.ShadowQuality=3`nsg.EffectsQuality=3`nUnknownOrbitTest=KeepMe`n"
try {
    $Cases=@(
      @('Fortnite','FortniteGame/Saved/Config/WindowsClient/GameUserSettings.ini','Apply-GuiFortniteConfig',("[/Script/FortniteGame.FortGameUserSettings]`nbUseVSync=True`nResolutionSizeX=2560`n"+$Quality)),
      @('VALORANT','VALORANT/Saved/Config/account/Windows/GameUserSettings.ini','Apply-GuiValorantConfig',("[/Script/ShooterGame.ShooterGameUserSettings]`nbUseVSync=True`nResolutionSizeX=2560`n"+$Quality)),
      @('Marvel Rivals','Marvel/Saved/Config/Windows/GameUserSettings.ini','Apply-GuiMarvelRivalsConfig',$Quality),
      @('PUBG Battlegrounds','TslGame/Saved/Config/WindowsClient/GameUserSettings.ini','Apply-GuiPubgConfig',$Quality),
      @('THE FINALS','Discovery/Saved/Config/WindowsClient/GameUserSettings.ini','Apply-GuiTheFinalsConfig',$Quality),
      @('Delta Force','DeltaForce/Saved/Config/WindowsClient/GameUserSettings.ini','Apply-GuiDeltaForceConfig',$Quality),
      @('Palworld','Pal/Saved/Config/Windows/GameUserSettings.ini','Apply-GuiPalworldConfig',$Quality),
      @('Overwatch 2','Documents/Overwatch/Settings/Settings_v0.ini','Apply-GuiOverwatch2Config',"[GPU.6]`nLastUsedGPUDeviceID = `"30032`"`nLastUsedGPUVendorID = `"4098`"`n[Input.1]`nHighTickInput = `"0`"`n[Render.13]`nFullScreenRefresh = `"240`"`nHorizontalFOV = `"103.000000`"`nFrameRateCap = `"600`"`nVerticalSyncEnabled = `"1`"`nTripleBufferingEnabled = `"1`"`nDirectionalShadowDetail = `"3`"`nSSAODetail = `"3`"`nCpuForceSyncEnabled = `"0`"`n[Sound.3]`nMusicVolume = `"37.000000`"`nUnknownOrbitTest=KeepMe`n"),
      @('Battlefield 6','Documents/Battlefield 6/settings/PROFSAVE_profile','Apply-GuiBattlefield6Config',"GstRender.ResolutionWidth 2560`nGstRender.ResolutionHeight 1440`nGstRender.FullscreenRefreshRate 240.000000`nGstRender.FrameRateLimit 180.000000`nGstRender.TextureQuality 2`nGstRender.NvidiaUpscalingTechnique 0`nGstRender.LightingQuality 2`nGstRender.EffectsQuality 2`nGstRender.ShadowQuality 2`nGstRender.FutureFrameRendering 0`nGstRender.VSyncMode 1`nGstRender.MotionBlurWorld 0.500000`nUnknownOrbitTest KeepMe`n"),
      @('Rainbow Six Siege','Documents/My Games/Rainbow Six - Siege/account/GameSettings.ini','Apply-GuiRainbowSixSiegeConfig',"[DISPLAY_SETTINGS]`nVSync=1`n[CUSTOM_PRESET_SETTINGS]`nReflection=3`nUnknownOrbitTest=KeepMe`n"),
      @('Apex Legends','Saved Games/Respawn/Apex/local/videoconfig.txt','Apply-GuiApexConfig',"`"VideoConfig`"`n{`n`"setting.mat_vsync_mode`" `"1`"`n`"UnknownOrbitTest`" `"KeepMe`"`n}`n"),
      @('League of Legends','Riot Games/League of Legends/Config/game.cfg','Apply-GuiLeagueConfig',"[Performance]`nShadowsEnabled=1`nWaitForVerticalSync=1`nUnknownOrbitTest=KeepMe`n"),
      @('Halo Infinite','HaloInfinite/Settings/SpecControlSettings.json','Apply-GuiHaloInfiniteConfig','{"shadow_quality":{"value":3},"UnknownOrbitTest":{"value":"KeepMe"}}'),
      @('Minecraft Java','.minecraft/options.txt','Apply-GuiMinecraftJavaConfig',"graphicsMode:2`nrenderDistance:20`nenableVsync:true`nmouseSensitivity:0.37`nUnknownOrbitTest:KeepMe`n"),
      @('Call of Duty Modern Warfare 4','Activision/Call of Duty/playersBeta/s.1.0.cod26.txt','Apply-GuiCodMw4Config',"ShadowQuality@0;1 = High // one of Very_Low, Low, Medium, High, Very_High`nRendererWorkerCount@0;1 = 11 // -1 to 16`nSustainabilityReduceQualityIdle@0;1 = off // one of off, min, full`nSustainabilityReduceQualityIdle@1;2 = off // one of off, 10 minutes, 5 minutes, 1 minute, 30 seconds`nAMDFidelityFX@1;1 = Off // one of Off, CAS, FSR 3, FSR 4`nAATechniquePreferredMP@0;1 = SMAA // one of SMAA, DLSS, XeSS, FSR AA`nDLSSPerfModeMP@0;1 = Maximum Quality // one of Maximum Performance, Balanced, Maximum Quality`nTessellation@0;1 = 2_All // one of 1_Near, 2_All`nVolume@0;1 = 0.500000 // 0.000000 to 1.000000`nGPUName@0;1 = Test GPU`nUnknownOrbitTest@0;1 = KeepMe`n"),
      @('COD BO7','Activision/Call of Duty/players/s.1.0.cod25.txt0','Apply-GuiCodBo7Config',"GraphicsQuality@0;1 = High`nTextureQuality@0;1 = 1`nTerrainQuality@0;1 = High`nShadowQuality@0;1 = High`nGPUUploadHeaps@0;1 = true`nRendererWorkerCount@0;1 = 11`nUnknownOrbitTest@0;1 = KeepMe`n"),
      @('EA SPORTS FC 27','EA SPORTS FC 27/fcsetup.ini','Apply-GuiFc27Config',"RESOLUTIONWIDTH = 2560`nRESOLUTIONHEIGHT = 1440`nREFRESH_RATE = 165`nMAX_FRAME_RATE = 162`nWAITFORVSYNC = 1`nMSAA_LEVEL = 2`nSTRAND_BASED_HAIR = 1`nCROWD_QUALITY = 3`nGRASS_QUALITY = 3`nMOTION_BLUR = 1`nCLOTH_QUALITY = 3`nDYNAMIC_AO_QUALITY = 3`nUnknownOrbitTest = KeepMe`n")
    )
    foreach($Case in $Cases){
      $Path=Fixture $Case[1] $Case[3];$Before=[IO.File]::ReadAllBytes($Path);$Result=& $Case[2]
      Check ($Result -notmatch 'Failed|not found|Nothing was changed') "$($Case[0]): $Result"
      $Text=[IO.File]::ReadAllText($Path) -replace "`r`n","`n";Check ($Text -match 'KeepMe') "$($Case[0]) unknown setting lost"
      Check ($Text -ne $Case[3]) "$($Case[0]) did not update its fixture"
      if($Case[0] -eq 'COD BO7'){Check ($Text -match 'RendererWorkerCount@0;1 = 11') 'Worker allocation changed'}
      if($Case[0] -eq 'Call of Duty Modern Warfare 4'){
        Check ($Text -match 'RendererWorkerCount@0;1 = 7 ') 'MW4 render threads were not set'
        Check ($Text -match 'Idle@0;1 = full ' -and $Text -match 'Idle@1;2 = 30 seconds ') 'MW4 key variants were mixed up'
        Check ($Text -match 'AMDFidelityFX@1;1 = FSR 4 ' -and $Text -match 'MP@0;1 = FSR AA ' -and $Text -match 'DLSSPerfModeMP@0;1 = Maximum Quality ') 'MW4 did not choose FSR on an AMD card'
        Check ($Text -match 'Tessellation@0;1 = 2_All ') 'MW4 wrote a value the game does not offer'
        Check ($Text -match 'Volume@0;1 = 0\.500000 ' -and $Text -match 'GPUName@0;1 = Test GPU') 'MW4 audio or hardware identity changed'
      }
      if($Case[0] -eq 'EA SPORTS FC 27'){
        Check ($Text -match '(?m)^RESOLUTIONWIDTH = 2560$') 'FC 27 resolution changed'
        Check ($Text -match '(?m)^REFRESH_RATE = 165$') 'FC 27 refresh rate changed'
        Check ($Text -match '(?m)^MAX_FRAME_RATE = 162$') 'FC 27 frame cap changed'
        Check ($Text -match '(?m)^WAITFORVSYNC = 0$') 'FC 27 V-Sync was not disabled'
        Check ($Text -match '(?m)^CROWD_QUALITY = 0$') 'FC 27 crowd quality was not reduced'
      }
      if($Case[0] -eq 'Overwatch 2'){
        Check ($Text -match '(?m)^HighTickInput = "1"$') 'Overwatch high-tick input was not enabled'
        Check ($Text -match '(?m)^VerticalSyncEnabled = "0"$') 'Overwatch current V-Sync key was not updated'
        Check ($Text -match '(?m)^FullScreenRefresh = "240"$') 'Overwatch refresh rate changed'
        Check ($Text -match '(?m)^HorizontalFOV = "103\.000000"$') 'Overwatch FOV changed'
        Check ($Text -match '(?m)^FrameRateCap = "600"$') 'Overwatch FPS cap changed'
        Check ($Text -match '(?m)^MusicVolume = "37\.000000"$') 'Overwatch audio changed'
        Check ($Text -match '(?m)^LastUsedGPUDeviceID = "30032"$') 'Overwatch GPU identity changed'
      }
      if($Case[0] -eq 'Battlefield 6'){
        Check ($Text -match '(?m)^GstRender\.LightingQuality 0$') 'Battlefield lighting quality was not reduced'
        Check ($Text -match '(?m)^GstRender\.FutureFrameRendering 1$') 'Battlefield Future Frame Rendering was not enabled'
        Check ($Text -match '(?m)^GstRender\.ResolutionWidth 2560$') 'Battlefield resolution changed'
        Check ($Text -match '(?m)^GstRender\.FrameRateLimit 180\.000000$') 'Battlefield FPS cap changed'
        Check ($Text -match '(?m)^GstRender\.TextureQuality 2$') 'Battlefield texture quality changed'
        Check ($Text -match '(?m)^GstRender\.NvidiaUpscalingTechnique 0$') 'Battlefield upscaler changed'
      }
      $Restored=Restore-OrbitGameConfigProfile -Game $Case[0];Check ($Restored -match '^Success') $Restored
      Check ([Convert]::ToBase64String([IO.File]::ReadAllBytes($Path)) -eq [Convert]::ToBase64String($Before)) "$($Case[0]) restore was not byte exact"
      Write-Output "PASS apply/preserve/restore: $($Case[0])"
    }
    foreach($Gpu in @(
      @('NVIDIA GeForce RTX 4070','FSR 3, FSR 4','Off','DLSS','Maximum Performance','Maximum Quality'),@('AMD Radeon RX 9070 XT','FSR 3, FSR 4','FSR 4','FSR AA','Maximum Quality','Maximum Performance'),
      @('AMD Radeon RX 6700 XT','FSR 3','FSR 3','FSR AA','Maximum Quality','Maximum Performance'),@('NVIDIA GeForce GTX 1660','FSR 3','CAS','SMAA','Maximum Quality','Maximum Quality'),@('Intel(R) Arc(TM) B580','FSR 3','CAS','SMAA','Maximum Quality','Maximum Quality'))){
      $Path=Fixture 'Activision/Call of Duty/playersBeta/s.1.0.cod26.txt' "GPUName@0;1 = $($Gpu[0])`nShadowQuality@0;1 = High`nAMDFidelityFX@1;1 = CAS // one of Off, CAS, FSR 1, $($Gpu[1])`nAATechniquePreferredMP@0;1 = SMAA // one of SMAA, DLSS, XeSS, FSR AA`nDLSSPerfModeMP@0;1 = Maximum Quality // one of Maximum Performance, Maximum Quality`nAMDSuperResolution2Quality@0;1 = Maximum Quality // one of Maximum Performance, Maximum Quality`n"
      $null=Apply-GuiCodMw4Config;$Text=[IO.File]::ReadAllText($Path)
      Check ($Text -match "AMDFidelityFX@1;1 = $($Gpu[2]) " -and $Text -match "PreferredMP@0;1 = $($Gpu[3]) " -and $Text -match "DLSSPerfModeMP@0;1 = $($Gpu[4]) " -and $Text -match "Resolution2Quality@0;1 = $($Gpu[5]) ") "Wrong upscaler for $($Gpu[0]): $Text"
    }
    Write-Output 'PASS MW4 upscaler per graphics card'
    foreach($Cpu in @(
      @('AMD Ryzen 7 9800X3D 8-Core Processor',8,16,7),@('AMD Ryzen 9 9950X3D 16-Core Processor',16,32,7),@('AMD Ryzen 9 5900X 12-Core Processor',12,24,5),
      @('AMD Ryzen 5 7600X 6-Core Processor',6,12,5),@('12th Gen Intel(R) Core(TM) i7-12700K',12,20,7),@('13th Gen Intel(R) Core(TM) i5-13600K',14,20,5),
      @('12th Gen Intel(R) Core(TM) i5-12400F',6,12,5),@('Intel(R) Core(TM) Ultra 7 265K',20,20,7),@('Intel(R) Core(TM) Ultra 5 245K',14,14,5),
      @('Intel(R) Core(TM) Ultra 7 155H',16,22,5),@('Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz',8,8,7),@('Intel(R) Core(TM) i3-7100 CPU',2,4,1))){
      $Count=Get-OrbitCodWorkerCount -CpuName $Cpu[0] -Cores $Cpu[1] -Threads $Cpu[2]
      Check ($Count -eq $Cpu[3]) "Render threads for $($Cpu[0]): $Count, expected $($Cpu[3])"
    }
    Check ($null -eq (Get-OrbitCodWorkerCount -CpuName '' -Cores 0 -Threads 0)) 'Unknown CPU should leave render threads alone'
    Write-Output 'PASS MW4 render threads per CPU'
    # CS2 produces an explicit opt-in file; it must preserve an existing file on restore.
    function Find-SlxdeCs2CfgFolder {return Join-Path $Root 'cs2'}
    $Path=Fixture 'cs2/orbit_tune_esports.cfg' "fps_max 240`n// personal note`n"
    $Before=[IO.File]::ReadAllText($Path)
    Check ((Apply-GuiCs2Config) -match 'created') 'CS2 config creation failed'
    Check ([IO.File]::ReadAllText($Path) -match 'fps_max_ui 120') 'CS2 menu cap missing'
    Check ((Restore-GuiCs2Config) -match '^Success') 'CS2 restore failed'
    Check ([IO.File]::ReadAllText($Path) -eq $Before) 'CS2 did not restore original'
    Write-Output 'PASS CS2 create and exact restore'
    # Unknown schema must fail without changing the original file or claiming success.
    $Path=Fixture 'Pal/Saved/Config/Windows/GameUserSettings.ini' "[Unknown]`nPersonal=keep`n"
    Check ((Apply-GuiPalworldConfig) -match '^Failed') 'Unsupported schema reported success'
    Check ([IO.File]::ReadAllText($Path) -eq "[Unknown]`nPersonal=keep`n") 'Unknown schema changed'
    # A write failure must restore all files from this operation, not just the last file.
    $Path=Fixture 'rollback.ini' "original`n"
    $Result=Invoke-OrbitConfigTransaction { $null=Backup-SlxdeGameConfigFile $Path 'Test';[IO.File]::WriteAllText($Path,'changed');throw 'Injected write failure' }
    Check ($Result -match '^Failed') 'Write failure reported success'
    Check ([IO.File]::ReadAllText($Path) -eq "original`n") 'Rollback failed'
    Check ((Apply-GuiCodWarzoneConfig) -match '^Failed') 'Warzone should not target MW4'
    Write-Output 'PASS unknown-schema, rollback and Warzone isolation'
} finally {foreach($Name in $Original.Keys){[Environment]::SetEnvironmentVariable($Name,$Original[$Name])};Remove-Item $Root -Recurse -Force -ErrorAction SilentlyContinue}

# Package commands are mocked: never uninstall software on the test machine.
. (Join-Path $PSScriptRoot '../Modules/Tweaks.ps1')
$script:Present=$true;$script:Removed=@()
function Get-AppxPackage { param($Name) Check ($Name -eq 'Microsoft.XboxGamingOverlay') 'Package query too broad';if($script:Present){[pscustomobject]@{Name=$Name;PackageFullName='Microsoft.XboxGamingOverlay_test_8wekyb3d8bbwe'}} }
function Remove-AppxPackage { param($Package) $script:Removed+= $Package;$script:Present=$false }
Check ((Uninstall-GuiGameBar) -match '^Success') 'Game Bar uninstall failed'
Check ($script:Removed.Count -eq 1 -and $script:Removed[0] -eq 'Microsoft.XboxGamingOverlay_test_8wekyb3d8bbwe') 'Removed an unrelated package'
Check ((Uninstall-GuiGameBar) -match 'already uninstalled') 'Already-uninstalled handling failed'
Write-Output 'PASS Game Bar exact-package uninstall and already-absent handling (mocked)'
