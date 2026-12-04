import Foundation
import CoreGraphics

public enum PrivacyCategory: String, Codable, CaseIterable, Identifiable {
    case apiKey = "API Key / Secret"
    case jwt = "JWT Token"
    case email = "电子邮箱"
    case phone = "手机/电话号码"
    case ipAddress = "IP 地址"
    case idCard = "身份证号"
    case bankCard = "银行卡/信用卡"
    case custom = "自定义规则"

    public var id: String { rawValue }
}

public struct PrivacyMatch: Identifiable, Equatable {
    public let id: UUID
    public let category: PrivacyCategory
    public let matchedText: String
    public let maskedPreview: String
    /// Pixel coordinates in top-left image space
    public let pixelRect: CGRect

    public init(
        id: UUID = UUID(),
        category: PrivacyCategory,
        matchedText: String,
        pixelRect: CGRect
    ) {
        self.id = id
        self.category = category
        self.matchedText = matchedText
        self.maskedPreview = Self.maskPreview(matchedText)
        self.pixelRect = pixelRect
    }

    private static func maskPreview(_ text: String) -> String {
        if text.count <= 6 { return String(repeating: "•", count: text.count) }
        let prefix = text.prefix(3)
        let suffix = text.suffix(2)
        return "\(prefix)••••\(suffix)"
    }
}

public final class PrivacyRedactor {
    public static let shared = PrivacyRedactor()

    public init() {}

    /// Runs OCR and detects sensitive regions automatically.
    public func detectSensitiveRegions(
        in image: CGImage,
        config: PrivacyConfig = PrivacyConfig(),
        ocrLanguages: [String] = ["zh-Hans", "en-US"]
    ) async throws -> [PrivacyMatch] {
        let ocr = try await VisionOCREngine.shared.recognize(
            image: image,
            languages: ocrLanguages,
            detectBarcodes: false
        )
        return detectSensitiveRegions(
            from: ocr.blocks,
            imageSize: CGSize(width: image.width, height: image.height),
            config: config
        )
    }

    /// Detects sensitive strings inside OCR blocks and projects exact sub-bounding-boxes in image pixel coordinates.
    public func detectSensitiveRegions(
        from blocks: [OCRTextBlock],
        imageSize: CGSize,
        config: PrivacyConfig = PrivacyConfig()
    ) -> [PrivacyMatch] {
        let rules = buildRules(for: config)
        var matches: [PrivacyMatch] = []

        for block in blocks {
            let nsText = block.text as NSString
            let fullRange = NSRange(location: 0, length: nsText.length)
            guard fullRange.length > 0 else { continue }

            let blockPx = CGRect(
                x: block.boundingBox.x * Double(imageSize.width),
                y: block.boundingBox.y * Double(imageSize.height),
                width: block.boundingBox.width * Double(imageSize.width),
                height: block.boundingBox.height * Double(imageSize.height)
            )

            var occupiedRanges: [NSRange] = []

            for (category, regex, validator) in rules {
                let found = regex.matches(in: block.text, options: [], range: fullRange)
                for m in found {
                    let range = m.range
                    if occupiedRanges.contains(where: { NSIntersectionRange($0, range).length > 0 }) {
                        continue
                    }
                    let substring = nsText.substring(with: range)
                    if let validator, !validator(substring) {
                        continue
                    }
                    occupiedRanges.append(range)

                    // Project character range horizontally onto block pixel box with slight safety padding
                    let startFrac = CGFloat(range.location) / CGFloat(max(1, fullRange.length))
                    let lenFrac = CGFloat(range.length) / CGFloat(max(1, fullRange.length))
                    let padX = max(4.0, blockPx.height * 0.16)
                    let padY = max(2.0, blockPx.height * 0.12)
                    let subRect = CGRect(
                        x: max(0, blockPx.minX + blockPx.width * startFrac - padX),
                        y: max(0, blockPx.minY - padY),
                        width: min(imageSize.width, blockPx.width * lenFrac + padX * 2),
                        height: min(imageSize.height, blockPx.height + padY * 2)
                    )
                    matches.append(PrivacyMatch(category: category, matchedText: substring, pixelRect: subRect))
                }
            }
        }

        return matches
    }

    public func makeAnnotations(
        from matches: [PrivacyMatch],
        style: RedactionStyle
    ) -> [AnnotationItem] {
        matches.map { match in
            let toolKind: AnnotationToolKind
            switch style {
            case .mosaic: toolKind = .mosaic
            case .blur: toolKind = .blur
            case .solidBlack: toolKind = .redactSolid
            }
            return AnnotationItem(
                kind: toolKind,
                rect: match.pixelRect,
                color: .black,
                strokeWidth: 2,
                isFilled: true,
                intensity: 16.0
            )
        }
    }

    private func buildRules(
        for config: PrivacyConfig
    ) -> [(PrivacyCategory, NSRegularExpression, ((String) -> Bool)?)] {
        var list: [(PrivacyCategory, NSRegularExpression, ((String) -> Bool)?)] = []

        func add(_ cat: PrivacyCategory, _ pattern: String, validator: ((String) -> Bool)? = nil) {
            if let regex = try? NSRegularExpression(pattern: pattern, options: []) {
                list.append((cat, regex, validator))
            }
        }

        if config.autoDetectJWT {
            add(.jwt, #"eyJ[A-Za-z0-9_-]{8,}\.eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}"#)
        }
        if config.autoDetectAPIKeys {
            add(.apiKey, #"\b(?:sk-[A-Za-z0-9_-]{16,}|sk-proj-[A-Za-z0-9_-]{16,}|AIza[0-9A-Za-z_-]{20,}|gh[pousr]_[A-Za-z0-9]{20,}|AKIA[0-9A-Z]{16}|xox[baprs]-[0-9A-Za-z-]{12,}|hf_[A-Za-z0-9]{20,}|pk_live_[A-Za-z0-9]{16,}|sk_live_[A-Za-z0-9]{16,})\b"#)
            add(.apiKey, #"(?i)(?:api[_-]?key|secret|token|password|passwd)\s*[:=]\s*['"]?[A-Za-z0-9_\-\.\/+=]{8,}['"]?"#)
        }
        if config.autoDetectEmails {
            add(.email, #"[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}"#)
        }
        if config.autoDetectIDCards {
            add(.idCard, #"\b[1-9]\d{5}(?:19|20)\d{2}(?:0[1-9]|1[0-2])(?:0[1-9]|[12]\d|3[01])\d{3}[\dXx]\b"#)
        }
        if config.autoDetectBankCards {
            add(.bankCard, #"\b(?:\d[ -]*?){13,19}\b"#, validator: Self.passesLuhnCheck)
        }
        if config.autoDetectPhones {
            // Mainland China 11-digit mobile & international formatted phone numbers
            add(.phone, #"(?<!\d)(?:\+?86[-\s]?)?1[3-9]\d{9}(?!\d)"#)
            add(.phone, #"(?<!\d)\+\d{1,3}[-\s]\d{2,4}[-\s]\d{3,4}[-\s]?\d{3,4}(?!\d)"#)
        }
        if config.autoDetectIPs {
            add(.ipAddress, #"\b(?:(?:25[0-5]|2[0-4]\d|1?\d?\d)\.){3}(?:25[0-5]|2[0-4]\d|1?\d?\d)\b"#, validator: { ip in
                ip != "127.0.0.1" && ip != "0.0.0.0"
            })
        }
        for pattern in config.customRegexPatterns where !pattern.trimmingCharacters(in: .whitespaces).isEmpty {
            add(.custom, pattern)
        }

        return list
    }

    /// Luhn check to avoid false positives on arbitrary long numeric IDs.
    public static func passesLuhnCheck(_ raw: String) -> Bool {
        let digits = raw.compactMap { $0.wholeNumberValue }
        guard digits.count >= 13 && digits.count <= 19 else { return false }
        var sum = 0
        let reversed = digits.reversed()
        for (idx, d) in reversed.enumerated() {
            if idx % 2 == 1 {
                let doubled = d * 2
                sum += doubled > 9 ? doubled - 9 : doubled
            } else {
                sum += d
            }
        }
        return sum % 10 == 0
    }
}
