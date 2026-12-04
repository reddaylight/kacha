import AppKit
import SwiftUI
import KachaCore

@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate, PinWindowActionDelegate {
    private var statusItem: NSStatusItem?
    private var activeOverlay: CaptureOverlayController?
    private var activeLongCapture: LongCaptureController?
    private var activeRecorder: ScreenRecorderSession?

    // Keep controllers alive while their windows are open
    private let settingsController = SettingsWindowController()
    private let historyController = HistoryWindowController()
    private var openOCRControllers: [OCRResultWindowController] = []
    private var openProAIControllers: [ProAIWorkspaceWindowController] = []
    private var openBeautifyControllers: [BeautifyEditorWindowController] = []
    private var openDiffControllers: [VisualDiffWindowController] = []
    private var openRecEditorControllers: [RecordingEditorWindowController] = []

    public func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        setupStatusBarItem()
        registerGlobalHotkeys()

        NotificationCenter.default.addObserver(
            forName: .kachaConfigDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.registerGlobalHotkeys()
                self?.rebuildMenu()
            }
        }

        let capKey = ConfigStore.shared.config.captureShortcut.label
        HUDToast.shared.show("Kacha 咔嚓已就绪 · 按 \(capKey) 开始截屏", icon: "camera.aperture", duration: 2.4)
    }

    // MARK: - Menu Bar Setup

    private func setupStatusBarItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let btn = item.button {
            let img = NSImage(systemSymbolName: "camera.aperture", accessibilityDescription: "Kacha")
            img?.isTemplate = true
            btn.image = img
            btn.toolTip = "Kacha 咔嚓 — 开源截图 · 贴图 · OCR · AI Pro · 录屏"
        }
        statusItem = item
        rebuildMenu()
    }

    private func rebuildMenu() {
        let cfg = ConfigStore.shared.config
        let menu = NSMenu()

        let header = NSMenuItem(title: "Kacha 咔嚓 (Open Source Pro)", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(.separator())

        menu.addItem(makeActionItem("截屏与标注", shortcut: cfg.captureShortcut.label, icon: "viewfinder") {
            self.startCapture(purpose: .standard)
        })
        menu.addItem(makeActionItem("滚动长截图", shortcut: cfg.longCaptureShortcut.label, icon: "scroll") {
            self.startCapture(purpose: .longCapture)
        })
        menu.addItem(makeActionItem("区域录屏 / GIF / WebP", shortcut: cfg.recordShortcut.label, icon: "record.circle") {
            self.startCapture(purpose: .record)
        })
        menu.addItem(makeActionItem("快捷离线 OCR / 条码", shortcut: cfg.quickOCRShortcut.label, icon: "text.viewfinder") {
            self.startCapture(purpose: .quickOCR)
        })
        menu.addItem(makeActionItem("贴图剪贴板 (图片或文字)", shortcut: cfg.pinClipboardShortcut.label, icon: "pin.fill") {
            self.pinFromClipboard()
        })

        menu.addItem(.separator())

        let pinCount = PinManager.shared.pins.count
        menu.addItem(makeActionItem("显示 / 隐藏全部贴图 (\(pinCount))", shortcut: cfg.togglePinsShortcut.label, icon: "rectangle.stack") {
            PinManager.shared.toggleHideAll()
        })
        if pinCount >= 2 {
            menu.addItem(makeActionItem("视觉 Diff 对比最近 2 张贴图", shortcut: "", icon: "square.split.2x1") {
                let count = PinManager.shared.pins.count
                let a = PinManager.shared.pins[count - 2]
                let b = PinManager.shared.pins[count - 1]
                self.pinDidRequestDiff(source: a, target: b)
            })
        }
        if PinManager.shared.pins.contains(where: { $0.isClickThrough }) {
            menu.addItem(makeActionItem("恢复穿透贴图的鼠标交互", shortcut: "", icon: "hand.tap") {
                PinManager.shared.disableAllClickThrough()
                self.rebuildMenu()
            })
        }
        if pinCount > 0 {
            menu.addItem(makeActionItem("关闭全部贴图", shortcut: "", icon: "xmark.circle") {
                PinManager.shared.closeAll()
                self.rebuildMenu()
            })
        }

        menu.addItem(.separator())

        menu.addItem(makeActionItem("截图历史库 (OCR 全文检索)...", shortcut: "", icon: "clock.arrow.circlepath") {
            self.openHistory()
        })
        menu.addItem(makeActionItem("偏好设置与 AI 引擎配置...", shortcut: "⌘,", icon: "gearshape") {
            self.settingsController.show()
        })

        menu.addItem(.separator())
        menu.addItem(makeActionItem("退出 Kacha", shortcut: "⌘Q", icon: "power") {
            NSApp.terminate(nil)
        })

        statusItem?.menu = menu
    }

    private func makeActionItem(_ title: String, shortcut: String, icon: String, action: @escaping () -> Void) -> NSMenuItem {
        let displayTitle = shortcut.isEmpty ? title : "\(title)   \(shortcut)"
        let item = MenuClosureItem(title: displayTitle, closure: action)
        item.image = NSImage(systemSymbolName: icon, accessibilityDescription: title)
        return item
    }

    // MARK: - Global Hotkeys

    private func registerGlobalHotkeys() {
        let cfg = ConfigStore.shared.config
        let hm = HotkeyManager.shared
        hm.register(action: .capture, binding: cfg.captureShortcut) { [weak self] in
            Task { @MainActor in self?.startCapture(purpose: .standard) }
        }
        hm.register(action: .pinClipboard, binding: cfg.pinClipboardShortcut) { [weak self] in
            Task { @MainActor in self?.pinFromClipboard() }
        }
        hm.register(action: .longCapture, binding: cfg.longCaptureShortcut) { [weak self] in
            Task { @MainActor in self?.startCapture(purpose: .longCapture) }
        }
        hm.register(action: .record, binding: cfg.recordShortcut) { [weak self] in
            Task { @MainActor in self?.startCapture(purpose: .record) }
        }
        hm.register(action: .quickOCR, binding: cfg.quickOCRShortcut) { [weak self] in
            Task { @MainActor in self?.startCapture(purpose: .quickOCR) }
        }
        hm.register(action: .togglePins, binding: cfg.togglePinsShortcut) {
            Task { @MainActor in PinManager.shared.toggleHideAll() }
        }
    }

    // MARK: - Core Capture Flow

    public func startCapture(purpose: CaptureInitialPurpose) {
        if activeOverlay != nil { return }

        Task { [weak self] in
            guard let self else { return }
            do {
                let snapshot = try await ScreenCaptureService.shared.captureActiveDisplay()
                await MainActor.run {
                    let overlay = CaptureOverlayController(snapshot: snapshot, purpose: purpose) { [weak self] outcome in
                        Task { @MainActor in
                            self?.activeOverlay = nil
                            self?.handleOverlayOutcome(outcome)
                        }
                    }
                    self.activeOverlay = overlay
                    overlay.show()
                }
            } catch ScreenCaptureError.permissionDenied {
                await MainActor.run {
                    ScreenCaptureService.shared.showPermissionGuideAlert()
                }
            } catch {
                await MainActor.run {
                    HUDToast.shared.show(error.localizedDescription, icon: "exclamationmark.triangle")
                }
            }
        }
    }

    private func handleOverlayOutcome(_ outcome: CaptureOverlayOutcome) {
        switch outcome {
        case .cancelled:
            break
        case .copiedColor(let colorStr):
            HUDToast.shared.show("已复制色值: \(colorStr)", icon: "eyedropper.halffull")
        case .copy(let image, let annotations):
            ExportService.copyImageToPasteboard(image)
            HistoryStore.shared.saveCapture(image: image, annotations: annotations)
            if ConfigStore.shared.config.autoSaveToDiskOnCopy {
                _ = try? ExportService.saveToDefaultDirectory(image: image)
            }
            playShutterSoundIfEnabled()
            HUDToast.shared.show("截图已复制到剪贴板 (\(image.width)×\(image.height))")
        case .save(let image, let format, let annotations):
            HistoryStore.shared.saveCapture(image: image, annotations: annotations)
            saveImageWithPanel(image, format: format)
        case .pin(let image, let rect, let annotations):
            HistoryStore.shared.saveCapture(image: image, annotations: annotations)
            PinManager.shared.createPin(image: image, screenRect: rect, delegate: self)
            rebuildMenu()
            playShutterSoundIfEnabled()
        case .ocr(let image):
            HistoryStore.shared.saveCapture(image: image)
            openOCR(image)
        case .proAI(let image, let mode):
            HistoryStore.shared.saveCapture(image: image)
            openProAI(image: image, mode: mode, sourcePin: nil)
        case .beautify(let image):
            HistoryStore.shared.saveCapture(image: image)
            openBeautify(image)
        case .startLongCapture(let globalRect, let screen):
            startLongCapture(globalRect: globalRect, screen: screen)
        case .startRecording(let globalRect, let screen):
            startRecording(globalRect: globalRect, screen: screen)
        }
    }

    // MARK: - Pin From Clipboard (Images + Plain Text -> Crisp Pin Card!)

    public func pinFromClipboard() {
        if let cg = ExportService.readImageFromPasteboard() {
            PinManager.shared.createPin(image: cg, screenRect: nil, delegate: self)
            rebuildMenu()
            HUDToast.shared.show("已贴图剪贴板图片", icon: "pin.fill")
            return
        }
        if let text = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !text.isEmpty,
           let cardCG = renderTextPinCard(text) {
            PinManager.shared.createPin(image: cardCG, screenRect: nil, delegate: self)
            rebuildMenu()
            HUDToast.shared.show("已将剪贴板文字转为置顶贴图", icon: "doc.text.fill")
            return
        }
        HUDToast.shared.show("剪贴板中没有可贴图的图片或文字", icon: "clipboard")
    }

    private func renderTextPinCard(_ text: String) -> CGImage? {
        let maxW: CGFloat = 540
        let pad: CGFloat = 24
        let font = NSFont.systemFont(ofSize: 15, weight: .regular)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.white
        ]
        let nsText = String(text.prefix(2400)) as NSString
        let bounds = nsText.boundingRect(
            with: CGSize(width: maxW - pad * 2, height: 800),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: attrs
        )
        let scale: CGFloat = 2.0
        let cardW = Int(ceil((min(maxW, max(220, bounds.width + pad * 2))) * scale))
        let cardH = Int(ceil((min(820, max(72, bounds.height + pad * 2))) * scale))

        let space = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil, width: cardW, height: cardH, bitsPerComponent: 8, bytesPerRow: 0,
            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.scaleBy(x: scale, y: scale)
        let logicalW = CGFloat(cardW) / scale
        let logicalH = CGFloat(cardH) / scale

        ctx.setFillColor(CGColor(red: 0.11, green: 0.12, blue: 0.15, alpha: 0.96))
        ctx.fill(CGRect(x: 0, y: 0, width: logicalW, height: logicalH))

        ctx.translateBy(x: 0, y: logicalH)
        ctx.scaleBy(x: 1, y: -1)
        let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: true)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = nsCtx
        nsText.draw(
            with: CGRect(x: pad, y: pad, width: logicalW - pad * 2, height: logicalH - pad * 2),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: attrs
        )
        NSGraphicsContext.restoreGraphicsState()
        return ctx.makeImage()
    }

    // MARK: - Long Capture & Recording

    private func startLongCapture(globalRect: CGRect, screen: NSScreen) {
        let controller = LongCaptureController(globalRect: globalRect, screen: screen) { [weak self] image, action in
            Task { @MainActor in
                self?.activeLongCapture = nil
                guard let self, let image else { return }
                switch action {
                case .cancel:
                    break
                case .copy:
                    ExportService.copyImageToPasteboard(image)
                    HistoryStore.shared.saveCapture(image: image)
                    self.playShutterSoundIfEnabled()
                    HUDToast.shared.show("长截图已复制 (\(image.width)×\(image.height))", icon: "scroll")
                case .pin:
                    HistoryStore.shared.saveCapture(image: image)
                    PinManager.shared.createPin(image: image, screenRect: nil, delegate: self)
                    self.rebuildMenu()
                case .beautify:
                    HistoryStore.shared.saveCapture(image: image)
                    self.openBeautify(image)
                case .savePDF:
                    HistoryStore.shared.saveCapture(image: image)
                    self.saveImageWithPanel(image, format: .pdf)
                }
            }
        }
        activeLongCapture = controller
        controller.start()
    }

    private func startRecording(globalRect: CGRect, screen: NSScreen) {
        let session = ScreenRecorderSession(globalRect: globalRect, screen: screen) { [weak self] videoURL in
            Task { @MainActor in
                self?.activeRecorder = nil
                guard let self, let url = videoURL else { return }
                let editor = RecordingEditorWindowController()
                self.openRecEditorControllers.append(editor)
                editor.show(videoURL: url)
            }
        }
        activeRecorder = session
        session.start()
    }

    // MARK: - Feature Windows

    private func openOCR(_ image: CGImage) {
        let ctrl = OCRResultWindowController()
        openOCRControllers.append(ctrl)
        ctrl.show(image: image) { [weak self] img, mode in
            self?.openProAI(image: img, mode: mode, sourcePin: nil)
        }
    }

    private func openProAI(image: CGImage, mode: ProAITaskMode, sourcePin: PinWindowController?) {
        let ctrl = ProAIWorkspaceWindowController()
        openProAIControllers.append(ctrl)
        ctrl.show(
            image: image,
            initialMode: mode,
            sourcePin: sourcePin,
            onPinImage: { [weak self] img in
                guard let self else { return }
                PinManager.shared.createPin(image: img, screenRect: nil, delegate: self)
                self.rebuildMenu()
            },
            onOpenSettings: { [weak self] in
                self?.settingsController.show()
            }
        )
    }

    private func openBeautify(_ image: CGImage) {
        let ctrl = BeautifyEditorWindowController()
        openBeautifyControllers.append(ctrl)
        ctrl.show(
            image: image,
            onPin: { [weak self] img in
                guard let self else { return }
                PinManager.shared.createPin(image: img, screenRect: nil, delegate: self)
                self.rebuildMenu()
            },
            onSave: { [weak self] img, fmt in
                self?.saveImageWithPanel(img, format: fmt)
            }
        )
    }

    private func openHistory() {
        historyController.show(
            onPin: { [weak self] img in
                guard let self else { return }
                PinManager.shared.createPin(image: img, screenRect: nil, delegate: self)
                self.rebuildMenu()
            },
            onProAI: { [weak self] img, mode in
                self?.openProAI(image: img, mode: mode, sourcePin: nil)
            },
            onBeautify: { [weak self] img in
                self?.openBeautify(img)
            },
            onSave: { [weak self] img, fmt in
                self?.saveImageWithPanel(img, format: fmt)
            }
        )
    }

    private func saveImageWithPanel(_ image: CGImage, format: ExportImageFormat) {
        let panel = NSSavePanel()
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        panel.nameFieldStringValue = "Kacha_\(formatter.string(from: Date())).\(format.fileExtension)"
        if panel.runModal() == .OK, let url = panel.url {
            do {
                let data = try ExportService.encode(image: image, format: format)
                try data.write(to: url, options: .atomic)
                HUDToast.shared.show("已保存至 \(url.lastPathComponent)")
            } catch {
                HUDToast.shared.show("保存失败: \(error.localizedDescription)", icon: "exclamationmark.triangle")
            }
        }
    }

    private func playShutterSoundIfEnabled() {
        guard ConfigStore.shared.config.playShutterSound else { return }
        NSSound(named: NSSound.Name("Pop"))?.play()
    }

    // MARK: - PinWindowActionDelegate

    public func pinDidRequestOCR(_ image: CGImage) {
        openOCR(image)
    }

    public func pinDidRequestProAI(_ image: CGImage, mode: ProAITaskMode, pinController: PinWindowController) {
        openProAI(image: image, mode: mode, sourcePin: pinController)
    }

    public func pinDidRequestBeautify(_ image: CGImage) {
        openBeautify(image)
    }

    public func pinDidRequestSave(_ image: CGImage, format: ExportImageFormat) {
        saveImageWithPanel(image, format: format)
    }

    public func pinDidRequestDiff(source: PinWindowController, target: PinWindowController) {
        let ctrl = VisualDiffWindowController()
        openDiffControllers.append(ctrl)
        ctrl.show(imageA: source.currentImage, imageB: target.currentImage)
    }

    public func pinDidClose(_ pinController: PinWindowController) {
        PinManager.shared.removePin(pinController)
        rebuildMenu()
    }
}

private final class MenuClosureItem: NSMenuItem {
    private let closure: () -> Void
    init(title: String, closure: @escaping () -> Void) {
        self.closure = closure
        super.init(title: title, action: #selector(invoke), keyEquivalent: "")
        self.target = self
    }
    required init(coder: NSCoder) { fatalError() }
    @objc private func invoke() { closure() }
}
