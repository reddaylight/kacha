using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.Linq;
using System.Windows.Forms;
using Kacha.App.Capture;
using Kacha.App.LongCapture;
using Kacha.App.Native;
using Kacha.App.Pin;
using Kacha.App.Recording;
using Kacha.App.UI;
using Kacha.Core.Engines;
using Kacha.Core.Models;

namespace Kacha.App;

internal static class Program
{
    [STAThread]
    private static void Main()
    {
        Application.SetHighDpiMode(HighDpiMode.PerMonitorV2);
        Application.EnableVisualStyles();
        Application.SetCompatibleTextRenderingDefault(false);
        Application.Run(new KachaTrayContext());
    }
}

internal sealed class KachaTrayContext : ApplicationContext
{
    private readonly NotifyIcon _tray;
    private readonly GlobalHotkeyHost _hotkeys = new();
    private bool _overlayOpen;
    private LongCaptureController? _longCapture;
    private ScreenRecorderController? _recorder;

    public KachaTrayContext()
    {
        _tray = new NotifyIcon
        {
            Icon = Win32Interop.LoadAppIcon(),
            Text = "Kacha 咔嚓 — 跨平台截图 · 贴图 · OCR · AI · 录屏",
            Visible = true,
            ContextMenuStrip = BuildTrayMenu()
        };
        _tray.DoubleClick += (_, _) => StartCapture(CapturePurpose.Standard);

        RegisterHotkeys();
        var cfg = ConfigStore.Shared.Config;
        _tray.ShowBalloonTip(2200, "Kacha 咔嚓已就绪", $"按 {cfg.CaptureShortcut.Label} 截屏，{cfg.PinClipboardShortcut.Label} 贴图，{cfg.RecordShortcut.Label} 录屏", ToolTipIcon.Info);
    }

    private void RegisterHotkeys()
    {
        var cfg = ConfigStore.Shared.Config;
        _hotkeys.Register(1, cfg.CaptureShortcut.Modifiers, (Keys)cfg.CaptureShortcut.KeyCode, () => StartCapture(CapturePurpose.Standard));
        _hotkeys.Register(2, cfg.PinClipboardShortcut.Modifiers, (Keys)cfg.PinClipboardShortcut.KeyCode, PinFromClipboard);
        _hotkeys.Register(3, cfg.LongCaptureShortcut.Modifiers, (Keys)cfg.LongCaptureShortcut.KeyCode, () => StartCapture(CapturePurpose.LongCapture));
        _hotkeys.Register(4, cfg.RecordShortcut.Modifiers, (Keys)cfg.RecordShortcut.KeyCode, () => StartCapture(CapturePurpose.Record));
        _hotkeys.Register(5, cfg.QuickOcrShortcut.Modifiers, (Keys)cfg.QuickOcrShortcut.KeyCode, () => StartCapture(CapturePurpose.QuickOcr));
        _hotkeys.Register(6, cfg.TogglePinsShortcut.Modifiers, (Keys)cfg.TogglePinsShortcut.KeyCode, () => PinManager.Shared.ToggleHideAll());
    }

    private void ReloadShortcutsAndMenu()
    {
        RegisterHotkeys();
        _tray.ContextMenuStrip = BuildTrayMenu();
    }

    private ContextMenuStrip BuildTrayMenu()
    {
        var cfg = ConfigStore.Shared.Config;
        var m = new ContextMenuStrip();
        m.Items.Add($"截屏与标注 ({cfg.CaptureShortcut.Label})", null, (_, _) => StartCapture(CapturePurpose.Standard));
        m.Items.Add($"滚动长截图 ({cfg.LongCaptureShortcut.Label})", null, (_, _) => StartCapture(CapturePurpose.LongCapture));
        m.Items.Add($"区域录屏 / GIF / MP4 ({cfg.RecordShortcut.Label})", null, (_, _) => StartCapture(CapturePurpose.Record));
        m.Items.Add($"快捷离线 OCR ({cfg.QuickOcrShortcut.Label})", null, (_, _) => StartCapture(CapturePurpose.QuickOcr));
        m.Items.Add($"贴图剪贴板 ({cfg.PinClipboardShortcut.Label})", null, (_, _) => PinFromClipboard());
        m.Items.Add(new ToolStripSeparator());
        m.Items.Add($"显示 / 隐藏全部贴图 ({cfg.TogglePinsShortcut.Label})", null, (_, _) => PinManager.Shared.ToggleHideAll());
        m.Items.Add("视觉 Diff 对比最近 2 张贴图", null, (_, _) => DiffTopTwoPins());
        m.Items.Add("恢复穿透贴图鼠标交互", null, (_, _) => PinManager.Shared.DisableAllClickThrough());
        m.Items.Add("关闭全部贴图", null, (_, _) => PinManager.Shared.CloseAll());
        m.Items.Add(new ToolStripSeparator());
        m.Items.Add("截图历史库 (OCR 全文检索)...", null, (_, _) => OpenHistory());
        m.Items.Add("偏好设置与快捷键 / AI 配置...", null, (_, _) => new SettingsForm(ReloadShortcutsAndMenu).Show());
        m.Items.Add(new ToolStripSeparator());
        m.Items.Add("退出 Kacha", null, (_, _) => ExitThread());
        return m;
    }

    private void StartCapture(CapturePurpose purpose)
    {
        if (_overlayOpen) return;
        _overlayOpen = true;
        try
        {
            var vs = SystemInformation.VirtualScreen;
            using var snap = Win32Interop.CaptureRegion(vs);
            var windows = Win32Interop.EnumerateVisibleWindows(vs);
            using var overlay = new CaptureOverlayForm(vs, snap, windows, purpose);
            overlay.ShowDialog();
            HandleOutcome(overlay.Outcome);
        }
        finally
        {
            _overlayOpen = false;
        }
    }

    private void HandleOutcome(CaptureOutcome outcome)
    {
        switch (outcome.Action)
        {
            case CaptureActionKind.Cancel:
                break;
            case CaptureActionKind.CopiedColor:
                _tray.ShowBalloonTip(1500, "Kacha 吸色器", $"已复制色值: {outcome.ColorText}", ToolTipIcon.None);
                break;
            case CaptureActionKind.Copy when outcome.Image != null:
                Clipboard.SetImage(outcome.Image);
                HistoryStore.Shared.SaveCapture(outcome.Image);
                outcome.Image.Dispose();
                break;
            case CaptureActionKind.Save when outcome.Image != null:
                HistoryStore.Shared.SaveCapture(outcome.Image);
                SaveWithDialog(outcome.Image, outcome.SaveFormat);
                outcome.Image.Dispose();
                break;
            case CaptureActionKind.Pin when outcome.Image != null:
                HistoryStore.Shared.SaveCapture(outcome.Image);
                CreatePin(outcome.Image, outcome.ScreenRect);
                outcome.Image.Dispose();
                break;
            case CaptureActionKind.Ocr when outcome.Image != null:
                HistoryStore.Shared.SaveCapture(outcome.Image);
                OpenOcr(outcome.Image);
                outcome.Image.Dispose();
                break;
            case CaptureActionKind.ProAI when outcome.Image != null:
                HistoryStore.Shared.SaveCapture(outcome.Image);
                OpenProAI(outcome.Image, outcome.AIMode, null);
                outcome.Image.Dispose();
                break;
            case CaptureActionKind.Beautify when outcome.Image != null:
                HistoryStore.Shared.SaveCapture(outcome.Image);
                OpenBeautify(outcome.Image);
                outcome.Image.Dispose();
                break;
            case CaptureActionKind.LongCapture:
                _longCapture?.Dispose();
                _longCapture = new LongCaptureController(outcome.ScreenRect, (img, act) =>
                {
                    _longCapture = null;
                    if (img == null) return;
                    HistoryStore.Shared.SaveCapture(img);
                    if (act == LongCaptureFinishAction.Copy) Clipboard.SetImage(img);
                    else if (act == LongCaptureFinishAction.Pin) CreatePin(img, null);
                    else if (act == LongCaptureFinishAction.SavePdf) SaveWithDialog(img, ExportImageFormat.Pdf);
                    img.Dispose();
                });
                _longCapture.Start();
                break;
            case CaptureActionKind.Record:
                _recorder?.Dispose();
                _recorder = new ScreenRecorderController(outcome.ScreenRect, ConfigStore.Shared.Config.Recording, (frames, fps) =>
                {
                    _recorder = null;
                    new RecordingEditorForm(frames, fps).Show();
                });
                _recorder.Start();
                break;
        }
    }

    private void CreatePin(Bitmap image, Rectangle? rect)
    {
        var pin = new PinForm(image, rect)
        {
            OnRequestOcr = bmp => { OpenOcr(bmp); bmp.Dispose(); },
            OnRequestProAI = (bmp, mode, srcPin) => { OpenProAI(bmp, mode, srcPin); bmp.Dispose(); },
            OnRequestBeautify = bmp => { OpenBeautify(bmp); bmp.Dispose(); },
            OnRequestSave = (bmp, fmt) => { SaveWithDialog(bmp, fmt); bmp.Dispose(); },
            OnRequestDiff = (a, b) => new VisualDiffForm(a.CurrentImage, b.CurrentImage).Show(),
            OnPinClosed = p => PinManager.Shared.Pins.Remove(p)
        };
        PinManager.Shared.Pins.Add(pin);
        pin.Show();
    }

    private void PinFromClipboard()
    {
        if (Clipboard.ContainsImage() && Clipboard.GetImage() is Image img)
        {
            using var bmp = new Bitmap(img);
            CreatePin(bmp, null);
            return;
        }
        if (Clipboard.ContainsText())
        {
            string txt = Clipboard.GetText().Trim();
            if (!string.IsNullOrEmpty(txt))
            {
                using var card = RenderTextCard(txt);
                CreatePin(card, null);
            }
        }
    }

    private static Bitmap RenderTextCard(string text)
    {
        string clipped = text.Length > 2000 ? text[..2000] : text;
        using var font = new Font("Segoe UI", 12f);
        SizeF measured;
        using (var tmp = new Bitmap(1, 1))
        using (var g = Graphics.FromImage(tmp))
            measured = g.MeasureString(clipped, font, 520);

        int w = Math.Clamp((int)measured.Width + 40, 220, 560);
        int h = Math.Clamp((int)measured.Height + 36, 72, 760);
        var bmp = new Bitmap(w, h, PixelFormat.Format32bppArgb);
        using (var g = Graphics.FromImage(bmp))
        {
            g.Clear(Color.FromArgb(245, 24, 26, 34));
            using var b = new SolidBrush(Color.White);
            g.DrawString(clipped, font, b, new RectangleF(20, 18, w - 40, h - 36));
        }
        return bmp;
    }

    private void DiffTopTwoPins()
    {
        var pins = PinManager.Shared.Pins;
        if (pins.Count < 2)
        {
            _tray.ShowBalloonTip(1800, "视觉 Diff 对比", "请先在屏幕上贴出至少 2 张图片后再对比。", ToolTipIcon.Info);
            return;
        }
        new VisualDiffForm(pins[^2].CurrentImage, pins[^1].CurrentImage).Show();
    }

    private void OpenOcr(Bitmap image) =>
        new OcrResultForm(image, (img, mode) => { OpenProAI(img, mode, null); img.Dispose(); }).Show();

    private void OpenProAI(Bitmap image, ProAITaskMode mode, PinForm? srcPin) =>
        new ProAIWorkspaceForm(image, mode, srcPin, img => { CreatePin(img, null); img.Dispose(); }, () => new SettingsForm(ReloadShortcutsAndMenu).Show()).Show();

    private void OpenBeautify(Bitmap image) =>
        new BeautifyForm(image, img => { CreatePin(img, null); img.Dispose(); }, (img, fmt) => { SaveWithDialog(img, fmt); img.Dispose(); }).Show();

    private void OpenHistory() =>
        new HistoryForm(
            img => { CreatePin(img, null); img.Dispose(); },
            (img, mode) => { OpenProAI(img, mode, null); img.Dispose(); },
            img => { OpenBeautify(img); img.Dispose(); }
        ).Show();

    private static void SaveWithDialog(Bitmap image, ExportImageFormat fmt)
    {
        string ext = fmt switch { ExportImageFormat.Jpeg => "jpg", ExportImageFormat.Pdf => "pdf", _ => "png" };
        using var sfd = new SaveFileDialog
        {
            Filter = fmt switch
            {
                ExportImageFormat.Pdf => "PDF 文档|*.pdf",
                ExportImageFormat.Jpeg => "JPEG 图片|*.jpg",
                _ => "PNG 图片|*.png"
            },
            FileName = $"Kacha_{DateTime.Now:yyyyMMdd_HHmmss}.{ext}"
        };
        if (sfd.ShowDialog() == DialogResult.OK)
            ImageRenderer.SaveBitmap(image, sfd.FileName, fmt);
    }

    protected override void ExitThreadCore()
    {
        _tray.Visible = false;
        _tray.Dispose();
        _hotkeys.Dispose();
        _longCapture?.Dispose();
        _recorder?.Dispose();
        PinManager.Shared.CloseAll();
        base.ExitThreadCore();
    }
}
