using System;
using System.Collections.Generic;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using System.Windows.Forms;
using Kacha.App.Native;
using Kacha.App.Pin;
using Kacha.Core.AI;
using Kacha.Core.Engines;
using Kacha.Core.Models;

namespace Kacha.App.UI;

// MARK: - 1. Offline Windows OCR Studio

public sealed class OcrResultForm : Form
{
    private readonly Bitmap _image;
    private readonly TextBox _editor = new() { Multiline = true, ScrollBars = ScrollBars.Both, Dock = DockStyle.Fill, Font = new Font("Segoe UI", 10.5f) };
    private readonly Label _status = new() { Dock = DockStyle.Top, Height = 28, Text = "正在执行本地离线 OCR..." };

    public OcrResultForm(Bitmap image, Action<Bitmap, ProAITaskMode> onOpenProAI)
    {
        _image = (Bitmap)image.Clone();
        Text = "Kacha — 本地离线 OCR 文字提取";
        Size = new Size(820, 540);
        StartPosition = FormStartPosition.CenterScreen;
        Icon = Win32Interop.LoadAppIcon();

        var split = new SplitContainer { Dock = DockStyle.Fill, SplitterDistance = 320 };
        var leftPanel = new Panel { Dock = DockStyle.Fill, Padding = new Padding(8) };
        var pic = new PictureBox { Dock = DockStyle.Fill, SizeMode = PictureBoxSizeMode.Zoom, Image = _image, BackColor = Color.FromArgb(24, 24, 30) };
        var leftBtns = new FlowLayoutPanel { Dock = DockStyle.Bottom, Height = 38 };
        var bTr = new Button { Text = "AI 翻译", AutoSize = true };
        var bTab = new Button { Text = "转表格", AutoSize = true };
        var bAsk = new Button { Text = "问 AI", AutoSize = true };
        bTr.Click += (_, _) => onOpenProAI((Bitmap)_image.Clone(), ProAITaskMode.Translate);
        bTab.Click += (_, _) => onOpenProAI((Bitmap)_image.Clone(), ProAITaskMode.TableCsv);
        bAsk.Click += (_, _) => onOpenProAI((Bitmap)_image.Clone(), ProAITaskMode.AskCopilot);
        leftBtns.Controls.AddRange(new Control[] { bTr, bTab, bAsk });
        leftPanel.Controls.Add(pic);
        leftPanel.Controls.Add(leftBtns);

        var rightPanel = new Panel { Dock = DockStyle.Fill, Padding = new Padding(8) };
        var copyBtn = new Button { Text = "复制全部文字", Dock = DockStyle.Bottom, Height = 34, BackColor = Color.FromArgb(79, 70, 229), ForeColor = Color.White, FlatStyle = FlatStyle.Flat };
        copyBtn.Click += (_, _) => { if (!string.IsNullOrEmpty(_editor.Text)) Clipboard.SetText(_editor.Text); };
        rightPanel.Controls.Add(_editor);
        rightPanel.Controls.Add(_status);
        rightPanel.Controls.Add(copyBtn);

        split.Panel1.Controls.Add(leftPanel);
        split.Panel2.Controls.Add(rightPanel);
        Controls.Add(split);

        Shown += async (_, _) =>
        {
            try
            {
                var res = await WindowsOcrEngine.RecognizeAsync(_image);
                _editor.Text = res.FullText;
                _status.Text = $"识别完成 ({res.Blocks.Count} 段 · {res.DurationMs} ms)";
            }
            catch (Exception ex)
            {
                _status.Text = "离线 OCR 提示";
                _editor.Text = ex.Message;
            }
        };
    }

    protected override void Dispose(bool disposing)
    {
        if (disposing) _image.Dispose();
        base.Dispose(disposing);
    }
}

// MARK: - 2. Multimodal AI Workspace (Translate + In-Place, Document, Table, Formula, Ask Copilot)

public sealed class ProAIWorkspaceForm : Form
{
    private readonly Bitmap _image;
    private readonly PinForm? _sourcePin;
    private readonly Action<Bitmap> _onPinImage;
    private readonly Action _onOpenSettings;

    private ProAITaskMode _mode;
    private Bitmap? _inPlaceImage;
    private StructuredAIResult? _lastResult;
    private readonly List<CopilotMessage> _chatHistory = new();

    private readonly ComboBox _modeBox = new() { DropDownStyle = ComboBoxStyle.DropDownList, Width = 190 };
    private readonly ComboBox _providerBox = new() { DropDownStyle = ComboBoxStyle.DropDownList, Width = 220 };
    private readonly ComboBox _langBox = new() { DropDownStyle = ComboBoxStyle.DropDownList, Width = 110 };
    private readonly PictureBox _preview = new() { Dock = DockStyle.Fill, SizeMode = PictureBoxSizeMode.Zoom, BackColor = Color.FromArgb(24, 24, 30) };
    private readonly TextBox _outputBox = new() { Multiline = true, ScrollBars = ScrollBars.Both, Dock = DockStyle.Fill, Font = new Font("Consolas", 10f) };
    private readonly TextBox _chatInput = new() { Dock = DockStyle.Fill };
    private readonly Panel _chatBar = new() { Dock = DockStyle.Bottom, Height = 36, Padding = new Padding(0, 4, 0, 0) };
    private readonly Button _applyInPlaceBtn = new() { Text = "贴出/应用就地译文图", AutoSize = true, Visible = false };
    private readonly Button _copyTsvBtn = new() { Text = "复制 Excel (TSV)", AutoSize = true, Visible = false };

    public ProAIWorkspaceForm(Bitmap image, ProAITaskMode initialMode, PinForm? sourcePin, Action<Bitmap> onPinImage, Action onOpenSettings)
    {
        _image = (Bitmap)image.Clone();
        _mode = initialMode;
        _sourcePin = sourcePin;
        _onPinImage = onPinImage;
        _onOpenSettings = onOpenSettings;

        Text = "Kacha — AI 智能工作台";
        Size = new Size(980, 640);
        StartPosition = FormStartPosition.CenterScreen;
        Icon = Win32Interop.LoadAppIcon();

        var top = new FlowLayoutPanel { Dock = DockStyle.Top, Height = 44, Padding = new Padding(8, 6, 8, 6) };
        _modeBox.Items.AddRange(new object[] { "截图 AI 翻译", "文档转 Markdown / Word", "表格识别 (CSV / Excel)", "LaTeX 公式识别", "问截图 AI 副驾驶" });
        _modeBox.SelectedIndex = (int)_mode;
        _modeBox.SelectedIndexChanged += async (_, _) =>
        {
            _mode = (ProAITaskMode)_modeBox.SelectedIndex;
            UpdateModeControls();
            if (_mode != ProAITaskMode.AskCopilot) await RunTaskAsync();
        };

        foreach (var p in ConfigStore.Shared.Config.Providers)
            _providerBox.Items.Add($"{p.Name} ({p.Model})");
        int activeIdx = Math.Max(0, ConfigStore.Shared.Config.Providers.FindIndex(p => p.Id == ConfigStore.Shared.Config.ActiveProviderId));
        if (_providerBox.Items.Count > 0) _providerBox.SelectedIndex = activeIdx;

        _langBox.Items.AddRange(new object[] { "简体中文", "English", "日本語", "한국어", "Français", "Deutsch" });
        _langBox.SelectedItem = ConfigStore.Shared.Config.TargetTranslationLanguage;
        if (_langBox.SelectedIndex < 0) _langBox.SelectedIndex = 0;

        var runBtn = new Button { Text = "执行 / 刷新", AutoSize = true };
        runBtn.Click += async (_, _) => { if (_mode != ProAITaskMode.AskCopilot) await RunTaskAsync(); };
        var cfgBtn = new Button { Text = "配置 AI 引擎", AutoSize = true };
        cfgBtn.Click += (_, _) => _onOpenSettings();

        top.Controls.AddRange(new Control[] { _modeBox, _providerBox, _langBox, runBtn, cfgBtn });

        var split = new SplitContainer { Dock = DockStyle.Fill, SplitterDistance = 420 };
        _preview.Image = _image;
        var leftBottom = new FlowLayoutPanel { Dock = DockStyle.Bottom, Height = 38 };
        _applyInPlaceBtn.Click += (_, _) =>
        {
            if (_inPlaceImage == null) return;
            if (_sourcePin != null && !_sourcePin.IsDisposed) _sourcePin.ApplyInPlaceTranslation(_inPlaceImage);
            else _onPinImage((Bitmap)_inPlaceImage.Clone());
        };
        leftBottom.Controls.Add(_applyInPlaceBtn);
        split.Panel1.Controls.Add(_preview);
        split.Panel1.Controls.Add(leftBottom);

        var rightActions = new FlowLayoutPanel { Dock = DockStyle.Top, Height = 38 };
        var copyOutBtn = new Button { Text = "复制结果", AutoSize = true };
        copyOutBtn.Click += (_, _) => { if (!string.IsNullOrEmpty(_outputBox.Text)) Clipboard.SetText(_outputBox.Text); };
        _copyTsvBtn.Click += (_, _) =>
        {
            if (_lastResult?.TableRows.Count > 0)
                Clipboard.SetText(ProAIServices.RowsToTsv(_lastResult.TableRows));
        };
        var saveOutBtn = new Button { Text = "导出文件...", AutoSize = true };
        saveOutBtn.Click += (_, _) =>
        {
            string ext = _mode switch { ProAITaskMode.DocumentMarkdown => "md", ProAITaskMode.TableCsv => "csv", _ => "txt" };
            using var sfd = new SaveFileDialog { FileName = $"Kacha_AI.{ext}" };
            if (sfd.ShowDialog(this) == DialogResult.OK) File.WriteAllText(sfd.FileName, _outputBox.Text);
        };
        rightActions.Controls.AddRange(new Control[] { copyOutBtn, _copyTsvBtn, saveOutBtn });

        var sendBtn = new Button { Text = "发送", Dock = DockStyle.Right, Width = 72 };
        sendBtn.Click += async (_, _) => await SendCopilotAsync();
        _chatInput.KeyDown += async (_, e) => { if (e.KeyCode == Keys.Enter) { e.SuppressKeyPress = true; await SendCopilotAsync(); } };
        _chatBar.Controls.Add(_chatInput);
        _chatBar.Controls.Add(sendBtn);

        split.Panel2.Controls.Add(_outputBox);
        split.Panel2.Controls.Add(rightActions);
        split.Panel2.Controls.Add(_chatBar);

        Controls.Add(split);
        Controls.Add(top);

        UpdateModeControls();
        Shown += async (_, _) => { if (_mode != ProAITaskMode.AskCopilot) await RunTaskAsync(); };
    }

    private void UpdateModeControls()
    {
        _langBox.Visible = _mode == ProAITaskMode.Translate;
        _chatBar.Visible = _mode == ProAITaskMode.AskCopilot;
        _applyInPlaceBtn.Visible = _mode == ProAITaskMode.Translate && _inPlaceImage != null;
        _copyTsvBtn.Visible = _mode == ProAITaskMode.TableCsv;
        if (_mode == ProAITaskMode.AskCopilot && string.IsNullOrWhiteSpace(_outputBox.Text))
            _outputBox.Text = "在下方输入针对截图的任何问题（例如：解释这段代码/报错原因、总结要点、生成待办清单）后回车发送。\r\n";
    }

    private AIProviderConfig? SelectedProvider()
    {
        var list = ConfigStore.Shared.Config.Providers;
        return (_providerBox.SelectedIndex >= 0 && _providerBox.SelectedIndex < list.Count) ? list[_providerBox.SelectedIndex] : list.FirstOrDefault();
    }

    private async Task RunTaskAsync()
    {
        var provider = SelectedProvider();
        if (provider == null) { _outputBox.Text = "未配置 AI 服务商，请点击「配置 AI 引擎」。"; return; }

        _outputBox.Text = $"正在调用 {provider.Name} ({provider.Model}) 执行处理...";
        try
        {
            StructuredAIResult res = _mode switch
            {
                ProAITaskMode.Translate => await ProAIServices.TranslateScreenshotAsync(_image, _langBox.Text, provider),
                ProAITaskMode.DocumentMarkdown => await ProAIServices.RecognizeDocumentAsync(_image, provider),
                ProAITaskMode.TableCsv => await ProAIServices.RecognizeTableAsync(_image, provider),
                ProAITaskMode.FormulaLaTeX => await ProAIServices.RecognizeFormulaAsync(_image, provider),
                _ => new StructuredAIResult()
            };
            _lastResult = res;
            _outputBox.Text = res.PrimaryOutput;
            if (_mode == ProAITaskMode.Translate && res.Translation != null && res.Translation.Blocks.Count > 0)
            {
                _inPlaceImage?.Dispose();
                _inPlaceImage = ImageRenderer.RenderInPlaceTranslation(_image, res.Translation);
                _preview.Image = _inPlaceImage;
                _applyInPlaceBtn.Visible = true;
            }
            UpdateModeControls();
        }
        catch (Exception ex)
        {
            _outputBox.Text = $"执行失败：{ex.Message}\r\n\r\n请点击上方「配置 AI 引擎」填写 API Key 或切换至本地 Ollama 视觉模型。";
        }
    }

    private async Task SendCopilotAsync()
    {
        string q = _chatInput.Text.Trim();
        if (string.IsNullOrEmpty(q)) return;
        var provider = SelectedProvider();
        if (provider == null) return;
        _chatInput.Clear();

        _outputBox.AppendText($"\r\n[你] {q}\r\n");
        try
        {
            var hist = _chatHistory.ToList();
            _chatHistory.Add(new CopilotMessage { Role = "user", Content = q });
            string ans = await ProAIServices.AskCopilotAsync(_image, hist, q, provider);
            _chatHistory.Add(new CopilotMessage { Role = "assistant", Content = ans });
            _outputBox.AppendText($"[Kacha AI] {ans}\r\n");
        }
        catch (Exception ex)
        {
            _outputBox.AppendText($"[错误] {ex.Message}\r\n");
        }
    }

    protected override void Dispose(bool disposing)
    {
        if (disposing) { _image.Dispose(); _inPlaceImage?.Dispose(); }
        base.Dispose(disposing);
    }
}

// MARK: - 3. Beautification Studio

public sealed class BeautifyForm : Form
{
    private readonly Bitmap _source;
    private readonly List<BeautifyStyle> _presets = BeautifyStyle.Presets();
    private BeautifyStyle _style;
    private Bitmap? _rendered;
    private readonly PictureBox _preview = new() { Dock = DockStyle.Fill, SizeMode = PictureBoxSizeMode.Zoom, BackColor = Color.FromArgb(24, 24, 30) };

    public BeautifyForm(Bitmap source, Action<Bitmap> onPin, Action<Bitmap, ExportImageFormat> onSave)
    {
        _source = (Bitmap)source.Clone();
        _style = _presets[0];

        Text = "Kacha — 智能美化套壳工作室";
        Size = new Size(940, 620);
        StartPosition = FormStartPosition.CenterScreen;
        Icon = Win32Interop.LoadAppIcon();

        var side = new FlowLayoutPanel { Dock = DockStyle.Right, Width = 260, FlowDirection = FlowDirection.TopDown, WrapContents = false, Padding = new Padding(12), AutoScroll = true };

        var presetBox = new ComboBox { DropDownStyle = ComboBoxStyle.DropDownList, Width = 220 };
        foreach (var p in _presets) presetBox.Items.Add(p.Name);
        presetBox.SelectedIndex = 0;
        presetBox.SelectedIndexChanged += (_, _) => { _style = _presets[presetBox.SelectedIndex]; RefreshPreview(); };

        var ratioBox = new ComboBox { DropDownStyle = ComboBoxStyle.DropDownList, Width = 220 };
        ratioBox.Items.AddRange(new object[] { "自适应", "16:9 宽屏", "4:3 幻灯片", "1:1 正方形", "3:2 博客配图" });
        ratioBox.SelectedIndex = 0;
        ratioBox.SelectedIndexChanged += (_, _) => { _style.AspectRatio = (BeautifyAspectRatio)ratioBox.SelectedIndex; RefreshPreview(); };

        var chromeBox = new ComboBox { DropDownStyle = ComboBoxStyle.DropDownList, Width = 220 };
        chromeBox.Items.AddRange(new object[] { "无外框", "深色标题栏", "浅色标题栏", "微光描边" });
        chromeBox.SelectedIndex = 3;
        chromeBox.SelectedIndexChanged += (_, _) => { _style.WindowChrome = (WindowChromeStyle)chromeBox.SelectedIndex; RefreshPreview(); };

        var padBar = new TrackBar { Minimum = 0, Maximum = 160, Value = _style.Padding, Width = 220, TickStyle = TickStyle.None };
        padBar.ValueChanged += (_, _) => { _style.Padding = padBar.Value; RefreshPreview(); };

        var radBar = new TrackBar { Minimum = 0, Maximum = 40, Value = _style.CornerRadius, Width = 220, TickStyle = TickStyle.None };
        radBar.ValueChanged += (_, _) => { _style.CornerRadius = radBar.Value; RefreshPreview(); };

        var wmCheck = new CheckBox { Text = "显示角标水印", AutoSize = true };
        var wmInput = new TextBox { Text = _style.WatermarkText, Width = 220 };
        wmCheck.CheckedChanged += (_, _) => { _style.ShowWatermark = wmCheck.Checked; RefreshPreview(); };
        wmInput.TextChanged += (_, _) => { _style.WatermarkText = wmInput.Text; RefreshPreview(); };

        var copyBtn = new Button { Text = "复制美化图", Width = 220, Height = 34, BackColor = Color.FromArgb(79, 70, 229), ForeColor = Color.White, FlatStyle = FlatStyle.Flat };
        copyBtn.Click += (_, _) => { if (_rendered != null) Clipboard.SetImage(_rendered); };
        var pinBtn = new Button { Text = "贴图 Pin", Width = 220, Height = 30 };
        pinBtn.Click += (_, _) => { if (_rendered != null) onPin((Bitmap)_rendered.Clone()); };
        var saveBtn = new Button { Text = "保存 PNG...", Width = 220, Height = 30 };
        saveBtn.Click += (_, _) => { if (_rendered != null) onSave((Bitmap)_rendered.Clone(), ExportImageFormat.Png); };

        side.Controls.AddRange(new Control[]
        {
            new Label { Text = "背景预设", AutoSize = true }, presetBox,
            new Label { Text = "画幅比例", AutoSize = true }, ratioBox,
            new Label { Text = "窗口外框", AutoSize = true }, chromeBox,
            new Label { Text = "外边距 (Padding)", AutoSize = true }, padBar,
            new Label { Text = "卡片圆角 (Radius)", AutoSize = true }, radBar,
            wmCheck, wmInput, copyBtn, pinBtn, saveBtn
        });

        Controls.Add(_preview);
        Controls.Add(side);
        RefreshPreview();
    }

    private void RefreshPreview()
    {
        _rendered?.Dispose();
        _rendered = ImageRenderer.RenderBeautified(_source, _style);
        _preview.Image = _rendered;
    }

    protected override void Dispose(bool disposing)
    {
        if (disposing) { _source.Dispose(); _rendered?.Dispose(); }
        base.Dispose(disposing);
    }
}

// MARK: - 4. OCR-Indexed History Browser

public sealed class HistoryForm : Form
{
    private readonly ListBox _list = new() { Dock = DockStyle.Fill };
    private readonly PictureBox _preview = new() { Dock = DockStyle.Fill, SizeMode = PictureBoxSizeMode.Zoom, BackColor = Color.FromArgb(24, 24, 30) };
    private readonly TextBox _search = new() { Dock = DockStyle.Top, PlaceholderText = "搜索截图中的 OCR 文字..." };
    private List<CaptureHistoryItem> _shown = new();

    public HistoryForm(Action<Bitmap> onPin, Action<Bitmap, ProAITaskMode> onProAI, Action<Bitmap> onBeautify)
    {
        Text = "Kacha — 历史截图库（支持 OCR 全文检索）";
        Size = new Size(900, 580);
        StartPosition = FormStartPosition.CenterScreen;
        Icon = Win32Interop.LoadAppIcon();

        var split = new SplitContainer { Dock = DockStyle.Fill, SplitterDistance = 280 };
        _search.TextChanged += (_, _) => ReloadList();
        _list.SelectedIndexChanged += (_, _) => ShowSelected();
        split.Panel1.Controls.Add(_list);
        split.Panel1.Controls.Add(_search);

        var bar = new FlowLayoutPanel { Dock = DockStyle.Bottom, Height = 40 };
        Bitmap? LoadCur()
        {
            if (_list.SelectedIndex < 0 || _list.SelectedIndex >= _shown.Count) return null;
            var path = HistoryStore.Shared.GetImagePath(_shown[_list.SelectedIndex]);
            return File.Exists(path) ? new Bitmap(path) : null;
        }
        var bCopy = new Button { Text = "复制", AutoSize = true };
        var bPin = new Button { Text = "重新贴图", AutoSize = true };
        var bBeautify = new Button { Text = "美化套壳", AutoSize = true };
        var bAI = new Button { Text = "AI 工作台", AutoSize = true };
        bCopy.Click += (_, _) => { using var b = LoadCur(); if (b != null) Clipboard.SetImage(b); };
        bPin.Click += (_, _) => { var b = LoadCur(); if (b != null) onPin(b); };
        bBeautify.Click += (_, _) => { var b = LoadCur(); if (b != null) onBeautify(b); };
        bAI.Click += (_, _) => { var b = LoadCur(); if (b != null) onProAI(b, ProAITaskMode.Translate); };
        bar.Controls.AddRange(new Control[] { bCopy, bPin, bBeautify, bAI });

        split.Panel2.Controls.Add(_preview);
        split.Panel2.Controls.Add(bar);
        Controls.Add(split);
        ReloadList();
    }

    private void ReloadList()
    {
        _shown = HistoryStore.Shared.Filter(_search.Text).ToList();
        _list.Items.Clear();
        foreach (var it in _shown)
        {
            string snippet = string.IsNullOrWhiteSpace(it.OcrText) ? "" : " · " + it.OcrText.Replace("\r", " ").Replace("\n", " ");
            if (snippet.Length > 28) snippet = snippet[..28] + "…";
            _list.Items.Add($"{it.CreatedAt:MM-dd HH:mm} ({it.Width}×{it.Height}){snippet}");
        }
        if (_shown.Count > 0) _list.SelectedIndex = 0;
    }

    private void ShowSelected()
    {
        if (_list.SelectedIndex < 0 || _list.SelectedIndex >= _shown.Count) return;
        var path = HistoryStore.Shared.GetImagePath(_shown[_list.SelectedIndex]);
        if (!File.Exists(path)) return;
        var old = _preview.Image;
        _preview.Image = new Bitmap(path);
        old?.Dispose();
    }
}

// MARK: - 5. Settings Window (General, BYOK AI Engine, Recording, Privacy, Open Cloud Sync)

public sealed class SettingsForm : Form
{
    private readonly Action? _onShortcutsChanged;

    public SettingsForm(Action? onShortcutsChanged = null)
    {
        _onShortcutsChanged = onShortcutsChanged;
        Text = "Kacha 偏好设置";
        Size = new Size(740, 540);
        StartPosition = FormStartPosition.CenterScreen;
        FormBorderStyle = FormBorderStyle.FixedDialog;
        MaximizeBox = false;
        BackColor = Color.FromArgb(20, 22, 30);
        ForeColor = Color.FromArgb(236, 240, 248);
        Icon = Win32Interop.LoadAppIcon();

        var cfg = ConfigStore.Shared.Config;
        var tabs = new TabControl { Dock = DockStyle.Fill };

        // Tab 1: General & Interactive Shortcut Recorder (Alt + 1..6 default!)
        var t1 = new TabPage("通用与快捷键") { BackColor = Color.FromArgb(22, 24, 34), ForeColor = Color.White };
        var p1 = new TableLayoutPanel { Dock = DockStyle.Fill, ColumnCount = 2, Padding = new Padding(18), AutoScroll = true };
        p1.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 58));
        p1.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 42));

        int row = 0;
        var recButtons = new List<(Button Btn, Func<ShortcutBinding> Getter)>();

        void AddShortcutRow(string title, Func<ShortcutBinding> getter, Action<ShortcutBinding> setter)
        {
            p1.Controls.Add(new Label { Text = title, AutoSize = true, Margin = new Padding(0, 8, 0, 8), ForeColor = Color.FromArgb(226, 232, 240), Font = new Font("Segoe UI", 9.5f) }, 0, row);
            var btn = new Button
            {
                Text = getter().Label,
                Width = 148,
                Height = 30,
                FlatStyle = FlatStyle.Flat,
                BackColor = Color.FromArgb(35, 39, 54),
                ForeColor = Color.White,
                Font = new Font("Consolas", 9.5f, FontStyle.Bold),
                Margin = new Padding(0, 3, 0, 3)
            };
            btn.FlatAppearance.BorderColor = Color.FromArgb(99, 102, 241);
            bool listening = false;
            btn.Click += (_, _) =>
            {
                listening = true;
                btn.Text = "请按下组合键...";
                btn.BackColor = Color.FromArgb(79, 70, 229);
                btn.Focus();
            };
            btn.KeyDown += (_, ke) =>
            {
                if (!listening) return;
                ke.SuppressKeyPress = true;
                if (ke.KeyCode == Keys.Escape)
                {
                    listening = false;
                    btn.Text = getter().Label;
                    btn.BackColor = Color.FromArgb(35, 39, 54);
                    return;
                }
                if (ke.KeyCode is Keys.ControlKey or Keys.Menu or Keys.ShiftKey or Keys.LWin or Keys.RWin) return;
                uint mods = 0;
                if (ke.Control) mods |= Win32Interop.MOD_CONTROL;
                if (ke.Alt) mods |= Win32Interop.MOD_ALT;
                if (ke.Shift) mods |= Win32Interop.MOD_SHIFT;
                if (mods == 0 && !(ke.KeyCode >= Keys.F1 && ke.KeyCode <= Keys.F12)) return;

                var updated = new ShortcutBinding
                {
                    Modifiers = mods,
                    KeyCode = (int)ke.KeyCode,
                    Label = ShortcutBinding.FormatLabel(mods, ke.KeyCode)
                };
                setter(updated);
                ConfigStore.Shared.Save();
                _onShortcutsChanged?.Invoke();
                listening = false;
                btn.Text = updated.Label;
                btn.BackColor = Color.FromArgb(35, 39, 54);
            };
            recButtons.Add((btn, getter));
            p1.Controls.Add(btn, 1, row++);
        }

        AddShortcutRow("截屏与标注", () => cfg.CaptureShortcut, v => cfg.CaptureShortcut = v);
        AddShortcutRow("贴图剪贴板 (图片 / 文字)", () => cfg.PinClipboardShortcut, v => cfg.PinClipboardShortcut = v);
        AddShortcutRow("滚动长截图", () => cfg.LongCaptureShortcut, v => cfg.LongCaptureShortcut = v);
        AddShortcutRow("区域录屏 / GIF / MP4", () => cfg.RecordShortcut, v => cfg.RecordShortcut = v);
        AddShortcutRow("快捷离线 OCR", () => cfg.QuickOcrShortcut, v => cfg.QuickOcrShortcut = v);
        AddShortcutRow("显示 / 隐藏全部贴图", () => cfg.TogglePinsShortcut, v => cfg.TogglePinsShortcut = v);

        var resetBtn = new Button
        {
            Text = "恢复默认 (Alt + 1 ~ Alt + 6)",
            Width = 210,
            Height = 30,
            FlatStyle = FlatStyle.Flat,
            BackColor = Color.FromArgb(46, 51, 70),
            ForeColor = Color.White,
            Margin = new Padding(0, 10, 0, 10)
        };
        resetBtn.Click += (_, _) =>
        {
            cfg.CaptureShortcut = ShortcutBinding.DefaultCapture();
            cfg.PinClipboardShortcut = ShortcutBinding.DefaultPin();
            cfg.LongCaptureShortcut = ShortcutBinding.DefaultLongCapture();
            cfg.RecordShortcut = ShortcutBinding.DefaultRecord();
            cfg.QuickOcrShortcut = ShortcutBinding.DefaultQuickOcr();
            cfg.TogglePinsShortcut = ShortcutBinding.DefaultTogglePins();
            ConfigStore.Shared.Save();
            _onShortcutsChanged?.Invoke();
            foreach (var (b, g) in recButtons) b.Text = g().Label;
        };
        p1.Controls.Add(new Label { Text = "点击键帽直接按下组合键改绑", AutoSize = true, ForeColor = Color.FromArgb(148, 163, 184), Margin = new Padding(0, 14, 0, 6) }, 0, row);
        p1.Controls.Add(resetBtn, 1, row++);

        var snapChk = new CheckBox { Text = "启用智能窗口吸附", Checked = cfg.EnableSmartWindowSnap, AutoSize = true, ForeColor = Color.White, Margin = new Padding(0, 8, 0, 4) };
        var magChk = new CheckBox { Text = "截屏时显示像素网格放大镜与开发者吸色器 (HEX/OKLCH/Tailwind)", Checked = cfg.ShowMagnifierInCapture, AutoSize = true, ForeColor = Color.White, Margin = new Padding(0, 4, 0, 4) };
        snapChk.CheckedChanged += (_, _) => { cfg.EnableSmartWindowSnap = snapChk.Checked; ConfigStore.Shared.Save(); };
        magChk.CheckedChanged += (_, _) => { cfg.ShowMagnifierInCapture = magChk.Checked; ConfigStore.Shared.Save(); };
        p1.Controls.Add(snapChk, 0, row++);
        p1.SetColumnSpan(magChk, 2);
        p1.Controls.Add(magChk, 0, row++);
        t1.Controls.Add(p1);

        // Tab 2: BYOK AI Engine
        var t2 = new TabPage("AI 引擎 (BYOK / Ollama)");
        var p2 = new TableLayoutPanel { Dock = DockStyle.Fill, ColumnCount = 2, Padding = new Padding(14) };
        var provList = new ComboBox { DropDownStyle = ComboBoxStyle.DropDownList, Width = 360 };
        foreach (var pr in cfg.Providers) provList.Items.Add(pr.Name);
        int pIdx = Math.Max(0, cfg.Providers.FindIndex(x => x.Id == cfg.ActiveProviderId));
        provList.SelectedIndex = pIdx;

        var urlBox = new TextBox { Width = 360 };
        var modelBox = new TextBox { Width = 360 };
        var keyBox = new TextBox { Width = 360, UseSystemPasswordChar = true };
        var testStatus = new Label { AutoSize = true };

        void LoadProvider()
        {
            var pr = cfg.Providers[provList.SelectedIndex];
            urlBox.Text = pr.BaseUrl;
            modelBox.Text = pr.Model;
            keyBox.Text = pr.ApiKey;
            keyBox.Enabled = pr.Kind != AIProviderKind.Ollama;
        }
        LoadProvider();
        provList.SelectedIndexChanged += (_, _) => LoadProvider();

        var saveAiBtn = new Button { Text = "保存并设为默认引擎", Width = 160 };
        saveAiBtn.Click += (_, _) =>
        {
            var pr = cfg.Providers[provList.SelectedIndex];
            pr.BaseUrl = urlBox.Text.Trim();
            pr.Model = modelBox.Text.Trim();
            pr.ApiKey = keyBox.Text.Trim();
            cfg.ActiveProviderId = pr.Id;
            ConfigStore.Shared.Save();
            testStatus.Text = "✓ 已保存并设为默认引擎";
        };
        var testBtn = new Button { Text = "测试连通性", Width = 110 };
        testBtn.Click += async (_, _) =>
        {
            var pr = cfg.Providers[provList.SelectedIndex];
            pr.BaseUrl = urlBox.Text.Trim();
            pr.Model = modelBox.Text.Trim();
            pr.ApiKey = keyBox.Text.Trim();
            testStatus.Text = "正在测试连接...";
            try { testStatus.Text = "✓ 成功: " + await ProAIServices.TestConnectionAsync(pr); }
            catch (Exception ex) { testStatus.Text = "✗ 失败: " + ex.Message; }
        };

        p2.Controls.Add(new Label { Text = "AI 服务商:", AutoSize = true }, 0, 0); p2.Controls.Add(provList, 1, 0);
        p2.Controls.Add(new Label { Text = "Base URL:", AutoSize = true }, 0, 1); p2.Controls.Add(urlBox, 1, 1);
        p2.Controls.Add(new Label { Text = "视觉模型:", AutoSize = true }, 0, 2); p2.Controls.Add(modelBox, 1, 2);
        p2.Controls.Add(new Label { Text = "API Key:", AutoSize = true }, 0, 3); p2.Controls.Add(keyBox, 1, 3);
        var btnRow = new FlowLayoutPanel { AutoSize = true };
        btnRow.Controls.AddRange(new Control[] { saveAiBtn, testBtn });
        p2.Controls.Add(btnRow, 1, 4);
        p2.Controls.Add(testStatus, 1, 5);
        t2.Controls.Add(p2);

        // Tab 3: Recording
        var t3 = new TabPage("录屏增强");
        var p3 = new FlowLayoutPanel { Dock = DockStyle.Fill, FlowDirection = FlowDirection.TopDown, Padding = new Padding(16) };
        var kbChk = new CheckBox { Text = "录制时实时叠加键盘按键 HUD", Checked = cfg.Recording.ShowKeystrokeHud, AutoSize = true };
        var msChk = new CheckBox { Text = "录制时实时显示鼠标点击波纹", Checked = cfg.Recording.ShowMouseClicks, AutoSize = true };
        kbChk.CheckedChanged += (_, _) => { cfg.Recording.ShowKeystrokeHud = kbChk.Checked; ConfigStore.Shared.Save(); };
        msChk.CheckedChanged += (_, _) => { cfg.Recording.ShowMouseClicks = msChk.Checked; ConfigStore.Shared.Save(); };
        p3.Controls.AddRange(new Control[] { kbChk, msChk });
        t3.Controls.Add(p3);

        // Tab 4: Open Config Sync
        var t4 = new TabPage("跨端配置同步");
        var p4 = new FlowLayoutPanel { Dock = DockStyle.Fill, FlowDirection = FlowDirection.TopDown, Padding = new Padding(16), WrapContents = false };
        var modeCombo = new ComboBox { DropDownStyle = ComboBoxStyle.DropDownList, Width = 280 };
        modeCombo.Items.AddRange(new object[] { "关闭同步", "本地 / OneDrive / Git 目录同步", "WebDAV (坚果云 / Nextcloud)" });
        modeCombo.SelectedIndex = (int)cfg.Sync.Mode;
        var folderBox = new TextBox { Width = 380, Text = cfg.Sync.FolderPath, PlaceholderText = "同步目录路径" };
        var davUrlBox = new TextBox { Width = 380, Text = cfg.Sync.WebDavUrl, PlaceholderText = "WebDAV URL" };
        var davUser = new TextBox { Width = 220, Text = cfg.Sync.WebDavUsername, PlaceholderText = "WebDAV 用户名" };
        var davPass = new TextBox { Width = 220, Text = cfg.Sync.WebDavPassword, UseSystemPasswordChar = true, PlaceholderText = "WebDAV 应用密码" };
        var syncMsg = new Label { AutoSize = true };

        var pushBtn = new Button { Text = "上传配置 (默认剥离密钥)", AutoSize = true };
        var pullBtn = new Button { Text = "拉取远端配置", AutoSize = true };
        pushBtn.Click += async (_, _) =>
        {
            cfg.Sync.Mode = (SyncMode)modeCombo.SelectedIndex;
            cfg.Sync.FolderPath = folderBox.Text.Trim();
            cfg.Sync.WebDavUrl = davUrlBox.Text.Trim();
            cfg.Sync.WebDavUsername = davUser.Text.Trim();
            cfg.Sync.WebDavPassword = davPass.Text;
            ConfigStore.Shared.Save();
            try { await ConfigSyncEngine.PushConfigAsync(cfg); syncMsg.Text = "✓ 配置上传成功（与 macOS 端格式互通）"; }
            catch (Exception ex) { syncMsg.Text = "✗ " + ex.Message; }
        };
        pullBtn.Click += async (_, _) =>
        {
            cfg.Sync.Mode = (SyncMode)modeCombo.SelectedIndex;
            cfg.Sync.FolderPath = folderBox.Text.Trim();
            cfg.Sync.WebDavUrl = davUrlBox.Text.Trim();
            cfg.Sync.WebDavUsername = davUser.Text.Trim();
            cfg.Sync.WebDavPassword = davPass.Text;
            try
            {
                ConfigStore.Shared.Config = await ConfigSyncEngine.PullConfigAsync(cfg);
                ConfigStore.Shared.Save();
                syncMsg.Text = "✓ 已拉取并合并配置";
            }
            catch (Exception ex) { syncMsg.Text = "✗ " + ex.Message; }
        };
        var sBtns = new FlowLayoutPanel { AutoSize = true };
        sBtns.Controls.AddRange(new Control[] { pushBtn, pullBtn });
        p4.Controls.AddRange(new Control[] { modeCombo, folderBox, davUrlBox, davUser, davPass, sBtns, syncMsg });
        t4.Controls.Add(p4);

        tabs.TabPages.AddRange(new[] { t1, t2, t3, t4 });
        Controls.Add(tabs);
    }
}
