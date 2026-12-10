using Microsoft.Win32;
using SlxdeOptimizer.App.Services;
using System;
using System.Collections.Generic;
using System.Collections.ObjectModel;
using System.Diagnostics;
using System.Linq;
using System.Windows;
using System.Windows.Controls;

namespace SlxdeOptimizer.App;

public partial class InstalledAppsWindow : Window
{
    private sealed class AppEntry
    {
        public string Name { get; init; } = "";
        public string Publisher { get; init; } = "";
        public string Version { get; init; } = "";
        public string InstallDate { get; init; } = "";
        public string UninstallCommand { get; init; } = "";
        public bool IsProtected { get; init; }
        public string Protection => IsProtected ? "Protected" : "User application";
    }

    private readonly ObservableCollection<AppEntry> _visible = new();
    private List<AppEntry> _all = new();

    public InstalledAppsWindow()
    {
        InitializeComponent();
        WindowTitleBarService.Apply(this);
        AppsGrid.ItemsSource = _visible;
        Loaded += (_, _) => LoadApps();
    }

    private void LoadApps()
    {
        try
        {
            var apps = new Dictionary<string, AppEntry>(StringComparer.OrdinalIgnoreCase);
            ReadRegistryApps(Registry.LocalMachine, RegistryView.Registry64, apps);
            ReadRegistryApps(Registry.LocalMachine, RegistryView.Registry32, apps);
            ReadRegistryApps(Registry.CurrentUser, RegistryView.Default, apps);
            _all = apps.Values.OrderBy(x => x.Name).ToList();
            ApplyFilter();
            StatusText.Text = $"{_all.Count} uninstallable desktop applications found";
        }
        catch (Exception ex)
        {
            StatusText.Text = $"Could not read installed applications: {ex.Message}";
        }
    }

    private static void ReadRegistryApps(RegistryKey hive, RegistryView view, Dictionary<string, AppEntry> apps)
    {
        if (hive == Registry.LocalMachine)
        {
            using var viewed = RegistryKey.OpenBaseKey(RegistryHive.LocalMachine, view);
            using var uninstall = viewed.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Uninstall");
            ReadSubKeys(uninstall, apps);
        }
        else
        {
            using var uninstall = hive.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Uninstall");
            ReadSubKeys(uninstall, apps);
        }
    }

    private static void ReadSubKeys(RegistryKey? root, Dictionary<string, AppEntry> apps)
    {
        if (root is null) return;
        foreach (var keyName in root.GetSubKeyNames())
        {
            using var key = root.OpenSubKey(keyName);
            var name = key?.GetValue("DisplayName")?.ToString()?.Trim();
            var uninstall = key?.GetValue("UninstallString")?.ToString()?.Trim();
            if (string.IsNullOrWhiteSpace(name) || string.IsNullOrWhiteSpace(uninstall)) continue;
            if (Convert.ToInt32(key?.GetValue("SystemComponent") ?? 0) == 1) continue;

            var publisher = key?.GetValue("Publisher")?.ToString()?.Trim() ?? "Unknown";
            var protectionText = $"{name} {publisher}";
            bool protectedApp = protectionText.Contains("driver", StringComparison.OrdinalIgnoreCase) ||
                                protectionText.Contains("runtime", StringComparison.OrdinalIgnoreCase) ||
                                protectionText.Contains("visual c++", StringComparison.OrdinalIgnoreCase) ||
                                protectionText.Contains("chipset", StringComparison.OrdinalIgnoreCase) ||
                                protectionText.Contains("anti-cheat", StringComparison.OrdinalIgnoreCase) ||
                                protectionText.Contains("framework", StringComparison.OrdinalIgnoreCase);

            var entry = new AppEntry
            {
                Name = name,
                Publisher = publisher,
                Version = key?.GetValue("DisplayVersion")?.ToString() ?? "",
                InstallDate = FormatDate(key?.GetValue("InstallDate")?.ToString()),
                UninstallCommand = uninstall,
                IsProtected = protectedApp
            };
            apps[$"{entry.Name}|{entry.Version}|{entry.Publisher}"] = entry;
        }
    }

    private static string FormatDate(string? value) =>
        DateTime.TryParseExact(value, "yyyyMMdd", null, System.Globalization.DateTimeStyles.None, out var date)
            ? date.ToString("dd MMM yyyy") : value ?? "";

    private void ApplyFilter()
    {
        var query = SearchBox.Text.Trim();
        _visible.Clear();
        foreach (var app in _all.Where(a => query.Length == 0 ||
                     a.Name.Contains(query, StringComparison.OrdinalIgnoreCase) ||
                     a.Publisher.Contains(query, StringComparison.OrdinalIgnoreCase)))
            _visible.Add(app);
    }

    private void SearchBox_TextChanged(object sender, TextChangedEventArgs e) => ApplyFilter();
    private void Refresh_Click(object sender, RoutedEventArgs e) => LoadApps();

    private void OpenSettings_Click(object sender, RoutedEventArgs e) =>
        Process.Start(new ProcessStartInfo("ms-settings:appsfeatures") { UseShellExecute = true });

    private void Uninstall_Click(object sender, RoutedEventArgs e)
    {
        if (AppsGrid.SelectedItem is not AppEntry app)
        {
            SlxdeDialog.Show(this, "Select an application first.", "Installed Apps", MessageBoxButton.OK, MessageBoxImage.Information);
            return;
        }
        if (app.IsProtected)
        {
            SlxdeDialog.Show(this, "Orbit Tune marked this as a driver, runtime or framework. Remove it through its vendor instructions only if you are certain it is no longer needed.", "Protected application", MessageBoxButton.OK, MessageBoxImage.Warning);
            return;
        }
        if (SlxdeDialog.Show(this, $"Launch the official uninstaller for {app.Name}?\n\nOrbit Tune will not delete leftover files automatically.", "Confirm uninstall", MessageBoxButton.YesNo, MessageBoxImage.Warning) != MessageBoxResult.Yes)
            return;
        try
        {
            Process.Start(new ProcessStartInfo("cmd.exe", $"/c start \"\" {app.UninstallCommand}") { UseShellExecute = true });
            StatusText.Text = $"Launched the official uninstaller for {app.Name}";
        }
        catch (Exception ex)
        {
            SlxdeDialog.Show(this, ex.Message, "Uninstall could not start", MessageBoxButton.OK, MessageBoxImage.Error);
        }
    }
}
