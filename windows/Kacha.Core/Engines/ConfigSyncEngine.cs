using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.Linq;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Text;
using System.Text.Encodings.Web;
using System.Text.Json;
using System.Text.Json.Serialization;
using System.Threading.Tasks;
using Kacha.Core.Models;

namespace Kacha.Core.Engines;

public static class ConfigSyncEngine
{
    private static readonly HttpClient Http = new();
    private static readonly JsonSerializerOptions JsonOpts = new()
    {
        WriteIndented = true,
        PropertyNamingPolicy = JsonNamingPolicy.CamelCase,
        Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping,
        Converters = { new JsonStringEnumConverter() }
    };

    public static async Task PushConfigAsync(KachaConfig config, bool includeSecrets = false)
    {
        if (config.Sync.Mode == SyncMode.Disabled)
            throw new InvalidOperationException("云同步未开启");

        var cloned = JsonSerializer.Deserialize<KachaConfig>(JsonSerializer.Serialize(config, JsonOpts), JsonOpts)!;
        if (!includeSecrets)
        {
            foreach (var p in cloned.Providers) p.ApiKey = "";
            cloned.Sync.WebDavPassword = "";
        }

        string json = JsonSerializer.Serialize(cloned, JsonOpts);
        if (config.Sync.Mode == SyncMode.LocalFolder)
        {
            if (string.IsNullOrWhiteSpace(config.Sync.FolderPath))
                throw new InvalidOperationException("请先选择同步目录");
            Directory.CreateDirectory(config.Sync.FolderPath);
            await File.WriteAllTextAsync(Path.Combine(config.Sync.FolderPath, "kacha-config.json"), json);
        }
        else if (config.Sync.Mode == SyncMode.WebDav)
        {
            string url = ResolveWebDavUrl(config.Sync.WebDavUrl);
            using var req = new HttpRequestMessage(HttpMethod.Put, url)
            {
                Content = new StringContent(json, Encoding.UTF8, "application/json")
            };
            ApplyBasicAuth(req, config.Sync.WebDavUsername, config.Sync.WebDavPassword);
            using var resp = await Http.SendAsync(req);
            resp.EnsureSuccessStatusCode();
        }
    }

    public static async Task<KachaConfig> PullConfigAsync(KachaConfig current)
    {
        if (current.Sync.Mode == SyncMode.Disabled)
            throw new InvalidOperationException("云同步未开启");

        string json;
        if (current.Sync.Mode == SyncMode.LocalFolder)
        {
            string path = Path.Combine(current.Sync.FolderPath, "kacha-config.json");
            if (!File.Exists(path)) throw new FileNotFoundException($"未找到同步文件: {path}");
            json = await File.ReadAllTextAsync(path);
        }
        else
        {
            string url = ResolveWebDavUrl(current.Sync.WebDavUrl);
            using var req = new HttpRequestMessage(HttpMethod.Get, url);
            ApplyBasicAuth(req, current.Sync.WebDavUsername, current.Sync.WebDavPassword);
            using var resp = await Http.SendAsync(req);
            resp.EnsureSuccessStatusCode();
            json = await resp.Content.ReadAsStringAsync();
        }

        var imported = JsonSerializer.Deserialize<KachaConfig>(json, JsonOpts)
            ?? throw new InvalidOperationException("远端配置文件解析失败");

        var localKeys = current.Providers.ToDictionary(p => p.Name, p => p.ApiKey);
        foreach (var p in imported.Providers)
        {
            if (string.IsNullOrEmpty(p.ApiKey) && localKeys.TryGetValue(p.Name, out var existing) && !string.IsNullOrEmpty(existing))
                p.ApiKey = existing;
        }
        if (string.IsNullOrEmpty(imported.Sync.WebDavPassword))
            imported.Sync.WebDavPassword = current.Sync.WebDavPassword;

        return imported;
    }

    private static string ResolveWebDavUrl(string raw)
    {
        var trimmed = raw.Trim().TrimEnd('/');
        if (string.IsNullOrEmpty(trimmed)) throw new InvalidOperationException("WebDAV URL 为空");
        return trimmed.EndsWith(".json", StringComparison.OrdinalIgnoreCase) ? trimmed : $"{trimmed}/kacha-config.json";
    }

    private static void ApplyBasicAuth(HttpRequestMessage req, string user, string pass)
    {
        if (string.IsNullOrEmpty(user)) return;
        var token = Convert.ToBase64String(Encoding.UTF8.GetBytes($"{user}:{pass}"));
        req.Headers.Authorization = new AuthenticationHeaderValue("Basic", token);
    }
}

public sealed class HistoryStore
{
    public static HistoryStore Shared { get; } = new();
    private readonly string _dir;
    private readonly string _indexPath;
    private readonly List<CaptureHistoryItem> _items = new();
    private static readonly JsonSerializerOptions JsonOpts = new() { WriteIndented = true };

    public IReadOnlyList<CaptureHistoryItem> Items => _items;

    public HistoryStore(string? baseDir = null)
    {
        _dir = baseDir ?? Path.Combine(KachaConfig.AppDataDirectory, "history");
        _indexPath = Path.Combine(_dir, "index.json");
        Directory.CreateDirectory(_dir);
        Load();
    }

    public void Load()
    {
        _items.Clear();
        if (!File.Exists(_indexPath)) return;
        try
        {
            var list = JsonSerializer.Deserialize<List<CaptureHistoryItem>>(File.ReadAllText(_indexPath));
            if (list != null) _items.AddRange(list.OrderByDescending(i => i.CreatedAt));
        }
        catch { }
    }

    public CaptureHistoryItem SaveCapture(Bitmap bitmap, string ocrText = "")
    {
        var id = Guid.NewGuid().ToString();
        var file = $"{id}.png";
        var full = Path.Combine(_dir, file);
        bitmap.Save(full, ImageFormat.Png);

        var item = new CaptureHistoryItem
        {
            Id = id,
            CreatedAt = DateTime.Now,
            ImageFileName = file,
            Width = bitmap.Width,
            Height = bitmap.Height,
            OcrText = ocrText
        };
        _items.Insert(0, item);
        int max = Math.Max(20, ConfigStore.Shared.Config.MaxHistoryItems);
        while (_items.Count > max)
        {
            var old = _items[^1];
            try { File.Delete(Path.Combine(_dir, old.ImageFileName)); } catch { }
            _items.RemoveAt(_items.Count - 1);
        }
        Persist();

        // Background offline Windows OCR indexing
        if (string.IsNullOrEmpty(ocrText))
        {
            var clone = (Bitmap)bitmap.Clone();
            _ = Task.Run(async () =>
            {
                try
                {
                    var res = await WindowsOcrEngine.RecognizeAsync(clone);
                    if (!string.IsNullOrWhiteSpace(res.FullText))
                    {
                        item.OcrText = res.FullText;
                        Persist();
                    }
                }
                catch { }
                finally { clone.Dispose(); }
            });
        }
        return item;
    }

    public string GetImagePath(CaptureHistoryItem item) => Path.Combine(_dir, item.ImageFileName);

    public IEnumerable<CaptureHistoryItem> Filter(string query)
    {
        if (string.IsNullOrWhiteSpace(query)) return _items;
        return _items.Where(i => i.OcrText.Contains(query.Trim(), StringComparison.OrdinalIgnoreCase));
    }

    public void Delete(string id)
    {
        var found = _items.FirstOrDefault(i => i.Id == id);
        if (found != null)
        {
            try { File.Delete(GetImagePath(found)); } catch { }
            _items.Remove(found);
            Persist();
        }
    }

    private void Persist()
    {
        try { File.WriteAllText(_indexPath, JsonSerializer.Serialize(_items, JsonOpts)); } catch { }
    }
}
