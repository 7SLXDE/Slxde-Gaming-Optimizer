// Orbit Tune taskbar battery display. Built with the C# compiler included in Windows (C# 5).
//
// Runs as the normal user, never as administrator. It asks the separately installed BatteryHub /
// Wireless Battery app (by krisgfx) for battery levels through that app's documented --json and
// --list options, and draws them beside the taskbar's notification area. It contains none of that
// app's code and changes nothing on the devices.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Drawing.Text;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Web.Script.Serialization;
using System.Windows.Forms;
using Microsoft.Win32;

[assembly: AssemblyTitle("Orbit Tune taskbar battery")]
[assembly: AssemblyProduct("Orbit Tune")]
[assembly: AssemblyVersion("1.0.0.0")]

namespace OrbitTune.Battery
{
    internal sealed class Device
    {
        public string Key = "", Name = "", Kind = "other", Level = "";
        public int Percent = -1;
        public bool Charging, Asleep, Connected = true;
        public DateTime Seen = DateTime.UtcNow;
        public bool Low { get { return !Charging && Percent >= 0 && Percent <= 20; } }
    }

    internal static class Reader
    {
        private static readonly Regex Line = new Regex(@"^(?<name>.+?)  \[(?<via>[^\]]*)\]  (?<state>.*?)\s+\((?<key>[^()]+)\)\s*$", RegexOptions.Compiled);

        // Known install folders only; nothing is searched for on PATH.
        public static string FindApp()
        {
            var folders = new List<string>();
            foreach (var root in new[] { Registry.CurrentUser, Registry.LocalMachine })
            {
                try
                {
                    using (var uninstall = root.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Uninstall"))
                    {
                        if (uninstall == null) continue;
                        foreach (var id in uninstall.GetSubKeyNames())
                            using (var app = uninstall.OpenSubKey(id))
                            {
                                var name = app == null ? null : app.GetValue("DisplayName") as string;
                                if (name == null || !(name.StartsWith("BatteryHub", StringComparison.OrdinalIgnoreCase) || name.StartsWith("Wireless Battery", StringComparison.OrdinalIgnoreCase))) continue;
                                var folder = app.GetValue("InstallLocation") as string;
                                if (!string.IsNullOrWhiteSpace(folder)) folders.Add(folder.Trim('"'));
                            }
                    }
                }
                catch (System.Security.SecurityException) { }
            }
            var programs = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Programs");
            var files = Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles);
            folders.AddRange(new[] { Path.Combine(programs, "BatteryHub"), Path.Combine(files, "BatteryHub"), Path.Combine(programs, "Wireless Battery"), Path.Combine(files, "Wireless Battery") });
            foreach (var exe in new[] { "BatteryHub.exe", "WirelessBattery.exe" })
                foreach (var folder in folders)
                    try { var path = Path.Combine(folder, exe); if (File.Exists(path)) return path; } catch (ArgumentException) { }
            return null;
        }

        public static List<Device> Read(string app)
        {
            // Only the renamed app understands --json. The older one would open its own window instead.
            if (Path.GetFileName(app).Equals("BatteryHub.exe", StringComparison.OrdinalIgnoreCase))
            {
                var json = ParseJson(Run(app, "--json"));
                if (json != null) return json;
            }
            return ParseList(Run(app, "--list"));
        }

        private static string Run(string app, string argument)
        {
            var info = new ProcessStartInfo(app, argument) { UseShellExecute = false, CreateNoWindow = true, RedirectStandardOutput = true, StandardOutputEncoding = Encoding.UTF8, WorkingDirectory = Path.GetDirectoryName(app) };
            using (var process = Process.Start(info))
            {
                var output = process.StandardOutput.ReadToEndAsync();
                if (!process.WaitForExit(30000)) { try { process.Kill(); } catch (InvalidOperationException) { } return ""; }
                return output.Wait(2000) ? output.Result : "";
            }
        }

        public static List<Device> ParseJson(string text)
        {
            try
            {
                var parsed = new JavaScriptSerializer().DeserializeObject(text);
                var document = parsed as Dictionary<string, object>;
                var items = (document != null && document.ContainsKey("devices") ? document["devices"] : parsed) as object[];
                if (items == null) return null;
                var result = new List<Device>();
                foreach (var item in items.OfType<Dictionary<string, object>>())
                {
                    var level = Text(item, "levelText");
                    var device = new Device
                    {
                        Key = Text(item, "key"), Name = Text(item, "name"), Kind = Text(item, "kind"), Level = level.Length > 0 ? level : Text(item, "level"),
                        Charging = Flag(item, "charging"), Asleep = Flag(item, "asleep"), Connected = !item.ContainsKey("connected") || Flag(item, "connected")
                    };
                    object percent; int value;
                    if (item.TryGetValue("percent", out percent) && percent != null && int.TryParse(percent.ToString(), out value) && value >= 0 && value <= 100) device.Percent = value;
                    if (device.Name.Length > 0) result.Add(device);
                }
                return result;
            }
            catch (ArgumentException) { return null; }
            catch (InvalidOperationException) { return null; }
        }

        private static string Text(Dictionary<string, object> item, string key)
        {
            object value;
            return item.TryGetValue(key, out value) && value is string ? ((string)value).Trim() : "";
        }

        private static bool Flag(Dictionary<string, object> item, string key)
        {
            object value;
            return item.TryGetValue(key, out value) && value is bool && (bool)value;
        }

        public static List<Device> ParseList(string text)
        {
            var result = new List<Device>();
            foreach (var line in (text ?? "").Split('\n'))
            {
                var match = Line.Match(line.TrimEnd('\r'));
                if (!match.Success) continue;
                var state = match.Groups["state"].Value;
                var device = new Device { Name = match.Groups["name"].Value.Trim(), Key = match.Groups["key"].Value };
                var percent = Regex.Match(state, @"(?<!\d)(\d{1,3})\s?%");
                if (percent.Success && int.Parse(percent.Groups[1].Value) <= 100) device.Percent = int.Parse(percent.Groups[1].Value);
                else device.Level = state.Split(',')[0].Trim();
                device.Charging = Regex.IsMatch(state, @"\bcharging\b", RegexOptions.IgnoreCase) && !Regex.IsMatch(state, @"\bnot charging\b", RegexOptions.IgnoreCase);
                device.Asleep = Regex.IsMatch(state, @"\b(asleep|sleeping)\b", RegexOptions.IgnoreCase);
                device.Kind = GuessKind(device.Key + " " + device.Name);
                result.Add(device);
            }
            return result;
        }

        // The older --list output has no device type, so work it out from the names.
        public static string GuessKind(string text)
        {
            if (Regex.IsMatch(text, @"headset|headphone|buds|airpods|blackshark|barracuda|kraken|nari|arctis|cloud|inzone|maxwell|astro|virtuoso|void|wh-|g435|g533|g733|g735|g935", RegexOptions.IgnoreCase)) return "headset";
            if (Regex.IsMatch(text, @"controller|gamepad|xbox|dualsense|dualshock|joy-?con|gamesir|8bitdo|flydigi", RegexOptions.IgnoreCase)) return "gamepad";
            if (Regex.IsMatch(text, @"keyboard|keychron|blackwidow|deathstalker|huntsman|nuphy|apex pro|g915|g515|akko", RegexOptions.IgnoreCase)) return "keyboard";
            if (Regex.IsMatch(text, @"iphone|pixel|phone", RegexOptions.IgnoreCase)) return "phone";
            if (Regex.IsMatch(text, @"mouse|mice|glorious|model [odi]|viper|deathadder|basilisk|naga|cobra|superlight|g502|g703|g903|g305|g pro|lamzu|pulsar|finalmouse|aerox|rival|haste|dart|zowie|wlmouse|vaxee|mx ", RegexOptions.IgnoreCase)) return "mouse";
            return "other";
        }

    }

    internal static class Painter
    {
        private static readonly Dictionary<string, string> Glyphs = new Dictionary<string, string>
        { { "headset", "" }, { "mouse", "" }, { "keyboard", "" }, { "gamepad", "" }, { "phone", "" }, { "other", "" } };
        private static readonly string TextFont = Pick("Segoe UI Variable Text Semibold", "Segoe UI Semibold");
        private static readonly string IconFont = Pick("Segoe Fluent Icons", "Segoe MDL2 Assets");

        public static Bitmap Draw(IList<Device> devices, int height, float scale, bool light, bool hover)
        {
            const float ring = 18, pad = 9, gap = 5, between = 14, boltWidth = 11;
            var ink = light ? Color.FromArgb(27, 27, 27) : Color.White;
            using (var number = new Font(TextFont, 13.5f, FontStyle.Regular, GraphicsUnit.Pixel))
            using (var icons = new FontFamily(IconFont))
            using (var format = new StringFormat(StringFormat.GenericTypographic))
            {
                var labels = devices.Select(d => d.Percent >= 0 ? d.Percent + "%" : (d.Level.Length > 0 ? d.Level : "–")).ToArray();
                var widths = new float[devices.Count];
                using (var probe = new Bitmap(1, 1))
                using (var g = Graphics.FromImage(probe))
                    for (int i = 0; i < labels.Length; i++) widths[i] = (float)Math.Ceiling(g.MeasureString(labels[i], number, 400, format).Width);

                float total = pad * 2 - between;
                for (int i = 0; i < devices.Count; i++) total += ring + gap + widths[i] + (devices[i].Charging ? boltWidth : 0) + between;
                var bitmap = new Bitmap(Math.Max(1, (int)Math.Ceiling(total * scale)), Math.Max(1, height), PixelFormat.Format32bppPArgb);
                using (var g = Graphics.FromImage(bitmap))
                {
                    g.SmoothingMode = SmoothingMode.AntiAlias;
                    g.PixelOffsetMode = PixelOffsetMode.HighQuality;
                    g.ScaleTransform(scale, scale);
                    float tall = height / scale, box = Math.Min(40, tall - 4), middle = tall / 2;

                    // Nearly invisible when idle, so the whole strip still reacts to the mouse.
                    using (var plate = Rounded(new RectangleF(0, middle - box / 2, total, box), 5))
                    using (var fill = new SolidBrush(hover ? Color.FromArgb(light ? 150 : 20, 255, 255, 255) : Color.FromArgb(1, 128, 128, 128)))
                        g.FillPath(fill, plate);

                    float baseline;
                    using (var digits = new GraphicsPath())
                    {
                        // Centre on the digits themselves, so every number sits on one line.
                        digits.AddString("0", number.FontFamily, (int)number.Style, number.Size, new PointF(0, 0), format);
                        var bounds = digits.GetBounds();
                        baseline = middle - bounds.Top - bounds.Height / 2;
                    }

                    float x = pad;
                    for (int i = 0; i < devices.Count; i++)
                    {
                        var d = devices[i];
                        bool dim = d.Asleep || !d.Connected || DateTime.UtcNow - d.Seen > TimeSpan.FromMinutes(3);
                        int alpha = dim ? 130 : 255;
                        var tone = Tone(d, light);
                        // The device icon itself carries the level colour; no ring around it.
                        var iconColor = Color.FromArgb(alpha, d.Percent < 0 ? ink : tone);
                        if (!DrawDevice(g, d.Kind, x + ring / 2, middle, iconColor))
                            Glyph(g, icons, Glyphs.ContainsKey(d.Kind) ? Glyphs[d.Kind] : Glyphs["other"], 14.5f, x + ring / 2, middle, iconColor);
                        x += ring + gap;

                        using (var path = new GraphicsPath())
                        using (var brush = new SolidBrush(Color.FromArgb(alpha, d.Low ? tone : ink)))
                        {
                            path.AddString(labels[i], number.FontFamily, (int)number.Style, number.Size, new PointF(x, baseline), format);
                            g.FillPath(brush, path);
                        }
                        x += widths[i];

                        if (d.Charging)
                        {
                            var bolt = new[] { new PointF(6.2f, 0), new PointF(0.6f, 6.6f), new PointF(3.6f, 6.6f), new PointF(2.6f, 11.6f), new PointF(8.4f, 4.6f), new PointF(5.2f, 4.6f) };
                            for (int p = 0; p < bolt.Length; p++) bolt[p] = new PointF(bolt[p].X + x + 3, bolt[p].Y + middle - 5.8f);
                            using (var brush = new SolidBrush(Color.FromArgb(alpha, tone))) g.FillPolygon(brush, bolt);
                            x += boltWidth;
                        }
                        x += between;
                    }
                }
                return bitmap;
            }
        }

        // Hand-drawn headset and mouse: filled shapes read better at taskbar size than thin font glyphs.
        private static bool DrawDevice(Graphics g, string kind, float cx, float cy, Color color)
        {
            if (kind == "headset")
            {
                using (var band = new Pen(color, 2.1f) { StartCap = LineCap.Round, EndCap = LineCap.Round })
                    g.DrawArc(band, cx - 7.2f, cy - 8.2f, 14.4f, 14.4f, 180, 180);
                using (var brush = new SolidBrush(color))
                {
                    using (var left = Rounded(new RectangleF(cx - 8.6f, cy - 1.6f, 5.0f, 8.6f), 2.2f)) g.FillPath(brush, left);
                    using (var right = Rounded(new RectangleF(cx + 3.6f, cy - 1.6f, 5.0f, 8.6f), 2.2f)) g.FillPath(brush, right);
                }
                return true;
            }
            if (kind == "mouse")
            {
                var body = new RectangleF(cx - 5.4f, cy - 8.2f, 10.8f, 16.4f);
                using (var outline = Rounded(body, 5.2f))
                using (var pen = new Pen(color, 1.9f))
                    g.DrawPath(pen, outline);
                using (var brush = new SolidBrush(color))
                using (var wheel = Rounded(new RectangleF(cx - 1.0f, cy - 5.6f, 2.0f, 4.2f), 1.0f))
                    g.FillPath(brush, wheel);
                using (var split = new Pen(Color.FromArgb(color.A * 3 / 5, color), 1.2f))
                {
                    g.DrawLine(split, cx, body.Y + 1, cx, cy - 5.8f);
                    g.DrawLine(split, body.X + 1, cy - 0.2f, body.Right - 1, cy - 0.2f);
                }
                return true;
            }
            return false;
        }

        private static Color Tone(Device d, bool light)
        {
            if (d.Charging) return light ? Color.FromArgb(0, 120, 212) : Color.FromArgb(76, 195, 255);
            if (d.Percent < 0) return Color.Gray;
            if (d.Low) return light ? Color.FromArgb(200, 40, 45) : Color.FromArgb(255, 107, 107);
            if (d.Percent <= 45) return light ? Color.FromArgb(190, 125, 0) : Color.FromArgb(242, 193, 78);
            return light ? Color.FromArgb(20, 140, 85) : Color.FromArgb(56, 217, 150);
        }

        private static void Glyph(Graphics g, FontFamily family, string glyph, float size, float x, float y, Color color)
        {
            using (var path = new GraphicsPath())
            {
                path.AddString(glyph, family, 0, size, new PointF(0, 0), StringFormat.GenericTypographic);
                var bounds = path.GetBounds();
                using (var move = new Matrix())
                {
                    move.Translate(x - bounds.Left - bounds.Width / 2, y - bounds.Top - bounds.Height / 2);
                    path.Transform(move);
                }
                using (var brush = new SolidBrush(color)) g.FillPath(brush, path);
            }
        }

        private static GraphicsPath Rounded(RectangleF r, float radius)
        {
            var path = new GraphicsPath();
            float d = radius * 2;
            path.AddArc(r.X, r.Y, d, d, 180, 90);
            path.AddArc(r.Right - d, r.Y, d, d, 270, 90);
            path.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
            path.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
            path.CloseFigure();
            return path;
        }

        private static string Pick(string first, string fallback)
        {
            using (var fonts = new InstalledFontCollection()) return fonts.Families.Any(f => f.Name == first) ? first : fallback;
        }
    }

    internal sealed class Strip : NativeWindow, IDisposable
    {
        private static readonly string[] Order = { "headset", "mouse", "keyboard", "gamepad", "phone", "other" };
        private readonly System.Windows.Forms.Timer _timer = new System.Windows.Forms.Timer { Interval = 1000 };
        private readonly SynchronizationContext _ui = SynchronizationContext.Current;
        private readonly ContextMenuStrip _menu = new ContextMenuStrip();
        private readonly ToolTip _tip = new ToolTip { ShowAlways = true, UseAnimation = false, UseFading = false };
        private List<Device> _devices = new List<Device>();
        private DateTime _nextRead = DateTime.MinValue;
        private int _reading;
        private bool _hover, _dirty = true, _light, _visible;
        private IntPtr _taskbar;
        private Rectangle _bounds;

        public Strip()
        {
            _menu.Items.Add("Refresh now", null, (s, e) => _nextRead = DateTime.MinValue);
            _menu.Items.Add("Hide from taskbar", null, (s, e) => Program.TurnOff());
            _timer.Tick += (s, e) => Tick();
            _timer.Start();
            Tick();
        }

        private void Tick()
        {
            if (Program.ShouldStop()) { Application.ExitThread(); return; }
            if (DateTime.UtcNow >= _nextRead && Interlocked.CompareExchange(ref _reading, 1, 0) == 0)
            {
                _nextRead = DateTime.UtcNow.AddSeconds(60);
                // Never read on this thread: it shares its input queue with the taskbar.
                ThreadPool.QueueUserWorkItem(_ =>
                {
                    List<Device> found = null;
                    try { var app = Reader.FindApp(); if (app != null) found = Reader.Read(app); }
                    catch (Exception ex) { Debug.WriteLine(ex); }
                    _ui.Post(__ => Update(found), null);
                });
            }
            var light = LightTaskbar();
            if (light != _light) { _light = light; _dirty = true; }
            Place();
        }

        private void Update(List<Device> found)
        {
            Interlocked.Exchange(ref _reading, 0);
            if (found == null) return;
            // Devices go quiet when they sleep: keep the last level, dimmed, for half an hour.
            var quiet = _devices.Where(old => found.All(d => d.Key != old.Key) && DateTime.UtcNow - old.Seen < TimeSpan.FromMinutes(30)).ToList();
            _devices = found.Concat(quiet).OrderBy(d => (Array.IndexOf(Order, d.Kind) + Order.Length + 1) % (Order.Length + 1)).ThenBy(d => d.Name).Take(6).ToList();
            _dirty = true;
            Place();
        }

        private void Place()
        {
            var taskbar = Native.FindWindow("Shell_TrayWnd", null);
            if (taskbar == IntPtr.Zero) return;
            if (Handle == IntPtr.Zero || taskbar != _taskbar || !Native.IsWindow(Handle))
            {
                // First run, or Explorer restarted and took the old window with it.
                if (Handle != IntPtr.Zero) { if (Native.IsWindow(Handle)) DestroyHandle(); else ReleaseHandle(); }
                _taskbar = taskbar;
                _dirty = true;
                _visible = false;
                const int child = 0x40000000, clipSiblings = 0x04000000, layered = 0x00080000, noActivate = 0x08000000, toolWindow = 0x00000080;
                CreateHandle(new CreateParams { Caption = "Orbit Tune battery", Parent = taskbar, Style = child | clipSiblings, ExStyle = layered | noActivate | toolWindow, Width = 1, Height = 1 });
            }

            Native.RECT bar, tray;
            var notify = Native.FindWindowEx(taskbar, IntPtr.Zero, "TrayNotifyWnd", null);
            if (notify == IntPtr.Zero || !Native.GetWindowRect(taskbar, out bar) || !Native.GetWindowRect(notify, out tray)) return;
            int height = bar.Bottom - bar.Top;
            if (_devices.Count == 0 || bar.Right - bar.Left < height) { Show(false); return; }  // nothing to show, or a vertical taskbar

            float scale = Math.Max(1f, Native.GetDpiForWindow(taskbar) / 96f);
            int width = _bounds.Width;
            if (_dirty || _bounds.Height != height)
            {
                using (var image = Painter.Draw(_devices, height, scale, _light, _hover)) { Paint(image); width = image.Width; }
                _dirty = false;
            }

            // Sit beside other widgets (including BatteryHub's own) rather than on top of them.
            int right = tray.Left;
            uint shell, owner;
            Native.GetWindowThreadProcessId(taskbar, out shell);
            for (var other = Native.FindWindowEx(taskbar, IntPtr.Zero, null, null); other != IntPtr.Zero; other = Native.FindWindowEx(taskbar, other, null, null))
            {
                Native.RECT area;
                Native.GetWindowThreadProcessId(other, out owner);
                if (other == Handle || owner == shell || !Native.IsWindowVisible(other) || !Native.GetWindowRect(other, out area)) continue;
                bool besideTray = area.Right <= tray.Left + 4 && area.Right >= tray.Left - 40 * scale && area.Right - area.Left < 600 * scale;
                if (besideTray && area.Left < right) right = area.Left;
            }
            var bounds = new Rectangle(right - bar.Left - width - (int)(4 * scale), 0, width, height);
            if (bounds != _bounds || !_visible)
            {
                _bounds = bounds;
                Native.SetWindowPos(Handle, IntPtr.Zero, bounds.X, bounds.Y, bounds.Width, bounds.Height, 0x0010);
            }
            Show(true);
        }

        private void Show(bool visible)
        {
            if (visible == _visible) return;
            _visible = visible;
            Native.ShowWindow(Handle, visible ? 8 : 0);
        }

        private void Paint(Bitmap image)
        {
            IntPtr screen = Native.GetDC(IntPtr.Zero), memory = Native.CreateCompatibleDC(screen), picture = image.GetHbitmap(Color.FromArgb(0)), old = Native.SelectObject(memory, picture);
            try
            {
                var size = new Native.SIZE { Width = image.Width, Height = image.Height };
                var source = new Native.POINT();
                var blend = new Native.BLEND { Alpha = 255, Format = 1 };
                Native.UpdateLayeredWindow(Handle, screen, IntPtr.Zero, ref size, memory, ref source, 0, ref blend, 2);
            }
            finally
            {
                Native.SelectObject(memory, old);
                Native.DeleteObject(picture);
                Native.DeleteDC(memory);
                Native.ReleaseDC(IntPtr.Zero, screen);
            }
        }

        private static string Describe(Device d)
        {
            var level = d.Percent >= 0 ? d.Percent + "%" : (d.Level.Length > 0 ? d.Level : "level unknown");
            return d.Name + ": " + level + (d.Charging ? ", charging" : !d.Connected ? ", disconnected" : d.Asleep ? ", asleep" : d.Low ? ", charge soon" : "");
        }

        protected override void WndProc(ref Message m)
        {
            const int mouseActivate = 0x0021, mouseMove = 0x0200, rightUp = 0x0205, mouseLeave = 0x02A3;
            if (m.Msg == mouseMove && !_hover)
            {
                _hover = true;
                _dirty = true;
                Place();
                var track = new Native.TRACK { Size = Marshal.SizeOf(typeof(Native.TRACK)), Flags = 2, Window = Handle };
                Native.TrackMouseEvent(ref track);
                var lines = _devices.Select(Describe).ToArray();
                _tip.Show(string.Join("\n", lines), this, 0, -(int)((14 + 17 * lines.Length) * Math.Max(1f, Native.GetDpiForWindow(Handle) / 96f)), 15000);
            }
            else if (m.Msg == mouseLeave)
            {
                _hover = false;
                _dirty = true;
                _tip.Hide(this);
                Place();
            }
            else if (m.Msg == rightUp)
            {
                _tip.Hide(this);
                Native.SetForegroundWindow(_menu.Handle);
                _menu.Show(Cursor.Position, ToolStripDropDownDirection.AboveLeft);
                return;
            }
            else if (m.Msg == mouseActivate)
            {
                m.Result = (IntPtr)3;  // never take focus from a game
                return;
            }
            base.WndProc(ref m);
        }

        private static bool LightTaskbar()
        {
            using (var key = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize"))
                return key != null && key.GetValue("SystemUsesLightTheme") is int && (int)key.GetValue("SystemUsesLightTheme") == 1;
        }

        public void Dispose()
        {
            _timer.Dispose();
            _tip.Dispose();
            _menu.Dispose();
            if (Handle != IntPtr.Zero && Native.IsWindow(Handle)) DestroyHandle();
        }
    }

    internal static class Program
    {
        private static EventWaitHandle _stop;

        public static bool ShouldStop() { return _stop.WaitOne(0); }

        public static void TurnOff()
        {
            using (var key = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Run", true))
                if (key != null) key.DeleteValue("OrbitTuneBattery", false);
            Application.ExitThread();
        }

        [STAThread]
        private static int Main(string[] args)
        {
            if (args.Length == 3 && args[0] == "--render") return Render(args[1], args[2]);
            bool first;
            using (new Mutex(true, @"Local\OrbitTuneTaskbarBattery", out first))
            using (_stop = new EventWaitHandle(false, EventResetMode.ManualReset, @"Local\OrbitTuneTaskbarBatteryStop"))
            {
                if (!first) return 0;
                _stop.Reset();
                Application.EnableVisualStyles();
                SynchronizationContext.SetSynchronizationContext(new WindowsFormsSynchronizationContext());
                using (new Strip()) Application.Run();
                return 0;
            }
        }

        // Draws sample pictures instead of touching the taskbar (used by the tests).
        private static int Render(string input, string output)
        {
            var text = File.ReadAllText(input);
            var devices = text.TrimStart().StartsWith("[") || text.TrimStart().StartsWith("{") ? Reader.ParseJson(text) : Reader.ParseList(text);
            if (devices == null) return 2;
            foreach (var light in new[] { false, true })
                using (var strip = Painter.Draw(devices, 144, 3f, light, false))
                using (var canvas = new Bitmap(strip.Width + 60, 144))
                using (var g = Graphics.FromImage(canvas))
                {
                    g.Clear(light ? Color.FromArgb(238, 238, 240) : Color.FromArgb(28, 28, 30));
                    g.DrawImageUnscaled(strip, 30, 0);
                    canvas.Save(output + (light ? "-light.png" : "-dark.png"));
                }
            File.WriteAllLines(output + ".txt", devices.Select(d => d.Kind + "|" + d.Name + "|" + d.Percent + "|" + d.Level + "|" + d.Charging + "|" + d.Asleep).ToArray());
            return 0;
        }
    }

    internal static class Native
    {
        [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
        [StructLayout(LayoutKind.Sequential)] public struct SIZE { public int Width, Height; }
        [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }
        [StructLayout(LayoutKind.Sequential, Pack = 1)] public struct BLEND { public byte Op, Flags, Alpha, Format; }
        [StructLayout(LayoutKind.Sequential)] public struct TRACK { public int Size, Flags; public IntPtr Window; public int Hover; }
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr FindWindow(string name, string title);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr FindWindowEx(IntPtr parent, IntPtr after, string name, string title);
        [DllImport("user32.dll")] public static extern bool IsWindow(IntPtr window);
        [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr window);
        [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr window, out RECT rect);
        [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr window, out uint process);
        [DllImport("user32.dll")] public static extern int GetDpiForWindow(IntPtr window);
        [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr window, IntPtr after, int x, int y, int width, int height, uint flags);
        [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr window, int command);
        [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr window);
        [DllImport("user32.dll")] public static extern bool TrackMouseEvent(ref TRACK track);
        [DllImport("user32.dll")] public static extern IntPtr GetDC(IntPtr window);
        [DllImport("user32.dll")] public static extern int ReleaseDC(IntPtr window, IntPtr dc);
        [DllImport("user32.dll")] public static extern bool UpdateLayeredWindow(IntPtr window, IntPtr screen, IntPtr position, ref SIZE size, IntPtr source, ref POINT origin, int key, ref BLEND blend, int flags);
        [DllImport("gdi32.dll")] public static extern IntPtr CreateCompatibleDC(IntPtr dc);
        [DllImport("gdi32.dll")] public static extern IntPtr SelectObject(IntPtr dc, IntPtr item);
        [DllImport("gdi32.dll")] public static extern bool DeleteObject(IntPtr item);
        [DllImport("gdi32.dll")] public static extern bool DeleteDC(IntPtr dc);
    }
}
