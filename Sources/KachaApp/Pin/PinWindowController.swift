import AppKit
import SwiftUI
import KachaCore

public protocol PinWindowActionDelegate: AnyObject {
    @MainActor func pinDidRequestOCR(_ image: CGImage)
    @MainActor func pinDidRequestProAI(_ image: CGImage, mode: ProAITaskMode, pinController: PinWindowController)
    @MainActor func pinDidRequestBeautify(_ image: CGImage)
    @MainActor func pinDidRequestSave(_ image: CGImage, format: ExportImageFormat)
    @MainActor func pinDidRequestDiff(source: PinWindowController, target: PinWindowController)
    @MainActor func pinDidClose(_ pinController: PinWindowController)
}

private final class PinPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

public final class PinWindowController: NSObject {
    public let id = UUID()
    public private(set) var originalImage: CGImage
    public private(set) var currentImage: CGImage
    private var translatedImage: CGImage?
    private var showingTranslation = false

    private var panel: PinPanel?
    private var contentView: PinCanvasView?
    private var logicalBaseSize: NSSize
    private var zoomScale: CGFloat = 1.0
    private var currentOpacity: CGFloat = 1.0
    private var isCollapsed = false
    private var expandedFrame: NSRect = .zero
    public private(set) var isClickThrough = false
    private var isGrayscale = false

    public weak var actionDelegate: PinWindowActionDelegate?

    @MainActor
    public init(image: CGImage, initialScreenRect: CGRect?) {
        self.originalImage = image
        self.currentImage = image

        let scale = NSScreen.main?.backingScaleFactor ?? 2.0
        let baseW = max(80, CGFloat(image.width) / scale)
        let baseH = max(60, CGFloat(image.height) / scale)
        if let rect = initialScreenRect, rect.width >= 40, rect.height >= 40 {
            self.logicalBaseSize = rect.size
        } else {
            // Fit nicely inside screen
            let maxW: CGFloat = 760
            let maxH: CGFloat = 600
            let ratio = min(1.0, min(maxW / baseW, maxH / baseH))
            self.logicalBaseSize = NSSize(width: baseW * ratio, height: baseH * ratio)
        }
        super.init()
        setupWindow(initialScreenRect: initialScreenRect)
    }

    @MainActor
    private func setupWindow(initialScreenRect: CGRect?) {
        let frame: NSRect
        if let rect = initialScreenRect {
            frame = rect
        } else {
            let visible = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
            frame = NSRect(
                x: visible.midX - logicalBaseSize.width * 0.5,
                y: visible.midY - logicalBaseSize.height * 0.5,
                width: logicalBaseSize.width,
                height: logicalBaseSize.height
            )
        }

        let p = PinPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.level = .floating
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.isMovableByWindowBackground = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        let view = PinCanvasView(frame: CGRect(origin: .zero, size: frame.size), controller: self)
        p.contentView = view
        p.orderFrontRegardless()

        self.panel = p
        self.contentView = view
        self.expandedFrame = frame
    }

    @MainActor
    public func show() {
        panel?.orderFrontRegardless()
    }

    @MainActor
    public func hide() {
        panel?.orderOut(nil)
    }

    @MainActor
    public func close() {
        panel?.orderOut(nil)
        panel = nil
        actionDelegate?.pinDidClose(self)
    }

    @MainActor
    public func setClickThrough(_ enabled: Bool) {
        isClickThrough = enabled
        panel?.ignoresMouseEvents = enabled
        if enabled {
            setOpacity(min(currentOpacity, 0.72))
            HUDToast.shared.show("贴图已开启鼠标穿透（可在菜单栏恢复交互）", icon: "hand.raised.slash")
        } else {
            setOpacity(1.0)
        }
        contentView?.needsDisplay = true
    }

    @MainActor
    public func applyInPlaceTranslation(_ translatedCG: CGImage) {
        self.translatedImage = translatedCG
        self.showingTranslation = true
        self.currentImage = translatedCG
        self.contentView?.needsDisplay = true
        HUDToast.shared.show("已在贴图内就地替换译文（右键可切换原文）", icon: "globe")
    }

    @MainActor
    public func updateImage(_ newImage: CGImage) {
        self.originalImage = newImage
        self.currentImage = newImage
        self.showingTranslation = false
        self.contentView?.needsDisplay = true
    }

    @MainActor
    fileprivate func toggleOriginalVsTranslation() {
        guard let trans = translatedImage else { return }
        showingTranslation.toggle()
        currentImage = showingTranslation ? trans : originalImage
        contentView?.needsDisplay = true
    }

    @MainActor
    fileprivate func adjustZoom(delta: CGFloat) {
        guard let panel, !isCollapsed else { return }
        let factor: CGFloat = delta > 0 ? 1.07 : 0.93
        let nextZoom = max(0.2, min(5.0, zoomScale * factor))
        zoomScale = nextZoom

        let newSize = NSSize(
            width: max(60, logicalBaseSize.width * zoomScale),
            height: max(45, logicalBaseSize.height * zoomScale)
        )
        let oldFrame = panel.frame
        let newOrigin = NSPoint(
            x: oldFrame.midX - newSize.width * 0.5,
            y: oldFrame.midY - newSize.height * 0.5
        )
        panel.setFrame(NSRect(origin: newOrigin, size: newSize), display: true)
    }

    @MainActor
    fileprivate func adjustOpacity(delta: CGFloat) {
        let next = max(0.15, min(1.0, currentOpacity + (delta > 0 ? 0.06 : -0.06)))
        setOpacity(next)
    }

    @MainActor
    fileprivate func setOpacity(_ value: CGFloat) {
        currentOpacity = max(0.15, min(1.0, value))
        panel?.alphaValue = currentOpacity
    }

    @MainActor
    fileprivate func resetZoom() {
        zoomScale = 1.0
        guard let panel else { return }
        let old = panel.frame
        let newFrame = NSRect(
            x: old.midX - logicalBaseSize.width * 0.5,
            y: old.midY - logicalBaseSize.height * 0.5,
            width: logicalBaseSize.width,
            height: logicalBaseSize.height
        )
        panel.setFrame(newFrame, display: true)
    }

    @MainActor
    fileprivate func toggleCollapse() {
        guard let panel else { return }
        if !isCollapsed {
            expandedFrame = panel.frame
            isCollapsed = true
            let thumbW: CGFloat = 86
            let thumbH: CGFloat = max(56, thumbW * (logicalBaseSize.height / max(1, logicalBaseSize.width)))
            let collapsedRect = NSRect(
                x: expandedFrame.minX,
                y: expandedFrame.maxY - min(90, thumbH),
                width: thumbW,
                height: min(90, thumbH)
            )
            panel.setFrame(collapsedRect, display: true, animate: true)
        } else {
            isCollapsed = false
            panel.setFrame(expandedFrame, display: true, animate: true)
        }
    }

    @MainActor
    fileprivate func rotate90() {
        currentImage = Self.rotateImage90Clockwise(currentImage)
        originalImage = Self.rotateImage90Clockwise(originalImage)
        logicalBaseSize = NSSize(width: logicalBaseSize.height, height: logicalBaseSize.width)
        if let panel {
            let old = panel.frame
            let newW = logicalBaseSize.width * zoomScale
            let newH = logicalBaseSize.height * zoomScale
            panel.setFrame(
                NSRect(x: old.midX - newW * 0.5, y: old.midY - newH * 0.5, width: newW, height: newH),
                display: true
            )
        }
        contentView?.needsDisplay = true
    }

    @MainActor
    fileprivate func flipHorizontal() {
        currentImage = Self.flipImageHorizontally(currentImage)
        originalImage = Self.flipImageHorizontally(originalImage)
        contentView?.needsDisplay = true
    }

    @MainActor
    fileprivate func toggleGrayscale() {
        isGrayscale.toggle()
        contentView?.needsDisplay = true
    }

    fileprivate var displayImage: CGImage {
        guard isGrayscale else { return currentImage }
        let ci = CIImage(cgImage: currentImage)
        let filter = CIFilter(name: "CIColorControls")
        filter?.setValue(ci, forKey: kCIInputImageKey)
        filter?.setValue(0.0, forKey: kCIInputSaturationKey)
        if let out = filter?.outputImage,
           let cg = CIContext().createCGImage(out, from: ci.extent) {
            return cg
        }
        return currentImage
    }

    fileprivate var hasTranslationReady: Bool { translatedImage != nil }
    fileprivate var isShowingTranslation: Bool { showingTranslation }

    @MainActor
    fileprivate func buildContextMenu() -> NSMenu {
        let menu = NSMenu()

        menu.addItem(makeItem("复制图片 (⌘C)") {
            ExportService.copyImageToPasteboard(self.currentImage)
            HUDToast.shared.show("贴图已复制到剪贴板")
        })

        let saveMenu = NSMenu()
        for fmt in ExportImageFormat.allCases {
            saveMenu.addItem(makeItem(fmt.displayName) {
                self.actionDelegate?.pinDidRequestSave(self.currentImage, format: fmt)
            })
        }
        let saveRoot = NSMenuItem(title: "另存为...", action: nil, keyEquivalent: "")
        saveRoot.submenu = saveMenu
        menu.addItem(saveRoot)

        menu.addItem(.separator())

        menu.addItem(makeItem("离线 OCR / 条码识别") {
            self.actionDelegate?.pinDidRequestOCR(self.currentImage)
        })

        menu.addItem(makeItem("AI 截图翻译（支持就地替换贴图）") {
            self.actionDelegate?.pinDidRequestProAI(self.currentImage, mode: .translate, pinController: self)
        })

        if hasTranslationReady {
            menu.addItem(makeItem(isShowingTranslation ? "切换显示：原图" : "切换显示：就地译文") {
                self.toggleOriginalVsTranslation()
            })
        }

        let aiMenu = NSMenu()
        aiMenu.addItem(makeItem("文档转 Markdown / Word (Pro)") {
            self.actionDelegate?.pinDidRequestProAI(self.currentImage, mode: .documentMarkdown, pinController: self)
        })
        aiMenu.addItem(makeItem("表格识别导出 CSV / Excel (Pro)") {
            self.actionDelegate?.pinDidRequestProAI(self.currentImage, mode: .tableCSV, pinController: self)
        })
        aiMenu.addItem(makeItem("LaTeX 数学公式识别 (Pro)") {
            self.actionDelegate?.pinDidRequestProAI(self.currentImage, mode: .formulaLaTeX, pinController: self)
        })
        aiMenu.addItem(.separator())
        aiMenu.addItem(makeItem("问截图 AI 副驾驶") {
            self.actionDelegate?.pinDidRequestProAI(self.currentImage, mode: .askCopilot, pinController: self)
        })
        let aiRoot = NSMenuItem(title: "AI Pro 识别与副驾驶", action: nil, keyEquivalent: "")
        aiRoot.submenu = aiMenu
        menu.addItem(aiRoot)

        menu.addItem(makeItem("CleanShot 风格美化套壳") {
            self.actionDelegate?.pinDidRequestBeautify(self.currentImage)
        })

        // Developer innovation: Visual Diff against another open pin!
        let otherPins = PinManager.shared.pins.filter { $0.id != self.id }
        if !otherPins.isEmpty {
            let diffMenu = NSMenu()
            for (idx, other) in otherPins.enumerated() {
                diffMenu.addItem(makeItem("对比贴图 #\(idx + 1) (\(other.originalImage.width)×\(other.originalImage.height))") {
                    self.actionDelegate?.pinDidRequestDiff(source: self, target: other)
                })
            }
            let diffRoot = NSMenuItem(title: "视觉 Diff 对比另一张贴图", action: nil, keyEquivalent: "")
            diffRoot.submenu = diffMenu
            menu.addItem(diffRoot)
        }

        menu.addItem(.separator())

        menu.addItem(makeItem("顺时针旋转 90°") { self.rotate90() })
        menu.addItem(makeItem("水平镜像翻转") { self.flipHorizontal() })
        menu.addItem(makeItem(isGrayscale ? "退出灰度对照模式" : "灰度对照模式") { self.toggleGrayscale() })
        menu.addItem(makeItem("还原 100% 尺寸") { self.resetZoom() })

        let opacityMenu = NSMenu()
        for pct in [100, 80, 60, 40, 25] {
            opacityMenu.addItem(makeItem("\(pct)%") { self.setOpacity(CGFloat(pct) / 100.0) })
        }
        let opRoot = NSMenuItem(title: "不透明度（⌥+滚轮可调）", action: nil, keyEquivalent: "")
        opRoot.submenu = opacityMenu
        menu.addItem(opRoot)

        menu.addItem(makeItem(isClickThrough ? "关闭鼠标穿透" : "开启鼠标穿透（描图参考）") {
            self.setClickThrough(!self.isClickThrough)
        })

        menu.addItem(.separator())
        menu.addItem(makeItem("关闭贴图 (Esc)") { self.close() })

        return menu
    }

    private func makeItem(_ title: String, action: @escaping () -> Void) -> NSMenuItem {
        let item = ClosureMenuItem(title: title, closure: action)
        return item
    }

    private static func rotateImage90Clockwise(_ img: CGImage) -> CGImage {
        let w = img.height, h = img.width
        let space = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return img }
        ctx.translateBy(x: CGFloat(w) * 0.5, y: CGFloat(h) * 0.5)
        ctx.rotate(by: -.pi / 2)
        ctx.draw(img, in: CGRect(x: -CGFloat(img.width) * 0.5, y: -CGFloat(img.height) * 0.5, width: CGFloat(img.width), height: CGFloat(img.height)))
        return ctx.makeImage() ?? img
    }

    private static func flipImageHorizontally(_ img: CGImage) -> CGImage {
        let w = img.width, h = img.height
        let space = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return img }
        ctx.translateBy(x: CGFloat(w), y: 0)
        ctx.scaleBy(x: -1, y: 1)
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        return ctx.makeImage() ?? img
    }
}

private final class ClosureMenuItem: NSMenuItem {
    private let closure: () -> Void
    init(title: String, closure: @escaping () -> Void) {
        self.closure = closure
        super.init(title: title, action: #selector(invoke), keyEquivalent: "")
        self.target = self
    }
    required init(coder: NSCoder) { fatalError() }
    @objc private func invoke() { closure() }
}

private final class PinCanvasView: NSView {
    private weak var controller: PinWindowController?
    private var isHovering = false
    private var trackingAreaRef: NSTrackingArea?

    init(frame: NSRect, controller: PinWindowController) {
        self.controller = controller
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var acceptsFirstResponder: Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingAreaRef { removeTrackingArea(existing) }
        let area = NSTrackingArea(rect: bounds, options: [.activeAlways, .mouseEnteredAndExited, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingAreaRef = area
    }

    override func mouseEntered(with event: NSEvent) {
        isHovering = true
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovering = false
        needsDisplay = true
    }

    override func scrollWheel(with event: NSEvent) {
        guard let controller else { return }
        if event.modifierFlags.contains(.option) {
            controller.adjustOpacity(delta: event.scrollingDeltaY)
        } else {
            controller.adjustZoom(delta: event.scrollingDeltaY)
        }
    }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            controller?.toggleCollapse()
            return
        }
        super.mouseDown(with: event)
    }

    override func rightMouseDown(with event: NSEvent) {
        guard let controller else { return }
        let menu = controller.buildContextMenu()
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }

    override func keyDown(with event: NSEvent) {
        guard let controller else { return }
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if event.keyCode == 53 || (flags.contains(.command) && event.charactersIgnoringModifiers?.lowercased() == "w") {
            controller.close()
            return
        }
        if flags.contains(.command) && event.charactersIgnoringModifiers?.lowercased() == "c" {
            ExportService.copyImageToPasteboard(controller.currentImage)
            HUDToast.shared.show("贴图已复制到剪贴板")
            return
        }
        super.keyDown(with: event)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext, let controller else { return }
        let path = CGPath(roundedRect: bounds, cornerWidth: 6, cornerHeight: 6, transform: nil)
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        ctx.interpolationQuality = .high
        ctx.draw(controller.displayImage, in: bounds)
        ctx.restoreGState()

        // Crisp subtle hover/pin border
        ctx.saveGState()
        ctx.addPath(path)
        let borderColor = isHovering
            ? CGColor(red: 0.39, green: 0.40, blue: 0.96, alpha: 0.92)
            : CGColor(red: 1, green: 1, blue: 1, alpha: 0.25)
        ctx.setStrokeColor(borderColor)
        ctx.setLineWidth(isHovering ? 2.5 : 1.0)
        ctx.strokePath()
        ctx.restoreGState()
    }
}

public final class PinManager {
    public static let shared = PinManager()
    public private(set) var pins: [PinWindowController] = []
    public private(set) var arePinsHidden = false

    private init() {}

    @MainActor
    @discardableResult
    public func createPin(
        image: CGImage,
        screenRect: CGRect? = nil,
        delegate: PinWindowActionDelegate?
    ) -> PinWindowController {
        let ctrl = PinWindowController(image: image, initialScreenRect: screenRect)
        ctrl.actionDelegate = delegate
        pins.append(ctrl)
        arePinsHidden = false
        return ctrl
    }

    @MainActor
    public func removePin(_ ctrl: PinWindowController) {
        pins.removeAll { $0.id == ctrl.id }
    }

    @MainActor
    public func toggleHideAll() {
        arePinsHidden.toggle()
        for pin in pins {
            if arePinsHidden { pin.hide() } else { pin.show() }
        }
        HUDToast.shared.show(arePinsHidden ? "已隐藏全部 \(pins.count) 张贴图" : "已恢复显示全部贴图", icon: arePinsHidden ? "eye.slash" : "eye")
    }

    @MainActor
    public func disableAllClickThrough() {
        for pin in pins where pin.isClickThrough {
            pin.setClickThrough(false)
        }
        HUDToast.shared.show("已恢复全部穿透贴图交互", icon: "hand.tap")
    }

    @MainActor
    public func closeAll() {
        let snapshot = pins
        pins.removeAll()
        for pin in snapshot { pin.close() }
    }
}
