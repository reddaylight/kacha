using System;
using System.Collections.Generic;
using System.Drawing;
using System.Linq;
using System.Text.RegularExpressions;
using Kacha.Core.Models;

namespace Kacha.Core.Engines;

public enum PrivacyCategory
{
    ApiKey,
    Jwt,
    Email,
    Phone,
    IpAddress,
    IdCard,
    BankCard,
    Custom
}

public sealed record PrivacyMatch(PrivacyCategory Category, string MatchedText, RectangleF PixelRect);

public static class PrivacyRedactor
{
    public static List<PrivacyMatch> DetectSensitiveRegions(
        IEnumerable<OCRTextBlock> blocks,
        Size imageSize,
        PrivacyConfig? config = null)
    {
        config ??= new PrivacyConfig();
        var rules = BuildRules(config);
        var matches = new List<PrivacyMatch>();

        foreach (var block in blocks)
        {
            if (string.IsNullOrEmpty(block.Text)) continue;
            var blockPx = new RectangleF(
                block.BoundingBox.X * imageSize.Width,
                block.BoundingBox.Y * imageSize.Height,
                block.BoundingBox.Width * imageSize.Width,
                block.BoundingBox.Height * imageSize.Height
            );

            var occupied = new List<(int Start, int End)>();
            foreach (var (cat, regex, validator) in rules)
            {
                foreach (Match m in regex.Matches(block.Text))
                {
                    if (!m.Success || m.Length == 0) continue;
                    int s = m.Index, e = m.Index + m.Length;
                    if (occupied.Any(r => Math.Max(r.Start, s) < Math.Min(r.End, e))) continue;
                    if (validator != null && !validator(m.Value)) continue;

                    occupied.Add((s, e));
                    float startFrac = (float)s / Math.Max(1, block.Text.Length);
                    float lenFrac = (float)m.Length / Math.Max(1, block.Text.Length);
                    float padX = Math.Max(4f, blockPx.Height * 0.16f);
                    float padY = Math.Max(2f, blockPx.Height * 0.12f);

                    var subRect = new RectangleF(
                        Math.Max(0, blockPx.X + blockPx.Width * startFrac - padX),
                        Math.Max(0, blockPx.Y - padY),
                        Math.Min(imageSize.Width, blockPx.Width * lenFrac + padX * 2),
                        Math.Min(imageSize.Height, blockPx.Height + padY * 2)
                    );
                    matches.Add(new PrivacyMatch(cat, m.Value, subRect));
                }
            }
        }
        return matches;
    }

    public static List<AnnotationItem> MakeAnnotations(IEnumerable<PrivacyMatch> matches, RedactionStyle style)
    {
        var kind = style switch
        {
            RedactionStyle.Mosaic => AnnotationToolKind.Mosaic,
            RedactionStyle.Blur => AnnotationToolKind.Blur,
            _ => AnnotationToolKind.RedactSolid
        };

        return matches.Select(m => new AnnotationItem
        {
            Kind = kind,
            Rect = m.PixelRect,
            ColorHex = "#1C1C1E",
            IsFilled = true
        }).ToList();
    }

    public static bool PassesLuhnCheck(string raw)
    {
        var digits = raw.Where(char.IsDigit).Select(c => c - '0').ToList();
        if (digits.Count < 13 || digits.Count > 19) return false;
        int sum = 0;
        for (int i = digits.Count - 1, pos = 0; i >= 0; i--, pos++)
        {
            int d = digits[i];
            if (pos % 2 == 1)
            {
                d *= 2;
                if (d > 9) d -= 9;
            }
            sum += d;
        }
        return sum % 10 == 0;
    }

    private static List<(PrivacyCategory, Regex, Func<string, bool>?)> BuildRules(PrivacyConfig cfg)
    {
        var list = new List<(PrivacyCategory, Regex, Func<string, bool>?)>();
        void Add(PrivacyCategory cat, string pattern, Func<string, bool>? validator = null)
        {
            try { list.Add((cat, new Regex(pattern, RegexOptions.Compiled), validator)); } catch { }
        }

        if (cfg.AutoDetectJwt)
            Add(PrivacyCategory.Jwt, @"eyJ[A-Za-z0-9_-]{8,}\.eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}");
        if (cfg.AutoDetectApiKeys)
        {
            Add(PrivacyCategory.ApiKey, @"\b(?:sk-[A-Za-z0-9_-]{16,}|sk-proj-[A-Za-z0-9_-]{16,}|AIza[0-9A-Za-z_-]{20,}|gh[pousr]_[A-Za-z0-9]{20,}|AKIA[0-9A-Z]{16}|xox[baprs]-[0-9A-Za-z-]{12,}|hf_[A-Za-z0-9]{20,}|pk_live_[A-Za-z0-9]{16,}|sk_live_[A-Za-z0-9]{16,})\b");
            Add(PrivacyCategory.ApiKey, @"(?i)(?:api[_-]?key|secret|token|password|passwd)\s*[:=]\s*['""]?[A-Za-z0-9_\-\.\/+=]{8,}['""]?");
        }
        if (cfg.AutoDetectEmails)
            Add(PrivacyCategory.Email, @"[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}");
        if (cfg.AutoDetectIdCards)
            Add(PrivacyCategory.IdCard, @"\b[1-9]\d{5}(?:19|20)\d{2}(?:0[1-9]|1[0-2])(?:0[1-9]|[12]\d|3[01])\d{3}[\dXx]\b");
        if (cfg.AutoDetectBankCards)
            Add(PrivacyCategory.BankCard, @"\b(?:\d[ -]*?){13,19}\b", PassesLuhnCheck);
        if (cfg.AutoDetectPhones)
        {
            Add(PrivacyCategory.Phone, @"(?<!\d)(?:\+?86[-\s]?)?1[3-9]\d{9}(?!\d)");
            Add(PrivacyCategory.Phone, @"(?<!\d)\+\d{1,3}[-\s]\d{2,4}[-\s]\d{3,4}[-\s]?\d{3,4}(?!\d)");
        }
        if (cfg.AutoDetectIps)
            Add(PrivacyCategory.IpAddress, @"\b(?:(?:25[0-5]|2[0-4]\d|1?\d?\d)\.){3}(?:25[0-5]|2[0-4]\d|1?\d?\d)\b", ip => ip != "127.0.0.1" && ip != "0.0.0.0");

        foreach (var pat in cfg.CustomRegexPatterns.Where(p => !string.IsNullOrWhiteSpace(p)))
            Add(PrivacyCategory.Custom, pat);

        return list;
    }
}
