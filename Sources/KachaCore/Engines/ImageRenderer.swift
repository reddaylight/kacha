import Foundation
import CoreGraphics
import CoreImage
import AppKit

public enum VisualDiffMode: String, CaseIterable, Identifiable {
    case splitSlider = "分屏拉杆"
    case pixelHeatmap = "像素差异高亮"
    case onionSkin = "半透明叠影"

    public var id: String { rawValue }
}

public enum ImageRenderer {
    private static let ciContext = CIContext(options: [.useSoftwareRenderer: false])

    /// Renders all annotations onto the base CGImage (top-left image pixel coordinate space).
    public static func renderAnnotated(
        base: CGImage,
        annotations: [AnnotationItem]
    ) -> CGImage {
        guard !annotations.isEmpty else { return base }

        // 1. Apply smartErase passes directly onto pixels first so vector annotations layer cleanly above
        var workingImage = base
        for item in annotations where item.kind == .smartErase {
            let pts = item.points.map(\.cgPoint)
            if !pts.isEmpty {
                workingImage = SmartEraserEngine.shared.eraseStroke(
                    in: workingImage,
                    points: pts,
                    brushRadius: CGFloat(max(8.0, item.strokeWidth * 2.2))
                )
            } else if item.rect.width > 2 && item.rect.height > 2 {
                workingImage = SmartEraserEngine.shared.eraseRect(in: workingImage, rect: item.rect.cgRect)
            }
        }

        let width = workingImage.width
        let height = workingImage.height
        let colorSpace = CGColorSpaceCreateDeviceRGB()

        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return workingImage
        }

        // Draw base image (CGContext default bottom-left origin)
        ctx.draw(workingImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        // Flip coordinate system to top-left origin matching AnnotationItem coordinates
        ctx.saveGState()
        ctx.translateBy(x: 0, y: CGFloat(height))
        ctx.scaleBy(x: 1, y: -1)

        // Precompute pixelated & blurred layers only if needed
        let needsMosaic = annotations.contains { $0.kind == .mosaic }
        let needsBlur = annotations.contains { $0.kind == .blur }
        let mosaicImage = needsMosaic ? makePixellated(workingImage, scale: 16.0) : nil
        let blurImage = needsBlur ? makeBlurred(workingImage, radius: 18.0) : nil

        for item in annotations {
            switch item.kind {
            case .select, .smartErase:
                continue
            case .mosaic:
                let r = item.rect.cgRect.standardized
                guard r.width > 1, r.height > 1, let mosaicImage else { continue }
                drawClippedFilterLayer(mosaicImage, in: r, canvasHeight: height, ctx: ctx)
            case .blur:
                let r = item.rect.cgRect.standardized
                guard r.width > 1, r.height > 1, let blurImage else { continue }
                drawClippedFilterLayer(blurImage, in: r, canvasHeight: height, ctx: ctx)
            case .redactSolid:
                let r = item.rect.cgRect.standardized
                guard r.width > 1, r.height > 1 else { continue }
                let path = CGPath(roundedRect: r, cornerWidth: 4, cornerHeight: 4, transform: nil)
                ctx.saveGState()
                ctx.setFillColor(item.color.cgColor)
                ctx.addPath(path)
                ctx.fillPath()
                ctx.restoreGState()
            case .rectangle:
                let r = item.rect.cgRect.standardized
                guard r.width > 1, r.height > 1 else { continue }
                let cr = CGFloat(min(item.cornerRadius, min(r.width, r.height) * 0.25))
                let path = CGPath(roundedRect: r, cornerWidth: cr, cornerHeight: cr, transform: nil)
                ctx.saveGState()
                ctx.addPath(path)
                if item.isFilled {
                    ctx.setFillColor(item.color.cgColor.copy(alpha: 0.28) ?? item.color.cgColor)
                    ctx.fillPath()
                    ctx.addPath(path)
                }
                ctx.setStrokeColor(item.color.cgColor)
                ctx.setLineWidth(CGFloat(item.strokeWidth))
                ctx.strokePath()
                ctx.restoreGState()
            case .ellipse:
                let r = item.rect.cgRect.standardized
                guard r.width > 1, r.height > 1 else { continue }
                ctx.saveGState()
                if item.isFilled {
                    ctx.setFillColor(item.color.cgColor.copy(alpha: 0.28) ?? item.color.cgColor)
                    ctx.fillEllipse(in: r)
                }
                ctx.setStrokeColor(item.color.cgColor)
                ctx.setLineWidth(CGFloat(item.strokeWidth))
                ctx.strokeEllipse(in: r)
                ctx.restoreGState()
            case .line:
                drawLine(from: item.startPoint.cgPoint, to: item.endPoint.cgPoint, item: item, ctx: ctx)
            case .arrow:
                drawArrow(from: item.startPoint.cgPoint, to: item.endPoint.cgPoint, item: item, ctx: ctx)
            case .freehand:
                drawFreehand(points: item.points.map(\.cgPoint), color: item.color.cgColor, width: CGFloat(item.strokeWidth), alpha: 1.0, ctx: ctx)
            case .highlighter:
                drawFreehand(points: item.points.map(\.cgPoint), color: item.color.cgColor, width: CGFloat(max(18.0, item.strokeWidth * 4.5)), alpha: 0.36, ctx: ctx)
            case .stepNumber:
                drawStepBadge(center: item.startPoint.cgPoint, number: item.stepNumber, color: item.color, radius: CGFloat(max(16.0, item.strokeWidth * 4.2)), ctx: ctx)
            case .text:
                drawText(item, ctx: ctx)
            }
        }

        ctx.restoreGState()
        return ctx.makeImage() ?? workingImage
    }

    private static func drawClippedFilterLayer(_ filtered: CGImage, in topLeftRect: CGRect, canvasHeight: Int, ctx: CGContext) {
        ctx.saveGState()
        let clipPath = CGPath(roundedRect: topLeftRect, cornerWidth: 4, cornerHeight: 4, transform: nil)
        ctx.addPath(clipPath)
        ctx.clip()
        // Unflip temporarily to draw CGImage upright across entire canvas
        ctx.translateBy(x: 0, y: CGFloat(canvasHeight))
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(filtered, in: CGRect(x: 0, y: 0, width: filtered.width, height: filtered.height))
        ctx.restoreGState()
    }

    private static func drawLine(from p1: CGPoint, to p2: CGPoint, item: AnnotationItem, ctx: CGContext) {
        ctx.saveGState()
        ctx.setStrokeColor(item.color.cgColor)
        ctx.setLineWidth(CGFloat(item.strokeWidth))
        ctx.setLineCap(.round)
        ctx.beginPath()
        ctx.move(to: p1)
        ctx.addLine(to: p2)
        ctx.strokePath()
        ctx.restoreGState()
    }

    private static func drawArrow(from p1: CGPoint, to p2: CGPoint, item: AnnotationItem, ctx: CGContext) {
        let dx = p2.x - p1.x
        let dy = p2.y - p1.y
        let length = hypot(dx, dy)
        guard length > 2 else { return }

        let angle = atan2(dy, dx)
        let strokeW = CGFloat(max(2.0, item.strokeWidth))
        let headLen = min(length * 0.45, max(16.0, strokeW * 4.2))
        let headWidth = headLen * 0.68

        let shaftEnd = CGPoint(
            x: p2.x - cos(angle) * (headLen * 0.72),
            y: p2.y - sin(angle) * (headLen * 0.72)
        )

        ctx.saveGState()
        ctx.setStrokeColor(item.color.cgColor)
        ctx.setFillColor(item.color.cgColor)
        ctx.setLineWidth(strokeW)
        ctx.setLineCap(.round)
        ctx.beginPath()
        ctx.move(to: p1)
        ctx.addLine(to: shaftEnd)
        ctx.strokePath()

        let leftWing = CGPoint(
            x: p2.x - cos(angle) * headLen + sin(angle) * (headWidth * 0.5),
            y: p2.y - sin(angle) * headLen - cos(angle) * (headWidth * 0.5)
        )
        let rightWing = CGPoint(
            x: p2.x - cos(angle) * headLen - sin(angle) * (headWidth * 0.5),
            y: p2.y - sin(angle) * headLen + cos(angle) * (headWidth * 0.5)
        )

        ctx.beginPath()
        ctx.move(to: p2)
        ctx.addLine(to: leftWing)
        ctx.addLine(to: shaftEnd)
        ctx.addLine(to: rightWing)
        ctx.closePath()
        ctx.fillPath()
        ctx.restoreGState()
    }

    private static func drawFreehand(points: [CGPoint], color: CGColor, width: CGFloat, alpha: CGFloat, ctx: CGContext) {
        guard !points.isEmpty else { return }
        ctx.saveGState()
        ctx.setStrokeColor(color.copy(alpha: alpha) ?? color)
        ctx.setFillColor(color.copy(alpha: alpha) ?? color)
        ctx.setLineWidth(width)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        if points.count == 1 {
            let p = points[0]
            ctx.fillEllipse(in: CGRect(x: p.x - width / 2, y: p.y - width / 2, width: width, height: width))
        } else {
            ctx.beginPath()
            ctx.move(to: points[0])
            for i in 1..<points.count {
                let prev = points[i - 1]
                let curr = points[i]
                let mid = CGPoint(x: (prev.x + curr.x) * 0.5, y: (prev.y + curr.y) * 0.5)
                ctx.addQuadCurve(to: mid, control: prev)
            }
            if let last = points.last {
                ctx.addLine(to: last)
            }
            ctx.strokePath()
        }
        ctx.restoreGState()
    }

    private static func drawStepBadge(center: CGPoint, number: Int, color: RGBAColor, radius: CGFloat, ctx: CGContext) {
        let badgeRect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: 2), blur: 6, color: CGColor(gray: 0, alpha: 0.35))
        ctx.setFillColor(color.cgColor)
        ctx.fillEllipse(in: badgeRect)
        ctx.setShadow(offset: .zero, blur: 0, color: nil)
        ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.92))
        ctx.setLineWidth(max(2.0, radius * 0.14))
        ctx.strokeEllipse(in: badgeRect)

        // Draw centered bold number using NSAttributedString inside flipped graphics context
        let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: true)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = nsCtx
        let label = "\(number)" as NSString
        let font = NSFont.systemFont(ofSize: radius * 1.12, weight: .bold)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.white
        ]
        let size = label.size(withAttributes: attrs)
        let pt = CGPoint(x: center.x - size.width * 0.5, y: center.y - size.height * 0.52)
        label.draw(at: pt, withAttributes: attrs)
        NSGraphicsContext.restoreGraphicsState()
        ctx.restoreGState()
    }

    private static func drawText(_ item: AnnotationItem, ctx: CGContext) {
        guard !item.text.isEmpty else { return }
        ctx.saveGState()
        let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: true)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = nsCtx

        let font = NSFont.systemFont(ofSize: CGFloat(max(12, item.fontSize)), weight: .semibold)
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.45)
        shadow.shadowOffset = NSSize(width: 0, height: -1)
        shadow.shadowBlurRadius = 3

        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: item.color.nsColor,
            .shadow: shadow
        ]
        let str = item.text as NSString
        let textSize = str.size(withAttributes: attrs)
        let origin = item.startPoint.cgPoint

        if item.isFilled {
            let pillRect = CGRect(
                x: origin.x - 10,
                y: origin.y - 6,
                width: textSize.width + 20,
                height: textSize.height + 12
            )
            let pillPath = CGPath(roundedRect: pillRect, cornerWidth: 8, cornerHeight: 8, transform: nil)
            ctx.setFillColor(CGColor(red: 0.08, green: 0.08, blue: 0.1, alpha: 0.78))
            ctx.addPath(pillPath)
            ctx.fillPath()
        }

        str.draw(at: origin, withAttributes: attrs)
        NSGraphicsContext.restoreGraphicsState()
        ctx.restoreGState()
    }

    private static func makePixellated(_ image: CGImage, scale: Double) -> CGImage? {
        let ci = CIImage(cgImage: image)
        guard let filter = CIFilter(name: "CIPixellate") else { return nil }
        filter.setValue(ci, forKey: kCIInputImageKey)
        filter.setValue(scale, forKey: kCIInputScaleKey)
        guard let output = filter.outputImage else { return nil }
        return ciContext.createCGImage(output, from: ci.extent)
    }

    private static func makeBlurred(_ image: CGImage, radius: Double) -> CGImage? {
        let ci = CIImage(cgImage: image).clampedToExtent()
        guard let filter = CIFilter(name: "CIGaussianBlur") else { return nil }
        filter.setValue(ci, forKey: kCIInputImageKey)
        filter.setValue(radius, forKey: kCIInputRadiusKey)
        guard let output = filter.outputImage else { return nil }
        return ciContext.createCGImage(output, from: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    }

    /// PixPin Pro Signature Feature: In-place translated text replacement directly onto the screenshot!
    public static func renderInPlaceTranslation(
        base: CGImage,
        translation: TranslationResult
    ) -> CGImage {
        let w = base.width
        let h = base.height
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return base }

        ctx.draw(base, in: CGRect(x: 0, y: 0, width: w, height: h))
        ctx.saveGState()
        ctx.translateBy(x: 0, y: CGFloat(h))
        ctx.scaleBy(x: 1, y: -1)

        let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: true)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = nsCtx

        for block in translation.blocks where !block.translatedText.isEmpty {
            let box = CGRect(
                x: block.boundingBox.x * Double(w),
                y: block.boundingBox.y * Double(h),
                width: block.boundingBox.width * Double(w),
                height: block.boundingBox.height * Double(h)
            ).insetBy(dx: -3, dy: -2)

            let clamped = box.intersection(CGRect(x: 0, y: 0, width: w, height: h))
            guard clamped.width >= 6, clamped.height >= 6 else { continue }

            // Paint matching sampled background rectangle
            let bgPath = CGPath(roundedRect: clamped, cornerWidth: 4, cornerHeight: 4, transform: nil)
            ctx.setFillColor(block.backgroundColor.cgColor.copy(alpha: 0.96) ?? block.backgroundColor.cgColor)
            ctx.addPath(bgPath)
            ctx.fillPath()

            // Fit translated text into clamped box cleanly
            let text = block.translatedText as NSString
            var fontSize = max(10.0, min(42.0, clamped.height * 0.72))
            let paragraph = NSMutableParagraphStyle()
            paragraph.lineBreakMode = .byWordWrapping
            paragraph.alignment = .left

            while fontSize > 8.0 {
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: NSFont.systemFont(ofSize: fontSize, weight: .medium),
                    .foregroundColor: block.textColor.nsColor,
                    .paragraphStyle: paragraph
                ]
                let bounding = text.boundingRect(
                    with: CGSize(width: max(10, clamped.width - 4), height: .greatestFiniteMagnitude),
                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                    attributes: attrs
                )
                if bounding.height <= clamped.height * 1.18 {
                    let yOffset = max(0, (clamped.height - bounding.height) * 0.5)
                    let drawRect = CGRect(
                        x: clamped.minX + 2,
                        y: clamped.minY + yOffset,
                        width: max(10, clamped.width - 4),
                        height: max(bounding.height, clamped.height)
                    )
                    text.draw(with: drawRect, options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: attrs)
                    break
                }
                fontSize -= 1.5
            }
        }

        NSGraphicsContext.restoreGraphicsState()
        ctx.restoreGState()
        return ctx.makeImage() ?? base
    }

    /// CleanShot X / Xnapper-inspired instant screenshot beautification!
    public static func renderBeautified(image: CGImage, style: BeautifyStyle) -> CGImage {
        let srcW = CGFloat(image.width)
        let srcH = CGFloat(image.height)
        let chromeHeight: CGFloat = (style.windowChrome == .macOSDark || style.windowChrome == .macOSLight) ? 38 : 0
        let cardW = srcW
        let cardH = srcH + chromeHeight

        let pad = CGFloat(max(0, style.padding))
        var outW = cardW + pad * 2
        var outH = cardH + pad * 2

        if let ratio = style.aspectRatio.numericRatio {
            let currentRatio = Double(outW / outH)
            if currentRatio < ratio {
                outW = ceil(outH * CGFloat(ratio))
            } else {
                outH = ceil(outW / CGFloat(ratio))
            }
        }

        let finalW = max(16, Int(round(outW)))
        let finalH = max(16, Int(round(outH)))
        let colorSpace = CGColorSpaceCreateDeviceRGB()

        guard let ctx = CGContext(
            data: nil,
            width: finalW,
            height: finalH,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return image }

        let fullRect = CGRect(x: 0, y: 0, width: finalW, height: finalH)

        // 1. Backdrop gradient (unless transparent)
        if !style.isTransparentBackground && !style.gradientColors.isEmpty {
            let cgColors = style.gradientColors.map(\.cgColor) as CFArray
            if style.gradientColors.count == 1 {
                ctx.setFillColor(style.gradientColors[0].cgColor)
                ctx.fill(fullRect)
            } else if let gradient = CGGradient(colorsSpace: colorSpace, colors: cgColors, locations: nil) {
                let rad = style.gradientAngleDegrees * .pi / 180.0
                let cx = fullRect.midX
                let cy = fullRect.midY
                let halfDiag = hypot(fullRect.width, fullRect.height) * 0.5
                let startPt = CGPoint(x: cx - cos(rad) * halfDiag, y: cy - sin(rad) * halfDiag)
                let endPt = CGPoint(x: cx + cos(rad) * halfDiag, y: cy + sin(rad) * halfDiag)
                ctx.drawLinearGradient(gradient, start: startPt, end: endPt, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            }
        }

        // 2. Centered card frame (CoreGraphics bottom-left origin)
        let cardRect = CGRect(
            x: (CGFloat(finalW) - cardW) * 0.5,
            y: (CGFloat(finalH) - cardH) * 0.5,
            width: cardW,
            height: cardH
        )
        let radius = CGFloat(min(style.cornerRadius, min(cardW, cardH) * 0.2))
        let cardPath = CGPath(roundedRect: cardRect, cornerWidth: radius, cornerHeight: radius, transform: nil)

        // 3. Soft layered ambient shadow
        if style.shadowRadius > 0 && style.shadowOpacity > 0 {
            ctx.saveGState()
            ctx.setShadow(
                offset: CGSize(width: 0, height: -max(8, style.shadowRadius * 0.35)),
                blur: CGFloat(style.shadowRadius),
                color: CGColor(red: 0, green: 0, blue: 0, alpha: style.shadowOpacity)
            )
            ctx.setFillColor(CGColor(gray: 0.1, alpha: 1.0))
            ctx.addPath(cardPath)
            ctx.fillPath()
            ctx.restoreGState()
        }

        // 4. Clip card and draw optional macOS chrome + screenshot
        ctx.saveGState()
        ctx.addPath(cardPath)
        ctx.clip()

        // Draw screenshot in lower portion of cardRect (y = cardRect.minY .. cardRect.minY + srcH)
        let imgRect = CGRect(x: cardRect.minX, y: cardRect.minY, width: srcW, height: srcH)
        ctx.interpolationQuality = .high
        ctx.draw(image, in: imgRect)

        // Optional macOS window titlebar chrome at top of card
        if chromeHeight > 0 {
            let barRect = CGRect(x: cardRect.minX, y: cardRect.maxY - chromeHeight, width: cardW, height: chromeHeight)
            let isDark = (style.windowChrome == .macOSDark)
            ctx.setFillColor(isDark ? CGColor(red: 0.15, green: 0.15, blue: 0.17, alpha: 1) : CGColor(red: 0.94, green: 0.94, blue: 0.96, alpha: 1))
            ctx.fill(barRect)

            // Traffic light dots
            let dotColors: [CGColor] = [
                CGColor(red: 1.0, green: 0.37, blue: 0.34, alpha: 1),
                CGColor(red: 1.0, green: 0.74, blue: 0.18, alpha: 1),
                CGColor(red: 0.15, green: 0.79, blue: 0.25, alpha: 1)
            ]
            let dotR: CGFloat = 6.5
            let dotY = barRect.midY
            for (idx, dotColor) in dotColors.enumerated() {
                let dotX = barRect.minX + 20 + CGFloat(idx) * 22
                ctx.setFillColor(dotColor)
                ctx.fillEllipse(in: CGRect(x: dotX - dotR, y: dotY - dotR, width: dotR * 2, height: dotR * 2))
            }
        }
        ctx.restoreGState()

        // 5. Optional glass hairline rim highlight
        if style.windowChrome == .glassBorder {
            ctx.saveGState()
            ctx.addPath(cardPath)
            ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.42))
            ctx.setLineWidth(2.0)
            ctx.strokePath()
            ctx.restoreGState()
        }

        // 6. Optional subtle watermark at bottom-right
        if style.showWatermark && !style.watermarkText.isEmpty {
            let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: false)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = nsCtx
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: max(13, min(20, CGFloat(finalW) * 0.015)), weight: .semibold),
                .foregroundColor: NSColor.white.withAlphaComponent(0.75)
            ]
            let label = style.watermarkText as NSString
            let sz = label.size(withAttributes: attrs)
            label.draw(at: CGPoint(x: CGFloat(finalW) - sz.width - 20, y: 14), withAttributes: attrs)
            NSGraphicsContext.restoreGraphicsState()
        }

        return ctx.makeImage() ?? image
    }

    /// Developer Innovation: Compares two images visually (Split Curtain, Pixel Diff Heatmap, or Onion Skin).
    public static func renderVisualDiff(
        imageA: CGImage,
        imageB: CGImage,
        splitRatio: Double = 0.5,
        mode: VisualDiffMode = .splitSlider
    ) -> CGImage {
        let w = max(imageA.width, imageB.width)
        let h = max(imageA.height, imageB.height)
        let colorSpace = CGColorSpaceCreateDeviceRGB()

        guard let ctx = CGContext(
            data: nil,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return imageA }

        let rectA = CGRect(x: 0, y: h - imageA.height, width: imageA.width, height: imageA.height)
        let rectB = CGRect(x: 0, y: h - imageB.height, width: imageB.width, height: imageB.height)

        switch mode {
        case .splitSlider:
            let splitX = CGFloat(max(0.0, min(1.0, splitRatio))) * CGFloat(w)
            // Left: Image A
            ctx.saveGState()
            ctx.clip(to: CGRect(x: 0, y: 0, width: splitX, height: CGFloat(h)))
            ctx.draw(imageA, in: rectA)
            ctx.restoreGState()

            // Right: Image B
            ctx.saveGState()
            ctx.clip(to: CGRect(x: splitX, y: 0, width: CGFloat(w) - splitX, height: CGFloat(h)))
            ctx.draw(imageB, in: rectB)
            ctx.restoreGState()

            // Crisp divider line
            ctx.setStrokeColor(CGColor(red: 0.39, green: 0.40, blue: 0.95, alpha: 0.95))
            ctx.setLineWidth(3)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: splitX, y: 0))
            ctx.addLine(to: CGPoint(x: splitX, y: CGFloat(h)))
            ctx.strokePath()

        case .onionSkin:
            ctx.draw(imageA, in: rectA)
            ctx.setAlpha(CGFloat(max(0, min(1, splitRatio))))
            ctx.draw(imageB, in: rectB)

        case .pixelHeatmap:
            var bufA = [UInt8](repeating: 0, count: w * h * 4)
            var bufB = [UInt8](repeating: 0, count: w * h * 4)
            if let cA = CGContext(data: &bufA, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
               let cB = CGContext(data: &bufB, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
                cA.draw(imageA, in: rectA)
                cB.draw(imageB, in: rectB)

                var out = [UInt8](repeating: 255, count: w * h * 4)
                for i in 0..<(w * h) {
                    let o = i * 4
                    let diff = abs(Int(bufA[o]) - Int(bufB[o]))
                        + abs(Int(bufA[o + 1]) - Int(bufB[o + 1]))
                        + abs(Int(bufA[o + 2]) - Int(bufB[o + 2]))
                    if diff > 18 {
                        // Neon magenta highlight for changed pixels
                        let intensity = min(255, 110 + diff)
                        out[o] = UInt8(intensity)
                        out[o + 1] = 28
                        out[o + 2] = UInt8(min(255, 140 + diff / 2))
                        out[o + 3] = 255
                    } else {
                        // Dimmed grayscale for identical pixels
                        let lum = UInt8((Int(bufA[o]) * 30 + Int(bufA[o + 1]) * 59 + Int(bufA[o + 2]) * 11) / 250)
                        out[o] = lum
                        out[o + 1] = lum
                        out[o + 2] = lum
                        out[o + 3] = 255
                    }
                }
                if let provider = CGDataProvider(data: Data(out) as CFData),
                   let diffImg = CGImage(
                    width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32,
                    bytesPerRow: w * 4, space: colorSpace,
                    bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                    provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
                   ) {
                    return diffImg
                }
            }
        }

        return ctx.makeImage() ?? imageA
    }
}
