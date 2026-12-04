import AppKit
import SwiftUI
import KachaCore

public enum CaptureOverlayOutcome {
    case copy(CGImage, [AnnotationItem])
    case save(CGImage, ExportImageFormat, [AnnotationItem])
    case pin(CGImage, CGRect, [AnnotationItem])
    case ocr(CGImage)
    case proAI(CGImage, ProAITaskMode)
    case beautify(CGImage)
    case startLongCapture(CGRect, NSScreen)
    case startRecording(CGRect, NSScreen)
    case copiedColor(String)
    case cancelled
}

public enum CaptureInitialPurpose {
    case standard
    case longCapture
    case record
    case quickOCR
}

private final class CaptureOverlayPanel: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

public final class CaptureOverlayController: NSObject {
    private var window: CaptureOverlayPanel?
    private var overlayView: CaptureOverlayCanvasView?
    private let snapshot: DisplayCaptureSnapshot
    private let purpose: CaptureInitialPurpose
    private let completion: (CaptureOverlayOutcome) -> Void

    public init(
        snapshot: DisplayCaptureSnapshot,
        purpose: CaptureInitialPurpose = .standard,
        completion: @escaping (CaptureOverlayOutcome) -> Void
    ) {
        self.snapshot = snapshot
        self.purpose = purpose
        self.completion = completion
        super.init()
    }

    @MainActor
    public func show() {
        let frame = snapshot.screen.frame
        let win = CaptureOverlayPanel(
            contentRect: frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        win.level = .screenSaver
        win.isOpaque = true
        win.backgroundColor = .black
        win.hasShadow = false
        win.acceptsMouseMovedEvents = true
        win.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        let view = CaptureOverlayCanvasView(
            frame: CGRect(origin: .zero, size: frame.size),
            snapshot: snapshot,
            purpose: purpose
        ) { [weak self] outcome in
            self?.finish(with: outcome)
        }

        win.contentView = view
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        win.makeFirstResponder(view)

        self.window = win
        self.overlayView = view
    }

    @MainActor
    public func close() {
        window?.orderOut(nil)
        window = nil
        overlayView = nil
    }

    @MainActor
    private func finish(with outcome: CaptureOverlayOutcome) {
        close()
        completion(outcome)
    }
}

private enum ResizeHandle: CaseIterable {
    case topLeft, top, topRight, right, bottomRight, bottom, bottomLeft, left
}

private final class CaptureOverlayCanvasView: NSView, NSTextFieldDelegate {
    private let snapshot: DisplayCaptureSnapshot
    private let purpose: CaptureInitialPurpose
    private let onComplete: (CaptureOverlayOutcome) -> Void

    private let document = AnnotationDocument()
    private let toolbarState = CaptureToolbarState()
    private var toolbarHost: NSHostingView<FloatingToolbarView>?

    // Selection state (in view coordinates, origin bottom-left)
    private var selectionRect: CGRect?
    private var hoveredWindow: DetectedWindowInfo?
    private var cursorPoint: CGPoint = .zero
    private var colorFormatIndex: Int = 0

    // Interaction state
    private enum InteractionMode {
        case idle
        case selecting(origin: CGPoint)
        case movingSelection(startPoint: CGPoint, initialRect: CGRect)
        case resizingSelection(handle: ResizeHandle, startPoint: CGPoint, initialRect: CGRect)
        case drawingAnnotation(AnnotationItem)
        case draggingAnnotation(id: UUID, lastImgPoint: CGPoint)
    }
    private var interaction: InteractionMode = .idle
    private var selectedAnnotationID: UUID?
    private var activeTextField: NSTextField?
    private var pendingTextImageOrigin: CGPoint?

    // Cached rendered cropped image for smooth 60fps preview (especially after smart erase / mosaic / blur)
    private var cachedCroppedBase: CGImage?
    private var cachedCropRect: CGRect = .zero
    private var cachedRenderedSelection: CGImage?
    private var isCacheDirty: Bool = true

    private var trackingAreaRef: NSTrackingArea?

    init(
        frame: NSRect,
        snapshot: DisplayCaptureSnapshot,
        purpose: CaptureInitialPurpose,
        onComplete: @escaping (CaptureOverlayOutcome) -> Void
    ) {
        self.snapshot = snapshot
        self.purpose = purpose
        self.onComplete = onComplete
        super.init(frame: frame)

        setupToolbarCallbacks()
        if let screenMouse = window?.mouseLocationOutsideOfEventStream {
            cursorPoint = screenMouse
        } else {
            let globalMouse = NSEvent.mouseLocation
            cursorPoint = CGPoint(
                x: globalMouse.x - snapshot.screen.frame.minX,
                y: globalMouse.y - snapshot.screen.frame.minY
            )
        }
        updateHoveredWindow(at: cursorPoint)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var acceptsFirstResponder: Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingAreaRef { removeTrackingArea(existing) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.activeAlways, .mouseMoved, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingAreaRef = area
    }

    private func setupToolbarCallbacks() {
        toolbarState.onSelectTool = { [weak self] _ in
            self?.commitActiveTextField()
        }
        toolbarState.onUndo = { [weak self] in
            guard let self else { return }
            if self.document.undo() {
                self.invalidateRenderCache()
                self.syncUndoState()
                self.needsDisplay = true
            }
        }
        toolbarState.onRedo = { [weak self] in
            guard let self else { return }
            if self.document.redo() {
                self.invalidateRenderCache()
                self.syncUndoState()
                self.needsDisplay = true
            }
        }
        toolbarState.onAutoPrivacyRedact = { [weak self] in
            self?.runAutoPrivacyRedaction()
        }
        toolbarState.onBeautify = { [weak self] in
            guard let self, let img = self.renderFinalImage() else { return }
            self.onComplete(.beautify(img))
        }
        toolbarState.onOCR = { [weak self] in
            guard let self, let img = self.renderFinalImage() else { return }
            self.onComplete(.ocr(img))
        }
        toolbarState.onProAI = { [weak self] mode in
            guard let self, let img = self.renderFinalImage() else { return }
            self.onComplete(.proAI(img, mode))
        }
        toolbarState.onLongCapture = { [weak self] in
            guard let self, let sel = self.selectionRect else { return }
            self.onComplete(.startLongCapture(self.toGlobalScreenRect(sel), self.snapshot.screen))
        }
        toolbarState.onStartRecording = { [weak self] in
            guard let self, let sel = self.selectionRect else { return }
            self.onComplete(.startRecording(self.toGlobalScreenRect(sel), self.snapshot.screen))
        }
        toolbarState.onPin = { [weak self] in
            guard let self, let sel = self.selectionRect, let img = self.renderFinalImage() else { return }
            self.onComplete(.pin(img, self.toGlobalScreenRect(sel), self.document.items))
        }
        toolbarState.onSave = { [weak self] fmt in
            guard let self, let img = self.renderFinalImage() else { return }
            self.onComplete(.save(img, fmt, self.document.items))
        }
        toolbarState.onCopy = { [weak self] in
            guard let self, let img = self.renderFinalImage() else { return }
            self.onComplete(.copy(img, self.document.items))
        }
        toolbarState.onCancel = { [weak self] in
            self?.onComplete(.cancelled)
        }
    }

    private func syncUndoState() {
        toolbarState.canUndo = document.canUndo
        toolbarState.canRedo = document.canRedo
    }

    private func invalidateRenderCache() {
        isCacheDirty = true
    }

    // MARK: - Coordinate Conversion

    private func viewPointToImagePixel(_ pt: CGPoint, inside selRect: CGRect) -> CGPoint {
        let scaleX = CGFloat(snapshot.image.width) / bounds.width
        let scaleY = CGFloat(snapshot.image.height) / bounds.height
        // Relative to top-left of selectionRect
        let relX = (pt.x - selRect.minX) * scaleX
        let relY = (selRect.maxY - pt.y) * scaleY
        return CGPoint(x: relX, y: relY)
    }

    private func cropRectInImagePixels(for selRect: CGRect) -> CGRect {
        let scaleX = CGFloat(snapshot.image.width) / bounds.width
        let scaleY = CGFloat(snapshot.image.height) / bounds.height
        let x = max(0, Int(round(selRect.minX * scaleX)))
        let y = max(0, Int(round((bounds.height - selRect.maxY) * scaleY)))
        let w = min(snapshot.image.width - x, max(2, Int(round(selRect.width * scaleX))))
        let h = min(snapshot.image.height - y, max(2, Int(round(selRect.height * scaleY))))
        return CGRect(x: x, y: y, width: w, height: h)
    }

    private func toGlobalScreenRect(_ viewRect: CGRect) -> CGRect {
        CGRect(
            x: snapshot.screen.frame.minX + viewRect.minX,
            y: snapshot.screen.frame.minY + viewRect.minY,
            width: viewRect.width,
            height: viewRect.height
        )
    }

    private func ensureCroppedBase(for selRect: CGRect) -> CGImage? {
        let pxRect = cropRectInImagePixels(for: selRect)
        if cachedCroppedBase == nil || cachedCropRect != pxRect {
            cachedCroppedBase = snapshot.image.cropping(to: pxRect)
            cachedCropRect = pxRect
            isCacheDirty = true
        }
        return cachedCroppedBase
    }

    private func renderFinalImage() -> CGImage? {
        commitActiveTextField()
        guard let sel = selectionRect, let base = ensureCroppedBase(for: sel) else { return nil }
        return ImageRenderer.renderAnnotated(base: base, annotations: document.items)
    }

    private func runAutoPrivacyRedaction() {
        guard let sel = selectionRect, let base = ensureCroppedBase(for: sel) else { return }
        toolbarState.isRedactingPrivacy = true
        let privacyCfg = ConfigStore.shared.config.privacy
        let langs = ConfigStore.shared.config.ocrLanguages

        Task {
            do {
                let matches = try await PrivacyRedactor.shared.detectSensitiveRegions(
                    in: base,
                    config: privacyCfg,
                    ocrLanguages: langs
                )
                await MainActor.run {
                    self.toolbarState.isRedactingPrivacy = false
                    if matches.isEmpty {
                        HUDToast.shared.show("未检测到敏感隐私信息", icon: "checkmark.shield")
                    } else {
                        let annotations = PrivacyRedactor.shared.makeAnnotations(from: matches, style: privacyCfg.redactionStyle)
                        self.document.addBatch(annotations)
                        self.invalidateRenderCache()
                        self.syncUndoState()
                        self.needsDisplay = true
                        HUDToast.shared.show("已自动打码 \(matches.count) 处敏感信息", icon: "shield.lefthalf.filled")
                    }
                }
            } catch {
                await MainActor.run {
                    self.toolbarState.isRedactingPrivacy = false
                    HUDToast.shared.show("隐私检测失败", icon: "exclamationmark.triangle")
                }
            }
        }
    }

    // MARK: - Toolbar Layout

    private func showOrUpdateToolbar() {
        guard let sel = selectionRect, sel.width >= 10, sel.height >= 10 else {
            toolbarHost?.removeFromSuperview()
            toolbarHost = nil
            return
        }

        if toolbarHost == nil {
            let host = NSHostingView(rootView: FloatingToolbarView(state: toolbarState))
            addSubview(host)
            toolbarHost = host
        }
        guard let host = toolbarHost else { return }
        let fitSize = host.fittingSize
        let margin: CGFloat = 10

        var x = sel.midX - fitSize.width * 0.5
        x = max(margin, min(bounds.width - fitSize.width - margin, x))

        var y = sel.minY - fitSize.height - 10
        if y < margin {
            // Put above selection if room, else dock inside bottom of screen
            let aboveY = sel.maxY + 10
            if aboveY + fitSize.height <= bounds.height - margin {
                y = aboveY
            } else {
                y = margin + 8
            }
        }
        host.frame = CGRect(origin: CGPoint(x: x, y: y), size: fitSize)
    }

    // MARK: - Mouse & Keyboard Events

    override func mouseMoved(with event: NSEvent) {
        cursorPoint = convert(event.locationInWindow, from: nil)
        if selectionRect == nil {
            updateHoveredWindow(at: cursorPoint)
        }
        needsDisplay = true
    }

    private func updateHoveredWindow(at pt: CGPoint) {
        guard ConfigStore.shared.config.enableSmartWindowSnap else {
            hoveredWindow = nil
            return
        }
        // Pick smallest/frontmost window containing cursor
        hoveredWindow = snapshot.windows.first(where: { $0.screenLocalFrame.contains(pt) })
    }

    override func mouseDown(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        cursorPoint = pt
        commitActiveTextField()

        // Double click inside selection copies immediately
        if event.clickCount == 2, let sel = selectionRect, sel.contains(pt), toolbarState.activeTool == .select {
            if let img = renderFinalImage() {
                onComplete(.copy(img, document.items))
            }
            return
        }

        // If no selection yet -> start drag selection (or click-snap on mouseUp)
        guard let sel = selectionRect else {
            interaction = .selecting(origin: pt)
            toolbarHost?.isHidden = true
            needsDisplay = true
            return
        }

        // Check resize handles first
        if let handle = hitTestResizeHandle(pt, in: sel) {
            interaction = .resizingSelection(handle: handle, startPoint: pt, initialRect: sel)
            toolbarHost?.isHidden = true
            return
        }

        if sel.contains(pt) {
            let tool = toolbarState.activeTool
            if tool == .select {
                let imgPt = viewPointToImagePixel(pt, inside: sel)
                if let hit = document.hitTest(point: imgPt) {
                    selectedAnnotationID = hit.id
                    document.pushUndoSnapshot()
                    syncUndoState()
                    interaction = .draggingAnnotation(id: hit.id, lastImgPoint: imgPt)
                    needsDisplay = true
                } else {
                    selectedAnnotationID = nil
                    interaction = .movingSelection(startPoint: pt, initialRect: sel)
                    toolbarHost?.isHidden = true
                }
            } else if tool == .text {
                beginInlineTextInput(atViewPoint: pt, inside: sel)
            } else if tool == .stepNumber {
                let imgPt = viewPointToImagePixel(pt, inside: sel)
                let item = AnnotationItem(
                    kind: .stepNumber,
                    startPoint: imgPt,
                    color: toolbarState.activeColor,
                    strokeWidth: toolbarState.strokeWidth,
                    stepNumber: document.nextStepNumber
                )
                document.add(item)
                invalidateRenderCache()
                syncUndoState()
                needsDisplay = true
            } else {
                let imgPt = viewPointToImagePixel(pt, inside: sel)
                let item = AnnotationItem(
                    kind: tool,
                    rect: CGRect(origin: imgPt, size: .zero),
                    startPoint: imgPt,
                    endPoint: imgPt,
                    points: [imgPt],
                    color: toolbarState.activeColor,
                    strokeWidth: toolbarState.strokeWidth,
                    isFilled: toolbarState.isFilled
                )
                interaction = .drawingAnnotation(item)
                needsDisplay = true
            }
        } else {
            // Clicking outside starts a fresh selection
            document.clear()
            syncUndoState()
            selectedAnnotationID = nil
            selectionRect = nil
            interaction = .selecting(origin: pt)
            toolbarHost?.isHidden = true
            needsDisplay = true
        }
    }

    override func mouseDragged(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        cursorPoint = pt

        switch interaction {
        case .selecting(let origin):
            let rect = CGRect(
                x: min(origin.x, pt.x),
                y: min(origin.y, pt.y),
                width: abs(pt.x - origin.x),
                height: abs(pt.y - origin.y)
            ).intersection(bounds)
            selectionRect = rect
            invalidateRenderCache()
            needsDisplay = true

        case .movingSelection(let startPt, let initRect):
            let dx = pt.x - startPt.x
            let dy = pt.y - startPt.y
            var moved = initRect.offsetBy(dx: dx, dy: dy)
            moved.origin.x = max(0, min(bounds.width - moved.width, moved.origin.x))
            moved.origin.y = max(0, min(bounds.height - moved.height, moved.origin.y))
            selectionRect = moved
            invalidateRenderCache()
            needsDisplay = true

        case .resizingSelection(let handle, let startPt, let initRect):
            let dx = pt.x - startPt.x
            let dy = pt.y - startPt.y
            selectionRect = resizedRect(initRect, handle: handle, dx: dx, dy: dy).intersection(bounds)
            invalidateRenderCache()
            needsDisplay = true

        case .drawingAnnotation(var item):
            guard let sel = selectionRect else { return }
            let imgPt = viewPointToImagePixel(pt, inside: sel)
            switch item.kind {
            case .rectangle, .ellipse, .mosaic, .blur, .redactSolid:
                let start = item.startPoint.cgPoint
                let r = CGRect(
                    x: min(start.x, imgPt.x),
                    y: min(start.y, imgPt.y),
                    width: abs(imgPt.x - start.x),
                    height: abs(imgPt.y - start.y)
                )
                item.rect = SerializableRect(r)
                item.endPoint = SerializablePoint(imgPt)
            case .arrow, .line:
                item.endPoint = SerializablePoint(imgPt)
            case .freehand, .highlighter, .smartErase:
                item.points.append(SerializablePoint(imgPt))
            default:
                break
            }
            interaction = .drawingAnnotation(item)
            needsDisplay = true

        case .draggingAnnotation(let id, let lastImgPt):
            guard let sel = selectionRect else { return }
            let curImgPt = viewPointToImagePixel(pt, inside: sel)
            if var item = document.items.first(where: { $0.id == id }) {
                item.translate(dx: Double(curImgPt.x - lastImgPt.x), dy: Double(curImgPt.y - lastImgPt.y))
                document.update(item, recordUndo: false)
                interaction = .draggingAnnotation(id: id, lastImgPoint: curImgPt)
                invalidateRenderCache()
                needsDisplay = true
            }

        case .idle:
            break
        }
    }

    override func mouseUp(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        cursorPoint = pt

        switch interaction {
        case .selecting(let origin):
            let dragDist = hypot(pt.x - origin.x, pt.y - origin.y)
            if dragDist < 6, let win = hoveredWindow {
                selectionRect = win.screenLocalFrame
            } else if let sel = selectionRect, sel.width < 8 || sel.height < 8 {
                selectionRect = hoveredWindow?.screenLocalFrame
            }
            interaction = .idle
            invalidateRenderCache()

            // Direct mode dispatch for quick capture shortcuts (Long Capture / Record / Quick OCR)
            if let sel = selectionRect {
                switch purpose {
                case .longCapture:
                    onComplete(.startLongCapture(toGlobalScreenRect(sel), snapshot.screen))
                    return
                case .record:
                    onComplete(.startRecording(toGlobalScreenRect(sel), snapshot.screen))
                    return
                case .quickOCR:
                    if let img = renderFinalImage() {
                        onComplete(.ocr(img))
                        return
                    }
                case .standard:
                    break
                }
            }
            showOrUpdateToolbar()
            toolbarHost?.isHidden = false
            needsDisplay = true

        case .movingSelection, .resizingSelection:
            interaction = .idle
            showOrUpdateToolbar()
            toolbarHost?.isHidden = false
            needsDisplay = true

        case .drawingAnnotation(let item):
            interaction = .idle
            let hasSize: Bool
            switch item.kind {
            case .rectangle, .ellipse, .mosaic, .blur, .redactSolid:
                hasSize = item.rect.width >= 3 && item.rect.height >= 3
            case .arrow, .line:
                hasSize = hypot(item.endPoint.x - item.startPoint.x, item.endPoint.y - item.startPoint.y) >= 4
            default:
                hasSize = !item.points.isEmpty
            }
            if hasSize {
                document.add(item)
                invalidateRenderCache()
                syncUndoState()
            }
            needsDisplay = true

        case .draggingAnnotation:
            interaction = .idle
            needsDisplay = true

        case .idle:
            break
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        // Right click resets selection if one exists, else cancels capture
        if selectionRect != nil {
            selectionRect = nil
            document.clear()
            syncUndoState()
            toolbarHost?.removeFromSuperview()
            toolbarHost = nil
            needsDisplay = true
        } else {
            onComplete(.cancelled)
        }
    }

    override func keyDown(with event: NSEvent) {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)

        if event.keyCode == 53 { // Escape
            if activeTextField != nil {
                activeTextField?.removeFromSuperview()
                activeTextField = nil
                pendingTextImageOrigin = nil
                window?.makeFirstResponder(self)
                return
            }
            onComplete(.cancelled)
            return
        }

        // Pre-selection color picker hotkeys: Tab = cycle format, C = copy color
        if selectionRect == nil {
            if event.keyCode == 48 { // Tab
                colorFormatIndex = (colorFormatIndex + 1) % ColorFormatMode.allCases.count
                needsDisplay = true
                return
            }
            if event.charactersIgnoringModifiers?.lowercased() == "c" {
                if let formatted = currentCursorColorString() {
                    ExportService.copyTextToPasteboard(formatted)
                    onComplete(.copiedColor(formatted))
                }
                return
            }
        }

        // Selection active shortcuts
        if flags.contains(.command) && event.charactersIgnoringModifiers?.lowercased() == "z" {
            if flags.contains(.shift) {
                toolbarState.onRedo?()
            } else {
                toolbarState.onUndo?()
            }
            return
        }
        if flags.contains(.command) && event.charactersIgnoringModifiers?.lowercased() == "c" {
            toolbarState.onCopy?()
            return
        }
        if flags.contains(.command) && event.charactersIgnoringModifiers?.lowercased() == "s" {
            toolbarState.onSave?(ConfigStore.shared.config.defaultExportFormat)
            return
        }
        if event.keyCode == 36 || event.keyCode == 76 { // Return / Enter
            toolbarState.onCopy?()
            return
        }
        if event.charactersIgnoringModifiers?.lowercased() == "p", selectionRect != nil, activeTextField == nil {
            toolbarState.onPin?()
            return
        }
        if event.keyCode == 51 || event.keyCode == 117 { // Delete / Forward Delete
            if let id = selectedAnnotationID {
                document.remove(id: id)
                selectedAnnotationID = nil
                invalidateRenderCache()
                syncUndoState()
                needsDisplay = true
                return
            }
        }

        // Arrow key micro-nudge selection
        if var sel = selectionRect {
            let step: CGFloat = flags.contains(.shift) ? 10 : 1
            var moved = true
            switch event.keyCode {
            case 123: sel.origin.x = max(0, sel.origin.x - step)
            case 124: sel.origin.x = min(bounds.width - sel.width, sel.origin.x + step)
            case 126: sel.origin.y = min(bounds.height - sel.height, sel.origin.y + step)
            case 125: sel.origin.y = max(0, sel.origin.y - step)
            default: moved = false
            }
            if moved {
                selectionRect = sel
                invalidateRenderCache()
                showOrUpdateToolbar()
                needsDisplay = true
                return
            }
        }
    }

    // MARK: - Inline Text Tool

    private func beginInlineTextInput(atViewPoint pt: CGPoint, inside sel: CGRect) {
        commitActiveTextField()
        pendingTextImageOrigin = viewPointToImagePixel(pt, inside: sel)

        let field = NSTextField(frame: NSRect(x: pt.x, y: pt.y - 16, width: 220, height: 30))
        field.placeholderString = "输入文字，回车确认..."
        field.font = NSFont.systemFont(ofSize: 16, weight: .semibold)
        field.textColor = toolbarState.activeColor.nsColor
        field.backgroundColor = NSColor(calibratedWhite: 0.08, alpha: 0.82)
        field.isBezeled = true
        field.bezelStyle = .roundedBezel
        field.focusRingType = .none
        field.delegate = self
        addSubview(field)
        window?.makeFirstResponder(field)
        activeTextField = field
    }

    private func commitActiveTextField() {
        guard let field = activeTextField else { return }
        let text = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let origin = pendingTextImageOrigin
        field.removeFromSuperview()
        activeTextField = nil
        pendingTextImageOrigin = nil
        window?.makeFirstResponder(self)

        if !text.isEmpty, let imgPt = origin {
            let scale = CGFloat(snapshot.image.width) / bounds.width
            let item = AnnotationItem(
                kind: .text,
                startPoint: imgPt,
                color: toolbarState.activeColor,
                strokeWidth: toolbarState.strokeWidth,
                isFilled: true,
                text: text,
                fontSize: Double(16.0 * scale)
            )
            document.add(item)
            invalidateRenderCache()
            syncUndoState()
            needsDisplay = true
        }
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(insertNewline(_:)) {
            commitActiveTextField()
            return true
        }
        if commandSelector == #selector(cancelOperation(_:)) {
            activeTextField?.removeFromSuperview()
            activeTextField = nil
            pendingTextImageOrigin = nil
            window?.makeFirstResponder(self)
            return true
        }
        return false
    }

    // MARK: - Resize Handle Helpers

    private func handlePoints(for sel: CGRect) -> [(ResizeHandle, CGPoint)] {
        [
            (.topLeft, CGPoint(x: sel.minX, y: sel.maxY)),
            (.top, CGPoint(x: sel.midX, y: sel.maxY)),
            (.topRight, CGPoint(x: sel.maxX, y: sel.maxY)),
            (.right, CGPoint(x: sel.maxX, y: sel.midY)),
            (.bottomRight, CGPoint(x: sel.maxX, y: sel.minY)),
            (.bottom, CGPoint(x: sel.midX, y: sel.minY)),
            (.bottomLeft, CGPoint(x: sel.minX, y: sel.minY)),
            (.left, CGPoint(x: sel.minX, y: sel.midY))
        ]
    }

    private func hitTestResizeHandle(_ pt: CGPoint, in sel: CGRect) -> ResizeHandle? {
        for (handle, center) in handlePoints(for: sel) {
            if hypot(pt.x - center.x, pt.y - center.y) <= 9 {
                return handle
            }
        }
        return nil
    }

    private func resizedRect(_ r: CGRect, handle: ResizeHandle, dx: CGFloat, dy: CGFloat) -> CGRect {
        var minX = r.minX, maxX = r.maxX, minY = r.minY, maxY = r.maxY
        switch handle {
        case .topLeft:     minX += dx; maxY += dy
        case .top:         maxY += dy
        case .topRight:    maxX += dx; maxY += dy
        case .right:       maxX += dx
        case .bottomRight: maxX += dx; minY += dy
        case .bottom:      minY += dy
        case .bottomLeft:  minX += dx; minY += dy
        case .left:        minX += dx
        }
        let w = max(12, abs(maxX - minX))
        let h = max(12, abs(maxY - minY))
        return CGRect(x: min(minX, maxX), y: min(minY, maxY), width: w, height: h)
    }

    // MARK: - Drawing

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }

        // 1. Frozen full-screen screenshot
        ctx.draw(snapshot.image, in: bounds)

        // 2. Dim mask outside active selection or hovered window
        ctx.saveGState()
        ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 0.44))
        if let sel = selectionRect {
            let path = CGMutablePath()
            path.addRect(bounds)
            path.addRect(sel)
            ctx.addPath(path)
            ctx.fillPath(using: .evenOdd)
        } else if let hover = hoveredWindow {
            let path = CGMutablePath()
            path.addRect(bounds)
            path.addRect(hover.screenLocalFrame)
            ctx.addPath(path)
            ctx.fillPath(using: .evenOdd)
        } else {
            ctx.fill(bounds)
        }
        ctx.restoreGState()

        // 3. If selection exists: draw rendered annotations, border, handles & dimension badge
        if let sel = selectionRect, sel.width >= 2, sel.height >= 2 {
            if let base = ensureCroppedBase(for: sel) {
                var liveItems = document.items
                var isDrawingNow = false
                if case .drawingAnnotation(let draft) = interaction {
                    liveItems.append(draft)
                    isDrawingNow = true
                }

                if isDrawingNow {
                    let preview = ImageRenderer.renderAnnotated(base: base, annotations: liveItems)
                    ctx.draw(preview, in: sel)
                } else {
                    if isCacheDirty || cachedRenderedSelection == nil {
                        cachedRenderedSelection = ImageRenderer.renderAnnotated(base: base, annotations: document.items)
                        isCacheDirty = false
                    }
                    if let cached = cachedRenderedSelection {
                        ctx.draw(cached, in: sel)
                    }
                }
            }

            // Luminous double-layered precision selection border
            ctx.saveGState()
            ctx.setStrokeColor(CGColor(srgbRed: 0.39, green: 0.40, blue: 0.96, alpha: 0.32))
            ctx.setLineWidth(5.0)
            ctx.stroke(sel)
            ctx.setStrokeColor(CGColor(srgbRed: 0.49, green: 0.51, blue: 0.99, alpha: 0.98))
            ctx.setLineWidth(1.8)
            ctx.stroke(sel)
            ctx.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.65))
            ctx.setLineWidth(0.75)
            ctx.stroke(sel.insetBy(dx: 1, dy: 1))

            // Subtle rule-of-thirds composition guides while actively resizing/selecting
            if case .selecting = interaction {
                drawRuleOfThirds(in: sel, ctx: ctx)
            } else if case .resizingSelection = interaction {
                drawRuleOfThirds(in: sel, ctx: ctx)
            }

            // 8 refined circular resize handles with soft shadow
            for (_, center) in handlePoints(for: sel) {
                let hr = CGRect(x: center.x - 4.5, y: center.y - 4.5, width: 9, height: 9)
                ctx.saveGState()
                ctx.setShadow(offset: CGSize(width: 0, height: -1), blur: 4, color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.45))
                ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
                ctx.fillEllipse(in: hr)
                ctx.restoreGState()
                ctx.setStrokeColor(CGColor(srgbRed: 0.39, green: 0.40, blue: 0.96, alpha: 0.98))
                ctx.setLineWidth(1.6)
                ctx.strokeEllipse(in: hr)
            }
            ctx.restoreGState()

            // Dimension badge above top-left of selection
            let pxRect = cropRectInImagePixels(for: sel)
            let dimText = "\(Int(pxRect.width)) × \(Int(pxRect.height)) px"
            drawPillBadge(text: dimText, nearTopLeftOf: sel)
        } else {
            // Smart Window Snap translucent wash + luminous rounded border
            if let hover = hoveredWindow {
                ctx.saveGState()
                let snapPath = CGPath(roundedRect: hover.screenLocalFrame, cornerWidth: 8, cornerHeight: 8, transform: nil)
                ctx.setFillColor(CGColor(srgbRed: 0.39, green: 0.40, blue: 0.96, alpha: 0.08))
                ctx.addPath(snapPath)
                ctx.fillPath()
                ctx.setStrokeColor(CGColor(srgbRed: 0.38, green: 0.72, blue: 1.0, alpha: 0.34))
                ctx.setLineWidth(6.0)
                ctx.addPath(snapPath)
                ctx.strokePath()
                ctx.setStrokeColor(CGColor(srgbRed: 0.45, green: 0.76, blue: 1.0, alpha: 0.96))
                ctx.setLineWidth(2.0)
                ctx.addPath(snapPath)
                ctx.strokePath()
                ctx.restoreGState()

                let label = hover.ownerName.isEmpty
                    ? "点击吸附窗口 · 拖拽自定义区域"
                    : "\(hover.ownerName)  ·  \(Int(hover.screenLocalFrame.width)) × \(Int(hover.screenLocalFrame.height))"
                drawPillBadge(text: label, nearTopLeftOf: hover.screenLocalFrame)
            }

            // Mode hint banner at top center
            let modeHint: String
            switch purpose {
            case .standard: modeHint = "点击吸附窗口或拖拽框选 · C 复制色值 · Tab 切换颜色格式 (HEX/OKLCH/Tailwind) · Esc 退出"
            case .longCapture: modeHint = "框选要滚动截长图的区域"
            case .record: modeHint = "框选要录制动图/视频的区域（支持键鼠轨迹与双向裁剪）"
            case .quickOCR: modeHint = "框选区域立即进行离线 OCR 与条码识别"
            }
            drawTopHintBanner(modeHint)

            // Pixel Magnifier Loupe + Developer Color Inspector
            if ConfigStore.shared.config.showMagnifierInCapture {
                drawMagnifierLoupe(ctx: ctx)
            }
        }
    }

    private func drawPillBadge(text: String, nearTopLeftOf rect: CGRect) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 11.5, weight: .semibold),
            .foregroundColor: NSColor.white
        ]
        let nsStr = text as NSString
        let sz = nsStr.size(withAttributes: attrs)
        let padX: CGFloat = 9, padY: CGFloat = 4
        let bw = sz.width + padX * 2
        let bh = sz.height + padY * 2
        let bx = max(8, min(bounds.width - bw - 8, rect.minX))
        var by = rect.maxY + 8
        if by + bh > bounds.height - 8 { by = max(8, rect.maxY - bh - 8) }

        let bgRect = CGRect(x: bx, y: by, width: bw, height: bh)
        let path = NSBezierPath(roundedRect: bgRect, xRadius: 6, yRadius: 6)
        NSColor(calibratedWhite: 0.08, alpha: 0.86).setFill()
        path.fill()
        NSColor.white.withAlphaComponent(0.18).setStroke()
        path.lineWidth = 1
        path.stroke()

        nsStr.draw(at: CGPoint(x: bx + padX, y: by + padY), withAttributes: attrs)
    }

    private func drawTopHintBanner(_ text: String) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12.5, weight: .medium),
            .foregroundColor: NSColor.white
        ]
        let nsStr = text as NSString
        let sz = nsStr.size(withAttributes: attrs)
        let bw = sz.width + 28
        let bh = sz.height + 14
        let bg = CGRect(x: (bounds.width - bw) * 0.5, y: bounds.height - bh - 26, width: bw, height: bh)
        let path = NSBezierPath(roundedRect: bg, xRadius: bh * 0.5, yRadius: bh * 0.5)
        NSColor(calibratedRed: 0.09, green: 0.09, blue: 0.13, alpha: 0.86).setFill()
        path.fill()
        NSColor.white.withAlphaComponent(0.2).setStroke()
        path.stroke()
        nsStr.draw(at: CGPoint(x: bg.minX + 14, y: bg.minY + 7), withAttributes: attrs)
    }

    private func currentCursorColor() -> (pixelX: Int, pixelY: Int, color: InspectedColor)? {
        let scaleX = CGFloat(snapshot.image.width) / bounds.width
        let scaleY = CGFloat(snapshot.image.height) / bounds.height
        let px = max(0, min(snapshot.image.width - 1, Int(round(cursorPoint.x * scaleX))))
        let py = max(0, min(snapshot.image.height - 1, Int(round((bounds.height - cursorPoint.y) * scaleY))))
        guard let color = ColorInspector.samplePixel(in: snapshot.image, x: px, y: py) else { return nil }
        return (px, py, color)
    }

    private func currentCursorColorString() -> String? {
        guard let info = currentCursorColor() else { return nil }
        let mode = ColorFormatMode.allCases[colorFormatIndex % ColorFormatMode.allCases.count]
        return mode.format(info.color)
    }

    private func drawRuleOfThirds(in rect: CGRect, ctx: CGContext) {
        guard rect.width >= 90, rect.height >= 90 else { return }
        ctx.saveGState()
        ctx.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.22))
        ctx.setLineWidth(0.75)
        ctx.setLineDash(phase: 0, lengths: [4, 4])
        for i in 1...2 {
            let fx = rect.minX + rect.width * CGFloat(i) / 3.0
            ctx.beginPath(); ctx.move(to: CGPoint(x: fx, y: rect.minY)); ctx.addLine(to: CGPoint(x: fx, y: rect.maxY)); ctx.strokePath()
            let fy = rect.minY + rect.height * CGFloat(i) / 3.0
            ctx.beginPath(); ctx.move(to: CGPoint(x: rect.minX, y: fy)); ctx.addLine(to: CGPoint(x: rect.maxX, y: fy)); ctx.strokePath()
        }
        ctx.restoreGState()
    }

    private func drawMagnifierLoupe(ctx: CGContext) {
        guard let info = currentCursorColor() else { return }
        let loupeW: CGFloat = 178
        let loupeH: CGFloat = 190
        let previewH: CGFloat = 112

        var lx = cursorPoint.x + 24
        var ly = cursorPoint.y - loupeH - 24
        if lx + loupeW > bounds.width - 12 { lx = cursorPoint.x - loupeW - 24 }
        if ly < 12 { ly = cursorPoint.y + 24 }

        let cardRect = CGRect(x: lx, y: ly, width: loupeW, height: loupeH)
        let cardPath = NSBezierPath(roundedRect: cardRect, xRadius: 12, yRadius: 12)

        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -8), blur: 24, color: CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.55))
        NSColor(calibratedRed: 0.06, green: 0.07, blue: 0.11, alpha: 0.94).setFill()
        cardPath.fill()
        ctx.restoreGState()

        // Magnified 13x9 pixel crop around cursor with subtle pixel grid lines
        let sampleCols = 13
        let sampleRows = 9
        let sx = max(0, min(snapshot.image.width - sampleCols, info.pixelX - sampleCols / 2))
        let sy = max(0, min(snapshot.image.height - sampleRows, info.pixelY - sampleRows / 2))
        let previewRect = CGRect(x: cardRect.minX + 7, y: cardRect.maxY - previewH - 7, width: loupeW - 14, height: previewH)

        if let patch = snapshot.image.cropping(to: CGRect(x: sx, y: sy, width: sampleCols, height: sampleRows)) {
            ctx.saveGState()
            let clip = CGPath(roundedRect: previewRect, cornerWidth: 8, cornerHeight: 8, transform: nil)
            ctx.addPath(clip)
            ctx.clip()
            ctx.interpolationQuality = .none
            ctx.draw(patch, in: previewRect)

            // Crisp micro pixel grid lines
            let cellW = previewRect.width / CGFloat(sampleCols)
            let cellH = previewRect.height / CGFloat(sampleRows)
            ctx.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.12))
            ctx.setLineWidth(0.5)
            for c in 1..<sampleCols {
                let x = previewRect.minX + CGFloat(c) * cellW
                ctx.beginPath(); ctx.move(to: CGPoint(x: x, y: previewRect.minY)); ctx.addLine(to: CGPoint(x: x, y: previewRect.maxY)); ctx.strokePath()
            }
            for r in 1..<sampleRows {
                let y = previewRect.minY + CGFloat(r) * cellH
                ctx.beginPath(); ctx.move(to: CGPoint(x: previewRect.minX, y: y)); ctx.addLine(to: CGPoint(x: previewRect.maxX, y: y)); ctx.strokePath()
            }

            // Double-ring glowing center pixel reticle
            let centerBox = CGRect(
                x: previewRect.minX + CGFloat(sampleCols / 2) * cellW,
                y: previewRect.minY + CGFloat(sampleRows / 2) * cellH,
                width: cellW,
                height: cellH
            )
            ctx.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.95))
            ctx.setLineWidth(2.4)
            ctx.stroke(centerBox.insetBy(dx: -1, dy: -1))
            ctx.setStrokeColor(CGColor(srgbRed: 0.39, green: 0.40, blue: 0.96, alpha: 1))
            ctx.setLineWidth(1.5)
            ctx.stroke(centerBox)
            ctx.restoreGState()
        }

        // Info footer below pixel grid
        let mode = ColorFormatMode.allCases[colorFormatIndex % ColorFormatMode.allCases.count]
        let formatted = mode.format(info.color)

        let swatchRect = CGRect(x: cardRect.minX + 9, y: cardRect.minY + 46, width: 16, height: 16)
        let swatchPath = NSBezierPath(roundedRect: swatchRect, xRadius: 4, yRadius: 4)
        NSColor(srgbRed: CGFloat(info.color.r) / 255, green: CGFloat(info.color.g) / 255, blue: CGFloat(info.color.b) / 255, alpha: 1).setFill()
        swatchPath.fill()
        NSColor.white.withAlphaComponent(0.65).setStroke()
        swatchPath.lineWidth = 1
        swatchPath.stroke()

        let valAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 10.5, weight: .bold),
            .foregroundColor: NSColor.white
        ]
        (formatted as NSString).draw(at: CGPoint(x: swatchRect.maxX + 7, y: cardRect.minY + 47), withAttributes: valAttrs)

        // Mode chip + Pixel coordinates
        let modeAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 9.5, weight: .semibold),
            .foregroundColor: NSColor(srgbRed: 0.50, green: 0.84, blue: 0.99, alpha: 1)
        ]
        let coordAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 9.5, weight: .regular),
            .foregroundColor: NSColor.white.withAlphaComponent(0.68)
        ]
        (mode.rawValue as NSString).draw(at: CGPoint(x: cardRect.minX + 9, y: cardRect.minY + 26), withAttributes: modeAttrs)
        ("X \(info.pixelX) · Y \(info.pixelY)" as NSString).draw(at: CGPoint(x: cardRect.minX + 68, y: cardRect.minY + 26), withAttributes: coordAttrs)

        // Subtle keycap micro-hints
        let hintAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 9.0, weight: .medium),
            .foregroundColor: NSColor.white.withAlphaComponent(0.48)
        ]
        ("C 复制色值   ·   Tab 切换格式" as NSString).draw(at: CGPoint(x: cardRect.minX + 9, y: cardRect.minY + 8), withAttributes: hintAttrs)

        NSColor.white.withAlphaComponent(0.24).setStroke()
        cardPath.lineWidth = 1
        cardPath.stroke()
    }
}
