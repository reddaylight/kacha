using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using Kacha.Core.Models;
using Windows.Globalization;
using Windows.Graphics.Imaging;
using Windows.Media.Ocr;
using Windows.Storage.Streams;

namespace Kacha.Core.Engines;

/// <summary>
/// Built-in offline Windows 10/11 WinRT OCR engine (Windows.Media.Ocr) with zero external downloads.
/// </summary>
public static class WindowsOcrEngine
{
    public static async Task<OCRResult> RecognizeAsync(Bitmap bitmap)
    {
        var sw = Stopwatch.StartNew();
        OcrEngine? engine = OcrEngine.TryCreateFromUserProfileLanguages();
        if (engine == null)
        {
            var langs = OcrEngine.AvailableRecognizerLanguages;
            if (langs.Count > 0)
                engine = OcrEngine.TryCreateFromLanguage(langs[0]);
            else
                engine = OcrEngine.TryCreateFromLanguage(new Language("en-US"));
        }

        if (engine == null)
            throw new InvalidOperationException("当前 Windows 系统未安装可用的离线 OCR 语言包。请在 Windows「设置 → 时间和语言 → 语言」中添加中文/英文语言包。");

        using var ms = new MemoryStream();
        bitmap.Save(ms, ImageFormat.Png);
        ms.Position = 0;

        using var ras = new InMemoryRandomAccessStream();
        using (var writer = new DataWriter(ras.GetOutputStreamAt(0)))
        {
            writer.WriteBytes(ms.ToArray());
            await writer.StoreAsync().AsTask();
        }
        ras.Seek(0);

        var decoder = await BitmapDecoder.CreateAsync(ras).AsTask();
        using var softwareBitmap = await decoder.GetSoftwareBitmapAsync(BitmapPixelFormat.Bgra8, BitmapAlphaMode.Premultiplied).AsTask();
        var ocrRes = await engine.RecognizeAsync(softwareBitmap).AsTask();

        var blocks = new List<OCRTextBlock>();
        double w = Math.Max(1, bitmap.Width);
        double h = Math.Max(1, bitmap.Height);

        foreach (var line in ocrRes.Lines)
        {
            if (line.Words.Count == 0) continue;
            double minX = line.Words.Min(word => word.BoundingRect.Left);
            double minY = line.Words.Min(word => word.BoundingRect.Top);
            double maxX = line.Words.Max(word => word.BoundingRect.Right);
            double maxY = line.Words.Max(word => word.BoundingRect.Bottom);

            blocks.Add(new OCRTextBlock
            {
                Text = line.Text,
                BoundingBox = new RectangleF(
                    (float)(minX / w),
                    (float)(minY / h),
                    (float)((maxX - minX) / w),
                    (float)((maxY - minY) / h)
                )
            });
        }

        sw.Stop();
        return new OCRResult
        {
            FullText = string.Join(Environment.NewLine, blocks.Select(b => b.Text)),
            Blocks = blocks,
            DurationMs = (int)sw.ElapsedMilliseconds
        };
    }

    public static (Color Background, Color Foreground) SampleColorsForTextBox(Bitmap bitmap, RectangleF normalizedBox)
    {
        int w = bitmap.Width, h = bitmap.Height;
        if (w <= 4 || h <= 4) return (Color.White, Color.Black);

        int x0 = Math.Clamp((int)(normalizedBox.X * w) - 3, 0, w - 1);
        int y0 = Math.Clamp((int)(normalizedBox.Y * h) - 3, 0, h - 1);
        int x1 = Math.Clamp((int)(normalizedBox.Right * w) + 3, x0, w - 1);
        int y1 = Math.Clamp((int)(normalizedBox.Bottom * h) + 3, y0, h - 1);

        long sr = 0, sg = 0, sb = 0, cnt = 0;
        for (int x = x0; x <= x1; x++)
        {
            var top = bitmap.GetPixel(x, y0);
            var bot = bitmap.GetPixel(x, y1);
            sr += top.R + bot.R; sg += top.G + bot.G; sb += top.B + bot.B; cnt += 2;
        }
        for (int y = y0; y <= y1; y++)
        {
            var left = bitmap.GetPixel(x0, y);
            var right = bitmap.GetPixel(x1, y);
            sr += left.R + right.R; sg += left.G + right.G; sb += left.B + right.B; cnt += 2;
        }
        if (cnt == 0) return (Color.White, Color.Black);
        int r = (int)(sr / cnt), g = (int)(sg / cnt), b = (int)(sb / cnt);
        var bg = Color.FromArgb(255, r, g, b);
        double lum = (0.2126 * r + 0.7152 * g + 0.0722 * b) / 255.0;
        var fg = lum > 0.52 ? Color.FromArgb(255, 22, 24, 28) : Color.FromArgb(255, 245, 247, 250);
        return (bg, fg);
    }
}
