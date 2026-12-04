using System;
using System.Drawing;

namespace Kacha.Core.Engines;

public enum ColorFormatMode
{
    Hex,
    Rgb,
    Hsl,
    Oklch,
    Tailwind
}

public sealed record InspectedColor
{
    public int R { get; }
    public int G { get; }
    public int B { get; }
    public string Hex { get; }
    public string Rgb { get; }
    public string Hsl { get; }
    public string Oklch { get; }
    public string TailwindToken { get; }

    public InspectedColor(int r, int g, int b)
    {
        R = Math.Clamp(r, 0, 255);
        G = Math.Clamp(g, 0, 255);
        B = Math.Clamp(b, 0, 255);
        Hex = $"#{R:X2}{G:X2}{B:X2}";
        Rgb = $"rgb({R}, {G}, {B})";

        double rf = R / 255.0, gf = G / 255.0, bf = B / 255.0;
        double maxC = Math.Max(rf, Math.Max(gf, bf));
        double minC = Math.Min(rf, Math.Min(gf, bf));
        double delta = maxC - minC;
        double l = (maxC + minC) / 2.0;
        double s = delta == 0 ? 0 : delta / (1.0 - Math.Abs(2.0 * l - 1.0));
        double h = 0;
        if (delta > 0)
        {
            if (maxC == rf) h = 60.0 * (((gf - bf) / delta) % 6.0);
            else if (maxC == gf) h = 60.0 * (((bf - rf) / delta) + 2.0);
            else h = 60.0 * (((rf - gf) / delta) + 4.0);
            if (h < 0) h += 360.0;
        }
        Hsl = $"hsl({h:F0}, {s * 100:F0}%, {l * 100:F0}%)";

        var (okL, okA, okB) = ColorInspector.SRgbToOklab(rf, gf, bf);
        double chroma = Math.Sqrt(okA * okA + okB * okB);
        double hueDeg = Math.Atan2(okB, okA) * 180.0 / Math.PI;
        if (hueDeg < 0) hueDeg += 360.0;
        if (chroma < 0.0005) hueDeg = 0;
        Oklch = $"oklch({okL:F3} {chroma:F3} {hueDeg:F1})";
        TailwindToken = ColorInspector.NearestTailwindToken(okL, okA, okB);
    }

    public string Format(ColorFormatMode mode) => mode switch
    {
        ColorFormatMode.Hex => Hex,
        ColorFormatMode.Rgb => Rgb,
        ColorFormatMode.Hsl => Hsl,
        ColorFormatMode.Oklch => Oklch,
        ColorFormatMode.Tailwind => TailwindToken,
        _ => Hex
    };
}

public static class ColorInspector
{
    public static InspectedColor? SamplePixel(Bitmap bitmap, int x, int y)
    {
        if (x < 0 || y < 0 || x >= bitmap.Width || y >= bitmap.Height) return null;
        var c = bitmap.GetPixel(x, y);
        return new InspectedColor(c.R, c.G, c.B);
    }

    public static (double L, double A, double B) SRgbToOklab(double r, double g, double b)
    {
        static double Linearize(double c) => c <= 0.04045 ? c / 12.92 : Math.Pow((c + 0.055) / 1.055, 2.4);
        double lr = Linearize(r), lg = Linearize(g), lb = Linearize(b);

        double l = 0.4122214708 * lr + 0.5363325363 * lg + 0.0514459929 * lb;
        double m = 0.2119034982 * lr + 0.6806995451 * lg + 0.1073969566 * lb;
        double s = 0.0883024619 * lr + 0.2817188376 * lg + 0.6299787005 * lb;

        double l_ = Math.Cbrt(Math.Max(0, l));
        double m_ = Math.Cbrt(Math.Max(0, m));
        double s_ = Math.Cbrt(Math.Max(0, s));

        return (
            0.2104542553 * l_ + 0.7936177850 * m_ - 0.0040720468 * s_,
            1.9779984951 * l_ - 2.4285922050 * m_ + 0.4505937099 * s_,
            0.0259040371 * l_ + 0.7827717662 * m_ - 0.8086757660 * s_
        );
    }

    private sealed record Swatch(string Name, double L, double A, double B);

    private static readonly Swatch[] TailwindPalette = BuildPalette();

    private static Swatch[] BuildPalette()
    {
        (string Name, uint Hex)[] raw =
        {
            ("white", 0xFFFFFF), ("black", 0x000000),
            ("slate-50", 0xF8FAFC), ("slate-200", 0xE2E8F0), ("slate-400", 0x94A3B8), ("slate-600", 0x475569), ("slate-800", 0x1E293B), ("slate-950", 0x020617),
            ("zinc-100", 0xF4F4F5), ("zinc-300", 0xD4D4D8), ("zinc-500", 0x71717A), ("zinc-700", 0x3F3F46), ("zinc-900", 0x18181B),
            ("red-300", 0xFCA5A5), ("red-500", 0xEF4444), ("red-700", 0xB91C1C),
            ("orange-300", 0xFDBA74), ("orange-500", 0xF97316), ("orange-700", 0xC2410C),
            ("amber-300", 0xFCD34D), ("amber-500", 0xF59E0B), ("amber-700", 0xB45309),
            ("yellow-300", 0xFDE047), ("yellow-500", 0xEAB308),
            ("lime-400", 0xA3E635), ("lime-600", 0x65A30D),
            ("green-300", 0x86EFAC), ("green-500", 0x22C55E), ("green-700", 0x15803D),
            ("emerald-400", 0x34D399), ("emerald-500", 0x10B981), ("emerald-700", 0x047857),
            ("teal-400", 0x2DD4BF), ("teal-600", 0x0D9488),
            ("cyan-400", 0x22D3EE), ("cyan-500", 0x06B6D4), ("cyan-700", 0x0E7490),
            ("sky-400", 0x38BDF8), ("sky-500", 0x0EA5E9), ("sky-700", 0x0369A1),
            ("blue-300", 0x93C5FD), ("blue-500", 0x3B82F6), ("blue-600", 0x2563EB), ("blue-800", 0x1E40AF),
            ("indigo-400", 0x818CF8), ("indigo-500", 0x6366F1), ("indigo-700", 0x4338CA),
            ("violet-400", 0xA78BFA), ("violet-500", 0x8B5CF6), ("violet-700", 0x6D28D9),
            ("purple-400", 0xC084FC), ("purple-500", 0xA855F7), ("purple-700", 0x7E22CE),
            ("fuchsia-400", 0xE879F9), ("fuchsia-500", 0xD946EF),
            ("pink-400", 0xF472B6), ("pink-500", 0xEC4899), ("pink-700", 0xBE185D),
            ("rose-400", 0xFB7185), ("rose-500", 0xF43F5E), ("rose-700", 0xBE123C)
        };
        var result = new Swatch[raw.Length];
        for (int i = 0; i < raw.Length; i++)
        {
            double r = ((raw[i].Hex >> 16) & 0xFF) / 255.0;
            double g = ((raw[i].Hex >> 8) & 0xFF) / 255.0;
            double b = (raw[i].Hex & 0xFF) / 255.0;
            var lab = SRgbToOklab(r, g, b);
            result[i] = new Swatch(raw[i].Name, lab.L, lab.A, lab.B);
        }
        return result;
    }

    public static string NearestTailwindToken(double okL, double okA, double okB)
    {
        string best = "slate-500";
        double bestDist = double.MaxValue;
        foreach (var sw in TailwindPalette)
        {
            double dL = okL - sw.L, dA = okA - sw.A, dB = okB - sw.B;
            double dist = dL * dL + dA * dA + dB * dB;
            if (dist < bestDist)
            {
                bestDist = dist;
                best = sw.Name;
            }
        }
        return best;
    }
}
