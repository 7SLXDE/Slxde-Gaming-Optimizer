using System;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Interop;

namespace SlxdeOptimizer.App.Services;

internal static class WindowTitleBarService
{
    private const int DwmwaUseImmersiveDarkMode = 20;
    private const int DwmwaUseImmersiveDarkModeBefore20H1 = 19;
    private const int DwmwaWindowCornerPreference = 33;
    private const int DwmwaBorderColor = 34;
    private const int DwmwaCaptionColor = 35;
    private const int DwmwaTextColor = 36;

    public static void Apply(Window window)
    {
        window.SourceInitialized += (_, _) => ApplyToHandle(new WindowInteropHelper(window).Handle);
    }

    private static void ApplyToHandle(IntPtr handle)
    {
        if (handle == IntPtr.Zero || !OperatingSystem.IsWindows()) return;

        int enabled = 1;
        if (DwmSetWindowAttribute(handle, DwmwaUseImmersiveDarkMode, ref enabled, sizeof(int)) != 0)
        {
            DwmSetWindowAttribute(handle, DwmwaUseImmersiveDarkModeBefore20H1, ref enabled, sizeof(int));
        }

        // Ask Windows 11 to round the real top-level window. This is needed for
        // borderless WPF windows because CSS corner radii only affect web content.
        int roundedCorners = 2; // DWMWCP_ROUND
        DwmSetWindowAttribute(handle, DwmwaWindowCornerPreference, ref roundedCorners, sizeof(int));

        // COLORREF values are 0x00BBGGRR. These match the purple-black app shell.
        int captionColor = 0x00170A10; // #100A17
        int borderColor = 0x00592A3B;  // #3B2A59
        int textColor = 0x00F8F4FC;    // #FCF4F8
        DwmSetWindowAttribute(handle, DwmwaCaptionColor, ref captionColor, sizeof(int));
        DwmSetWindowAttribute(handle, DwmwaBorderColor, ref borderColor, sizeof(int));
        DwmSetWindowAttribute(handle, DwmwaTextColor, ref textColor, sizeof(int));
    }

    [DllImport("dwmapi.dll")]
    private static extern int DwmSetWindowAttribute(IntPtr hwnd, int attribute, ref int value, int valueSize);
}
