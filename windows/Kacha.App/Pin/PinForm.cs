using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Imaging;
using System.Linq;
using System.Windows.Forms;
using Kacha.App.Native;
using Kacha.Core.Engines;
using Kacha.Core.Models;

namespace Kacha.App.Pin;

public sealed class PinForm : Form
{
    public string PinId { get; } = Guid.NewGuid().ToString();
    public Bitmap OriginalImage { get; private set; }
    public Bitmap CurrentImage { get; private set; }
    private Bitmap? _translatedImage;
    private bool _showingTranslation;
    private bool _isCollapsed;
    private Size _expandedSize;
    private bool _isGrayscale;
    public bool IsClickThrough { get; private set; }

    private Point _dragStart;
    private bool _dragging;
    private bool _isHovering;
    private string? _transientBadge;
    private readonly Timer _badgeTimer = new() { Interval = 1100 };
    private Panel? _hoverBar;

    public Action<Bitmap>? OnRequestOcr;
    public Action<Bitmap, ProAITaskMode, PinForm>? OnRequestProAI;
    public Action<Bitmap>? OnRequestBeautify;
    public Action<Bitmap, ExportImageFormat>? OnRequestSave;
    public Action<PinForm, PinForm>? OnRequestDiff;
    public Action<PinForm>? OnPinClosed;

    public PinForm(Bitmap image, Rectangle? initialRect)
    {
        OriginalImage = (Bitmap)image.Clone();
        CurrentImage = (Bitmap)image.Clone();

        FormBorderStyle = FormBorderStyle.None;
        TopMost = true;
        ShowInTaskbar = false;
        DoubleBuffered = true;
        StartPosition = FormStartPosition.Manual;

        if (initialRect.HasValue && initialRect.Value.Width >= 40 && initialRect.Value.Height >= 40)
        {
            Bounds = initialRect.Value;
        }
        else
        {
            var wa = Screen.PrimaryScreen?.WorkingArea ?? new Rectangle(0, 0, 1440, 900);
            double ratio = Math.Min(1.0, Math.Min(760.0 / image.Width, 600.0 / image.Height));
            int w = Math.Max(80, (int)(image.Width * ratio));
            int h = Math.Max(60, (int)(image.Height * ratio));
            Bounds = new Rectangle(wa.Left + (wa.Width - w) / 2, wa.Top + (wa.Height - h) / 2, w, h);
        }
        _expandedSize = Size;
        _badgeTimer.Tick += (_, _) => { _badgeTimer.Stop(); _transientBadge = null; Invalidate(); };
        SetupHoverBar();
    }

    private void SetupHoverBar()
    {
        var bar = new FlowLayoutPanel
        {
            BackColor = Color.FromArgb(230, 16, 18, 28),
            AutoSize = true,
            Padding = new Padding(4, 2, 4, 2),
            Visible = false,
            WrapContents = false
        };
        Button B(string text, Action act)
        {
            var b = new Button { Text = text, AutoSize = true, Height = 24, FlatStyle = FlatStyle.Flat, ForeColor = Color.White, BackColor = Color.FromArgb(40, 44, 60), Font = new Font("Segoe UI", 8f, FontStyle.Bold), Margin = new Padding(2) };
            b.FlatAppearance.BorderSize = 0;
            b.Click += (_, _) => act();
            return b;
        }
        bar.Controls.Add(B("复制", () => Clipboard.SetImage(CurrentImage)));
        bar.Controls.Add(B("OCR", () => OnRequestOcr?.Invoke((Bitmap)CurrentImage.Clone())));
        bar.Controls.Add(B("翻译", () => OnRequestProAI?.Invoke((Bitmap)CurrentImage.Clone(), ProAITaskMode.Translate, this)));
        bar.Controls.Add(B("美化", () => OnRequestBeautify?.Invoke((Bitmap)CurrentImage.Clone())));
        bar.Controls.Add(B("✕", Close));
        Controls.Add(bar);
        _hoverBar = bar;
    }

    private void PositionHoverBar()
    {
        if (_hoverBar == null) return;
        bool show = _isHovering && !IsClickThrough && !_isCollapsed && Width >= 230 && Height >= 80;
        _hoverBar.Visible = show;
        if (show) _hoverBar.Location = new Point(Math.Max(4, (Width - _hoverBar.Width) / 2), Math.Max(4, Height - _hoverBar.Height - 8));
    }

    private void ShowBadge(string txt)
    {
        _transientBadge = txt;
        _badgeTimer.Stop();
        _badgeTimer.Start();
        Invalidate();
    }

    protected override void OnMouseEnter(EventArgs e)
    {
        base.OnMouseEnter(e);
        _isHovering = true;
        PositionHoverBar();
        Invalidate();
    }

    protected override void OnMouseLeave(EventArgs e)
    {
        base.OnMouseLeave(e);
        if (!ClientRectangle.Contains(PointToClient(Cursor.Position)))
        {
            _isHovering = false;
            PositionHoverBar();
            Invalidate();
        }
    }

    public void ApplyInPlaceTranslation(Bitmap translated)
    {
        _translatedImage?.Dispose();
        _translatedImage = (Bitmap)translated.Clone();
        _showingTranslation = true;
        CurrentImage = _translatedImage;
        Invalidate();
    }

    public void SetClickThrough(bool enabled)
    {
        IsClickThrough = enabled;
        Win32Interop.SetClickThrough(Handle, enabled);
        Opacity = enabled ? Math.Min(Opacity, 0.72) : 1.0;
    }

    protected override void OnMouseDown(MouseEventArgs e)
    {
        base.OnMouseDown(e);
        if (e.Button == MouseButtons.Left)
        {
            _dragging = true;
            _dragStart = e.Location;
        }
        else if (e.Button == MouseButtons.Right)
        {
            BuildContextMenu().Show(this, e.Location);
        }
    }

    protected override void OnMouseMove(MouseEventArgs e)
    {
        base.OnMouseMove(e);
        if (_dragging)
            Location = new Point(Left + e.X - _dragStart.X, Top + e.Y - _dragStart.Y);
    }

    protected override void OnMouseUp(MouseEventArgs e)
    {
        base.OnMouseUp(e);
        _dragging = false;
    }

    protected override void OnMouseDoubleClick(MouseEventArgs e)
    {
        base.OnMouseDoubleClick(e);
        if (e.Button != MouseButtons.Left) return;
        if (!_isCollapsed)
        {
            _expandedSize = Size;
            _isCollapsed = true;
            Size = new Size(88, Math.Clamp((int)(88.0 * _expandedSize.Height / Math.Max(1, _expandedSize.Width)), 52, 88));
        }
        else
        {
            _isCollapsed = false;
            Size = _expandedSize;
        }
        Invalidate();
    }

    protected override void OnMouseWheel(MouseEventArgs e)
    {
        base.OnMouseWheel(e);
        if (Control.ModifierKeys.HasFlag(Keys.Alt))
        {
            Opacity = Math.Clamp(Opacity + (e.Delta > 0 ? 0.06 : -0.06), 0.15, 1.0);
            ShowBadge($"透明度 {(int)Math.Round(Opacity * 100)}%");
        }
        else if (!_isCollapsed)
        {
            double factor = e.Delta > 0 ? 1.07 : 0.93;
            int nw = Math.Clamp((int)(Width * factor), 60, 2600);
            int nh = Math.Clamp((int)(Height * factor), 45, 2000);
            int cx = Left + Width / 2, cy = Top + Height / 2;
            Bounds = new Rectangle(cx - nw / 2, cy - nh / 2, nw, nh);
            PositionHoverBar();
            ShowBadge($"{(int)Math.Round(nw * 100.0 / Math.Max(1, OriginalImage.Width))}%");
            Invalidate();
        }
    }

    protected override void OnKeyDown(KeyEventArgs e)
    {
        base.OnKeyDown(e);
        if (e.KeyCode == Keys.Escape) Close();
        else if (e.Control && e.KeyCode == Keys.C) Clipboard.SetImage(CurrentImage);
    }

    protected override void OnPaint(PaintEventArgs e)
    {
        var g = e.Graphics;
        g.InterpolationMode = System.Drawing.Drawing2D.InterpolationMode.HighQualityBicubic;
        if (_isGrayscale)
        {
            var cm = new ColorMatrix(new[]
            {
                new[] { 0.3f, 0.3f, 0.3f, 0f, 0f },
                new[] { 0.59f, 0.59f, 0.59f, 0f, 0f },
                new[] { 0.11f, 0.11f, 0.11f, 0f, 0f },
                new[] { 0f, 0f, 0f, 1f, 0f },
                new[] { 0f, 0f, 0f, 0f, 1f }
            });
            using var ia = new ImageAttributes();
            ia.SetColorMatrix(cm);
            g.DrawImage(CurrentImage, new Rectangle(0, 0, Width, Height), 0, 0, CurrentImage.Width, CurrentImage.Height, GraphicsUnit.Pixel, ia);
        }
        else
        {
            g.DrawImage(CurrentImage, 0, 0, Width, Height);
        }
        using var pen = new Pen(_isHovering ? Color.FromArgb(245, 114, 118, 252) : Color.FromArgb(120, 255, 255, 255), _isHovering ? 2.5f : 1f);
        g.DrawRectangle(pen, 0, 0, Width - 1, Height - 1);

        if (!string.IsNullOrEmpty(_transientBadge))
        {
            using var bf = new Font("Consolas", 9f, FontStyle.Bold);
            var sz = g.MeasureString(_transientBadge, bf);
            var br = new RectangleF(Width - sz.Width - 18, 10, sz.Width + 12, sz.Height + 6);
            using var bb = new SolidBrush(Color.FromArgb(225, 15, 17, 26));
            using var wb = new SolidBrush(Color.White);
            g.FillRectangle(bb, br);
            g.DrawString(_transientBadge, bf, wb, br.X + 6, br.Y + 3);
        }
    }

    private ContextMenuStrip BuildContextMenu()
    {
        var m = new ContextMenuStrip();
        m.Items.Add("复制图片 (Ctrl+C)", null, (_, _) => Clipboard.SetImage(CurrentImage));
        m.Items.Add("保存 PNG...", null, (_, _) => OnRequestSave?.Invoke((Bitmap)CurrentImage.Clone(), ExportImageFormat.Png));
        m.Items.Add("导出 PDF...", null, (_, _) => OnRequestSave?.Invoke((Bitmap)CurrentImage.Clone(), ExportImageFormat.Pdf));
        m.Items.Add(new ToolStripSeparator());
        m.Items.Add("离线 OCR 提取文字", null, (_, _) => OnRequestOcr?.Invoke((Bitmap)CurrentImage.Clone()));
        m.Items.Add("AI 翻译（支持就地替换贴图）", null, (_, _) => OnRequestProAI?.Invoke((Bitmap)CurrentImage.Clone(), ProAITaskMode.Translate, this));
        if (_translatedImage != null)
        {
            m.Items.Add(_showingTranslation ? "切换显示：原图" : "切换显示：就地译文", null, (_, _) =>
            {
                _showingTranslation = !_showingTranslation;
                CurrentImage = _showingTranslation ? _translatedImage! : OriginalImage;
                Invalidate();
            });
        }
        m.Items.Add("文档转 Markdown / Word", null, (_, _) => OnRequestProAI?.Invoke((Bitmap)CurrentImage.Clone(), ProAITaskMode.DocumentMarkdown, this));
        m.Items.Add("表格识别 CSV / Excel", null, (_, _) => OnRequestProAI?.Invoke((Bitmap)CurrentImage.Clone(), ProAITaskMode.TableCsv, this));
        m.Items.Add("LaTeX 公式识别", null, (_, _) => OnRequestProAI?.Invoke((Bitmap)CurrentImage.Clone(), ProAITaskMode.FormulaLaTeX, this));
        m.Items.Add("问截图 AI 副驾驶", null, (_, _) => OnRequestProAI?.Invoke((Bitmap)CurrentImage.Clone(), ProAITaskMode.AskCopilot, this));
        m.Items.Add("智能美化套壳", null, (_, _) => OnRequestBeautify?.Invoke((Bitmap)CurrentImage.Clone()));

        var others = PinManager.Shared.Pins.Where(p => p.PinId != PinId).ToList();
        if (others.Count > 0)
        {
            var diffMenu = new ToolStripMenuItem("视觉 Diff 对比另一张贴图");
            for (int i = 0; i < others.Count; i++)
            {
                var target = others[i];
                diffMenu.DropDownItems.Add($"对比贴图 #{i + 1} ({target.OriginalImage.Width}×{target.OriginalImage.Height})", null, (_, _) => OnRequestDiff?.Invoke(this, target));
            }
            m.Items.Add(diffMenu);
        }

        m.Items.Add(new ToolStripSeparator());
        m.Items.Add("顺时针旋转 90°", null, (_, _) =>
        {
            OriginalImage.RotateFlip(RotateFlipType.Rotate90FlipNone);
            CurrentImage = _showingTranslation && _translatedImage != null ? _translatedImage : OriginalImage;
            Size = new Size(Height, Width);
            Invalidate();
        });
        m.Items.Add("水平翻转", null, (_, _) => { OriginalImage.RotateFlip(RotateFlipType.RotateNoneFlipX); Invalidate(); });
        m.Items.Add(_isGrayscale ? "退出灰度对照" : "灰度对照模式", null, (_, _) => { _isGrayscale = !_isGrayscale; Invalidate(); });
        m.Items.Add(IsClickThrough ? "关闭鼠标穿透" : "开启鼠标穿透（描图参考）", null, (_, _) => SetClickThrough(!IsClickThrough));
        m.Items.Add(new ToolStripSeparator());
        m.Items.Add("关闭贴图 (Esc)", null, (_, _) => Close());
        return m;
    }

    protected override void OnFormClosed(FormClosedEventArgs e)
    {
        base.OnFormClosed(e);
        OnPinClosed?.Invoke(this);
        _badgeTimer.Dispose();
        OriginalImage.Dispose();
        if (!ReferenceEquals(CurrentImage, OriginalImage) && !ReferenceEquals(CurrentImage, _translatedImage))
            CurrentImage.Dispose();
        _translatedImage?.Dispose();
    }
}

public sealed class PinManager
{
    public static PinManager Shared { get; } = new();
    public List<PinForm> Pins { get; } = new();
    public bool AreHidden { get; private set; }

    public void ToggleHideAll()
    {
        AreHidden = !AreHidden;
        foreach (var p in Pins) p.Visible = !AreHidden;
    }

    public void DisableAllClickThrough()
    {
        foreach (var p in Pins.Where(x => x.IsClickThrough)) p.SetClickThrough(false);
    }

    public void CloseAll()
    {
        foreach (var p in Pins.ToList()) p.Close();
        Pins.Clear();
    }
}

public sealed class VisualDiffForm : Form
{
    private readonly Bitmap _imgA, _imgB;
    private readonly PictureBox _preview = new() { Dock = DockStyle.Fill, SizeMode = PictureBoxSizeMode.Zoom, BackColor = Color.FromArgb(24, 24, 30) };
    private readonly ComboBox _modeBox = new() { DropDownStyle = ComboBoxStyle.DropDownList, Width = 140 };
    private readonly TrackBar _slider = new() { Minimum = 0, Maximum = 100, Value = 50, Width = 220, TickStyle = TickStyle.None };
    private Bitmap? _rendered;

    public VisualDiffForm(Bitmap a, Bitmap b)
    {
        _imgA = (Bitmap)a.Clone();
        _imgB = (Bitmap)b.Clone();
        Text = "Kacha — 视觉 Diff 对比";
        Size = new Size(920, 640);
        StartPosition = FormStartPosition.CenterScreen;
        Icon = Win32Interop.LoadAppIcon();

        var top = new FlowLayoutPanel { Dock = DockStyle.Top, Height = 46, Padding = new Padding(8) };
        _modeBox.Items.AddRange(new object[] { "分屏拉杆", "像素差异高亮", "半透明叠影" });
        _modeBox.SelectedIndex = 0;
        _modeBox.SelectedIndexChanged += (_, _) => RefreshDiff();
        _slider.ValueChanged += (_, _) => RefreshDiff();

        var copyBtn = new Button { Text = "复制对比图", AutoSize = true };
        copyBtn.Click += (_, _) => { if (_rendered != null) Clipboard.SetImage(_rendered); };

        top.Controls.Add(_modeBox);
        top.Controls.Add(_slider);
        top.Controls.Add(copyBtn);
        Controls.Add(_preview);
        Controls.Add(top);
        RefreshDiff();
    }

    private void RefreshDiff()
    {
        var mode = _modeBox.SelectedIndex switch { 1 => VisualDiffMode.PixelHeatmap, 2 => VisualDiffMode.OnionSkin, _ => VisualDiffMode.SplitSlider };
        _rendered?.Dispose();
        _rendered = ImageRenderer.RenderVisualDiff(_imgA, _imgB, _slider.Value / 100.0, mode);
        _preview.Image = _rendered;
    }

    protected override void Dispose(bool disposing)
    {
        if (disposing) { _imgA.Dispose(); _imgB.Dispose(); _rendered?.Dispose(); }
        base.Dispose(disposing);
    }
}
