using Microsoft.Web.WebView2.Core;
using Microsoft.Win32;
using SlxdeOptimizer.App.Services;
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Management;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Security.Principal;
using System.Text.Json;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Threading;

namespace SlxdeOptimizer.App;

/// <summary>
/// Modern local-only shell. The web layer is presentation only: privileged work
/// is restricted to the explicit command allow-list below and executed by the
/// existing native PowerShell runner.
/// </summary>
public partial class WebMainWindow : Window
{
    private readonly PowerShellRunner _runner = new();
    private readonly NetworkLabService _networkLab = new();
    private bool _internetTestRunning;
    private const string BatteryAppUrl = "https://github.com/krisgfx9/Wireless-Device-Battery-Monitor/releases/latest";
    private readonly DispatcherTimer _telemetryTimer = new() { Interval = TimeSpan.FromSeconds(2) };
    private readonly DispatcherTimer _performanceSessionTimer = new() { Interval = TimeSpan.FromSeconds(5) };
    private bool _webReady;
    private bool _sampleBusy;
    private bool _performanceSessionBusy;
    private bool _allowClose;
    private static readonly object CpuSampleLock = new();
    private static ulong _lastCpuIdle;
    private static ulong _lastCpuKernel;
    private static ulong _lastCpuUser;

    private static readonly HashSet<string> AllowedFunctions = new(StringComparer.OrdinalIgnoreCase)
    {
        "Uninstall-GuiGameBar", "Open-GuiGameBarStore", "Apply-GuiMinecraftJavaConfig", "Restore-GuiMinecraftJavaConfig", "Apply-GuiPalworldConfig", "Restore-GuiPalworldConfig", "Enable-GameMode", "Disable-GameMode", "Restore-GameModeDefault", "Disable-GameDVR", "Restore-GameDVRDefault", "Enable-WindowedOptimizations", "Restore-WindowedOptimizationsDefault",
        "Disable-GuiFastStartup", "Restore-GuiFastStartup", "Disable-GuiPowerThrottling", "Restore-GuiPowerThrottling", "Disable-GuiDiagTrack", "Restore-GuiDiagTrack",
        "Disable-GuiTransparencyEffects", "Restore-GuiTransparencyEffects", "Disable-GuiTaskbarAnimations", "Restore-GuiTaskbarAnimations", "Disable-GuiMinimiseAnimations", "Restore-GuiMinimiseAnimations", "Disable-GuiAeroPeek", "Restore-GuiAeroPeek", "Restore-GuiLeanVisualEffects",
        "Set-BalancedPowerPlan", "Set-GuiSlxdePowerPlan", "Restore-GuiPowerPlanSelection", "Enable-HAGS", "Restore-HAGSDefault", "Disable-BackgroundApps", "Restore-GuiBackgroundApps",
        "Disable-GuiDriverUpdates", "Restore-GuiDriverUpdates", "Enable-GuiNoAutoRestart", "Restore-GuiAutoRestart", "Open-GuiActiveHoursSettings", "Open-GuiDeliveryOptimizationSettings",
        "Restore-GuiWindowsDefaults", "Enable-GuiPerformanceMode", "Restore-GuiPerformanceMode",
        "Disable-GuiMemoryIntegrity", "Restore-GuiMemoryIntegrity", "Disable-GuiMultiplaneOverlay", "Restore-GuiMultiplaneOverlay",
        "Disable-GuiLargeSendOffload", "Restore-GuiLargeSendOffload",
        "Enable-GuiGpuMsiMode", "Restore-GuiGpuMsiMode", "Open-GuiAdvancedDisplaySettings", "Open-GuiHdrSettings", "Open-GuiGraphicsSettings",
        "Apply-GuiNvidiaControlPanelOptimisation", "Restore-GuiNvidiaControlPanelProfile",
        "Enable-GuiNagleOff", "Restore-GuiNagleOff", "Disable-GuiPacketCoalescing", "Restore-GuiPacketCoalescing", "Disable-GuiDriveSleep", "Restore-GuiDriveSleep", "Disable-GuiPciePowerSaving", "Restore-GuiPciePowerSaving", "Enable-GuiBufferbloatMode", "Restore-GuiBufferbloatMode", "Enable-GuiTimerResolution", "Restore-GuiTimerResolution", "Invoke-GuiNetworkPack", "Invoke-GuiOptimiseDns", "Enable-GuiNetworkLatencyProfile", "Enable-GuiWifiGamingProfile", "Set-GuiPreferIPv4",
        "Reset-GuiNetworkStack", "Restore-GuiNetworkPack", "Restore-GuiDnsSettings", "Restore-GuiIpPreference", "Restore-GuiNetworkLatencyProfile", "Restore-GuiWifiGamingProfile",
        "Disable-USBPowerSaving", "Restore-USBPowerSaving", "Disable-MouseAcceleration", "Restore-MouseAccelerationDefault", "Set-GuiInputResponsiveness", "Restore-GuiInputResponsiveness", "Disable-GuiStickyKeyPrompts", "Restore-GuiStickyKeyPrompts",
        "Disable-GuiAudioDucking", "Restore-GuiAudioDucking", "Enable-GuiLoudnessEqualisation", "Restore-GuiLoudnessEqualisation", "Disable-GuiLastAccessUpdates", "Restore-GuiLastAccessUpdates", "Disable-GuiShortFileNames", "Restore-GuiShortFileNames", "Open-GuiMouseSettings", "Repair-GuiWindowsMediaPlayback",
        "Apply-GuiCodBo7Config", "Apply-GuiFortniteConfig", "Apply-GuiCs2Config",
        "Apply-GuiApexConfig", "Apply-GuiValorantConfig", "Apply-GuiMarvelRivalsConfig", "Apply-GuiOverwatch2Config", "Apply-GuiBattlefield6Config",
        "Apply-GuiRainbowSixSiegeConfig", "Apply-GuiCodMw4Config", "Apply-GuiHaloInfiniteConfig", "Apply-GuiCodWarzoneConfig",
        "Apply-GuiPubgConfig", "Apply-GuiTheFinalsConfig", "Apply-GuiRobloxConfig", "Apply-GuiArcRaidersConfig", "Apply-GuiRocketLeagueConfig", "Apply-GuiDeltaForceConfig", "Apply-GuiLeagueConfig", "Apply-GuiFc27Config",
        "Open-GuiGameConfigBackups", "Restore-GuiLatestGameConfigBackup", "Restore-GuiCodBo7Config", "Restore-GuiFortniteConfig", "Restore-GuiRocketLeagueConfig", "Restore-GuiRobloxConfig", "Restore-GuiArcRaidersConfig", "Restore-GuiCs2Config", "Restore-GuiApexConfig", "Restore-GuiValorantConfig", "Restore-GuiMarvelRivalsConfig", "Restore-GuiOverwatch2Config", "Restore-GuiBattlefield6Config", "Restore-GuiRainbowSixSiegeConfig", "Restore-GuiCodModernConfig", "Restore-GuiHaloInfiniteConfig", "Restore-GuiPubgConfig", "Restore-GuiTheFinalsConfig", "Restore-GuiDeltaForceConfig", "Restore-GuiLeagueConfig", "Restore-GuiFc27Config",
        "Optimize-GuiAdobe", "Optimize-GuiBrave", "Optimize-GuiChrome", "Optimize-GuiEdge", "Optimize-GuiFirefox", "Optimize-GuiSteam", "Optimize-GuiStreamlabs",
        "Optimize-GuiDiscord", "Optimize-GuiObs", "Optimize-GuiBrowsers", "Optimize-GuiLaunchers", "Optimize-GuiLogitechGHub",
        "Optimize-GuiRazerSynapse", "Optimize-GuiCorsairIcue", "Optimize-GuiSteelSeriesGg", "Optimize-GuiSpotify",
        "Optimize-GuiCaptureApps", "Optimize-GuiWallpaperEngine", "Pause-GuiOneDriveGamingSession", "Resume-GuiOneDriveGamingSession",
        "Restore-GuiAdobe", "Restore-GuiBrave", "Restore-GuiChrome", "Restore-GuiEdge", "Restore-GuiFirefox", "Restore-GuiSteam", "Restore-GuiStreamlabs",
        "Restore-GuiDiscord", "Restore-GuiObs", "Restore-GuiBrowsers", "Restore-GuiLaunchers", "Restore-GuiLogitechGHub",
        "Restore-GuiRazerSynapse", "Restore-GuiCorsairIcue", "Restore-GuiSteelSeriesGg", "Restore-GuiSpotify",
        "Restore-GuiCaptureApps", "Restore-GuiWallpaperEngine", "Open-GuiBackgroundAppsSettings", "Open-GuiFocusSettings", "Open-GuiDynamicLightingSettings", "Open-GuiStartupAppsSettings",
        "Get-GuiCleanupScan", "Clear-GuiUserTemp", "Clear-GuiWindowsTemp", "Clear-GuiDirectXCache", "Clear-GuiCrashReports",
        "Clear-ShaderCaches", "Start-DiskCleanup", "Open-AMDShaderCacheFolder", "Open-NvidiaShaderCacheFolder",
        "Start-GuiComponentStoreScan", "Start-GuiDiskScan",
        "Enable-GuiRightClickEndTask", "Restore-GuiRightClickEndTask", "Set-GuiExplorerThisPC", "Restore-GuiExplorerHome", "Set-GuiFastMenuDelay", "Restore-GuiMenuDelay", "Disable-GuiStartupAppsDelay", "Restore-GuiStartupAppsDelay",
        "Enable-GuiFileExtensions", "Restore-GuiFileExtensions", "Disable-GuiSearchHighlights", "Restore-GuiSearchHighlights", "Disable-GuiTailoredExperiences", "Restore-GuiTailoredExperiences", "Disable-GuiFeedbackPrompts", "Restore-GuiFeedbackPrompts",
        "Enable-GuiHiddenFiles", "Restore-GuiHiddenFiles", "Enable-GuiExplorerFullPath", "Restore-GuiExplorerFullPath", "Restart-GuiExplorer",
        "Disable-GuiCeipParticipation", "Restore-GuiCeipParticipation", "Disable-GuiInkingTypingData", "Restore-GuiInkingTypingData",
        "Set-GuiFastKeyboardRepeat", "Restore-GuiFastKeyboardRepeat", "Open-GuiInkingTypingSettings",
        "New-SlxdeBackup", "Open-GuiBackupFolder", "Open-GuiSystemProtection", "Open-GuiSystemRestore", "Restore-GuiLatestBackup",
        "Get-GuiGamingAnalysis", "Get-GuiGameDriveReadiness", "Get-GuiDisplayHealth", "Get-GuiDriverHealth",
        "Get-GuiTweakAudit", "Get-GuiPageFileHealth", "Get-GuiWindowsUpdateStatus", "Get-GuiGamingResourceSnapshot",
        "Enable-GuiCpuBoostMode", "Restore-GuiCpuBoostMode", "Enable-GuiProgramScheduling", "Restore-GuiProgramScheduling",
        "Disable-GuiDeliveryPeerSharing", "Restore-GuiDeliveryPeerSharing", "Get-GuiSimpleDisplayCheck", "Get-GuiSimpleDriverCheck",
        "Get-GuiVirtualizationSimpleStatus", "Open-GuiAudioEnhancements", "Get-GuiAppUpdates",
        "Disable-GuiWindowsCopilot", "Restore-GuiWindowsCopilot", "Disable-GuiBluetoothServices", "Restore-GuiBluetoothServices",
        "Disable-GuiPrintingServices", "Restore-GuiPrintingServices"
    };

    private static readonly Dictionary<string, string> ManagedApplyKeys = new(StringComparer.OrdinalIgnoreCase)
    {
        ["Enable-GuiCpuBoostMode"] = "cpuBoostMode",
        ["Enable-GuiProgramScheduling"] = "programScheduling",
        ["Disable-GuiDeliveryPeerSharing"] = "deliveryPeerSharing",

        ["Set-BalancedPowerPlan"] = "balancedPlan", ["Set-GuiSlxdePowerPlan"] = "orbitPowerPlan",
        ["Apply-GuiMinecraftJavaConfig"] = "gameMinecraftJava", ["Apply-GuiPalworldConfig"] = "gamePalworld", ["Enable-GameMode"] = "gameMode", ["Disable-GameDVR"] = "gameDvr", ["Enable-WindowedOptimizations"] = "windowedOptimisations",
        ["Disable-GuiFastStartup"] = "fastStartup", ["Disable-GuiPowerThrottling"] = "powerThrottling", ["Disable-GuiDiagTrack"] = "diagTrack", ["Enable-HAGS"] = "hags",
        ["Disable-GuiTransparencyEffects"] = "transparencyEffects", ["Disable-GuiTaskbarAnimations"] = "taskbarAnimations", ["Disable-GuiMinimiseAnimations"] = "minimiseAnimations", ["Disable-GuiAeroPeek"] = "aeroPeek",
        ["Disable-BackgroundApps"] = "backgroundApps", ["Disable-GuiDriverUpdates"] = "driverUpdates", ["Enable-GuiNoAutoRestart"] = "noAutoRestart",
        ["Enable-GuiGpuMsiMode"] = "gpuMsi", ["Apply-GuiNvidiaControlPanelOptimisation"] = "nvidiaProfile",
        ["Enable-GuiNagleOff"] = "nagleOff", ["Disable-GuiPacketCoalescing"] = "packetCoalescing", ["Disable-GuiDriveSleep"] = "driveSleep", ["Disable-GuiPciePowerSaving"] = "pciePowerSaving", ["Enable-GuiBufferbloatMode"] = "bufferbloatMode", ["Enable-GuiTimerResolution"] = "timerResolution", ["Invoke-GuiNetworkPack"] = "networkPack", ["Invoke-GuiOptimiseDns"] = "dns", ["Enable-GuiNetworkLatencyProfile"] = "networkLatency", ["Enable-GuiWifiGamingProfile"] = "wifiGaming", ["Disable-USBPowerSaving"] = "usbPowerSaving", ["Disable-MouseAcceleration"] = "mouseAcceleration", ["Set-GuiInputResponsiveness"] = "inputResponsiveness",
        ["Disable-GuiStickyKeyPrompts"] = "stickyPrompts", ["Disable-GuiAudioDucking"] = "audioDucking", ["Enable-GuiLoudnessEqualisation"] = "loudnessEq", ["Disable-GuiLastAccessUpdates"] = "lastAccessOff", ["Disable-GuiShortFileNames"] = "shortNamesOff",
        ["Enable-GuiRightClickEndTask"] = "rightClickEndTask", ["Set-GuiExplorerThisPC"] = "explorerThisPc", ["Set-GuiFastMenuDelay"] = "menuDelay",
        ["Disable-GuiStartupAppsDelay"] = "startupDelay", ["Enable-GuiExplorerFullPath"] = "explorerFullPath", ["Enable-GuiFileExtensions"] = "fileExtensions",
        ["Enable-GuiHiddenFiles"] = "hiddenFiles", ["Disable-GuiSearchHighlights"] = "searchHighlights", ["Disable-GuiTailoredExperiences"] = "tailoredExperiences",
        ["Disable-GuiFeedbackPrompts"] = "feedbackPrompts", ["Disable-GuiWindowsCopilot"] = "copilotOff", ["Disable-GuiBluetoothServices"] = "bluetoothOff", ["Disable-GuiPrintingServices"] = "printingOff",
        ["Disable-GuiCeipParticipation"] = "ceipOptOut", ["Disable-GuiInkingTypingData"] = "inkingTypingData", ["Set-GuiFastKeyboardRepeat"] = "keyboardRepeat",
        
        ["Disable-GuiMemoryIntegrity"] = "memoryIntegrityOff", ["Disable-GuiMultiplaneOverlay"] = "mpoOff", ["Disable-GuiLargeSendOffload"] = "lsoOff",
        ["Optimize-GuiAdobe"] = "appAdobe", ["Optimize-GuiBrave"] = "appBrave", ["Optimize-GuiChrome"] = "appChrome", ["Optimize-GuiEdge"] = "appEdge", ["Optimize-GuiFirefox"] = "appFirefox", ["Optimize-GuiSteam"] = "appSteam", ["Optimize-GuiStreamlabs"] = "appStreamlabs",
        ["Optimize-GuiDiscord"] = "appDiscord", ["Optimize-GuiObs"] = "appObs", ["Optimize-GuiBrowsers"] = "appBrowsers", ["Optimize-GuiLaunchers"] = "appLaunchers",
        ["Optimize-GuiLogitechGHub"] = "appLogitech", ["Optimize-GuiRazerSynapse"] = "appRazer", ["Optimize-GuiCorsairIcue"] = "appCorsair",
        ["Optimize-GuiSteelSeriesGg"] = "appSteelSeries", ["Optimize-GuiSpotify"] = "appSpotify", ["Optimize-GuiCaptureApps"] = "appCapture",
        ["Optimize-GuiWallpaperEngine"] = "appWallpaper", ["Pause-GuiOneDriveGamingSession"] = "appOneDrive",
        ["Apply-GuiCodBo7Config"] = "gameBo7", ["Apply-GuiFortniteConfig"] = "gameFortnite",
        ["Apply-GuiCs2Config"] = "gameCs2", ["Apply-GuiApexConfig"] = "gameApex", ["Apply-GuiValorantConfig"] = "gameValorant",
        ["Apply-GuiMarvelRivalsConfig"] = "gameMarvelRivals", ["Apply-GuiOverwatch2Config"] = "gameOverwatch2", ["Apply-GuiBattlefield6Config"] = "gameBattlefield6", ["Apply-GuiRainbowSixSiegeConfig"] = "gameRainbowSix",
        ["Apply-GuiCodMw4Config"] = "gameCodModern", ["Apply-GuiCodWarzoneConfig"] = "gameCodModern", ["Apply-GuiHaloInfiniteConfig"] = "gameHaloInfinite",
        ["Apply-GuiPubgConfig"] = "gamePubg", ["Apply-GuiTheFinalsConfig"] = "gameTheFinals", ["Apply-GuiRobloxConfig"] = "gameRoblox", ["Apply-GuiArcRaidersConfig"] = "gameArcRaiders", ["Apply-GuiRocketLeagueConfig"] = "gameRocketLeague", ["Apply-GuiDeltaForceConfig"] = "gameDeltaForce", ["Apply-GuiLeagueConfig"] = "gameLeague", ["Apply-GuiFc27Config"] = "gameFc27"
    };

    private static readonly Dictionary<string, string> ManagedRestoreKeys = new(StringComparer.OrdinalIgnoreCase)
    {
        ["Restore-GuiCpuBoostMode"] = "cpuBoostMode",
        ["Restore-GuiProgramScheduling"] = "programScheduling",
        ["Restore-GuiDeliveryPeerSharing"] = "deliveryPeerSharing",

        ["Restore-GuiPowerPlanSelection"] = "powerPlanSelection",
        ["Restore-GuiMinecraftJavaConfig"] = "gameMinecraftJava", ["Restore-GuiPalworldConfig"] = "gamePalworld", ["Restore-GameModeDefault"] = "gameMode", ["Restore-GameDVRDefault"] = "gameDvr", ["Restore-WindowedOptimizationsDefault"] = "windowedOptimisations",
        ["Restore-GuiFastStartup"] = "fastStartup", ["Restore-GuiPowerThrottling"] = "powerThrottling", ["Restore-GuiDiagTrack"] = "diagTrack", ["Restore-HAGSDefault"] = "hags",
        ["Restore-GuiTransparencyEffects"] = "transparencyEffects", ["Restore-GuiTaskbarAnimations"] = "taskbarAnimations", ["Restore-GuiMinimiseAnimations"] = "minimiseAnimations", ["Restore-GuiAeroPeek"] = "aeroPeek",
        ["Restore-GuiBackgroundApps"] = "backgroundApps", ["Restore-GuiDriverUpdates"] = "driverUpdates", ["Restore-GuiAutoRestart"] = "noAutoRestart",
        ["Restore-GuiGpuMsiMode"] = "gpuMsi", ["Restore-GuiNvidiaControlPanelProfile"] = "nvidiaProfile", ["Restore-GuiNagleOff"] = "nagleOff", ["Restore-GuiPacketCoalescing"] = "packetCoalescing", ["Restore-GuiDriveSleep"] = "driveSleep", ["Restore-GuiPciePowerSaving"] = "pciePowerSaving", ["Restore-GuiBufferbloatMode"] = "bufferbloatMode", ["Restore-GuiTimerResolution"] = "timerResolution", ["Restore-GuiNetworkPack"] = "networkPack",
        ["Restore-GuiDnsSettings"] = "dns", ["Restore-GuiNetworkLatencyProfile"] = "networkLatency", ["Restore-GuiWifiGamingProfile"] = "wifiGaming", ["Restore-USBPowerSaving"] = "usbPowerSaving",
        ["Restore-MouseAccelerationDefault"] = "mouseAcceleration", ["Restore-GuiInputResponsiveness"] = "inputResponsiveness", ["Restore-GuiStickyKeyPrompts"] = "stickyPrompts",
        ["Restore-GuiAudioDucking"] = "audioDucking", ["Restore-GuiLoudnessEqualisation"] = "loudnessEq", ["Restore-GuiLastAccessUpdates"] = "lastAccessOff", ["Restore-GuiShortFileNames"] = "shortNamesOff", ["Restore-GuiRightClickEndTask"] = "rightClickEndTask", ["Restore-GuiExplorerHome"] = "explorerThisPc",
        ["Restore-GuiMenuDelay"] = "menuDelay", ["Restore-GuiStartupAppsDelay"] = "startupDelay", ["Restore-GuiExplorerFullPath"] = "explorerFullPath",
        ["Restore-GuiFileExtensions"] = "fileExtensions", ["Restore-GuiHiddenFiles"] = "hiddenFiles", ["Restore-GuiSearchHighlights"] = "searchHighlights",
        ["Restore-GuiTailoredExperiences"] = "tailoredExperiences", ["Restore-GuiFeedbackPrompts"] = "feedbackPrompts", ["Restore-GuiWindowsCopilot"] = "copilotOff", ["Restore-GuiBluetoothServices"] = "bluetoothOff", ["Restore-GuiPrintingServices"] = "printingOff",
        ["Restore-GuiCeipParticipation"] = "ceipOptOut", ["Restore-GuiInkingTypingData"] = "inkingTypingData", ["Restore-GuiFastKeyboardRepeat"] = "keyboardRepeat",
        
        ["Restore-GuiMemoryIntegrity"] = "memoryIntegrityOff", ["Restore-GuiMultiplaneOverlay"] = "mpoOff", ["Restore-GuiLargeSendOffload"] = "lsoOff",
        ["Restore-GuiAdobe"] = "appAdobe", ["Restore-GuiBrave"] = "appBrave", ["Restore-GuiChrome"] = "appChrome", ["Restore-GuiEdge"] = "appEdge", ["Restore-GuiFirefox"] = "appFirefox", ["Restore-GuiSteam"] = "appSteam", ["Restore-GuiStreamlabs"] = "appStreamlabs",
        ["Restore-GuiDiscord"] = "appDiscord", ["Restore-GuiObs"] = "appObs", ["Restore-GuiBrowsers"] = "appBrowsers", ["Restore-GuiLaunchers"] = "appLaunchers",
        ["Restore-GuiLogitechGHub"] = "appLogitech", ["Restore-GuiRazerSynapse"] = "appRazer", ["Restore-GuiCorsairIcue"] = "appCorsair",
        ["Restore-GuiSteelSeriesGg"] = "appSteelSeries", ["Restore-GuiSpotify"] = "appSpotify", ["Restore-GuiCaptureApps"] = "appCapture",
        ["Restore-GuiWallpaperEngine"] = "appWallpaper", ["Resume-GuiOneDriveGamingSession"] = "appOneDrive",
        ["Restore-GuiCodBo7Config"] = "gameBo7", ["Restore-GuiFortniteConfig"] = "gameFortnite", ["Restore-GuiRocketLeagueConfig"] = "gameRocketLeague",
        ["Restore-GuiCs2Config"] = "gameCs2", ["Restore-GuiApexConfig"] = "gameApex", ["Restore-GuiValorantConfig"] = "gameValorant",
        ["Restore-GuiMarvelRivalsConfig"] = "gameMarvelRivals", ["Restore-GuiOverwatch2Config"] = "gameOverwatch2", ["Restore-GuiBattlefield6Config"] = "gameBattlefield6", ["Restore-GuiRainbowSixSiegeConfig"] = "gameRainbowSix",
        ["Restore-GuiCodModernConfig"] = "gameCodModern", ["Restore-GuiHaloInfiniteConfig"] = "gameHaloInfinite", ["Restore-GuiPubgConfig"] = "gamePubg",
        ["Restore-GuiTheFinalsConfig"] = "gameTheFinals", ["Restore-GuiRobloxConfig"] = "gameRoblox", ["Restore-GuiArcRaidersConfig"] = "gameArcRaiders", ["Restore-GuiDeltaForceConfig"] = "gameDeltaForce", ["Restore-GuiLeagueConfig"] = "gameLeague", ["Restore-GuiFc27Config"] = "gameFc27"
    };

    private static readonly HashSet<string> KnownGameProcesses = new(StringComparer.OrdinalIgnoreCase)
    {
        "cod", "cod26", "BlackOps7", "FortniteClient-Win64-Shipping", "RocketLeague", "RobloxPlayerBeta", "PioneerGame", "PioneerGame-Win64-Shipping", "cs2", "r5apex",
        "VALORANT-Win64-Shipping", "Marvel-Win64-Shipping", "Marvel", "Overwatch", "RainbowSix", "RainbowSix_Vulkan",
        "HaloInfinite", "TslGame", "Discovery", "DeltaForceClient", "destiny2", "League of Legends", "dota2", "Deadlock",
        "bf6", "Battlefield6", "Battlefield", "bf2042", "EFT", "EscapeFromTarkov", "GTA5", "FiveM_GTAProcess", "Minecraft.Windows", "FC27", "EASportsFC27", "EA SPORTS FC 27"
    };
    private static readonly HashSet<string> ExcludedGameProcesses = new(StringComparer.OrdinalIgnoreCase)
    {
        "steam", "steamwebhelper", "EpicGamesLauncher", "EpicWebHelper", "RiotClientServices", "RiotClientUx", "RiotClientUxRender"
    };

    private static readonly HashSet<string> AllowedDebloatOptions = new(StringComparer.OrdinalIgnoreCase)
    {
        "CopilotOff", "WidgetsOff", "TeamsChatOff", "ConsumerExperiencesOff", "SuggestedAppsOff", "TipsOff",
        "AdvertisingIdOff", "ActivityHistoryOff", "ClipboardSyncOff", "SpotlightOff", "EdgeStartupBoostOff",
        "TailoredExperiencesOff", "FeedbackPromptsOff", "SetupSuggestionsOff", "SearchHighlightsOff",
        "LockNotificationsOff", "AppLaunchTrackingOff", "LanguageTrackingOff", "SearchCloudOff", "DOSoloMode",
        "StoreAutoUpdatesOff", "OfficeTasksOff", "StickyKeysGuard", "USBPowerGuard", "GameBarBackgroundOff",
        "OneDriveStartupOff", "AudioDuckingOff", "FileExtensionsOn", "DriverUpdatesOff", "NoAutoRestart",
        "HibernationOff", "PrintSpoolerOff", "FaxOff", "RemoteRegistryOff", "RemoteAssistanceOff", "SMBv1Off",
        "XPSOff", "SandboxOff", "VirtualizationFeaturesOff",
        "WindowsAIOff", "LocationOff", "OnlineSpeechOff", "ExplorerAdsOff", "StartAccountPromptsOff",
        "FolderDiscoveryOff", "ClassicContextMenu", "ExplorerHomeGalleryOff", "CompatScanOff", "MapsUpdatesOff",
        "CompanionAppsOff", "NotificationPopupsOff", "StorageSenseOff", "WpbtOff", "DeviceInstallersOff",
        "ErrorReportingOff", "InsiderRetailOff", "SearchIndexingOff"
    };
    private static readonly HashSet<string> AllowedCleanupCategories = new(StringComparer.OrdinalIgnoreCase)
    { "userTemp", "windowsTemp", "directxCache", "gpuCaches", "crashReports", "thumbnails", "deliveryCache" };

    public WebMainWindow()
    {
        InitializeComponent();
        Browser.DefaultBackgroundColor = System.Drawing.Color.FromArgb(255, 13, 9, 24);
        WindowTitleBarService.Apply(this);
        _telemetryTimer.Tick += async (_, _) => await PushTelemetryAsync();
        _performanceSessionTimer.Tick += async (_, _) => await MonitorPerformanceSessionAsync();
        ApplyTimerResolutionState();
        // Keep the window invisible (DWM cloak) until the interface has drawn, so Windows never shows a
        // grey surface at launch. Unlike hiding the control, cloaking lets WebView2 start normally.
        SourceInitialized += (_, _) => SetCloaked(true);
        _uncloakTimer.Tick += (_, _) => SetCloaked(false);
        _uncloakTimer.Start();
        Loaded += async (_, _) => await InitialiseWebViewAsync();
        Closing += WebMainWindow_Closing;
        Closed += (_, _) => { _telemetryTimer.Stop(); _performanceSessionTimer.Stop(); };
        StateChanged += WebMainWindow_StateChanged;
    }

    private void TitleBar_MouseLeftButtonDown(object sender, System.Windows.Input.MouseButtonEventArgs e)
    {
        if (e.ChangedButton == System.Windows.Input.MouseButton.Left) DragMove();
    }

    private void Minimise_Click(object sender, RoutedEventArgs e) => WindowState = WindowState.Minimized;
    private void Close_Click(object sender, RoutedEventArgs e) => Close();

    private async void WebMainWindow_StateChanged(object? sender, EventArgs e)
    {
        if (Browser.CoreWebView2 == null) return;
        try
        {
            if (WindowState == WindowState.Minimized)
            {
                _telemetryTimer.Stop();
                await Browser.CoreWebView2.TrySuspendAsync();
            }
            else
            {
                Browser.CoreWebView2.Resume();
                if (_webReady) _telemetryTimer.Start();
            }
        }
        catch
        {
            // Runtime versions without suspend support continue normally.
        }
    }

    private async Task InitialiseWebViewAsync()
    {
        try
        {
            string webRoot = Path.Combine(AppContext.BaseDirectory, "Web");
            string entry = Path.Combine(webRoot, "index.html");
            if (!File.Exists(entry)) throw new FileNotFoundException("The Orbit Tune interface files are missing.", entry);

            string userData = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Orbit Tune", "WebView2");
            Directory.CreateDirectory(userData);
            // Paint the browser in the app's own dark colour from the first frame, so Windows never shows
            // the default grey WebView surface at launch. (Hiding the control instead stalls WebView2 start-up.)
            Environment.SetEnvironmentVariable("WEBVIEW2_DEFAULT_BACKGROUND_COLOR", "FF0D0918");
            Browser.DefaultBackgroundColor = System.Drawing.Color.FromArgb(255, 13, 9, 24);
            var environment = await CoreWebView2Environment.CreateAsync(userDataFolder: userData);
            await Browser.EnsureCoreWebView2Async(environment);
            Browser.CoreWebView2.Settings.AreDevToolsEnabled = false;
            Browser.CoreWebView2.Settings.AreDefaultContextMenusEnabled = false;
            Browser.CoreWebView2.Settings.IsStatusBarEnabled = false;
            Browser.CoreWebView2.Settings.IsZoomControlEnabled = false;
            Browser.CoreWebView2.Settings.AreBrowserAcceleratorKeysEnabled = false;
            Browser.CoreWebView2.SetVirtualHostNameToFolderMapping(
                "orbit.local", webRoot, CoreWebView2HostResourceAccessKind.DenyCors);
            Browser.CoreWebView2.NavigationStarting += (_, e) =>
            {
                if (!e.Uri.StartsWith("https://orbit.local/", StringComparison.OrdinalIgnoreCase)) e.Cancel = true;
            };
            Browser.CoreWebView2.WebMessageReceived += WebMessageReceived;
            Browser.CoreWebView2.NavigationCompleted += async (_, _) =>
            {
                // Give the page one more frame to paint before showing the window.
                await Task.Delay(60);
                SetCloaked(false);
                // The page holds its launch animation until the window can actually be seen.
                Post(new { type = "windowShown" });
            };
            Browser.Source = new Uri("https://orbit.local/index.html?rev=20261216-79");
        }
        catch
        {
            Browser.Visibility = Visibility.Collapsed;
            FallbackPanel.Visibility = Visibility.Visible;
            SetCloaked(false);
        }
    }

    private async void WebMessageReceived(object? sender, CoreWebView2WebMessageReceivedEventArgs e)
    {
        string id = "";
        try
        {
            using var document = JsonDocument.Parse(e.WebMessageAsJson);
            var root = document.RootElement;
            string type = GetString(root, "type");
            id = GetString(root, "id");

            switch (type)
            {
                case "ready":
                    _webReady = true;
                    // Read the PC details off the window's own thread, and leave the heavier checks
                    // until the launch animation has finished, so it stays smooth.
                    var snapshot = await Task.Run(ReadSystemSnapshot);
                    Post(new { type = "system", payload = snapshot });
                    await Task.Delay(2600);
                    _ = Task.Run(TaskbarBatteryService.RefreshAfterUpdate);
                    await PushNetworkStateAsync();
                    await PushTelemetryAsync();
                    await PushNvidiaStateAsync();
                    _telemetryTimer.Start();
                    _performanceSessionTimer.Start();
                    await MonitorPerformanceSessionAsync();
                    break;
                case "action":
                    await RunAllowedActionAsync(id, GetString(root, "function"));
                    break;
                case "native":
                    await RunNativeActionAsync(id, GetString(root, "action"), root);
                    break;
            }
        }
        catch (Exception ex)
        {
            Post(new { type = "result", id, ok = false, message = ex.Message });
        }
    }

    private async Task RunAllowedActionAsync(string id, string function)
    {
        if (!AllowedFunctions.Contains(function))
        {
            Post(new { type = "result", id, ok = false, message = "That command is not authorised by this Orbit Tune build." });
            return;
        }

        Post(new { type = "busy", id, value = true });
        IReadOnlyList<ProtectedRegistryValue> textRenderingBefore = CaptureProtectedTextRenderingState();
        string result;
        string? textProtectionMessage = null;
        try
        {
            result = await _runner.RunFunctionAsync("ALL", function);
        }
        finally
        {
            textProtectionMessage = RestoreProtectedTextRenderingState(textRenderingBefore, function);
        }
        if (textProtectionMessage != null)
            result = $"{result.TrimEnd()}\n\n{textProtectionMessage}";
        bool ok = textProtectionMessage == null && IsSuccessfulResult(result);
        // Switching a toggle off when Orbit has no saved change for it (for example the
        // backup was already restored, or the change came from an older build) is not a
        // failure: there is nothing to undo. Clear the toggle instead of leaving it stuck on.
        if (!ok && textProtectionMessage == null && ManagedRestoreKeys.ContainsKey(function) && IsNothingToRestoreResult(result))
        {
            ok = true;
            result = $"Nothing to restore - Orbit Tune has no saved change for this setting, so Windows was left as it is. ({CleanResult(result).Trim()})";
        }
        if (ok) UpdateManagedState(function);
        if (ok && (function.Equals("Apply-GuiFortniteConfig", StringComparison.OrdinalIgnoreCase) ||
                   function.Equals("Apply-GuiValorantConfig", StringComparison.OrdinalIgnoreCase)) &&
            result.Contains("Windowed optimisations: turned on", StringComparison.OrdinalIgnoreCase))
            UpdateManagedState("Enable-WindowedOptimizations");
        if (ok) ApplyTimerResolutionState();
        if (ok && (function.Equals("Enable-GuiPerformanceMode", StringComparison.OrdinalIgnoreCase) ||
                   function.Equals("Restore-GuiPerformanceMode", StringComparison.OrdinalIgnoreCase)))
            await MonitorPerformanceSessionAsync();
        Post(new { type = "busy", id, value = false });
        Post(new { type = "result", id, ok, message = CleanResult(result), function });
        Post(new { type = "state", performanceMode = PerformanceModeEnabled(), performanceSessionActive = PerformanceSessionEnabled(), managed = ReadManagedStates() });
        if (function.Contains("Wifi", StringComparison.OrdinalIgnoreCase) || function.Contains("NetworkPack", StringComparison.OrdinalIgnoreCase))
            await PushNetworkStateAsync();
    }

    private async Task RunNativeActionAsync(string id, string action, JsonElement message)
    {
        switch (action)
        {
            case "analyse":
                await RunAllowedActionAsync(id, "Get-GuiGamingAnalysis");
                break;
            case "nvidiaOpen":
                if (!TryOpenNvidiaApp())
                    Post(new { type = "result", id, ok = false, message = "NVIDIA App was not found in its standard install folder." });
                else Post(new { type = "result", id, ok = true, message = "Opened NVIDIA App." });
                return;
            case "nvidiaScan":
                await PushNvidiaStateAsync(id);
                return;
            case "nvidiaProfileSet":
                bool nvidiaProfileEnabled = GetBool(message, "enabled");
                Post(new { type = "busy", id, value = true });
                string nvidiaProfileJson = await _runner.RunScriptAsync(
                    $"Set-GuiNvidiaGamingProfileState -Enabled ${nvidiaProfileEnabled.ToString().ToLowerInvariant()}", 120);
                Post(new { type = "busy", id, value = false });
                PostNvidiaStateJson(nvidiaProfileJson, id, true);
                return;
            case "nvidiaSet":
                string nvidiaSetting = GetString(message, "setting");
                bool nvidiaEnabled = GetBool(message, "enabled");
                if (!NvidiaSettingIds.Contains(nvidiaSetting))
                {
                    Post(new { type = "result", id, ok = false, message = "That NVIDIA control is not supported by this build." });
                    return;
                }
                Post(new { type = "busy", id, value = true });
                string nvidiaJson = await _runner.RunScriptAsync(
                    $"Set-GuiNvidiaControlState -Setting '{nvidiaSetting.Replace("'", "''")}' -Enabled ${nvidiaEnabled.ToString().ToLowerInvariant()}", 90);
                Post(new { type = "busy", id, value = false });
                PostNvidiaStateJson(nvidiaJson, id, true);
                return;
            case "maxRefresh":
                var refresh = DisplayRefreshRateService.ApplyMaximumForPrimaryDisplay();
                string refreshMessage = refresh.Success
                    ? refresh.Changed
                        ? $"Refresh rate changed from {refresh.PreviousHz} Hz to {refresh.CurrentHz} Hz at {refresh.Width} × {refresh.Height}."
                        : $"The primary display is already using its maximum supported refresh rate ({refresh.CurrentHz} Hz)."
                    : refresh.Error;
                if (refresh.Success)
                {
                    Directory.CreateDirectory(ManagedStateDirectory);
                    File.WriteAllText(ManagedStatePath("maxRefresh"), refresh.Changed ? "changed" : "already-maximum");
                }
                Post(new { type = "result", id, ok = refresh.Success, message = refreshMessage });
                Post(new { type = "state", performanceMode = PerformanceModeEnabled(), managed = ReadManagedStates() });
                return;
            case "restoreRefresh":
                var restoredRefresh = DisplayRefreshRateService.RestorePreviousForPrimaryDisplay();
                bool wasAlreadyMaximum = File.Exists(ManagedStatePath("maxRefresh")) &&
                    string.Equals(File.ReadAllText(ManagedStatePath("maxRefresh")).Trim(), "already-maximum", StringComparison.OrdinalIgnoreCase);
                bool restoreSucceeded = restoredRefresh.Success || wasAlreadyMaximum;
                if (restoreSucceeded) File.Delete(ManagedStatePath("maxRefresh"));
                string restoreMessage = restoredRefresh.Success
                    ? $"Refresh rate restored to {restoredRefresh.CurrentHz} Hz."
                    : wasAlreadyMaximum
                        ? "Maximum refresh rate was already active before Orbit Tune, so no display change was needed."
                        : restoredRefresh.Error;
                Post(new { type = "result", id, ok = restoreSucceeded, message = restoreMessage });
                Post(new { type = "state", performanceMode = PerformanceModeEnabled(), managed = ReadManagedStates() });
                return;
            case "autoruns":
                new ToolsWindow(_runner, 0) { Owner = this }.ShowDialog();
                break;
            case "storageHealth":
                new ToolsWindow(_runner, 1) { Owner = this }.ShowDialog();
                break;
            case "internetAdapter":
                string adapterJson = await _runner.RunScriptAsync("Get-SlxdeNetworkLabAdapter", 30);
                try
                {
                    using var adapterDoc = JsonDocument.Parse(adapterJson);
                    var root = adapterDoc.RootElement;
                    Post(new { type = "internetAdapter", ok = true, name = GetString(root, "Name"), speed = GetString(root, "LinkSpeed") });
                }
                catch { Post(new { type = "internetAdapter", ok = false }); }
                return;
            case "internetTestRun":
                // Only a host name or IP address is accepted as the ping target.
                string target = GetString(message, "target").Trim();
                if (target.Length == 0) target = "1.1.1.1";
                if (target.Length > 253 || !System.Text.RegularExpressions.Regex.IsMatch(target, "^[A-Za-z0-9.:-]+$"))
                {
                    Post(new { type = "internetResult", ok = false, message = "Enter a server name or IP address, like 1.1.1.1." });
                    return;
                }
                int samples = message.TryGetProperty("samples", out var samplesValue) && samplesValue.TryGetInt32(out int parsedSamples) && parsedSamples is 10 or 20 or 40 ? parsedSamples : 20;
                if (_internetTestRunning) return;
                _internetTestRunning = true;
                try
                {
                    var r = await _networkLab.RunAsync(target, samples, "Internet test");
                    Post(new { type = "internetResult", ok = true, idle = r.IdlePingMs, loaded = r.LoadedPingMs, jitter = r.JitterMs, loss = r.PacketLossPercent, lost = r.LostPingCount, attempts = r.PingAttempts, download = r.ThroughputMbps, bloat = r.BufferbloatMs, bloatGrade = r.BufferbloatGrade, grade = r.Grade });
                }
                catch (Exception ex) { Post(new { type = "internetResult", ok = false, message = ex.Message }); }
                finally { _internetTestRunning = false; }
                return;
            case "gameManager":
                var games = await GameExecutableFinder.FindAsync();
                var manager = new GameProfileWindow { Owner = this };
                manager.SetGames(games);
                manager.ShowDialog();
                break;
            case "qos":
                var qosGames = await GameExecutableFinder.FindAsync();
                var qos = new QosProfileWindow(_runner) { Owner = this };
                qos.SetGames(qosGames);
                qos.ShowDialog();
                break;
            case "installedApps":
                new InstalledAppsWindow { Owner = this }.ShowDialog();
                break;
            case "debloatApply":
                var selected = GetStringArray(message, "options");
                if (selected.Count == 0 || selected.Any(option => !AllowedDebloatOptions.Contains(option)))
                {
                    Post(new { type = "result", id, ok = false, message = "Choose at least one recognised Debloat option." });
                    return;
                }
                Post(new { type = "busy", id, value = true });
                var (debloatResult, debloatProtected) = await RunProtectedScriptAsync(
                    // Options are validated against AllowedDebloatOptions above; quoting is defensive.
                    // Optional Windows features can take several minutes to change, hence the long timeout.
                    "Invoke-OrbitDebloat -Options @(" + string.Join(", ", selected.Select(option => "'" + option.Replace("'", "''") + "'")) + ")", 900, "Debloat apply");
                bool debloatOk = !debloatProtected && !debloatResult.StartsWith("ERROR:", StringComparison.OrdinalIgnoreCase) && !debloatResult.StartsWith("Failed", StringComparison.OrdinalIgnoreCase);
                Post(new { type = "busy", id, value = false });
                Post(new { type = "result", id, ok = debloatOk, message = CleanResult(debloatResult) });
                return;
            case "debloatRestore":
                Post(new { type = "busy", id, value = true });
                var (restoreResult, restoreProtected) = await RunProtectedScriptAsync("Restore-OrbitDebloat", 900, "Debloat restore");
                bool restoreOk = !restoreProtected && !restoreResult.StartsWith("ERROR:", StringComparison.OrdinalIgnoreCase) && !restoreResult.StartsWith("Failed", StringComparison.OrdinalIgnoreCase);
                Post(new { type = "busy", id, value = false });
                Post(new { type = "result", id, ok = restoreOk, message = CleanResult(restoreResult) });
                return;
            case "cleanupScan":
                Post(new { type = "busy", id, value = true });
                var cleanupScan = await PushCleanupStateAsync();
                Post(new { type = "busy", id, value = false });
                // A successful scan already updates the cleaner summary and rows in place.
                // Only interrupt the user if the scan failed.
                if (!cleanupScan.Ok)
                    Post(new { type = "result", id, ok = false, message = cleanupScan.Message });
                return;
            case "cleanupRun":
                var categories = GetStringArray(message, "categories");
                if (categories.Count == 0 || categories.Any(x => !AllowedCleanupCategories.Contains(x)))
                {
                    Post(new { type = "result", id, ok = false, message = "Choose at least one recognised cleaner category." });
                    return;
                }
                string quotedCategories = string.Join(",", categories.Select(x => $"'{x}'"));
                Post(new { type = "busy", id, value = true });
                var (cleanupResult, cleanupProtected) = await RunProtectedScriptAsync($"Invoke-GuiCleanupSelected -Categories @({quotedCategories})", 120, "Cleanup");
                bool cleanupOk = !cleanupProtected && IsSuccessfulResult(cleanupResult);
                Post(new { type = "busy", id, value = false });
                Post(new { type = "result", id, ok = cleanupOk, message = CleanResult(cleanupResult) });
                if (cleanupOk) await PushCleanupStateAsync();
                return;
            case "taskbarBatteryOn":
            case "taskbarBatteryOff":
            {
                bool turnOn = action == "taskbarBatteryOn";
                if (turnOn && !TaskbarBatteryService.IsReaderInstalled())
                {
                    Process.Start(new ProcessStartInfo(BatteryAppUrl) { UseShellExecute = true });
                    Post(new { type = "result", id, ok = false, message = "This needs BatteryHub, a free app by krisgfx that reads your devices. Its download page has opened. Install it, then switch this on again." });
                    return;
                }
                Post(new { type = "busy", id, value = true });
                var battery = await Task.Run(() => turnOn ? TaskbarBatteryService.Enable() : TaskbarBatteryService.Disable());
                Post(new { type = "busy", id, value = false });
                Post(new { type = "result", id, ok = battery.Ok, message = battery.Message });
                Post(new { type = "system", payload = ReadSystemSnapshot() });
                return;
            }
            case "updates":
                Process.Start(new ProcessStartInfo("https://github.com/7SLXDE/Slxde-Gaming-Optimizer/releases/latest") { UseShellExecute = true });
                break;
            case "autostartOn":
            case "autostartOff":
            {
                bool enable = action == "autostartOn";
                bool changed = SetAutostart(enable);
                Post(new { type = "result", id, ok = changed, message = changed
                    ? (enable ? "Orbit Tune will start when you sign in to Windows, so Orbit Game Mode is ready for your games." : "Orbit Tune will no longer start with Windows.")
                    : "Windows did not accept the start-up change. Try again from an administrator account." });
                if (changed) Post(new { type = "system", payload = ReadSystemSnapshot() });
                return;
            }
            case "log":
                string logDir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Orbit Tune", "Logs");
                Directory.CreateDirectory(logDir);
                Process.Start(new ProcessStartInfo(logDir) { UseShellExecute = true });
                break;
            default:
                Post(new { type = "result", id, ok = false, message = "Unknown native action." });
                return;
        }

        Post(new { type = "result", id, ok = true, message = "Opened." });
    }

    private async Task PushTelemetryAsync()
    {
        if (!_webReady || _sampleBusy) return;
        _sampleBusy = true;
        try
        {
            var sample = await Task.Run(ReadTelemetry);
            Post(new { type = "telemetry", payload = sample });
        }
        finally { _sampleBusy = false; }
    }

    private async Task PushNetworkStateAsync()
    {
        string json = await _runner.RunFunctionAsync("ALL", "Get-GuiActiveConnectionStateJson");
        try
        {
            using var document = JsonDocument.Parse(json);
            Post(new { type = "networkState", payload = document.RootElement.Clone() });
        }
        catch
        {
            Post(new { type = "networkState", payload = new { available = false, isWifi = false, adapter = "", description = CleanResult(json) } });
        }
    }

    private async Task MonitorPerformanceSessionAsync()
    {
        if (_performanceSessionBusy) return;
        _performanceSessionBusy = true;
        try
        {
            bool modeEnabled = PerformanceModeEnabled();
            bool gameRunning = await Task.Run(() => CountActiveGames() > 0);
            bool sessionActive = PerformanceSessionEnabled();
            if (modeEnabled && gameRunning && !sessionActive)
                await _runner.RunFunctionAsync("ALL", "Start-GuiPerformanceSession");
            else if ((!modeEnabled || !gameRunning) && sessionActive)
                await _runner.RunFunctionAsync("ALL", "Restore-GuiPerformanceSession");

            if (_webReady) Post(new { type = "sessionState", active = PerformanceSessionEnabled() });
        }
        finally { _performanceSessionBusy = false; }
    }

    private async void WebMainWindow_Closing(object? sender, CancelEventArgs e)
    {
        if (_allowClose || !PerformanceSessionEnabled()) return;
        e.Cancel = true;
        _performanceSessionTimer.Stop();

        for (int attempt = 0; _performanceSessionBusy && attempt < 100; attempt++) await Task.Delay(100);
        _performanceSessionBusy = true;
        try
        {
            if (PerformanceSessionEnabled()) await _runner.RunFunctionAsync("ALL", "Restore-GuiPerformanceSession");
        }
        finally { _performanceSessionBusy = false; }

        _allowClose = true;
        Close();
    }

    private static readonly HashSet<string> NvidiaSettingIds = new(StringComparer.OrdinalIgnoreCase)
    {
        "power-management", "refresh-rate", "texture-quality", "shader-cache", "shader-cache-size",
        "fps-limiter", "vsync", "anisotropic-sample", "trilinear-optimisation"
    };

    private async Task PushNvidiaStateAsync(string id = "")
    {
        string json = await _runner.RunFunctionAsync("ALL", "Get-GuiNvidiaControlStateJson");
        PostNvidiaStateJson(json, id, id.Length > 0);
    }

    private void PostNvidiaStateJson(string json, string id, bool postResult)
    {
        try
        {
            using var document = JsonDocument.Parse(json);
            var payload = document.RootElement.Clone();
            bool ok = payload.TryGetProperty("success", out var success) && success.ValueKind == JsonValueKind.True;
            string message = payload.TryGetProperty("message", out var detail) ? detail.GetString() ?? "NVIDIA driver controls processed." : "NVIDIA driver controls processed.";
            Post(new { type = "nvidiaState", payload });
            if (postResult) Post(new { type = "result", id, ok, message });
        }
        catch
        {
            string message = CleanResult(json);
            Post(new { type = "nvidiaState", payload = new { success = false, available = false, gpu = "NVIDIA GPU", items = Array.Empty<object>(), message } });
            if (postResult) Post(new { type = "result", id, ok = false, message });
        }
    }

    private static bool TryOpenNvidiaApp()
    {
        string programFiles = Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles);
        string[] candidates =
        {
            Path.Combine(programFiles, "NVIDIA Corporation", "NVIDIA app", "CEF", "NVIDIA app.exe"),
            Path.Combine(programFiles, "NVIDIA Corporation", "NVIDIA App", "CEF", "NVIDIA App.exe")
        };
        foreach (string path in candidates.Distinct(StringComparer.OrdinalIgnoreCase))
        {
            if (!File.Exists(path)) continue;
            try { Process.Start(new ProcessStartInfo(path) { UseShellExecute = true }); return true; }
            catch { }
        }
        return false;
    }

    private async Task<(bool Ok, string Message)> PushCleanupStateAsync()
    {
        string json = await _runner.RunFunctionAsync("ALL", "Get-GuiCleanupScanJson");
        try
        {
            using var document = JsonDocument.Parse(json);
            Post(new { type = "cleanupState", payload = document.RootElement.Clone() });
            return (true, "Cleaner scan finished.");
        }
        catch { return (false, CleanResult(json)); }
    }

    // Start with Windows: a logon task with highest privileges (a Run key cannot start an app that needs administrator rights).
    private const string AutostartTaskName = "Orbit Tune";

    private static int RunSchtasks(string arguments)
    {
        try
        {
            using var process = Process.Start(new ProcessStartInfo("schtasks.exe", arguments)
            {
                CreateNoWindow = true, UseShellExecute = false, RedirectStandardOutput = true, RedirectStandardError = true
            });
            if (process == null) return -1;
            process.StandardOutput.ReadToEnd();
            process.StandardError.ReadToEnd();
            process.WaitForExit(10000);
            return process.HasExited ? process.ExitCode : -1;
        }
        catch { return -1; }
    }

    private static bool AutostartEnabled() => RunSchtasks($"/Query /TN \"{AutostartTaskName}\"") == 0;

    private static bool SetAutostart(bool enable)
    {
        if (!enable) return !AutostartEnabled() || RunSchtasks($"/Delete /TN \"{AutostartTaskName}\" /F") == 0;
        string exe = Environment.ProcessPath ?? Path.Combine(AppContext.BaseDirectory, "OrbitTune.exe");
        return RunSchtasks($"/Create /TN \"{AutostartTaskName}\" /TR \"\\\"{exe}\\\"\" /SC ONLOGON /RL HIGHEST /F") == 0;
    }

    private static object ReadSystemSnapshot()
    {
        string cpu = ReadWmiValue("Win32_Processor", "Name", "Unknown CPU");
        string gpu = ReadGpuName();
        string windows = $"Windows {Environment.OSVersion.Version.Build}";
        try
        {
            using var key = Registry.LocalMachine.OpenSubKey(@"SOFTWARE\Microsoft\Windows NT\CurrentVersion");
            string product = key?.GetValue("ProductName")?.ToString() ?? "Windows";
            string display = key?.GetValue("DisplayVersion")?.ToString() ?? string.Empty;
            string buildText = key?.GetValue("CurrentBuildNumber")?.ToString() ?? Environment.OSVersion.Version.Build.ToString();
            if (int.TryParse(buildText, out int build) && build >= 22000)
                product = product.Replace("Windows 10", "Windows 11", StringComparison.OrdinalIgnoreCase);
            windows = $"{product} {display}".Trim();
        }
        catch { }

        double ramGb = 0;
        try
        {
            using var searcher = new ManagementObjectSearcher("SELECT TotalVisibleMemorySize FROM Win32_OperatingSystem");
            ramGb = searcher.Get().Cast<ManagementObject>().Select(x => Convert.ToDouble(x["TotalVisibleMemorySize"] ?? 0d)).FirstOrDefault() / 1024d / 1024d;
        }
        catch { }

        return new
        {
            cpu = CleanHardwareName(cpu), gpu = CleanHardwareName(gpu), memory = $"{Math.Max(1, Math.Round(ramGb)):0} GB", windows,
            version = Assembly.GetExecutingAssembly().GetName().Version?.ToString() ?? "0.23.3.83",
            administrator = new WindowsPrincipal(WindowsIdentity.GetCurrent()).IsInRole(WindowsBuiltInRole.Administrator),
            performanceMode = PerformanceModeEnabled(), performanceSessionActive = PerformanceSessionEnabled(), backupCount = BackupCount(), managed = ReadManagedStates(), antiCheats = DetectAntiCheats(), autostart = AutostartEnabled()
        };
    }

    private static string[] DetectAntiCheats()
    {
        var detected = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        var serviceNames = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase)
        {
            ["vgc"] = "Riot Vanguard", ["vgk"] = "Riot Vanguard", ["FACEIT"] = "FACEIT Anti-cheat",
            ["EasyAntiCheat"] = "Easy Anti-Cheat", ["EasyAntiCheat_EOS"] = "Easy Anti-Cheat",
            ["BEService"] = "BattlEye", ["BEDaisy"] = "BattlEye", ["EAAntiCheatService"] = "EA Javelin AntiCheat",
            ["EQU8"] = "EQU8", ["xhunter1"] = "XIGNCODE3", ["npggsvc"] = "nProtect GameGuard", ["ACE-BASE"] = "Anti-Cheat Expert"
        };
        try
        {
            using var services = Registry.LocalMachine.OpenSubKey(@"SYSTEM\CurrentControlSet\Services");
            if (services != null)
                foreach (string name in services.GetSubKeyNames())
                    if (serviceNames.TryGetValue(name, out string? label)) detected.Add(label);
        }
        catch { }

        string[] uninstallRoots =
        {
            @"SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall",
            @"SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall"
        };
        foreach (string root in uninstallRoots)
        {
            try
            {
                using var uninstall = Registry.LocalMachine.OpenSubKey(root);
                if (uninstall == null) continue;
                foreach (string subKeyName in uninstall.GetSubKeyNames())
                {
                    using var item = uninstall.OpenSubKey(subKeyName);
                    string displayName = item?.GetValue("DisplayName")?.ToString() ?? string.Empty;
                    if (displayName.Contains("FACEIT", StringComparison.OrdinalIgnoreCase)) detected.Add("FACEIT Anti-cheat");
                    if (displayName.Contains("Riot Vanguard", StringComparison.OrdinalIgnoreCase)) detected.Add("Riot Vanguard");
                    if (displayName.Contains("Easy Anti-Cheat", StringComparison.OrdinalIgnoreCase)) detected.Add("Easy Anti-Cheat");
                    if (displayName.Contains("BattlEye", StringComparison.OrdinalIgnoreCase)) detected.Add("BattlEye");
                    if (displayName.Contains("EA anticheat", StringComparison.OrdinalIgnoreCase) || displayName.Contains("EA Javelin", StringComparison.OrdinalIgnoreCase)) detected.Add("EA Javelin AntiCheat");
                    if (displayName.Contains("Call of Duty", StringComparison.OrdinalIgnoreCase) || displayName.Contains("Warzone", StringComparison.OrdinalIgnoreCase)) detected.Add("RICOCHET-supported Call of Duty");
                }
            }
            catch { }
        }
        return detected.OrderBy(x => x, StringComparer.OrdinalIgnoreCase).ToArray();
    }

    private static object ReadTelemetry()
    {
        double cpu = ReadCpuUsage();
        double gpu = ReadCounter("SELECT UtilizationPercentage, Name FROM Win32_PerfFormattedData_GPUPerformanceCounters_GPUEngine", "UtilizationPercentage", true);
        double memory = 0;
        try
        {
            using var searcher = new ManagementObjectSearcher("SELECT TotalVisibleMemorySize, FreePhysicalMemory FROM Win32_OperatingSystem");
            var item = searcher.Get().Cast<ManagementObject>().FirstOrDefault();
            double total = Convert.ToDouble(item?["TotalVisibleMemorySize"] ?? 0d);
            double free = Convert.ToDouble(item?["FreePhysicalMemory"] ?? 0d);
            memory = total > 0 ? (total - free) / total * 100 : 0;
        }
        catch { }

        int activeGames = CountActiveGames();

        return new { cpu = Clamp(cpu), gpu = Clamp(gpu), memory = Clamp(memory), activeGames, performanceMode = PerformanceModeEnabled(), performanceSessionActive = PerformanceSessionEnabled() };
    }

    private static int CountActiveGames()
    {
        int activeGames = 0;
        foreach (var process in Process.GetProcesses())
        {
            try
            {
                if (KnownGameProcesses.Contains(process.ProcessName)) { activeGames++; continue; }
                if (ExcludedGameProcesses.Contains(process.ProcessName)) continue;
                if (process.MainWindowHandle == IntPtr.Zero) continue;
                string path = process.MainModule?.FileName ?? string.Empty;
                if (path.Contains("\\steamapps\\common\\", StringComparison.OrdinalIgnoreCase) ||
                    path.Contains("\\Epic Games\\", StringComparison.OrdinalIgnoreCase) ||
                    path.Contains("\\Riot Games\\", StringComparison.OrdinalIgnoreCase)) activeGames++;
            }
            catch { }
            finally { process.Dispose(); }
        }

        return activeGames;
    }

    private static double ReadCounter(string query, string property, bool gpu)
    {
        try
        {
            using var searcher = new ManagementObjectSearcher(query);
            var values = searcher.Get().Cast<ManagementObject>();
            if (gpu) values = values.Where(x => x["Name"]?.ToString()?.Contains("engtype_3D", StringComparison.OrdinalIgnoreCase) == true);
            return values.Sum(x => Convert.ToDouble(x[property] ?? 0d));
        }
        catch { return 0; }
    }

    private static double ReadCpuUsage()
    {
        lock (CpuSampleLock)
        {
            if (!GetSystemTimes(out FileTime idle, out FileTime kernel, out FileTime user)) return 0;
            ulong idleNow = ToUInt64(idle), kernelNow = ToUInt64(kernel), userNow = ToUInt64(user);
            if (_lastCpuKernel == 0 && _lastCpuUser == 0)
            {
                _lastCpuIdle = idleNow; _lastCpuKernel = kernelNow; _lastCpuUser = userNow;
                return 0;
            }
            ulong idleDelta = idleNow - _lastCpuIdle;
            ulong totalDelta = (kernelNow - _lastCpuKernel) + (userNow - _lastCpuUser);
            _lastCpuIdle = idleNow; _lastCpuKernel = kernelNow; _lastCpuUser = userNow;
            return totalDelta == 0 ? 0 : (totalDelta - Math.Min(idleDelta, totalDelta)) * 100d / totalDelta;
        }
    }

    private static ulong ToUInt64(FileTime value) => ((ulong)value.High << 32) | value.Low;

    [DllImport("kernel32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool GetSystemTimes(out FileTime idleTime, out FileTime kernelTime, out FileTime userTime);

    [StructLayout(LayoutKind.Sequential)]
    private struct FileTime { public uint Low; public uint High; }

    private static string ReadWmiValue(string type, string property, string fallback)
    {
        try
        {
            using var searcher = new ManagementObjectSearcher($"SELECT {property} FROM {type}");
            return searcher.Get().Cast<ManagementObject>().Select(x => x[property]?.ToString()).FirstOrDefault(x => !string.IsNullOrWhiteSpace(x)) ?? fallback;
        }
        catch { return fallback; }
    }

    // Many laptops list the built-in Intel or AMD graphics first, so prefer the gaming card.
    private static string ReadGpuName()
    {
        try
        {
            using var searcher = new ManagementObjectSearcher("SELECT Name FROM Win32_VideoController");
            return searcher.Get().Cast<ManagementObject>().Select(x => x["Name"]?.ToString() ?? "").Where(x => x.Trim().Length > 0)
                .OrderBy(x => System.Text.RegularExpressions.Regex.IsMatch(x, "NVIDIA|GeForce", System.Text.RegularExpressions.RegexOptions.IgnoreCase) ? 0
                    : System.Text.RegularExpressions.Regex.IsMatch(x, @"Radeon.*\bRX\b|\bArc\b.*\d", System.Text.RegularExpressions.RegexOptions.IgnoreCase) ? 1 : 2)
                .FirstOrDefault() ?? "Unknown GPU";
        }
        catch { return "Unknown GPU"; }
    }

    private static string CleanHardwareName(string value) => value.Replace("(R)", "", StringComparison.OrdinalIgnoreCase)
        .Replace("(TM)", "", StringComparison.OrdinalIgnoreCase).Replace("  ", " ").Trim();
    private static double Clamp(double value) => Math.Round(Math.Clamp(value, 0, 100), 1);
    private static bool PerformanceModeEnabled()
    {
        string backup = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData), "Orbit Tune", "performance-mode-backup.json");
        if (!File.Exists(backup)) return false;

        // A backup can survive an interrupted restore or a manual settings change. Only
        // advertise Performance Mode as active while its complete applied state remains.
        return ReadRegistryDword(Registry.CurrentUser, @"Software\Microsoft\GameBar", "AutoGameModeEnabled") == 1 &&
               ReadRegistryDword(Registry.CurrentUser, @"System\GameConfigStore", "GameDVR_Enabled") == 0 &&
               ReadRegistryDword(Registry.CurrentUser, @"Software\Microsoft\Windows\CurrentVersion\GameDVR", "AppCaptureEnabled") == 0 &&
               ReadRegistryDword(Registry.CurrentUser, @"Software\Microsoft\GameBar", "UseNexusForGameBarEnabled") == 0;
    }
    private static bool PerformanceSessionEnabled()
    {
        string backup = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData), "Orbit Tune", "performance-session-backup.json");
        return File.Exists(backup);
    }
    private static int BackupCount()
    {
        try
        {
            string path = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData), "Orbit Tune", "Backups");
            return Directory.Exists(path) ? Directory.EnumerateFileSystemEntries(path).Count() : 0;
        }
        catch { return 0; }
    }
    private static string ManagedStateDirectory => Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData), "Orbit Tune", "ManagedStates");

    private static string ManagedStatePath(string key) => Path.Combine(ManagedStateDirectory, $"{key}.applied");

    private static object ReadManagedStates()
    {
        var states = new Dictionary<string, bool>(StringComparer.OrdinalIgnoreCase);
        foreach (string key in ManagedApplyKeys.Values.Distinct(StringComparer.OrdinalIgnoreCase))
            states[key] = File.Exists(ManagedStatePath(key));
        states["maxRefresh"] = File.Exists(ManagedStatePath("maxRefresh"));
        states["taskbarBattery"] = TaskbarBatteryService.IsEnabled();
        return states;
    }

    [System.Runtime.InteropServices.DllImport("dwmapi.dll")]
    private static extern int DwmSetWindowAttribute(IntPtr hwnd, int attribute, ref int value, int size);
    // Safety net: never stay invisible for more than a few seconds, even if the page fails to load.
    private readonly System.Windows.Threading.DispatcherTimer _uncloakTimer = new() { Interval = TimeSpan.FromSeconds(6) };
    private bool _cloaked;

    private void SetCloaked(bool cloak)
    {
        if (!cloak) _uncloakTimer.Stop();
        if (cloak == _cloaked) return;
        try
        {
            IntPtr hwnd = new System.Windows.Interop.WindowInteropHelper(this).Handle;
            if (hwnd == IntPtr.Zero) return;
            int value = cloak ? 1 : 0;
            DwmSetWindowAttribute(hwnd, 13 /* DWMWA_CLOAK */, ref value, sizeof(int));
            _cloaked = cloak;
        }
        catch
        {
            _cloaked = false;
        }
    }

    [System.Runtime.InteropServices.DllImport("ntdll.dll")]
    private static extern int NtSetTimerResolution(uint desiredResolution, bool setResolution, out uint currentResolution);
    private static bool _timerHeld;

    // Holds a 0.5 ms system timer while the "High-resolution timer" toggle is on and Orbit Tune is open.
    private static void ApplyTimerResolutionState()
    {
        try
        {
            bool wanted = File.Exists(ManagedStatePath("timerResolution"));
            if (wanted == _timerHeld) return;
            NtSetTimerResolution(5000, wanted, out _);
            _timerHeld = wanted;
        }
        catch
        {
            // Not fatal: the toggle's registry part still applies.
        }
    }

    private static void UpdateManagedState(string function)
    {
        try
        {
            if (ManagedApplyKeys.TryGetValue(function, out string? applyKey))
            {
                Directory.CreateDirectory(ManagedStateDirectory);
                if (applyKey == "balancedPlan") File.Delete(ManagedStatePath("orbitPowerPlan"));
                if (applyKey == "orbitPowerPlan") File.Delete(ManagedStatePath("balancedPlan"));
                File.WriteAllText(ManagedStatePath(applyKey), DateTimeOffset.UtcNow.ToString("O"));
                return;
            }
            if (function.Equals("Restore-GuiPowerPlanSelection", StringComparison.OrdinalIgnoreCase))
            {
                File.Delete(ManagedStatePath("balancedPlan"));
                File.Delete(ManagedStatePath("orbitPowerPlan"));
            }
            else if (ManagedRestoreKeys.TryGetValue(function, out string? restoreKey))
                File.Delete(ManagedStatePath(restoreKey));
            if (function.Equals("Restore-GuiWindowsDefaults", StringComparison.OrdinalIgnoreCase))
            {
                foreach (string key in new[] { "gameMode", "gameDvr", "windowedOptimisations", "fastStartup", "powerThrottling", "diagTrack", "transparencyEffects", "taskbarAnimations", "minimiseAnimations", "aeroPeek", "hags", "backgroundApps", "driverUpdates", "noAutoRestart", "usbPowerSaving", "driveSleep", "pciePowerSaving", "mouseAcceleration", "inputResponsiveness", "mmcssNetworkThrottle", "mmcssResponsiveness" })
                    File.Delete(ManagedStatePath(key));
            }
        }
        catch { }
    }

    private static bool IsNothingToRestoreResult(string result)
    {
        string value = CleanResult(result);
        return System.Text.RegularExpressions.Regex.IsMatch(value, @"\bno\b[^.]{0,60}\b(backup|saved)\b", System.Text.RegularExpressions.RegexOptions.IgnoreCase)
            || value.Contains("power-plan change is active", StringComparison.OrdinalIgnoreCase);
    }

    private static bool IsSuccessfulResult(string result)
    {
        string value = result.Trim();
        if (value.Length == 0 || value.StartsWith("ERROR:", StringComparison.OrdinalIgnoreCase) || value.StartsWith("Failed", StringComparison.OrdinalIgnoreCase)) return false;
        if (value.StartsWith("No ", StringComparison.OrdinalIgnoreCase) || value.StartsWith("Close ", StringComparison.OrdinalIgnoreCase)) return false;
        if (value.Contains("not found", StringComparison.OrdinalIgnoreCase) || value.Contains("could not", StringComparison.OrdinalIgnoreCase) || value.Contains("try again", StringComparison.OrdinalIgnoreCase)) return false;
        if (value.Contains("Nothing was changed", StringComparison.OrdinalIgnoreCase) || value.Contains("no recognised", StringComparison.OrdinalIgnoreCase)) return false;
        return true;
    }

    private async Task<(string Result, bool ProtectedChanged)> RunProtectedScriptAsync(string script, int timeoutSeconds, string action)
    {
        IReadOnlyList<ProtectedRegistryValue> before = CaptureProtectedTextRenderingState();
        string result;
        string? protectionMessage;
        try { result = await _runner.RunScriptAsync(script, timeoutSeconds); }
        finally { protectionMessage = RestoreProtectedTextRenderingState(before, action); }
        return protectionMessage == null
            ? (result, false)
            : ($"{result.TrimEnd()}\n\n{protectionMessage}", true);
    }

    // Orbit controls must never alter Windows font smoothing, ClearType contrast,
    // DPI or text scaling. Keeping this guard in the native shell protects those
    // values even if a future PowerShell control accidentally becomes too broad.
    private sealed record ProtectedRegistryValue(
        string Path,
        string Name,
        bool Exists,
        RegistryValueKind Kind,
        object? Value);

    private static readonly (string Path, string Name)[] ProtectedTextRenderingValues =
    {
        (@"Control Panel\Desktop", "FontSmoothing"),
        (@"Control Panel\Desktop", "FontSmoothingType"),
        (@"Control Panel\Desktop", "FontSmoothingGamma"),
        (@"Control Panel\Desktop", "FontSmoothingOrientation"),
        (@"Control Panel\Desktop", "UserPreferencesMask"),
        (@"Control Panel\Desktop", "LogPixels"),
        (@"Control Panel\Desktop", "Win8DpiScaling"),
        (@"Control Panel\Desktop\WindowMetrics", "AppliedDPI"),
        (@"Software\Microsoft\Accessibility", "TextScaleFactor")
    };

    private static readonly string[] PerMonitorClearTypeValues =
    {
        "PixelStructure", "GammaLevel", "ClearTypeLevel", "EnhancedContrastLevel",
        "GrayscaleEnhancedContrastLevel", "TextContrastLevel"
    };

    private static IEnumerable<(string Path, string Name)> EnumerateProtectedTextRenderingValues()
    {
        foreach (var value in ProtectedTextRenderingValues) yield return value;
        const string monitorRoot = @"Software\Microsoft\Avalon.Graphics";
        using RegistryKey? root = Registry.CurrentUser.OpenSubKey(monitorRoot, writable: false);
        if (root == null) yield break;
        foreach (string monitor in root.GetSubKeyNames())
        {
            string path = $@"{monitorRoot}\{monitor}";
            foreach (string name in PerMonitorClearTypeValues)
                yield return (path, name);
        }
    }

    private static IReadOnlyList<ProtectedRegistryValue> CaptureProtectedTextRenderingState()
    {
        var values = new List<ProtectedRegistryValue>();
        foreach (var watched in EnumerateProtectedTextRenderingValues())
        {
            try
            {
                using RegistryKey? key = Registry.CurrentUser.OpenSubKey(watched.Path, writable: false);
                bool exists = key?.GetValueNames().Contains(watched.Name, StringComparer.OrdinalIgnoreCase) == true;
                values.Add(new ProtectedRegistryValue(
                    watched.Path,
                    watched.Name,
                    exists,
                    exists ? key!.GetValueKind(watched.Name) : RegistryValueKind.None,
                    exists ? key!.GetValue(watched.Name, null, RegistryValueOptions.DoNotExpandEnvironmentNames) : null));
            }
            catch
            {
                // An unreadable value is omitted instead of guessing a Windows default.
            }
        }
        return values;
    }

    private static string? RestoreProtectedTextRenderingState(
        IReadOnlyList<ProtectedRegistryValue> before,
        string action)
    {
        var restored = new List<string>();
        var failed = new List<string>();
        foreach (ProtectedRegistryValue saved in before)
        {
            try
            {
                using RegistryKey? currentKey = Registry.CurrentUser.OpenSubKey(saved.Path, writable: false);
                bool currentExists = currentKey?.GetValueNames().Contains(saved.Name, StringComparer.OrdinalIgnoreCase) == true;
                object? currentValue = currentExists
                    ? currentKey!.GetValue(saved.Name, null, RegistryValueOptions.DoNotExpandEnvironmentNames)
                    : null;
                RegistryValueKind currentKind = currentExists ? currentKey!.GetValueKind(saved.Name) : RegistryValueKind.None;
                if (saved.Exists == currentExists && saved.Kind == currentKind && RegistryValuesEqual(saved.Value, currentValue))
                    continue;

                using RegistryKey key = Registry.CurrentUser.CreateSubKey(saved.Path, writable: true);
                if (saved.Exists)
                    key.SetValue(saved.Name, saved.Value!, saved.Kind);
                else
                    key.DeleteValue(saved.Name, throwOnMissingValue: false);
                restored.Add($@"{saved.Path}\{saved.Name}");
            }
            catch (Exception ex)
            {
                failed.Add($@"{saved.Path}\{saved.Name} ({ex.Message})");
            }
        }

        if (restored.Count == 0 && failed.Count == 0) return null;
        string details = $"restored: {string.Join(", ", restored)}; failed: {string.Join(", ", failed)}";
        try
        {
            string logDirectory = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData),
                "Orbit Tune", "Logs");
            Directory.CreateDirectory(logDirectory);
            File.AppendAllText(
                Path.Combine(logDirectory, "text-rendering-protection.log"),
                $"{DateTimeOffset.Now:O}\t{action}\t{details}{Environment.NewLine}");
        }
        catch { }
        return failed.Count == 0
            ? $"Orbit detected a change to protected Windows text settings and restored them: {string.Join(", ", restored)}. The action was logged."
            : $"Orbit detected a change to protected Windows text settings, but could not restore every value: {details}. Check the protection log and use System Restore if text looks wrong.";
    }

    private static bool RegistryValuesEqual(object? left, object? right)
    {
        if (ReferenceEquals(left, right)) return true;
        if (left is byte[] leftBytes && right is byte[] rightBytes)
            return leftBytes.SequenceEqual(rightBytes);
        if (left is string[] leftStrings && right is string[] rightStrings)
            return leftStrings.SequenceEqual(rightStrings, StringComparer.Ordinal);
        return Equals(left, right);
    }
    private static int? ReadRegistryDword(RegistryKey root, string path, string name)
    {
        try { using var key = root.OpenSubKey(path); return key?.GetValue(name) is int value ? value : null; }
        catch { return null; }
    }
    private static string? ReadRegistryString(RegistryKey root, string path, string name)
    {
        try { using var key = root.OpenSubKey(path); return key?.GetValue(name)?.ToString(); }
        catch { return null; }
    }
    private static string CleanResult(string value) => value.StartsWith("ERROR:", StringComparison.OrdinalIgnoreCase) ? value[6..].TrimStart() : value;
    private static string GetString(JsonElement element, string name) => element.TryGetProperty(name, out var value) ? value.GetString() ?? string.Empty : string.Empty;
    private static bool GetBool(JsonElement element, string name) => element.TryGetProperty(name, out var value) &&
        (value.ValueKind is JsonValueKind.True or JsonValueKind.False) && value.GetBoolean();
    private static List<string> GetStringArray(JsonElement element, string name) => element.TryGetProperty(name, out var value) && value.ValueKind == JsonValueKind.Array
        ? value.EnumerateArray().Where(item => item.ValueKind == JsonValueKind.String).Select(item => item.GetString() ?? string.Empty).Where(item => item.Length > 0).Distinct(StringComparer.OrdinalIgnoreCase).ToList()
        : new List<string>();

    private void Post(object payload)
    {
        if (Browser.CoreWebView2 != null) Browser.CoreWebView2.PostWebMessageAsJson(JsonSerializer.Serialize(payload));
    }

    private void GetWebView2_Click(object sender, RoutedEventArgs e)
    {
        // The pre-redesign compatibility interface was retired in 0.23.3.78; the
        // WebView2 runtime ships with Windows 11 and can be repaired from Microsoft.
        Process.Start(new ProcessStartInfo("https://developer.microsoft.com/microsoft-edge/webview2/") { UseShellExecute = true });
    }
}
