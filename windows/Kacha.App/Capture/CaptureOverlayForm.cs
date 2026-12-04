using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Linq;
using System.Threading.Tasks;
using System.Windows.Forms;
using Kacha.App.Native;
using Kacha.Core.Engines;
using Kacha.Core.Models;

namespace Kacha.App.Capture;

public enum CapturePurpose { Standard, LongCapture, Record, QuickOcr }

public enum CaptureActionKind
{
    Cancel, Copy, Save, Pin, Ocr, ProAI, Beautify, LongCapture, Record, CopiedColor
}

public sealed record CaptureOutcome(
    CaptureActionKind Action,
    Bitmap? Image = null,
    Rectangle ScreenRect = default,
    ExportImageFormat SaveFormat = ExportImageFormat.Png,
    ProAITaskMode AIMode = ProAITaskMode.Translate,
    string? ColorText = null
);

public sealed class CaptureOverlayForm : Form
{
    private readonly Rectangle _virtualScreen;
    private readonly Bitmap _screenSnapshot;
    private readonly List<DetectedWindow> _windows;
    private readonly CapturePurpose _purpose;

    private Rectangle? _selection;
    private DetectedWindow? _hoveredWindow;
    private Point _cursor;
    private int _colorFormatIdx;

    private bool _isSelecting;
    private bool _isMovingSelection;
    private Point _dragOrigin;
    private Rectangle _initialSelection;

    private AnnotationToolKind _activeTool = AnnotationToolKind.Select;
    private string _activeColorHex = "#FF3B30";
    private float _strokeWidth = 4f;
    private readonly List<AnnotationItem> _annotations = new();
    private readonly Stack<List<AnnotationItem>> _undoStack = new();
    private readonly Stack<List<AnnotationItem>> _redoStack = new();
    private AnnotationItem? _draftAnnotation;

    private Bitmap? _cachedBaseCrop;
    private Rectangle _cachedCropRect;
    private Bitmap? _cachedRendered;
    private bool _cacheDirty = true;

    private Panel? _toolbarPanel;
    private TextBox? _inlineTextBox;
    private PointF _pendingTextOrigin;

    public CaptureOutcome Outcome { get; private set; } = new(CaptureActionKind.Cancel);

    public CaptureOverlayForm(Rectangle virtualScreen, Bitmap snapshot, List<DetectedWindow> windows, CapturePurpose purpose)
    {
        _virtualScreen = virtualScreen;
        _screenSnapshot = snapshot;
        _windows = windows;
        _purpose = purpose;

        FormBorderStyle = FormBorderStyle.None;
        StartPosition = FormStartPosition.Manual;
        Bounds = virtualScreen;
        TopMost = true;
        ShowInTaskbar = false;
        DoubleBuffered = true;
        KeyPreview = true;
        Cursor = Cursors.Cross;

        var cur = Cursor.Position;
        _cursor = new Point(cur.X - virtualScreen.X, cur.Y - virtualScreen.Y);
        UpdateHoverWindow();
    }

    private void UpdateHoverWindow()
    {
        if (!ConfigStore.Shared.Config.EnableSmartWindowSnap) { _hoveredWindow = null; return; }
        _hoveredWindow = _windows.FirstOrDefault(w => w.Bounds.Contains(_cursor));
    }

    private Bitmap? EnsureBaseCrop(Rectangle sel)
    {
        sel.Intersect(new Rectangle(0, 0, _screenSnapshot.Width, _screenSnapshot.Height));
        if (sel.Width < 2 || sel.Height < 2) return null;
        if (_cachedBaseCrop == null || _cachedCropRect != sel)
        {
            _cachedBaseCrop?.Dispose();
            _cachedBaseCrop = _screenSnapshot.Clone(sel, _screenSnapshot.PixelFormat);
            _cachedCropRect = sel;
            _cacheDirty = true;
        }
        return _cachedBaseCrop;
    }

    private Bitmap? RenderFinalSelection()
    {
        CommitInlineText();
        if (_selection is not Rectangle sel) return null;
        var baseCrop = EnsureBaseCrop(sel);
        if (baseCrop == null) return null;
        return ImageRenderer.RenderAnnotated(baseCrop, _annotations);
    }

    private void PushUndo()
    {
        _undoStack.Push(new List<AnnotationItem>(_annotations));
        _redoStack.Clear();
    }

    private void BuildOrPositionToolbar()
    {
        if (_selection is not Rectangle sel || sel.Width < 10 || sel.Height < 10)
        {
            if (_toolbarPanel != null) _toolbarPanel.Visible = false;
            return;
        }

        if (_toolbarPanel == null)
        {
            _toolbarPanel = CreateFloatingToolbar();
            Controls.Add(_toolbarPanel);
        }

        _toolbarPanel.Visible = true;
        int x = Math.Clamp(sel.Left + (sel.Width - _toolbarPanel.Width) / 2, 10, Width - _toolbarPanel.Width - 10);
        int y = sel.Bottom + 10;
        if (y + _toolbarPanel.Height > Height - 10)
            y = sel.Top - _toolbarPanel.Height - 10 >= 10 ? sel.Top - _toolbarPanel.Height - 10 : Height - _toolbarPanel.Height - 14;
        _toolbarPanel.Location = new Point(x, y);
        _toolbarPanel.BringToFront();
    }

    private readonly Dictionary<AnnotationToolKind, Button> _toolButtons = new();

    private Panel CreateFloatingToolbar()
    {
        var container = new Panel
        {
            BackColor = Color.FromArgb(244, 15, 17, 26),
            Size = new Size(920, 82),
            Padding = new Padding(8, 6, 8, 6)
        };
        using (var regionPath = CreateRoundedPath(new RectangleF(0, 0, container.Width, container.Height), 12))
            container.Region = new Region(regionPath);

        var row1 = new FlowLayoutPanel { Dock = DockStyle.Top, Height = 34, BackColor = Color.Transparent, WrapContents = false };
        var row2 = new FlowLayoutPanel { Dock = DockStyle.Bottom, Height = 34, BackColor = Color.Transparent, WrapContents = false };

        Button MakeBtn(string text, Color? bg, Action onClick)
        {
            var baseBg = bg ?? Color.FromArgb(35, 38, 52);
            var b = new Button
            {
                Text = text,
                AutoSize = true,
                Height = 28,
                FlatStyle = FlatStyle.Flat,
                ForeColor = Color.White,
                BackColor = baseBg,
                Font = new Font("Segoe UI", 8.5f, FontStyle.Bold),
                Margin = new Padding(2),
                Cursor = Cursors.Hand
            };
            b.FlatAppearance.BorderColor = Color.FromArgb(62, 67, 88);
            b.FlatAppearance.BorderSize = 1;
            b.FlatAppearance.MouseOverBackColor = Color.FromArgb(Math.Min(255, baseBg.R + 24), Math.Min(255, baseBg.G + 24), Math.Min(255, baseBg.B + 32));
            b.Click += (_, _) => onClick();
            return b;
        }

        void RefreshToolHighlights()
        {
            foreach (var kv in _toolButtons)
            {
                bool active = kv.Key == _activeTool;
                kv.Value.BackColor = active
                    ? Color.FromArgb(99, 102, 241)
                    : (kv.Key == AnnotationToolKind.SmartErase ? Color.FromArgb(109, 40, 217) : Color.FromArgb(35, 38, 52));
            }
        }

        (string Label, AnnotationToolKind Tool)[] tools =
        {
            ("选择", AnnotationToolKind.Select),
            ("矩形", AnnotationToolKind.Rectangle),
            ("椭圆", AnnotationToolKind.Ellipse),
            ("箭头", AnnotationToolKind.Arrow),
            ("画笔", AnnotationToolKind.Freehand),
            ("荧光", AnnotationToolKind.Highlighter),
            ("序号", AnnotationToolKind.StepNumber),
            ("文字", AnnotationToolKind.Text),
            ("马赛克", AnnotationToolKind.Mosaic),
            ("模糊", AnnotationToolKind.Blur),
            ("✨智能擦除", AnnotationToolKind.SmartErase)
        };

        _toolButtons.Clear();
        foreach (var (lbl, tool) in tools)
        {
            var bg = tool == AnnotationToolKind.SmartErase ? Color.FromArgb(109, 40, 217) : (Color?)null;
            var btn = MakeBtn(lbl, bg, () => { CommitInlineText(); _activeTool = tool; RefreshToolHighlights(); });
            _toolButtons[tool] = btn;
            row1.Controls.Add(btn);
        }
        RefreshToolHighlights();

        row1.Controls.Add(MakeBtn("撤销", null, Undo));
        row1.Controls.Add(MakeBtn("重做", null, Redo));

        string[] colors = { "#FF3B30", "#FF9500", "#FFCC00", "#34C759", "#007AFF", "#AF52DE", "#FFFFFF", "#1C1C1E" };
        foreach (var hex in colors)
        {
            var swatch = new Button
            {
                Size = new Size(18, 18),
                BackColor = ColorTranslator.FromHtml(hex),
                FlatStyle = FlatStyle.Flat,
                Margin = new Padding(2, 6, 2, 0)
            };
            swatch.FlatAppearance.BorderColor = Color.White;
            swatch.Click += (_, _) => _activeColorHex = hex;
            row1.Controls.Add(swatch);
        }

        row2.Controls.Add(MakeBtn("🛡 隐私打码", Color.FromArgb(180, 83, 9), () => _ = RunAutoPrivacyRedactAsync()));
        row2.Controls.Add(MakeBtn("✨ 美化套壳", Color.FromArgb(124, 58, 237), () => CompleteWithImage(CaptureActionKind.Beautify)));
        row2.Controls.Add(MakeBtn("OCR", Color.FromArgb(14, 116, 144), () => CompleteWithImage(CaptureActionKind.Ocr)));
        row2.Controls.Add(MakeBtn("AI 翻译", Color.FromArgb(37, 99, 235), () => CompleteWithAI(ProAITaskMode.Translate)));
        row2.Controls.Add(MakeBtn("文档 MD", Color.FromArgb(79, 70, 229), () => CompleteWithAI(ProAITaskMode.DocumentMarkdown)));
        row2.Controls.Add(MakeBtn("表格 CSV", Color.FromArgb(79, 70, 229), () => CompleteWithAI(ProAITaskMode.TableCsv)));
        row2.Controls.Add(MakeBtn("LaTeX", Color.FromArgb(79, 70, 229), () => CompleteWithAI(ProAITaskMode.FormulaLaTeX)));
        row2.Controls.Add(MakeBtn("问 AI", Color.FromArgb(109, 40, 217), () => CompleteWithAI(ProAITaskMode.AskCopilot)));
        row2.Controls.Add(MakeBtn("长截图", Color.FromArgb(5, 150, 105), () => CompleteWithRect(CaptureActionKind.LongCapture)));
        row2.Controls.Add(MakeBtn("录屏", Color.FromArgb(220, 38, 38), () => CompleteWithRect(CaptureActionKind.Record)));
        row2.Controls.Add(MakeBtn("📌 贴图", Color.FromArgb(202, 138, 4), () => CompleteWithImage(CaptureActionKind.Pin)));
        row2.Controls.Add(MakeBtn("保存 PNG", null, () => CompleteWithSave(ExportImageFormat.Png)));
        row2.Controls.Add(MakeBtn("导出 PDF", null, () => CompleteWithSave(ExportImageFormat.Pdf)));
        row2.Controls.Add(MakeBtn("✕", null, () => { Outcome = new(CaptureActionKind.Cancel); Close(); }));
        row2.Controls.Add(MakeBtn("✓ 复制", Color.FromArgb(22, 163, 74), () => CompleteWithImage(CaptureActionKind.Copy)));

        container.Controls.Add(row1);
        container.Controls.Add(row2);
        return container;
    }

    private void CompleteWithImage(CaptureActionKind kind)
    {
        var img = RenderFinalSelection();
        if (img == null || _selection is not Rectangle sel) return;
        Outcome = new CaptureOutcome(kind, img, ToGlobalRect(sel));
        Close();
    }

    private void CompleteWithAI(ProAITaskMode mode)
    {
        var img = RenderFinalSelection();
        if (img == null || _selection is not Rectangle sel) return;
        Outcome = new CaptureOutcome(CaptureActionKind.ProAI, img, ToGlobalRect(sel), AIMode: mode);
        Close();
    }

    private void CompleteWithSave(ExportImageFormat fmt)
    {
        var img = RenderFinalSelection();
        if (img == null || _selection is not Rectangle sel) return;
        Outcome = new CaptureOutcome(CaptureActionKind.Save, img, ToGlobalRect(sel), SaveFormat: fmt);
        Close();
    }

    private void CompleteWithRect(CaptureActionKind kind)
    {
        if (_selection is not Rectangle sel) return;
        Outcome = new CaptureOutcome(kind, null, ToGlobalRect(sel));
        Close();
    }

    private Rectangle ToGlobalRect(Rectangle local) =>
        new(local.X + _virtualScreen.X, local.Y + _virtualScreen.Y, local.Width, local.Height);

    private async Task RunAutoPrivacyRedactAsync()
    {
        if (_selection is not Rectangle sel) return;
        var baseCrop = EnsureBaseCrop(sel);
        if (baseCrop == null) return;
        try
        {
            using var clone = (Bitmap)baseCrop.Clone();
            var ocr = await WindowsOcrEngine.RecognizeAsync(clone);
            var cfg = ConfigStore.Shared.Config.Privacy;
            var matches = PrivacyRedactor.DetectSensitiveRegions(ocr.Blocks, clone.Size, cfg);
            if (matches.Count > 0)
            {
                PushUndo();
                _annotations.AddRange(PrivacyRedactor.MakeAnnotations(matches, cfg.RedactionStyle));
                _cacheDirty = true;
                Invalidate();
            }
            else
            {
                MessageBox.Show(this, "未检测到需要遮挡的敏感隐私信息。", "Kacha 隐私打码", MessageBoxButtons.OK, MessageBoxIcon.Information);
            }
        }
        catch (Exception ex)
        {
            MessageBox.Show(this, $"隐私检测失败: {ex.Message}", "Kacha", MessageBoxButtons.OK, MessageBoxIcon.Warning);
        }
    }

    private void Undo()
    {
        if (_undoStack.Count == 0) return;
        _redoStack.Push(new List<AnnotationItem>(_annotations));
        _annotations.Clear();
        _annotations.AddRange(_undoStack.Pop());
        _cacheDirty = true;
        Invalidate();
    }

    private void Redo()
    {
        if (_redoStack.Count == 0) return;
        _undoStack.Push(new List<AnnotationItem>(_annotations));
        _annotations.Clear();
        _annotations.AddRange(_redoStack.Pop());
        _cacheDirty = true;
        Invalidate();
    }

    private void CommitInlineText()
    {
        if (_inlineTextBox == null) return;
        string txt = _inlineTextBox.Text.Trim();
        Controls.Remove(_inlineTextBox);
        _inlineTextBox.Dispose();
        _inlineTextBox = null;
        if (!string.IsNullOrEmpty(txt))
        {
            PushUndo();
            _annotations.Add(new AnnotationItem
            {
                Kind = AnnotationToolKind.Text,
                StartPoint = _pendingTextOrigin,
                ColorHex = _activeColorHex,
                FontSize = 22f,
                IsFilled = true,
                Text = txt
            });
            _cacheDirty = true;
            Invalidate();
        }
    }

    protected override void OnMouseDoubleClick(MouseEventArgs e)
    {
        base.OnMouseDoubleClick(e);
        if (e.Button == MouseButtons.Left && _selection is Rectangle sel && sel.Contains(e.Location) && _activeTool == AnnotationToolKind.Select)
            CompleteWithImage(CaptureActionKind.Copy);
    }

    protected override void OnMouseDown(MouseEventArgs e)
    {
        base.OnMouseDown(e);
        _cursor = e.Location;
        CommitInlineText();

        if (e.Button == MouseButtons.Right)
        {
            if (_selection != null)
            {
                _selection = null;
                _annotations.Clear();
                _cacheDirty = true;
                if (_toolbarPanel != null) _toolbarPanel.Visible = false;
                Invalidate();
            }
            else
            {
                Outcome = new(CaptureActionKind.Cancel);
                Close();
            }
            return;
        }
        if (e.Button != MouseButtons.Left) return;

        if (_selection is not Rectangle sel || !sel.Contains(e.Location))
        {
            _selection = null;
            _annotations.Clear();
            _isSelecting = true;
            _dragOrigin = e.Location;
            if (_toolbarPanel != null) _toolbarPanel.Visible = false;
            Invalidate();
            return;
        }

        if (_activeTool == AnnotationToolKind.Select)
        {
            _isMovingSelection = true;
            _dragOrigin = e.Location;
            _initialSelection = sel;
            if (_toolbarPanel != null) _toolbarPanel.Visible = false;
            return;
        }

        var relPt = new PointF(e.X - sel.X, e.Y - sel.Y);
        if (_activeTool == AnnotationToolKind.StepNumber)
        {
            PushUndo();
            int nextStep = _annotations.Where(a => a.Kind == AnnotationToolKind.StepNumber).Select(a => a.StepNumber).DefaultIfEmpty(0).Max() + 1;
            _annotations.Add(new AnnotationItem { Kind = AnnotationToolKind.StepNumber, StartPoint = relPt, ColorHex = _activeColorHex, StrokeWidth = _strokeWidth, StepNumber = nextStep });
            _cacheDirty = true;
            Invalidate();
            return;
        }
        if (_activeTool == AnnotationToolKind.Text)
        {
            _pendingTextOrigin = relPt;
            _inlineTextBox = new TextBox
            {
                Location = e.Location,
                Width = 220,
                BackColor = Color.FromArgb(24, 24, 32),
                ForeColor = ColorTranslator.FromHtml(_activeColorHex),
                Font = new Font("Segoe UI", 12f, FontStyle.Bold)
            };
            _inlineTextBox.KeyDown += (_, ke) =>
            {
                if (ke.KeyCode == Keys.Enter) { CommitInlineText(); ke.SuppressKeyPress = true; }
                else if (ke.KeyCode == Keys.Escape) { Controls.Remove(_inlineTextBox); _inlineTextBox?.Dispose(); _inlineTextBox = null; }
            };
            Controls.Add(_inlineTextBox);
            _inlineTextBox.Focus();
            return;
        }

        _draftAnnotation = new AnnotationItem
        {
            Kind = _activeTool,
            StartPoint = relPt,
            EndPoint = relPt,
            Rect = new RectangleF(relPt, SizeF.Empty),
            Points = new List<PointF> { relPt },
            ColorHex = _activeColorHex,
            StrokeWidth = _strokeWidth
        };
    }

    protected override void OnMouseMove(MouseEventArgs e)
    {
        base.OnMouseMove(e);
        _cursor = e.Location;
        if (_isSelecting)
        {
            _selection = new Rectangle(Math.Min(_dragOrigin.X, e.X), Math.Min(_dragOrigin.Y, e.Y), Math.Abs(e.X - _dragOrigin.X), Math.Abs(e.Y - _dragOrigin.Y));
            _cacheDirty = true;
            Invalidate();
            return;
        }
        if (_isMovingSelection && _selection != null)
        {
            int nx = Math.Clamp(_initialSelection.X + (e.X - _dragOrigin.X), 0, Width - _initialSelection.Width);
            int ny = Math.Clamp(_initialSelection.Y + (e.Y - _dragOrigin.Y), 0, Height - _initialSelection.Height);
            _selection = new Rectangle(nx, ny, _initialSelection.Width, _initialSelection.Height);
            _cacheDirty = true;
            Invalidate();
            return;
        }
        if (_draftAnnotation != null && _selection is Rectangle sel)
        {
            var rel = new PointF(e.X - sel.X, e.Y - sel.Y);
            _draftAnnotation.EndPoint = rel;
            _draftAnnotation.Rect = new RectangleF(Math.Min(_draftAnnotation.StartPoint.X, rel.X), Math.Min(_draftAnnotation.StartPoint.Y, rel.Y), Math.Abs(rel.X - _draftAnnotation.StartPoint.X), Math.Abs(rel.Y - _draftAnnotation.StartPoint.Y));
            if (_draftAnnotation.Kind is AnnotationToolKind.Freehand or AnnotationToolKind.Highlighter or AnnotationToolKind.SmartErase)
                _draftAnnotation.Points.Add(rel);
            Invalidate();
            return;
        }
        if (_selection == null)
        {
            UpdateHoverWindow();
            Invalidate();
        }
    }

    protected override void OnMouseUp(MouseEventArgs e)
    {
        base.OnMouseUp(e);
        if (_isSelecting)
        {
            _isSelecting = false;
            if ((_selection == null || _selection.Value.Width < 8 || _selection.Value.Height < 8) && _hoveredWindow != null)
                _selection = _hoveredWindow.Bounds;
            _cacheDirty = true;

            if (_selection != null)
            {
                if (_purpose == CapturePurpose.LongCapture) { CompleteWithRect(CaptureActionKind.LongCapture); return; }
                if (_purpose == CapturePurpose.Record) { CompleteWithRect(CaptureActionKind.Record); return; }
                if (_purpose == CapturePurpose.QuickOcr) { CompleteWithImage(CaptureActionKind.Ocr); return; }
            }
            BuildOrPositionToolbar();
            Invalidate();
            return;
        }
        if (_isMovingSelection)
        {
            _isMovingSelection = false;
            BuildOrPositionToolbar();
            Invalidate();
            return;
        }
        if (_draftAnnotation != null)
        {
            PushUndo();
            _annotations.Add(_draftAnnotation);
            _draftAnnotation = null;
            _cacheDirty = true;
            Invalidate();
        }
    }

    protected override void OnKeyDown(KeyEventArgs e)
    {
        base.OnKeyDown(e);
        if (e.KeyCode == Keys.Escape) { Outcome = new(CaptureActionKind.Cancel); Close(); return; }
        if (_selection == null)
        {
            if (e.KeyCode == Keys.Tab)
            {
                _colorFormatIdx = (_colorFormatIdx + 1) % 5;
                Invalidate();
                e.SuppressKeyPress = true;
                return;
            }
            if (e.KeyCode == Keys.C)
            {
                var sampled = ColorInspector.SamplePixel(_screenSnapshot, _cursor.X, _cursor.Y);
                if (sampled != null)
                {
                    var text = sampled.Format((ColorFormatMode)_colorFormatIdx);
                    Clipboard.SetText(text);
                    Outcome = new(CaptureActionKind.CopiedColor, ColorText: text);
                    Close();
                }
                return;
            }
        }
        else
        {
            if (e.Control && e.KeyCode == Keys.Z) { Undo(); return; }
            if (e.Control && e.KeyCode == Keys.Y) { Redo(); return; }
            if (e.KeyCode == Keys.Enter || (e.Control && e.KeyCode == Keys.C)) { CompleteWithImage(CaptureActionKind.Copy); return; }
            if (e.KeyCode == Keys.P && _inlineTextBox == null) { CompleteWithImage(CaptureActionKind.Pin); return; }

            int step = e.Shift ? 10 : 1;
            var s = _selection.Value;
            if (e.KeyCode == Keys.Left) _selection = new Rectangle(Math.Max(0, s.X - step), s.Y, s.Width, s.Height);
            else if (e.KeyCode == Keys.Right) _selection = new Rectangle(Math.Min(Width - s.Width, s.X + step), s.Y, s.Width, s.Height);
            else if (e.KeyCode == Keys.Up) _selection = new Rectangle(s.X, Math.Max(0, s.Y - step), s.Width, s.Height);
            else if (e.KeyCode == Keys.Down) _selection = new Rectangle(s.X, Math.Min(Height - s.Height, s.Y + step), s.Width, s.Height);
            else return;
            _cacheDirty = true;
            BuildOrPositionToolbar();
            Invalidate();
        }
    }

    protected override void OnPaint(PaintEventArgs e)
    {
        var g = e.Graphics;
        g.DrawImage(_screenSnapshot, 0, 0, Width, Height);

        // Dim region outside selection or hovered window
        using (var dimBrush = new SolidBrush(Color.FromArgb(115, 0, 0, 0)))
        {
            var clearRect = _selection ?? _hoveredWindow?.Bounds ?? Rectangle.Empty;
            using var region = new Region(new Rectangle(0, 0, Width, Height));
            if (!clearRect.IsEmpty) region.Exclude(clearRect);
            g.FillRegion(dimBrush, region);
        }

        if (_selection is Rectangle sel && sel.Width >= 2 && sel.Height >= 2)
        {
            var baseCrop = EnsureBaseCrop(sel);
            if (baseCrop != null)
            {
                if (_draftAnnotation != null)
                {
                    var live = new List<AnnotationItem>(_annotations) { _draftAnnotation };
                    using var liveBmp = ImageRenderer.RenderAnnotated(baseCrop, live);
                    g.DrawImage(liveBmp, sel);
                }
                else
                {
                    if (_cacheDirty || _cachedRendered == null)
                    {
                        _cachedRendered?.Dispose();
                        _cachedRendered = ImageRenderer.RenderAnnotated(baseCrop, _annotations);
                        _cacheDirty = false;
                    }
                    g.DrawImage(_cachedRendered, sel);
                }
            }

            // Luminous double-layered selection frame + 8 circular resize handles
            g.SmoothingMode = SmoothingMode.AntiAlias;
            using (var glowPen = new Pen(Color.FromArgb(85, 99, 102, 241), 5f)) g.DrawRectangle(glowPen, sel);
            using (var pen = new Pen(Color.FromArgb(245, 129, 140, 248), 1.8f)) g.DrawRectangle(pen, sel);
            using (var innerPen = new Pen(Color.FromArgb(165, 255, 255, 255), 0.8f)) g.DrawRectangle(innerPen, sel.X + 1, sel.Y + 1, Math.Max(1, sel.Width - 2), Math.Max(1, sel.Height - 2));

            if (_isSelecting && sel.Width >= 90 && sel.Height >= 90)
            {
                using var guidePen = new Pen(Color.FromArgb(55, 255, 255, 255), 1f) { DashStyle = DashStyle.Dash };
                for (int i = 1; i <= 2; i++)
                {
                    int gx = sel.X + sel.Width * i / 3;
                    int gy = sel.Y + sel.Height * i / 3;
                    g.DrawLine(guidePen, gx, sel.Top, gx, sel.Bottom);
                    g.DrawLine(guidePen, sel.Left, gy, sel.Right, gy);
                }
            }

            Point[] handles =
            {
                new(sel.Left, sel.Top), new(sel.Left + sel.Width / 2, sel.Top), new(sel.Right, sel.Top),
                new(sel.Right, sel.Top + sel.Height / 2), new(sel.Right, sel.Bottom),
                new(sel.Left + sel.Width / 2, sel.Bottom), new(sel.Left, sel.Bottom), new(sel.Left, sel.Top + sel.Height / 2)
            };
            using var hFill = new SolidBrush(Color.White);
            using var hStroke = new Pen(Color.FromArgb(99, 102, 241), 1.6f);
            foreach (var hp in handles)
            {
                g.FillEllipse(hFill, hp.X - 4, hp.Y - 4, 8, 8);
                g.DrawEllipse(hStroke, hp.X - 4, hp.Y - 4, 8, 8);
            }

            DrawPill(g, $"{sel.Width} × {sel.Height} px", new Point(sel.X, Math.Max(8, sel.Y - 30)));
        }
        else
        {
            if (_hoveredWindow != null)
            {
                g.SmoothingMode = SmoothingMode.AntiAlias;
                using var wash = new SolidBrush(Color.FromArgb(22, 99, 102, 241));
                g.FillRectangle(wash, _hoveredWindow.Bounds);
                using var glow = new Pen(Color.FromArgb(90, 56, 189, 248), 5f);
                g.DrawRectangle(glow, _hoveredWindow.Bounds);
                using var pen = new Pen(Color.FromArgb(245, 96, 195, 255), 2f);
                g.DrawRectangle(pen, _hoveredWindow.Bounds);
                DrawPill(g, $"{_hoveredWindow.Title}  ·  {_hoveredWindow.Bounds.Width} × {_hoveredWindow.Bounds.Height}", new Point(_hoveredWindow.Bounds.X, Math.Max(8, _hoveredWindow.Bounds.Y - 30)));
            }
            DrawPill(g, "点击吸附窗口或拖拽框选 · C 复制色值 · Tab 切换颜色格式 (HEX/OKLCH/Tailwind) · Esc 退出", new Point((Width - 580) / 2, 18));
            if (ConfigStore.Shared.Config.ShowMagnifierInCapture) DrawMagnifier(g);
        }
    }

    private void DrawMagnifier(Graphics g)
    {
        var col = ColorInspector.SamplePixel(_screenSnapshot, _cursor.X, _cursor.Y);
        if (col == null) return;
        g.SmoothingMode = SmoothingMode.AntiAlias;
        int w = 178, h = 186;
        int x = _cursor.X + 22; if (x + w > Width - 10) x = _cursor.X - w - 22;
        int y = _cursor.Y + 22; if (y + h > Height - 10) y = _cursor.Y - h - 22;

        using var cardPath = CreateRoundedPath(new RectangleF(x, y, w, h), 12);
        using (var bg = new SolidBrush(Color.FromArgb(240, 15, 17, 26))) g.FillPath(bg, cardPath);
        using (var border = new Pen(Color.FromArgb(65, 255, 255, 255), 1.1f)) g.DrawPath(border, cardPath);

        int cols = 13, rows = 9;
        int sx = Math.Clamp(_cursor.X - cols / 2, 0, Math.Max(0, _screenSnapshot.Width - cols));
        int sy = Math.Clamp(_cursor.Y - rows / 2, 0, Math.Max(0, _screenSnapshot.Height - rows));
        var previewRect = new Rectangle(x + 7, y + 7, w - 14, 104);
        var prevInterp = g.InterpolationMode;
        g.InterpolationMode = InterpolationMode.NearestNeighbor;
        g.DrawImage(_screenSnapshot, previewRect, new Rectangle(sx, sy, cols, rows), GraphicsUnit.Pixel);
        g.InterpolationMode = prevInterp;

        // Crisp micro pixel grid lines
        float cw = previewRect.Width / (float)cols;
        float ch = previewRect.Height / (float)rows;
        using (var gridPen = new Pen(Color.FromArgb(30, 255, 255, 255), 0.7f))
        {
            for (int c = 1; c < cols; c++) g.DrawLine(gridPen, previewRect.X + c * cw, previewRect.Y, previewRect.X + c * cw, previewRect.Bottom);
            for (int r = 1; r < rows; r++) g.DrawLine(gridPen, previewRect.X, previewRect.Y + r * ch, previewRect.Right, previewRect.Y + r * ch);
        }

        // Double-ring glowing target reticle
        var centerRect = new RectangleF(previewRect.X + (cols / 2) * cw, previewRect.Y + (rows / 2) * ch, cw, ch);
        using (var outerCross = new Pen(Color.White, 2.2f)) g.DrawRectangle(outerCross, centerRect.X - 1, centerRect.Y - 1, centerRect.Width + 2, centerRect.Height + 2);
        using (var innerCross = new Pen(Color.FromArgb(99, 102, 241), 1.5f)) g.DrawRectangle(innerCross, centerRect.X, centerRect.Y, centerRect.Width, centerRect.Height);

        var mode = (ColorFormatMode)_colorFormatIdx;
        using var swBrush = new SolidBrush(Color.FromArgb(col.R, col.G, col.B));
        using var swPath = CreateRoundedPath(new RectangleF(x + 9, y + 120, 16, 16), 4);
        g.FillPath(swBrush, swPath);
        using (var swBorder = new Pen(Color.FromArgb(180, 255, 255, 255), 1f)) g.DrawPath(swBorder, swPath);

        using var valFont = new Font("Consolas", 8.8f, FontStyle.Bold);
        using var subFont = new Font("Consolas", 8f, FontStyle.Regular);
        using var hintFont = new Font("Segoe UI", 7.8f, FontStyle.Regular);
        using var white = new SolidBrush(Color.White);
        using var cyan = new SolidBrush(Color.FromArgb(125, 211, 252));
        using var muted = new SolidBrush(Color.FromArgb(165, 175, 195));
        g.DrawString(col.Format(mode), valFont, white, x + 31, y + 120);
        g.DrawString(mode.ToString().ToUpperInvariant(), subFont, cyan, x + 9, y + 143);
        g.DrawString($"X {_cursor.X} · Y {_cursor.Y}", subFont, muted, x + 68, y + 143);
        g.DrawString("C 复制色值  ·  Tab 切换格式", hintFont, muted, x + 9, y + 163);
    }

    private static void DrawPill(Graphics g, string text, Point loc)
    {
        g.SmoothingMode = SmoothingMode.AntiAlias;
        using var font = new Font("Segoe UI", 8.8f, FontStyle.Bold);
        var sz = g.MeasureString(text, font);
        var r = new RectangleF(loc.X, loc.Y, sz.Width + 18, sz.Height + 8);
        using var path = CreateRoundedPath(r, r.Height * 0.48f);
        using var bg = new SolidBrush(Color.FromArgb(228, 15, 17, 26));
        using var border = new Pen(Color.FromArgb(60, 255, 255, 255), 1f);
        using var fg = new SolidBrush(Color.White);
        g.FillPath(bg, path);
        g.DrawPath(border, path);
        g.DrawString(text, font, fg, loc.X + 9, loc.Y + 4);
    }

    private static GraphicsPath CreateRoundedPath(RectangleF r, float radius)
    {
        float d = Math.Max(1f, Math.Min(radius * 2, Math.Min(r.Width, r.Height)));
        var path = new GraphicsPath();
        path.AddArc(r.X, r.Y, d, d, 180, 90);
        path.AddArc(r.Right - d, r.Y, d, d, 270, 90);
        path.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
        path.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
        path.CloseFigure();
        return path;
    }

    protected override void Dispose(bool disposing)
    {
        if (disposing)
        {
            _cachedBaseCrop?.Dispose();
            _cachedRendered?.Dispose();
        }
        base.Dispose(disposing);
    }
}
