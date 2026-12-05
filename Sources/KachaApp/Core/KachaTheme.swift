import SwiftUI
import AppKit

/// 2026 Airy Tactile Editorial + CleanShot Studio Glass Design System for Kacha.
/// Golden Rules: Concentric Radii · 90-9-1 Restraint · Cool Air Shadows · Zero Rainbow Clutter.
public enum KachaTheme {
    // MARK: - Adaptive Surface & Ink Tokens (Defaults to Airy Porcelain Light, adapts cleanly to Dark)

    public static let canvasBg = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(calibratedRed: 0.055, green: 0.067, blue: 0.094, alpha: 1.0) // #0E1118
            : NSColor(calibratedRed: 0.965, green: 0.969, blue: 0.980, alpha: 1.0) // #F6F7FA
    })

    public static let sidebarBg = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(calibratedRed: 0.075, green: 0.090, blue: 0.125, alpha: 0.88)
            : NSColor(calibratedRed: 0.937, green: 0.949, blue: 0.969, alpha: 0.82) // #EFF2F7
    })

    public static let cardBg = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(calibratedRed: 0.098, green: 0.118, blue: 0.161, alpha: 1.0) // #191E29
            : NSColor(calibratedRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.94)      // #FFFFFF
    })

    public static let recessedBg = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(calibratedRed: 0.133, green: 0.161, blue: 0.216, alpha: 1.0) // #222937
            : NSColor(calibratedRed: 0.933, green: 0.945, blue: 0.965, alpha: 1.0) // #EEF1F6
    })

    public static let recessedHoverBg = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(calibratedRed: 0.175, green: 0.208, blue: 0.275, alpha: 1.0)
            : NSColor(calibratedRed: 0.894, green: 0.910, blue: 0.941, alpha: 1.0) // #E4E8F0
    })

    public static let hairlineBorder = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(calibratedWhite: 1.0, alpha: 0.075)
            : NSColor(calibratedRed: 0.06, green: 0.09, blue: 0.16, alpha: 0.06)
    })

    public static let cardBorder = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(calibratedWhite: 1.0, alpha: 0.085)
            : NSColor(calibratedWhite: 1.0, alpha: 0.95)
    })

    public static let titaniumInk = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(calibratedRed: 0.949, green: 0.957, blue: 0.973, alpha: 1.0) // #F2F4F8
            : NSColor(calibratedRed: 0.078, green: 0.090, blue: 0.122, alpha: 1.0) // #14171F
    })

    public static let titaniumContrastFg = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(calibratedRed: 0.055, green: 0.067, blue: 0.094, alpha: 1.0)
            : NSColor.white
    })

    public static let textSecondary = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(calibratedRed: 0.56, green: 0.60, blue: 0.68, alpha: 1.0)
            : NSColor(calibratedRed: 0.41, green: 0.44, blue: 0.51, alpha: 1.0)    // #687082
    })

    public static let textMuted = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(calibratedRed: 0.39, green: 0.43, blue: 0.50, alpha: 1.0)
            : NSColor(calibratedRed: 0.58, green: 0.61, blue: 0.67, alpha: 1.0)    // #939BAB
    })

    // Restrained semantic accents (kept for compatibility + subtle status dots)
    public static let accentCobalt = Color(hex: 0x3870F0)
    public static let brandIndigo = Color(hex: 0x3870F0)
    public static let brandViolet = Color(hex: 0x5B6CF2)
    public static let brandCyan = Color(hex: 0x0EA5E9)
    public static let brandEmerald = Color(hex: 0x16A36A)
    public static let brandAmber = Color(hex: 0xD98218)
    public static let brandRose = Color(hex: 0xE0465A)

    /// 3D Pearlescent Studio Emblem Gradient (Single sculptural anchor, zero neon rainbow)
    public static let brandGradient = LinearGradient(
        colors: [Color(hex: 0x2B3245), Color(hex: 0x14171F)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    public static let pillAccentGradient = LinearGradient(
        colors: [Color(hex: 0x1E2330), Color(hex: 0x14171F)],
        startPoint: .top,
        endPoint: .bottom
    )

    public static let specularBorder = LinearGradient(
        colors: [Color.white.opacity(0.24), Color.white.opacity(0.07), Color.white.opacity(0.12)],
        startPoint: .top,
        endPoint: .bottom
    )
}

// MARK: - Tactile Capsule Button Styles (90-9-1 Hierarchy)

public struct KachaPrimaryButtonStyle: ButtonStyle {
    public var compact: Bool = false
    public init(compact: Bool = false) { self.compact = compact }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: compact ? 12 : 12.5, weight: .semibold))
            .foregroundColor(KachaTheme.titaniumContrastFg)
            .padding(.horizontal, compact ? 13 : 16)
            .padding(.vertical, compact ? 6 : 8)
            .background(
                Capsule(style: .continuous)
                    .fill(KachaTheme.titaniumInk)
                    .shadow(color: Color.black.opacity(0.14), radius: 8, y: 3)
            )
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .opacity(configuration.isPressed ? 0.9 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

public struct KachaSecondaryButtonStyle: ButtonStyle {
    public var compact: Bool = false
    public init(compact: Bool = false) { self.compact = compact }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: compact ? 11.5 : 12.5, weight: .medium))
            .foregroundColor(.primary.opacity(0.88))
            .padding(.horizontal, compact ? 11 : 14)
            .padding(.vertical, compact ? 5.5 : 7.5)
            .background(
                Capsule(style: .continuous)
                    .fill(configuration.isPressed ? KachaTheme.recessedHoverBg : KachaTheme.recessedBg)
            )
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

public struct KachaDestructiveGhostButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .foregroundColor(KachaTheme.brandRose)
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(
                Capsule(style: .continuous)
                    .fill(KachaTheme.brandRose.opacity(configuration.isPressed ? 0.18 : 0.10))
            )
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Concentric Porcelain Card Modifier (`R_outer = cornerRadius`)
public struct KachaConcentricCardModifier: ViewModifier {
    public var cornerRadius: CGFloat = 20

    public func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(KachaTheme.cardBg)
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(KachaTheme.cardBorder, lineWidth: 1)
                    )
                    .shadow(color: Color(red: 0.08, green: 0.12, blue: 0.22).opacity(0.055), radius: 16, y: 6)
            )
    }
}

public extension View {
    func kachaConcentricCard(cornerRadius: CGFloat = 20) -> some View {
        modifier(KachaConcentricCardModifier(cornerRadius: cornerRadius))
    }
}

/// True macOS NSVisualEffectView frosted glass bridge for SwiftUI.
public struct VisualEffectGlass: NSViewRepresentable {
    public var material: NSVisualEffectView.Material
    public var blendingMode: NSVisualEffectView.BlendingMode
    public var cornerRadius: CGFloat

    public init(
        material: NSVisualEffectView.Material = .hudWindow,
        blendingMode: NSVisualEffectView.BlendingMode = .behindWindow,
        cornerRadius: CGFloat = 12
    ) {
        self.material = material
        self.blendingMode = blendingMode
        self.cornerRadius = cornerRadius
    }

    public func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        view.wantsLayer = true
        view.layer?.cornerRadius = cornerRadius
        view.layer?.masksToBounds = true
        return view
    }

    public func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
        nsView.layer?.cornerRadius = cornerRadius
    }
}

/// Subtle checkerboard background for transparent image previews (Beautifier / PNG alpha).
public struct CheckerboardBackground: View {
    public var tileSize: CGFloat = 10

    public init(tileSize: CGFloat = 10) {
        self.tileSize = tileSize
    }

    public var body: some View {
        Canvas { ctx, size in
            let cols = Int(ceil(size.width / tileSize))
            let rows = Int(ceil(size.height / tileSize))
            for r in 0..<rows {
                for c in 0..<cols {
                    let isLight = (r + c) % 2 == 0
                    let rect = CGRect(x: CGFloat(c) * tileSize, y: CGFloat(r) * tileSize, width: tileSize, height: tileSize)
                    ctx.fill(Path(rect), with: .color(isLight ? Color.primary.opacity(0.03) : Color.primary.opacity(0.065)))
                }
            }
        }
    }
}

/// Crisp keyboard shortcut keycap badge (e.g., `⌥ 1`) — Physical tactile keycap without loud borders.
public struct KeycapBadge: View {
    public let label: String
    public var isRecording: Bool = false

    public init(_ label: String, isRecording: Bool = false) {
        self.label = label
        self.isRecording = isRecording
    }

    public var body: some View {
        Text(isRecording ? "请按下快捷键…" : label)
            .font(.system(size: 11.5, weight: .semibold, design: .rounded))
            .foregroundColor(isRecording ? KachaTheme.titaniumContrastFg : .primary)
            .padding(.horizontal, 11)
            .padding(.vertical, 4.5)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isRecording ? KachaTheme.titaniumInk : KachaTheme.recessedBg)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(KachaTheme.hairlineBorder, lineWidth: 1)
                    )
            )
    }
}

/// Quiet Monochrome Tactile Sidebar Icon Badge (Eliminates 6-color rainbow icon clutter).
public struct SidebarIconBadge: View {
    public let symbol: String
    public var color: Color = .secondary
    public var isSelected: Bool = false

    public init(symbol: String, color: Color = .secondary, isSelected: Bool = false) {
        self.symbol = symbol
        self.color = color
        self.isSelected = isSelected
    }

    public var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(isSelected ? KachaTheme.titaniumInk : KachaTheme.recessedBg)
                .frame(width: 24, height: 24)
            Image(systemName: symbol)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(isSelected ? KachaTheme.titaniumContrastFg : KachaTheme.textSecondary)
        }
    }
}
