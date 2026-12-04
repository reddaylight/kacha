using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Windows.Forms;
using Kacha.App.Native;
using Kacha.Core.Engines;

namespace Kacha.App.LongCapture;

public enum LongCaptureFinishAction { Cancel, Copy, Pin, SavePdf }

public sealed class LongCaptureController : IDisposable
{
    private readonly Rectangle _captureRect;
    private readonly Action<Bitmap?, LongCaptureFinishAction> _onComplete;
    private LongScreenshotStitcher _stitcher;
    private readonly Timer _timer = new() { Interval = 280 };
    private bool _paused;

    private readonly Form _borderForm;
    private readonly Form _hudForm;
    private readonly PictureBox _previewBox = new() { Dock = DockStyle.Fill, SizeMode = PictureBoxSizeMode.Zoom, BackColor = Color.FromArgb(24, 24, 30) };
    private readonly Label _infoLabel = new() { Dock = DockStyle.Bottom, Height = 24, TextAlign = ContentAlignment.MiddleCenter };

    public LongCaptureController(Rectangle captureRect, Action<Bitmap?, LongCaptureFinishAction> onComplete)
    {
        _captureRect = captureRect;
        _onComplete = onComplete;
        _stitcher = new LongScreenshotStitcher(StitchDirection.Vertical);

        _borderForm = new BorderOverlayForm(captureRect, Color.MediumSpringGreen, dashed: true);
        _hudForm = BuildHudForm();

        _timer.Tick += (_, _) => CaptureTick(force: false);
    }

    public void Start()
    {
        _borderForm.Show();
        _hudForm.Show();
        CaptureTick(force: true);
        _timer.Start();
    }

    private Form BuildHudForm()
    {
        var wa = Screen.PrimaryScreen?.WorkingArea ?? new Rectangle(0, 0, 1440, 900);
        int px = _captureRect.Right + 14;
        if (px + 270 > wa.Right) px = Math.Max(wa.Left + 8, _captureRect.Left - 284);
        int py = Math.Clamp(_captureRect.Top, wa.Top + 10, Math.Max(wa.Top + 10, wa.Bottom - 440));

        var f = new Form
        {
            Text = "长截图实时拼接",
            FormBorderStyle = FormBorderStyle.FixedToolWindow,
            TopMost = true,
            StartPosition = FormStartPosition.Manual,
            Location = new Point(px, py),
            Size = new Size(270, 430)
        };

        var top = new FlowLayoutPanel { Dock = DockStyle.Top, Height = 36, Padding = new Padding(4) };
        var dirBox = new ComboBox { DropDownStyle = ComboBoxStyle.DropDownList, Width = 78 };
        dirBox.Items.AddRange(new object[] { "纵向滚动", "横向滚动" });
        dirBox.SelectedIndex = 0;
        dirBox.SelectedIndexChanged += (_, _) =>
        {
            _stitcher.Dispose();
            _stitcher = new LongScreenshotStitcher(dirBox.SelectedIndex == 0 ? StitchDirection.Vertical : StitchDirection.Horizontal);
            CaptureTick(force: true);
        };

        var pauseBtn = new Button { Text = "暂停", Width = 54 };
        pauseBtn.Click += (_, _) => { _paused = !_paused; pauseBtn.Text = _paused ? "继续" : "暂停"; };
        var snapBtn = new Button { Text = "抓一帧", Width = 62 };
        snapBtn.Click += (_, _) => CaptureTick(force: true);
        top.Controls.AddRange(new Control[] { dirBox, pauseBtn, snapBtn });

        var bottom = new FlowLayoutPanel { Dock = DockStyle.Bottom, Height = 40, Padding = new Padding(4) };
        var cancelBtn = new Button { Text = "取消", Width = 48 };
        var pinBtn = new Button { Text = "贴图", Width = 50 };
        var pdfBtn = new Button { Text = "PDF", Width = 46 };
        var copyBtn = new Button { Text = "完成复制", Width = 80, BackColor = Color.FromArgb(22, 163, 74), ForeColor = Color.White, FlatStyle = FlatStyle.Flat };

        cancelBtn.Click += (_, _) => Finish(LongCaptureFinishAction.Cancel);
        pinBtn.Click += (_, _) => Finish(LongCaptureFinishAction.Pin);
        pdfBtn.Click += (_, _) => Finish(LongCaptureFinishAction.SavePdf);
        copyBtn.Click += (_, _) => Finish(LongCaptureFinishAction.Copy);
        bottom.Controls.AddRange(new Control[] { cancelBtn, pinBtn, pdfBtn, copyBtn });

        f.Controls.Add(_previewBox);
        f.Controls.Add(_infoLabel);
        f.Controls.Add(top);
        f.Controls.Add(bottom);
        f.FormClosed += (_, _) => { if (_timer.Enabled) Finish(LongCaptureFinishAction.Cancel); };
        return f;
    }

    private void CaptureTick(bool force)
    {
        if (_paused && !force) return;
        using var frame = Win32Interop.CaptureRegion(_captureRect);
        var step = _stitcher.AddFrame(frame);
        if (step.DidAppend)
        {
            var prev = _previewBox.Image;
            _previewBox.Image = _stitcher.CurrentImageCopy();
            prev?.Dispose();
            _infoLabel.Text = $"{step.TotalWidth} × {step.TotalHeight} px · 已拼接 {_stitcher.FrameCount} 帧";
        }
    }

    private void Finish(LongCaptureFinishAction action)
    {
        _timer.Stop();
        var result = action == LongCaptureFinishAction.Cancel ? null : _stitcher.CurrentImageCopy();
        Dispose();
        _onComplete(result, action);
    }

    public void Dispose()
    {
        _timer.Stop();
        _timer.Dispose();
        if (!_borderForm.IsDisposed) _borderForm.Close();
        if (!_hudForm.IsDisposed) _hudForm.Close();
        _previewBox.Image?.Dispose();
        _stitcher.Dispose();
    }
}

internal sealed class BorderOverlayForm : Form
{
    private readonly Color _color;
    private readonly bool _dashed;

    public BorderOverlayForm(Rectangle innerRect, Color color, bool dashed)
    {
        _color = color;
        _dashed = dashed;
        FormBorderStyle = FormBorderStyle.None;
        TopMost = true;
        ShowInTaskbar = false;
        StartPosition = FormStartPosition.Manual;
        Bounds = Rectangle.Inflate(innerRect, 4, 4);
        BackColor = Color.Magenta;
        TransparencyKey = Color.Magenta;
    }

    protected override void OnShown(EventArgs e)
    {
        base.OnShown(e);
        Win32Interop.SetClickThrough(Handle, true);
    }

    protected override void OnPaint(PaintEventArgs e)
    {
        using var pen = new Pen(_color, 3f);
        if (_dashed) pen.DashStyle = DashStyle.Dash;
        e.Graphics.DrawRectangle(pen, 2, 2, Width - 5, Height - 5);
    }
}
