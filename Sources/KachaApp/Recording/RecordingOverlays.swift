import AppKit
import SwiftUI
@preconcurrency import AVFoundation
import KachaCore

// MARK: - 1. Keystroke HUD & Mouse Click Ripple Overlay (Included inside ScreenCaptureKit recording!)

public final class RecordingEffectsOverlayController {
    private var effectsWindow: NSWindow?
    private var effectsView: RecordingEffectsCanvasView?
    private var keyMonitor: Any?
    private var mouseMonitor: Any?
    private let globalRect: CGRect

    public var showKeystrokes: Bool
    public var showMouseClicks: Bool

    public init(globalRect: CGRect, showKeystrokes: Bool, showMouseClicks: Bool) {
        self.globalRect = globalRect
        self.showKeystrokes = showKeystrokes
        self.showMouseClicks = showMouseClicks
    }

    @MainActor
    public func start() {
        let win = NSWindow(
            contentRect: globalRect,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        win.level = .floating
        win.isOpaque = false
        win.backgroundColor = .clear
        win.ignoresMouseEvents = true
        win.hasShadow = false
        win.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        let view = RecordingEffectsCanvasView(frame: CGRect(origin: .zero, size: globalRect.size))
        win.contentView = view
        win.orderFrontRegardless()
        self.effectsWindow = win
        self.effectsView = view

        keyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.showKeystrokes else { return }
            let formatted = Self.formatKeyEvent(event)
            guard !formatted.isEmpty else { return }
            DispatchQueue.main.async {
                self.effectsView?.pushKeystroke(formatted)
            }
        }

        mouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self, self.showMouseClicks else { return }
            let screenPt = NSEvent.mouseLocation
            guard self.globalRect.contains(screenPt) else { return }
            let localPt = CGPoint(x: screenPt.x - self.globalRect.minX, y: screenPt.y - self.globalRect.minY)
            let isRight = (event.type == .rightMouseDown)
            DispatchQueue.main.async {
                self.effectsView?.pushClickRipple(at: localPt, isRightClick: isRight)
            }
        }
    }

    @MainActor
    public func stop() {
        if let km = keyMonitor { NSEvent.removeMonitor(km); keyMonitor = nil }
        if let mm = mouseMonitor { NSEvent.removeMonitor(mm); mouseMonitor = nil }
        effectsView?.stopAnimationTimer()
        effectsWindow?.orderOut(nil)
        effectsWindow = nil
        effectsView = nil
    }

    private static func formatKeyEvent(_ event: NSEvent) -> String {
        var parts: [String] = []
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags.contains(.control) { parts.append("⌃") }
        if flags.contains(.option) { parts.append("⌥") }
        if flags.contains(.shift) { parts.append("⇧") }
        if flags.contains(.command) { parts.append("⌘") }

        let keyName: String
        switch event.keyCode {
        case 36, 76: keyName = "↵"
        case 48: keyName = "⇥"
        case 49: keyName = "Space"
        case 51: keyName = "⌫"
        case 53: keyName = "Esc"
        case 123: keyName = "←"
        case 124: keyName = "→"
        case 125: keyName = "↓"
        case 126: keyName = "↑"
        default:
            let raw = (event.charactersIgnoringModifiers ?? "").trimmingCharacters(in: .controlCharacters)
            keyName = raw.isEmpty ? "" : raw.uppercased()
        }
        guard !keyName.isEmpty else { return "" }
        parts.append(keyName)
        return parts.joined(separator: " ")
    }
}

private final class RecordingEffectsCanvasView: NSView {
    private struct ClickRipple {
        let point: CGPoint
        let startTime: CFTimeInterval
        let isRightClick: Bool
    }

    private var ripples: [ClickRipple] = []
    private var recentKeystrokes: [(text: String, time: CFTimeInterval)] = []
    private var animTimer: Timer?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        animTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    func stopAnimationTimer() {
        animTimer?.invalidate()
        animTimer = nil
    }

    func pushClickRipple(at point: CGPoint, isRightClick: Bool) {
        ripples.append(ClickRipple(point: point, startTime: CACurrentMediaTime(), isRightClick: isRightClick))
        needsDisplay = true
    }

    func pushKeystroke(_ text: String) {
        let now = CACurrentMediaTime()
        recentKeystrokes.append((text, now))
        if recentKeystrokes.count > 4 { recentKeystrokes.removeFirst() }
        needsDisplay = true
    }

    private func tick() {
        let now = CACurrentMediaTime()
        let hadItems = !ripples.isEmpty || !recentKeystrokes.isEmpty
        ripples.removeAll { now - $0.startTime > 0.55 }
        recentKeystrokes.removeAll { now - $0.time > 1.7 }
        if hadItems || !ripples.isEmpty || !recentKeystrokes.isEmpty {
            needsDisplay = true
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let now = CACurrentMediaTime()

        // 1. Mouse click ripples
        for ripple in ripples {
            let progress = min(1.0, max(0.0, (now - ripple.startTime) / 0.55))
            let radius = CGFloat(10.0 + progress * 34.0)
            let alpha = CGFloat(1.0 - progress)
            let color = ripple.isRightClick
                ? NSColor.systemOrange.withAlphaComponent(alpha * 0.85)
                : NSColor.systemBlue.withAlphaComponent(alpha * 0.85)

            let ringRect = CGRect(
                x: ripple.point.x - radius,
                y: ripple.point.y - radius,
                width: radius * 2,
                height: radius * 2
            )
            let path = NSBezierPath(ovalIn: ringRect)
            path.lineWidth = 3.0
            color.setStroke()
            path.stroke()

            let fillDot = NSBezierPath(ovalIn: CGRect(x: ripple.point.x - 5, y: ripple.point.y - 5, width: 10, height: 10))
            color.withAlphaComponent(alpha * 0.5).setFill()
            fillDot.fill()
        }

        // 2. Keystroke HUD pills at bottom-center
        if !recentKeystrokes.isEmpty {
            let text = recentKeystrokes.map(\.text).joined(separator: "  ")
            let newestAge = now - (recentKeystrokes.last?.time ?? now)
            let fadeAlpha: CGFloat = newestAge > 1.2 ? CGFloat(max(0, 1.0 - (newestAge - 1.2) / 0.5)) : 1.0

            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.monospacedSystemFont(ofSize: 16, weight: .bold),
                .foregroundColor: NSColor.white.withAlphaComponent(fadeAlpha)
            ]
            let nsStr = text as NSString
            let sz = nsStr.size(withAttributes: attrs)
            let pillW = sz.width + 28
            let pillH = sz.height + 14
            let pillRect = CGRect(
                x: (bounds.width - pillW) * 0.5,
                y: 22,
                width: pillW,
                height: pillH
            )
            let path = NSBezierPath(roundedRect: pillRect, xRadius: 10, yRadius: 10)
            NSColor(calibratedRed: 0.08, green: 0.08, blue: 0.12, alpha: 0.84 * fadeAlpha).setFill()
            path.fill()
            NSColor.white.withAlphaComponent(0.24 * fadeAlpha).setStroke()
            path.lineWidth = 1.2
            path.stroke()

            nsStr.draw(at: CGPoint(x: pillRect.minX + 14, y: pillRect.minY + 7), withAttributes: attrs)
        }
    }
}

// MARK: - 2. Circular Draggable Webcam Picture-in-Picture Overlay (PixPin Pro Feature!)

public final class WebcamPiPOverlayController {
    private var panel: NSPanel?
    private var captureSession: AVCaptureSession?

    @MainActor
    public func start(inside globalRect: CGRect) {
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        if status == .denied || status == .restricted {
            HUDToast.shared.show("摄像头权限未开启，已跳过画中画", icon: "video.slash")
            return
        }
        if status == .notDetermined {
            AVCaptureDevice.requestAccess(for: .video) { granted in
                if granted {
                    Task { @MainActor in self.launchPreview(inside: globalRect) }
                }
            }
            return
        }
        launchPreview(inside: globalRect)
    }

    @MainActor
    private func launchPreview(inside globalRect: CGRect) {
        guard let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device) else {
            HUDToast.shared.show("未检测到可用摄像头", icon: "video.slash")
            return
        }

        let session = AVCaptureSession()
        session.sessionPreset = .medium
        if session.canAddInput(input) {
            session.addInput(input)
        }

        let diameter: CGFloat = min(150, max(96, min(globalRect.width, globalRect.height) * 0.22))
        let frame = NSRect(
            x: globalRect.maxX - diameter - 18,
            y: globalRect.minY + 18,
            width: diameter,
            height: diameter
        )

        let p = NSPanel(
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

        let container = NSView(frame: CGRect(origin: .zero, size: frame.size))
        container.wantsLayer = true
        container.layer?.cornerRadius = diameter * 0.5
        container.layer?.masksToBounds = true
        container.layer?.borderWidth = 3
        container.layer?.borderColor = NSColor.white.withAlphaComponent(0.9).cgColor

        let previewLayer = AVCaptureVideoPreviewLayer(session: session)
        previewLayer.videoGravity = .resizeAspectFill
        previewLayer.frame = container.bounds
        container.layer?.addSublayer(previewLayer)

        p.contentView = container
        p.orderFrontRegardless()

        DispatchQueue.global(qos: .userInitiated).async {
            session.startRunning()
        }

        self.captureSession = session
        self.panel = p
    }

    @MainActor
    public func stop() {
        let session = captureSession
        captureSession = nil
        DispatchQueue.global(qos: .utility).async {
            session?.stopRunning()
        }
        panel?.orderOut(nil)
        panel = nil
    }
}

// MARK: - 3. Recording Frame Border & Floating Control Bar (Excluded from ScreenCaptureKit output!)

public final class RecordingFrameChromeController {
    private var borderWindow: NSWindow?
    private var controlPanel: NSPanel?
    private let state = RecordingControlState()
    private var elapsedTimer: Timer?
    private var startDate: Date = Date()

    public var excludedWindowNumbers: Set<Int> {
        var ids = Set<Int>()
        if let b = borderWindow?.windowNumber { ids.insert(b) }
        if let c = controlPanel?.windowNumber { ids.insert(c) }
        return ids
    }

    @MainActor
    public func show(
        globalRect: CGRect,
        showKeystrokes: Bool,
        showMouseClicks: Bool,
        showWebcam: Bool,
        onToggleKeystrokes: @escaping (Bool) -> Void,
        onToggleMouseClicks: @escaping (Bool) -> Void,
        onToggleWebcam: @escaping (Bool) -> Void,
        onStop: @escaping () -> Void,
        onCancel: @escaping () -> Void
    ) {
        state.showKeystrokes = showKeystrokes
        state.showMouseClicks = showMouseClicks
        state.showWebcam = showWebcam
        state.onToggleKeystrokes = onToggleKeystrokes
        state.onToggleMouseClicks = onToggleMouseClicks
        state.onToggleWebcam = onToggleWebcam
        state.onStop = onStop
        state.onCancel = onCancel

        let padded = globalRect.insetBy(dx: -4, dy: -4)
        let border = NSWindow(contentRect: padded, styleMask: [.borderless], backing: .buffered, defer: false)
        border.level = .floating
        border.isOpaque = false
        border.backgroundColor = .clear
        border.ignoresMouseEvents = true
        border.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        border.contentView = RedRecordingBorderView(frame: CGRect(origin: .zero, size: padded.size))
        border.orderFrontRegardless()
        self.borderWindow = border

        let barW: CGFloat = 380
        let barH: CGFloat = 44
        let visible = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let bx = max(visible.minX + 10, min(visible.maxX - barW - 10, globalRect.midX - barW * 0.5))
        var by = globalRect.minY - barH - 12
        if by < visible.minY + 10 { by = min(visible.maxY - barH - 10, globalRect.maxY + 12) }

        let panel = NSPanel(
            contentRect: NSRect(x: bx, y: by, width: barW, height: barH),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView: RecordingControlBarView(state: state))
        panel.orderFrontRegardless()
        self.controlPanel = panel

        startDate = Date()
        elapsedTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.state.elapsedSeconds = Int(Date().timeIntervalSince(self.startDate))
        }
    }

    @MainActor
    public func close() {
        elapsedTimer?.invalidate()
        elapsedTimer = nil
        borderWindow?.orderOut(nil)
        borderWindow = nil
        controlPanel?.orderOut(nil)
        controlPanel = nil
    }
}

private final class RedRecordingBorderView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 2, dy: 2), xRadius: 4, yRadius: 4)
        path.lineWidth = 3.0
        NSColor.systemRed.withAlphaComponent(0.92).setStroke()
        path.stroke()
    }
}

private final class RecordingControlState: ObservableObject {
    @Published var elapsedSeconds: Int = 0
    @Published var showKeystrokes: Bool = true
    @Published var showMouseClicks: Bool = true
    @Published var showWebcam: Bool = false

    var onToggleKeystrokes: ((Bool) -> Void)?
    var onToggleMouseClicks: ((Bool) -> Void)?
    var onToggleWebcam: ((Bool) -> Void)?
    var onStop: (() -> Void)?
    var onCancel: (() -> Void)?
}

private struct RecordingControlBarView: View {
    @ObservedObject var state: RecordingControlState

    private var formattedTime: String {
        let mins = state.elapsedSeconds / 60
        let secs = state.elapsedSeconds % 60
        return String(format: "%02d:%02d", mins, secs)
    }

    var body: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(Color.red)
                .frame(width: 9, height: 9)
            Text(formattedTime)
                .font(.system(size: 13, weight: .bold).monospacedDigit())
                .foregroundColor(.white)

            Divider().frame(height: 16).background(Color.white.opacity(0.2))

            togglePill(icon: "keyboard", active: state.showKeystrokes, help: "按键 HUD 叠加 (Pro)") {
                state.showKeystrokes.toggle()
                state.onToggleKeystrokes?(state.showKeystrokes)
            }
            togglePill(icon: "cursorarrow.click.2", active: state.showMouseClicks, help: "鼠标点击波纹 (Pro)") {
                state.showMouseClicks.toggle()
                state.onToggleMouseClicks?(state.showMouseClicks)
            }
            togglePill(icon: "person.crop.circle", active: state.showWebcam, help: "摄像头画中画 (Pro)") {
                state.showWebcam.toggle()
                state.onToggleWebcam?(state.showWebcam)
            }

            Spacer()

            Button("取消") { state.onCancel?() }
                .buttonStyle(.plain)
                .font(.system(size: 12))
                .foregroundColor(.white.opacity(0.75))

            Button {
                state.onStop?()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "stop.fill").font(.system(size: 10))
                    Text("完成剪辑").font(.system(size: 12, weight: .semibold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color.red)
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(
            Capsule()
                .fill(Color(nsColor: NSColor(calibratedRed: 0.09, green: 0.09, blue: 0.12, alpha: 0.94)))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
        )
    }

    private func togglePill(icon: String, active: Bool, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundColor(active ? .white : .white.opacity(0.45))
                .frame(width: 26, height: 24)
                .background(active ? Color.accentColor.opacity(0.8) : Color.white.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .help(help)
    }
}
