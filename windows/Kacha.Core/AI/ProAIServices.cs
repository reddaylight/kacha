using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;
using System.Linq;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Text;
using System.Text.Json;
using System.Threading.Tasks;
using Kacha.Core.Engines;
using Kacha.Core.Models;

namespace Kacha.Core.AI;

public sealed record AIMessageInput(string Role, string Text, string? ImageBase64Jpeg = null);

public static class ProAIServices
{
    private static readonly HttpClient Http = new() { Timeout = TimeSpan.FromSeconds(120) };

    public static async Task<string> SendVisionRequestAsync(
        AIProviderConfig provider,
        string systemPrompt,
        IReadOnlyList<AIMessageInput> messages,
        double temperature = 0.2)
    {
        if (provider.Kind != AIProviderKind.Ollama && string.IsNullOrWhiteSpace(provider.ApiKey))
            throw new InvalidOperationException($"「{provider.Name}」尚未填写 API Key。请在「偏好设置 → AI 引擎」中填写，或切换至本地 Ollama。");

        return provider.Kind switch
        {
            AIProviderKind.OpenAICompatible => await CallOpenAIAsync(provider, systemPrompt, messages, temperature),
            AIProviderKind.Gemini => await CallGeminiAsync(provider, systemPrompt, messages, temperature),
            AIProviderKind.Anthropic => await CallAnthropicAsync(provider, systemPrompt, messages, temperature),
            AIProviderKind.Ollama => await CallOllamaAsync(provider, systemPrompt, messages, temperature),
            _ => throw new NotSupportedException()
        };
    }

    public static Task<string> TestConnectionAsync(AIProviderConfig provider) =>
        SendVisionRequestAsync(provider, "Connectivity check.", new[] { new AIMessageInput("user", "Reply with exactly: OK") }, 0.0);

    public static string EncodeBase64Jpeg(Bitmap bitmap, int maxEdge = 1920)
    {
        Bitmap target = bitmap;
        bool disposeTarget = false;
        int longest = Math.Max(bitmap.Width, bitmap.Height);
        if (longest > maxEdge)
        {
            double s = (double)maxEdge / longest;
            int nw = Math.Max(1, (int)Math.Round(bitmap.Width * s));
            int nh = Math.Max(1, (int)Math.Round(bitmap.Height * s));
            target = new Bitmap(nw, nh, PixelFormat.Format32bppArgb);
            using var g = Graphics.FromImage(target);
            g.InterpolationMode = InterpolationMode.HighQualityBicubic;
            g.DrawImage(bitmap, 0, 0, nw, nh);
            disposeTarget = true;
        }
        try
        {
            using var ms = new MemoryStream();
            var jpgCodec = ImageCodecInfo.GetImageEncoders().First(c => c.FormatID == ImageFormat.Jpeg.Guid);
            using var ep = new EncoderParameters(1);
            ep.Param[0] = new EncoderParameter(System.Drawing.Imaging.Encoder.Quality, 88L);
            target.Save(ms, jpgCodec, ep);
            return Convert.ToBase64String(ms.ToArray());
        }
        finally
        {
            if (disposeTarget) target.Dispose();
        }
    }

    public static async Task<StructuredAIResult> TranslateScreenshotAsync(Bitmap image, string targetLanguage, AIProviderConfig provider)
    {
        var sw = Stopwatch.StartNew();
        OCRResult? ocr = null;
        try { ocr = await WindowsOcrEngine.RecognizeAsync(image); } catch { }
        var blocks = ocr?.Blocks ?? new List<OCRTextBlock>();
        string imgB64 = EncodeBase64Jpeg(image);

        var indexed = string.Join("\n", blocks.Select((b, i) => $"[{i}] {b.Text}"));
        string sys = $"You are an expert screenshot translator. Translate every extracted text line into {targetLanguage}. Return ONLY valid JSON: {{\"full_translation\": \"...\", \"items\": [{{\"index\": 0, \"translated\": \"...\"}}]}}";
        string usr = blocks.Count == 0
            ? $"Read all text in this screenshot and translate it into {targetLanguage}."
            : $"Translate these OCR lines into {targetLanguage}:\n{indexed}";

        string raw = await SendVisionRequestAsync(provider, sys, new[] { new AIMessageInput("user", usr, imgB64) }, 0.15);
        var translation = ParseTranslationResponse(raw, blocks, image, targetLanguage);
        sw.Stop();
        return new StructuredAIResult
        {
            Mode = ProAITaskMode.Translate,
            PrimaryOutput = translation.FullTranslated,
            SecondaryOutput = translation.FullOriginal,
            Translation = translation,
            ModelUsed = $"{provider.Name} ({provider.Model})",
            DurationMs = (int)sw.ElapsedMilliseconds
        };
    }

    public static async Task<StructuredAIResult> RecognizeDocumentAsync(Bitmap image, AIProviderConfig provider)
    {
        var sw = Stopwatch.StartNew();
        string imgB64 = EncodeBase64Jpeg(image);
        string sys = "Convert this screenshot accurately into clean Markdown preserving headings, lists, code blocks, GFM tables, and LaTeX math ($...$/$$...$$). Output ONLY Markdown.";
        string md = (await SendVisionRequestAsync(provider, sys, new[] { new AIMessageInput("user", "Extract this document into Markdown.", imgB64) }, 0.1)).Trim();
        sw.Stop();
        return new StructuredAIResult
        {
            Mode = ProAITaskMode.DocumentMarkdown,
            PrimaryOutput = md,
            SecondaryOutput = MarkdownToWordHtml(md),
            ModelUsed = $"{provider.Name} ({provider.Model})",
            DurationMs = (int)sw.ElapsedMilliseconds
        };
    }

    public static async Task<StructuredAIResult> RecognizeTableAsync(Bitmap image, AIProviderConfig provider)
    {
        var sw = Stopwatch.StartNew();
        string imgB64 = EncodeBase64Jpeg(image);
        string sys = "Extract the table accurately. Return ONLY valid JSON: {\"rows\": [[\"Header1\", \"Header2\"], [\"Val1\", \"Val2\"]]}";
        string raw = await SendVisionRequestAsync(provider, sys, new[] { new AIMessageInput("user", "Extract all rows and columns as JSON.", imgB64) }, 0.05);
        var rows = ParseTableRows(raw);
        sw.Stop();
        return new StructuredAIResult
        {
            Mode = ProAITaskMode.TableCsv,
            PrimaryOutput = rows.Count > 0 ? RowsToCsv(rows) : raw,
            SecondaryOutput = RowsToMarkdownTable(rows),
            TableRows = rows,
            ModelUsed = $"{provider.Name} ({provider.Model})",
            DurationMs = (int)sw.ElapsedMilliseconds
        };
    }

    public static async Task<StructuredAIResult> RecognizeFormulaAsync(Bitmap image, AIProviderConfig provider)
    {
        var sw = Stopwatch.StartNew();
        string imgB64 = EncodeBase64Jpeg(image);
        string sys = "Recognize all math formulas with 100% precision. Return ONLY valid JSON: {\"latex\": \"pure latex\", \"notes\": \"brief explanation\"}";
        string raw = await SendVisionRequestAsync(provider, sys, new[] { new AIMessageInput("user", "Recognize formulas into LaTeX.", imgB64) }, 0.05);
        string latex = raw.Trim();
        string notes = "";
        try
        {
            using var doc = JsonDocument.Parse(ExtractJsonObject(raw));
            if (doc.RootElement.TryGetProperty("latex", out var l)) latex = l.GetString() ?? latex;
            if (doc.RootElement.TryGetProperty("notes", out var n)) notes = n.GetString() ?? "";
        }
        catch { }
        sw.Stop();
        return new StructuredAIResult
        {
            Mode = ProAITaskMode.FormulaLaTeX,
            PrimaryOutput = latex,
            SecondaryOutput = notes,
            ModelUsed = $"{provider.Name} ({provider.Model})",
            DurationMs = (int)sw.ElapsedMilliseconds
        };
    }

    public static async Task<string> AskCopilotAsync(Bitmap image, IReadOnlyList<CopilotMessage> history, string question, AIProviderConfig provider)
    {
        string imgB64 = EncodeBase64Jpeg(image);
        string sys = "You are Kacha AI Copilot embedded inside a screenshot utility. Answer concisely and accurately in the user's language using clean Markdown.";
        var inputs = new List<AIMessageInput>();
        if (history.Count == 0)
        {
            inputs.Add(new AIMessageInput("user", question, imgB64));
        }
        else
        {
            for (int i = 0; i < history.Count; i++)
                inputs.Add(new AIMessageInput(history[i].Role, history[i].Content, i == 0 ? imgB64 : null));
            inputs.Add(new AIMessageInput("user", question));
        }
        return (await SendVisionRequestAsync(provider, sys, inputs, 0.35)).Trim();
    }

    public static TranslationResult ParseTranslationResponse(string raw, IReadOnlyList<OCRTextBlock> ocrBlocks, Bitmap? image, string targetLanguage)
    {
        string fullTranslated = raw.Trim();
        var map = new Dictionary<int, string>();
        try
        {
            using var doc = JsonDocument.Parse(ExtractJsonObject(raw));
            if (doc.RootElement.TryGetProperty("full_translation", out var ft))
                fullTranslated = ft.GetString() ?? fullTranslated;
            if (doc.RootElement.TryGetProperty("items", out var items) && items.ValueKind == JsonValueKind.Array)
            {
                foreach (var it in items.EnumerateArray())
                {
                    if (it.TryGetProperty("index", out var idx) && it.TryGetProperty("translated", out var tr))
                        map[idx.GetInt32()] = tr.GetString() ?? "";
                }
            }
        }
        catch { }

        var tBlocks = new List<TranslatedTextBlock>();
        for (int i = 0; i < ocrBlocks.Count; i++)
        {
            var ob = ocrBlocks[i];
            var (bg, fg) = image != null ? WindowsOcrEngine.SampleColorsForTextBox(image, ob.BoundingBox) : (Color.White, Color.Black);
            tBlocks.Add(new TranslatedTextBlock
            {
                OriginalText = ob.Text,
                TranslatedText = map.TryGetValue(i, out var t) ? t : ob.Text,
                BoundingBox = ob.BoundingBox,
                BackgroundColor = bg,
                TextColor = fg
            });
        }
        return new TranslationResult
        {
            TargetLanguage = targetLanguage,
            FullOriginal = string.Join("\n", ocrBlocks.Select(b => b.Text)),
            FullTranslated = string.IsNullOrEmpty(fullTranslated) ? string.Join("\n", tBlocks.Select(b => b.TranslatedText)) : fullTranslated,
            Blocks = tBlocks
        };
    }

    public static string ExtractJsonObject(string raw)
    {
        var t = raw.Trim();
        int s = t.IndexOf('{'), e = t.LastIndexOf('}');
        return (s >= 0 && e > s) ? t.Substring(s, e - s + 1) : t;
    }

    public static List<List<string>> ParseTableRows(string raw)
    {
        var result = new List<List<string>>();
        try
        {
            using var doc = JsonDocument.Parse(ExtractJsonObject(raw));
            if (doc.RootElement.TryGetProperty("rows", out var rows) && rows.ValueKind == JsonValueKind.Array)
            {
                foreach (var row in rows.EnumerateArray())
                {
                    if (row.ValueKind != JsonValueKind.Array) continue;
                    result.Add(row.EnumerateArray().Select(c => c.ToString()).ToList());
                }
            }
        }
        catch { }
        return result;
    }

    public static string RowsToCsv(IReadOnlyList<List<string>> rows) =>
        string.Join("\n", rows.Select(r => string.Join(",", r.Select(c =>
            c.Contains(',') || c.Contains('"') || c.Contains('\n') ? $"\"{c.Replace("\"", "\"\"")}\"" : c))));

    public static string RowsToTsv(IReadOnlyList<List<string>> rows) =>
        string.Join("\n", rows.Select(r => string.Join("\t", r.Select(c => c.Replace("\t", " ").Replace("\n", " ")))));

    public static string RowsToMarkdownTable(IReadOnlyList<List<string>> rows)
    {
        if (rows.Count == 0 || rows[0].Count == 0) return "";
        int cols = rows.Max(r => r.Count);
        string RowLine(List<string> r)
        {
            var padded = r.Select(c => c.Replace("|", "\\|")).ToList();
            while (padded.Count < cols) padded.Add("");
            return "| " + string.Join(" | ", padded) + " |";
        }
        var lines = new List<string> { RowLine(rows[0]), "| " + string.Join(" | ", Enumerable.Repeat("---", cols)) + " |" };
        for (int i = 1; i < rows.Count; i++) lines.Add(RowLine(rows[i]));
        return string.Join("\n", lines);
    }

    public static string MarkdownToWordHtml(string md)
    {
        var esc = System.Net.WebUtility.HtmlEncode(md);
        return $"<!DOCTYPE html><html><head><meta charset='utf-8'><style>body{{font-family:'Segoe UI',sans-serif;line-height:1.65;max-width:800px;margin:24px auto;}}</style></head><body><pre style='white-space:pre-wrap;font-family:inherit'>{esc}</pre></body></html>";
    }

    // MARK: - Protocol Clients

    private static async Task<string> CallOpenAIAsync(AIProviderConfig p, string sys, IReadOnlyList<AIMessageInput> msgs, double temp)
    {
        string baseUrl = p.BaseUrl.Trim().TrimEnd('/');
        string url = baseUrl.EndsWith("/chat/completions") ? baseUrl : $"{baseUrl}/chat/completions";

        var payloadMsgs = new List<object>();
        if (!string.IsNullOrEmpty(sys)) payloadMsgs.Add(new { role = "system", content = sys });
        foreach (var m in msgs)
        {
            if (m.ImageBase64Jpeg != null)
            {
                payloadMsgs.Add(new
                {
                    role = m.Role,
                    content = new object[]
                    {
                        new { type = "text", text = m.Text },
                        new { type = "image_url", image_url = new { url = $"data:image/jpeg;base64,{m.ImageBase64Jpeg}" } }
                    }
                });
            }
            else payloadMsgs.Add(new { role = m.Role, content = m.Text });
        }

        using var req = new HttpRequestMessage(HttpMethod.Post, url)
        {
            Content = new StringContent(JsonSerializer.Serialize(new { model = p.Model, temperature = temp, messages = payloadMsgs }), Encoding.UTF8, "application/json")
        };
        req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", p.ApiKey.Trim());
        string respStr = await SendAndReadAsync(req);
        using var doc = JsonDocument.Parse(respStr);
        return doc.RootElement.GetProperty("choices")[0].GetProperty("message").GetProperty("content").GetString() ?? "";
    }

    private static async Task<string> CallGeminiAsync(AIProviderConfig p, string sys, IReadOnlyList<AIMessageInput> msgs, double temp)
    {
        string baseUrl = p.BaseUrl.Trim().TrimEnd('/');
        string url = $"{baseUrl}/models/{p.Model}:generateContent?key={p.ApiKey.Trim()}";
        var contents = new List<object>();
        foreach (var m in msgs)
        {
            var parts = new List<object> { new { text = m.Text } };
            if (m.ImageBase64Jpeg != null)
                parts.Add(new { inline_data = new { mime_type = "image/jpeg", data = m.ImageBase64Jpeg } });
            contents.Add(new { role = m.Role == "assistant" ? "model" : "user", parts });
        }
        var body = new Dictionary<string, object>
        {
            ["contents"] = contents,
            ["generationConfig"] = new { temperature = temp }
        };
        if (!string.IsNullOrEmpty(sys)) body["systemInstruction"] = new { parts = new[] { new { text = sys } } };
        using var req = new HttpRequestMessage(HttpMethod.Post, url)
        {
            Content = new StringContent(JsonSerializer.Serialize(body), Encoding.UTF8, "application/json")
        };
        string respStr = await SendAndReadAsync(req);
        using var doc = JsonDocument.Parse(respStr);
        var partsArr = doc.RootElement.GetProperty("candidates")[0].GetProperty("content").GetProperty("parts");
        return string.Join("\n", partsArr.EnumerateArray().Where(e => e.TryGetProperty("text", out _)).Select(e => e.GetProperty("text").GetString()));
    }

    private static async Task<string> CallAnthropicAsync(AIProviderConfig p, string sys, IReadOnlyList<AIMessageInput> msgs, double temp)
    {
        string baseUrl = p.BaseUrl.Trim().TrimEnd('/');
        string url = baseUrl.EndsWith("/messages") ? baseUrl : $"{baseUrl}/messages";
        var payloadMsgs = new List<object>();
        foreach (var m in msgs)
        {
            if (m.ImageBase64Jpeg != null)
            {
                payloadMsgs.Add(new
                {
                    role = m.Role,
                    content = new object[]
                    {
                        new { type = "image", source = new { type = "base64", media_type = "image/jpeg", data = m.ImageBase64Jpeg } },
                        new { type = "text", text = m.Text }
                    }
                });
            }
            else payloadMsgs.Add(new { role = m.Role, content = m.Text });
        }
        var body = new Dictionary<string, object>
        {
            ["model"] = p.Model,
            ["max_tokens"] = 4096,
            ["temperature"] = temp,
            ["messages"] = payloadMsgs
        };
        if (!string.IsNullOrEmpty(sys)) body["system"] = sys;
        using var req = new HttpRequestMessage(HttpMethod.Post, url)
        {
            Content = new StringContent(JsonSerializer.Serialize(body), Encoding.UTF8, "application/json")
        };
        req.Headers.Add("x-api-key", p.ApiKey.Trim());
        req.Headers.Add("anthropic-version", "2023-06-01");
        string respStr = await SendAndReadAsync(req);
        using var doc = JsonDocument.Parse(respStr);
        return string.Join("\n", doc.RootElement.GetProperty("content").EnumerateArray().Where(e => e.TryGetProperty("text", out _)).Select(e => e.GetProperty("text").GetString()));
    }

    private static async Task<string> CallOllamaAsync(AIProviderConfig p, string sys, IReadOnlyList<AIMessageInput> msgs, double temp)
    {
        string baseUrl = p.BaseUrl.Trim().TrimEnd('/');
        string url = baseUrl.EndsWith("/api/chat") ? baseUrl : $"{baseUrl}/api/chat";
        var payloadMsgs = new List<object>();
        if (!string.IsNullOrEmpty(sys)) payloadMsgs.Add(new { role = "system", content = sys });
        foreach (var m in msgs)
        {
            if (m.ImageBase64Jpeg != null)
                payloadMsgs.Add(new { role = m.Role, content = m.Text, images = new[] { m.ImageBase64Jpeg } });
            else
                payloadMsgs.Add(new { role = m.Role, content = m.Text });
        }
        using var req = new HttpRequestMessage(HttpMethod.Post, url)
        {
            Content = new StringContent(JsonSerializer.Serialize(new { model = p.Model, stream = false, options = new { temperature = temp }, messages = payloadMsgs }), Encoding.UTF8, "application/json")
        };
        string respStr = await SendAndReadAsync(req);
        using var doc = JsonDocument.Parse(respStr);
        return doc.RootElement.GetProperty("message").GetProperty("content").GetString() ?? "";
    }

    private static async Task<string> SendAndReadAsync(HttpRequestMessage req)
    {
        using var resp = await Http.SendAsync(req);
        string body = await resp.Content.ReadAsStringAsync();
        if (!resp.IsSuccessStatusCode)
            throw new HttpRequestException($"AI 接口错误 (HTTP {(int)resp.StatusCode}): {(body.Length > 220 ? body[..220] : body)}");
        return body;
    }
}
