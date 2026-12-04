import AppKit
import SwiftUI
import KachaCore

public final class OCRResultWindowController {
    private var window: NSWindow?

    @MainActor
    public func show(
        image: CGImage,
        onOpenProAI: @escaping (CGImage, ProAITaskMode) -> Void
    ) {
        let host = NSHostingController(rootView: OCRResultView(image: image, onOpenProAI: onOpenProAI))
        let win = NSWindow(contentViewController: host)
        win.title = "Kacha — 离线 OCR 与条码识别"
        win.styleMask = [.titled, .closable, .resizable, .miniaturizable]
        win.setContentSize(NSSize(width: 820, height: 540))
        win.center()
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.window = win
    }
}

private struct OCRResultView: View {
    let image: CGImage
    let onOpenProAI: (CGImage, ProAITaskMode) -> Void

    @State private var isLoading = true
    @State private var text: String = ""
    @State private var barcodes: [BarcodeDetection] = []
    @State private var durationMs: Int = 0
    @State private var blockCount: Int = 0
    @State private var errorMsg: String?

    var body: some View {
        HSplitView {
            // Left: Screenshot Preview
            VStack(spacing: 10) {
                Image(nsImage: NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height)))
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.black.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 8))

                HStack(spacing: 8) {
                    Button {
                        onOpenProAI(image, .translate)
                    } label: {
                        Label("AI 翻译", systemImage: "globe")
                    }
                    Button {
                        onOpenProAI(image, .tableCSV)
                    } label: {
                        Label("转表格", systemImage: "tablecells")
                    }
                    Button {
                        onOpenProAI(image, .askCopilot)
                    } label: {
                        Label("问 AI", systemImage: "sparkles")
                    }
                }
                .controlSize(.small)
            }
            .padding(14)
            .frame(minWidth: 280)

            // Right: Recognized Text & Barcodes
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    if isLoading {
                        ProgressView().scaleEffect(0.7)
                        Text("正在本地离线识别...").font(.headline)
                    } else {
                        Label("识别完成 (\(blockCount) 段 · \(durationMs) ms)", systemImage: "text.viewfinder")
                            .font(.headline)
                    }
                    Spacer()
                    Button {
                        ExportService.copyTextToPasteboard(text)
                        HUDToast.shared.show("已复制全部识别文字")
                    } label: {
                        Label("复制全文", systemImage: "doc.on.doc")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(text.isEmpty)
                }

                if let errorMsg {
                    Text(errorMsg).foregroundColor(.red).font(.caption)
                }

                if !barcodes.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("检测到二维码 / 工业条码 (\(barcodes.count))")
                            .font(.caption.bold())
                            .foregroundColor(.accentColor)
                        ForEach(barcodes) { code in
                            HStack {
                                Text("[\(code.symbology)]")
                                    .font(.caption2.monospaced())
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(Color.accentColor.opacity(0.15))
                                    .clipShape(RoundedRectangle(cornerRadius: 4))
                                Text(code.payload)
                                    .font(.caption.monospaced())
                                    .lineLimit(1)
                                    .textSelection(.enabled)
                                Spacer()
                                Button("复制") {
                                    ExportService.copyTextToPasteboard(code.payload)
                                    HUDToast.shared.show("已复制条码内容")
                                }
                                .controlSize(.mini)
                                if let url = URL(string: code.payload), url.scheme?.hasPrefix("http") == true {
                                    Button("打开") { NSWorkspace.shared.open(url) }
                                        .controlSize(.mini)
                                }
                            }
                            .padding(6)
                            .background(Color(nsColor: .controlBackgroundColor))
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                        }
                    }
                }

                TextEditor(text: $text)
                    .font(.system(size: 13.5))
                    .padding(6)
                    .background(Color(nsColor: .textBackgroundColor))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.gray.opacity(0.25), lineWidth: 1))
            }
            .padding(14)
            .frame(minWidth: 340)
        }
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
