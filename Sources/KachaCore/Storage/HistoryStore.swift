import Foundation
import CoreGraphics
import ImageIO

public final class HistoryStore: ObservableObject {
    public static let shared = HistoryStore()

    @Published public private(set) var items: [CaptureHistoryItem] = []

    private let baseDirectory: URL
    private let indexURL: URL

    public init(baseDirectory: URL = KachaConfig.appSupportDirectory.appendingPathComponent("history", isDirectory: true)) {
        self.baseDirectory = baseDirectory
        self.indexURL = baseDirectory.appendingPathComponent("index.json")
        try? FileManager.default.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
        load()
    }

    public func load() {
        guard let data = try? Data(contentsOf: indexURL),
              let decoded = try? JSONDecoder().decode([CaptureHistoryItem].self, from: data) else {
            items = []
            return
        }
        items = decoded.sorted { $0.createdAt > $1.createdAt }
    }

    @discardableResult
    public func saveCapture(
        image: CGImage,
        annotations: [AnnotationItem] = [],
        ocrText: String = "",
        sourceApp: String = ""
    ) -> CaptureHistoryItem? {
        let id = UUID()
        let fileName = "\(id.uuidString).png"
        let fileURL = baseDirectory.appendingPathComponent(fileName)

        guard let pngData = try? ExportService.encode(image: image, format: .png) else { return nil }
        do {
            try FileManager.default.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
            try pngData.write(to: fileURL, options: .atomic)
        } catch {
            return nil
        }

        let item = CaptureHistoryItem(
            id: id,
            createdAt: Date(),
            imageFileName: fileName,
            width: image.width,
            height: image.height,
            ocrText: ocrText,
            sourceApp: sourceApp,
            annotations: annotations
        )

        DispatchQueue.main.async {
            self.items.insert(item, at: 0)
            let maxCount = max(20, ConfigStore.shared.config.maxHistoryItems)
            if self.items.count > maxCount {
                let dropped = self.items.suffix(from: maxCount)
                for old in dropped {
                    try? FileManager.default.removeItem(at: self.imageURL(for: old))
                }
                self.items = Array(self.items.prefix(maxCount))
            }
            self.persistIndex()
        }

        // Background offline OCR indexing for instant history text search!
        if ocrText.isEmpty {
            Task.detached(priority: .utility) { [weak self] in
                guard let self else { return }
                if let result = try? await VisionOCREngine.shared.recognize(
                    image: image,
                    languages: ConfigStore.shared.config.ocrLanguages,
                    detectBarcodes: false
                ), !result.fullText.isEmpty {
                    await MainActor.run {
                        if let idx = self.items.firstIndex(where: { $0.id == id }) {
                            self.items[idx].ocrText = result.fullText
                            self.persistIndex()
                        }
                    }
                }
            }
        }

        return item
    }

    public func imageURL(for item: CaptureHistoryItem) -> URL {
        baseDirectory.appendingPathComponent(item.imageFileName)
    }

    public func loadImage(for item: CaptureHistoryItem) -> CGImage? {
        let url = imageURL(for: item)
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(src, 0, nil)
    }

    public func delete(id: UUID) {
        if let item = items.first(where: { $0.id == id }) {
            try? FileManager.default.removeItem(at: imageURL(for: item))
        }
        items.removeAll { $0.id == id }
        persistIndex()
    }

    public func clearAll() {
        for item in items {
            try? FileManager.default.removeItem(at: imageURL(for: item))
        }
        items.removeAll()
        persistIndex()
    }

    public func filtered(query: String) -> [CaptureHistoryItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return items }
        return items.filter {
            $0.ocrText.lowercased().contains(q)
                || $0.sourceApp.lowercased().contains(q)
                || $0.tags.contains(where: { $0.lowercased().contains(q) })
        }
    }

    private func persistIndex() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted]
        if let data = try? encoder.encode(items) {
            try? data.write(to: indexURL, options: .atomic)
        }
    }
}
