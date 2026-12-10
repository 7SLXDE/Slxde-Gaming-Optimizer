using System;
using System.Diagnostics;
using System.IO;
using System.Text;
using System.Threading;
using System.Threading.Tasks;

namespace SlxdeOptimizer.App.Services;

public sealed class PowerShellRunner
{
    private readonly string _repoRoot;

    public PowerShellRunner()
    {
        _repoRoot = FindRepoRoot();
    }

    public string RepoRoot => _repoRoot;

    /// <summary>
    /// A working folder for files that Orbit later runs with administrator rights.
    /// It lives inside the app folder (protected under Program Files once installed)
    /// rather than %TEMP%, where any non-elevated process could replace the file.
    /// </summary>
    public static string GetProtectedWorkDirectory(params string[] parts)
    {
        string baseDir = AppContext.BaseDirectory.TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar);
        string path = Path.Combine(baseDir, "Runtime");
        foreach (string part in parts) path = Path.Combine(path, part);
        Directory.CreateDirectory(path);
        return path;
    }

    public Task<string> RunFunctionAsync(string moduleName, string functionName)
    {
        // 180 s: adapter changes restart the network driver once per property and the
        // DNS test probes several providers, so 60 s could kill a change half-way.
        return RunScriptAsync($"$result = {functionName}\nif ($null -ne $result) {{ $result | Write-Output }} else {{ 'Done' | Write-Output }}", 180);
    }

    /// <summary>
    /// Runs a script after loading every SLXDE module. This is used by the
    /// Tools window for parameterised, read-only utility commands.
    /// </summary>
    public async Task<string> RunScriptAsync(string commandScript, int timeoutSeconds = 60)
    {
        string? tempScript = null;

        try
        {
            string modulesDir = Path.Combine(_repoRoot, "Modules");

            if (!Directory.Exists(modulesDir))
            {
                return $"ERROR: Required app files were not found: {modulesDir}";
            }

            // Orbit runs elevated, so the generated script must not live anywhere a
            // non-elevated process can write (such as %TEMP%); otherwise it could be
            // swapped between being written and being executed. The app folder is
            // protected under Program Files and is the same trust level as Modules.
            string runtimeDir = Path.Combine(_repoRoot, "Runtime");
            Directory.CreateDirectory(runtimeDir);
            tempScript = Path.Combine(runtimeDir, $"OrbitTuneRun_{Guid.NewGuid():N}.ps1");

            string script =
$@"
$ErrorActionPreference = 'Stop'
Set-ExecutionPolicy -Scope Process Bypass -Force

$repoRoot = @'
{_repoRoot}
'@

$moduleDir = Join-Path -Path $repoRoot -ChildPath 'Modules'

Set-Location -LiteralPath $repoRoot

Get-ChildItem -LiteralPath $moduleDir -Filter '*.ps1' | Sort-Object Name | ForEach-Object {{
    . $_.FullName
}}

{commandScript}
";

            await File.WriteAllTextAsync(tempScript, script, new UTF8Encoding(false));

            var info = new ProcessStartInfo
            {
                FileName = "powershell.exe",
                Arguments = $"-NoProfile -NonInteractive -ExecutionPolicy Bypass -File \"{tempScript}\"",
                WorkingDirectory = _repoRoot,
                UseShellExecute = false,
                RedirectStandardOutput = true,
                RedirectStandardError = true,
                CreateNoWindow = true
            };

            using var process = Process.Start(info);
            if (process == null)
            {
                return "ERROR: Orbit Tune could not start PowerShell.";
            }

            Task<string> outputTask = process.StandardOutput.ReadToEndAsync();
            Task<string> errorTask = process.StandardError.ReadToEndAsync();
            using var timeout = new CancellationTokenSource(TimeSpan.FromSeconds(Math.Max(5, timeoutSeconds)));

            try
            {
                await process.WaitForExitAsync(timeout.Token);
            }
            catch (OperationCanceledException)
            {
                try { process.Kill(true); } catch { }
                return $"ERROR: Timed out after {timeoutSeconds} seconds. The action may have partially completed. Review the affected setting; its backup may be needed to restore it.";
            }

            string output = await outputTask;
            string error = await errorTask;

            // Unhandled PowerShell errors end the script with a non-zero exit code
            // ($ErrorActionPreference is Stop). Text on stderr alone - for example a
            // notice from reg.exe or powercfg - does not mean the action failed.
            if (process.ExitCode != 0)
            {
                string detail = !string.IsNullOrWhiteSpace(error) ? error.Trim() : output.Trim();
                return $"ERROR: PowerShell exited with code {process.ExitCode}. {detail}".TrimEnd();
            }

            if (!string.IsNullOrWhiteSpace(output))
                return output.Trim();

            return string.IsNullOrWhiteSpace(error) ? "Done" : $"ERROR: {error.Trim()}";
        }
        catch (Exception ex)
        {
            return $"ERROR: {ex.Message}";
        }
        finally
        {
            try
            {
                if (!string.IsNullOrWhiteSpace(tempScript) && File.Exists(tempScript))
                {
                    File.Delete(tempScript);
                }
            }
            catch
            {
                // ignore cleanup failures
            }
        }
    }

    private static string FindRepoRoot()
    {
        // Every build copies Modules, Tools and Web next to OrbitTune.exe (see the
        // csproj Content items), so the executable folder is the only location used.
        // Searching the working directory, parent folders or Documents would let a
        // user-writable "Modules" folder be dot-sourced with administrator rights.
        string baseDir = AppContext.BaseDirectory.TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar);
        if (Directory.Exists(Path.Combine(baseDir, "Modules")))
            return baseDir;

#if DEBUG
        // Debug runs from the source tree only: walk up from the executable folder.
        var dir = new DirectoryInfo(baseDir).Parent;
        while (dir != null)
        {
            if (Directory.Exists(Path.Combine(dir.FullName, "Modules")))
                return dir.FullName;
            dir = dir.Parent;
        }
#endif

        // Never return C:\ - RunScriptAsync reports the missing Modules folder clearly.
        return baseDir;
    }
}
