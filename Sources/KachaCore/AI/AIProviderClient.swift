import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

public enum AIProviderError: Error, LocalizedError {
    case missingProvider
    case missingAPIKey(String)
    case invalidURL(String)
    case imageEncodingFailed
    case httpError(Int, String)
    case emptyResponse

    public var errorDescription: String? {
        switch self {
        case .missingProvider:
            return "未配置 AI 服务商，请打开「偏好设置 (⌘,) → AI 引擎」配置 API Key 或本地 Ollama。"
        case .missingAPIKey(let name):
            return "「\(name)」尚未填写 API Key。请在「偏好设置 (⌘,) → AI 引擎」中配置，或切换至本地 Ollama。"
        case .invalidURL(let raw):
            return "无效的 API 地址: \(raw)"
        case .imageEncodingFailed:
            return "无法编码截图用于 AI 分析"
        case .httpError(let code, let body):
            let short = String(body.prefix(240))
            return "AI 接口返回错误 (HTTP \(code)): \(short)"
        case .emptyResponse:
            return "AI 未返回有效内容"
        }
    }
}

public struct AIMessageInput {
    public let role: String // "system", "user", "assistant"
    public let text: String
    public let imageBase64JPEG: String?

    public init(role: String, text: String, imageBase64JPEG: String? = nil) {
        self.role = role
        self.text = text
        self.imageBase64JPEG = imageBase64JPEG
    }
}

/// BYOK Multimodal Vision-LLM Client supporting OpenAI-compatible, Gemini, Anthropic Claude, and local Ollama.
public final class AIProviderClient {
    public static let shared = AIProviderClient()

    public init() {}

    public func sendVisionRequest(
        provider: AIProviderConfig,
        systemPrompt: String,
        messages: [AIMessageInput],
        temperature: Double = 0.2
    ) async throws -> String {
        if provider.kind != .ollama && provider.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw AIProviderError.missingAPIKey(provider.name)
        }

        switch provider.kind {
        case .openAICompatible:
            return try await callOpenAICompatible(provider: provider, systemPrompt: systemPrompt, messages: messages, temperature: temperature)
        case .gemini:
            return try await callGemini(provider: provider, systemPrompt: systemPrompt, messages: messages, temperature: temperature)
        case .anthropic:
            return try await callAnthropic(provider: provider, systemPrompt: systemPrompt, messages: messages, temperature: temperature)
        case .ollama:
            return try await callOllama(provider: provider, systemPrompt: systemPrompt, messages: messages, temperature: temperature)
        }
    }

    public func testConnection(provider: AIProviderConfig) async throws -> String {
        let reply = try await sendVisionRequest(
            provider: provider,
            systemPrompt: "You are a connectivity test assistant.",
            messages: [AIMessageInput(role: "user", text: "Reply with exactly: OK")],
            temperature: 0.0
        )
        return reply.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Downscales overly huge screenshots (max 1920px edge) and encodes to high-clarity JPEG base64 to keep API calls snappy and low-cost.
    public static func encodeImageBase64JPEG(_ image: CGImage, maxEdge: Int = 1920, quality: CGFloat = 0.88) -> String? {
        let resized = resizeIfNeeded(image, maxEdge: maxEdge)
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else {
            return nil
        }
        let options: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: quality]
        CGImageDestinationAddImage(dest, resized, options as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return (data as Data).base64EncodedString()
    }

    private static func resizeIfNeeded(_ image: CGImage, maxEdge: Int) -> CGImage {
        let w = image.width, h = image.height
        let longest = max(w, h)
        guard longest > maxEdge else { return image }
        let scale = Double(maxEdge) / Double(longest)
        let nw = max(1, Int(round(Double(w) * scale)))
        let nh = max(1, Int(round(Double(h) * scale)))
        let space = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil, width: nw, height: nh, bitsPerComponent: 8, bytesPerRow: 0,
            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return image }
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: nw, height: nh))
        return ctx.makeImage() ?? image
    }

    // MARK: - OpenAI Compatible (/chat/completions)

    private func callOpenAICompatible(
        provider: AIProviderConfig,
        systemPrompt: String,
        messages: [AIMessageInput],
        temperature: Double
    ) async throws -> String {
        let base = provider.baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        let endpoint = base.hasSuffix("/chat/completions") ? base : "\(base)/chat/completions"
        guard let url = URL(string: endpoint) else { throw AIProviderError.invalidURL(endpoint) }

        var payloadMessages: [[String: Any]] = []
        if !systemPrompt.isEmpty {
            payloadMessages.append(["role": "system", "content": systemPrompt])
        }
        for m in messages {
            if let img = m.imageBase64JPEG {
                payloadMessages.append([
                    "role": m.role,
                    "content": [
                        ["type": "text", "text": m.text],
                        ["type": "image_url", "image_url": ["url": "data:image/jpeg;base64,\(img)"]]
                    ]
                ])
            } else {
                payloadMessages.append(["role": m.role, "content": m.text])
            }
        }

        let body: [String: Any] = [
            "model": provider.model,
            "temperature": temperature,
            "messages": payloadMessages
        ]

        var request = URLRequest(url: url, timeoutInterval: provider.timeoutSeconds)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(provider.apiKey.trimmingCharacters(in: .whitespacesAndNewlines))", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let data = try await performRequest(request)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let first = choices.first,
              let message = first["message"] as? [String: Any],
              let content = message["content"] as? String else {
            throw AIProviderError.emptyResponse
        }
        return content
    }

    // MARK: - Google Gemini Native API

    private func callGemini(
        provider: AIProviderConfig,
        systemPrompt: String,
        messages: [AIMessageInput],
        temperature: Double
    ) async throws -> String {
        let base = provider.baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        let apiKey = provider.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let endpoint = "\(base)/models/\(provider.model):generateContent?key=\(apiKey)"
        guard let url = URL(string: endpoint) else { throw AIProviderError.invalidURL(endpoint) }

        var contents: [[String: Any]] = []
        for m in messages {
            var parts: [[String: Any]] = [["text": m.text]]
            if let img = m.imageBase64JPEG {
                parts.append([
                    "inline_data": [
                        "mime_type": "image/jpeg",
                        "data": img
                    ]
                ])
            }
            contents.append([
                "role": m.role == "assistant" ? "model" : "user",
                "parts": parts
            ])
        }

        var body: [String: Any] = [
            "contents": contents,
            "generationConfig": ["temperature": temperature]
        ]
        if !systemPrompt.isEmpty {
            body["systemInstruction"] = ["parts": [["text": systemPrompt]]]
        }

        var request = URLRequest(url: url, timeoutInterval: provider.timeoutSeconds)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let data = try await performRequest(request)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let candidates = json["candidates"] as? [[String: Any]],
              let content = candidates.first?["content"] as? [String: Any],
              let parts = content["parts"] as? [[String: Any]] else {
            throw AIProviderError.emptyResponse
        }
        let joined = parts.compactMap { $0["text"] as? String }.joined(separator: "\n")
        guard !joined.isEmpty else { throw AIProviderError.emptyResponse }
        return joined
    }

    // MARK: - Anthropic Claude Native API

    private func callAnthropic(
        provider: AIProviderConfig,
        systemPrompt: String,
        messages: [AIMessageInput],
        temperature: Double
    ) async throws -> String {
        let base = provider.baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        let endpoint = base.hasSuffix("/messages") ? base : "\(base)/messages"
        guard let url = URL(string: endpoint) else { throw AIProviderError.invalidURL(endpoint) }

        var payloadMessages: [[String: Any]] = []
        for m in messages {
            if let img = m.imageBase64JPEG {
                payloadMessages.append([
                    "role": m.role,
                    "content": [
                        [
                            "type": "image",
                            "source": [
                                "type": "base64",
                                "media_type": "image/jpeg",
                                "data": img
                            ]
                        ],
                        ["type": "text", "text": m.text]
                    ]
                ])
            } else {
                payloadMessages.append(["role": m.role, "content": m.text])
            }
        }

        var body: [String: Any] = [
            "model": provider.model,
            "max_tokens": 4096,
            "temperature": temperature,
            "messages": payloadMessages
        ]
        if !systemPrompt.isEmpty {
            body["system"] = systemPrompt
        }

        var request = URLRequest(url: url, timeoutInterval: provider.timeoutSeconds)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(provider.apiKey.trimmingCharacters(in: .whitespacesAndNewlines), forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let data = try await performRequest(request)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let content = json["content"] as? [[String: Any]] else {
            throw AIProviderError.emptyResponse
        }
        let text = content.compactMap { $0["text"] as? String }.joined(separator: "\n")
        guard !text.isEmpty else { throw AIProviderError.emptyResponse }
        return text
    }

    // MARK: - Local Ollama Vision API

    private func callOllama(
        provider: AIProviderConfig,
        systemPrompt: String,
        messages: [AIMessageInput],
        temperature: Double
    ) async throws -> String {
        let base = provider.baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        let endpoint = base.hasSuffix("/api/chat") ? base : "\(base)/api/chat"
        guard let url = URL(string: endpoint) else { throw AIProviderError.invalidURL(endpoint) }

        var payloadMessages: [[String: Any]] = []
        if !systemPrompt.isEmpty {
            payloadMessages.append(["role": "system", "content": systemPrompt])
        }
        for m in messages {
            var entry: [String: Any] = ["role": m.role, "content": m.text]
            if let img = m.imageBase64JPEG {
                entry["images"] = [img]
            }
            payloadMessages.append(entry)
        }

        let body: [String: Any] = [
            "model": provider.model,
            "stream": false,
            "options": ["temperature": temperature],
            "messages": payloadMessages
        ]

        var request = URLRequest(url: url, timeoutInterval: max(90, provider.timeoutSeconds))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let data = try await performRequest(request)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let msg = json["message"] as? [String: Any],
              let text = msg["content"] as? String else {
            throw AIProviderError.emptyResponse
        }
        return text
    }

    private func performRequest(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw AIProviderError.emptyResponse
        }
        guard (200...299).contains(http.statusCode) else {
            let body = String(data: data, encoding: .utf8) ?? ""
            throw AIProviderError.httpError(http.statusCode, body)
        }
        return data
    }
}
