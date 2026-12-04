import AppKit
import SwiftUI
import KachaCore

/// Visual Screenshot History Browser with instant local OCR full-text search!
public final class HistoryWindowController {
    private var window: NSWindow?

    @MainActor
    public func show(
        onPin: @escaping (CGImage) -> Void,
        onProAI: @escaping (CGImage, ProAITaskMode) -> Void,
        onBeautify: @escaping (CGImage) -> Void,
        onSave: @escaping (CGImage, ExportImageFormat) -> Void
    ) {
        if let existing = window {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let view = HistoryBrowserView(onPin: onPin, onProAI: onProAI, onBeautify: onBeautify, onSave: onSave)
        let host = NSHostingController(rootView: view)
        let win = NSWindow(contentViewController: host)
        win.title = "Kacha — 截图历史库（支持 OCR 全文检索）"
        win.styleMask = [.titled, .closable, .resizable, .miniaturizable]
        win.setContentSize(NSSize(width: 960, height: 640))
        win.center()
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.window = win
    }
}

private struct HistoryBrowserView: View {
    @ObservedObject private var store = HistoryStore.shared
    @State private var searchQuery: String = ""
    @State private var selectedID: UUID?

    let onPin: (CGImage) -> Void
    let onProAI: (CGImage, ProAITaskMode) -> Void
    let onBeautify: (CGImage) -> Void
    let onSave: (CGImage, ExportImageFormat) -> Void

    private var filteredItems: [CaptureHistoryItem] {
        store.filtered(query: searchQuery)
    }

    private var selectedItem: CaptureHistoryItem? {
        filteredItems.first(where: { $0.id == selectedID }) ?? filteredItems.first
    }

    var body: some View {
        HSplitView {
            // Left: Searchable gallery list
            VStack(spacing: 8) {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundColor(.secondary)
                    TextField("搜索截图中的文字 (自动离线 OCR 索引)...", text: $searchQuery)
                        .textFieldStyle(.plain)
                    if !searchQuery.isEmpty {
                        Button { searchQuery = "" } label: {
                            Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(8)
                .background(Color(nsColor: .controlBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .padding([.horizontal, .top], 10)

                if filteredItems.isEmpty {
                    Spacer()
                    Text(store.items.isEmpty ? "暂无截图历史，按 \(ConfigStore.shared.config.captureShortcut.label) 开始截屏吧！" : "没有匹配「\(searchQuery)」的历史截图")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    Spacer()
                } else {
                    List(filteredItems, selection: $selectedID) { item in
                        HStack(spacing: 10) {
                            if let cg = store.loadImage(for: item) {
                                Image(nsImage: NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height)))
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 64, height: 46)
                                    .clipped()
                                    .clipShape(RoundedRectangle(cornerRadius: 5))
                            }
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.createdAt, style: .date)
                                    .font(.caption.bold())
                                + Text(" ") + Text(item.createdAt, style: .time).font(.caption)
                                Text("\(item.width) × \(item.height) px")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundColor(.secondary)
                                if !item.ocrText.isEmpty {
                                    Text(item.ocrText.replacingOccurrences(of: "\n", with: " "))
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                        .lineLimit(1)
                                }
                            }
                        }
                        .padding(.vertical, 3)
                        .tag(item.id)
                    }
                }

                HStack {
                    Text("共 \(store.items.count) 条记录")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Spacer()
                    if !store.items.isEmpty {
                        Button("清空历史", role: .destructive) {
                            store.clearAll()
                        }
                        .controlSize(.small)
                    }
                }
                .padding(10)
            }
            .frame(minWidth: 280, maxWidth: 340)

            // Right: Selected capture detail & quick actions
            if let item = selectedItem, let cg = store.loadImage(for: item) {
                VStack(spacing: 12) {
                    Image(nsImage: NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height)))
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.black.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 10))

                    HStack(spacing: 8) {
                        Button {
                            ExportService.copyImageToPasteboard(cg)
                            HUDToast.shared.show("历史截图已复制")
                        } label: {
                            Label("复制", systemImage: "doc.on.doc")
                        }
                        .buttonStyle(.borderedProminent)

                        Button { onPin(cg) } label: { Label("重新贴图", systemImage: "pin.fill") }
                        Button { onBeautify(cg) } label: { Label("美化套壳", systemImage: "sparkles.rectangle.stack") }
                        Button { onProAI(cg, .translate) } label: { Label("AI 翻译", systemImage: "globe") }
                        Button { onProAI(cg, .askCopilot) } label: { Label("问 AI", systemImage: "sparkles") }
                        Button { onSave(cg, .pdf) } label: { Label("导出 PDF", systemImage: "doc.richtext") }

                        Spacer()
                        Button(role: .destructive) {
                            store.delete(id: item.id)
                        } label: {
                            Image(systemName: "trash")
                        }
                    }

                    if !item.ocrText.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("自动 OCR 文本索引").font(.caption.bold()).foregroundColor(.secondary)
                                Spacer()
                                Button("复制文本") {
                                    ExportService.copyTextToPasteboard(item.ocrText)
                                    HUDToast.shared.show("已复制 OCR 文本")
                                }
                                .controlSize(.mini)
                            }
                            ScrollView {
                                Text(item.ocrText)
                                    .font(.caption)
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .frame(maxHeight: 90)
                            .padding(8)
                            .background(Color(nsColor: .controlBackgroundColor))
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                        }
                    }
                }
                .padding(16)
            } else {
                VStack {
                    Text("选择一条截图记录查看详情")
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}
