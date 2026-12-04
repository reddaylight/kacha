import Foundation
import CoreGraphics
import AppKit
import ImageIO
import UniformTypeIdentifiers

public enum ExportError: Error, LocalizedError {
    case encodingFailed(String)

    public var errorDescription: String? {
        switch self {
        case .encodingFailed(let fmt): return "无法导出为 \(fmt) 格式"
        }
    }
}

public enum ExportService {
    /// Encodes a CGImage into PNG, JPEG, WebP, or high-DPI PDF data.
    public static func encode(
        image: CGImage,
        format: ExportImageFormat,
        jpegQuality: CGFloat = 0.92
    ) throws -> Data {
        switch format {
        case .png:
            return try encodeImageIO(image, utType: .png, options: [:])
        case .jpeg:
            return try encodeImageIO(image, utType: .jpeg, options: [kCGImageDestinationLossyCompressionQuality: jpegQuality])
        case .webp:
            // macOS 14+ ImageIO supports WebP natively; fallback gracefully if needed
            if let data = try? encodeImageIO(image, utType: .webP, options: [kCGImageDestinationLossyCompressionQuality: 0.9]) {
                return data
            }
            return try encodeImageIO(image, utType: .png, options: [:])
        case .pdf:
            return try encodePDF(image)
        }
    }

    private static func encodeImageIO(
        _ image: CGImage,
        utType: UTType,
        options: [CFString: Any]
    ) throws -> Data {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, utType.identifier as CFString, 1, nil) else {
            throw ExportError.encodingFailed(utType.identifier)
        }
        CGImageDestinationAddImage(dest, image, options as CFDictionary)
        guard CGImageDestinationFinalize(dest) else {
            throw ExportError.encodingFailed(utType.identifier)
        }
        return data as Data
    }

    /// PixPin Pro Feature: Lossless high-DPI single-page PDF export matching exact image dimensions.
    public static func encodePDF(_ image: CGImage) throws -> Data {
        let data = NSMutableData()
        // Map 2x Retina pixels cleanly to logical points (72 DPI)
        var mediaBox = CGRect(x: 0, y: 0, width: Double(image.width) / 2.0, height: Double(image.height) / 2.0)
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let pdfCtx = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
            throw ExportError.encodingFailed("PDF")
        }
        pdfCtx.beginPDFPage(nil)
        pdfCtx.draw(image, in: mediaBox)
        pdfCtx.endPDFPage()
        pdfCtx.closePDF()
        return data as Data
    }

    /// Native ImageIO animated GIF / WebP / APNG encoder (zero external dependencies!).
    public static func encodeAnimatedSequence(
        frames: [CGImage],
        fps: Double,
        format: RecordingExportFormat
    ) throws -> Data {
        guard !frames.isEmpty else { throw ExportError.encodingFailed(format.rawValue) }
        let frameDelay = max(0.02, 1.0 / max(1.0, fps))
        let data = NSMutableData()

        let utType: UTType
        let containerProps: [CFString: Any]
        let frameProps: [CFString: Any]

        switch format {
        case .gif:
            utType = .gif
            containerProps = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]]
            frameProps = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFUnclampedDelayTime: frameDelay]]
        case .webp:
            utType = .webP
            containerProps = [kCGImagePropertyWebPDictionary: [kCGImagePropertyWebPLoopCount: 0]]
            frameProps = [
                kCGImagePropertyWebPDictionary: [kCGImagePropertyWebPUnclampedDelayTime: frameDelay],
                kCGImageDestinationLossyCompressionQuality: 0.85
            ]
        case .apng:
            utType = .png
            containerProps = [kCGImagePropertyPNGDictionary: [kCGImagePropertyAPNGLoopCount: 0]]
            frameProps = [kCGImagePropertyPNGDictionary: [kCGImagePropertyAPNGUnclampedDelayTime: frameDelay]]
        case .mp4:
            throw ExportError.encodingFailed("Use AVFoundation/ffmpeg for MP4")
        }

        guard let dest = CGImageDestinationCreateWithData(data, utType.identifier as CFString, frames.count, nil) else {
            throw ExportError.encodingFailed(format.rawValue)
        }
        CGImageDestinationSetProperties(dest, containerProps as CFDictionary)
        for frame in frames {
            CGImageDestinationAddImage(dest, frame, frameProps as CFDictionary)
        }
        guard CGImageDestinationFinalize(dest) else {
            throw ExportError.encodingFailed(format.rawValue)
        }
        return data as Data
    }

    @discardableResult
    public static func saveToDefaultDirectory(
        image: CGImage,
        format: ExportImageFormat = ConfigStore.shared.config.defaultExportFormat,
        directory: String = ConfigStore.shared.config.autoSaveDirectory
    ) throws -> URL {
        let dirURL = URL(fileURLWithPath: (directory as NSString).expandingTildeInPath, isDirectory: true)
        try FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let fileName = "Kacha_\(formatter.string(from: Date())).\(format.fileExtension)"
        let fileURL = dirURL.appendingPathComponent(fileName)
        let data = try encode(image: image, format: format)
        try data.write(to: fileURL, options: .atomic)
        return fileURL
    }

    public static func copyImageToPasteboard(_ image: CGImage) {
        let pb = NSPasteboard.general
        pb.clearContents()
        let nsImg = NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
        if let pngData = try? encode(image: image, format: .png) {
            pb.setData(pngData, forType: .png)
        }
        pb.writeObjects([nsImg])
    }

    public static func copyTextToPasteboard(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
    }

    public static func readImageFromPasteboard() -> CGImage? {
        let pb = NSPasteboard.general
        if let nsImg = NSImage(pasteboard: pb) {
            var rect = CGRect(origin: .zero, size: nsImg.size)
            return nsImg.cgImage(forProposedRect: &rect, context: nil, hints: nil)
        }
        return nil
    }
}
