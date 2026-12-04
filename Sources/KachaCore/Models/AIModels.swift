import Foundation
import CoreGraphics

/// Normalized bounding box with **top-left origin** in `[0, 1] x [0, 1]`.
public struct OCRTextBlock: Identifiable, Codable, Equatable {
    public var id: UUID
    public var text: String
    public var boundingBox: SerializableRect
    public var confidence: Float

    public init(id: UUID = UUID(), text: String, boundingBox: CGRect, confidence: Float) {
        self.id = id
        self.text = text
        self.boundingBox = SerializableRect(boundingBox)
        self.confidence = confidence
    }
}

public struct BarcodeDetection: Identifiable, Codable, Equatable {
    public var id: UUID
    public var payload: String
    public var symbology: String
    public var boundingBox: SerializableRect

    public init(id: UUID = UUID(), payload: String, symbology: String, boundingBox: CGRect) {
        self.id = id
        self.payload = payload
        self.symbology = symbology
        self.boundingBox = SerializableRect(boundingBox)
    }
}

public struct OCRResult: Codable, Equatable {
    public var fullText: String
    public var blocks: [OCRTextBlock]
    public var barcodes: [BarcodeDetection]
    public var durationMs: Int

    public init(
        fullText: String,
        blocks: [OCRTextBlock],
        barcodes: [BarcodeDetection] = [],
        durationMs: Int = 0
    ) {
        self.fullText = fullText
        self.blocks = blocks
        self.barcodes = barcodes
        self.durationMs = durationMs
    }
}

public struct TranslatedTextBlock: Identifiable, Codable, Equatable {
    public var id: UUID
    public var originalText: String
    public var translatedText: String
    public var boundingBox: SerializableRect
    public var backgroundColor: RGBAColor
    public var textColor: RGBAColor

    public init(
        id: UUID = UUID(),
        originalText: String,
        translatedText: String,
        boundingBox: CGRect,
        backgroundColor: RGBAColor = .white,
        textColor: RGBAColor = .black
    ) {
        self.id = id
        self.originalText = originalText
        self.translatedText = translatedText
        self.boundingBox = SerializableRect(boundingBox)
        self.backgroundColor = backgroundColor
        self.textColor = textColor
    }
}

public struct TranslationResult: Codable, Equatable {
    public var targetLanguage: String
    public var fullOriginal: String
    public var fullTranslated: String
    public var blocks: [TranslatedTextBlock]

    public init(
        targetLanguage: String,
        fullOriginal: String,
        fullTranslated: String,
        blocks: [TranslatedTextBlock]
    ) {
        self.targetLanguage = targetLanguage
        self.fullOriginal = fullOriginal
        self.fullTranslated = fullTranslated
        self.blocks = blocks
    }
}

public enum ProAITaskMode: String, Codable, CaseIterable, Identifiable {
    case translate
    case documentMarkdown
    case tableCSV
    case formulaLaTeX
    case askCopilot

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .translate: return "截图 AI 翻译"
        case .documentMarkdown: return "文档转 Markdown / Word"
        case .tableCSV: return "表格识别 (CSV / Excel)"
        case .formulaLaTeX: return "LaTeX 公式识别"
        case .askCopilot: return "问截图 AI 副驾驶"
        }
    }

    public var symbolName: String {
        switch self {
        case .translate: return "globe"
        case .documentMarkdown: return "doc.richtext"
        case .tableCSV: return "tablecells"
        case .formulaLaTeX: return "function"
        case .askCopilot: return "sparkles"
        }
    }
}

public struct StructuredAIResult: Codable, Equatable {
    public var mode: ProAITaskMode
    public var primaryOutput: String
    public var secondaryOutput: String
    public var tableRows: [[String]]
    public var translation: TranslationResult?
    public var modelUsed: String
    public var durationMs: Int

    public init(
        mode: ProAITaskMode,
        primaryOutput: String,
        secondaryOutput: String = "",
        tableRows: [[String]] = [],
        translation: TranslationResult? = nil,
        modelUsed: String = "",
        durationMs: Int = 0
    ) {
        self.mode = mode
        self.primaryOutput = primaryOutput
        self.secondaryOutput = secondaryOutput
        self.tableRows = tableRows
        self.translation = translation
        self.modelUsed = modelUsed
        self.durationMs = durationMs
    }
}

public struct CopilotMessage: Identifiable, Codable, Equatable {
    public enum Role: String, Codable {
        case user
        case assistant
    }

    public var id: UUID
    public var role: Role
    public var content: String
    public var createdAt: Date

    public init(id: UUID = UUID(), role: Role, content: String, createdAt: Date = Date()) {
        self.id = id
        self.role = role
        self.content = content
        self.createdAt = createdAt
    }
}
