using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Linq;
using System.Windows.Forms;
using Kacha.App.LongCapture;
using Kacha.App.Native;
using Kacha.Core.Models;

namespace Kacha.App.Recording;

public sealed class ScreenRecorderController : IDisposable
{
    private readonly Rectangle _captureRect;
    private readonly RecordingConfig _cfg;
    private readonly Action<List<Bitmap>, int> _onFinished;

    private readonly BorderOverlayForm _border;
    private readonly EffectsOverlayForm _effects;
    private readonly Form _controlBar;
    private readonly GlobalInputHook _hook = new();
    private readonly Timer _captureTimer = new();
    private readonly Stopwatch _sw = new();
    private readonly List<Bitmap> _frames = new();
    private readonly Label _timeLabel = new() { ForeColor = Color.White, Font = new Font("Consolas", 10f, FontStyle.Bold), AutoSize = true };

    private bool _showKeystrokes;
    private bool _showClicks;
    private bool _stopped;

    public ScreenRecorderController(Rectangle captureRect, RecordingConfig cfg, Action<List<Bitmap>, int> onFinished)
    {
        _captureRect = captureRect;
        _cfg = cfg;
        _onFinished = onFinished;
        _showKeystrokes = cfg.ShowKeystrokeHud;
        _showClicks = cfg.ShowMouseClicks;

        _border = new BorderOverlayForm(captureRect, Color.Crimson, dashed: false);
        _effects = new EffectsOverlayForm(captureRect);
        _controlBar = BuildControlBar();

        _hook.KeyPressed += key =>
        {
            if (!_showKeystrokes) return;
            _effects.BeginInvoke(() => _effects.PushKeystroke(key));
        };
        _hook.MouseClicked += (pt, isRight) =>
        {
            if (!_showClicks || !_captureRect.Contains(pt)) return;
            var local = new Point(pt.X - _captureRect.X, pt.Y - _captureRect.Y);
            _effects.BeginInvoke(() => _effects.PushClick(local, isRight));
        };

        int fps = Math.Clamp(cfg.GifFps, 6, 24);
        _captureTimer.Interval = Math.Max(35, 1000 / fps);
        _captureTimer.Tick += (_, _) =>
        {
            _timeLabel.Text = $"● {_sw.Elapsed:mm\\:ss}";
            if (_frames.Count < 1200)
                _frames.Add(Win32Interop.CaptureRegion(_captureRect));
        };
    }

    public void Start()
    {
        _border.Show();
        _effects.Show();
        _controlBar.Show();
        _hook.Start();
        _sw.Start();
        _captureTimer.Start();
    }

    private Form BuildControlBar()
    {
        var wa = Screen.PrimaryScreen?.WorkingArea ?? new Rectangle(0, 0, 1440, 900);
        int bx = Math.Clamp(_captureRect.Left + (_captureRect.Width - 360) / 2, wa.Left + 8, wa.Right - 368);
        int by = _captureRect.Bottom + 10;
        if (by + 44 > wa.Bottom) by = Math.Max(wa.Top + 10, _captureRect.Top - 52);

        var f = new Form
        {
            FormBorderStyle = FormBorderStyle.None,
            TopMost = true,
            ShowInTaskbar = false,
            StartPosition = FormStartPosition.Manual,
            Location = new Point(bx, by),
            Size = new Size(370, 42),
            BackColor = Color.FromArgb(24, 25, 34)
        };

        var flow = new FlowLayoutPanel { Dock = DockStyle.Fill, Padding = new Padding(8, 6, 8, 6), WrapContents = false };
        _timeLabel.Text = "● 00:00";
        _timeLabel.Margin = new Padding(2, 6, 8, 0);

        var kbBtn = new Button { Text = "⌨ 按键", AutoSize = true, FlatStyle = FlatStyle.Flat, ForeColor = Color.White, BackColor = _showKeystrokes ? Color.FromArgb(79, 70, 229) : Color.FromArgb(50, 52, 64) };
        kbBtn.Click += (_, _) => { _showKeystrokes = !_showKeystrokes; kbBtn.BackColor = _showKeystrokes ? Color.FromArgb(79, 70, 229) : Color.FromArgb(50, 52, 64); };

        var msBtn = new Button { Text = "🖱 点击", AutoSize = true, FlatStyle = FlatStyle.Flat, ForeColor = Color.White, BackColor = _showClicks ? Color.FromArgb(79, 70, 229) : Color.FromArgb(50, 52, 64) };
        msBtn.Click += (_, _) => { _showClicks = !_showClicks; msBtn.BackColor = _showClicks ? Color.FromArgb(79, 70, 229) : Color.FromArgb(50, 52, 64); };

        var cancelBtn = new Button { Text = "取消", AutoSize = true, FlatStyle = FlatStyle.Flat, ForeColor = Color.LightGray, BackColor = Color.FromArgb(44, 46, 56) };
        cancelBtn.Click += (_, _) => Stop(discard: true);

        var stopBtn = new Button { Text = "■ 完成剪辑", AutoSize = true, FlatStyle = FlatStyle.Flat, ForeColor = Color.White, BackColor = Color.FromArgb(220, 38, 38) };
        stopBtn.Click += (_, _) => Stop(discard: false);

        flow.Controls.AddRange(new Control[] { _timeLabel, kbBtn, msBtn, cancelBtn, stopBtn });
        f.Controls.Add(flow);
        return f;
    }

    private void Stop(bool discard)
    {
        if (_stopped) return;
        _stopped = true;
        _captureTimer.Stop();
        _sw.Stop();
        _hook.Dispose();

        var captured = discard ? new List<Bitmap>() : new List<Bitmap>(_frames);
        if (discard) foreach (var b in _frames) b.Dispose();
        _frames.Clear();

        Dispose();
        if (!discard && captured.Count > 0)
            _onFinished(captured, Math.Clamp(_cfg.GifFps, 6, 24));
    }

    public void Dispose()
    {
        _captureTimer.Dispose();
        _hook.Dispose();
        if (!_border.IsDisposed) _border.Close();
        if (!_effects.IsDisposed) _effects.Close();
        if (!_controlBar.IsDisposed) _controlBar.Close();
    }
}

internal sealed class EffectsOverlayForm : Form
{
    private readonly List<(Point Pt, bool Right, DateTime At)> _clicks = new();
    private readonly List<(string Key, DateTime At)> _keys = new();
    private readonly Timer _anim = new() { Interval = 33 };

    public EffectsOverlayForm(Rectangle rect)
    {
        FormBorderStyle = FormBorderStyle.None;
        TopMost = true;
        ShowInTaskbar = false;
        DoubleBuffered = true;
        StartPosition = FormStartPosition.Manual;
        Bounds = rect;
        BackColor = Color.Magenta;
        TransparencyKey = Color.Magenta;
        _anim.Tick += (_, _) =>
        {
            var now = DateTime.UtcNow;
            int before = _clicks.Count + _keys.Count;
            _clicks.RemoveAll(c => (now - c.At).TotalSeconds > 0.5);
            _keys.RemoveAll(k => (now - k.At).TotalSeconds > 1.6);
            if (before > 0 || _clicks.Count + _keys.Count > 0) Invalidate();
        };
        _anim.Start();
    }

    protected override void OnShown(EventArgs e)
    {
        base.OnShown(e);
        Win32Interop.SetClickThrough(Handle, true);
    }

    public void PushClick(Point pt, bool right) { _clicks.Add((pt, right, DateTime.UtcNow)); Invalidate(); }
    public void PushKeystroke(string key) { _keys.Add((key, DateTime.UtcNow)); if (_keys.Count > 4) _keys.RemoveAt(0); Invalidate(); }

    protected override void OnPaint(PaintEventArgs e)
    {
        var g = e.Graphics;
        g.SmoothingMode = SmoothingMode.AntiAlias;
        var now = DateTime.UtcNow;

        foreach (var (pt, right, at) in _clicks)
        {
            double p = Math.Clamp((now - at).TotalSeconds / 0.5, 0, 1);
            float r = (float)(10 + p * 32);
            using var pen = new Pen(right ? Color.DarkOrange : Color.DodgerBlue, 3f);
            g.DrawEllipse(pen, pt.X - r, pt.Y - r, r * 2, r * 2);
        }

        if (_keys.Count > 0)
        {
            string txt = string.Join("  ", _keys.Select(k => k.Key));
            using var font = new Font("Consolas", 14f, FontStyle.Bold);
            var sz = g.MeasureString(txt, font);
            float x = (Width - sz.Width - 24) / 2f;
            float y = Height - sz.Height - 24;
            using var bg = new SolidBrush(Color.FromArgb(225, 18, 20, 28));
            using var fg = new SolidBrush(Color.White);
            g.FillRectangle(bg, x, y, sz.Width + 24, sz.Height + 12);
            g.DrawString(txt, font, fg, x + 12, y + 6);
        }
    }

    protected override void Dispose(bool disposing)
    {
        if (disposing) _anim.Dispose();
        base.Dispose(disposing);
    }
}

/// <summary>Post-Recording Studio with Dual-Handle Start/End Trim + Middle-Segment Cut + Speed + GIF/MP4 export.</summary>
public sealed class RecordingEditorForm : Form
{
    private readonly List<Bitmap> _frames;
    private readonly int _sourceFps;
    private readonly PictureBox _preview = new() { Dock = DockStyle.Fill, SizeMode = PictureBoxSizeMode.Zoom, BackColor = Color.Black };
    private readonly Timer _playTimer = new();
    private int _playIdx;

    private readonly NumericUpDown _startNum, _endNum, _cutStartNum, _cutEndNum;
    private readonly CheckBox _enableCut = new() { Text = "启用中段剪切 (去除中间失误/停顿)", AutoSize = true };
    private readonly ComboBox _speedBox = new() { DropDownStyle = ComboBoxStyle.DropDownList, Width = 80 };
    private readonly ComboBox _formatBox = new() { DropDownStyle = ComboBoxStyle.DropDownList, Width = 140 };

    public RecordingEditorForm(List<Bitmap> frames, int fps)
    {
        _frames = frames;
        _sourceFps = Math.Max(6, fps);

        Text = "Kacha — 录屏剪辑与动图导出";
        Size = new Size(880, 620);
        StartPosition = FormStartPosition.CenterScreen;
        Icon = Win32Interop.LoadAppIcon();

        int maxIdx = Math.Max(0, frames.Count - 1);
        _startNum = new NumericUpDown { Minimum = 0, Maximum = maxIdx, Value = 0, Width = 68 };
        _endNum = new NumericUpDown { Minimum = 0, Maximum = maxIdx, Value = maxIdx, Width = 68 };
        _cutStartNum = new NumericUpDown { Minimum = 0, Maximum = maxIdx, Value = maxIdx / 3, Width = 68 };
        _cutEndNum = new NumericUpDown { Minimum = 0, Maximum = maxIdx, Value = maxIdx * 2 / 3, Width = 68 };

        _speedBox.Items.AddRange(new object[] { "0.5x", "1.0x", "1.5x", "2.0x", "3.0x" });
        _speedBox.SelectedIndex = 1;
        _formatBox.Items.AddRange(new object[] { "GIF (动图)", "MP4 (H.264 视频)" });
        _formatBox.SelectedIndex = 0;

        var bottom = new Panel { Dock = DockStyle.Bottom, Height = 128, Padding = new Padding(12) };
        var r1 = new FlowLayoutPanel { Dock = DockStyle.Top, Height = 36 };
        r1.Controls.AddRange(new Control[]
        {
            new Label { Text = $"总帧数: {frames.Count}  起帧:", AutoSize = true, Margin = new Padding(0, 6, 4, 0) }, _startNum,
            new Label { Text = "止帧:", AutoSize = true, Margin = new Padding(10, 6, 4, 0) }, _endNum,
            _enableCut,
            new Label { Text = "删段起:", AutoSize = true, Margin = new Padding(10, 6, 4, 0) }, _cutStartNum,
            new Label { Text = "删段止:", AutoSize = true, Margin = new Padding(6, 6, 4, 0) }, _cutEndNum
        });

        var r2 = new FlowLayoutPanel { Dock = DockStyle.Bottom, Height = 44 };
        var exportBtn = new Button { Text = "导出保存...", Width = 110, Height = 32, BackColor = Color.FromArgb(79, 70, 229), ForeColor = Color.White, FlatStyle = FlatStyle.Flat };
        exportBtn.Click += (_, _) => ExportClip();
        r2.Controls.AddRange(new Control[]
        {
            new Label { Text = "导出格式:", AutoSize = true, Margin = new Padding(0, 8, 4, 0) }, _formatBox,
            new Label { Text = "倍速:", AutoSize = true, Margin = new Padding(12, 8, 4, 0) }, _speedBox,
            exportBtn
        });

        bottom.Controls.Add(r1);
        bottom.Controls.Add(r2);
        Controls.Add(_preview);
        Controls.Add(bottom);

        _playTimer.Interval = Math.Max(30, 1000 / _sourceFps);
        _playTimer.Tick += (_, _) =>
        {
            if (_frames.Count == 0) return;
            _preview.Image = _frames[_playIdx % _frames.Count];
            _playIdx = (_playIdx + 1) % _frames.Count;
        };
        _playTimer.Start();
    }

    private void ExportClip()
    {
        bool isMp4 = _formatBox.SelectedIndex == 1;
        using var sfd = new SaveFileDialog
        {
            Filter = isMp4 ? "MP4 视频|*.mp4" : "GIF 动图|*.gif",
            FileName = $"Kacha_Clip_{DateTime.Now:yyyyMMdd_HHmmss}.{(isMp4 ? "mp4" : "gif")}"
        };
        if (sfd.ShowDialog(this) != DialogResult.OK) return;

        int s = (int)_startNum.Value;
        int e = Math.Max(s, (int)_endNum.Value);
        int cs = (int)_cutStartNum.Value;
        int ce = (int)_cutEndNum.Value;
        double speed = _speedBox.SelectedIndex switch { 0 => 0.5, 2 => 1.5, 3 => 2.0, 4 => 3.0, _ => 1.0 };

        var kept = new List<Bitmap>();
        for (int i = s; i <= e && i < _frames.Count; i++)
        {
            if (_enableCut.Checked && ce > cs && i >= cs && i <= ce) continue;
            kept.Add(_frames[i]);
        }

        try
        {
            int outFps = Math.Clamp((int)Math.Round(_sourceFps * speed), 4, 45);
            WindowsMediaExporter.ExportFrames(kept, outFps, sfd.FileName, isMp4);
            MessageBox.Show(this, $"导出成功：{sfd.FileName}", "Kacha", MessageBoxButtons.OK, MessageBoxIcon.Information);
        }
        catch (Exception ex)
        {
            MessageBox.Show(this, ex.Message, "Kacha 导出提示", MessageBoxButtons.OK, MessageBoxIcon.Warning);
        }
    }

    protected override void Dispose(bool disposing)
    {
        if (disposing)
        {
            _playTimer.Stop();
            _playTimer.Dispose();
            foreach (var f in _frames) f.Dispose();
            _frames.Clear();
        }
        base.Dispose(disposing);
    }
}
