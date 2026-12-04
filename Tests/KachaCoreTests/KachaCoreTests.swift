import XCTest
import CoreGraphics
import AppKit
@testable import KachaCore

final class KachaCoreTests: XCTestCase {

    // MARK: - Helpers

    private func makeTestImage(width: Int, height: Int, draw: (CGContext) -> Void) -> CGImage {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        draw(ctx)
        return ctx.makeImage()!
    }

    // MARK: - 1. Color Inspector (OKLCH / Tailwind / HEX)

    func testColorInspectorConversionsAndTailwindMatching() {
        let indigo = InspectedColor(r: 99, g: 102, b: 241) // #6366F1 == Tailwind indigo-500
        XCTAssertEqual(indigo.hex, "#6366F1")
        XCTAssertEqual(indigo.rgb, "rgb(99, 102, 241)")
        XCTAssertEqual(indigo.tailwindToken, "indigo-500")
        XCTAssertTrue(indigo.oklch.hasPrefix("oklch("))
        XCTAssertTrue(indigo.swiftUI.hasPrefix("Color(red:"))

        let img = makeTestImage(width: 20, height: 20) { ctx in
            ctx.setFillColor(CGColor(srgbRed: 99.0 / 255.0, green: 102.0 / 255.0, blue: 241.0 / 255.0, alpha: 1.0))
            ctx.fill(CGRect(x: 0, y: 0, width: 20, height: 20))
        }
        let sampled = ColorInspector.samplePixel(in: img, x: 10, y: 10)
        XCTAssertNotNil(sampled)
        XCTAssertEqual(sampled?.tailwindToken, "indigo-500")
    }

    // MARK: - 2. Privacy Auto-Redactor

    func testPrivacyRedactorDetectsSecretsAndValidatesLuhn() {
        let blocks = [
            OCRTextBlock(text: "OPENAI_API_KEY=sk-proj-abc1234567890XYZ987654", boundingBox: CGRect(x: 0.05, y: 0.1, width: 0.8, height: 0.05), confidence: 0.99),
            OCRTextBlock(text: "Contact alice.dev@example.com or 13812345678", boundingBox: CGRect(x: 0.05, y: 0.2, width: 0.8, height: 0.05), confidence: 0.99),
            OCRTextBlock(text: "Server IP: 192.168.10.42 localhost: 127.0.0.1", boundingBox: CGRect(x: 0.05, y: 0.3, width: 0.8, height: 0.05), confidence: 0.99),
            OCRTextBlock(text: "Card: 4532 0151 1283 0366 NotCard: 1234567890123456", boundingBox: CGRect(x: 0.05, y: 0.4, width: 0.8, height: 0.05), confidence: 0.99),
            OCRTextBlock(text: "Token: eyJhbGciOiJIUzI1NiJ9.eyJ1c2VyIjoiYWRtaW4ifQ.SflKxwRJSMeKKF2QT4fwpMeJf36POk6yJV_adQssw5c", boundingBox: CGRect(x: 0.05, y: 0.5, width: 0.9, height: 0.05), confidence: 0.99)
        ]

        let matches = PrivacyRedactor.shared.detectSensitiveRegions(
            from: blocks,
            imageSize: CGSize(width: 1000, height: 1000),
            config: PrivacyConfig()
        )

        let categories = Set(matches.map(\.category))
        XCTAssertTrue(categories.contains(.apiKey))
        XCTAssertTrue(categories.contains(.email))
        XCTAssertTrue(categories.contains(.phone))
        XCTAssertTrue(categories.contains(.ipAddress))
        XCTAssertTrue(categories.contains(.bankCard))
        XCTAssertTrue(categories.contains(.jwt))

        // Verify loopback 127.0.0.1 was NOT flagged
        XCTAssertFalse(matches.contains(where: { $0.matchedText == "127.0.0.1" }))
        // Verify invalid Luhn number was NOT flagged
        XCTAssertFalse(matches.contains(where: { $0.matchedText == "1234567890123456" }))

        let annotations = PrivacyRedactor.shared.makeAnnotations(from: matches, style: .mosaic)
        XCTAssertEqual(annotations.count, matches.count)
        XCTAssertTrue(annotations.allSatisfy { $0.kind == .mosaic })
    }

    // MARK: - 3. Smart Eraser Engine (Content-Aware Background Reconstruction)

    func testSmartEraserReconstructsSolidBackgroundCleanly() {
        // Light blue background (180, 210, 240) with a dark black obstacle rectangle in the center
        let bgR: CGFloat = 180.0 / 255.0
        let bgG: CGFloat = 210.0 / 255.0
        let bgB: CGFloat = 240.0 / 255.0

        let src = makeTestImage(width: 120, height: 120) { ctx in
            ctx.setFillColor(CGColor(srgbRed: bgR, green: bgG, blue: bgB, alpha: 1.0))
            ctx.fill(CGRect(x: 0, y: 0, width: 120, height: 120))
            ctx.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1.0))
            ctx.fill(CGRect(x: 48, y: 48, width: 24, height: 24))
        }

        let before = ColorInspector.samplePixel(in: src, x: 60, y: 60)!
        XCTAssertLessThan(before.r, 15)

        let erased = SmartEraserEngine.shared.eraseRect(in: src, rect: CGRect(x: 46, y: 46, width: 28, height: 28))
        let after = ColorInspector.samplePixel(in: erased, x: 60, y: 60)!

        XCTAssertLessThan(abs(after.r - 180), 8, "Reconstructed R channel should closely match surrounding background")
        XCTAssertLessThan(abs(after.g - 210), 8, "Reconstructed G channel should closely match surrounding background")
        XCTAssertLessThan(abs(after.b - 240), 8, "Reconstructed B channel should closely match surrounding background")
    }

    // MARK: - 4. Long Screenshot Stitcher (Vertical Scrolling with Sticky Header)

    func testLongScreenshotStitcherStitchesOverlappingFrames() {
        // Build a synthetic tall document (240 x 600) with distinct colorful horizontal bands
        let fullDoc = makeTestImage(width: 240, height: 600) { ctx in
            ctx.setFillColor(CGColor(red: 0.97, green: 0.97, blue: 0.98, alpha: 1))
            ctx.fill(CGRect(x: 0, y: 0, width: 240, height: 600))
            for i in 0..<20 {
                let y = CGFloat(i * 30)
                let r = CGFloat((i * 47) % 200 + 30) / 255.0
                let g = CGFloat((i * 89) % 200 + 30) / 255.0
                let b = CGFloat((i * 131) % 200 + 30) / 255.0
                ctx.setFillColor(CGColor(red: r, green: g, blue: b, alpha: 1))
                ctx.fill(CGRect(x: 16 + CGFloat((i * 19) % 60), y: y + 4, width: 120, height: 18))
            }
        }

        // Slice 3 overlapping vertical scroll frames (viewport height = 300, scroll step = 120px)
        let f1 = fullDoc.cropping(to: CGRect(x: 0, y: 0, width: 240, height: 300))!
        let f2 = fullDoc.cropping(to: CGRect(x: 0, y: 120, width: 240, height: 300))!
        let f3 = fullDoc.cropping(to: CGRect(x: 0, y: 240, width: 240, height: 300))!

        let stitcher = LongScreenshotStitcher(direction: .vertical)
        let s1 = stitcher.addFrame(f1)
        let s2 = stitcher.addFrame(f2)
        let s3 = stitcher.addFrame(f3)

        XCTAssertTrue(s1.didAppend)
        XCTAssertTrue(s2.didAppend)
        XCTAssertTrue(s3.didAppend)
        XCTAssertEqual(stitcher.frameCount, 3)

        let stitched = stitcher.currentImage()!
        // Expected total height is 300 + 120 + 120 = 540 (within +/- 4px tolerance)
        XCTAssertLessThanOrEqual(abs(stitched.height - 540), 4, "Stitched height \(stitched.height) should be ~540")
    }

    // MARK: - 5. Vision Offline OCR Engine

    func testVisionOCRExtractsRenderedText() async throws {
        let img = makeTestImage(width: 600, height: 160) { ctx in
            ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
            ctx.fill(CGRect(x: 0, y: 0, width: 600, height: 160))
            ctx.translateBy(x: 0, y: 160)
            ctx.scaleBy(x: 1, y: -1)
            let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: true)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = nsCtx
            let str = "Kacha Open Source 2026" as NSString
            str.draw(at: CGPoint(x: 32, y: 50), withAttributes: [
                .font: NSFont.systemFont(ofSize: 40, weight: .bold),
                .foregroundColor: NSColor.black
            ])
            NSGraphicsContext.restoreGraphicsState()
        }

        let res = try await VisionOCREngine.shared.recognize(image: img, languages: ["en-US"], detectBarcodes: false)
        XCTAssertFalse(res.blocks.isEmpty)
        XCTAssertTrue(res.fullText.lowercased().contains("kacha"), "Expected OCR to contain 'kacha', got: \(res.fullText)")
        XCTAssertTrue(res.fullText.contains("2026"))
    }

    // MARK: - 6. ImageRenderer (Annotations, Beautify, In-Place Translation, Visual Diff) & ExportService (PNG/PDF/GIF/WebP)

    func testRendererBeautifyDiffAndExports() throws {
        let imgA = makeTestImage(width: 200, height: 120) { ctx in
            ctx.setFillColor(CGColor(red: 0.2, green: 0.4, blue: 0.8, alpha: 1))
            ctx.fill(CGRect(x: 0, y: 0, width: 200, height: 120))
        }
        let imgB = makeTestImage(width: 200, height: 120) { ctx in
            ctx.setFillColor(CGColor(red: 0.2, green: 0.4, blue: 0.8, alpha: 1))
            ctx.fill(CGRect(x: 0, y: 0, width: 200, height: 120))
            ctx.setFillColor(CGColor(red: 0.9, green: 0.2, blue: 0.2, alpha: 1))
            ctx.fill(CGRect(x: 80, y: 30, width: 60, height: 60))
        }

        // Annotations
        let items: [AnnotationItem] = [
            AnnotationItem(kind: .rectangle, rect: CGRect(x: 10, y: 10, width: 80, height: 40), color: .red),
            AnnotationItem(kind: .arrow, startPoint: CGPoint(x: 20, y: 20), endPoint: CGPoint(x: 160, y: 100), color: .yellow),
            AnnotationItem(kind: .stepNumber, startPoint: CGPoint(x: 40, y: 40), color: .blue, stepNumber: 1),
            AnnotationItem(kind: .mosaic, rect: CGRect(x: 100, y: 20, width: 50, height: 50))
        ]
        let annotated = ImageRenderer.renderAnnotated(base: imgA, annotations: items)
        XCTAssertEqual(annotated.width, 200)
        XCTAssertEqual(annotated.height, 120)

        // Beautify
        var style = BeautifyStyle.presets[0]
        style.windowChrome = .macOSDark
        style.aspectRatio = .ratio16x9
        let beautified = ImageRenderer.renderBeautified(image: imgA, style: style)
        XCTAssertGreaterThan(beautified.width, imgA.width)
        XCTAssertGreaterThan(beautified.height, imgA.height)
        XCTAssertEqual(Double(beautified.width) / Double(beautified.height), 16.0 / 9.0, accuracy: 0.05)

        // In-place translation render
        let trans = TranslationResult(
            targetLanguage: "简体中文",
            fullOriginal: "Hello",
            fullTranslated: "你好世界",
            blocks: [TranslatedTextBlock(originalText: "Hello", translatedText: "你好世界", boundingBox: CGRect(x: 0.1, y: 0.2, width: 0.6, height: 0.3))]
        )
        let inPlace = ImageRenderer.renderInPlaceTranslation(base: imgA, translation: trans)
        XCTAssertEqual(inPlace.width, 200)

        // Visual Diff
        let diffHeat = ImageRenderer.renderVisualDiff(imageA: imgA, imageB: imgB, mode: .pixelHeatmap)
        let changedPx = ColorInspector.samplePixel(in: diffHeat, x: 110, y: 60)!
        XCTAssertGreaterThan(changedPx.r, 150, "Changed region should be highlighted in bright magenta/red")

        // Exports: PNG, JPEG, PDF, Animated GIF
        let png = try ExportService.encode(image: annotated, format: .png)
        XCTAssertGreaterThan(png.count, 100)

        let pdf = try ExportService.encode(image: annotated, format: .pdf)
        XCTAssertTrue(String(data: pdf.prefix(5), encoding: .ascii) == "%PDF-")

        let gif = try ExportService.encodeAnimatedSequence(frames: [imgA, imgB], fps: 10, format: .gif)
        XCTAssertTrue(String(data: gif.prefix(6), encoding: .ascii)?.hasPrefix("GIF8") == true)
    }

    // MARK: - 7. Pro AI Response Parsing & Config Sync

    func testProAIParsersAndConfigSyncRoundTrip() async throws {
        let rawTable = """
        ```json
        {"rows": [["Model", "Score, Avg"], ["Kacha", "99.5"]]}
        ```
        """
        let rows = ProAIServices.parseTableRows(from: rawTable)
        XCTAssertEqual(rows.count, 2)
        XCTAssertEqual(ProAIServices.rowsToCSV(rows), "Model,\"Score, Avg\"\nKacha,99.5")
        XCTAssertTrue(ProAIServices.rowsToMarkdownTable(rows).contains("| Kacha | 99.5 |"))

        // Config sync round-trip (verifies API key stripping on push + local key preservation on pull)
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("kacha-sync-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tempDir) }

        var localCfg = KachaConfig()
        localCfg.providers[0].apiKey = "sk-local-super-secret"
        localCfg.targetTranslationLanguage = "日本語"
        localCfg.sync.mode = .localFolder
        localCfg.sync.folderPath = tempDir.path

        try await ConfigSyncEngine.shared.pushConfig(localCfg, includeSecrets: false)

        // Inspect raw synced JSON on disk -> API key must be stripped!
        let syncedRaw = try String(contentsOf: tempDir.appendingPathComponent("kacha-config.json"))
        XCTAssertFalse(syncedRaw.contains("sk-local-super-secret"))
        XCTAssertTrue(syncedRaw.contains("日本語"))

        // Pull back into local config -> language syncs AND local secret is preserved!
        var pullingCfg = KachaConfig()
        pullingCfg.providers[0].apiKey = "sk-local-super-secret"
        pullingCfg.sync.mode = .localFolder
        pullingCfg.sync.folderPath = tempDir.path
        let merged = try await ConfigSyncEngine.shared.pullConfig(using: pullingCfg)
        XCTAssertEqual(merged.targetTranslationLanguage, "日本語")
        XCTAssertEqual(merged.providers[0].apiKey, "sk-local-super-secret")
    }
}
