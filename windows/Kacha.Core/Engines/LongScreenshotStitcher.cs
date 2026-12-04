using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;

namespace Kacha.Core.Engines;

public enum StitchDirection { Vertical, Horizontal }

public sealed record StitchStepResult(bool DidAppend, int AddedPixels, int TotalWidth, int TotalHeight);

public sealed class LongScreenshotStitcher : IDisposable
{
    public StitchDirection Direction { get; }
    public int FrameCount { get; private set; }

    private Bitmap? _stitched;
    private Bitmap? _prevFrame;
    private byte[] _prevGray = Array.Empty<byte>();
    private int _gw, _gh;

    public LongScreenshotStitcher(StitchDirection direction = StitchDirection.Vertical)
    {
        Direction = direction;
    }

    public Bitmap? CurrentImageCopy() => _stitched == null ? null : (Bitmap)_stitched.Clone();

    public StitchStepResult AddFrame(Bitmap frame)
    {
        if (frame.Width <= 8 || frame.Height <= 8)
            return new StitchStepResult(false, 0, 0, 0);

        if (_stitched == null)
        {
            _stitched = (Bitmap)frame.Clone();
            _prevFrame = (Bitmap)frame.Clone();
            (_prevGray, _gw, _gh) = DownsampleGray(frame);
            FrameCount = 1;
            return new StitchStepResult(true, Direction == StitchDirection.Vertical ? frame.Height : frame.Width, frame.Width, frame.Height);
        }

        var (curGray, gw, gh) = DownsampleGray(frame);
        if (gw != _gw || gh != _gh || _prevFrame == null)
            return new StitchStepResult(false, 0, _stitched.Width, _stitched.Height);

        return Direction == StitchDirection.Vertical
            ? StitchVertical(frame, curGray, gw, gh)
            : StitchHorizontal(frame, curGray, gw, gh);
    }

    private StitchStepResult StitchVertical(Bitmap newFrame, byte[] curGray, int gw, int gh)
    {
        int headerSkip = (int)(gh * 0.12);
        int footerSkip = (int)(gh * 0.12);
        int usableH = gh - headerSkip - footerSkip;
        if (usableH < 16) return new StitchStepResult(false, 0, _stitched!.Width, _stitched.Height);

        if (MeanAbsDiff(_prevGray, curGray, gw, headerSkip, headerSkip, usableH) < 2.0)
            return new StitchStepResult(false, 0, _stitched!.Width, _stitched.Height);

        int minDy = Math.Max(2, (int)(gh * 0.02));
        int maxDy = (int)(usableH * 0.82);
        int bandRows = Math.Clamp(usableH / 3, 10, 32);
        int templateY = headerSkip + (int)(usableH * 0.12);

        int bestDy = 0;
        double bestErr = double.MaxValue;
        for (int dy = minDy; dy <= maxDy; dy++)
        {
            if (templateY + dy + bandRows > gh - footerSkip) break;
            double err = MeanAbsDiff(_prevGray, curGray, gw, templateY + dy, templateY, bandRows);
            if (err < bestErr) { bestErr = err; bestDy = dy; }
        }

        if (bestDy < minDy || bestErr >= 18.0)
            return new StitchStepResult(false, 0, _stitched!.Width, _stitched.Height);

        double scaleY = (double)newFrame.Height / gh;
        int pixelDy = Math.Clamp((int)Math.Round(bestDy * scaleY), 4, newFrame.Height - 1);

        int newH = _stitched!.Height + pixelDy;
        var merged = new Bitmap(Math.Max(_stitched.Width, newFrame.Width), newH, PixelFormat.Format32bppArgb);
        using (var g = Graphics.FromImage(merged))
        {
            g.DrawImage(_stitched, 0, 0, _stitched.Width, _stitched.Height);
            g.DrawImage(
                newFrame,
                new Rectangle(0, _stitched.Height, newFrame.Width, pixelDy),
                new Rectangle(0, newFrame.Height - pixelDy, newFrame.Width, pixelDy),
                GraphicsUnit.Pixel
            );
        }

        _stitched.Dispose();
        _prevFrame?.Dispose();
        _stitched = merged;
        _prevFrame = (Bitmap)newFrame.Clone();
        _prevGray = curGray;
        FrameCount++;
        return new StitchStepResult(true, pixelDy, merged.Width, merged.Height);
    }

    private StitchStepResult StitchHorizontal(Bitmap newFrame, byte[] curGray, int gw, int gh)
    {
        int sideSkip = (int)(gw * 0.1);
        int usableW = gw - sideSkip * 2;
        if (usableW < 16) return new StitchStepResult(false, 0, _stitched!.Width, _stitched.Height);

        int minDx = Math.Max(2, (int)(gw * 0.02));
        int maxDx = (int)(usableW * 0.82);
        int bandCols = Math.Clamp(usableW / 3, 10, 32);
        int templateX = sideSkip + (int)(usableW * 0.12);
        int yStart = (int)(gh * 0.15), yEnd = (int)(gh * 0.85);

        int bestDx = 0;
        double bestErr = double.MaxValue;
        for (int dx = minDx; dx <= maxDx; dx++)
        {
            if (templateX + dx + bandCols > gw - sideSkip) break;
            long sum = 0;
            int cnt = 0;
            for (int y = yStart; y < yEnd; y++)
            for (int c = 0; c < bandCols; c++)
            {
                sum += Math.Abs(_prevGray[y * gw + templateX + dx + c] - curGray[y * gw + templateX + c]);
                cnt++;
            }
            double err = cnt > 0 ? (double)sum / cnt : 999;
            if (err < bestErr) { bestErr = err; bestDx = dx; }
        }

        if (bestDx < minDx || bestErr >= 18.0)
            return new StitchStepResult(false, 0, _stitched!.Width, _stitched.Height);

        double scaleX = (double)newFrame.Width / gw;
        int pixelDx = Math.Clamp((int)Math.Round(bestDx * scaleX), 4, newFrame.Width - 1);

        var merged = new Bitmap(_stitched!.Width + pixelDx, Math.Max(_stitched.Height, newFrame.Height), PixelFormat.Format32bppArgb);
        using (var g = Graphics.FromImage(merged))
        {
            g.DrawImage(_stitched, 0, 0, _stitched.Width, _stitched.Height);
            g.DrawImage(
                newFrame,
                new Rectangle(_stitched.Width, 0, pixelDx, newFrame.Height),
                new Rectangle(newFrame.Width - pixelDx, 0, pixelDx, newFrame.Height),
                GraphicsUnit.Pixel
            );
        }

        _stitched.Dispose();
        _prevFrame?.Dispose();
        _stitched = merged;
        _prevFrame = (Bitmap)newFrame.Clone();
        _prevGray = curGray;
        FrameCount++;
        return new StitchStepResult(true, pixelDx, merged.Width, merged.Height);
    }

    private static double MeanAbsDiff(byte[] a, byte[] b, int gw, int y1, int y2, int rows)
    {
        int xStart = gw / 10, xEnd = gw - gw / 10;
        long sum = 0;
        int cnt = 0;
        for (int r = 0; r < rows; r++)
        {
            int r1 = (y1 + r) * gw, r2 = (y2 + r) * gw;
            for (int x = xStart; x < xEnd; x++)
            {
                sum += Math.Abs(a[r1 + x] - b[r2 + x]);
                cnt++;
            }
        }
        return cnt > 0 ? (double)sum / cnt : 999;
    }

    private static (byte[] Gray, int W, int H) DownsampleGray(Bitmap src)
    {
        double scale = Math.Max(1.0, src.Width / 160.0);
        int gw = Math.Max(16, (int)Math.Round(src.Width / scale));
        int gh = Math.Max(16, (int)Math.Round(src.Height / scale));
        using var small = new Bitmap(gw, gh, PixelFormat.Format32bppArgb);
        using (var g = Graphics.FromImage(small))
        {
            g.InterpolationMode = InterpolationMode.Bilinear;
            g.DrawImage(src, 0, 0, gw, gh);
        }

        var rect = new Rectangle(0, 0, gw, gh);
        var data = small.LockBits(rect, ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
        byte[] gray = new byte[gw * gh];
        try
        {
            byte[] row = new byte[gw * 4];
            for (int y = 0; y < gh; y++)
            {
                Marshal.Copy(data.Scan0 + y * data.Stride, row, 0, gw * 4);
                for (int x = 0; x < gw; x++)
                    gray[y * gw + x] = (byte)((row[x * 4] * 11 + row[x * 4 + 1] * 59 + row[x * 4 + 2] * 30) / 100);
            }
        }
        finally { small.UnlockBits(data); }
        return (gray, gw, gh);
    }

    public void Dispose()
    {
        _stitched?.Dispose();
        _prevFrame?.Dispose();
    }
}
