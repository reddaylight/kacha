import AppKit
import SwiftUI
import KachaCore

public final class OCRResultWindowController {
    private var window: NSWindow?

    public init() {}

    @MainActor
    public func show(
        image: CGImage,
        onOpenProAI: @escaping (CGImage, ProAITaskMode) -> Void
    ) {
        let host = NSHostingController(rootView: OCRResultView(image: image, onOpenProAI: onOpenProAI))
        let win = NSWindow(contentViewController: host)
        win.title = "Kacha · 离线 OCR 与条码提取"
        win.titlebarAppearsTransparent = true
        win.styleMask = [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView]
        win.backgroundColor = NSColor(calibratedRed: 0.965, green: 0.969, blue: 0.980, alpha: 1.0)
        win.setContentSize(NSSize(width: 860, height: 560))
        win.center()
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.window = win
    }
}

public struct OCRResultView: View {
    public let image: CGImage
    public let onOpenProAI: (CGImage, ProAITaskMode) -> Void

    @State private var isLoading = true
    @State private var text: String = ""
    @State private var barcodes: [BarcodeDetection] = []
    @State private var durationMs: Int = 0
    @State private var blockCount: Int = 0
    @State private var errorMsg: String?

    public init(
        image: CGImage,
        onOpenProAI: @escaping (CGImage, ProAITaskMode) -> Void
    ) {
        self.image = image
        self.onOpenProAI = onOpenProAI
    }

    public var body: some View {
        HStack(spacing: 16) {
            // Left: Concentric Source Image Card + Quiet Handoff Pills
            VStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(KachaTheme.recessedBg.opacity(0.7))
                    Image(nsImage: NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height)))
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .padding(14)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                HStack(spacing: 8) {
                    Button {
                        onOpenProAI(image, .translate)
                    } label: {
                        Label("AI 翻译", systemImage: "globe")
                    }
                    .buttonStyle(KachaSecondaryButtonStyle(compact: true))

                    Button {
                        onOpenProAI(image, .tableCSV)
                    } label: {
                        Label("转表格", systemImage: "tablecells")
                    }
                    .buttonStyle(KachaSecondaryButtonStyle(compact: true))

                    Button {
                        onOpenProAI(image, .askCopilot)
                    } label: {
                        Label("问 AI", systemImage: "sparkles")
                    }
                    .buttonStyle(KachaSecondaryButtonStyle(compact: true))
                }
            }
            .padding(12)
            .frame(width: 320)
            .kachaConcentricCard(cornerRadius: 20)

            // Right: Editorial Text Sheet
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    if isLoading {
                        ProgressView().scaleEffect(0.7)
                        Text("正在本地离线提取文字…")
                            .font(.system(size: 13.5, weight: .semibold))
                    } else {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("提取文本结果")
                                .font(.system(size: 14, weight: .semibold))
                            Text("\(blockCount) 个段落 · 耗时 \(durationMs) ms")
                                .font(.system(size: 11.5, design: .monospaced))
                                .foregroundColor(KachaTheme.textMuted)
                        }
                    }
                    Spacer()
                    Button {
                        ExportService.copyTextToPasteboard(text)
                        HUDToast.shared.show("已复制全部识别文字")
                    } label: {
                        Label("复制全文", systemImage: "doc.on.doc")
                    }
                    .buttonStyle(KachaPrimaryButtonStyle(compact: true))
                    .disabled(text.isEmpty)
                }

                if let errorMsg {
                    Text(errorMsg)
                        .foregroundColor(KachaTheme.brandRose)
                        .font(.system(size: 12))
                }

                if !barcodes.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("检测到条码 / 二维码 (\(barcodes.count))")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(KachaTheme.textSecondary)
                        ForEach(barcodes) { code in
                            HStack(spacing: 8) {
                                Text(code.symbology)
                                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                    .foregroundColor(KachaTheme.textSecondary)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(KachaTheme.recessedBg))
                                Text(code.payload)
                                    .font(.system(size: 12, design: .monospaced))
                                    .lineLimit(1)
                                    .textSelection(.enabled)
                                Spacer()
                                Button("复制") {
                                    ExportService.copyTextToPasteboard(code.payload)
                                    HUDToast.shared.show("已复制条码内容")
                                }
                                .buttonStyle(KachaSecondaryButtonStyle(compact: true))
                            }
                            .padding(8)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(KachaTheme.recessedBg.opacity(0.6)))
                        }
                    }
                }

                TextEditor(text: $text)
                    .font(.system(size: 13.5))
                    .scrollContentBackground(.hidden)
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(KachaTheme.recessedBg.opacity(0.65))
                    )
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .kachaConcentricCard(cornerRadius: 20)
        }
        .padding(.top, 38)
        .padding([.horizontal, .bottom], 18)
        .background(KachaTheme.canvasBg.ignoresSafeArea())
        .task {
            do {
                let res = try await VisionOCREngine.shared.recognize(
                    image: image,
                    languages: ConfigStore.shared.config.ocrLanguages,
                    detectBarcodes: true
                )
                self.text = res.fullText
                self.barcodes = res.barcodes
                self.durationMs = res.durationMs
                self.blockCount = res.blocks.count
                self.isLoading = false
            } catch {
                self.errorMsg = error.localizedDescription
                self.isLoading = false
            }
        }
    }
}
