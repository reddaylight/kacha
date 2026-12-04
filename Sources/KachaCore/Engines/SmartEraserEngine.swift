import Foundation
import CoreGraphics

/// PixPin Pro-level local Content-Aware Smart Eraser (智能擦除).
/// Removes text, watermarks, UI artifacts, or clutter along user strokes/rects and reconstructs
/// the underlying background via Fast Inward Boundary Diffusion + Successive Over-Relaxation (SOR)
/// Harmonic Inpainting — 100% local, zero cloud latency, zero external models required.
public final class SmartEraserEngine {
    public static let shared = SmartEraserEngine()

    public init() {}

    /// Applies content-aware erasure along a stroke path (top-left image pixel coordinates).
    public func eraseStroke(
        in image: CGImage,
        points: [CGPoint],
        brushRadius: CGFloat
    ) -> CGImage {
        guard !points.isEmpty else { return image }
        let radius = max(4.0, brushRadius)
        var minX = points[0].x, minY = points[0].y, maxX = points[0].x, maxY = points[0].y
        for p in points {
            minX = min(minX, p.x); minY = min(minY, p.y)
            maxX = max(maxX, p.x); maxY = max(maxY, p.y)
        }
        let strokeBounds = CGRect(
            x: minX - radius,
            y: minY - radius,
            width: (maxX - minX) + radius * 2,
            height: (maxY - minY) + radius * 2
        )
        return inpaint(in: image, targetBounds: strokeBounds) { maskCtx, roiOrigin in
            maskCtx.setLineCap(.round)
            maskCtx.setLineJoin(.round)
            maskCtx.setLineWidth(radius * 2)
            maskCtx.setStrokeColor(gray: 1.0, alpha: 1.0)
            maskCtx.setFillColor(gray: 1.0, alpha: 1.0)

            let shifted = points.map { CGPoint(x: $0.x - roiOrigin.x, y: $0.y - roiOrigin.y) }
            if shifted.count == 1 {
                let p = shifted[0]
                maskCtx.fillEllipse(in: CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2))
            } else {
                maskCtx.beginPath()
                maskCtx.move(to: shifted[0])
                for p in shifted.dropFirst() {
                    maskCtx.addLine(to: p)
                }
                maskCtx.strokePath()
            }
        }
    }

    /// Applies content-aware erasure to a rectangular region (top-left image pixel coordinates).
    public func eraseRect(in image: CGImage, rect: CGRect) -> CGImage {
        let std = rect.standardized
        guard std.width >= 2 && std.height >= 2 else { return image }
        return inpaint(in: image, targetBounds: std) { maskCtx, roiOrigin in
            maskCtx.setFillColor(gray: 1.0, alpha: 1.0)
            let local = std.offsetBy(dx: -roiOrigin.x, dy: -roiOrigin.y)
            maskCtx.fill(local)
        }
    }

    private func inpaint(
        in image: CGImage,
        targetBounds: CGRect,
        drawMask: (CGContext, CGPoint) -> Void
    ) -> CGImage {
        let imgW = image.width
        let imgH = image.height
        guard imgW > 4, imgH > 4 else { return image }

        // Context margin around erased region for seamless harmonic boundary conditions
        let margin = max(18, min(48, Int(max(targetBounds.width, targetBounds.height) * 0.25)))
        let roiX = max(0, Int(floor(targetBounds.minX)) - margin)
        let roiY = max(0, Int(floor(targetBounds.minY)) - margin)
        let roiMaxX = min(imgW, Int(ceil(targetBounds.maxX)) + margin)
        let roiMaxY = min(imgH, Int(ceil(targetBounds.maxY)) + margin)
        let rw = roiMaxX - roiX
        let rh = roiMaxY - roiY
        guard rw >= 4, rh >= 4 else { return image }

        // Downscale processing if ROI is huge so interactive erasing stays instant (<60ms)
        let maxWorkDim = 360
        let scale = max(1.0, Double(max(rw, rh)) / Double(maxWorkDim))
        let ww = max(4, Int(round(Double(rw) / scale)))
        let wh = max(4, Int(round(Double(rh) / scale)))

        let cropRect = CGRect(x: roiX, y: roiY, width: rw, height: rh)
        guard let roiCG = image.cropping(to: cropRect) else { return image }

        // 1. Rasterize ROI pixels into top-left origin RGBA buffer at working resolution
        // Note: In CGContext bitmap memory, row 0 is ALREADY the top row when drawn upright!
        var rgba = [UInt8](repeating: 0, count: ww * wh * 4)
        let rgbSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let roiCtx = CGContext(
            data: &rgba,
            width: ww,
            height: wh,
            bitsPerComponent: 8,
            bytesPerRow: ww * 4,
            space: rgbSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return image }
        roiCtx.draw(roiCG, in: CGRect(x: 0, y: 0, width: ww, height: wh))

        // 2. Rasterize mask in same top-left coordinates at working resolution
        var maskBuf = [UInt8](repeating: 0, count: ww * wh)
        let graySpace = CGColorSpaceCreateDeviceGray()
        guard let maskCtx = CGContext(
            data: &maskBuf,
            width: ww,
            height: wh,
            bitsPerComponent: 8,
            bytesPerRow: ww,
            space: graySpace,
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return image }
        maskCtx.translateBy(x: 0, y: CGFloat(wh))
        maskCtx.scaleBy(x: 1, y: -1)
        maskCtx.scaleBy(x: CGFloat(ww) / CGFloat(rw), y: CGFloat(wh) / CGFloat(rh))
        drawMask(maskCtx, CGPoint(x: CGFloat(roiX), y: CGFloat(roiY)))

        // Build boolean mask (dilated by 1px to remove anti-aliased fringe)
        var isMasked = [Bool](repeating: false, count: ww * wh)
        for y in 0..<wh {
            for x in 0..<ww {
                if maskBuf[y * ww + x] > 40 {
                    for dy in -1...1 {
                        for dx in -1...1 {
                            let nx = x + dx, ny = y + dy
                            if nx >= 1 && nx < ww - 1 && ny >= 1 && ny < wh - 1 {
                                isMasked[ny * ww + nx] = true
                            }
                        }
                    }
                }
            }
        }

        // Convert to Float channels for smooth sub-bit diffusion
        var chR = [Float](repeating: 0, count: ww * wh)
        var chG = [Float](repeating: 0, count: ww * wh)
        var chB = [Float](repeating: 0, count: ww * wh)
        var chA = [Float](repeating: 255, count: ww * wh)
        for i in 0..<(ww * wh) {
            chR[i] = Float(rgba[i * 4])
            chG[i] = Float(rgba[i * 4 + 1])
            chB[i] = Float(rgba[i * 4 + 2])
            chA[i] = Float(rgba[i * 4 + 3])
        }

        // 3. Layer-by-layer inward boundary peeling initialization (fast Telea-style front propagation)
        var known = isMasked.map { !$0 }
        var remainingIndices: [Int] = []
        remainingIndices.reserveCapacity(ww * wh / 4)
        for i in 0..<(ww * wh) where isMasked[i] {
            remainingIndices.append(i)
        }
        guard !remainingIndices.isEmpty else { return image }

        let neighbors8: [(Int, Int, Float)] = [
            (-1, 0, 1.0), (1, 0, 1.0), (0, -1, 1.0), (0, 1, 1.0),
            (-1, -1, 0.707), (1, -1, 0.707), (-1, 1, 0.707), (1, 1, 0.707)
        ]

        var frontier = remainingIndices
        var maxPeelSteps = max(ww, wh)
        while !frontier.isEmpty && maxPeelSteps > 0 {
            maxPeelSteps -= 1
            var newlyResolved: [(Int, Float, Float, Float)] = []
            var nextFrontier: [Int] = []
            nextFrontier.reserveCapacity(frontier.count)

            for idx in frontier {
                let x = idx % ww
                let y = idx / ww
                var wSum: Float = 0
                var rSum: Float = 0, gSum: Float = 0, bSum: Float = 0

                for (dx, dy, weight) in neighbors8 {
                    let nx = x + dx, ny = y + dy
                    if nx >= 0 && nx < ww && ny >= 0 && ny < wh {
                        let nIdx = ny * ww + nx
                        if known[nIdx] {
                            wSum += weight
                            rSum += chR[nIdx] * weight
                            gSum += chG[nIdx] * weight
                            bSum += chB[nIdx] * weight
                        }
                    }
                }
                if wSum > 0 {
                    newlyResolved.append((idx, rSum / wSum, gSum / wSum, bSum / wSum))
                } else {
                    nextFrontier.append(idx)
                }
            }

            if newlyResolved.isEmpty { break }
            for (idx, r, g, b) in newlyResolved {
                chR[idx] = r; chG[idx] = g; chB[idx] = b; chA[idx] = 255
                known[idx] = true
            }
            frontier = nextFrontier
        }

        // 4. Successive Over-Relaxation (SOR) Harmonic smoothing for smooth gradients & seamless seams
        let omega: Float = 1.65
        let iterations = min(90, max(35, max(ww, wh) / 3))
        for _ in 0..<iterations {
            for idx in remainingIndices {
                let x = idx % ww
                let y = idx / ww
                guard x > 0 && x < ww - 1 && y > 0 && y < wh - 1 else { continue }
                let left = idx - 1
                let right = idx + 1
                let up = idx - ww
                let down = idx + ww

                let avgR = 0.25 * (chR[left] + chR[right] + chR[up] + chR[down])
                let avgG = 0.25 * (chG[left] + chG[right] + chG[up] + chG[down])
                let avgB = 0.25 * (chB[left] + chB[right] + chB[up] + chB[down])

                chR[idx] += omega * (avgR - chR[idx])
                chG[idx] += omega * (avgG - chG[idx])
                chB[idx] += omega * (avgB - chB[idx])
            }
        }

        // Write back into RGBA buffer (clamped)
        for idx in remainingIndices {
            rgba[idx * 4] = UInt8(max(0, min(255, round(chR[idx]))))
            rgba[idx * 4 + 1] = UInt8(max(0, min(255, round(chG[idx]))))
            rgba[idx * 4 + 2] = UInt8(max(0, min(255, round(chB[idx]))))
            rgba[idx * 4 + 3] = 255
        }

        // Create CGImage of inpainted ROI (note: rgba row 0 is top-left, CGImage standard is top-left!)
        guard let provider = CGDataProvider(data: Data(rgba) as CFData),
              let patchedROI = CGImage(
                width: ww,
                height: wh,
                bitsPerComponent: 8,
                bitsPerPixel: 32,
                bytesPerRow: ww * 4,
                space: rgbSpace,
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                provider: provider,
                decode: nil,
                shouldInterpolate: true,
                intent: .defaultIntent
              ) else {
            return image
        }

        // 5. Composite patched ROI back onto full original image
        guard let outCtx = CGContext(
            data: nil,
            width: imgW,
            height: imgH,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: rgbSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return image }

        outCtx.draw(image, in: CGRect(x: 0, y: 0, width: imgW, height: imgH))

        // CoreGraphics draw origin is bottom-left; map top-left ROI rect
        let cgDestRect = CGRect(
            x: CGFloat(roiX),
            y: CGFloat(imgH - roiY - rh),
            width: CGFloat(rw),
            height: CGFloat(rh)
        )
        outCtx.interpolationQuality = .high
        outCtx.draw(patchedROI, in: cgDestRect)

        return outCtx.makeImage() ?? image
    }
}
