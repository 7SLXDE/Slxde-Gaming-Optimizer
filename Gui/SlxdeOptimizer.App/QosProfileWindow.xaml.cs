using Microsoft.Win32;
using SlxdeOptimizer.App.Services;
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;

namespace SlxdeOptimizer.App;

public partial class QosProfileWindow : Window
{
    private readonly PowerShellRunner _runner;

    public QosProfileWindow(PowerShellRunner runner)
    {
        _runner = runner;
        InitializeComponent();
    }

    public void SetGames(IReadOnlyList<GameExecutableCandidate> games)
    {
        GamesCombo.ItemsSource = games;
        GamesCombo.DisplayMemberPath = nameof(GameExecutableCandidate.DisplayName);
        if (games.Count > 0) GamesCombo.SelectedIndex = 0;
        else StatusText.Text = "No installed games were detected. Browse manually to select the real game executable.";
    }

    private async void GamesCombo_SelectionChanged(object sender, SelectionChangedEventArgs e)
    {
        if (GamesCombo.SelectedItem is not GameExecutableCandidate game) return;
        ExecutablePath.Text = game.ExecutablePath;
        await RefreshStatusAsync();
    }

    private async void Browse_Click(object sender, RoutedEventArgs e)
    {
        var picker = new OpenFileDialog
        {
            Title = "Choose a game executable",
            Filter = "Game executable (*.exe)|*.exe",
            CheckFileExists = true,
            Multiselect = false,
            InitialDirectory = GetGameBrowseFolder()
        };
        if (picker.ShowDialog(this) != true) return;
        GamesCombo.SelectedItem = null;
        ExecutablePath.Text = picker.FileName;
        await RefreshStatusAsync();
    }

    private string GetGameBrowseFolder()
    {
        if (GamesCombo.SelectedItem is GameExecutableCandidate game && File.Exists(game.ExecutablePath))
            return Path.GetDirectoryName(game.ExecutablePath)!;
        var detected = GamesCombo.ItemsSource as IEnumerable<GameExecutableCandidate>;
        var first = detected?.FirstOrDefault(candidate => File.Exists(candidate.ExecutablePath));
        if (first != null) return Path.GetDirectoryName(first.ExecutablePath)!;
        var steam = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFilesX86), "Steam", "steamapps", "common");
        return Directory.Exists(steam) ? steam : Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles);
    }

    private static string QuotePowerShell(string value) => "'" + value.Replace("'", "''") + "'";

    private async System.Threading.Tasks.Task RefreshStatusAsync()
    {
        string path = ExecutablePath.Text.Trim();
        if (string.IsNullOrWhiteSpace(path)) return;
        StatusText.Text = "Checking policy state...";
        StatusText.Text = await _runner.RunScriptAsync($"Get-GuiGameQosProfile -ExecutablePath {QuotePowerShell(path)}", 30);
    }

    private async void Apply_Click(object sender, RoutedEventArgs e)
    {
        string path = ExecutablePath.Text.Trim();
        if (!File.Exists(path))
        {
            SlxdeDialog.Show(this, "Choose a valid game executable first.", "Game Traffic Priority", MessageBoxButton.OK, MessageBoxImage.Information);
            return;
        }
        StatusText.Text = "Applying game traffic policy...";
        string result = await _runner.RunScriptAsync($"Enable-GuiGameQosProfile -ExecutablePath {QuotePowerShell(path)}", 60);
        StatusText.Text = result;
        bool failed = result.StartsWith("Failed", StringComparison.OrdinalIgnoreCase) || result.StartsWith("ERROR:", StringComparison.OrdinalIgnoreCase);
        SlxdeDialog.Show(this, result, failed ? "Policy could not be applied" : "Game Traffic Priority", MessageBoxButton.OK,
            failed ? MessageBoxImage.Error : MessageBoxImage.Information);
    }

    private async void Restore_Click(object sender, RoutedEventArgs e)
    {
        string path = ExecutablePath.Text.Trim();
        if (string.IsNullOrWhiteSpace(path)) return;
        StatusText.Text = "Removing Orbit Tune policy...";
        string result = await _runner.RunScriptAsync($"Restore-GuiGameQosProfile -ExecutablePath {QuotePowerShell(path)}", 60);
        StatusText.Text = result;
        bool failed = result.StartsWith("Failed", StringComparison.OrdinalIgnoreCase) || result.StartsWith("ERROR:", StringComparison.OrdinalIgnoreCase);
        SlxdeDialog.Show(this, result, failed ? "Policy could not be removed" : "Game Traffic Priority", MessageBoxButton.OK,
            failed ? MessageBoxImage.Error : MessageBoxImage.Information);
    }

    private void PolicyToggle_Changed(object sender, RoutedEventArgs e)
    {
        if (!IsLoaded) return;
        if (PolicyToggle.IsChecked == true) Apply_Click(sender, e);
        else Restore_Click(sender, e);
    }

    private void Close_Click(object sender, RoutedEventArgs e) => Close();
    private void Header_MouseLeftButtonDown(object sender, MouseButtonEventArgs e)
    {
        if (e.ButtonState == MouseButtonState.Pressed) DragMove();
    }
}
