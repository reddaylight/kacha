import Foundation
import CoreGraphics

public enum BeautifyAspectRatio: String, Codable, CaseIterable, Identifiable {
    case auto
    case ratio16x9
    case ratio4x3
    case ratio1x1
    case ratio3x2

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .auto: return "自适应"
        case .ratio16x9: return "16:9 宽屏"
        case .ratio4x3: return "4:3 幻灯片"
        case .ratio1x1: return "1:1 正方形"
        case .ratio3x2: return "3:2 博客配图"
        }
    }

    public var numericRatio: Double? {
        switch self {
        case .auto: return nil
        case .ratio16x9: return 16.0 / 9.0
        case .ratio4x3: return 4.0 / 3.0
        case .ratio1x1: return 1.0
        case .ratio3x2: return 1.5
        }
    }
}

public enum WindowChromeStyle: String, Codable, CaseIterable, Identifiable {
    case none
    case macOSDark
    case macOSLight
    case glassBorder

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .none: return "无外框"
        case .macOSDark: return "macOS 深色标题栏"
        case .macOSLight: return "macOS 浅色标题栏"
        case .glassBorder: return "毛玻璃微光描边"
        }
    }
}

public struct BeautifyStyle: Codable, Equatable, Identifiable {
    public var id: String
    public var name: String
    public var gradientColors: [RGBAColor]
    public var gradientAngleDegrees: Double
    public var isTransparentBackground: Bool
    public var padding: Double
    public var cornerRadius: Double
    public var shadowRadius: Double
    public var shadowOpacity: Double
    public var aspectRatio: BeautifyAspectRatio
    public var windowChrome: WindowChromeStyle
    public var watermarkText: String
    public var showWatermark: Bool

    public init(
        id: String = UUID().uuidString,
        name: String,
        gradientColors: [RGBAColor],
        gradientAngleDegrees: Double = 135,
        isTransparentBackground: Bool = false,
        padding: Double = 64,
        cornerRadius: Double = 18,
        shadowRadius: Double = 36,
        shadowOpacity: Double = 0.42,
        aspectRatio: BeautifyAspectRatio = .auto,
        windowChrome: WindowChromeStyle = .glassBorder,
        watermarkText: String = "Made with Kacha",
        showWatermark: Bool = false
    ) {
        self.id = id
        self.name = name
        self.gradientColors = gradientColors
        self.gradientAngleDegrees = gradientAngleDegrees
        self.isTransparentBackground = isTransparentBackground
        self.padding = padding
        self.cornerRadius = cornerRadius
        self.shadowRadius = shadowRadius
        self.shadowOpacity = shadowOpacity
        self.aspectRatio = aspectRatio
        self.windowChrome = windowChrome
        self.watermarkText = watermarkText
        self.showWatermark = showWatermark
    }

    public static let presets: [BeautifyStyle] = [
        BeautifyStyle(
            id: "aurora",
            name: "极光紫蓝",
            gradientColors: [RGBAColor(hex: "#6366F1"), RGBAColor(hex: "#8B5CF6"), RGBAColor(hex: "#06B6D4")],
            gradientAngleDegrees: 135,
            windowChrome: .glassBorder
        ),
        BeautifyStyle(
            id: "sunset",
            name: "落日余晖",
            gradientColors: [RGBAColor(hex: "#FF6B6B"), RGBAColor(hex: "#F59E0B"), RGBAColor(hex: "#EC4899")],
            gradientAngleDegrees: 125,
            windowChrome: .glassBorder
        ),
        BeautifyStyle(
            id: "ocean",
            name: "深海微光",
            gradientColors: [RGBAColor(hex: "#0F172A"), RGBAColor(hex: "#1D4ED8"), RGBAColor(hex: "#38BDF8")],
            gradientAngleDegrees: 145,
            windowChrome: .macOSDark
        ),
        BeautifyStyle(
            id: "mint",
            name: "薄荷清风",
            gradientColors: [RGBAColor(hex: "#10B981"), RGBAColor(hex: "#34D399"), RGBAColor(hex: "#3B82F6")],
            gradientAngleDegrees: 130,
            windowChrome: .macOSLight
        ),
        BeautifyStyle(
            id: "obsidian",
            name: "暗夜石墨",
            gradientColors: [RGBAColor(hex: "#18181B"), RGBAColor(hex: "#27272A"), RGBAColor(hex: "#3F3F46")],
            gradientAngleDegrees: 160,
            windowChrome: .macOSDark
        ),
        BeautifyStyle(
            id: "paper",
            name: "极简白纸",
            gradientColors: [RGBAColor(hex: "#F8FAFC"), RGBAColor(hex: "#E2E8F0")],
            gradientAngleDegrees: 180,
            shadowOpacity: 0.22,
            windowChrome: .macOSLight
        ),
        BeautifyStyle(
            id: "transparent",
            name: "透明投影",
            gradientColors: [],
            isTransparentBackground: true,
            padding: 48,
            cornerRadius: 16,
            shadowRadius: 32,
            shadowOpacity: 0.38,
            windowChrome: .none
        )
    ]
}
