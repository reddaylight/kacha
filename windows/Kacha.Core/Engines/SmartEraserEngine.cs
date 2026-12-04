using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;

namespace Kacha.Core.Engines;

/// <summary>
/// Local Content-Aware Smart Eraser using Telea-inspired inward boundary peeling
/// followed by Successive Over-Relaxation (SOR) harmonic diffusion. Zero external models required.
/// </summary>
public static class SmartEraserEngine
{
    public static Bitmap EraseRect(Bitmap source, RectangleF rect)
    {
        if (rect.Width < 2 || rect.Height < 2) return (Bitmap)source.Clone();
        return Inpaint(source, rect, (g, origin) =>
        {
            using var brush = new SolidBrush(Color.White);
            g.FillRectangle(brush, rect.X - origin.X, rect.Y - origin.Y, rect.Width, rect.Height);
        });
    }

    public static Bitmap EraseStroke(Bitmap source, IReadOnlyList<PointF> points, float brushRadius)
    {
        if (points.Count == 0) return (Bitmap)source.Clone();
        float r = Math.Max(4f, brushRadius);
        float minX = points[0].X, minY = points[0].Y, maxX = points[0].X, maxY = points[0].Y;
        foreach (var p in points)
        {
            if (p.X < minX) minX = p.X;
            if (p.Y < minY) minY = p.Y;
            if (p.X > maxX) maxX = p.X;
            if (p.Y > maxY) maxY = p.Y;
        }
        var bounds = new RectangleF(minX - r, minY - r, (maxX - minX) + r * 2, (maxY - minY) + r * 2);
        return Inpaint(source, bounds, (g, origin) =>
        {
            using var pen = new Pen(Color.White, r * 2) { StartCap = LineCap.Round, EndCap = LineCap.Round, LineJoin = LineJoin.Round };
            using var brush = new SolidBrush(Color.White);
            if (points.Count == 1)
            {
                g.FillEllipse(brush, points[0].X - origin.X - r, points[0].Y - origin.Y - r, r * 2, r * 2);
            }
            else
            {
                var shifted = new PointF[points.Count];
                for (int i = 0; i < points.Count; i++)
                    shifted[i] = new PointF(points[i].X - origin.X, points[i].Y - origin.Y);
                g.DrawLines(pen, shifted);
            }
        });
    }

    private static Bitmap Inpaint(Bitmap source, RectangleF targetBounds, Action<Graphics, PointF> drawMask)
    {
        var output = new Bitmap(source.Width, source.Height, PixelFormat.Format32bppArgb);
        using (var og = Graphics.FromImage(output))
            og.DrawImage(source, 0, 0, source.Width, source.Height);

        int margin = Math.Clamp((int)(Math.Max(targetBounds.Width, targetBounds.Height) * 0.25f), 18, 48);
        int roiX = Math.Max(0, (int)Math.Floor(targetBounds.Left) - margin);
        int roiY = Math.Max(0, (int)Math.Floor(targetBounds.Top) - margin);
        int roiMaxX = Math.Min(source.Width, (int)Math.Ceiling(targetBounds.Right) + margin);
        int roiMaxY = Math.Min(source.Height, (int)Math.Ceiling(targetBounds.Bottom) + margin);
        int rw = roiMaxX - roiX, rh = roiMaxY - roiY;
        if (rw < 4 || rh < 4) return output;

        double scale = Math.Max(1.0, Math.Max(rw, rh) / 360.0);
        int ww = Math.Max(4, (int)Math.Round(rw / scale));
        int wh = Math.Max(4, (int)Math.Round(rh / scale));

        using var workRoi = new Bitmap(ww, wh, PixelFormat.Format32bppArgb);
        using (var g = Graphics.FromImage(workRoi))
        {
            g.InterpolationMode = InterpolationMode.HighQualityBicubic;
            g.DrawImage(output, new Rectangle(0, 0, ww, wh), new Rectangle(roiX, roiY, rw, rh), GraphicsUnit.Pixel);
        }

        using var maskBmp = new Bitmap(ww, wh, PixelFormat.Format32bppArgb);
        using (var mg = Graphics.FromImage(maskBmp))
        {
            mg.Clear(Color.Black);
            mg.ScaleTransform((float)ww / rw, (float)wh / rh);
            drawMask(mg, new PointF(roiX, roiY));
        }

        byte[] bgra = CopyBytes(workRoi);
        byte[] maskBytes = CopyBytes(maskBmp);
        int count = ww * wh;

        bool[] isMasked = new bool[count];
        for (int y = 0; y < wh; y++)
        {
            for (int x = 0; x < ww; x++)
            {
                if (maskBytes[(y * ww + x) * 4] > 40)
                {
                    for (int dy = -1; dy <= 1; dy++)
                    for (int dx = -1; dx <= 1; dx++)
                    {
                        int nx = x + dx, ny = y + dy;
                        if (nx >= 1 && nx < ww - 1 && ny >= 1 && ny < wh - 1)
                            isMasked[ny * ww + nx] = true;
                    }
                }
            }
        }

        float[] chB = new float[count], chG = new float[count], chR = new float[count];
        var maskedIndices = new List<int>(count / 4);
        bool[] known = new bool[count];

        for (int i = 0; i < count; i++)
        {
            chB[i] = bgra[i * 4];
            chG[i] = bgra[i * 4 + 1];
            chR[i] = bgra[i * 4 + 2];
            known[i] = !isMasked[i];
            if (isMasked[i]) maskedIndices.Add(i);
        }
        if (maskedIndices.Count == 0) return output;

        (int dx, int dy, float w)[] neighbors =
        {
            (-1, 0, 1f), (1, 0, 1f), (0, -1, 1f), (0, 1, 1f),
            (-1, -1, 0.707f), (1, -1, 0.707f), (-1, 1, 0.707f), (1, 1, 0.707f)
        };

        var frontier = new List<int>(maskedIndices);
        int steps = Math.Max(ww, wh);
        while (frontier.Count > 0 && steps-- > 0)
        {
            var resolved = new List<(int idx, float b, float g, float r)>();
            var next = new List<int>();
            foreach (int idx in frontier)
            {
                int x = idx % ww, y = idx / ww;
                float wSum = 0, bSum = 0, gSum = 0, rSum = 0;
                foreach (var (dx, dy, weight) in neighbors)
                {
                    int nx = x + dx, ny = y + dy;
                    if (nx >= 0 && nx < ww && ny >= 0 && ny < wh)
                    {
                        int nIdx = ny * ww + nx;
                        if (known[nIdx])
                        {
                            wSum += weight;
                            bSum += chB[nIdx] * weight;
                            gSum += chG[nIdx] * weight;
                            rSum += chR[nIdx] * weight;
                        }
                    }
                }
                if (wSum > 0) resolved.Add((idx, bSum / wSum, gSum / wSum, rSum / wSum));
                else next.Add(idx);
            }
            if (resolved.Count == 0) break;
            foreach (var (idx, b, g, r) in resolved)
            {
                chB[idx] = b; chG[idx] = g; chR[idx] = r;
                known[idx] = true;
            }
            frontier = next;
        }

        const float omega = 1.65f;
        int iters = Math.Clamp(Math.Max(ww, wh) / 3, 35, 90);
        for (int it = 0; it < iters; it++)
        {
            foreach (int idx in maskedIndices)
            {
                int x = idx % ww, y = idx / ww;
                if (x <= 0 || x >= ww - 1 || y <= 0 || y >= wh - 1) continue;
                float avgB = 0.25f * (chB[idx - 1] + chB[idx + 1] + chB[idx - ww] + chB[idx + ww]);
                float avgG = 0.25f * (chG[idx - 1] + chG[idx + 1] + chG[idx - ww] + chG[idx + ww]);
                float avgR = 0.25f * (chR[idx - 1] + chR[idx + 1] + chR[idx - ww] + chR[idx + ww]);
                chB[idx] += omega * (avgB - chB[idx]);
                chG[idx] += omega * (avgG - chG[idx]);
                chR[idx] += omega * (avgR - chR[idx]);
            }
        }

        foreach (int idx in maskedIndices)
        {
            bgra[idx * 4] = (byte)Math.Clamp(Math.Round(chB[idx]), 0, 255);
            bgra[idx * 4 + 1] = (byte)Math.Clamp(Math.Round(chG[idx]), 0, 255);
            bgra[idx * 4 + 2] = (byte)Math.Clamp(Math.Round(chR[idx]), 0, 255);
            bgra[idx * 4 + 3] = 255;
        }

        WriteBytes(workRoi, bgra);
        using (var og = Graphics.FromImage(output))
        {
            og.InterpolationMode = InterpolationMode.HighQualityBicubic;
            og.DrawImage(workRoi, new Rectangle(roiX, roiY, rw, rh));
        }
        return output;
    }

    private static byte[] CopyBytes(Bitmap bmp)
    {
        var rect = new Rectangle(0, 0, bmp.Width, bmp.Height);
        var data = bmp.LockBits(rect, ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
        try
        {
            byte[] buf = new byte[bmp.Width * bmp.Height * 4];
            for (int y = 0; y < bmp.Height; y++)
                Marshal.Copy(data.Scan0 + y * data.Stride, buf, y * bmp.Width * 4, bmp.Width * 4);
            return buf;
        }
        finally { bmp.UnlockBits(data); }
    }

    private static void WriteBytes(Bitmap bmp, byte[] buf)
    {
        var rect = new Rectangle(0, 0, bmp.Width, bmp.Height);
        var data = bmp.LockBits(rect, ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb);
        try
        {
            for (int y = 0; y < bmp.Height; y++)
                Marshal.Copy(buf, y * bmp.Width * 4, data.Scan0 + y * data.Stride, bmp.Width * 4);
        }
        finally { bmp.UnlockBits(data); }
    }
}
