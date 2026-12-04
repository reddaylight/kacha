import Foundation
import CoreGraphics

public struct InspectedColor: Equatable {
    public let r: Int
    public let g: Int
    public let b: Int
    public let hex: String
    public let rgb: String
    public let hsl: String
    public let oklch: String
    public let swiftUI: String
    public let tailwindToken: String

    public init(r: Int, g: Int, b: Int) {
        self.r = max(0, min(255, r))
        self.g = max(0, min(255, g))
        self.b = max(0, min(255, b))
        self.hex = String(format: "#%02X%02X%02X", self.r, self.g, self.b)
        self.rgb = "rgb(\(self.r), \(self.g), \(self.b))"

        let rf = Double(self.r) / 255.0
        let gf = Double(self.g) / 255.0
        let bf = Double(self.b) / 255.0

        // HSL
        let maxC = max(rf, max(gf, bf))
        let minC = min(rf, min(gf, bf))
        let delta = maxC - minC
        let l = (maxC + minC) / 2.0
        let s: Double
        if delta == 0 {
            s = 0
        } else {
            s = delta / (1.0 - abs(2.0 * l - 1.0))
        }
        var h: Double = 0
        if delta > 0 {
            if maxC == rf {
                h = 60.0 * (((gf - bf) / delta).truncatingRemainder(dividingBy: 6.0))
            } else if maxC == gf {
                h = 60.0 * (((bf - rf) / delta) + 2.0)
            } else {
                h = 60.0 * (((rf - gf) / delta) + 4.0)
            }
            if h < 0 { h += 360.0 }
        }
        self.hsl = String(format: "hsl(%.0f, %.0f%%, %.0f%%)", h, s * 100, l * 100)

        // Oklab & Oklch (CSS Color 4)
        let (okL, okA, okB) = ColorInspector.sRGBToOklab(r: rf, g: gf, b: bf)
        let chroma = sqrt(okA * okA + okB * okB)
        var hueDeg = atan2(okB, okA) * 180.0 / .pi
        if hueDeg < 0 { hueDeg += 360.0 }
        if chroma < 0.0005 { hueDeg = 0 }
        self.oklch = String(format: "oklch(%.3f %.3f %.1f)", okL, chroma, hueDeg)

        self.swiftUI = String(format: "Color(red: %.3f, green: %.3f, blue: %.3f)", rf, gf, bf)
        self.tailwindToken = ColorInspector.nearestTailwindToken(okL: okL, okA: okA, okB: okB)
    }
}

public enum ColorFormatMode: String, CaseIterable, Identifiable {
    case hex = "HEX"
    case rgb = "RGB"
    case hsl = "HSL"
    case oklch = "OKLCH"
    case tailwind = "Tailwind"
    case swiftUI = "SwiftUI"

    public var id: String { rawValue }

    public func format(_ color: InspectedColor) -> String {
        switch self {
        case .hex: return color.hex
        case .rgb: return color.rgb
        case .hsl: return color.hsl
        case .oklch: return color.oklch
        case .tailwind: return color.tailwindToken
        case .swiftUI: return color.swiftUI
        }
    }
}

public enum ColorInspector {
    /// Samples pixel color from a CGImage at **top-left pixel coordinates** `(x, y)`.
    public static func samplePixel(in image: CGImage, x: Int, y: Int) -> InspectedColor? {
        guard x >= 0, y >= 0, x < image.width, y < image.height else { return nil }
        guard let cropped = image.cropping(to: CGRect(x: x, y: y, width: 1, height: 1)) else { return nil }

        var pixel = [UInt8](repeating: 0, count: 4)
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &pixel,
            width: 1,
            height: 1,
            bitsPerComponent: 8,
            bytesPerRow: 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.draw(cropped, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return InspectedColor(r: Int(pixel[0]), g: Int(pixel[1]), b: Int(pixel[2]))
    }

    public static func sRGBToOklab(r: Double, g: Double, b: Double) -> (L: Double, a: Double, b: Double) {
        func linearize(_ c: Double) -> Double {
            c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        let lr = linearize(r)
        let lg = linearize(g)
        let lb = linearize(b)

        let l = 0.4122214708 * lr + 0.5363325363 * lg + 0.0514459929 * lb
        let m = 0.2119034982 * lr + 0.6806995451 * lg + 0.1073969566 * lb
        let s = 0.0883024619 * lr + 0.2817188376 * lg + 0.6299787005 * lb

        let l_ = cbrt(max(0, l))
        let m_ = cbrt(max(0, m))
        let s_ = cbrt(max(0, s))

        let okL = 0.2104542553 * l_ + 0.7936177850 * m_ - 0.0040720468 * s_
        let okA = 1.9779984951 * l_ - 2.4285922050 * m_ + 0.4505937099 * s_
        let okB = 0.0259040371 * l_ + 0.7827717662 * m_ - 0.8086757660 * s_
        return (okL, okA, okB)
    }

    private struct TailwindSwatch {
        let name: String
        let okL: Double
        let okA: Double
        let okB: Double
    }

    private static let tailwindPalette: [TailwindSwatch] = {
        let raw: [(String, UInt32)] = [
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
        ]
        return raw.map { name, hex in
            let r = Double((hex >> 16) & 0xFF) / 255.0
            let g = Double((hex >> 8) & 0xFF) / 255.0
            let b = Double(hex & 0xFF) / 255.0
            let lab = sRGBToOklab(r: r, g: g, b: b)
            return TailwindSwatch(name: name, okL: lab.L, okA: lab.a, okB: lab.b)
        }
    }()

    public static func nearestTailwindToken(okL: Double, okA: Double, okB: Double) -> String {
        var best = "slate-500"
        var bestDist = Double.greatestFiniteMagnitude
        for swatch in tailwindPalette {
            let dL = okL - swatch.okL
            let dA = okA - swatch.okA
            let dB = okB - swatch.okB
            let dist = dL * dL + dA * dA + dB * dB
            if dist < bestDist {
                bestDist = dist
                best = swatch.name
            }
        }
        return best
    }
}
