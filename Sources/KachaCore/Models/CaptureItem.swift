import Foundation

public struct CaptureHistoryItem: Identifiable, Codable, Equatable {
    public var id: UUID
    public var createdAt: Date
    public var imageFileName: String
    public var width: Int
    public var height: Int
    public var ocrText: String
    public var sourceApp: String
    public var tags: [String]
    public var annotations: [AnnotationItem]

    public init(
        id: UUID = UUID(),
        createdAt: Date = Date(),
        imageFileName: String,
        width: Int,
        height: Int,
        ocrText: String = "",
        sourceApp: String = "",
        tags: [String] = [],
        annotations: [AnnotationItem] = []
    ) {
        self.id = id
        self.createdAt = createdAt
        self.imageFileName = imageFileName
        self.width = width
        self.height = height
        self.ocrText = ocrText
        self.sourceApp = sourceApp
        self.tags = tags
        self.annotations = annotations
    }
}
