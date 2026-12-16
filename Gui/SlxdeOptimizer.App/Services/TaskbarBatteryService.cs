using System.Diagnostics;
using System.IO;
using Microsoft.Win32;

namespace SlxdeOptimizer.App.Services;

/// <summary>
/// Switches the taskbar battery display on and off. The display is a separate small program
/// (Native/TaskbarBattery) that runs as the normal user, so it keeps working with Orbit closed
/// and never has administrator rights. It runs from a copy in the user's profile so that
/// updating Orbit is never blocked by a file in use.
/// </summary>
internal static class TaskbarBatteryService
{
    private const string RunKey = @"Software\Microsoft\Windows\CurrentVersion\Run";
    private const string RunValue = "OrbitTuneBattery";
    private const string ProcessName = "OrbitTune.Battery";
    private const string StopEvent = @"Local\OrbitTuneTaskbarBatteryStop";

    private static string Source => Path.Combine(AppContext.BaseDirectory, "Tools", "Battery", "OrbitTune.Battery.exe");
    private static string Folder => Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Orbit Tune");
    private static string Target => Path.Combine(Folder, "Battery", "OrbitTune.Battery.exe");

    internal static bool IsEnabled()
    {
        using var key = Registry.CurrentUser.OpenSubKey(RunKey);
        return key?.GetValue(RunValue) is string;
    }

    /// <summary>The free app by krisgfx that reads the devices (BatteryHub, formerly "Wireless Battery").</summary>
    internal static bool IsReaderInstalled()
    {
        foreach (string root in new[] { Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Programs"), Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles) })
            if (File.Exists(Path.Combine(root, "BatteryHub", "BatteryHub.exe")) || File.Exists(Path.Combine(root, "Wireless Battery", "WirelessBattery.exe"))) return true;

        foreach (var hive in new[] { Registry.CurrentUser, Registry.LocalMachine })
        {
            using var uninstall = hive.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Uninstall");
            foreach (string id in uninstall?.GetSubKeyNames() ?? Array.Empty<string>())
            {
                using var app = uninstall!.OpenSubKey(id);
                if (app?.GetValue("DisplayName") is string name &&
                    (name.StartsWith("BatteryHub", StringComparison.OrdinalIgnoreCase) || name.StartsWith("Wireless Battery", StringComparison.OrdinalIgnoreCase))) return true;
            }
        }
        return false;
    }

    internal static (bool Ok, string Message) Enable()
    {
        if (!File.Exists(Source)) return (false, "The taskbar battery file is missing. Reinstall Orbit Tune to get it back.");
        try
        {
            if (!Stop()) return (false, "The taskbar battery display is still closing. Try again in a moment.");
            Directory.CreateDirectory(Path.GetDirectoryName(Target)!);
            File.Copy(Source, Target, overwrite: true);
            using (var key = Registry.CurrentUser.CreateSubKey(RunKey)) key.SetValue(RunValue, $"\"{Target}\"");
            Start();
            return (true, "Battery levels are on your taskbar, next to the clock. They also start with Windows.");
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or System.ComponentModel.Win32Exception)
        {
            return (false, "The taskbar battery display could not be turned on: " + ex.Message);
        }
    }

    internal static (bool Ok, string Message) Disable()
    {
        try
        {
            using (var key = Registry.CurrentUser.OpenSubKey(RunKey, writable: true)) key?.DeleteValue(RunValue, throwOnMissingValue: false);
            bool stopped = Stop();
            return stopped ? (true, "Battery levels were removed from your taskbar.") : (false, "The battery display is still closing. It will not start again with Windows.");
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
        {
            return (false, "The taskbar battery display could not be turned off: " + ex.Message);
        }
    }

    /// <summary>After an Orbit update, replaces the running copy with the new one.</summary>
    internal static void RefreshAfterUpdate()
    {
        try
        {
            if (!IsEnabled() || !File.Exists(Source)) return;
            if (!File.Exists(Target) || !File.ReadAllBytes(Source).AsSpan().SequenceEqual(File.ReadAllBytes(Target))) Enable();
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException) { }
    }

    // Explorer starts it, so it gets the user's normal rights instead of Orbit's administrator rights.
    private static void Start() => Process.Start(new ProcessStartInfo(
        Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows), "explorer.exe"), $"\"{Target}\"") { UseShellExecute = false })?.Dispose();

    private static bool Stop()
    {
        for (int attempt = 0; attempt < 50; attempt++)
        {
            var running = Process.GetProcessesByName(ProcessName);
            int count = running.Length;
            foreach (var process in running) process.Dispose();
            if (count == 0) return true;
            if (EventWaitHandle.TryOpenExisting(StopEvent, out var stop)) using (stop) stop.Set();
            Thread.Sleep(100);
        }
        return false;
    }
}
