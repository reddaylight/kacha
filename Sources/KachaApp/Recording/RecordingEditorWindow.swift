import AppKit
import SwiftUI
import AVKit
import AVFoundation
import KachaCore

/// PixPin Pro Post-Recording Editor:
/// - Live AVPlayer preview
/// - Dual-handle start/end trim + OPTIONAL Middle-Segment Cut (PixPin Pro exclusive!)
/// - Speed multiplier (0.5x – 4x)
/// - Export high-quality Palette GIF (ffmpeg / native fallback), Animated WebP, APNG, or MP4!
public final class RecordingEditorWindowController {
    private var window: NSWindow?

    @MainActor
    public func show(videoURL: URL) {
        let host = NSHostingController(rootView: RecordingEditorView(videoURL: videoURL))
        let win = NSWindow(contentViewController: host)
        win.title = "Kacha — 录屏剪辑与动图导出 (Pro)"
        win.styleMask = [.titled, .closable, .resizable, .miniaturizable]
        win.setContentSize(NSSize(width: 900, height: 660))
        win.center()
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.window = win
    }
}

private struct RecordingEditorView: View {
    let videoURL: URL

    @State private var player: AVPlayer
    @State private var duration: Double = 1.0
    @State private var trimStart: Double = 0.0
    @State private var trimEnd: Double = 1.0
    @State private var enableMiddleCut: Bool = false
    @State private var cutStart: Double = 0.35
    @State private var cutEnd: Double = 0.65

    @State private var speed: Double = 1.0
    @State private var format: RecordingExportFormat = ConfigStore.shared.config.recording.defaultFormat
    @State private var gifFPS: Double = Double(ConfigStore.shared.config.recording.gifFPS)
    @State private var maxWidth: Double = Double(ConfigStore.shared.config.recording.maxGifWidth)

    @State private var isExporting: Bool = false
    @State private var statusMessage: String = ""

    init(videoURL: URL) {
        self.videoURL = videoURL
        _player = State(initialValue: AVPlayer(url: videoURL))
    }

    var body: some View {
        VStack(spacing: 0) {
            VideoPlayer(player: player)
                .frame(minHeight: 340)
                .background(Color.black)

            Divider()

            VStack(alignment: .leading, spacing: 14) {
                // Timeline Trim Controls
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Label("双向时间轴裁剪", systemImage: "scissors")
                            .font(.headline)
                        Spacer()
                        Toggle("启用中段剪切 (去除中间停顿/失误)", isOn: $enableMiddleCut)
                            .toggleStyle(.switch)
                            .controlSize(.small)
                    }

                    HStack(spacing: 12) {
                        Text("起点 \(formatSec(trimStart))")
                            .font(.caption.monospacedDigit())
                            .frame(width: 72, alignment: .leading)
                        Slider(value: $trimStart, in: 0...max(0.05, trimEnd - 0.05))
                        Text("终点 \(formatSec(trimEnd))")
                            .font(.caption.monospacedDigit())
                            .frame(width: 72, alignment: .trailing)
                        Slider(value: $trimEnd, in: min(duration, trimStart + 0.05)...max(0.1, duration))
                    }

                    if enableMiddleCut {
                        HStack(spacing: 12) {
                            Text("删段起 \(formatSec(cutStart))")
                                .font(.caption.monospacedDigit())
                                .foregroundColor(.red)
                                .frame(width: 72, alignment: .leading)
                            Slider(value: $cutStart, in: trimStart...max(trimStart + 0.02, cutEnd - 0.02))
                                .tint(.red)
                            Text("删段止 \(formatSec(cutEnd))")
                                .font(.caption.monospacedDigit())
                                .foregroundColor(.red)
                                .frame(width: 72, alignment: .trailing)
                            Slider(value: $cutEnd, in: min(trimEnd, cutStart + 0.02)...max(trimStart + 0.05, trimEnd))
                                .tint(.red)
                        }
                    }
                }

                Divider()

                // Format, Speed, FPS, Resolution
                HStack(spacing: 20) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("导出格式").font(.caption).foregroundColor(.secondary)
                        Picker("", selection: $format) {
                            ForEach(RecordingExportFormat.allCases) { f in
                                Text(f.displayName).tag(f)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 210)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("倍速 (\(String(format: "%.1fx", speed)))").font(.caption).foregroundColor(.secondary)
                        Picker("", selection: $speed) {
                            Text("0.5x").tag(0.5)
                            Text("1.0x").tag(1.0)
                            Text("1.5x").tag(1.5)
                            Text("2.0x").tag(2.0)
                            Text("3.0x").tag(3.0)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 220)
                    }

                    if format != .mp4 {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("帧率: \(Int(gifFPS)) FPS").font(.caption).foregroundColor(.secondary)
                            Slider(value: $gifFPS, in: 6...30, step: 1).frame(width: 120)
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            Text("最大宽度: \(Int(maxWidth)) px").font(.caption).foregroundColor(.secondary)
                            Slider(value: $maxWidth, in: 480...1920, step: 80).frame(width: 130)
                        }
                    }
                    Spacer()
                }

                HStack {
                    if !statusMessage.isEmpty {
                        Text(statusMessage)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    if isExporting {
                        ProgressView().scaleEffect(0.75)
                    }
                    Button {
                        exportClip(copyToPasteboard: true)
                    } label: {
                        Label("导出并复制到剪贴板", systemImage: "doc.on.doc")
                    }
                    .disabled(isExporting)

                    Button {
                        exportClip(copyToPasteboard: false)
                    } label: {
                        Label("另存为 \(format.rawValue.uppercased())", systemImage: "square.and.arrow.down")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isExporting)
                }
            }
            .padding(16)
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .task {
            let asset = AVURLAsset(url: videoURL)
            if let cmDur = try? await asset.load(.duration) {
                let secs = max(0.2, CMTimeGetSeconds(cmDur))
                duration = secs
                trimStart = 0
                trimEnd = secs
                cutStart = secs * 0.35
                cutEnd = secs * 0.65
            }
        }
    }

    private func formatSec(_ s: Double) -> String {
        String(format: "%.2fs", s)
    }

    private func exportClip(copyToPasteboard: Bool) {
        let saveURL: URL
        if copyToPasteboard {
            saveURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("Kacha_Export_\(Int(Date().timeIntervalSince1970)).\(format.fileExtension)")
        } else {
            let panel = NSSavePanel()
            panel.nameFieldStringValue = "Kacha_Clip_\(Int(Date().timeIntervalSince1970)).\(format.fileExtension)"
            guard panel.runModal() == .OK, let chosen = panel.url else { return }
            saveURL = chosen
        }

        isExporting = true
        statusMessage = "正在编码导出 \(format.rawValue.uppercased())..."

        let segments: [(Double, Double)]
        if enableMiddleCut && cutEnd > cutStart + 0.05 && cutStart > trimStart + 0.02 && cutEnd < trimEnd - 0.02 {
            segments = [(trimStart, cutStart), (cutEnd, trimEnd)]
        } else {
            segments = [(trimStart, trimEnd)]
        }

        let targetFormat = format
        let targetFPS = gifFPS
        let targetSpeed = speed
        let targetMaxWidth = Int(maxWidth)

        Task {
            do {
                try await RecordingMediaExporter.export(
                    sourceURL: videoURL,
                    destinationURL: saveURL,
                    format: targetFormat,
                    keepSegments: segments,
                    speed: targetSpeed,
                    fps: targetFPS,
                    maxWidth: targetMaxWidth
                )
                await MainActor.run {
                    self.isExporting = false
                    self.statusMessage = "导出完成: \(saveURL.lastPathComponent)"
                    if copyToPasteboard {
                        let pb = NSPasteboard.general
                        pb.clearContents()
                        pb.writeObjects([saveURL as NSURL])
                        HUDToast.shared.show("已导出并复制文件到剪贴板 (\(targetFormat.rawValue.uppercased()))")
                    } else {
                        HUDToast.shared.show("已保存到 \(saveURL.lastPathComponent)")
                        NSWorkspace.shared.activateFileViewerSelecting([saveURL])
                    }
                }
            } catch {
                await MainActor.run {
                    self.isExporting = false
                    self.statusMessage = "导出失败: \(error.localizedDescription)"
                }
            }
        }
    }
}

public enum RecordingMediaExporter {
    private static func findFFmpegPath() -> String? {
        for candidate in ["/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg", "/usr/bin/ffmpeg"] {
            if FileManager.default.isExecutableFile(atPath: candidate) {
                return candidate
            }
        }
        return nil
    }

    public static func export(
        sourceURL: URL,
        destinationURL: URL,
        format: RecordingExportFormat,
        keepSegments: [(Double, Double)],
        speed: Double,
        fps: Double,
        maxWidth: Int
    ) async throws {
        // Use ffmpeg for crisp 2-pass palette GIF and fast MP4 segment splicing when available
        if let ffmpeg = findFFmpegPath(), (format == .mp4 || format == .gif) {
            try await exportWithFFmpeg(
                ffmpegPath: ffmpeg,
                sourceURL: sourceURL,
                destinationURL: destinationURL,
                format: format,
                keepSegments: keepSegments,
                speed: speed,
                fps: fps,
                maxWidth: maxWidth
            )
            return
        }

        // Native macOS AVFoundation + ImageIO path (WebP, APNG, GIF fallback, MP4 fallback)
        if format == .mp4 {
            try await exportMP4Native(sourceURL: sourceURL, destinationURL: destinationURL, keepSegments: keepSegments)
        } else {
            try await exportAnimatedImageNative(
                sourceURL: sourceURL,
                destinationURL: destinationURL,
                format: format,
                keepSegments: keepSegments,
                speed: speed,
                fps: fps,
                maxWidth: maxWidth
            )
        }
    }

    private static func exportWithFFmpeg(
        ffmpegPath: String,
        sourceURL: URL,
        destinationURL: URL,
        format: RecordingExportFormat,
        keepSegments: [(Double, Double)],
        speed: Double,
        fps: Double,
        maxWidth: Int
    ) async throws {
        try await Task.detached(priority: .userInitiated) {
            let ptsFactor = String(format: "%.4f", 1.0 / max(0.25, speed))
            var filterParts: [String] = []
            var concatInputs: [String] = []
            for (idx, seg) in keepSegments.enumerated() {
                let s = String(format: "%.3f", seg.0)
                let e = String(format: "%.3f", seg.1)
                filterParts.append("[0:v]trim=start=\(s):end=\(e),setpts=(PTS-STARTPTS)*\(ptsFactor)[v\(idx)]")
                concatInputs.append("[v\(idx)]")
            }

            let joinedLabel: String
            if keepSegments.count > 1 {
                filterParts.append("\(concatInputs.joined())concat=n=\(keepSegments.count):v=1:a=0[vcat]")
                joinedLabel = "[vcat]"
            } else {
                joinedLabel = "[v0]"
            }

            var args = ["-y", "-i", sourceURL.path]
            if format == .gif {
                let scaleFilter = "fps=\(Int(fps)),scale='min(\(maxWidth),iw)':-2:flags=lanczos"
                filterParts.append("\(joinedLabel)\(scaleFilter),split[s0][s1];[s0]palettegen=stats_mode=diff[p];[s1][p]paletteuse=dither=bayer:bayer_scale=3[out]")
                args += ["-filter_complex", filterParts.joined(separator: ";"), "-map", "[out]", destinationURL.path]
            } else {
                filterParts.append("\(joinedLabel)scale=trunc(iw/2)*2:trunc(ih/2)*2[out]")
                args += ["-filter_complex", filterParts.joined(separator: ";"), "-map", "[out]", "-c:v", "libx264", "-pix_fmt", "yuv420p", "-movflags", "+faststart", destinationURL.path]
            }

            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: ffmpegPath)
            proc.arguments = args
            let errPipe = Pipe()
            proc.standardError = errPipe
            try proc.run()
            proc.waitUntilExit()
            if proc.terminationStatus != 0 {
                let msg = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? "ffmpeg error"
                throw ExportError.encodingFailed(String(msg.suffix(200)))
            }
        }.value
    }

    private static func exportMP4Native(
        sourceURL: URL,
        destinationURL: URL,
        keepSegments: [(Double, Double)]
    ) async throws {
        let asset = AVURLAsset(url: sourceURL)
        let composition = AVMutableComposition()
        guard let srcTrack = try await asset.loadTracks(withMediaType: .video).first,
              let dstTrack = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw ExportError.encodingFailed("MP4")
        }

        var cursor = CMTime.zero
        for (startSec, endSec) in keepSegments where endSec > startSec {
            let start = CMTime(seconds: startSec, preferredTimescale: 600)
            let dur = CMTime(seconds: endSec - startSec, preferredTimescale: 600)
            try dstTrack.insertTimeRange(CMTimeRange(start: start, duration: dur), of: srcTrack, at: cursor)
            cursor = CMTimeAdd(cursor, dur)
        }

        try? FileManager.default.removeItem(at: destinationURL)
        guard let exporter = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality) else {
            throw ExportError.encodingFailed("MP4")
        }
        exporter.outputURL = destinationURL
        exporter.outputFileType = .mp4
        await exporter.export()
        if exporter.status != .completed {
            throw exporter.error ?? ExportError.encodingFailed("MP4")
        }
    }

    private static func exportAnimatedImageNative(
        sourceURL: URL,
        destinationURL: URL,
        format: RecordingExportFormat,
        keepSegments: [(Double, Double)],
        speed: Double,
        fps: Double,
        maxWidth: Int
    ) async throws {
        let asset = AVURLAsset(url: sourceURL)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.03, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = CMTime(seconds: 0.03, preferredTimescale: 600)
        generator.maximumSize = CGSize(width: maxWidth, height: maxWidth)

        let sourceStep = max(0.02, speed / max(1.0, fps))
        var sampleTimes: [CMTime] = []
        for (startSec, endSec) in keepSegments {
            var t = startSec
            while t < endSec {
                sampleTimes.append(CMTime(seconds: t, preferredTimescale: 600))
                t += sourceStep
            }
        }

        var frames: [CGImage] = []
        frames.reserveCapacity(sampleTimes.count)
        for time in sampleTimes {
            if let cg = try? generator.copyCGImage(at: time, actualTime: nil) {
                frames.append(cg)
            }
        }

        let data = try ExportService.encodeAnimatedSequence(frames: frames, fps: fps, format: format)
        try data.write(to: destinationURL, options: .atomic)
    }
}
