using System.Diagnostics;
using System.IO;
using System.Text.Json;

namespace SlxdeOptimizer.App.Services;

public sealed class AmdAdlxService
{
    private readonly PowerShellRunner _runner;

    public AmdAdlxService(PowerShellRunner runner)
    {
        _runner = runner;
    }

    public string BridgePath
    {
        get
        {
            var candidates = new List<string>
            {
                Path.Combine(_runner.RepoRoot, "Tools", "AMD", "OrbitTune.AmdBridge.exe"),
                Path.Combine(AppContext.BaseDirectory, "Tools", "AMD", "OrbitTune.AmdBridge.exe"),
                Path.Combine(Environment.CurrentDirectory, "Tools", "AMD", "OrbitTune.AmdBridge.exe")
            };

            // Debug builds contain a copied Modules folder, so PowerShellRunner can
            // correctly use the output directory while the freshly-built native AMD
            // helper still lives at the source root. Walk both development paths so
            // users do not have to copy the helper into bin by hand.
            foreach (string start in new[] { AppContext.BaseDirectory, Environment.CurrentDirectory })
            {
                DirectoryInfo? directory = new(start);
                while (directory != null)
                {
                    candidates.Add(Path.Combine(directory.FullName, "Tools", "AMD", "OrbitTune.AmdBridge.exe"));
                    directory = directory.Parent;
                }
            }

            return candidates.Distinct(StringComparer.OrdinalIgnoreCase).FirstOrDefault(File.Exists) ?? candidates[0];
        }
    }

    public bool IsBridgeAvailable => File.Exists(BridgePath);

    public Task<AmdAdlxResult> ScanAsync() => RunBridgeAsync("status");
    public async Task<AmdAdlxResult> ApplyAsync()
    {
        AmdAdlxResult last = new() { Success = true, Message = "AMD controls already matched the Orbit Tune profile." };
        foreach (string setting in AllowedSettings)
        {
            last = await SetManagedAsync(setting, true);
            if (!last.Success) return last;
        }
        last.Message = "Supported AMD controls were applied with individual restore points.";
        return last;
    }
    public async Task<AmdAdlxResult> SetManagedAsync(string setting, bool enabled)
    {
        if (!AllowedSettings.Contains(setting, StringComparer.OrdinalIgnoreCase))
            return new AmdAdlxResult { Success = false, Message = "That AMD control is not supported by this build." };

        Directory.CreateDirectory(StateDirectory);
        string backupPath = Path.Combine(StateDirectory, $"{setting}.json");
        if (enabled)
        {
            var scan = await ScanAsync();
            var originals = scan.Items.Where(x => BaseId(x.Id).Equals(setting, StringComparison.OrdinalIgnoreCase) && x.Value >= 0).ToList();
            if (!scan.Success || originals.Count == 0)
                return new AmdAdlxResult { Success = false, Message = scan.Success ? "This AMD control is not supported by the detected GPU/driver." : scan.Message };
            if (!File.Exists(backupPath))
                await File.WriteAllTextAsync(backupPath, JsonSerializer.Serialize(originals));
            foreach (var item in originals)
            {
                var changed = await RunBridgeAsync($"set {item.Id} target");
                if (!changed.Success)
                {
                    foreach (var original in originals)
                        await RunBridgeAsync($"set {original.Id} {original.Value}");
                    try { File.Delete(backupPath); } catch { }
                    return changed;
                }
            }
        }
        else
        {
            if (!File.Exists(backupPath)) return new AmdAdlxResult { Success = true, Message = "Orbit Tune has no saved AMD state to restore." };
            var originals = JsonSerializer.Deserialize<List<AmdSettingResult>>(await File.ReadAllTextAsync(backupPath)) ?? new();
            foreach (var item in originals)
            {
                var restored = await RunBridgeAsync($"set {item.Id} {item.Value}");
                if (!restored.Success) return restored;
            }
            File.Delete(backupPath);
        }
        return await ScanAsync();
    }

    public IReadOnlyDictionary<string, bool> ReadManagedStates() => AllowedSettings.ToDictionary(x => x, x => File.Exists(Path.Combine(StateDirectory, $"{x}.json")));

    private static readonly string[] AllowedSettings = { "rsr", "afmf", "boost", "chill", "sharpening", "enhanced-sync", "frtc", "mlaa", "anisotropic", "vsync", "aa", "tessellation", "fsr-upscaling", "fsr-framegen" };
    private static string StateDirectory => Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData), "Orbit Tune", "ManagedStates", "AMD");
    private static string BaseId(string id) => id.Split(':')[0];

    private async Task<AmdAdlxResult> RunBridgeAsync(string command, bool allowCoreFallback = true)
    {
        if (!File.Exists(BridgePath))
        {
            return new AmdAdlxResult
            {
                Success = false,
                Message = "The AMD ADLX bridge is not present in this build. Build the Windows release with Native\\AmdAdlxBridge\\Build-AmdBridge.ps1 or use the reference guide."
            };
        }

        try
        {
            var info = new ProcessStartInfo
            {
                FileName = BridgePath,
                Arguments = command,
                WorkingDirectory = Path.GetDirectoryName(BridgePath) ?? AppContext.BaseDirectory,
                UseShellExecute = false,
                RedirectStandardOutput = true,
                RedirectStandardError = true,
                CreateNoWindow = true
            };

            using var process = Process.Start(info);
            if (process == null)
            {
                return new AmdAdlxResult { Success = false, Message = "Orbit Tune could not start the AMD ADLX bridge." };
            }

            var stdoutTask = process.StandardOutput.ReadToEndAsync();
            var stderrTask = process.StandardError.ReadToEndAsync();
            using var timeout = new CancellationTokenSource(TimeSpan.FromSeconds(45));

            try
            {
                await process.WaitForExitAsync(timeout.Token);
            }
            catch (OperationCanceledException)
            {
                try { process.Kill(true); } catch { }
                return new AmdAdlxResult { Success = false, Message = "The AMD driver did not answer within 45 seconds." };
            }

            var stdout = (await stdoutTask).Trim();
            var stderr = (await stderrTask).Trim();

            if (string.IsNullOrWhiteSpace(stdout))
            {
                // Some AMD driver builds expose the base ADLX service but fault while
                // querying a newer optional interface. Preserve the useful core GPU
                // controls instead of hiding the entire AMD section.
                if (allowCoreFallback && command.Equals("status", StringComparison.OrdinalIgnoreCase) &&
                    process.ExitCode == unchecked((int)0xC0000005))
                {
                    var fallback = await RunBridgeAsync("status-core", false);
                    if (fallback.Success)
                    {
                        fallback.Message = "Core AMD controls loaded. One advanced ADLX interface was unavailable in the installed driver.";
                    }
                    return fallback;
                }

                return new AmdAdlxResult
                {
                    Success = false,
                    Message = string.IsNullOrWhiteSpace(stderr)
                        ? process.ExitCode == unchecked((int)0xC0000005)
                            ? "The AMD ADLX driver interface crashed while Orbit Tune was reading its controls. Rebuild the AMD bridge to enable staged diagnostics."
                            : $"AMD ADLX returned no result (exit code {process.ExitCode})."
                        : stderr
                };
            }

            try
            {
                var result = JsonSerializer.Deserialize<AmdAdlxResult>(stdout, new JsonSerializerOptions
                {
                    PropertyNameCaseInsensitive = true
                });

                if (result == null)
                {
                    throw new JsonException("Empty JSON result.");
                }

                if (!string.IsNullOrWhiteSpace(stderr))
                {
                    result.Message = string.IsNullOrWhiteSpace(result.Message)
                        ? stderr
                        : $"{result.Message} {stderr}";
                }

                return result;
            }
            catch (JsonException)
            {
                return new AmdAdlxResult
                {
                    Success = false,
                    Message = $"AMD ADLX returned an unexpected response: {stdout}"
                };
            }
        }
        catch (Exception ex)
        {
            return new AmdAdlxResult { Success = false, Message = ex.Message };
        }
    }

    public static bool TryOpenAdrenalin()
    {
        var candidates = new[]
        {
            Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), "AMD", "CNext", "CNext", "RadeonSoftware.exe"),
            Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), "AMD", "CNext", "CNext", "AMDSoftware.exe")
        };

        foreach (var path in candidates)
        {
            if (!File.Exists(path)) continue;
            try
            {
                Process.Start(new ProcessStartInfo(path) { UseShellExecute = true });
                return true;
            }
            catch
            {
            }
        }

        return false;
    }
}

public sealed class AmdAdlxResult
{
    public bool Success { get; set; }
    public string Message { get; set; } = string.Empty;
    public List<AmdSettingResult> Items { get; set; } = new();
}

public sealed class AmdSettingResult
{
    public string Id { get; set; } = string.Empty;
    public string Gpu { get; set; } = string.Empty;
    public string Name { get; set; } = string.Empty;
    public string Desired { get; set; } = string.Empty;
    public string Current { get; set; } = string.Empty;
    public string Status { get; set; } = string.Empty;
    public int Code { get; set; }
    public int Value { get; set; } = -1;
}
