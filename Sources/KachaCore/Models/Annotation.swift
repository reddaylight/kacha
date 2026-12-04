import Foundation
import CoreGraphics
import AppKit

public struct RGBAColor: Codable, Equatable, Hashable {
    public var r: Double
    public var g: Double
    public var b: Double
    public var a: Double

    public init(r: Double, g: Double, b: Double, a: Double = 1.0) {
        self.r = max(0, min(1, r))
        self.g = max(0, min(1, g))
        self.b = max(0, min(1, b))
        self.a = max(0, min(1, a))
    }

    public init(hex: String, alpha: Double = 1.0) {
        var cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("#") { cleaned.removeFirst() }
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        if cleaned.count == 6 {
            self.r = Double((value >> 16) & 0xFF) / 255.0
            self.g = Double((value >> 8) & 0xFF) / 255.0
            self.b = Double(value & 0xFF) / 255.0
            self.a = alpha
        } else if cleaned.count == 8 {
            self.r = Double((value >> 24) & 0xFF) / 255.0
            self.g = Double((value >> 16) & 0xFF) / 255.0
            self.b = Double((value >> 8) & 0xFF) / 255.0
            self.a = Double(value & 0xFF) / 255.0
        } else {
            self.r = 1; self.g = 0.23; self.b = 0.19; self.a = alpha
        }
    }

    public var cgColor: CGColor {
        CGColor(srgbRed: r, green: g, blue: b, alpha: a)
    }

    public var nsColor: NSColor {
        NSColor(srgbRed: r, green: g, blue: b, alpha: a)
    }

    public var hexString: String {
        String(
            format: "#%02X%02X%02X",
            Int(round(r * 255)),
            Int(round(g * 255)),
            Int(round(b * 255))
        )
    }

    public static let red = RGBAColor(hex: "#FF3B30")
    public static let orange = RGBAColor(hex: "#FF9500")
    public static let yellow = RGBAColor(hex: "#FFCC00")
    public static let green = RGBAColor(hex: "#34C759")
    public static let cyan = RGBAColor(hex: "#32ADE6")
    public static let blue = RGBAColor(hex: "#007AFF")
    public static let purple = RGBAColor(hex: "#AF52DE")
    public static let white = RGBAColor(hex: "#FFFFFF")
    public static let black = RGBAColor(hex: "#1C1C1E")

    public static let palette: [RGBAColor] = [
        .red, .orange, .yellow, .green, .cyan, .blue, .purple, .white, .black
    ]
}

public enum AnnotationToolKind: String, Codable, CaseIterable, Identifiable {
    case select
    case rectangle
    case ellipse
    case arrow
    case line
    case freehand
    case highlighter
    case text
    case stepNumber
    case mosaic
    case blur
    case smartErase
    case redactSolid

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .select: return "选择"
        case .rectangle: return "矩形"
        case .ellipse: return "椭圆"
        case .arrow: return "箭头"
        case .line: return "直线"
        case .freehand: return "画笔"
        case .highlighter: return "荧光笔"
        case .text: return "文字"
        case .stepNumber: return "序号标注"
        case .mosaic: return "马赛克"
        case .blur: return "高斯模糊"
        case .smartErase: return "智能擦除 (Pro)"
        case .redactSolid: return "隐私遮挡"
        }
    }

    public var symbolName: String {
        switch self {
        case .select: return "cursorarrow"
        case .rectangle: return "rectangle"
        case .ellipse: return "oval"
        case .arrow: return "arrow.up.right"
        case .line: return "line.diagonal"
        case .freehand: return "pencil.tip"
        case .highlighter: return "highlighter"
        case .text: return "textformat"
        case .stepNumber: return "1.circle.fill"
        case .mosaic: return "checkerboard.rectangle"
        case .blur: return "drop.halffull"
        case .smartErase: return "wand.and.stars"
        case .redactSolid: return "eye.slash.fill"
        }
    }
}

public struct SerializablePoint: Codable, Equatable, Hashable {
    public var x: Double
    public var y: Double

    public init(_ pt: CGPoint) {
        self.x = Double(pt.x)
        self.y = Double(pt.y)
    }

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public var cgPoint: CGPoint { CGPoint(x: x, y: y) }
}

public struct SerializableRect: Codable, Equatable, Hashable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(_ rect: CGRect) {
        let std = rect.standardized
        self.x = Double(std.origin.x)
        self.y = Double(std.origin.y)
        self.width = Double(std.size.width)
        self.height = Double(std.size.height)
    }

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public var cgRect: CGRect { CGRect(x: x, y: y, width: width, height: height) }
}

/// All coordinates are stored in **top-left origin image pixel coordinates** for exact high-DPI rendering.
public struct AnnotationItem: Identifiable, Codable, Equatable {
    public var id: UUID
    public var kind: AnnotationToolKind
    public var rect: SerializableRect
    public var startPoint: SerializablePoint
    public var endPoint: SerializablePoint
    public var points: [SerializablePoint]
    public var color: RGBAColor
    public var strokeWidth: Double
    public var isFilled: Bool
    public var text: String
    public var fontSize: Double
    public var stepNumber: Int
    public var intensity: Double
    public var cornerRadius: Double

    public init(
        id: UUID = UUID(),
        kind: AnnotationToolKind,
        rect: CGRect = .zero,
        startPoint: CGPoint = .zero,
        endPoint: CGPoint = .zero,
        points: [CGPoint] = [],
        color: RGBAColor = .red,
        strokeWidth: Double = 4.0,
        isFilled: Bool = false,
        text: String = "",
        fontSize: Double = 24.0,
        stepNumber: Int = 1,
        intensity: Double = 14.0,
        cornerRadius: Double = 6.0
    ) {
        self.id = id
        self.kind = kind
        self.rect = SerializableRect(rect)
        self.startPoint = SerializablePoint(startPoint)
        self.endPoint = SerializablePoint(endPoint)
        self.points = points.map(SerializablePoint.init)
        self.color = color
        self.strokeWidth = strokeWidth
        self.isFilled = isFilled
        self.text = text
        self.fontSize = fontSize
        self.stepNumber = stepNumber
        self.intensity = intensity
        self.cornerRadius = cornerRadius
    }

    public var boundingBox: CGRect {
        switch kind {
        case .rectangle, .ellipse, .mosaic, .blur, .redactSolid:
            return rect.cgRect.standardized
        case .arrow, .line:
            let minX = min(startPoint.x, endPoint.x)
            let minY = min(startPoint.y, endPoint.y)
            let maxX = max(startPoint.x, endPoint.x)
            let maxY = max(startPoint.y, endPoint.y)
            return CGRect(x: minX, y: minY, width: max(1, maxX - minX), height: max(1, maxY - minY))
                .insetBy(dx: -strokeWidth * 2, dy: -strokeWidth * 2)
        case .freehand, .highlighter, .smartErase:
            guard let first = points.first else { return rect.cgRect }
            var minX = first.x, minY = first.y, maxX = first.x, maxY = first.y
            for p in points {
                minX = min(minX, p.x); minY = min(minY, p.y)
                maxX = max(maxX, p.x); maxY = max(maxY, p.y)
            }
            let pad = strokeWidth * 1.5
            return CGRect(x: minX - pad, y: minY - pad, width: (maxX - minX) + pad * 2, height: (maxY - minY) + pad * 2)
        case .stepNumber:
            let radius = max(18.0, strokeWidth * 4.5)
            return CGRect(x: startPoint.x - radius, y: startPoint.y - radius, width: radius * 2, height: radius * 2)
        case .text:
            let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
            let maxChars = max(4, lines.map(\.count).max() ?? 4)
            let w = Double(maxChars) * fontSize * 0.7 + 24
            let h = Double(max(1, lines.count)) * fontSize * 1.35 + 16
            return CGRect(x: startPoint.x, y: startPoint.y, width: w, height: h)
        case .select:
            return .zero
        }
    }

    public mutating func translate(dx: Double, dy: Double) {
        rect = SerializableRect(rect.cgRect.offsetBy(dx: dx, dy: dy))
        startPoint = SerializablePoint(x: startPoint.x + dx, y: startPoint.y + dy)
        endPoint = SerializablePoint(x: endPoint.x + dx, y: endPoint.y + dy)
        points = points.map { SerializablePoint(x: $0.x + dx, y: $0.y + dy) }
    }
}

public final class AnnotationDocument {
    public private(set) var items: [AnnotationItem] = []
    private var undoStack: [[AnnotationItem]] = []
    private var redoStack: [[AnnotationItem]] = []

    public init(items: [AnnotationItem] = []) {
        self.items = items
    }

    public var canUndo: Bool { !undoStack.isEmpty }
    public var canRedo: Bool { !redoStack.isEmpty }

    public var nextStepNumber: Int {
        let existing = items.filter { $0.kind == .stepNumber }.map(\.stepNumber)
        return (existing.max() ?? 0) + 1
    }

    public func pushUndoSnapshot() {
        undoStack.append(items)
        if undoStack.count > 100 { undoStack.removeFirst() }
        redoStack.removeAll()
    }

    public func add(_ item: AnnotationItem) {
        pushUndoSnapshot()
        items.append(item)
    }

    public func addBatch(_ newItems: [AnnotationItem]) {
        guard !newItems.isEmpty else { return }
        pushUndoSnapshot()
        items.append(contentsOf: newItems)
    }

    public func update(_ item: AnnotationItem, recordUndo: Bool = false) {
        guard let idx = items.firstIndex(where: { $0.id == item.id }) else { return }
        if recordUndo { pushUndoSnapshot() }
        items[idx] = item
    }

    public func remove(id: UUID) {
        guard items.contains(where: { $0.id == id }) else { return }
        pushUndoSnapshot()
        items.removeAll { $0.id == id }
    }

    public func undo() -> Bool {
        guard let prev = undoStack.popLast() else { return false }
        redoStack.append(items)
        items = prev
        return true
    }

    public func redo() -> Bool {
        guard let next = redoStack.popLast() else { return false }
        undoStack.append(items)
        items = next
        return true
    }

    public func clear() {
        guard !items.isEmpty else { return }
        pushUndoSnapshot()
        items.removeAll()
    }

    public func hitTest(point: CGPoint) -> AnnotationItem? {
        for item in items.reversed() {
            if item.boundingBox.insetBy(dx: -8, dy: -8).contains(point) {
                return item
            }
        }
        return nil
    }
}
