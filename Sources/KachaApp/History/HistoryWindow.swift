import AppKit
import SwiftUI
import KachaCore

/// Visual Screenshot History Browser with instant local OCR full-text search — 2026 Gallery Edition.
public final class HistoryWindowController {
    private var window: NSWindow?

    public init() {}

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
        win.title = "Kacha · 截图画廊与全文检索"
        win.titlebarAppearsTransparent = true
        win.styleMask = [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView]
        win.backgroundColor = NSColor(calibratedRed: 0.965, green: 0.969, blue: 0.980, alpha: 1.0)
        win.setContentSize(NSSize(width: 980, height: 650))
        win.center()
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.window = win
    }
}

public struct HistoryBrowserView: View {
    @ObservedObject private var store = HistoryStore.shared
    @State private var searchQuery: String = ""
    @State private var selectedID: UUID?

    public let onPin: (CGImage) -> Void
    public let onProAI: (CGImage, ProAITaskMode) -> Void
    public let onBeautify: (CGImage) -> Void
    public let onSave: (CGImage, ExportImageFormat) -> Void

    public init(
        onPin: @escaping (CGImage) -> Void,
        onProAI: @escaping (CGImage, ProAITaskMode) -> Void,
        onBeautify: @escaping (CGImage) -> Void,
        onSave: @escaping (CGImage, ExportImageFormat) -> Void
    ) {
        self.onPin = onPin
        self.onProAI = onProAI
        self.onBeautify = onBeautify
        self.onSave = onSave
    }

    private var filteredItems: [CaptureHistoryItem] {
        store.filtered(query: searchQuery)
    }

    private var selectedItem: CaptureHistoryItem? {
        filteredItems.first(where: { $0.id == selectedID }) ?? filteredItems.first
    }

    public var body: some View {
        HStack(spacing: 16) {
            // Left: Concentric Searchable Timeline Sidebar
            VStack(spacing: 12) {
                // Recessed Capsule Search Field (Zero harsh wireframe)
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundColor(KachaTheme.textMuted)
                    TextField("搜索画面文字 (离线 OCR 索引)…", text: $searchQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5))
                    if !searchQuery.isEmpty {
                        Button {
                            searchQuery = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(KachaTheme.textMuted)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    Capsule(style: .continuous)
                        .fill(KachaTheme.recessedBg)
                )

                if filteredItems.isEmpty {
                    Spacer()
                    VStack(spacing: 8) {
                        Image(systemName: "photo.on.rectangle.angled")
                            .font(.system(size: 26, weight: .light))
                            .foregroundColor(KachaTheme.textMuted)
                        Text(store.items.isEmpty ? "暂无截图记录" : "未找到匹配的截图")
                            .font(.system(size: 13, weight: .semibold))
                        Text(store.items.isEmpty ? "按下 \(ConfigStore.shared.config.captureShortcut.label) 即可开始捕捉并建立本地检索" : "换个关键词试试")
                            .font(.system(size: 11.5))
                            .foregroundColor(KachaTheme.textMuted)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.horizontal, 18)
                    Spacer()
                } else {
                    ScrollView(showsIndicators: false) {
                        LazyVStack(spacing: 6) {
                            ForEach(filteredItems) { item in
                                let isSelected = (selectedItem?.id == item.id)
                                // Concentric Row: Outer R=16 = Padding 8 + Thumbnail R=8
                                Button {
                                    selectedID = item.id
                                } label: {
                                    HStack(spacing: 11) {
                                        if let cg = store.loadImage(for: item) {
                                            Image(nsImage: NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height)))
                                                .resizable()
                                                .scaledToFill()
                                                .frame(width: 62, height: 46)
                                                .clipped()
                                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                        } else {
                                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                .fill(KachaTheme.recessedBg)
                                                .frame(width: 62, height: 46)
                                        }

                                        VStack(alignment: .leading, spacing: 3) {
                                            HStack(spacing: 5) {
                                                Text(item.createdAt, style: .date)
                                                    .font(.system(size: 12, weight: .semibold))
                                                Text(item.createdAt, style: .time)
                                                    .font(.system(size: 11))
                                                    .foregroundColor(KachaTheme.textMuted)
                                            }
                                            Text("\(item.width) × \(item.height)")
                                                .font(.system(size: 10.5, design: .monospaced))
                                                .foregroundColor(KachaTheme.textMuted)
                                            if !item.ocrText.isEmpty {
                                                Text(item.ocrText.replacingOccurrences(of: "\n", with: " "))
                                                    .font(.system(size: 11))
                                                    .foregroundColor(KachaTheme.textSecondary)
                                                    .lineLimit(1)
                                            }
                                        }
                                        Spacer(minLength: 0)
                                    }
                                    .padding(8)
                                    .background(
                                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                                            .fill(isSelected ? KachaTheme.recessedBg : Color.clear)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                HStack {
                    Text("\(store.items.count) 张历史截图")
                        .font(.system(size: 11.5))
                        .foregroundColor(KachaTheme.textMuted)
                    Spacer()
                    if !store.items.isEmpty {
                        Button("清空全部") {
                            store.clearAll()
                        }
                        .buttonStyle(KachaDestructiveGhostButtonStyle())
                    }
                }
                .padding(.top, 2)
            }
            .padding(14)
            .frame(width: 296)
            .kachaConcentricCard(cornerRadius: 22)

            // Right: Concentric Vitrine Stage + Capsule Action Bar + OCR Sheet
            if let item = selectedItem, let cg = store.loadImage(for: item) {
                VStack(spacing: 14) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(KachaTheme.recessedBg.opacity(0.65))
                        Image(nsImage: NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height)))
                            .resizable()
                            .scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .shadow(color: Color.black.opacity(0.10), radius: 14, y: 5)
                            .padding(20)
                    }
                    .padding(6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .kachaConcentricCard(cornerRadius: 22)

                    HStack(spacing: 8) {
                        Button {
                            ExportService.copyImageToPasteboard(cg)
                            HUDToast.shared.show("历史截图已复制")
                        } label: {
                            Label("复制", systemImage: "doc.on.doc")
                        }
                        .buttonStyle(KachaPrimaryButtonStyle(compact: true))

                        Button { onPin(cg) } label: { Label("贴图", systemImage: "pin") }
                            .buttonStyle(KachaSecondaryButtonStyle(compact: true))
                        Button { onBeautify(cg) } label: { Label("美化", systemImage: "sparkles.rectangle.stack") }
                            .buttonStyle(KachaSecondaryButtonStyle(compact: true))
                        Button { onProAI(cg, .translate) } label: { Label("翻译", systemImage: "globe") }
                            .buttonStyle(KachaSecondaryButtonStyle(compact: true))
                        Button { onProAI(cg, .askCopilot) } label: { Label("问 AI", systemImage: "sparkles") }
                            .buttonStyle(KachaSecondaryButtonStyle(compact: true))
                        Button { onSave(cg, .pdf) } label: { Label("导出 PDF", systemImage: "doc.richtext") }
                            .buttonStyle(KachaSecondaryButtonStyle(compact: true))

                        Spacer()

                        Button {
                            store.delete(id: item.id)
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(KachaDestructiveGhostButtonStyle())
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .kachaConcentricCard(cornerRadius: 20)

                    if !item.ocrText.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("离线 OCR 文本索引")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundColor(KachaTheme.textSecondary)
                                Spacer()
                                Button("复制文字") {
                                    ExportService.copyTextToPasteboard(item.ocrText)
                                    HUDToast.shared.show("已复制 OCR 文本")
                                }
                                .buttonStyle(KachaSecondaryButtonStyle(compact: true))
                            }
                            ScrollView {
                                Text(item.ocrText)
                                    .font(.system(size: 12.5))
                                    .foregroundColor(.primary.opacity(0.86))
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .frame(maxHeight: 84)
                        }
                        .padding(14)
                        .kachaConcentricCard(cornerRadius: 18)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "viewfinder")
                        .font(.system(size: 28, weight: .light))
                        .foregroundColor(KachaTheme.textMuted)
                    Text("在左侧选择一张截图预览详情")
                        .font(.system(size: 13))
                        .foregroundColor(KachaTheme.textSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .kachaConcentricCard(cornerRadius: 22)
            }
        }
        .padding(.top, 38)
        .padding([.horizontal, .bottom], 18)
        .background(KachaTheme.canvasBg.ignoresSafeArea())
    }
}
