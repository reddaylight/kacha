import Foundation
import CoreGraphics

/// All PixPin Pro AI Capabilities + Kacha Copilot Innovations:
/// 1. Screenshot AI Translate (side-by-side + in-place bounding-box replacement)
/// 2. Document Recognition -> Markdown & Word-ready HTML
/// 3. Table Recognition -> CSV / TSV (Excel-ready) / Markdown Table
/// 4. Formula Recognition -> Clean LaTeX
/// 5. Ask Screenshot AI Copilot (Multi-turn Q&A on screenshot)
public final class ProAIServices {
    public static let shared = ProAIServices()
    private let client = AIProviderClient.shared

    public init() {}

    // MARK: - 1. Screenshot AI Translate (Side-by-Side + In-Place Overlay)

    public func translateScreenshot(
        image: CGImage,
        targetLanguage: String,
        provider: AIProviderConfig,
        ocrLanguages: [String] = ["zh-Hans", "zh-Hant", "en-US", "ja-JP", "ko-KR"]
    ) async throws -> StructuredAIResult {
        let start = CFAbsoluteTimeGetCurrent()
        let ocr = try await VisionOCREngine.shared.recognize(
            image: image,
            languages: ocrLanguages,
            detectBarcodes: false
        )
        guard let imgBase64 = AIProviderClient.encodeImageBase64JPEG(image) else {
            throw AIProviderError.imageEncodingFailed
        }

        let indexedLines = ocr.blocks.enumerated().map { idx, block in
            "[\(idx)] \(block.text)"
        }.joined(separator: "\n")

        let systemPrompt = """
        You are an expert screenshot translator. Translate every extracted text line into \(targetLanguage) while preserving visual context from the image.
        Return ONLY valid JSON with this exact schema:
        {
          "full_translation": "Natural full paragraph translation",
          "items": [
            {"index": 0, "translated": "Concise translated text fitting the original UI slot"}
          ]
        }
        Keep each item's translated text concise so it fits nicely when overlaid in-place on the original screenshot.
        """

        let userPrompt: String
        if indexedLines.isEmpty {
            userPrompt = "Read all text in this screenshot and translate it into \(targetLanguage). Return the JSON schema with full_translation."
        } else {
            userPrompt = "Translate these OCR lines from the attached screenshot into \(targetLanguage):\n\(indexedLines)"
        }

        let raw = try await client.sendVisionRequest(
            provider: provider,
            systemPrompt: systemPrompt,
            messages: [AIMessageInput(role: "user", text: userPrompt, imageBase64JPEG: imgBase64)],
            temperature: 0.15
        )

        let parsed = Self.parseTranslationResponse(raw: raw, ocrBlocks: ocr.blocks, image: image, targetLanguage: targetLanguage)
        let elapsed = Int((CFAbsoluteTimeGetCurrent() - start) * 1000)

        return StructuredAIResult(
            mode: .translate,
            primaryOutput: parsed.fullTranslated,
            secondaryOutput: parsed.fullOriginal,
            translation: parsed,
            modelUsed: "\(provider.name) (\(provider.model))",
            durationMs: elapsed
        )
    }

    public static func parseTranslationResponse(
        raw: String,
        ocrBlocks: [OCRTextBlock],
        image: CGImage?,
        targetLanguage: String
    ) -> TranslationResult {
        let cleaned = extractJSONObject(from: raw)
        var fullTranslated = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        var indexToTranslated: [Int: String] = [:]

        if let data = cleaned.data(using: .utf8),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let ft = json["full_translation"] as? String, !ft.isEmpty {
                fullTranslated = ft
            }
            if let items = json["items"] as? [[String: Any]] {
                for item in items {
                    if let idx = item["index"] as? Int, let text = item["translated"] as? String {
                        indexToTranslated[idx] = text
                    }
                }
            }
        }

        var translatedBlocks: [TranslatedTextBlock] = []
        for (idx, block) in ocrBlocks.enumerated() {
            let translated = indexToTranslated[idx] ?? block.text
            let colors: (background: RGBAColor, foreground: RGBAColor)
            if let image {
                colors = VisionOCREngine.sampleColorsForTextBox(in: image, normalizedBox: block.boundingBox.cgRect)
            } else {
                colors = (.white, .black)
            }
            translatedBlocks.append(
                TranslatedTextBlock(
                    originalText: block.text,
                    translatedText: translated,
                    boundingBox: block.boundingBox.cgRect,
                    backgroundColor: colors.background,
                    textColor: colors.foreground
                )
            )
        }

        if fullTranslated.isEmpty {
            fullTranslated = translatedBlocks.map(\.translatedText).joined(separator: "\n")
        }

        let fullOriginal = ocrBlocks.map(\.text).joined(separator: "\n")
        return TranslationResult(
            targetLanguage: targetLanguage,
            fullOriginal: fullOriginal,
            fullTranslated: fullTranslated,
            blocks: translatedBlocks
        )
    }

    // MARK: - 2. Pro Document Recognition (Markdown / Word HTML)

    public func recognizeDocument(image: CGImage, provider: AIProviderConfig) async throws -> StructuredAIResult {
        let start = CFAbsoluteTimeGetCurrent()
        guard let imgBase64 = AIProviderClient.encodeImageBase64JPEG(image) else {
            throw AIProviderError.imageEncodingFailed
        }

        let systemPrompt = """
        You are a high-precision document OCR & layout reconstruction engine.
        Convert the screenshot into clean, faithful Markdown:
        - Preserve headings (#, ##, ###), bullet/numbered lists, bold/italic emphasis, code blocks with language tags, tables (GFM format), and inline/block math formulas ($...$ / $$...$$).
        - Output ONLY the reconstructed Markdown document with no extra chatter.
        """

        let markdown = try await client.sendVisionRequest(
            provider: provider,
            systemPrompt: systemPrompt,
            messages: [AIMessageInput(role: "user", text: "Extract this document accurately into Markdown.", imageBase64JPEG: imgBase64)],
            temperature: 0.1
        ).trimmingCharacters(in: .whitespacesAndNewlines)

        let html = Self.markdownToSimpleWordHTML(markdown)
        let elapsed = Int((CFAbsoluteTimeGetCurrent() - start) * 1000)

        return StructuredAIResult(
            mode: .documentMarkdown,
            primaryOutput: markdown,
            secondaryOutput: html,
            modelUsed: "\(provider.name) (\(provider.model))",
            durationMs: elapsed
        )
    }

    // MARK: - 3. Pro Table Recognition (CSV / Excel TSV / Markdown)

    public func recognizeTable(image: CGImage, provider: AIProviderConfig) async throws -> StructuredAIResult {
        let start = CFAbsoluteTimeGetCurrent()
        guard let imgBase64 = AIProviderClient.encodeImageBase64JPEG(image) else {
            throw AIProviderError.imageEncodingFailed
        }

        let systemPrompt = """
        You are an expert table extraction engine. Extract the table in the screenshot accurately.
        Return ONLY valid JSON with this schema:
        {
          "rows": [
            ["Header1", "Header2"],
            ["Cell1", "Cell2"]
          ]
        }
        Preserve numbers, units, percentages, and empty cells accurately. No commentary outside JSON.
        """

        let raw = try await client.sendVisionRequest(
            provider: provider,
            systemPrompt: systemPrompt,
            messages: [AIMessageInput(role: "user", text: "Extract all rows and columns of the table in this image as JSON.", imageBase64JPEG: imgBase64)],
            temperature: 0.05
        )

        let rows = Self.parseTableRows(from: raw)
        let csv = Self.rowsToCSV(rows)
        let mdTable = Self.rowsToMarkdownTable(rows)
        let elapsed = Int((CFAbsoluteTimeGetCurrent() - start) * 1000)

        return StructuredAIResult(
            mode: .tableCSV,
            primaryOutput: csv.isEmpty ? raw : csv,
            secondaryOutput: mdTable,
            tableRows: rows,
            modelUsed: "\(provider.name) (\(provider.model))",
            durationMs: elapsed
        )
    }

    // MARK: - 4. Pro Formula Recognition (LaTeX)

    public func recognizeFormula(image: CGImage, provider: AIProviderConfig) async throws -> StructuredAIResult {
        let start = CFAbsoluteTimeGetCurrent()
        guard let imgBase64 = AIProviderClient.encodeImageBase64JPEG(image) else {
            throw AIProviderError.imageEncodingFailed
        }

        let systemPrompt = """
        You are a mathematical OCR engine (LaTeX formula recognizer).
        Recognize all math formulas in the screenshot with 100% typographic precision.
        Return ONLY valid JSON:
        {
          "latex": "pure LaTeX expression without outer $$ delimiters",
          "markdown": "$$...$$",
          "notes": "Brief plain-language explanation of the formula"
        }
        """

        let raw = try await client.sendVisionRequest(
            provider: provider,
            systemPrompt: systemPrompt,
            messages: [AIMessageInput(role: "user", text: "Recognize the mathematical formula(s) in this image into LaTeX.", imageBase64JPEG: imgBase64)],
            temperature: 0.05
        )

        let cleaned = Self.extractJSONObject(from: raw)
        var latex = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        var notes = ""
        if let data = cleaned.data(using: .utf8),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let l = json["latex"] as? String, !l.isEmpty { latex = l }
            if let n = json["notes"] as? String { notes = n }
        }

        let elapsed = Int((CFAbsoluteTimeGetCurrent() - start) * 1000)
        return StructuredAIResult(
            mode: .formulaLaTeX,
            primaryOutput: latex,
            secondaryOutput: notes,
            modelUsed: "\(provider.name) (\(provider.model))",
            durationMs: elapsed
        )
    }

    // MARK: - 5. Innovation: Ask Screenshot AI Copilot

    public func askCopilot(
        image: CGImage,
        history: [CopilotMessage],
        question: String,
        provider: AIProviderConfig
    ) async throws -> String {
        guard let imgBase64 = AIProviderClient.encodeImageBase64JPEG(image) else {
            throw AIProviderError.imageEncodingFailed
        }

        let systemPrompt = """
        You are Kacha Copilot, an intelligent visual assistant embedded inside a macOS screenshot tool.
        Answer the user's questions about the attached screenshot concisely and accurately in the same language the user asks in.
        Use clean Markdown formatting for code snippets, steps, and key takeaways.
        """

        var inputs: [AIMessageInput] = []
        if history.isEmpty {
            inputs.append(AIMessageInput(role: "user", text: question, imageBase64JPEG: imgBase64))
        } else {
            for (idx, msg) in history.enumerated() {
                inputs.append(AIMessageInput(
                    role: msg.role.rawValue,
                    text: msg.content,
                    imageBase64JPEG: idx == 0 ? imgBase64 : nil
                ))
            }
            inputs.append(AIMessageInput(role: "user", text: question))
        }

        return try await client.sendVisionRequest(
            provider: provider,
            systemPrompt: systemPrompt,
            messages: inputs,
            temperature: 0.35
        ).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Parsing & Formatting Helpers

    public static func extractJSONObject(from raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let start = trimmed.firstIndex(of: "{"), let end = trimmed.lastIndex(of: "}") {
            return String(trimmed[start...end])
        }
        return trimmed
    }

    public static func parseTableRows(from raw: String) -> [[String]] {
        let cleaned = extractJSONObject(from: raw)
        if let data = cleaned.data(using: .utf8),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let rows = json["rows"] as? [[Any]] {
            return rows.map { row in row.map { "\($0)" } }
        }
        return []
    }

    public static func rowsToCSV(_ rows: [[String]]) -> String {
        rows.map { row in
            row.map { cell in
                let needsQuotes = cell.contains(",") || cell.contains("\"") || cell.contains("\n")
                if needsQuotes {
                    return "\"\(cell.replacingOccurrences(of: "\"", with: "\"\""))\""
                }
                return cell
            }.joined(separator: ",")
        }.joined(separator: "\n")
    }

    public static func rowsToTSV(_ rows: [[String]]) -> String {
        rows.map { row in
            row.map { $0.replacingOccurrences(of: "\t", with: " ").replacingOccurrences(of: "\n", with: " ") }
                .joined(separator: "\t")
        }.joined(separator: "\n")
    }

    public static func rowsToMarkdownTable(_ rows: [[String]]) -> String {
        guard let header = rows.first, !header.isEmpty else { return "" }
        let colCount = rows.map(\.count).max() ?? header.count
        func padRow(_ r: [String]) -> [String] {
            var copy = r.map { $0.replacingOccurrences(of: "|", with: "\\|") }
            while copy.count < colCount { copy.append("") }
            return copy
        }
        let headerLine = "| " + padRow(header).joined(separator: " | ") + " |"
        let sepLine = "| " + Array(repeating: "---", count: colCount).joined(separator: " | ") + " |"
        let bodyLines = rows.dropFirst().map { "| " + padRow($0).joined(separator: " | ") + " |" }
        return ([headerLine, sepLine] + bodyLines).joined(separator: "\n")
    }

    public static func markdownToSimpleWordHTML(_ markdown: String) -> String {
        let escaped = markdown
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
        let paragraphs = escaped
            .components(separatedBy: "\n\n")
            .map { block -> String in
                let trimmed = block.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmed.hasPrefix("### ") { return "<h3>\(trimmed.dropFirst(4))</h3>" }
                if trimmed.hasPrefix("## ") { return "<h2>\(trimmed.dropFirst(3))</h2>" }
                if trimmed.hasPrefix("# ") { return "<h1>\(trimmed.dropFirst(2))</h1>" }
                return "<p>\(trimmed.replacingOccurrences(of: "\n", with: "<br/>"))</p>"
            }
            .joined(separator: "\n")
        return """
        <!DOCTYPE html>
        <html lang="zh-CN">
        <head><meta charset="utf-8"><style>body{font-family:-apple-system,PingFang SC,sans-serif;line-height:1.65;max-width:800px;margin:24px auto;color:#111;}</style></head>
        <body>\(paragraphs)</body>
        </html>
        """
    }
}
