using SlxdeOptimizer.App.Services;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;

namespace SlxdeOptimizer.App;

public partial class ToolsWindow : Window
{
    private static readonly JsonSerializerOptions JsonOptions = new() { PropertyNameCaseInsensitive = true };
    private readonly PowerShellRunner _runner;
    private readonly NetworkLabService _networkService = new();
    private readonly List<AutorunItem> _autoruns = new();
    private readonly List<NetworkTestResult> _networkResults = new();
    private NetworkTestResult? _networkBaseline;

    // Tabs: 0 = Autoruns, 1 = Storage, 2 = Internet quality test.
    public ToolsWindow(PowerShellRunner runner, int selectedTab = 0)
    {
        _runner = runner;
        InitializeComponent();
        WindowTitleBarService.Apply(this);
        LabTabs.SelectedIndex = Math.Clamp(selectedTab, 0, LabTabs.Items.Count - 1);
        Loaded += ToolsWindow_Loaded;
    }

    private async void ToolsWindow_Loaded(object sender, RoutedEventArgs e)
    {
        string adapterJson = await _runner.RunScriptAsync("Get-SlxdeNetworkLabAdapter", 30);
        NetworkAdapterInfo? adapter = TryDeserialize<NetworkAdapterInfo>(adapterJson);
        if (adapter is null)
        {
            TxtNetworkAdapter.Text = "Active adapter unavailable";
            TxtNetworkDecision.Text = "Orbit Tune could not identify the active adapter, but you can still run the internet quality test.";
            return;
        }

        TxtNetworkAdapter.Text = $"{adapter.Name} · {adapter.LinkSpeed}";
    }

    private async void ScanAutoruns_Click(object sender, RoutedEventArgs e)
    {
        SetStatus("Scanning all autorun locations...");
        string json = await _runner.RunScriptAsync("Get-SlxdeAutoruns -IncludeMicrosoft", 120);
        List<AutorunItem>? items = TryDeserialize<List<AutorunItem>>(json);
        if (items is null)
        {
            ShowError(json, "Autorun Manager");
            return;
        }
        _autoruns.Clear();
        _autoruns.AddRange(items);
        ApplyAutorunFilter();
        SetStatus($"Found {_autoruns.Count:N0} autorun entries");
    }

    private void AutorunFilter_Changed(object sender, RoutedEventArgs e) => ApplyAutorunFilter();

    private void ApplyAutorunFilter()
    {
        if (DgAutoruns is null || TxtAutorunSearch is null || ChkShowMicrosoft is null) return;
        string search = TxtAutorunSearch.Text.Trim();
        IEnumerable<AutorunItem> filtered = _autoruns;
        if (ChkShowMicrosoft.IsChecked != true)
        {
            filtered = filtered.Where(item =>
                !item.Publisher.Contains("Microsoft", StringComparison.OrdinalIgnoreCase) &&
                !item.Publisher.Contains("Windows", StringComparison.OrdinalIgnoreCase));
        }
        if (!string.IsNullOrWhiteSpace(search))
        {
            filtered = filtered.Where(item =>
                item.Name.Contains(search, StringComparison.OrdinalIgnoreCase) ||
                item.Type.Contains(search, StringComparison.OrdinalIgnoreCase) ||
                item.Publisher.Contains(search, StringComparison.OrdinalIgnoreCase) ||
                item.Path.Contains(search, StringComparison.OrdinalIgnoreCase));
        }
        List<AutorunItem> visible = filtered.ToList();
        DgAutoruns.ItemsSource = visible;
        int optional = visible.Count(item => item.CanDisable);
        int protectedCount = visible.Count - optional;
        TxtAutorunSummary.Text = $"{visible.Count:N0} shown  •  {optional:N0} optional  •  {protectedCount:N0} protected";
        TxtAutorunSelection.Text = "Select an app or task. Only items marked Optional can be turned off here.";
    }

    private void AutorunSelection_Changed(object sender, SelectionChangedEventArgs e)
    {
        if (TxtAutorunSelection is null) return;
        if (DgAutoruns.SelectedItem is not AutorunItem item)
        {
            TxtAutorunSelection.Text = "Select an app or task. Only items marked Optional can be turned off here.";
            return;
        }

        TxtAutorunSelection.Text = item.CanDisable
            ? $"{item.Name} — optional. Turn it off only if you recognise it and do not need it starting with Windows."
            : $"{item.Name} — protected by Orbit Tune. It is shown for information and cannot be changed here.";
    }

    private async void DisableAutorun_Click(object sender, RoutedEventArgs e) => await ChangeAutorunAsync(false);
    private async void RestoreAutorun_Click(object sender, RoutedEventArgs e) => await ChangeAutorunAsync(true);

    private async void ViewAutorunHistory_Click(object sender, RoutedEventArgs e)
    {
        string json = await _runner.RunScriptAsync("Get-SlxdeAutorunHistory", 30);
        List<AutorunHistoryItem>? history = TryDeserialize<List<AutorunHistoryItem>>(json);
        if (history is null) { ShowError(json, "Autorun History"); return; }
        string message = history.Count == 0
            ? "Orbit Tune has not changed any autorun entries yet."
            : string.Join("\n", history.TakeLast(40).Reverse().Select(item => $"{item.At}  ·  {item.Action}  ·  {item.Id}"));
        SlxdeDialog.Show(this, message, "Autorun History", MessageBoxButton.OK, MessageBoxImage.Information);
    }

    private async Task ChangeAutorunAsync(bool enable)
    {
        if (DgAutoruns.SelectedItem is not AutorunItem item)
        {
            SlxdeDialog.Show(this, "Choose an autorun entry first.", "Autorun Manager");
            return;
        }
        if (!item.CanDisable)
        {
            SlxdeDialog.Show(this, "This entry is inspection-only because changing it generically could break Windows, security software, or hardware functionality.", "Protected Entry", MessageBoxButton.OK, MessageBoxImage.Warning);
            return;
        }
        string verb = enable ? "restore" : "disable";
        if (SlxdeDialog.Show(this, $"{char.ToUpperInvariant(verb[0])}{verb[1..]} '{item.Name}'?\n\nType: {item.Type}\nPublisher: {item.Publisher}\nLocation: {item.Location}",
                "Autorun Manager", MessageBoxButton.OKCancel, MessageBoxImage.Warning) != MessageBoxResult.OK) return;
        string id = QuotePowerShell(item.Id);
        string result = await _runner.RunScriptAsync($"Set-SlxdeAutorunEnabled -Id {id} -Enabled:${enable.ToString().ToLowerInvariant()}", 60);
        if (result.Contains("entry", StringComparison.OrdinalIgnoreCase))
        {
            await RefreshAutorunsAsync();
            SetStatus(result);
        }
        else ShowError(result, "Autorun Manager");
    }

    private async Task RefreshAutorunsAsync()
    {
        string json = await _runner.RunScriptAsync("Get-SlxdeAutoruns -IncludeMicrosoft", 120);
        List<AutorunItem>? items = TryDeserialize<List<AutorunItem>>(json);
        if (items is null) return;
        _autoruns.Clear(); _autoruns.AddRange(items); ApplyAutorunFilter();
    }

    private async void ScanStorage_Click(object sender, RoutedEventArgs e)
    {
        SetStatus("Reading drive health and reliability data...");
        string json = await _runner.RunScriptAsync("Get-SlxdeStorageHealth", 90);
        List<StorageHealthItem>? items = TryDeserialize<List<StorageHealthItem>>(json);
        if (items is null) { ShowError(json, "Storage Health"); return; }
        DgStorage.ItemsSource = items;
        int warnings = items.Count(item => !string.IsNullOrWhiteSpace(item.Warning));
        TxtStorageStatus.Text = warnings == 0 ? "No drive-health or free-space warnings detected." : $"{warnings} drive warning(s) need attention.";
        SetStatus("Storage scan complete");
    }

    private async void MaintainDrive_Click(object sender, RoutedEventArgs e)
    {
        if (DgStorage.SelectedItem is not StorageHealthItem item)
        {
            SlxdeDialog.Show(this, "Choose a drive first.", "Storage Health"); return;
        }
        string action = item.MediaType.Contains("SSD", StringComparison.OrdinalIgnoreCase) ? "retrim" :
                        item.MediaType.Contains("HDD", StringComparison.OrdinalIgnoreCase) ? "optimise" : "analyse";
        if (SlxdeDialog.Show(this, $"Let Windows {action} {item.Drive}?\n\nOrbit Tune will never manually defragment a confirmed SSD. Unknown media is analysed only.",
                "Drive Maintenance", MessageBoxButton.OKCancel, MessageBoxImage.Information) != MessageBoxResult.OK) return;
        string result = await _runner.RunScriptAsync($"Invoke-SlxdeDriveMaintenance -Drive {QuotePowerShell(item.Drive)}", 600);
        TxtStorageStatus.Text = result;
        SetStatus("Drive maintenance finished");
    }

    private async void AnalyseComponentStore_Click(object sender, RoutedEventArgs e)
    {
        string result = await _runner.RunScriptAsync("Get-SlxdeComponentStoreAnalysis", 300);
        TxtStorageStatus.Text = result;
        SlxdeDialog.Show(this, result, "Windows Component Store", MessageBoxButton.OK, MessageBoxImage.Information);
    }

    private async void CleanupComponentStore_Click(object sender, RoutedEventArgs e)
    {
        if (SlxdeDialog.Show(this,
                "Run Windows StartComponentCleanup? This safely removes superseded component versions. Orbit Tune does not use /ResetBase, so installed updates remain uninstallable.",
                "Component Store Clean-up", MessageBoxButton.OKCancel, MessageBoxImage.Warning) != MessageBoxResult.OK) return;
        string result = await _runner.RunScriptAsync("Invoke-SlxdeComponentStoreCleanup", 1200);
        TxtStorageStatus.Text = result;
        SlxdeDialog.Show(this, result, "Component Store Clean-up", MessageBoxButton.OK, MessageBoxImage.Information);
    }

    private async void RunNetworkBaseline_Click(object sender, RoutedEventArgs e)
    {
        SetBusy(BtnNetworkBaseline, true, "Testing internet quality...");
        try
        {
            _networkBaseline = await _networkService.RunAsync(TxtPingTarget.Text.Trim(), GetSelectedTag(CmbNetworkSamples, 20), "Internet test");
            _networkResults.Clear(); _networkResults.Add(_networkBaseline);
            DgNetworkResults.ItemsSource = null; DgNetworkResults.ItemsSource = _networkResults;
            DgNetworkResults.Visibility = Visibility.Visible;
            string bloat = _networkBaseline.BufferbloatMs.ToString("+0.0;-0.0;0.0", System.Globalization.CultureInfo.InvariantCulture);
            string lossNote = _networkBaseline.LostPingCount switch
            {
                0 => "No ping replies were lost.",
                1 => "One ping reply was lost; repeat the test before treating that as persistent packet loss.",
                _ => $"{_networkBaseline.LostPingCount} ping replies were lost; repeat the test, ideally over Ethernet, because persistent loss can disrupt games and voice chat."
            };
            TxtNetworkDecision.Text = $"Bufferbloat grade {_networkBaseline.BufferbloatGrade} · {bloat} ms added under download load. " +
                                      $"Idle ping {_networkBaseline.IdlePingMs:N1} ms, loaded ping {_networkBaseline.LoadedPingMs:N1} ms, " +
                                      $"jitter {_networkBaseline.JitterMs:N1} ms and download {_networkBaseline.ThroughputMbps:N1} Mbps. " +
                                      $"Result: {_networkBaseline.Grade}. {lossNote}";
            SetStatus("Internet quality test complete");
        }
        catch (Exception ex) { ShowError(ex.Message, "Internet Quality Test"); }
        finally { SetBusy(BtnNetworkBaseline, false, "Ready"); }
    }

    private void SetBusy(Button button, bool busy, string status)
    {
        button.IsEnabled = !busy;
        SetStatus(status);
    }

    private void SetStatus(string text) => TxtLabStatus.Text = text;
    private void ShowError(string message, string title)
    {
        SetStatus("Action could not be completed");
        SlxdeDialog.Show(this, message, title, MessageBoxButton.OK, MessageBoxImage.Error);
    }

    private static int GetSelectedTag(ComboBox comboBox, int fallback)
    {
        return comboBox.SelectedItem is ComboBoxItem item && int.TryParse(item.Tag?.ToString(), out int value) ? value : fallback;
    }
    private static string QuotePowerShell(string value) => $"'{value.Replace("'", "''", StringComparison.Ordinal)}'";

    private static T? TryDeserialize<T>(string json)
    {
        try { return JsonSerializer.Deserialize<T>(json, JsonOptions); }
        catch { return default; }
    }

    private sealed class NetworkAdapterInfo
    {
        public string Name { get; set; } = string.Empty;
        public string LinkSpeed { get; set; } = string.Empty;
        public List<string> SupportedChanges { get; set; } = new();
    }

    private sealed class AutorunItem
    {
        public string Id { get; set; } = string.Empty;
        public string Name { get; set; } = string.Empty;
        public string Type { get; set; } = string.Empty;
        public string Publisher { get; set; } = string.Empty;
        public string Path { get; set; } = string.Empty;
        public string Location { get; set; } = string.Empty;
        public bool Enabled { get; set; }
        public string Classification { get; set; } = string.Empty;
        public bool CanDisable { get; set; }
        public string StatusDisplay => Enabled ? "On" : "Off";
        public string AdviceDisplay => CanDisable ? "Optional" : "Leave alone (protected)";
    }

    private sealed class AutorunHistoryItem
    {
        public string Id { get; set; } = string.Empty;
        public string Action { get; set; } = string.Empty;
        public string At { get; set; } = string.Empty;
    }

    private sealed class StorageHealthItem
    {
        public string Drive { get; set; } = string.Empty;
        public string Model { get; set; } = string.Empty;
        public string MediaType { get; set; } = string.Empty;
        public string Health { get; set; } = string.Empty;
        public double FreeGB { get; set; }
        public double FreePercent { get; set; }
        public bool TrimEnabled { get; set; }
        public double? TemperatureC { get; set; }
        public double? WearPercent { get; set; }
        public string Warning { get; set; } = string.Empty;
        public string FreeDisplay => $"{FreeGB:N1} GB ({FreePercent:N0}%)";
        public string TemperatureDisplay => TemperatureC.HasValue ? $"{TemperatureC:N0}°C" : "—";
        public string WearDisplay => WearPercent.HasValue ? $"{WearPercent:N0}%" : "—";
        public string TrimDisplay => TrimEnabled ? "On" : "Off";
    }

}
