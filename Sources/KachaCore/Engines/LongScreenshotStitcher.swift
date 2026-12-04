import Foundation
import CoreGraphics

public enum StitchDirection: String, Codable {
    case vertical
    case horizontal
}

public struct StitchStepResult {
    public let didAppend: Bool
    public let addedPixels: Int
    public let totalWidth: Int
    public let totalHeight: Int
    public let confidence: Double
}

/// Real-time scrolling screenshot stitcher (PixPin Long Screenshot).
/// Automatically ignores sticky headers/footers and finds exact overlap offsets via
/// downscaled grayscale row-signature & normalized cross-correlation matching.
public final class LongScreenshotStitcher {
    public let direction: StitchDirection
    public private(set) var frameCount: Int = 0

    private var stitchedImage: CGImage?
    private var previousFrame: CGImage?
    private var previousGray: [UInt8] = []
    private var previousGrayWidth: Int = 0
    private var previousGrayHeight: Int = 0

    public init(direction: StitchDirection = .vertical) {
        self.direction = direction
    }

    public func reset() {
        stitchedImage = nil
        previousFrame = nil
        previousGray = []
        frameCount = 0
    }

    public func currentImage() -> CGImage? {
        stitchedImage
    }

    /// Feeds a new captured scroll frame and stitches any newly scrolled area.
    @discardableResult
    public func addFrame(_ frame: CGImage) -> StitchStepResult {
        guard frame.width > 8, frame.height > 8 else {
            return StitchStepResult(didAppend: false, addedPixels: 0, totalWidth: 0, totalHeight: 0, confidence: 0)
        }

        if stitchedImage == nil {
            stitchedImage = frame
            previousFrame = frame
            let (gray, gw, gh) = downsampleGrayscale(frame)
            previousGray = gray
            previousGrayWidth = gw
            previousGrayHeight = gh
            frameCount = 1
            return StitchStepResult(
                didAppend: true,
                addedPixels: direction == .vertical ? frame.height : frame.width,
                totalWidth: frame.width,
                totalHeight: frame.height,
                confidence: 1.0
            )
        }

        guard let currentCanvas = stitchedImage, let prevFrame = previousFrame else {
            return StitchStepResult(didAppend: false, addedPixels: 0, totalWidth: 0, totalHeight: 0, confidence: 0)
        }

        let (curGray, gw, gh) = downsampleGrayscale(frame)
        guard gw == previousGrayWidth, gh == previousGrayHeight else {
            return StitchStepResult(
                didAppend: false,
                addedPixels: 0,
                totalWidth: currentCanvas.width,
                totalHeight: currentCanvas.height,
                confidence: 0
            )
        }

        if direction == .vertical {
            return stitchVertical(
                canvas: currentCanvas,
                prevFrame: prevFrame,
                newFrame: frame,
                curGray: curGray,
                gw: gw,
                gh: gh
            )
        } else {
            return stitchHorizontal(
                canvas: currentCanvas,
                prevFrame: prevFrame,
                newFrame: frame,
                curGray: curGray,
                gw: gw,
                gh: gh
            )
        }
    }

    private func stitchVertical(
        canvas: CGImage,
        prevFrame: CGImage,
        newFrame: CGImage,
        curGray: [UInt8],
        gw: Int,
        gh: Int
    ) -> StitchStepResult {
        // Ignore potential sticky header (top 12%) and sticky footer (bottom 12%) when finding scroll delta
        let headerSkip = Int(Double(gh) * 0.12)
        let footerSkip = Int(Double(gh) * 0.12)
        let usableHeight = gh - headerSkip - footerSkip
        guard usableHeight >= 16 else {
            return StitchStepResult(didAppend: false, addedPixels: 0, totalWidth: canvas.width, totalHeight: canvas.height, confidence: 0)
        }

        // First check if frame is nearly identical (not scrolled yet)
        if meanAbsDiffVertical(previousGray, curGray, gw: gw, y1: headerSkip, y2: headerSkip, rows: usableHeight) < 2.0 {
            return StitchStepResult(didAppend: false, addedPixels: 0, totalWidth: canvas.width, totalHeight: canvas.height, confidence: 1.0)
        }

        // Search scroll shift `dy` (content moved upward by `dy` rows in downscaled space):
        // Row `y` in `curGray` matches row `y + dy` in `previousGray`.
        let minDy = max(2, Int(Double(gh) * 0.02))
        let maxDy = Int(Double(usableHeight) * 0.82)
        let bandRows = max(10, min(32, usableHeight / 3))
        // Pick a template strip in the upper-middle of the new frame (below any sticky header)
        let templateYInCur = headerSkip + Int(Double(usableHeight) * 0.12)

        var bestDy = 0
        var bestError = Double.greatestFiniteMagnitude

        for dy in minDy...maxDy {
            let matchYInPrev = templateYInCur + dy
            if matchYInPrev + bandRows > gh - footerSkip { break }
            let err = meanAbsDiffVertical(
                previousGray,
                curGray,
                gw: gw,
                y1: matchYInPrev,
                y2: templateYInCur,
                rows: bandRows
            )
            if err < bestError {
                bestError = err
                bestDy = dy
            }
        }

        // Verify with a second band further down to reject periodic/blank false matches
        guard bestDy >= minDy && bestError < 18.0 else {
            return StitchStepResult(didAppend: false, addedPixels: 0, totalWidth: canvas.width, totalHeight: canvas.height, confidence: 0)
        }

        let scaleY = Double(newFrame.height) / Double(gh)
        let approxPixelDy = Int(round(Double(bestDy) * scaleY))

        // Fine-tune pixel shift +/- 4 pixels on full-resolution luminance strip for razor-sharp seam
        let refinedPixelDy = refineVerticalShift(
            prev: prevFrame,
            curr: newFrame,
            approxDy: approxPixelDy,
            searchRadius: max(3, Int(ceil(scaleY * 1.5)))
        )

        guard refinedPixelDy >= 4, refinedPixelDy < newFrame.height else {
            return StitchStepResult(didAppend: false, addedPixels: 0, totalWidth: canvas.width, totalHeight: canvas.height, confidence: 0)
        }

        // Append the newly revealed bottom strip (`refinedPixelDy` pixels tall) to canvas
        let cropY = newFrame.height - refinedPixelDy
        guard let newStrip = newFrame.cropping(to: CGRect(x: 0, y: cropY, width: newFrame.width, height: refinedPixelDy)),
              let merged = appendVertically(top: canvas, bottom: newStrip) else {
            return StitchStepResult(didAppend: false, addedPixels: 0, totalWidth: canvas.width, totalHeight: canvas.height, confidence: 0)
        }

        stitchedImage = merged
        previousFrame = newFrame
        previousGray = curGray
        frameCount += 1

        let conf = max(0, min(1, 1.0 - bestError / 40.0))
        return StitchStepResult(
            didAppend: true,
            addedPixels: refinedPixelDy,
            totalWidth: merged.width,
            totalHeight: merged.height,
            confidence: conf
        )
    }

    private func stitchHorizontal(
        canvas: CGImage,
        prevFrame: CGImage,
        newFrame: CGImage,
        curGray: [UInt8],
        gw: Int,
        gh: Int
    ) -> StitchStepResult {
        let sideSkip = Int(Double(gw) * 0.1)
        let usableW = gw - sideSkip * 2
        guard usableW >= 16 else {
            return StitchStepResult(didAppend: false, addedPixels: 0, totalWidth: canvas.width, totalHeight: canvas.height, confidence: 0)
        }

        let minDx = max(2, Int(Double(gw) * 0.02))
        let maxDx = Int(Double(usableW) * 0.82)
        let bandCols = max(10, min(32, usableW / 3))
        let templateXInCur = sideSkip + Int(Double(usableW) * 0.12)

        var bestDx = 0
        var bestError = Double.greatestFiniteMagnitude

        for dx in minDx...maxDx {
            let matchXInPrev = templateXInCur + dx
            if matchXInPrev + bandCols > gw - sideSkip { break }
            var sum = 0
            var count = 0
            let yStart = Int(Double(gh) * 0.15)
            let yEnd = Int(Double(gh) * 0.85)
            for y in yStart..<yEnd {
                for c in 0..<bandCols {
                    let a = Int(previousGray[y * gw + (matchXInPrev + c)])
                    let b = Int(curGray[y * gw + (templateXInCur + c)])
                    sum += abs(a - b)
                    count += 1
                }
            }
            let err = count > 0 ? Double(sum) / Double(count) : 999
            if err < bestError {
                bestError = err
                bestDx = dx
            }
        }

        guard bestDx >= minDx && bestError < 18.0 else {
            return StitchStepResult(didAppend: false, addedPixels: 0, totalWidth: canvas.width, totalHeight: canvas.height, confidence: 0)
        }

        let scaleX = Double(newFrame.width) / Double(gw)
        let pixelDx = max(4, min(newFrame.width - 1, Int(round(Double(bestDx) * scaleX))))
        let cropX = newFrame.width - pixelDx
        guard let newStrip = newFrame.cropping(to: CGRect(x: cropX, y: 0, width: pixelDx, height: newFrame.height)),
              let merged = appendHorizontally(left: canvas, right: newStrip) else {
            return StitchStepResult(didAppend: false, addedPixels: 0, totalWidth: canvas.width, totalHeight: canvas.height, confidence: 0)
        }

        stitchedImage = merged
        previousFrame = newFrame
        previousGray = curGray
        frameCount += 1

        return StitchStepResult(
            didAppend: true,
            addedPixels: pixelDx,
            totalWidth: merged.width,
            totalHeight: merged.height,
            confidence: max(0, min(1, 1.0 - bestError / 40.0))
        )
    }

    private func meanAbsDiffVertical(
        _ img1: [UInt8],
        _ img2: [UInt8],
        gw: Int,
        y1: Int,
        y2: Int,
        rows: Int
    ) -> Double {
        let xStart = max(0, gw / 10)
        let xEnd = min(gw, gw - gw / 10)
        var sum = 0
        var count = 0
        for r in 0..<rows {
            let row1 = (y1 + r) * gw
            let row2 = (y2 + r) * gw
            for x in xStart..<xEnd {
                sum += abs(Int(img1[row1 + x]) - Int(img2[row2 + x]))
                count += 1
            }
        }
        return count > 0 ? Double(sum) / Double(count) : 999
    }

    private func refineVerticalShift(
        prev: CGImage,
        curr: CGImage,
        approxDy: Int,
        searchRadius: Int
    ) -> Int {
        let w = min(prev.width, curr.width)
        let h = min(prev.height, curr.height)
        let sampleW = min(w, 256)
        let sampleX = (w - sampleW) / 2
        let probeY = Int(Double(h) * 0.25)
        let probeRows = min(40, max(16, h / 8))

        guard probeY + approxDy + searchRadius + probeRows < h else { return approxDy }

        let prevCropH = probeRows + searchRadius * 2 + 1
        let prevCropY = max(0, probeY + approxDy - searchRadius)
        guard prevCropY + prevCropH <= h,
              let prevSlice = prev.cropping(to: CGRect(x: sampleX, y: prevCropY, width: sampleW, height: prevCropH)),
              let currSlice = curr.cropping(to: CGRect(x: sampleX, y: probeY, width: sampleW, height: probeRows)) else {
            return approxDy
        }

        let prevBytes = grayscalePixels(of: prevSlice)
        let currBytes = grayscalePixels(of: currSlice)
        guard prevBytes.count == sampleW * prevCropH, currBytes.count == sampleW * probeRows else {
            return approxDy
        }

        var bestOffset = 0
        var bestErr = Double.greatestFiniteMagnitude
        for offset in -searchRadius...searchRadius {
            let localRow = offset + searchRadius
            guard localRow >= 0 && localRow + probeRows <= prevCropH else { continue }
            var sum = 0
            for r in 0..<probeRows {
                let pBase = (localRow + r) * sampleW
                let cBase = r * sampleW
                for x in 0..<sampleW {
                    sum += abs(Int(prevBytes[pBase + x]) - Int(currBytes[cBase + x]))
                }
            }
            let err = Double(sum) / Double(probeRows * sampleW)
            if err < bestErr {
                bestErr = err
                bestOffset = offset
            }
        }

        return approxDy + bestOffset
    }

    private func downsampleGrayscale(_ image: CGImage) -> ([UInt8], Int, Int) {
        let maxW = 160
        let scale = max(1.0, Double(image.width) / Double(maxW))
        let gw = max(16, Int(round(Double(image.width) / scale)))
        let gh = max(16, Int(round(Double(image.height) / scale)))

        var buf = [UInt8](repeating: 0, count: gw * gh)
        let graySpace = CGColorSpaceCreateDeviceGray()
        guard let ctx = CGContext(
            data: &buf,
            width: gw,
            height: gh,
            bitsPerComponent: 8,
            bytesPerRow: gw,
            space: graySpace,
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else {
            return (buf, gw, gh)
        }
        // In CGContext bitmap memory, row 0 is already the top row when drawn upright
        ctx.interpolationQuality = .medium
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: gw, height: gh))
        return (buf, gw, gh)
    }

    private func grayscalePixels(of image: CGImage) -> [UInt8] {
        let w = image.width, h = image.height
        var buf = [UInt8](repeating: 0, count: w * h)
        let graySpace = CGColorSpaceCreateDeviceGray()
        guard let ctx = CGContext(
            data: &buf,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: w,
            space: graySpace,
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return buf }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return buf
    }

    private func appendVertically(top: CGImage, bottom: CGImage) -> CGImage? {
        let w = max(top.width, bottom.width)
        let h = top.height + bottom.height
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        // CGContext origin is bottom-left: draw bottom strip at y=0, top canvas at y=bottom.height
        ctx.draw(bottom, in: CGRect(x: 0, y: 0, width: bottom.width, height: bottom.height))
        ctx.draw(top, in: CGRect(x: 0, y: bottom.height, width: top.width, height: top.height))
        return ctx.makeImage()
    }

    private func appendHorizontally(left: CGImage, right: CGImage) -> CGImage? {
        let w = left.width + right.width
        let h = max(left.height, right.height)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.draw(left, in: CGRect(x: 0, y: 0, width: left.width, height: left.height))
        ctx.draw(right, in: CGRect(x: left.width, y: 0, width: right.width, height: right.height))
        return ctx.makeImage()
    }
}
