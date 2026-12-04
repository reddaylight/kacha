import Foundation
import CoreGraphics
import CoreVideo
import Vision

public enum VisionOCRError: Error, LocalizedError {
    case emptyImage
    case requestFailed(String)

    public var errorDescription: String? {
        switch self {
        case .emptyImage: return "图像无效或尺寸为空"
        case .requestFailed(let msg): return "OCR 识别失败: \(msg)"
        }
    }
}

public final class VisionOCREngine {
    public static let shared = VisionOCREngine()

    public init() {}

    /// Performs offline high-accuracy OCR + QR/Industrial Barcode detection using Apple Vision.
    public func recognize(
        image: CGImage,
        languages: [String] = ["zh-Hans", "zh-Hant", "en-US", "ja-JP", "ko-KR"],
        detectBarcodes: Bool = true
    ) async throws -> OCRResult {
        guard image.width > 0 && image.height > 0 else {
            throw VisionOCRError.emptyImage
        }

        let start = CFAbsoluteTimeGetCurrent()

        return try await Task.detached(priority: .userInitiated) {
            func makeRequests() -> (VNRecognizeTextRequest, VNDetectBarcodesRequest, [VNRequest]) {
                var reqs: [VNRequest] = []
                let textReq = VNRecognizeTextRequest()
                textReq.recognitionLevel = .accurate
                textReq.usesLanguageCorrection = true
                textReq.automaticallyDetectsLanguage = true
                if !languages.isEmpty {
                    textReq.recognitionLanguages = languages
                }
                reqs.append(textReq)

                let barcodeReq = VNDetectBarcodesRequest()
                if detectBarcodes {
                    reqs.append(barcodeReq)
                }
                return (textReq, barcodeReq, reqs)
            }

            var (textRequest, barcodeRequest, requests) = makeRequests()
            do {
                let handler = VNImageRequestHandler(cgImage: image, options: [:])
                try handler.perform(requests)
            } catch {
                guard let pixelBuffer = Self.makeCPUPixelBuffer(from: image) else {
                    throw error
                }
                (textRequest, barcodeRequest, requests) = makeRequests()
                let fallbackHandler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, options: [:])
                try fallbackHandler.perform(requests)
            }

            let textObs = textRequest.results ?? []
            var blocks: [OCRTextBlock] = textObs.compactMap { obs in
                guard let candidate = obs.topCandidates(1).first else { return nil }
                // Convert Vision bottom-left normalized coords -> top-left normalized coords
                let vb = obs.boundingBox
                let topLeftBox = CGRect(
                    x: vb.origin.x,
                    y: max(0, 1.0 - vb.origin.y - vb.size.height),
                    width: vb.size.width,
                    height: vb.size.height
                )
                return OCRTextBlock(
                    text: candidate.string,
                    boundingBox: topLeftBox,
                    confidence: candidate.confidence
                )
            }

            // Sort in natural reading order: top-to-bottom, grouping lines within half-height tolerance
            blocks.sort { a, b in
                let ay = a.boundingBox.y
                let by = b.boundingBox.y
                let lineTolerance = min(a.boundingBox.height, b.boundingBox.height) * 0.55
                if abs(ay - by) <= max(0.008, lineTolerance) {
                    return a.boundingBox.x < b.boundingBox.x
                }
                return ay < by
            }

            var barcodes: [BarcodeDetection] = []
            if detectBarcodes, let barcodeObs = barcodeRequest.results {
                barcodes = barcodeObs.compactMap { obs in
                    guard let payload = obs.payloadStringValue, !payload.isEmpty else { return nil }
                    let vb = obs.boundingBox
                    let topLeftBox = CGRect(
                        x: vb.origin.x,
                        y: max(0, 1.0 - vb.origin.y - vb.size.height),
                        width: vb.size.width,
                        height: vb.size.height
                    )
                    return BarcodeDetection(
                        payload: payload,
                        symbology: obs.symbology.rawValue.replacingOccurrences(of: "VNBarcodeSymbology", with: ""),
                        boundingBox: topLeftBox
                    )
                }
            }

            let fullText = Self.assembleReadableText(from: blocks)
            let elapsedMs = Int((CFAbsoluteTimeGetCurrent() - start) * 1000)
            return OCRResult(
                fullText: fullText,
                blocks: blocks,
                barcodes: barcodes,
                durationMs: elapsedMs
            )
        }.value
    }

    private static func makeCPUPixelBuffer(from image: CGImage) -> CVPixelBuffer? {
        let width = image.width
        let height = image.height
        var pixelBuffer: CVPixelBuffer?
        let attrs: [CFString: Any] = [
            kCVPixelBufferCGImageCompatibilityKey: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey: true
        ]
        let status = CVPixelBufferCreate(
            kCFAllocatorDefault,
            width,
            height,
            kCVPixelFormatType_32BGRA,
            attrs as CFDictionary,
            &pixelBuffer
        )
        guard status == kCVReturnSuccess, let buffer = pixelBuffer else { return nil }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let baseAddr = CVPixelBufferGetBaseAddress(buffer) else { return nil }
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        guard let ctx = CGContext(
            data: baseAddr,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else { return nil }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return buffer
    }

    private static func assembleReadableText(from blocks: [OCRTextBlock]) -> String {
        guard !blocks.isEmpty else { return "" }
        var lines: [[OCRTextBlock]] = []
        for block in blocks {
            if var lastLine = lines.last, let ref = lastLine.first {
                let tol = max(0.008, min(ref.boundingBox.height, block.boundingBox.height) * 0.6)
                if abs(block.boundingBox.y - ref.boundingBox.y) <= tol {
                    lastLine.append(block)
                    lines[lines.count - 1] = lastLine
                    continue
                }
            }
            lines.append([block])
        }

        return lines
            .map { line in
                line.sorted { $0.boundingBox.x < $1.boundingBox.x }
                    .map(\.text)
                    .joined(separator: " ")
            }
            .joined(separator: "\n")
    }

    /// Samples the border ring around a normalized top-left text box to estimate background color and high-contrast text color
    /// for seamless PixPin Pro-style in-place translation replacement.
    public static func sampleColorsForTextBox(
        in image: CGImage,
        normalizedBox: CGRect
    ) -> (background: RGBAColor, foreground: RGBAColor) {
        let w = image.width
        let h = image.height
        guard w > 4, h > 4 else { return (.white, .black) }

        let pxRect = CGRect(
            x: max(0, Int(normalizedBox.origin.x * CGFloat(w))),
            y: max(0, Int(normalizedBox.origin.y * CGFloat(h))),
            width: max(2, Int(normalizedBox.width * CGFloat(w))),
            height: max(2, Int(normalizedBox.height * CGFloat(h)))
        )

        let pad = 3
        let sampleX = max(0, Int(pxRect.minX) - pad)
        let sampleY = max(0, Int(pxRect.minY) - pad)
        let sampleMaxX = min(w - 1, Int(pxRect.maxX) + pad)
        let sampleMaxY = min(h - 1, Int(pxRect.maxY) + pad)
        let sw = max(1, sampleMaxX - sampleX + 1)
        let sh = max(1, sampleMaxY - sampleY + 1)

        var rgba = [UInt8](repeating: 0, count: sw * sh * 4)
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &rgba,
            width: sw,
            height: sh,
            bitsPerComponent: 8,
            bytesPerRow: sw * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return (.white, .black)
        }

        // CoreGraphics draw origin is bottom-left; flip vertically to index top-left
        let cropRect = CGRect(x: sampleX, y: sampleY, width: sw, height: sh)
        guard let cropped = image.cropping(to: cropRect) else {
            return (.white, .black)
        }
        ctx.draw(cropped, in: CGRect(x: 0, y: 0, width: sw, height: sh))

        // Collect border pixels (1-2px perimeter of sampled box) as background
        var sumR = 0.0, sumG = 0.0, sumB = 0.0, count = 0.0
        for y in 0..<sh {
            for x in 0..<sw {
                let isBorder = x <= 1 || y <= 1 || x >= sw - 2 || y >= sh - 2
                if isBorder {
                    let idx = (y * sw + x) * 4
                    sumR += Double(rgba[idx])
                    sumG += Double(rgba[idx + 1])
                    sumB += Double(rgba[idx + 2])
                    count += 1
                }
            }
        }
        guard count > 0 else { return (.white, .black) }

        let bgR = (sumR / count) / 255.0
        let bgG = (sumG / count) / 255.0
        let bgB = (sumB / count) / 255.0
        let bg = RGBAColor(r: bgR, g: bgG, b: bgB, a: 1.0)

        // Perceived luminance (WCAG)
        let luminance = 0.2126 * bgR + 0.7152 * bgG + 0.0722 * bgB
        let fg: RGBAColor = luminance > 0.52
            ? RGBAColor(r: 0.09, g: 0.09, b: 0.11, a: 1.0)
            : RGBAColor(r: 0.96, g: 0.97, b: 0.98, a: 1.0)
        return (bg, fg)
    }
}
