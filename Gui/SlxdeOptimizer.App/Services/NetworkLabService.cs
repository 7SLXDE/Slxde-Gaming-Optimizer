using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Net.Http;
using System.Net.NetworkInformation;
using System.Text.Json;
using System.Threading;
using System.Threading.Tasks;

namespace SlxdeOptimizer.App.Services;

public sealed class NetworkTestResult
{
    public string Stage { get; set; } = string.Empty;
    public DateTime CapturedAt { get; set; } = DateTime.Now;
    public double IdlePingMs { get; set; }
    public double LoadedPingMs { get; set; }
    public double JitterMs { get; set; }
    public double PacketLossPercent { get; set; }
    public int PingAttempts { get; set; }
    public int LostPingCount { get; set; }
    public string PacketLossDisplay => $"{PacketLossPercent:N1}% ({LostPingCount}/{PingAttempts})";
    public double ThroughputMbps { get; set; }
    public double BufferbloatMs { get; set; }
    public string BufferbloatGrade { get; set; } = string.Empty;
    public string BufferbloatDisplay => $"{BufferbloatMs:+0.0;-0.0;0.0} ms";
    public string Grade { get; set; } = string.Empty;
}

public sealed class NetworkLabService
{
    private static readonly HttpClient Http = new() { Timeout = TimeSpan.FromSeconds(45) };

    public async Task<NetworkTestResult> RunAsync(string target, int samples, string stage, CancellationToken cancellationToken = default)
    {
        samples = Math.Clamp(samples, 5, 100);
        List<double> idle = await PingManyAsync(target, samples, cancellationToken);
        var loadBytes = new long[3];
        using var loadCancellation = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
        var stopwatch = Stopwatch.StartNew();
        Task[] loadTasks = loadBytes.Select((_, index) => GenerateDownloadLoadAsync(index, loadBytes, loadCancellation.Token)).ToArray();
        List<double> loaded;
        try
        {
            await Task.Delay(500, cancellationToken);
            loaded = await PingManyAsync(target, samples, cancellationToken);
        }
        finally
        {
            loadCancellation.Cancel();
            try { await Task.WhenAll(loadTasks); }
            catch (OperationCanceledException) when (!cancellationToken.IsCancellationRequested) { }
        }
        stopwatch.Stop();

        int minimumReplies = Math.Max(3, samples / 2);
        if (idle.Count < minimumReplies || loaded.Count < minimumReplies)
        {
            throw new InvalidOperationException("Too few ping replies were received for a reliable result. Check that the test server accepts ping, then try again.");
        }

        if (loadBytes.Sum() == 0)
        {
            throw new InvalidOperationException("The download load could not be started. Check the connection and try again.");
        }

        int totalAttempts = samples * 2;
        int replies = idle.Count + loaded.Count;
        double loss = totalAttempts == 0 ? 100 : ((totalAttempts - replies) / (double)totalAttempts) * 100;
        double jitter = CalculateJitter(idle.Concat(loaded).ToList());
        double throughput = stopwatch.Elapsed.TotalSeconds <= 0 ? 0 : loadBytes.Sum() * 8.0 / stopwatch.Elapsed.TotalSeconds / 1_000_000.0;
        double idleAverage = idle.Count > 0 ? idle.Average() : 0;
        double loadedAverage = loaded.Count > 0 ? loaded.Average() : 0;
        double bufferbloat = loadedAverage - idleAverage;

        return new NetworkTestResult
        {
            Stage = stage,
            IdlePingMs = Math.Round(idleAverage, 1),
            LoadedPingMs = Math.Round(loadedAverage, 1),
            JitterMs = Math.Round(jitter, 1),
            PacketLossPercent = Math.Round(loss, 1),
            PingAttempts = totalAttempts,
            LostPingCount = totalAttempts - replies,
            ThroughputMbps = Math.Round(throughput, 1),
            BufferbloatMs = Math.Round(bufferbloat, 1),
            BufferbloatGrade = CalculateBufferbloatGrade(bufferbloat),
            Grade = Grade(idleAverage, loadedAverage, jitter, loss)
        };
    }

    public static string Compare(NetworkTestResult baseline, NetworkTestResult candidate)
    {
        double idleDelta = candidate.IdlePingMs - baseline.IdlePingMs;
        double loadedDelta = candidate.LoadedPingMs - baseline.LoadedPingMs;
        double jitterDelta = candidate.JitterMs - baseline.JitterMs;
        double throughputDelta = baseline.ThroughputMbps <= 0 ? 0 : ((candidate.ThroughputMbps - baseline.ThroughputMbps) / baseline.ThroughputMbps) * 100;
        bool clearlyBetter = loadedDelta <= -2 && jitterDelta <= 1 && candidate.PacketLossPercent <= baseline.PacketLossPercent;
        bool clearlyWorse = loadedDelta >= 3 || jitterDelta >= 2 || candidate.PacketLossPercent > baseline.PacketLossPercent || throughputDelta <= -10;
        string details = $"Normal latency {idleDelta:+0.0;-0.0;0.0} ms, latency while downloading {loadedDelta:+0.0;-0.0;0.0} ms, consistency {jitterDelta:+0.0;-0.0;0.0} ms, download speed {throughputDelta:+0.0;-0.0;0.0}%.";
        if (clearlyBetter)
        {
            return $"KEEP THE CHANGE — the retest showed a meaningful improvement without introducing extra packet loss.\n\n{details}";
        }
        if (clearlyWorse)
        {
            return $"PUT THE ORIGINAL SETTING BACK — the retest was meaningfully worse.\n\n{details}";
        }
        return $"PUT IT BACK FOR NOW — the difference was too small to prove that the change helped. Small variations between tests are normal.\n\n{details}";
    }

    private static async Task<List<double>> PingManyAsync(string target, int samples, CancellationToken cancellationToken)
    {
        var values = new List<double>(samples);
        using var ping = new Ping();
        for (int i = 0; i < samples; i++)
        {
            cancellationToken.ThrowIfCancellationRequested();
            try
            {
                PingReply reply = await ping.SendPingAsync(target, TimeSpan.FromSeconds(2), cancellationToken: cancellationToken);
                if (reply.Status == IPStatus.Success) values.Add(reply.RoundtripTime);
            }
            catch when (!cancellationToken.IsCancellationRequested) { }
            await Task.Delay(100, cancellationToken);
        }
        return values;
    }

    private static async Task GenerateDownloadLoadAsync(int index, long[] byteCounts, CancellationToken cancellationToken)
    {
        while (!cancellationToken.IsCancellationRequested)
        {
            try
            {
                using HttpResponseMessage response = await Http.GetAsync(
                    $"https://speed.cloudflare.com/__down?bytes=20000000&cache={Guid.NewGuid():N}",
                    HttpCompletionOption.ResponseHeadersRead,
                    cancellationToken);
                response.EnsureSuccessStatusCode();
                await using Stream stream = await response.Content.ReadAsStreamAsync(cancellationToken);
                byte[] buffer = new byte[64 * 1024];
                int read;
                while ((read = await stream.ReadAsync(buffer, cancellationToken)) > 0)
                {
                    Interlocked.Add(ref byteCounts[index], read);
                }
            }
            catch (OperationCanceledException) when (cancellationToken.IsCancellationRequested) { break; }
            catch (HttpRequestException) { await Task.Delay(200, cancellationToken); }
        }
    }

    private static double CalculateJitter(IReadOnlyList<double> pings)
    {
        if (pings.Count < 2) return 0;
        double total = 0;
        for (int i = 1; i < pings.Count; i++) total += Math.Abs(pings[i] - pings[i - 1]);
        return total / (pings.Count - 1);
    }

    private static string Grade(double idle, double loaded, double jitter, double loss)
    {
        string quality;
        if (jitter > 15 || loaded - idle > 50) quality = "Poor";
        else if (jitter > 8 || loaded - idle > 25) quality = "Fair";
        else if (jitter > 4 || loaded - idle > 12) quality = "Good";
        else quality = "Excellent";

        if (loss > 1) return $"{quality} · loss seen";
        if (loss > 0) return $"{quality} · minor loss";
        return quality;
    }

    private static string CalculateBufferbloatGrade(double addedLatency)
    {
        addedLatency = Math.Max(0, addedLatency);
        if (addedLatency <= 5) return "A+";
        if (addedLatency <= 10) return "A";
        if (addedLatency <= 20) return "B";
        if (addedLatency <= 35) return "C";
        if (addedLatency <= 60) return "D";
        return "F";
    }
}
