using System;
using System.Collections.Generic;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Text.Encodings.Web;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace Kacha.Core.Models;

public enum AIProviderKind
{
    OpenAICompatible,
    Gemini,
    Anthropic,
    Ollama
}

public sealed class AIProviderConfig
{
    public string Id { get; set; } = Guid.NewGuid().ToString();
    public string Name { get; set; } = "OpenAI GPT-4o";
    public AIProviderKind Kind { get; set; } = AIProviderKind.OpenAICompatible;
    public string BaseUrl { get; set; } = "https://api.openai.com/v1";
    public string ApiKey { get; set; } = "";
    public string Model { get; set; } = "gpt-4o-mini";
    public double TimeoutSeconds { get; set; } = 60;

    public static List<AIProviderConfig> DefaultPresets() => new()
    {
        new() { Name = "OpenAI GPT-4o", Kind = AIProviderKind.OpenAICompatible, BaseUrl = "https://api.openai.com/v1", Model = "gpt-4o-mini" },
        new() { Name = "Google Gemini", Kind = AIProviderKind.Gemini, BaseUrl = "https://generativelanguage.googleapis.com/v1beta", Model = "gemini-2.5-flash" },
        new() { Name = "Qwen-VL (DashScope)", Kind = AIProviderKind.OpenAICompatible, BaseUrl = "https://dashscope.aliyuncs.com/compatible-mode/v1", Model = "qwen2.5-vl-72b-instruct" },
        new() { Name = "Anthropic Claude", Kind = AIProviderKind.Anthropic, BaseUrl = "https://api.anthropic.com/v1", Model = "claude-3-7-sonnet-latest" },
        new() { Name = "本地 Ollama 视觉模型", Kind = AIProviderKind.Ollama, BaseUrl = "http://127.0.0.1:11434", Model = "qwen2.5vl:7b" }
    };
}

public enum ExportImageFormat
{
    Png,
    Jpeg,
    Pdf
}

public enum RedactionStyle
{
    Mosaic,
    Blur,
    SolidBlack
}

public sealed class PrivacyConfig
{
    public bool AutoDetectApiKeys { get; set; } = true;
    public bool AutoDetectJwt { get; set; } = true;
    public bool AutoDetectEmails { get; set; } = true;
    public bool AutoDetectPhones { get; set; } = true;
    public bool AutoDetectIps { get; set; } = true;
    public bool AutoDetectIdCards { get; set; } = true;
    public bool AutoDetectBankCards { get; set; } = true;
    public List<string> CustomRegexPatterns { get; set; } = new();
    public RedactionStyle RedactionStyle { get; set; } = RedactionStyle.Mosaic;
}

public sealed class RecordingConfig
{
    public string DefaultFormat { get; set; } = "gif"; // gif | mp4
    public int VideoFps { get; set; } = 24;
    public int GifFps { get; set; } = 12;
    public bool ShowKeystrokeHud { get; set; } = true;
    public bool ShowMouseClicks { get; set; } = true;
    public int MaxGifWidth { get; set; } = 1280;
}

public enum SyncMode
{
    Disabled,
    LocalFolder,
    WebDav
}

public sealed class SyncConfig
{
    public SyncMode Mode { get; set; } = SyncMode.Disabled;
    public string FolderPath { get; set; } = "";
    public string WebDavUrl { get; set; } = "";
    public string WebDavUsername { get; set; } = "";
    public string WebDavPassword { get; set; } = "";
}

public sealed class ShortcutBinding
{
    public uint Modifiers { get; set; } = 0x0001; // MOD_ALT
    public int KeyCode { get; set; } = (int)System.Windows.Forms.Keys.D1;
    public string Label { get; set; } = "Alt + 1";

    public static ShortcutBinding DefaultCapture() => new() { Modifiers = 0x0001, KeyCode = (int)System.Windows.Forms.Keys.D1, Label = "Alt + 1" };
    public static ShortcutBinding DefaultPin() => new() { Modifiers = 0x0001, KeyCode = (int)System.Windows.Forms.Keys.D2, Label = "Alt + 2" };
    public static ShortcutBinding DefaultLongCapture() => new() { Modifiers = 0x0001, KeyCode = (int)System.Windows.Forms.Keys.D3, Label = "Alt + 3" };
    public static ShortcutBinding DefaultRecord() => new() { Modifiers = 0x0001, KeyCode = (int)System.Windows.Forms.Keys.D4, Label = "Alt + 4" };
    public static ShortcutBinding DefaultQuickOcr() => new() { Modifiers = 0x0001, KeyCode = (int)System.Windows.Forms.Keys.D5, Label = "Alt + 5" };
    public static ShortcutBinding DefaultTogglePins() => new() { Modifiers = 0x0001, KeyCode = (int)System.Windows.Forms.Keys.D6, Label = "Alt + 6" };

    public static string FormatLabel(uint modifiers, System.Windows.Forms.Keys key)
    {
        var parts = new List<string>();
        if ((modifiers & 0x0002) != 0) parts.Add("Ctrl");
        if ((modifiers & 0x0001) != 0) parts.Add("Alt");
        if ((modifiers & 0x0004) != 0) parts.Add("Shift");
        string k = key switch
        {
            >= System.Windows.Forms.Keys.D0 and <= System.Windows.Forms.Keys.D9 => ((char)('0' + (key - System.Windows.Forms.Keys.D0))).ToString(),
            _ => key.ToString()
        };
        parts.Add(k);
        return string.Join(" + ", parts);
    }
}

public sealed class KachaConfig
{
    public ShortcutBinding CaptureShortcut { get; set; } = ShortcutBinding.DefaultCapture();
    public ShortcutBinding PinClipboardShortcut { get; set; } = ShortcutBinding.DefaultPin();
    public ShortcutBinding LongCaptureShortcut { get; set; } = ShortcutBinding.DefaultLongCapture();
    public ShortcutBinding RecordShortcut { get; set; } = ShortcutBinding.DefaultRecord();
    public ShortcutBinding QuickOcrShortcut { get; set; } = ShortcutBinding.DefaultQuickOcr();
    public ShortcutBinding TogglePinsShortcut { get; set; } = ShortcutBinding.DefaultTogglePins();

    public string AutoSaveDirectory { get; set; } = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.MyPictures),
        "Kacha"
    );
    public ExportImageFormat DefaultExportFormat { get; set; } = ExportImageFormat.Png;
    public bool AutoSaveToDiskOnCopy { get; set; } = false;
    public bool ShowMagnifierInCapture { get; set; } = true;
    public bool EnableSmartWindowSnap { get; set; } = true;
    public string TargetTranslationLanguage { get; set; } = "简体中文";
    public int MaxHistoryItems { get; set; } = 200;

    public List<AIProviderConfig> Providers { get; set; } = AIProviderConfig.DefaultPresets();
    public string? ActiveProviderId { get; set; }
    public RecordingConfig Recording { get; set; } = new();
    public PrivacyConfig Privacy { get; set; } = new();
    public SyncConfig Sync { get; set; } = new();

    [JsonIgnore]
    public AIProviderConfig? ActiveProvider =>
        Providers.FirstOrDefault(p => p.Id == ActiveProviderId) ?? Providers.FirstOrDefault();

    public static string AppDataDirectory
    {
        get
        {
            var dir = Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData),
                "Kacha"
            );
            Directory.CreateDirectory(dir);
            return dir;
        }
    }

    public static string ConfigFilePath => Path.Combine(AppDataDirectory, "config.json");
}

public sealed class ConfigStore
{
    public static ConfigStore Shared { get; } = new();
    private static readonly JsonSerializerOptions JsonOpts = new()
    {
        WriteIndented = true,
        PropertyNamingPolicy = JsonNamingPolicy.CamelCase,
        Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping,
        Converters = { new JsonStringEnumConverter() }
    };

    public KachaConfig Config { get; set; }
    private readonly string _path;

    public ConfigStore(string? path = null)
    {
        _path = path ?? KachaConfig.ConfigFilePath;
        Config = LoadInternal(_path);
    }

    private static KachaConfig LoadInternal(string path)
    {
        try
        {
            if (File.Exists(path))
            {
                var json = File.ReadAllText(path);
                var cfg = JsonSerializer.Deserialize<KachaConfig>(json, JsonOpts);
                if (cfg != null)
                {
                    if (cfg.Providers.Count == 0) cfg.Providers = AIProviderConfig.DefaultPresets();
                    cfg.ActiveProviderId ??= cfg.Providers[0].Id;
                    return cfg;
                }
            }
        }
        catch { }

        var fresh = new KachaConfig();
        fresh.ActiveProviderId = fresh.Providers[0].Id;
        return fresh;
    }

    public void Save()
    {
        var dir = Path.GetDirectoryName(_path);
        if (!string.IsNullOrEmpty(dir)) Directory.CreateDirectory(dir);
        File.WriteAllText(_path, JsonSerializer.Serialize(Config, JsonOpts));
    }
}

public enum AnnotationToolKind
{
    Select,
    Rectangle,
    Ellipse,
    Arrow,
    Line,
    Freehand,
    Highlighter,
    Text,
    StepNumber,
    Mosaic,
    Blur,
    SmartErase,
    RedactSolid
}

public sealed class AnnotationItem
{
    public string Id { get; set; } = Guid.NewGuid().ToString();
    public AnnotationToolKind Kind { get; set; }
    public RectangleF Rect { get; set; }
    public PointF StartPoint { get; set; }
    public PointF EndPoint { get; set; }
    public List<PointF> Points { get; set; } = new();
    public string ColorHex { get; set; } = "#FF3B30";
    public float StrokeWidth { get; set; } = 4f;
    public bool IsFilled { get; set; }
    public string Text { get; set; } = "";
    public float FontSize { get; set; } = 22f;
    public int StepNumber { get; set; } = 1;

    public Color GetDrawingColor()
    {
        try { return ColorTranslator.FromHtml(ColorHex); }
        catch { return Color.FromArgb(255, 59, 48); }
    }
}

public enum BeautifyAspectRatio
{
    Auto,
    Ratio16x9,
    Ratio4x3,
    Ratio1x1,
    Ratio3x2
}

public enum WindowChromeStyle
{
    None,
    DarkTitlebar,
    LightTitlebar,
    GlassBorder
}

public sealed class BeautifyStyle
{
    public string Id { get; set; } = "aurora";
    public string Name { get; set; } = "极光紫蓝";
    public string[] GradientHexes { get; set; } = new[] { "#6366F1", "#8B5CF6", "#06B6D4" };
    public float GradientAngle { get; set; } = 135f;
    public bool IsTransparent { get; set; }
    public int Padding { get; set; } = 60;
    public int CornerRadius { get; set; } = 18;
    public int ShadowRadius { get; set; } = 32;
    public BeautifyAspectRatio AspectRatio { get; set; } = BeautifyAspectRatio.Auto;
    public WindowChromeStyle WindowChrome { get; set; } = WindowChromeStyle.GlassBorder;
    public bool ShowWatermark { get; set; }
    public string WatermarkText { get; set; } = "Made with Kacha";

    public static List<BeautifyStyle> Presets() => new()
    {
        new() { Id = "aurora", Name = "极光紫蓝", GradientHexes = new[] { "#6366F1", "#8B5CF6", "#06B6D4" }, WindowChrome = WindowChromeStyle.GlassBorder },
        new() { Id = "sunset", Name = "落日余晖", GradientHexes = new[] { "#FF6B6B", "#F59E0B", "#EC4899" }, WindowChrome = WindowChromeStyle.GlassBorder },
        new() { Id = "ocean", Name = "深海微光", GradientHexes = new[] { "#0F172A", "#1D4ED8", "#38BDF8" }, WindowChrome = WindowChromeStyle.DarkTitlebar },
        new() { Id = "mint", Name = "薄荷清风", GradientHexes = new[] { "#10B981", "#34D399", "#3B82F6" }, WindowChrome = WindowChromeStyle.LightTitlebar },
        new() { Id = "obsidian", Name = "暗夜石墨", GradientHexes = new[] { "#18181B", "#27272A", "#3F3F46" }, WindowChrome = WindowChromeStyle.DarkTitlebar },
        new() { Id = "paper", Name = "极简白纸", GradientHexes = new[] { "#F8FAFC", "#E2E8F0" }, WindowChrome = WindowChromeStyle.LightTitlebar },
        new() { Id = "transparent", Name = "透明投影", GradientHexes = Array.Empty<string>(), IsTransparent = true, Padding = 44, WindowChrome = WindowChromeStyle.None }
    };
}

public sealed class OCRTextBlock
{
    public string Text { get; set; } = "";
    /// <summary>Normalized top-left bounding box in [0, 1].</summary>
    public RectangleF BoundingBox { get; set; }
}

public sealed class OCRResult
{
    public string FullText { get; set; } = "";
    public List<OCRTextBlock> Blocks { get; set; } = new();
    public int DurationMs { get; set; }
}

public sealed class TranslatedTextBlock
{
    public string OriginalText { get; set; } = "";
    public string TranslatedText { get; set; } = "";
    public RectangleF BoundingBox { get; set; }
    public Color BackgroundColor { get; set; } = Color.White;
    public Color TextColor { get; set; } = Color.Black;
}

public sealed class TranslationResult
{
    public string TargetLanguage { get; set; } = "简体中文";
    public string FullOriginal { get; set; } = "";
    public string FullTranslated { get; set; } = "";
    public List<TranslatedTextBlock> Blocks { get; set; } = new();
}

public enum ProAITaskMode
{
    Translate,
    DocumentMarkdown,
    TableCsv,
    FormulaLaTeX,
    AskCopilot
}

public sealed class StructuredAIResult
{
    public ProAITaskMode Mode { get; set; }
    public string PrimaryOutput { get; set; } = "";
    public string SecondaryOutput { get; set; } = "";
    public List<List<string>> TableRows { get; set; } = new();
    public TranslationResult? Translation { get; set; }
    public string ModelUsed { get; set; } = "";
    public int DurationMs { get; set; }
}

public sealed class CopilotMessage
{
    public string Role { get; set; } = "user"; // user | assistant
    public string Content { get; set; } = "";
    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
}

public enum VisualDiffMode
{
    SplitSlider,
    PixelHeatmap,
    OnionSkin
}

public sealed class CaptureHistoryItem
{
    public string Id { get; set; } = Guid.NewGuid().ToString();
    public DateTime CreatedAt { get; set; } = DateTime.Now;
    public string ImageFileName { get; set; } = "";
    public int Width { get; set; }
    public int Height { get; set; }
    public string OcrText { get; set; } = "";
}
