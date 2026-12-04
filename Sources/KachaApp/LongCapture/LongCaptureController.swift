import AppKit
import SwiftUI
import KachaCore

/// Interactive Scrolling Long Screenshot Controller (PixPin Long Capture).
/// Places a click-through border around the selected screen rect so the user can freely scroll
/// the target app while frames are captured and seamlessly stitched in real time.
@MainActor
public final class LongCaptureController {
    private var borderWindow: NSWindow?
    private var previewPanel: NSPanel?
    private var captureTimer: Timer?
    private var isCapturingFrame = false
    private let screen: NSScreen
    private let globalRect: CGRect
    private var stitcher: LongScreenshotStitcher
    private let state = LongCaptureHUDState()
    private let onComplete: (CGImage?, LongCaptureAction) -> Void

    public enum LongCaptureAction {
        case copy
        case pin
        case beautify
        case savePDF
        case cancel
    }

    public init(
        globalRect: CGRect,
        screen: NSScreen,
        direction: StitchDirection = .vertical,
        onComplete: @escaping (CGImage?, LongCaptureAction) -> Void
    ) {
        self.globalRect = globalRect
        self.screen = screen
        self.stitcher = LongScreenshotStitcher(direction: direction)
        self.onComplete = onComplete
    }

    @MainActor
    public func start() {
        setupBorderWindow()
        setupPreviewPanel()
        captureSingleFrame()

        captureTimer = Timer.scheduledTimer(withTimeInterval: 0.28, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.captureSingleFrame()
            }
        }
        HUDToast.shared.show("请缓慢滚动选区内页面，Kacha 正在实时拼接长图", icon: "scroll", duration: 2.6)
    }

    @MainActor
    public func stop(action: LongCaptureAction) {
        captureTimer?.invalidate()
        captureTimer = nil
        borderWindow?.orderOut(nil)
        borderWindow = nil
        previewPanel?.orderOut(nil)
        previewPanel = nil
        let result = stitcher.currentImage()
        onComplete(result, action)
    }

    @MainActor
    private func setupBorderWindow() {
        // Click-through border outside the capture rect so user scroll events pass directly to the app underneath!
        let padded = globalRect.insetBy(dx: -4, dy: -4)
        let win = NSWindow(
            contentRect: padded,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        win.level = .floating
        win.isOpaque = false
        win.backgroundColor = .clear
        win.ignoresMouseEvents = true
        win.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        win.contentView = DashedGlowBorderView(frame: CGRect(origin: .zero, size: padded.size))
        win.orderFrontRegardless()
        self.borderWindow = win
    }

    @MainActor
    private func setupPreviewPanel() {
        state.onTogglePause = { [weak self] in
            self?.state.isPaused.toggle()
        }
        state.onManualSnap = { [weak self] in
            self?.captureSingleFrame(force: true)
        }
        state.onSwitchDirection = { [weak self] dir in
            guard let self else { return }
            self.stitcher = LongScreenshotStitcher(direction: dir)
            self.state.direction = dir
            self.state.frameCount = 0
            self.captureSingleFrame(force: true)
        }
        state.onFinish = { [weak self] action in
            self?.stop(action: action)
        }

        let panelW: CGFloat = 248
        let panelH: CGFloat = 410
        let screenFrame = screen.visibleFrame
        var px = globalRect.maxX + 14
        if px + panelW > screenFrame.maxX - 8 {
            px = max(screenFrame.minX + 8, globalRect.minX - panelW - 14)
        }
        let py = max(screenFrame.minY + 12, min(screenFrame.maxY - panelH - 12, globalRect.maxY - panelH))

        let p = NSPanel(
            contentRect: NSRect(x: px, y: py, width: panelW, height: panelH),
            styleMask: [.titled, .utilityWindow, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.title = "长截图实时拼接"
        p.level = .floating
        p.isFloatingPanel = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.contentView = NSHostingView(rootView: LongCaptureHUDView(state: state))
        p.orderFrontRegardless()
        self.previewPanel = p
    }

    @MainActor
    private func captureSingleFrame(force: Bool = false) {
        if state.isPaused && !force { return }
        if isCapturingFrame { return }
        isCapturingFrame = true

        Task {
            defer {
                Task { @MainActor in self.isCapturingFrame = false }
            }
            guard let frame = try? await ScreenCaptureService.shared.captureLiveRect(
                appKitGlobalRect: globalRect,
                on: screen
            ) else { return }

            let step = stitcher.addFrame(frame)
            if step.didAppend, let stitched = stitcher.currentImage() {
                await MainActor.run {
                    self.state.previewImage = NSImage(
                        cgImage: stitched,
                        size: NSSize(width: stitched.width, height: stitched.height)
                    )
                    self.state.pixelWidth = stitched.width
                    self.state.pixelHeight = stitched.height
                    self.state.frameCount = self.stitcher.frameCount
                }
            }
        }
    }
}

private final class DashedGlowBorderView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        let rect = bounds.insetBy(dx: 2, dy: 2)
        let path = NSBezierPath(roundedRect: rect, xRadius: 4, yRadius: 4)
        path.lineWidth = 3
        let pattern: [CGFloat] = [8, 5]
        path.setLineDash(pattern, count: 2, phase: 0)
        NSColor.systemMint.setStroke()
        path.stroke()
    }
}

private final class LongCaptureHUDState: ObservableObject {
    @Published var previewImage: NSImage?
    @Published var pixelWidth: Int = 0
    @Published var pixelHeight: Int = 0
    @Published var frameCount: Int = 0
    @Published var isPaused: Bool = false
    @Published var direction: StitchDirection = .vertical

    var onTogglePause: (() -> Void)?
    var onManualSnap: (() -> Void)?
    var onSwitchDirection: ((StitchDirection) -> Void)?
    var onFinish: ((LongCaptureController.LongCaptureAction) -> Void)?
}

private struct LongCaptureHUDView: View {
    @ObservedObject var state: LongCaptureHUDState

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Picker("方向", selection: Binding(
                    get: { state.direction },
                    set: { state.onSwitchDirection?($0) }
                )) {
                    Text("纵向").tag(StitchDirection.vertical)
                    Text("横向").tag(StitchDirection.horizontal)
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                Button {
                    state.onTogglePause?()
                } label: {
                    Image(systemName: state.isPaused ? "play.fill" : "pause.fill")
                }
                .help(state.isPaused ? "继续自动拼接" : "暂停自动拼接")

                Button {
                    state.onManualSnap?()
                } label: {
                    Image(systemName: "camera.shutter.button")
                }
                .help("手动拼接一帧")
            }

            // Live stitched scroll preview
            ScrollView([.vertical, .horizontal]) {
                if let img = state.previewImage {
                    Image(nsImage: img)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: 212)
                } else {
                    Text("等待滚动捕获...")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .frame(height: 180)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black.opacity(0.15))
            .clipShape(RoundedRectangle(cornerRadius: 8))

            HStack {
                Text("\(state.pixelWidth) × \(state.pixelHeight) px")
                    .font(.caption.monospacedDigit())
                    .foregroundColor(.secondary)
                Spacer()
                Text("已拼接 \(state.frameCount) 帧")
                    .font(.caption)
                    .foregroundColor(.accentColor)
            }

            HStack(spacing: 6) {
                Button("取消") { state.onFinish?(.cancel) }
                    .controlSize(.small)
                Spacer()
                Button("贴图") { state.onFinish?(.pin) }
                    .controlSize(.small)
                Button("PDF") { state.onFinish?(.savePDF) }
                    .controlSize(.small)
                Button("完成复制") { state.onFinish?(.copy) }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
            }
        }
        .padding(12)
    }
}
