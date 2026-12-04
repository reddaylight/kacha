import Foundation
import AppKit
import ScreenCaptureKit
import AVFoundation
import CoreMedia
import KachaCore

/// Hardware-accelerated ScreenCaptureKit region recorder with live Pro overlays (Keystroke HUD, Mouse Clicks, Webcam PiP).
public final class ScreenRecorderSession: NSObject, SCStreamOutput, SCStreamDelegate {
    private let globalRect: CGRect
    private let screen: NSScreen
    private let config: RecordingConfig
    private let onFinished: (URL?) -> Void

    private let chrome = RecordingFrameChromeController()
    private var effectsOverlay: RecordingEffectsOverlayController?
    private var webcamPiP: WebcamPiPOverlayController?

    private var stream: SCStream?
    private var assetWriter: AVAssetWriter?
    private var videoInput: AVAssetWriterInput?
    private var outputURL: URL?
    private var hasStartedSession = false
    private var isStopping = false
    private let writerQueue = DispatchQueue(label: "com.kacha.recorder.writer")

    public init(
        globalRect: CGRect,
        screen: NSScreen,
        config: RecordingConfig = ConfigStore.shared.config.recording,
        onFinished: @escaping (URL?) -> Void
    ) {
        self.globalRect = globalRect
        self.screen = screen
        self.config = config
        self.onFinished = onFinished
        super.init()
    }

    @MainActor
    public func start() {
        let effects = RecordingEffectsOverlayController(
            globalRect: globalRect,
            showKeystrokes: config.showKeystrokeHUD,
            showMouseClicks: config.showMouseClicks
        )
        effects.start()
        self.effectsOverlay = effects

        if config.showWebcamPiP {
            let pip = WebcamPiPOverlayController()
            pip.start(inside: globalRect)
            self.webcamPiP = pip
        }

        chrome.show(
            globalRect: globalRect,
            showKeystrokes: config.showKeystrokeHUD,
            showMouseClicks: config.showMouseClicks,
            showWebcam: config.showWebcamPiP,
            onToggleKeystrokes: { [weak self] on in
                self?.effectsOverlay?.showKeystrokes = on
            },
            onToggleMouseClicks: { [weak self] on in
                self?.effectsOverlay?.showMouseClicks = on
            },
            onToggleWebcam: { [weak self] on in
                guard let self else { return }
                if on {
                    let pip = WebcamPiPOverlayController()
                    pip.start(inside: self.globalRect)
                    self.webcamPiP = pip
                } else {
                    self.webcamPiP?.stop()
                    self.webcamPiP = nil
                }
            },
            onStop: { [weak self] in
                Task { await self?.stop(discard: false) }
            },
            onCancel: { [weak self] in
                Task { await self?.stop(discard: true) }
            }
        )

        let excludedWindowNums = chrome.excludedWindowNumbers
        Task {
            do {
                try await startSCStream(excludingWindowNumbers: excludedWindowNums)
            } catch {
                await MainActor.run {
                    HUDToast.shared.show("录屏启动失败: \(error.localizedDescription)", icon: "exclamationmark.triangle")
                }
                await stop(discard: true)
            }
        }
    }

    private func startSCStream(excludingWindowNumbers: Set<Int>) async throws {
        guard let displayID = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else {
            throw ScreenCaptureError.displayNotFound
        }
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let scDisplay = content.displays.first(where: { $0.displayID == displayID }) ?? content.displays.first else {
            throw ScreenCaptureError.displayNotFound
        }

        // Exclude ONLY Kacha's red border & floating control bar; KEEP keystroke HUD, ripples & webcam PiP visible in recording!
        let excludedWindows = content.windows.filter { excludingWindowNumbers.contains(Int($0.windowID)) }
        let filter = SCContentFilter(display: scDisplay, excludingWindows: excludedWindows)

        let screenFrame = await MainActor.run { screen.frame }
        let scale = await MainActor.run { screen.backingScaleFactor }

        let localX = max(0, globalRect.minX - screenFrame.minX)
        let localTopY = max(0, screenFrame.maxY - globalRect.maxY)
        let sourceRect = CGRect(
            x: localX,
            y: localTopY,
            width: min(screenFrame.width - localX, globalRect.width),
            height: min(screenFrame.height - localTopY, globalRect.height)
        )

        // Ensure even pixel dimensions for H.264 video encoding
        let rawW = max(16, Int(round(sourceRect.width * scale)))
        let rawH = max(16, Int(round(sourceRect.height * scale)))
        let evenW = rawW - (rawW % 2)
        let evenH = rawH - (rawH % 2)

        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("Kacha_Rec_\(UUID().uuidString).mp4")
        self.outputURL = tempURL

        let writer = try AVAssetWriter(outputURL: tempURL, fileType: .mp4)
        let videoSettings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: evenW,
            AVVideoHeightKey: evenH,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: max(2_500_000, evenW * evenH * 6),
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel
            ]
        ]
        let vInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
        vInput.expectsMediaDataInRealTime = true
        if writer.canAdd(vInput) {
            writer.add(vInput)
        }
        writer.startWriting()

        self.assetWriter = writer
        self.videoInput = vInput

        let streamConfig = SCStreamConfiguration()
        streamConfig.sourceRect = sourceRect
        streamConfig.width = evenW
        streamConfig.height = evenH
        streamConfig.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(max(10, config.videoFPS)))
        streamConfig.showsCursor = true
        streamConfig.pixelFormat = kCVPixelFormatType_32BGRA
        streamConfig.queueDepth = 5

        let scStream = SCStream(filter: filter, configuration: streamConfig, delegate: self)
        try scStream.addStreamOutput(self, type: .screen, sampleHandlerQueue: writerQueue)
        try await scStream.startCapture()
        self.stream = scStream
    }

    public func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, !isStopping, sampleBuffer.isValid else { return }
        guard let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              let statusRaw = attachments.first?[.status] as? Int,
              let status = SCFrameStatus(rawValue: statusRaw),
              status == .complete else {
            return
        }
        guard let writer = assetWriter, let input = videoInput, writer.status == .writing else { return }

        if !hasStartedSession {
            let pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
            writer.startSession(atSourceTime: pts)
            hasStartedSession = true
        }
        if input.isReadyForMoreMediaData {
            input.append(sampleBuffer)
        }
    }

    public func stop(discard: Bool) async {
        guard !isStopping else { return }
        isStopping = true

        await MainActor.run {
            chrome.close()
            effectsOverlay?.stop()
            effectsOverlay = nil
            webcamPiP?.stop()
            webcamPiP = nil
        }

        if let scStream = stream {
            try? await scStream.stopCapture()
            stream = nil
        }

        let finalURL: URL? = await withCheckedContinuation { cont in
            writerQueue.async { [weak self] in
                guard let self, let writer = self.assetWriter else {
                    cont.resume(returning: nil)
                    return
                }
                if discard || !self.hasStartedSession {
                    writer.cancelWriting()
                    if let url = self.outputURL { try? FileManager.default.removeItem(at: url) }
                    cont.resume(returning: nil)
                    return
                }
                self.videoInput?.markAsFinished()
                writer.finishWriting {
                    cont.resume(returning: writer.status == .completed ? self.outputURL : nil)
                }
            }
        }

        await MainActor.run {
            self.onFinished(finalURL)
        }
    }
}
