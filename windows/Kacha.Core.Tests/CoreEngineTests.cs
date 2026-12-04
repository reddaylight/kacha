using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.Linq;
using System.Text;
using System.Threading.Tasks;
using Kacha.Core.AI;
using Kacha.Core.Engines;
using Kacha.Core.Models;
using Xunit;

namespace Kacha.Core.Tests;

public class CoreEngineTests
{
    [Fact]
    public void ColorInspector_MatchesTailwindAndOklch()
    {
        var indigo = new InspectedColor(99, 102, 241);
        Assert.Equal("#6366F1", indigo.Hex);
        Assert.Equal("indigo-500", indigo.TailwindToken);
        Assert.StartsWith("oklch(", indigo.Oklch);

        using var bmp = new Bitmap(20, 20, PixelFormat.Format32bppArgb);
        using (var g = Graphics.FromImage(bmp)) g.Clear(Color.FromArgb(255, 99, 102, 241));
        var sampled = ColorInspector.SamplePixel(bmp, 10, 10);
        Assert.NotNull(sampled);
        Assert.Equal("indigo-500", sampled!.TailwindToken);
    }

    [Fact]
    public void PrivacyRedactor_DetectsSecretsAndValidatesLuhn()
    {
        var blocks = new List<OCRTextBlock>
        {
            new() { Text = "OPENAI_API_KEY=sk-proj-abc1234567890XYZ987654", BoundingBox = new RectangleF(0.05f, 0.1f, 0.8f, 0.05f) },
            new() { Text = "Mail alice@example.com Tel 13812345678 IP 192.168.10.42 127.0.0.1", BoundingBox = new RectangleF(0.05f, 0.2f, 0.8f, 0.05f) },
            new() { Text = "Card 4532 0151 1283 0366 Fake 1234567890123456", BoundingBox = new RectangleF(0.05f, 0.3f, 0.8f, 0.05f) },
            new() { Text = "eyJhbGciOiJIUzI1NiJ9.eyJ1c2VyIjoiYWRtaW4ifQ.SflKxwRJSMeKKF2QT4fwpMeJf36POk6yJV_adQssw5c", BoundingBox = new RectangleF(0.05f, 0.4f, 0.9f, 0.05f) }
        };

        var matches = PrivacyRedactor.DetectSensitiveRegions(blocks, new Size(1000, 1000));
        var cats = matches.Select(m => m.Category).ToHashSet();

        Assert.Contains(PrivacyCategory.ApiKey, cats);
        Assert.Contains(PrivacyCategory.Email, cats);
        Assert.Contains(PrivacyCategory.Phone, cats);
        Assert.Contains(PrivacyCategory.IpAddress, cats);
        Assert.Contains(PrivacyCategory.BankCard, cats);
        Assert.Contains(PrivacyCategory.Jwt, cats);
        Assert.DoesNotContain(matches, m => m.MatchedText == "127.0.0.1");
        Assert.DoesNotContain(matches, m => m.MatchedText == "1234567890123456");
    }

    [Fact]
    public void SmartEraser_ReconstructsCleanBackground()
    {
        using var src = new Bitmap(120, 120, PixelFormat.Format32bppArgb);
        using (var g = Graphics.FromImage(src))
        {
            g.Clear(Color.FromArgb(255, 180, 210, 240));
            using var b = new SolidBrush(Color.Black);
            g.FillRectangle(b, 48, 48, 24, 24);
        }

        using var erased = SmartEraserEngine.EraseRect(src, new RectangleF(46, 46, 28, 28));
        var center = erased.GetPixel(60, 60);
        Assert.InRange(Math.Abs(center.R - 180), 0, 8);
        Assert.InRange(Math.Abs(center.G - 210), 0, 8);
        Assert.InRange(Math.Abs(center.B - 240), 0, 8);
    }

    [Fact]
    public void LongScreenshotStitcher_StitchesVerticalFrames()
    {
        using var doc = new Bitmap(240, 600, PixelFormat.Format32bppArgb);
        using (var g = Graphics.FromImage(doc))
        {
            g.Clear(Color.FromArgb(255, 248, 248, 250));
            for (int i = 0; i < 20; i++)
            {
                using var b = new SolidBrush(Color.FromArgb(255, (i * 47) % 200 + 30, (i * 89) % 200 + 30, (i * 131) % 200 + 30));
                g.FillRectangle(b, 16 + (i * 19) % 60, i * 30 + 4, 120, 18);
            }
        }

        using var f1 = doc.Clone(new Rectangle(0, 0, 240, 300), PixelFormat.Format32bppArgb);
        using var f2 = doc.Clone(new Rectangle(0, 120, 240, 300), PixelFormat.Format32bppArgb);
        using var f3 = doc.Clone(new Rectangle(0, 240, 240, 300), PixelFormat.Format32bppArgb);

        using var stitcher = new LongScreenshotStitcher(StitchDirection.Vertical);
        Assert.True(stitcher.AddFrame(f1).DidAppend);
        Assert.True(stitcher.AddFrame(f2).DidAppend);
        Assert.True(stitcher.AddFrame(f3).DidAppend);
        Assert.Equal(3, stitcher.FrameCount);

        using var result = stitcher.CurrentImageCopy()!;
        Assert.InRange(Math.Abs(result.Height - 540), 0, 8);
    }

    [Fact]
    public void RendererBeautifyDiffAndPdfExport_WorkCorrectly()
    {
        using var a = new Bitmap(200, 120, PixelFormat.Format32bppArgb);
        using var b = new Bitmap(200, 120, PixelFormat.Format32bppArgb);
        using (var ga = Graphics.FromImage(a)) ga.Clear(Color.FromArgb(255, 50, 100, 200));
        using (var gb = Graphics.FromImage(b))
        {
            gb.Clear(Color.FromArgb(255, 50, 100, 200));
            using var rb = new SolidBrush(Color.FromArgb(255, 230, 40, 40));
            gb.FillRectangle(rb, 80, 30, 60, 60);
        }

        var items = new List<AnnotationItem>
        {
            new() { Kind = AnnotationToolKind.Rectangle, Rect = new RectangleF(10, 10, 80, 40) },
            new() { Kind = AnnotationToolKind.Arrow, StartPoint = new PointF(20, 20), EndPoint = new PointF(150, 90) },
            new() { Kind = AnnotationToolKind.StepNumber, StartPoint = new PointF(35, 35), StepNumber = 1 }
        };
        using var annotated = ImageRenderer.RenderAnnotated(a, items);
        Assert.Equal(200, annotated.Width);

        var style = BeautifyStyle.Presets()[0];
        style.AspectRatio = BeautifyAspectRatio.Ratio16x9;
        using var beautified = ImageRenderer.RenderBeautified(a, style);
        Assert.InRange((double)beautified.Width / beautified.Height, 1.72, 1.84);

        using var diff = ImageRenderer.RenderVisualDiff(a, b, 0.5, VisualDiffMode.PixelHeatmap);
        Assert.True(diff.GetPixel(110, 60).R > 150);

        byte[] pdf = ImageRenderer.ExportPdfBytes(annotated);
        Assert.Equal("%PDF-", Encoding.ASCII.GetString(pdf, 0, 5));
    }

    [Fact]
    public async Task ProAIParsersAndConfigSync_RoundTripSafely()
    {
        var rows = ProAIServices.ParseTableRows("```json\n{\"rows\":[[\"Name\",\"Val, 1\"],[\"Kacha\",\"100\"]]}\n```");
        Assert.Equal(2, rows.Count);
        Assert.Equal("Name,\"Val, 1\"\nKacha,100", ProAIServices.RowsToCsv(rows));
        Assert.Contains("| Kacha | 100 |", ProAIServices.RowsToMarkdownTable(rows));

        string tempDir = Path.Combine(Path.GetTempPath(), $"kacha-win-sync-{Guid.NewGuid():N}");
        try
        {
            var cfg = new KachaConfig { TargetTranslationLanguage = "日本語" };
            cfg.Providers[0].ApiKey = "sk-secret-key";
            cfg.Sync.Mode = SyncMode.LocalFolder;
            cfg.Sync.FolderPath = tempDir;

            await ConfigSyncEngine.PushConfigAsync(cfg, includeSecrets: false);
            string syncedText = await File.ReadAllTextAsync(Path.Combine(tempDir, "kacha-config.json"));
            Assert.DoesNotContain("sk-secret-key", syncedText);
            Assert.Contains("日本語", syncedText);

            var localPull = new KachaConfig();
            localPull.Providers[0].ApiKey = "sk-secret-key";
            localPull.Sync.Mode = SyncMode.LocalFolder;
            localPull.Sync.FolderPath = tempDir;

            var merged = await ConfigSyncEngine.PullConfigAsync(localPull);
            Assert.Equal("日本語", merged.TargetTranslationLanguage);
            Assert.Equal("sk-secret-key", merged.Providers[0].ApiKey);
        }
        finally
        {
            if (Directory.Exists(tempDir)) Directory.Delete(tempDir, true);
        }
    }
}
