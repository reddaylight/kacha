import Foundation
import Carbon

public enum AIProviderKind: String, Codable, CaseIterable, Identifiable {
    case openAICompatible = "openai_compatible"
    case gemini = "gemini"
    case anthropic = "anthropic"
    case ollama = "ollama"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .openAICompatible: return "OpenAI 兼容 (GPT-4o / DeepSeek / Qwen / SiliconFlow)"
        case .gemini: return "Google Gemini"
        case .anthropic: return "Anthropic Claude"
        case .ollama: return "本地 Ollama (完全离线)"
        }
    }
}

public struct AIProviderConfig: Codable, Equatable, Identifiable {
    public var id: UUID
    public var name: String
    public var kind: AIProviderKind
    public var baseURL: String
    public var apiKey: String
    public var model: String
    public var timeoutSeconds: Double

    public init(
        id: UUID = UUID(),
        name: String,
        kind: AIProviderKind,
        baseURL: String,
        apiKey: String = "",
        model: String,
        timeoutSeconds: Double = 60
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.baseURL = baseURL
        self.apiKey = apiKey
        self.model = model
        self.timeoutSeconds = timeoutSeconds
    }

    public static var defaultPresets: [AIProviderConfig] {
        [
            AIProviderConfig(
                name: "OpenAI GPT-4o",
                kind: .openAICompatible,
                baseURL: "https://api.openai.com/v1",
                apiKey: "",
                model: "gpt-4o-mini"
            ),
            AIProviderConfig(
                name: "Google Gemini",
                kind: .gemini,
                baseURL: "https://generativelanguage.googleapis.com/v1beta",
                apiKey: "",
                model: "gemini-2.5-flash"
            ),
            AIProviderConfig(
                name: "通义千问 Qwen-VL (DashScope)",
                kind: .openAICompatible,
                baseURL: "https://dashscope.aliyuncs.com/compatible-mode/v1",
                apiKey: "",
                model: "qwen2.5-vl-72b-instruct"
            ),
            AIProviderConfig(
                name: "Anthropic Claude",
                kind: .anthropic,
                baseURL: "https://api.anthropic.com/v1",
                apiKey: "",
                model: "claude-3-7-sonnet-latest"
            ),
            AIProviderConfig(
                name: "本地 Ollama 视觉模型",
                kind: .ollama,
                baseURL: "http://127.0.0.1:11434",
                apiKey: "",
                model: "qwen2.5vl:7b"
            )
        ]
    }
}

public struct ShortcutBinding: Codable, Equatable {
    public var keyCode: UInt32
    public var modifiers: UInt32
    public var label: String

    public init(keyCode: UInt32, modifiers: UInt32, label: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.label = label
    }

    public static let defaultCapture = ShortcutBinding(
        keyCode: UInt32(kVK_ANSI_A),
        modifiers: UInt32(cmdKey | shiftKey),
        label: "⌘⇧A"
    )
    public static let defaultPinClipboard = ShortcutBinding(
        keyCode: UInt32(kVK_ANSI_P),
        modifiers: UInt32(cmdKey | shiftKey),
        label: "⌘⇧P"
    )
    public static let defaultLongCapture = ShortcutBinding(
        keyCode: UInt32(kVK_ANSI_L),
        modifiers: UInt32(cmdKey | shiftKey),
        label: "⌘⇧L"
    )
    public static let defaultRecord = ShortcutBinding(
        keyCode: UInt32(kVK_ANSI_R),
        modifiers: UInt32(cmdKey | shiftKey),
        label: "⌘⇧R"
    )
    public static let defaultQuickOCR = ShortcutBinding(
        keyCode: UInt32(kVK_ANSI_O),
        modifiers: UInt32(cmdKey | shiftKey),
        label: "⌘⇧O"
    )
    public static let defaultTogglePins = ShortcutBinding(
        keyCode: UInt32(kVK_ANSI_H),
        modifiers: UInt32(optionKey | shiftKey),
        label: "⌥⇧H"
    )
}

public enum ExportImageFormat: String, Codable, CaseIterable, Identifiable {
    case png
    case jpeg
    case webp
    case pdf

    public var id: String { rawValue }
    public var fileExtension: String { rawValue }
    public var displayName: String {
        switch self {
        case .png: return "PNG (无损)"
        case .jpeg: return "JPEG (轻量)"
        case .webp: return "WebP (现代高压缩)"
        case .pdf: return "PDF (文档导出)"
        }
    }
}

public enum RecordingExportFormat: String, Codable, CaseIterable, Identifiable {
    case mp4
    case gif
    case webp
    case apng

    public var id: String { rawValue }
    public var fileExtension: String {
        self == .apng ? "png" : rawValue
    }
    public var displayName: String {
        switch self {
        case .mp4: return "MP4 (H.264 视频)"
        case .gif: return "GIF (高画质调色板动图)"
        case .webp: return "WebP (高清体积小动图)"
        case .apng: return "APNG (无损透明动图)"
        }
    }
}

public struct RecordingConfig: Codable, Equatable {
    public var defaultFormat: RecordingExportFormat
    public var videoFPS: Int
    public var gifFPS: Int
    public var showKeystrokeHUD: Bool
    public var showMouseClicks: Bool
    public var showWebcamPiP: Bool
    public var captureSystemAudio: Bool
    public var maxGifWidth: Int

    public init(
        defaultFormat: RecordingExportFormat = .gif,
        videoFPS: Int = 30,
        gifFPS: Int = 15,
        showKeystrokeHUD: Bool = true,
        showMouseClicks: Bool = true,
        showWebcamPiP: Bool = false,
        captureSystemAudio: Bool = false,
        maxGifWidth: Int = 1280
    ) {
        self.defaultFormat = defaultFormat
        self.videoFPS = videoFPS
        self.gifFPS = gifFPS
        self.showKeystrokeHUD = showKeystrokeHUD
        self.showMouseClicks = showMouseClicks
        self.showWebcamPiP = showWebcamPiP
        self.captureSystemAudio = captureSystemAudio
        self.maxGifWidth = maxGifWidth
    }
}

public enum RedactionStyle: String, Codable, CaseIterable, Identifiable {
    case mosaic
    case blur
    case solidBlack

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .mosaic: return "像素马赛克"
        case .blur: return "高斯模糊"
        case .solidBlack: return "纯色遮挡条"
        }
    }
}

public struct PrivacyConfig: Codable, Equatable {
    public var autoDetectAPIKeys: Bool
    public var autoDetectEmails: Bool
    public var autoDetectPhones: Bool
    public var autoDetectIPs: Bool
    public var autoDetectIDCards: Bool
    public var autoDetectBankCards: Bool
    public var autoDetectJWT: Bool
    public var customRegexPatterns: [String]
    public var redactionStyle: RedactionStyle

    public init(
        autoDetectAPIKeys: Bool = true,
        autoDetectEmails: Bool = true,
        autoDetectPhones: Bool = true,
        autoDetectIPs: Bool = true,
        autoDetectIDCards: Bool = true,
        autoDetectBankCards: Bool = true,
        autoDetectJWT: Bool = true,
        customRegexPatterns: [String] = [],
        redactionStyle: RedactionStyle = .mosaic
    ) {
        self.autoDetectAPIKeys = autoDetectAPIKeys
        self.autoDetectEmails = autoDetectEmails
        self.autoDetectPhones = autoDetectPhones
        self.autoDetectIPs = autoDetectIPs
        self.autoDetectIDCards = autoDetectIDCards
        self.autoDetectBankCards = autoDetectBankCards
        self.autoDetectJWT = autoDetectJWT
        self.customRegexPatterns = customRegexPatterns
        self.redactionStyle = redactionStyle
    }
}

public enum SyncMode: String, Codable, CaseIterable, Identifiable {
    case disabled
    case localFolder
    case iCloudDrive
    case webDAV

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .disabled: return "关闭同步"
        case .localFolder: return "本地/网盘/Git 同步文件夹"
        case .iCloudDrive: return "iCloud Drive"
        case .webDAV: return "WebDAV (坚果云 / Nextcloud / 自建)"
        }
    }
}

public struct SyncConfig: Codable, Equatable {
    public var mode: SyncMode
    public var folderPath: String
    public var webDAVURL: String
    public var webDAVUsername: String
    public var webDAVPassword: String
    public var lastSyncedAt: Date?

    public init(
        mode: SyncMode = .disabled,
        folderPath: String = "",
        webDAVURL: String = "",
        webDAVUsername: String = "",
        webDAVPassword: String = "",
        lastSyncedAt: Date? = nil
    ) {
        self.mode = mode
        self.folderPath = folderPath
        self.webDAVURL = webDAVURL
        self.webDAVUsername = webDAVUsername
        self.webDAVPassword = webDAVPassword
        self.lastSyncedAt = lastSyncedAt
    }
}

public struct KachaConfig: Codable, Equatable {
    public var captureShortcut: ShortcutBinding
    public var pinClipboardShortcut: ShortcutBinding
    public var longCaptureShortcut: ShortcutBinding
    public var recordShortcut: ShortcutBinding
    public var quickOCRShortcut: ShortcutBinding
    public var togglePinsShortcut: ShortcutBinding

    public var autoSaveDirectory: String
    public var defaultExportFormat: ExportImageFormat
    public var autoSaveToDiskOnCopy: Bool
    public var playShutterSound: Bool
    public var ocrLanguages: [String]
    public var targetTranslationLanguage: String
    public var showMagnifierInCapture: Bool
    public var enableSmartWindowSnap: Bool
    public var maxHistoryItems: Int

    public var providers: [AIProviderConfig]
    public var activeProviderID: UUID?
    public var recording: RecordingConfig
    public var privacy: PrivacyConfig
    public var sync: SyncConfig

    public init(
        captureShortcut: ShortcutBinding = .defaultCapture,
        pinClipboardShortcut: ShortcutBinding = .defaultPinClipboard,
        longCaptureShortcut: ShortcutBinding = .defaultLongCapture,
        recordShortcut: ShortcutBinding = .defaultRecord,
        quickOCRShortcut: ShortcutBinding = .defaultQuickOCR,
        togglePinsShortcut: ShortcutBinding = .defaultTogglePins,
        autoSaveDirectory: String = KachaConfig.defaultSaveDirectory,
        defaultExportFormat: ExportImageFormat = .png,
        autoSaveToDiskOnCopy: Bool = false,
        playShutterSound: Bool = true,
        ocrLanguages: [String] = ["zh-Hans", "zh-Hant", "en-US", "ja-JP", "ko-KR"],
        targetTranslationLanguage: String = "简体中文",
        showMagnifierInCapture: Bool = true,
        enableSmartWindowSnap: Bool = true,
        maxHistoryItems: Int = 200,
        providers: [AIProviderConfig] = AIProviderConfig.defaultPresets,
        activeProviderID: UUID? = nil,
        recording: RecordingConfig = RecordingConfig(),
        privacy: PrivacyConfig = PrivacyConfig(),
        sync: SyncConfig = SyncConfig()
    ) {
        self.captureShortcut = captureShortcut
        self.pinClipboardShortcut = pinClipboardShortcut
        self.longCaptureShortcut = longCaptureShortcut
        self.recordShortcut = recordShortcut
        self.quickOCRShortcut = quickOCRShortcut
        self.togglePinsShortcut = togglePinsShortcut
        self.autoSaveDirectory = autoSaveDirectory
        self.defaultExportFormat = defaultExportFormat
        self.autoSaveToDiskOnCopy = autoSaveToDiskOnCopy
        self.playShutterSound = playShutterSound
        self.ocrLanguages = ocrLanguages
        self.targetTranslationLanguage = targetTranslationLanguage
        self.showMagnifierInCapture = showMagnifierInCapture
        self.enableSmartWindowSnap = enableSmartWindowSnap
        self.maxHistoryItems = maxHistoryItems
        self.providers = providers
        self.activeProviderID = activeProviderID ?? providers.first?.id
        self.recording = recording
        self.privacy = privacy
        self.sync = sync
    }

    public var activeProvider: AIProviderConfig? {
        if let id = activeProviderID, let found = providers.first(where: { $0.id == id }) {
            return found
        }
        return providers.first
    }

    public static var defaultSaveDirectory: String {
        let pictures = FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Pictures")
        return pictures.appendingPathComponent("Kacha").path
    }

    public static var appSupportDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        let dir = base.appendingPathComponent("Kacha", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    public static var configFileURL: URL {
        appSupportDirectory.appendingPathComponent("config.json")
    }
}

public final class ConfigStore: ObservableObject {
    public static let shared = ConfigStore()

    @Published public var config: KachaConfig

    private let fileURL: URL

    public init(fileURL: URL = KachaConfig.configFileURL) {
        self.fileURL = fileURL
        if let data = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode(KachaConfig.self, from: data) {
            self.config = decoded
        } else {
            self.config = KachaConfig()
        }
    }

    public func save() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(config) {
            try? FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try? data.write(to: fileURL, options: .atomic)
        }
        NotificationCenter.default.post(name: .kachaConfigDidChange, object: config)
    }

    public func reload() {
        if let data = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode(KachaConfig.self, from: data) {
            self.config = decoded
        }
    }
}

public extension Notification.Name {
    static let kachaConfigDidChange = Notification.Name("KachaConfigDidChange")
}
