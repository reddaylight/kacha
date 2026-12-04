using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text;
using Kacha.Core.Models;

namespace Kacha.Core.Engines;

public static class ImageRenderer
{
    public static Bitmap RenderAnnotated(Bitmap source, IReadOnlyList<AnnotationItem> annotations)
    {
        Bitmap working = new Bitmap(source.Width, source.Height, PixelFormat.Format32bppArgb);
        using (var wg = Graphics.FromImage(working))
            wg.DrawImage(source, 0, 0, source.Width, source.Height);

        if (annotations.Count == 0) return working;

        // 1. Apply local content-aware SmartErase first
        foreach (var item in annotations.Where(a => a.Kind == AnnotationToolKind.SmartErase))
        {
            Bitmap next;
            if (item.Points.Count > 0)
                next = SmartEraserEngine.EraseStroke(working, item.Points, Math.Max(8f, item.StrokeWidth * 2.2f));
            else if (item.Rect.Width > 2 && item.Rect.Height > 2)
                next = SmartEraserEngine.EraseRect(working, item.Rect);
            else continue;

            working.Dispose();
            working = next;
        }

        // 2. Apply Mosaic & Blur pixel regions
        foreach (var item in annotations)
        {
            if (item.Kind == AnnotationToolKind.Mosaic)
                ApplyMosaic(working, Rectangle.Round(item.Rect), 14);
            else if (item.Kind == AnnotationToolKind.Blur)
                ApplyBoxBlur(working, Rectangle.Round(item.Rect), 8);
        }

        // 3. Draw crisp vector annotations on top
        using var g = Graphics.FromImage(working);
        g.SmoothingMode = SmoothingMode.AntiAlias;
        g.TextRenderingHint = System.Drawing.Text.TextRenderingHint.AntiAliasGridFit;

        foreach (var item in annotations)
        {
            var color = item.GetDrawingColor();
            switch (item.Kind)
            {
                case AnnotationToolKind.RedactSolid:
                    using (var b = new SolidBrush(color))
                    using (var p = RoundedRect(item.Rect, 4))
                        g.FillPath(b, p);
                    break;

                case AnnotationToolKind.Rectangle:
                    if (item.Rect.Width < 1 || item.Rect.Height < 1) break;
                    using (var path = RoundedRect(item.Rect, 6))
                    {
                        if (item.IsFilled)
                        {
                            using var fb = new SolidBrush(Color.FromArgb(72, color));
                            g.FillPath(fb, path);
                        }
                        using var pen = new Pen(color, item.StrokeWidth);
                        g.DrawPath(pen, path);
                    }
                    break;

                case AnnotationToolKind.Ellipse:
                    if (item.Rect.Width < 1 || item.Rect.Height < 1) break;
                    if (item.IsFilled)
                    {
                        using var fb = new SolidBrush(Color.FromArgb(72, color));
                        g.FillEllipse(fb, item.Rect);
                    }
                    using (var pen = new Pen(color, item.StrokeWidth))
                        g.DrawEllipse(pen, item.Rect);
                    break;

                case AnnotationToolKind.Line:
                    using (var pen = new Pen(color, item.StrokeWidth) { StartCap = LineCap.Round, EndCap = LineCap.Round })
                        g.DrawLine(pen, item.StartPoint, item.EndPoint);
                    break;

                case AnnotationToolKind.Arrow:
                    DrawArrow(g, item.StartPoint, item.EndPoint, color, item.StrokeWidth);
                    break;

                case AnnotationToolKind.Freehand:
                    if (item.Points.Count >= 2)
                    {
                        using var pen = new Pen(color, item.StrokeWidth) { StartCap = LineCap.Round, EndCap = LineCap.Round, LineJoin = LineJoin.Round };
                        g.DrawLines(pen, item.Points.ToArray());
                    }
                    break;

                case AnnotationToolKind.Highlighter:
                    if (item.Points.Count >= 2)
                    {
                        using var pen = new Pen(Color.FromArgb(95, color), Math.Max(18f, item.StrokeWidth * 4.5f)) { StartCap = LineCap.Round, EndCap = LineCap.Round, LineJoin = LineJoin.Round };
                        g.DrawLines(pen, item.Points.ToArray());
                    }
                    break;

                case AnnotationToolKind.StepNumber:
                    DrawStepBadge(g, item.StartPoint, item.StepNumber, color, Math.Max(15f, item.StrokeWidth * 4f));
                    break;

                case AnnotationToolKind.Text:
                    if (!string.IsNullOrEmpty(item.Text))
                        DrawTextBadge(g, item);
                    break;
            }
        }

        return working;
    }

    public static Bitmap RenderInPlaceTranslation(Bitmap source, TranslationResult translation)
    {
        var output = new Bitmap(source.Width, source.Height, PixelFormat.Format32bppArgb);
        using var g = Graphics.FromImage(output);
        g.SmoothingMode = SmoothingMode.AntiAlias;
        g.TextRenderingHint = System.Drawing.Text.TextRenderingHint.AntiAliasGridFit;
        g.DrawImage(source, 0, 0, source.Width, source.Height);

        foreach (var b in translation.Blocks)
        {
            if (string.IsNullOrWhiteSpace(b.TranslatedText)) continue;
            var rect = new RectangleF(
                b.BoundingBox.X * source.Width - 3,
                b.BoundingBox.Y * source.Height - 2,
                b.BoundingBox.Width * source.Width + 6,
                b.BoundingBox.Height * source.Height + 4
            );
            rect.Intersect(new RectangleF(0, 0, source.Width, source.Height));
            if (rect.Width < 6 || rect.Height < 6) continue;

            using (var bgBrush = new SolidBrush(Color.FromArgb(245, b.BackgroundColor)))
            using (var path = RoundedRect(rect, 4))
                g.FillPath(bgBrush, path);

            float fontSize = Math.Clamp(rect.Height * 0.65f, 9f, 38f);
            using var fgBrush = new SolidBrush(b.TextColor);
            while (fontSize >= 8f)
            {
                using var font = new Font("Segoe UI", fontSize, FontStyle.Regular, GraphicsUnit.Pixel);
                var measured = g.MeasureString(b.TranslatedText, font, (int)Math.Max(10, rect.Width - 4));
                if (measured.Height <= rect.Height * 1.2f || fontSize <= 8.5f)
                {
                    float yOff = Math.Max(0, (rect.Height - measured.Height) * 0.5f);
                    g.DrawString(b.TranslatedText, font, fgBrush, new RectangleF(rect.X + 2, rect.Y + yOff, rect.Width - 4, rect.Height));
                    break;
                }
                fontSize -= 1.5f;
            }
        }
        return output;
    }

    public static Bitmap RenderBeautified(Bitmap source, BeautifyStyle style)
    {
        int chromeH = (style.WindowChrome == WindowChromeStyle.DarkTitlebar || style.WindowChrome == WindowChromeStyle.LightTitlebar) ? 36 : 0;
        int cardW = source.Width;
        int cardH = source.Height + chromeH;
        int pad = Math.Max(0, style.Padding);
        int outW = cardW + pad * 2;
        int outH = cardH + pad * 2;

        double? ratio = style.AspectRatio switch
        {
            BeautifyAspectRatio.Ratio16x9 => 16.0 / 9.0,
            BeautifyAspectRatio.Ratio4x3 => 4.0 / 3.0,
            BeautifyAspectRatio.Ratio1x1 => 1.0,
            BeautifyAspectRatio.Ratio3x2 => 1.5,
            _ => null
        };
        if (ratio.HasValue)
        {
            double cur = (double)outW / outH;
            if (cur < ratio.Value) outW = (int)Math.Ceiling(outH * ratio.Value);
            else outH = (int)Math.Ceiling(outW / ratio.Value);
        }

        var output = new Bitmap(Math.Max(16, outW), Math.Max(16, outH), PixelFormat.Format32bppArgb);
        using var g = Graphics.FromImage(output);
        g.SmoothingMode = SmoothingMode.AntiAlias;
        g.InterpolationMode = InterpolationMode.HighQualityBicubic;

        var fullRect = new Rectangle(0, 0, output.Width, output.Height);
        if (!style.IsTransparent && style.GradientHexes.Length > 0)
        {
            var colors = style.GradientHexes.Select(ColorTranslator.FromHtml).ToArray();
            if (colors.Length == 1)
            {
                using var sb = new SolidBrush(colors[0]);
                g.FillRectangle(sb, fullRect);
            }
            else
            {
                using var lg = new LinearGradientBrush(fullRect, colors[0], colors[^1], style.GradientAngle);
                if (colors.Length > 2)
                {
                    var cb = new ColorBlend
                    {
                        Colors = colors,
                        Positions = Enumerable.Range(0, colors.Length).Select(i => (float)i / (colors.Length - 1)).ToArray()
                    };
                    lg.InterpolationColors = cb;
                }
                g.FillRectangle(lg, fullRect);
            }
        }

        var cardRect = new RectangleF((output.Width - cardW) * 0.5f, (output.Height - cardH) * 0.5f, cardW, cardH);
        float radius = Math.Min(style.CornerRadius, Math.Min(cardW, cardH) * 0.2f);

        // Soft multi-layer shadow
        if (style.ShadowRadius > 0)
        {
            int layers = 8;
            for (int i = layers; i >= 1; i--)
            {
                float expand = (style.ShadowRadius * 0.6f) * i / layers;
                int alpha = Math.Clamp((int)(46f / layers * (layers - i + 1) * 0.45f), 2, 24);
                var sr = new RectangleF(cardRect.X - expand * 0.5f, cardRect.Y + expand * 0.35f, cardRect.Width + expand, cardRect.Height + expand);
                using var sb = new SolidBrush(Color.FromArgb(alpha, 0, 0, 0));
                using var sp = RoundedRect(sr, radius + expand * 0.3f);
                g.FillPath(sb, sp);
            }
        }

        using var cardPath = RoundedRect(cardRect, radius);
        var prevClip = g.Clip;
        g.SetClip(cardPath);

        if (chromeH > 0)
        {
            bool dark = style.WindowChrome == WindowChromeStyle.DarkTitlebar;
            using var barBrush = new SolidBrush(dark ? Color.FromArgb(36, 37, 44) : Color.FromArgb(240, 241, 245));
            g.FillRectangle(barBrush, cardRect.X, cardRect.Y, cardRect.Width, chromeH);

            Color[] dots = { Color.FromArgb(255, 95, 86), Color.FromArgb(255, 189, 46), Color.FromArgb(39, 201, 63) };
            for (int i = 0; i < 3; i++)
            {
                using var db = new SolidBrush(dots[i]);
                g.FillEllipse(db, cardRect.X + 14 + i * 20, cardRect.Y + (chromeH - 12) * 0.5f, 12, 12);
            }
        }

        g.DrawImage(source, cardRect.X, cardRect.Y + chromeH, source.Width, source.Height);
        g.Clip = prevClip;

        if (style.WindowChrome == WindowChromeStyle.GlassBorder)
        {
            using var pen = new Pen(Color.FromArgb(110, 255, 255, 255), 2f);
            g.DrawPath(pen, cardPath);
        }

        if (style.ShowWatermark && !string.IsNullOrWhiteSpace(style.WatermarkText))
        {
            using var wf = new Font("Segoe UI", Math.Clamp(output.Width * 0.015f, 13f, 20f), FontStyle.Bold, GraphicsUnit.Pixel);
            using var wb = new SolidBrush(Color.FromArgb(190, 255, 255, 255));
            var sz = g.MeasureString(style.WatermarkText, wf);
            g.DrawString(style.WatermarkText, wf, wb, output.Width - sz.Width - 18, output.Height - sz.Height - 12);
        }

        return output;
    }

    public static Bitmap RenderVisualDiff(Bitmap imageA, Bitmap imageB, double splitRatio = 0.5, VisualDiffMode mode = VisualDiffMode.SplitSlider)
    {
        int w = Math.Max(imageA.Width, imageB.Width);
        int h = Math.Max(imageA.Height, imageB.Height);
        var output = new Bitmap(w, h, PixelFormat.Format32bppArgb);

        if (mode == VisualDiffMode.SplitSlider)
        {
            using var g = Graphics.FromImage(output);
            int splitX = (int)Math.Round(Math.Clamp(splitRatio, 0.0, 1.0) * w);
            g.SetClip(new Rectangle(0, 0, splitX, h));
            g.DrawImage(imageA, 0, 0, imageA.Width, imageA.Height);
            g.SetClip(new Rectangle(splitX, 0, w - splitX, h));
            g.DrawImage(imageB, 0, 0, imageB.Width, imageB.Height);
            g.ResetClip();
            using var pen = new Pen(Color.FromArgb(245, 99, 102, 241), 3f);
            g.DrawLine(pen, splitX, 0, splitX, h);
            return output;
        }

        if (mode == VisualDiffMode.OnionSkin)
        {
            using var g = Graphics.FromImage(output);
            g.DrawImage(imageA, 0, 0, imageA.Width, imageA.Height);
            var cm = new ColorMatrix { Matrix33 = (float)Math.Clamp(splitRatio, 0.0, 1.0) };
            using var ia = new ImageAttributes();
            ia.SetColorMatrix(cm, ColorMatrixFlag.Default, ColorAdjustType.Bitmap);
            g.DrawImage(imageB, new Rectangle(0, 0, imageB.Width, imageB.Height), 0, 0, imageB.Width, imageB.Height, GraphicsUnit.Pixel, ia);
            return output;
        }

        // PixelHeatmap
        using var bmpA = new Bitmap(w, h, PixelFormat.Format32bppArgb);
        using var bmpB = new Bitmap(w, h, PixelFormat.Format32bppArgb);
        using (var ga = Graphics.FromImage(bmpA)) ga.DrawImage(imageA, 0, 0, imageA.Width, imageA.Height);
        using (var gb = Graphics.FromImage(bmpB)) gb.DrawImage(imageB, 0, 0, imageB.Width, imageB.Height);

        var rect = new Rectangle(0, 0, w, h);
        var dA = bmpA.LockBits(rect, ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
        var dB = bmpB.LockBits(rect, ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
        var dO = output.LockBits(rect, ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb);
        try
        {
            int len = w * h * 4;
            byte[] a = new byte[len], b = new byte[len], o = new byte[len];
            for (int y = 0; y < h; y++)
            {
                Marshal.Copy(dA.Scan0 + y * dA.Stride, a, y * w * 4, w * 4);
                Marshal.Copy(dB.Scan0 + y * dB.Stride, b, y * w * 4, w * 4);
            }
            for (int i = 0; i < w * h; i++)
            {
                int k = i * 4;
                int diff = Math.Abs(a[k] - b[k]) + Math.Abs(a[k + 1] - b[k + 1]) + Math.Abs(a[k + 2] - b[k + 2]);
                if (diff > 18)
                {
                    o[k] = (byte)Math.Min(255, 140 + diff / 2);     // B
                    o[k + 1] = 28;                                   // G
                    o[k + 2] = (byte)Math.Min(255, 110 + diff);     // R
                    o[k + 3] = 255;
                }
                else
                {
                    byte lum = (byte)((a[k + 2] * 30 + a[k + 1] * 59 + a[k] * 11) / 250);
                    o[k] = o[k + 1] = o[k + 2] = lum;
                    o[k + 3] = 255;
                }
            }
            for (int y = 0; y < h; y++)
                Marshal.Copy(o, y * w * 4, dO.Scan0 + y * dO.Stride, w * 4);
        }
        finally
        {
            bmpA.UnlockBits(dA);
            bmpB.UnlockBits(dB);
            output.UnlockBits(dO);
        }
        return output;
    }

    /// <summary>Zero-dependency standard single-page PDF 1.4 exporter embedding high-quality JPEG stream.</summary>
    public static byte[] ExportPdfBytes(Bitmap bitmap)
    {
        using var jpegMs = new MemoryStream();
        var jpgCodec = ImageCodecInfo.GetImageEncoders().First(c => c.FormatID == ImageFormat.Jpeg.Guid);
        using var encParams = new EncoderParameters(1);
        encParams.Param[0] = new EncoderParameter(System.Drawing.Imaging.Encoder.Quality, 94L);
        bitmap.Save(jpegMs, jpgCodec, encParams);
        byte[] jpegBytes = jpegMs.ToArray();

        double ptW = bitmap.Width * 0.75;
        double ptH = bitmap.Height * 0.75;
        string wStr = ptW.ToString("0.##", CultureInfo.InvariantCulture);
        string hStr = ptH.ToString("0.##", CultureInfo.InvariantCulture);

        using var ms = new MemoryStream();
        void WriteAscii(string s) => ms.Write(Encoding.ASCII.GetBytes(s));

        var offsets = new List<long>();
        WriteAscii("%PDF-1.4\n%\xE2\xE3\xCF\xD3\n");

        offsets.Add(ms.Position);
        WriteAscii("1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n");

        offsets.Add(ms.Position);
        WriteAscii("2 0 obj\n<< /Type /Pages /Kids [3 0 R] /Count 1 >>\nendobj\n");

        offsets.Add(ms.Position);
        WriteAscii($"3 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 {wStr} {hStr}] /Resources << /XObject << /Im0 4 0 R >> >> /Contents 5 0 R >>\nendobj\n");

        offsets.Add(ms.Position);
        WriteAscii($"4 0 obj\n<< /Type /XObject /Subtype /Image /Width {bitmap.Width} /Height {bitmap.Height} /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode /Length {jpegBytes.Length} >>\nstream\n");
        ms.Write(jpegBytes, 0, jpegBytes.Length);
        WriteAscii("\nendstream\nendobj\n");

        string contentStream = $"q\n{wStr} 0 0 {hStr} 0 0 cm\n/Im0 Do\nQ\n";
        offsets.Add(ms.Position);
        WriteAscii($"5 0 obj\n<< /Length {contentStream.Length} >>\nstream\n{contentStream}endstream\nendobj\n");

        long xrefPos = ms.Position;
        WriteAscii($"xref\n0 {offsets.Count + 1}\n0000000000 65535 f \n");
        foreach (long off in offsets)
            WriteAscii($"{off:D10} 00000 n \n");

        WriteAscii($"trailer\n<< /Size {offsets.Count + 1} /Root 1 0 R >>\nstartxref\n{xrefPos}\n%%EOF\n");
        return ms.ToArray();
    }

    public static void SaveBitmap(Bitmap bitmap, string path, ExportImageFormat format)
    {
        var dir = Path.GetDirectoryName(path);
        if (!string.IsNullOrEmpty(dir)) Directory.CreateDirectory(dir);
        switch (format)
        {
            case ExportImageFormat.Pdf:
                File.WriteAllBytes(path, ExportPdfBytes(bitmap));
                break;
            case ExportImageFormat.Jpeg:
                var jpgCodec = ImageCodecInfo.GetImageEncoders().First(c => c.FormatID == ImageFormat.Jpeg.Guid);
                using (var ep = new EncoderParameters(1))
                {
                    ep.Param[0] = new EncoderParameter(System.Drawing.Imaging.Encoder.Quality, 92L);
                    bitmap.Save(path, jpgCodec, ep);
                }
                break;
            default:
                bitmap.Save(path, ImageFormat.Png);
                break;
        }
    }

    private static void ApplyMosaic(Bitmap bmp, Rectangle region, int blockSize)
    {
        region.Intersect(new Rectangle(0, 0, bmp.Width, bmp.Height));
        if (region.Width < 2 || region.Height < 2) return;
        for (int y = region.Top; y < region.Bottom; y += blockSize)
        for (int x = region.Left; x < region.Right; x += blockSize)
        {
            int bw = Math.Min(blockSize, region.Right - x);
            int bh = Math.Min(blockSize, region.Bottom - y);
            long r = 0, g = 0, b = 0, n = 0;
            for (int dy = 0; dy < bh; dy++)
            for (int dx = 0; dx < bw; dx++)
            {
                var c = bmp.GetPixel(x + dx, y + dy);
                r += c.R; g += c.G; b += c.B; n++;
            }
            var avg = Color.FromArgb(255, (int)(r / n), (int)(g / n), (int)(b / n));
            for (int dy = 0; dy < bh; dy++)
            for (int dx = 0; dx < bw; dx++)
                bmp.SetPixel(x + dx, y + dy, avg);
        }
    }

    private static void ApplyBoxBlur(Bitmap bmp, Rectangle region, int radius)
    {
        region.Intersect(new Rectangle(0, 0, bmp.Width, bmp.Height));
        if (region.Width < 2 || region.Height < 2) return;
        int w = region.Width, h = region.Height;
        using var copy = bmp.Clone(region, PixelFormat.Format32bppArgb);
        int step = Math.Max(2, radius / 2);
        for (int y = 0; y < h; y++)
        for (int x = 0; x < w; x++)
        {
            long r = 0, g = 0, b = 0, n = 0;
            for (int dy = -radius; dy <= radius; dy += step)
            for (int dx = -radius; dx <= radius; dx += step)
            {
                int sx = Math.Clamp(x + dx, 0, w - 1);
                int sy = Math.Clamp(y + dy, 0, h - 1);
                var c = copy.GetPixel(sx, sy);
                r += c.R; g += c.G; b += c.B; n++;
            }
            bmp.SetPixel(region.X + x, region.Y + y, Color.FromArgb(255, (int)(r / n), (int)(g / n), (int)(b / n)));
        }
    }

    private static void DrawArrow(Graphics g, PointF p1, PointF p2, Color color, float strokeWidth)
    {
        float dx = p2.X - p1.X, dy = p2.Y - p1.Y;
        float len = MathF.Sqrt(dx * dx + dy * dy);
        if (len < 2) return;
        float angle = MathF.Atan2(dy, dx);
        float headLen = MathF.Min(len * 0.45f, MathF.Max(16f, strokeWidth * 4.2f));
        float headW = headLen * 0.68f;
        var shaftEnd = new PointF(p2.X - MathF.Cos(angle) * headLen * 0.72f, p2.Y - MathF.Sin(angle) * headLen * 0.72f);

        using var pen = new Pen(color, strokeWidth) { StartCap = LineCap.Round, EndCap = LineCap.Round };
        g.DrawLine(pen, p1, shaftEnd);

        var left = new PointF(p2.X - MathF.Cos(angle) * headLen + MathF.Sin(angle) * headW * 0.5f,
                              p2.Y - MathF.Sin(angle) * headLen - MathF.Cos(angle) * headW * 0.5f);
        var right = new PointF(p2.X - MathF.Cos(angle) * headLen - MathF.Sin(angle) * headW * 0.5f,
                               p2.Y - MathF.Sin(angle) * headLen + MathF.Cos(angle) * headW * 0.5f);
        using var brush = new SolidBrush(color);
        g.FillPolygon(brush, new[] { p2, left, shaftEnd, right });
    }

    private static void DrawStepBadge(Graphics g, PointF center, int number, Color color, float radius)
    {
        var rect = new RectangleF(center.X - radius, center.Y - radius, radius * 2, radius * 2);
        using (var b = new SolidBrush(color)) g.FillEllipse(b, rect);
        using (var p = new Pen(Color.White, Math.Max(2f, radius * 0.14f))) g.DrawEllipse(p, rect);
        using var font = new Font("Segoe UI", radius * 1.1f, FontStyle.Bold, GraphicsUnit.Pixel);
        using var sf = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center };
        using var tb = new SolidBrush(Color.White);
        g.DrawString(number.ToString(), font, tb, rect, sf);
    }

    private static void DrawTextBadge(Graphics g, AnnotationItem item)
    {
        using var font = new Font("Segoe UI", Math.Max(12f, item.FontSize), FontStyle.Bold, GraphicsUnit.Pixel);
        var sz = g.MeasureString(item.Text, font);
        if (item.IsFilled)
        {
            var pill = new RectangleF(item.StartPoint.X - 8, item.StartPoint.Y - 4, sz.Width + 16, sz.Height + 8);
            using var bg = new SolidBrush(Color.FromArgb(200, 18, 18, 24));
            using var path = RoundedRect(pill, 6);
            g.FillPath(bg, path);
        }
        using var fg = new SolidBrush(item.GetDrawingColor());
        g.DrawString(item.Text, font, fg, item.StartPoint);
    }

    private static GraphicsPath RoundedRect(RectangleF r, float radius)
    {
        float d = Math.Max(0.1f, Math.Min(radius * 2, Math.Min(r.Width, r.Height)));
        var path = new GraphicsPath();
        path.AddArc(r.X, r.Y, d, d, 180, 90);
        path.AddArc(r.Right - d, r.Y, d, d, 270, 90);
        path.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
        path.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
        path.CloseFigure();
        return path;
    }
}
