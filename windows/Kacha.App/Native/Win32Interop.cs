using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text;
using System.Windows.Forms;

namespace Kacha.App.Native;

public sealed record DetectedWindow(IntPtr Handle, string Title, Rectangle Bounds);

public static class Win32Interop
{
    public const int WM_HOTKEY = 0x0312;
    public const uint MOD_ALT = 0x0001;
    public const uint MOD_CONTROL = 0x0002;
    public const uint MOD_SHIFT = 0x0004;
    public const uint MOD_NOREPEAT = 0x4000;

    private const int GWL_EXSTYLE = -20;
    private const int WS_EX_LAYERED = 0x80000;
    private const int WS_EX_TRANSPARENT = 0x20;
    private const int DWMWA_EXTENDED_FRAME_BOUNDS = 9;
    private const int DWMWA_CLOAKED = 14;

    [DllImport("user32.dll", SetLastError = true)]
    public static extern bool RegisterHotKey(IntPtr hWnd, int id, uint fsModifiers, uint vk);

    [DllImport("user32.dll", SetLastError = true)]
    public static extern bool UnregisterHotKey(IntPtr hWnd, int id);

    [DllImport("user32.dll")]
    private static extern int GetWindowLong(IntPtr hWnd, int nIndex);

    [DllImport("user32.dll")]
    private static extern int SetWindowLong(IntPtr hWnd, int nIndex, int dwNewLong);

    [DllImport("user32.dll")]
    private static extern bool EnumWindows(EnumWindowsProc lpEnumFunc, IntPtr lParam);
    private delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);

    [DllImport("user32.dll")]
    private static extern bool IsWindowVisible(IntPtr hWnd);

    [DllImport("user32.dll")]
    private static extern bool IsIconic(IntPtr hWnd);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern int GetWindowText(IntPtr hWnd, StringBuilder lpString, int nMaxCount);

    [DllImport("user32.dll")]
    private static extern int GetWindowTextLength(IntPtr hWnd);

    [DllImport("user32.dll")]
    private static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint lpdwProcessId);

    [DllImport("user32.dll")]
    private static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);

    [DllImport("dwmapi.dll")]
    private static extern int DwmGetWindowAttribute(IntPtr hwnd, int dwAttribute, out RECT pvAttribute, int cbAttribute);

    [DllImport("dwmapi.dll")]
    private static extern int DwmGetWindowAttribute(IntPtr hwnd, int dwAttribute, out int pvAttribute, int cbAttribute);

    [StructLayout(LayoutKind.Sequential)]
    private struct RECT { public int Left, Top, Right, Bottom; }

    public static void SetClickThrough(IntPtr hwnd, bool enabled)
    {
        int ex = GetWindowLong(hwnd, GWL_EXSTYLE);
        if (enabled) ex |= WS_EX_LAYERED | WS_EX_TRANSPARENT;
        else ex &= ~WS_EX_TRANSPARENT;
        SetWindowLong(hwnd, GWL_EXSTYLE, ex);
    }

    public static List<DetectedWindow> EnumerateVisibleWindows(Rectangle virtualScreen)
    {
        uint myPid = (uint)Environment.ProcessId;
        var list = new List<DetectedWindow>();

        EnumWindows((hWnd, _) =>
        {
            if (!IsWindowVisible(hWnd) || IsIconic(hWnd)) return true;
            GetWindowThreadProcessId(hWnd, out uint pid);
            if (pid == myPid) return true;

            if (DwmGetWindowAttribute(hWnd, DWMWA_CLOAKED, out int cloaked, sizeof(int)) == 0 && cloaked != 0)
                return true;

            RECT r;
            if (DwmGetWindowAttribute(hWnd, DWMWA_EXTENDED_FRAME_BOUNDS, out r, Marshal.SizeOf<RECT>()) != 0)
            {
                if (!GetWindowRect(hWnd, out r)) return true;
            }
            var rect = Rectangle.FromLTRB(r.Left, r.Top, r.Right, r.Bottom);
            rect.Intersect(virtualScreen);
            if (rect.Width < 36 || rect.Height < 36) return true;

            int len = GetWindowTextLength(hWnd);
            var sb = new StringBuilder(len + 1);
            if (len > 0) GetWindowText(hWnd, sb, sb.Capacity);
            string title = sb.ToString();
            if (string.IsNullOrWhiteSpace(title)) return true;

            // Convert global screen rect -> virtualScreen local coords
            var local = new Rectangle(rect.X - virtualScreen.X, rect.Y - virtualScreen.Y, rect.Width, rect.Height);
            list.Add(new DetectedWindow(hWnd, title, local));
            return true;
        }, IntPtr.Zero);

        return list;
    }

    public static Bitmap CaptureRegion(Rectangle screenRect)
    {
        var bmp = new Bitmap(Math.Max(1, screenRect.Width), Math.Max(1, screenRect.Height), PixelFormat.Format32bppArgb);
        using var g = Graphics.FromImage(bmp);
        g.CopyFromScreen(screenRect.Left, screenRect.Top, 0, 0, screenRect.Size, CopyPixelOperation.SourceCopy);
        return bmp;
    }

    public static Icon LoadAppIcon()
    {
        try
        {
            var asm = typeof(Win32Interop).Assembly;
            var resName = asm.GetManifestResourceNames().FirstOrDefault(n => n.EndsWith("kacha.ico", StringComparison.OrdinalIgnoreCase));
            if (resName != null)
            {
                using var s = asm.GetManifestResourceStream(resName);
                if (s != null) return new Icon(s);
            }
        }
        catch { }
        return SystemIcons.Application;
    }
}

public sealed class GlobalHotkeyHost : NativeWindow, IDisposable
{
    private readonly Dictionary<int, Action> _handlers = new();

    public GlobalHotkeyHost()
    {
        CreateHandle(new CreateParams());
    }

    public void Register(int id, uint modifiers, Keys key, Action handler)
    {
        Win32Interop.UnregisterHotKey(Handle, id);
        _handlers[id] = handler;
        Win32Interop.RegisterHotKey(Handle, id, modifiers | Win32Interop.MOD_NOREPEAT, (uint)key);
    }

    protected override void WndProc(ref Message m)
    {
        if (m.Msg == Win32Interop.WM_HOTKEY)
        {
            int id = m.WParam.ToInt32();
            if (_handlers.TryGetValue(id, out var action))
                action();
        }
        base.WndProc(ref m);
    }

    public void Dispose()
    {
        foreach (var id in _handlers.Keys)
            Win32Interop.UnregisterHotKey(Handle, id);
        DestroyHandle();
    }
}

/// <summary>
/// Low-level Win32 keyboard & mouse hook for real-time Keystroke HUD and Mouse Click Ripple overlays during recording.
/// </summary>
public sealed class GlobalInputHook : IDisposable
{
    private const int WH_KEYBOARD_LL = 13;
    private const int WH_MOUSE_LL = 14;
    private const int WM_KEYDOWN = 0x0100;
    private const int WM_SYSKEYDOWN = 0x0104;
    private const int WM_LBUTTONDOWN = 0x0201;
    private const int WM_RBUTTONDOWN = 0x0204;

    private delegate IntPtr HookProc(int nCode, IntPtr wParam, IntPtr lParam);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern IntPtr SetWindowsHookEx(int idHook, HookProc lpfn, IntPtr hMod, uint dwThreadId);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool UnhookWindowsHookEx(IntPtr hhk);

    [DllImport("user32.dll")]
    private static extern IntPtr CallNextHookEx(IntPtr hhk, int nCode, IntPtr wParam, IntPtr lParam);

    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)]
    private static extern IntPtr GetModuleHandle(string? lpModuleName);

    [StructLayout(LayoutKind.Sequential)]
    private struct POINT { public int x, y; }

    [StructLayout(LayoutKind.Sequential)]
    private struct MSLLHOOKSTRUCT { public POINT pt; public uint mouseData, flags, time; public IntPtr dwExtraInfo; }

    private IntPtr _kbHook = IntPtr.Zero;
    private IntPtr _msHook = IntPtr.Zero;
    private readonly HookProc _kbProc;
    private readonly HookProc _msProc;

    public event Action<string>? KeyPressed;
    public event Action<Point, bool>? MouseClicked;

    public GlobalInputHook()
    {
        _kbProc = KeyboardCallback;
        _msProc = MouseCallback;
    }

    public void Start()
    {
        IntPtr mod = GetModuleHandle(null);
        _kbHook = SetWindowsHookEx(WH_KEYBOARD_LL, _kbProc, mod, 0);
        _msHook = SetWindowsHookEx(WH_MOUSE_LL, _msProc, mod, 0);
    }

    private IntPtr KeyboardCallback(int nCode, IntPtr wParam, IntPtr lParam)
    {
        if (nCode >= 0 && (wParam == (IntPtr)WM_KEYDOWN || wParam == (IntPtr)WM_SYSKEYDOWN))
        {
            int vk = Marshal.ReadInt32(lParam);
            var key = (Keys)vk;
            string label = FormatKey(key);
            if (!string.IsNullOrEmpty(label))
                KeyPressed?.Invoke(label);
        }
        return CallNextHookEx(_kbHook, nCode, wParam, lParam);
    }

    private IntPtr MouseCallback(int nCode, IntPtr wParam, IntPtr lParam)
    {
        if (nCode >= 0 && (wParam == (IntPtr)WM_LBUTTONDOWN || wParam == (IntPtr)WM_RBUTTONDOWN))
        {
            var info = Marshal.PtrToStructure<MSLLHOOKSTRUCT>(lParam);
            MouseClicked?.Invoke(new Point(info.pt.x, info.pt.y), wParam == (IntPtr)WM_RBUTTONDOWN);
        }
        return CallNextHookEx(_msHook, nCode, wParam, lParam);
    }

    private static string FormatKey(Keys key)
    {
        if (key is Keys.LControlKey or Keys.RControlKey or Keys.LShiftKey or Keys.RShiftKey or Keys.LMenu or Keys.RMenu or Keys.LWin or Keys.RWin)
            return "";
        var mods = Control.ModifierKeys;
        var parts = new List<string>();
        if (mods.HasFlag(Keys.Control)) parts.Add("Ctrl");
        if (mods.HasFlag(Keys.Alt)) parts.Add("Alt");
        if (mods.HasFlag(Keys.Shift)) parts.Add("Shift");
        parts.Add(key switch
        {
            Keys.Return => "Enter",
            Keys.Escape => "Esc",
            Keys.Back => "⌫",
            Keys.Space => "Space",
            Keys.Tab => "Tab",
            Keys.Left => "←",
            Keys.Right => "→",
            Keys.Up => "↑",
            Keys.Down => "↓",
            _ => key.ToString()
        });
        return string.Join("+", parts);
    }

    public void Dispose()
    {
        if (_kbHook != IntPtr.Zero) { UnhookWindowsHookEx(_kbHook); _kbHook = IntPtr.Zero; }
        if (_msHook != IntPtr.Zero) { UnhookWindowsHookEx(_msHook); _msHook = IntPtr.Zero; }
    }
}

/// <summary>Zero-dependency looping GIF89a writer + ffmpeg high-quality palette GIF/MP4 exporter.</summary>
public static class WindowsMediaExporter
{
    public static string? FindFfmpeg()
    {
        var pathEnv = Environment.GetEnvironmentVariable("PATH") ?? "";
        foreach (var dir in pathEnv.Split(Path.PathSeparator))
        {
            var cand = Path.Combine(dir.Trim(), "ffmpeg.exe");
            if (File.Exists(cand)) return cand;
        }
        return null;
    }

    public static void ExportFrames(IReadOnlyList<Bitmap> frames, int fps, string outPath, bool isMp4)
    {
        if (frames.Count == 0) throw new InvalidOperationException("没有可导出的录制帧");
        var ffmpeg = FindFfmpeg();
        if (ffmpeg != null)
        {
            ExportViaFfmpeg(ffmpeg, frames, fps, outPath, isMp4);
            return;
        }
        if (isMp4)
            throw new InvalidOperationException("导出 MP4 需要安装 ffmpeg（建议安装后加入 PATH，或直接选择 GIF 格式零依赖导出）。");

        WriteSimpleAnimatedGif(frames, fps, outPath);
    }

    private static void ExportViaFfmpeg(string ffmpeg, IReadOnlyList<Bitmap> frames, int fps, string outPath, bool isMp4)
    {
        string tempDir = Path.Combine(Path.GetTempPath(), $"kacha-rec-{Guid.NewGuid():N}");
        Directory.CreateDirectory(tempDir);
        try
        {
            for (int i = 0; i < frames.Count; i++)
                frames[i].Save(Path.Combine(tempDir, $"frame_{i:D5}.png"), ImageFormat.Png);

            string inputPattern = Path.Combine(tempDir, "frame_%05d.png");
            string args = isMp4
                ? $"-y -framerate {fps} -i \"{inputPattern}\" -vf \"scale=trunc(iw/2)*2:trunc(ih/2)*2\" -c:v libx264 -pix_fmt yuv420p -movflags +faststart \"{outPath}\""
                : $"-y -framerate {fps} -i \"{inputPattern}\" -vf \"split[s0][s1];[s0]palettegen=stats_mode=diff[p];[s1][p]paletteuse=dither=bayer:bayer_scale=3\" \"{outPath}\"";

            var psi = new ProcessStartInfo(ffmpeg, args)
            {
                UseShellExecute = false,
                CreateNoWindow = true,
                RedirectStandardError = true
            };
            using var proc = Process.Start(psi)!;
            string err = proc.StandardError.ReadToEnd();
            proc.WaitForExit();
            if (proc.ExitCode != 0)
                throw new InvalidOperationException($"ffmpeg 导出失败: {err[^Math.Min(err.Length, 200)..]}");
        }
        finally
        {
            try { Directory.Delete(tempDir, true); } catch { }
        }
    }

    /// <summary>Combines GDI+ per-frame GIF streams into a standard looping GIF89a animation with zero external dependencies.</summary>
    private static void WriteSimpleAnimatedGif(IReadOnlyList<Bitmap> frames, int fps, string outPath)
    {
        ushort delayCs = (ushort)Math.Max(2, Math.Round(100.0 / Math.Max(1, fps)));
        using var fs = File.Create(outPath);
        using var bw = new BinaryWriter(fs);

        for (int i = 0; i < frames.Count; i++)
        {
            using var ms = new MemoryStream();
            frames[i].Save(ms, ImageFormat.Gif);
            byte[] gif = ms.ToArray();
            if (gif.Length < 14) continue;

            if (i == 0)
            {
                // Header + Logical Screen Descriptor
                bw.Write(gif, 0, 13);
                // Write Global Color Table if present
                int gctStart = 13;
                int gctLen = (gif[10] & 0x80) != 0 ? 3 * (1 << ((gif[10] & 0x07) + 1)) : 0;
                if (gctLen > 0) bw.Write(gif, gctStart, gctLen);
                // NETSCAPE2.0 Infinite Loop Extension
                bw.Write(new byte[] { 0x21, 0xFF, 0x0B, (byte)'N', (byte)'E', (byte)'T', (byte)'S', (byte)'C', (byte)'A', (byte)'P', (byte)'E', (byte)'2', (byte)'.', (byte)'0', 0x03, 0x01, 0x00, 0x00, 0x00 });
            }

            // Graphic Control Extension (frame delay)
            bw.Write(new byte[] { 0x21, 0xF9, 0x04, 0x04, (byte)(delayCs & 0xFF), (byte)(delayCs >> 8), 0x00, 0x00 });

            // Locate Image Descriptor (0x2C) and inject Local Color Table from frame's GCT
            int gctSize = (gif[10] & 0x80) != 0 ? 3 * (1 << ((gif[10] & 0x07) + 1)) : 0;
            int idx = 13 + gctSize;
            while (idx < gif.Length && gif[idx] != 0x2C) idx++;
            if (idx + 10 >= gif.Length) continue;

            // Image descriptor (10 bytes), set local color table flag using original GCT
            byte[] desc = new byte[10];
            Array.Copy(gif, idx, desc, 0, 10);
            if (gctSize > 0)
            {
                desc[9] = (byte)((desc[9] & 0x78) | 0x80 | (gif[10] & 0x07));
                bw.Write(desc);
                bw.Write(gif, 13, gctSize);
            }
            else
            {
                bw.Write(desc);
            }
            // Write LZW raster payload up to trailing 0x3B terminator
            int dataStart = idx + 10;
            int dataEnd = gif.Length - 1;
            if (dataEnd > dataStart) bw.Write(gif, dataStart, dataEnd - dataStart);
        }
        bw.Write((byte)0x3B); // GIF Trailer
    }
}
