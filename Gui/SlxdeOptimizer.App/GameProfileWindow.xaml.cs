using SlxdeOptimizer.App.Services;
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using Microsoft.Win32;

namespace SlxdeOptimizer.App;

public partial class GameProfileWindow : Window
{
    private sealed class SavedGameProfile
    {
        public string ExecutablePath { get; set; } = string.Empty;
        public string? PreviousGpuPreference { get; set; }
        public bool HadGpuPreference { get; set; }
        public string? PreviousCompatibilityFlags { get; set; }
        public bool HadCompatibilityFlags { get; set; }
        public int? PreviousCpuPriorityClass { get; set; }
        public bool HadCpuPriorityClass { get; set; }
    }

    private IReadOnlyList<GameExecutableCandidate> _games = Array.Empty<GameExecutableCandidate>();
    // Kept in the admin-only data folder (per Windows account), not the user's own folder,
    // because restoring a profile writes to HKLM.
    private static string ProfilesDirectory => Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData), "Orbit Tune", "Backups", "Users",
        System.Security.Principal.WindowsIdentity.GetCurrent().User?.Value ?? "unknown", "Game Profiles");

    public GameProfileWindow()
    {
        InitializeComponent();
    }

    public void SetGames(IReadOnlyList<GameExecutableCandidate> games)
    {
        _games = games;
        GamesCombo.ItemsSource = games;
        GamesCombo.DisplayMemberPath = nameof(GameExecutableCandidate.DisplayName);
        if (games.Count > 0)
        {
            GamesCombo.SelectedIndex = 0;
        }
        else
        {
            StatusText.Text = "No installed games were detected. Browse manually to choose an executable.";
        }
    }

    private void GamesCombo_SelectionChanged(object sender, SelectionChangedEventArgs e)
    {
        if (GamesCombo.SelectedItem is GameExecutableCandidate game)
        {
            ExecutablePath.Text = game.ExecutablePath;
            StatusText.Text = $"Ready to create or restore a profile for {game.DisplayName}.";
        }
    }

    private void Browse_Click(object sender, RoutedEventArgs e)
    {
        var picker = new OpenFileDialog
        {
            Title = "Choose a game executable",
            Filter = "Game executable (*.exe)|*.exe",
            CheckFileExists = true,
            Multiselect = false,
            InitialDirectory = GetGameBrowseFolder()
        };
        if (picker.ShowDialog(this) == true)
        {
            GamesCombo.SelectedItem = null;
            ExecutablePath.Text = picker.FileName;
            StatusText.Text = $"Ready to create or restore a profile for {Path.GetFileNameWithoutExtension(picker.FileName)}.";
        }
    }

    private string GetGameBrowseFolder()
    {
        if (GamesCombo.SelectedItem is GameExecutableCandidate game && File.Exists(game.ExecutablePath))
            return Path.GetDirectoryName(game.ExecutablePath)!;
        var first = _games.FirstOrDefault(candidate => File.Exists(candidate.ExecutablePath));
        if (first != null) return Path.GetDirectoryName(first.ExecutablePath)!;
        var steam = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFilesX86), "Steam", "steamapps", "common");
        return Directory.Exists(steam) ? steam : Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles);
    }

    private static string GetProfilePath(string executablePath)
    {
        byte[] digest = SHA256.HashData(Encoding.UTF8.GetBytes(executablePath.ToUpperInvariant()));
        return Path.Combine(ProfilesDirectory, $"{Convert.ToHexString(digest)[..16]}.json");
    }

    private static string CompatibilityKeyPath => @"Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers";
    private static string GpuPreferenceKeyPath => @"Software\Microsoft\DirectX\UserGpuPreferences";
    private static string GetPerfOptionsPath(string executablePath) =>
        $@"SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\{Path.GetFileName(executablePath)}\PerfOptions";

    private void Apply_Click(object sender, RoutedEventArgs e)
    {
        string executablePath = ExecutablePath.Text.Trim();
        if (!File.Exists(executablePath))
        {
            SlxdeDialog.Show(this, "Choose a valid game executable first.", "Game Profile", MessageBoxButton.OK, MessageBoxImage.Information);
            return;
        }

        try
        {
            Directory.CreateDirectory(ProfilesDirectory);
            string profilePath = GetProfilePath(executablePath);
            SavedGameProfile saved;
            if (File.Exists(profilePath))
            {
                saved = JsonSerializer.Deserialize<SavedGameProfile>(File.ReadAllText(profilePath))
                    ?? new SavedGameProfile { ExecutablePath = executablePath };
            }
            else
            {
                saved = CaptureCurrentValues(executablePath);
                File.WriteAllText(profilePath, JsonSerializer.Serialize(saved, new JsonSerializerOptions { WriteIndented = true }));
            }

            var applied = new List<string>();
            if (HighPerformanceGpu.IsChecked == true)
            {
                using RegistryKey gpu = Registry.CurrentUser.CreateSubKey(GpuPreferenceKeyPath, true)
                    ?? throw new InvalidOperationException("Windows GPU preferences could not be opened.");
                gpu.SetValue(executablePath, "GpuPreference=2;", RegistryValueKind.String);
                applied.Add("High performance GPU preference");
            }

            if (DisableFullscreenOptimisations.IsChecked == true)
            {
                using RegistryKey compatibility = Registry.CurrentUser.CreateSubKey(CompatibilityKeyPath, true)
                    ?? throw new InvalidOperationException("Windows compatibility settings could not be opened.");
                string current = compatibility.GetValue(executablePath)?.ToString() ?? string.Empty;
                if (!current.Contains("DISABLEDXMAXIMIZEDWINDOWEDMODE", StringComparison.OrdinalIgnoreCase))
                {
                    current = string.IsNullOrWhiteSpace(current)
                        ? "~ DISABLEDXMAXIMIZEDWINDOWEDMODE"
                        : $"{current} DISABLEDXMAXIMIZEDWINDOWEDMODE";
                }
                compatibility.SetValue(executablePath, current.Trim(), RegistryValueKind.String);
                applied.Add("Fullscreen Optimisations disabled");
            }

            if (AboveNormalPriority.IsChecked == true)
            {
                using RegistryKey priority = Registry.LocalMachine.CreateSubKey(GetPerfOptionsPath(executablePath), true)
                    ?? throw new InvalidOperationException("Windows process-priority settings could not be opened.");
                priority.SetValue("CpuPriorityClass", 6, RegistryValueKind.DWord);
                applied.Add("Above Normal CPU priority");
            }

            StatusText.Text = applied.Count == 0
                ? "No options were selected; nothing changed."
                : $"Profile applied and original values saved:\n- {string.Join("\n- ", applied)}";
        }
        catch (Exception ex)
        {
            SlxdeDialog.Show(this, ex.Message, "Game Profile could not be applied", MessageBoxButton.OK, MessageBoxImage.Error);
        }
    }

    private static SavedGameProfile CaptureCurrentValues(string executablePath)
    {
        var saved = new SavedGameProfile { ExecutablePath = executablePath };
        using (RegistryKey? gpu = Registry.CurrentUser.OpenSubKey(GpuPreferenceKeyPath))
        {
            object? value = gpu?.GetValue(executablePath, null);
            saved.HadGpuPreference = value != null;
            saved.PreviousGpuPreference = value?.ToString();
        }
        using (RegistryKey? compatibility = Registry.CurrentUser.OpenSubKey(CompatibilityKeyPath))
        {
            object? value = compatibility?.GetValue(executablePath, null);
            saved.HadCompatibilityFlags = value != null;
            saved.PreviousCompatibilityFlags = value?.ToString();
        }
        using (RegistryKey? priority = Registry.LocalMachine.OpenSubKey(GetPerfOptionsPath(executablePath)))
        {
            object? value = priority?.GetValue("CpuPriorityClass", null);
            saved.HadCpuPriorityClass = value != null;
            saved.PreviousCpuPriorityClass = value is int number ? number : null;
        }
        return saved;
    }

    private void Restore_Click(object sender, RoutedEventArgs e)
    {
        string executablePath = ExecutablePath.Text.Trim();
        string profilePath = GetProfilePath(executablePath);
        if (string.IsNullOrWhiteSpace(executablePath) || !File.Exists(profilePath))
        {
            SlxdeDialog.Show(this, "No saved Orbit Tune profile exists for this executable.", "Restore Game Profile", MessageBoxButton.OK, MessageBoxImage.Information);
            return;
        }

        try
        {
            SavedGameProfile saved = JsonSerializer.Deserialize<SavedGameProfile>(File.ReadAllText(profilePath))
                ?? throw new InvalidOperationException("The saved profile could not be read.");

            using (RegistryKey gpu = Registry.CurrentUser.CreateSubKey(GpuPreferenceKeyPath, true)!)
            {
                if (saved.HadGpuPreference) gpu.SetValue(executablePath, saved.PreviousGpuPreference ?? string.Empty, RegistryValueKind.String);
                else gpu.DeleteValue(executablePath, false);
            }
            using (RegistryKey compatibility = Registry.CurrentUser.CreateSubKey(CompatibilityKeyPath, true)!)
            {
                if (saved.HadCompatibilityFlags) compatibility.SetValue(executablePath, saved.PreviousCompatibilityFlags ?? string.Empty, RegistryValueKind.String);
                else compatibility.DeleteValue(executablePath, false);
            }
            using (RegistryKey priority = Registry.LocalMachine.CreateSubKey(GetPerfOptionsPath(executablePath), true)!)
            {
                if (saved.HadCpuPriorityClass && saved.PreviousCpuPriorityClass.HasValue)
                    priority.SetValue("CpuPriorityClass", saved.PreviousCpuPriorityClass.Value, RegistryValueKind.DWord);
                else
                    priority.DeleteValue("CpuPriorityClass", false);
            }

            File.Delete(profilePath);
            StatusText.Text = "The exact Windows values saved before Orbit Tune applied this profile were restored.";
        }
        catch (Exception ex)
        {
            SlxdeDialog.Show(this, ex.Message, "Game Profile could not be restored", MessageBoxButton.OK, MessageBoxImage.Error);
        }
    }

    private void ProfileToggle_Changed(object sender, RoutedEventArgs e)
    {
        if (!IsLoaded) return;
        if (ProfileToggle.IsChecked == true) Apply_Click(sender, e);
        else Restore_Click(sender, e);
    }

    private void Close_Click(object sender, RoutedEventArgs e) => Close();
    private void Header_MouseLeftButtonDown(object sender, MouseButtonEventArgs e)
    {
        if (e.ButtonState == MouseButtonState.Pressed) DragMove();
    }
}
