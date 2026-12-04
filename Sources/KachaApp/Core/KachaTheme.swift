import SwiftUI
import AppKit

/// Unified visual design tokens & reusable frosted-glass components for Kacha macOS UI.
public enum KachaTheme {
    public static let brandIndigo = Color(hex: 0x6366F1)
    public static let brandViolet = Color(hex: 0x8B5CF6)
    public static let brandCyan = Color(hex: 0x06B6D4)
    public static let brandEmerald = Color(hex: 0x10B981)
    public static let brandAmber = Color(hex: 0xF59E0B)
    public static let brandRose = Color(hex: 0xF43F5E)

    public static let brandGradient = LinearGradient(
        colors: [brandIndigo, brandViolet, brandCyan],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    public static let pillAccentGradient = LinearGradient(
        colors: [brandIndigo, brandViolet],
        startPoint: .leading,
        endPoint: .trailing
    )

    public static let specularBorder = LinearGradient(
        colors: [Color.white.opacity(0.28), Color.white.opacity(0.08), Color.white.opacity(0.14)],
        startPoint: .top,
        endPoint: .bottom
    )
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
                    ctx.fill(Path(rect), with: .color(isLight ? Color.primary.opacity(0.05) : Color.primary.opacity(0.10)))
                }
            }
        }
    }
}

/// Crisp keyboard shortcut keycap badge (e.g., `⌥ 1`).
public struct KeycapBadge: View {
    public let label: String
    public var isRecording: Bool = false

    public init(_ label: String, isRecording: Bool = false) {
        self.label = label
        self.isRecording = isRecording
    }

    public var body: some View {
        Text(isRecording ? "请按下快捷键…" : label)
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .foregroundColor(isRecording ? .white : .primary)
            .padding(.horizontal, 11)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(isRecording ? AnyShapeStyle(KachaTheme.pillAccentGradient) : AnyShapeStyle(Color(nsColor: .controlBackgroundColor)))
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(isRecording ? Color.white.opacity(0.35) : Color.primary.opacity(0.16), lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(isRecording ? 0.25 : 0.08), radius: 2, y: 1)
            )
    }
}

/// Tactile macOS icon badge used in Settings sidebar and headers.
public struct SidebarIconBadge: View {
    public let symbol: String
    public let color: Color

    public init(symbol: String, color: Color) {
        self.symbol = symbol
        self.color = color
    }

    public var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(color.gradient)
                .frame(width: 24, height: 24)
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.white)
        }
    }
}
