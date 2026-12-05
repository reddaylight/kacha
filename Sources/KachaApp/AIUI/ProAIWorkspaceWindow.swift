import AppKit
import SwiftUI
import KachaCore

/// Unified Multimodal AI Workspace & Ask-Screenshot Copilot — 2026 Gallery Edition.
public final class ProAIWorkspaceWindowController {
    private var window: NSWindow?

    public init() {}

    @MainActor
    public func show(
        image: CGImage,
        initialMode: ProAITaskMode,
        sourcePin: PinWindowController? = nil,
        onPinImage: @escaping (CGImage) -> Void,
        onOpenSettings: @escaping () -> Void
    ) {
        let view = ProAIWorkspaceView(
            image: image,
            initialMode: initialMode,
            sourcePin: sourcePin,
            onPinImage: onPinImage,
            onOpenSettings: onOpenSettings
        )
        let host = NSHostingController(rootView: view)
        let win = NSWindow(contentViewController: host)
        win.title = "Kacha · AI 视觉工作台"
        win.titlebarAppearsTransparent = true
        win.styleMask = [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView]
        win.backgroundColor = NSColor(calibratedRed: 0.965, green: 0.969, blue: 0.980, alpha: 1.0)
        win.setContentSize(NSSize(width: 1020, height: 680))
        win.center()
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.window = win
    }
}

public struct ProAIWorkspaceView: View {
    public let image: CGImage
    public let sourcePin: PinWindowController?
    public let onPinImage: (CGImage) -> Void
    public let onOpenSettings: () -> Void

    @ObservedObject private var configStore = ConfigStore.shared
    @State private var mode: ProAITaskMode
    @State private var targetLanguage: String = ConfigStore.shared.config.targetTranslationLanguage
    @State private var selectedProviderID: UUID? = ConfigStore.shared.config.activeProvider?.id

    @State private var isRunning = false
    @State private var result: StructuredAIResult?
    @State private var inPlaceTranslatedImage: CGImage?
    @State private var showInPlacePreview = true
    @State private var errorMessage: String?

    @State private var copilotMessages: [CopilotMessage] = []
    @State private var copilotInput: String = ""

    private let languages = ["简体中文", "English", "日本語", "한국어", "Français", "Deutsch", "Español"]

    public init(
        image: CGImage,
        initialMode: ProAITaskMode,
        sourcePin: PinWindowController? = nil,
        onPinImage: @escaping (CGImage) -> Void,
        onOpenSettings: @escaping () -> Void
    ) {
        self.image = image
        self.sourcePin = sourcePin
        self.onPinImage = onPinImage
        self.onOpenSettings = onOpenSettings
        _mode = State(initialValue: initialMode)
    }

    private var activeProvider: AIProviderConfig? {
        if let id = selectedProviderID, let found = configStore.config.providers.first(where: { $0.id == id }) {
            return found
        }
        return configStore.config.activeProvider
    }

    public var body: some View {
        VStack(spacing: 14) {
            // Top Studio Capsule Bar: Recessed Mode Tabs + Model Selector
            HStack(spacing: 10) {
                HStack(spacing: 3) {
                    ForEach(ProAITaskMode.allCases) { m in
                        let active = mode == m
                        Button {
                            withAnimation(.easeOut(duration: 0.15)) {
                                mode = m
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: m.symbolName)
                                    .font(.system(size: 11.5, weight: active ? .semibold : .regular))
                                Text(shortTabLabel(for: m))
                                    .font(.system(size: 12, weight: active ? .semibold : .medium))
                                    .lineLimit(1)
                            }
                            .foregroundColor(active ? .primary : KachaTheme.textSecondary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(active ? KachaTheme.cardBg : Color.clear)
                                    .shadow(color: active ? Color.black.opacity(0.05) : .clear, radius: 5, y: 1)
                            )
                        }
                        .buttonStyle(.plain)
                        .fixedSize()
                    }
                }
                .padding(3)
                .background(Capsule(style: .continuous).fill(KachaTheme.recessedBg))

                Spacer()

                Picker("AI 模型", selection: Binding(
                    get: { selectedProviderID ?? configStore.config.providers.first?.id ?? UUID() },
                    set: { selectedProviderID = $0 }
                )) {
                    ForEach(configStore.config.providers) { p in
                        Text("\(p.name) · \(p.model)").tag(p.id)
                    }
                }
                .labelsHidden()
                .frame(width: 220)

                Button {
                    onOpenSettings()
                } label: {
                    Image(systemName: "slider.horizontal.3")
                }
                .buttonStyle(KachaSecondaryButtonStyle(compact: true))
                .help("配置 API Key 或本地 Ollama")
            }

            // 2-Pane Concentric Workspace
            HStack(spacing: 16) {
                // Left Pane: Concentric Image Vitrine
                VStack(spacing: 12) {
                    if mode == .translate && inPlaceTranslatedImage != nil {
                        Picker("预览", selection: $showInPlacePreview) {
                            Text("就地译文替换").tag(true)
                            Text("原始截图").tag(false)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                    }

                    let previewCG = (mode == .translate && showInPlacePreview) ? (inPlaceTranslatedImage ?? image) : image
                    ZStack {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(KachaTheme.recessedBg.opacity(0.65))
                        Image(nsImage: NSImage(cgImage: previewCG, size: NSSize(width: previewCG.width, height: previewCG.height)))
                            .resizable()
                            .scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .padding(16)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    if mode == .translate, let rendered = inPlaceTranslatedImage {
                        HStack(spacing: 8) {
                            Button {
                                ExportService.copyImageToPasteboard(rendered)
                                HUDToast.shared.show("就地译文图已复制")
                            } label: {
                                Label("复制译文图", systemImage: "doc.on.doc")
                            }
                            .buttonStyle(KachaSecondaryButtonStyle(compact: true))

                            if let pin = sourcePin {
                                Button {
                                    pin.applyInPlaceTranslation(rendered)
                                } label: {
                                    Label("应用到贴图", systemImage: "pin")
                                }
                                .buttonStyle(KachaPrimaryButtonStyle(compact: true))
                            } else {
                                Button {
                                    onPinImage(rendered)
                                } label: {
                                    Label("贴出译文图", systemImage: "pin")
                                }
                                .buttonStyle(KachaPrimaryButtonStyle(compact: true))
                            }
                        }
                    }
                }
                .padding(12)
                .frame(width: 390)
                .kachaConcentricCard(cornerRadius: 20)

                // Right Pane: Concentric AI Sheet / Copilot Conversation
                VStack(alignment: .leading, spacing: 12) {
                    if mode == .askCopilot {
                        copilotPane
                    } else {
                        structuredRecognitionPane
                    }
                }
                .padding(18)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .kachaConcentricCard(cornerRadius: 20)
            }
        }
        .padding(.top, 38)
        .padding([.horizontal, .bottom], 18)
        .background(KachaTheme.canvasBg.ignoresSafeArea())
        .task(id: mode) {
            if mode != .askCopilot {
                await runCurrentTask()
            }
        }
    }

    @ViewBuilder
    private var structuredRecognitionPane: some View {
        HStack {
            if mode == .translate {
                Text("目标语言")
                    .font(.system(size: 12))
                    .foregroundColor(KachaTheme.textSecondary)
                Picker("", selection: $targetLanguage) {
                    ForEach(languages, id: \.self) { lang in
                        Text(lang).tag(lang)
                    }
                }
                .labelsHidden()
                .frame(width: 120)
            }

            Button {
                Task { await runCurrentTask() }
            } label: {
                Label(isRunning ? "识别中…" : "重新执行", systemImage: "arrow.clockwise")
            }
            .buttonStyle(KachaSecondaryButtonStyle(compact: true))
            .disabled(isRunning)

            Spacer()

            if let res = result {
                Text("\(res.durationMs) ms")
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundColor(KachaTheme.textMuted)
            }
        }

        if isRunning {
            VStack(spacing: 12) {
                Spacer()
                ProgressView()
                Text("正在调用 \(activeProvider?.name ?? "AI 引擎") 执行「\(mode.displayName)」…")
                    .font(.system(size: 13))
                    .foregroundColor(KachaTheme.textSecondary)
                Spacer()
            }
            .frame(maxWidth: .infinity)
        } else if let errorMessage {
            VStack(alignment: .leading, spacing: 12) {
                Text("尚未连接视觉模型")
                    .font(.system(size: 14, weight: .semibold))
                Text(errorMessage)
                    .font(.system(size: 12.5))
                    .foregroundColor(KachaTheme.textSecondary)
                    .textSelection(.enabled)
                HStack(spacing: 8) {
                    Button("配置 API Key 或本地 Ollama") {
                        onOpenSettings()
                    }
                    .buttonStyle(KachaPrimaryButtonStyle(compact: true))
                    Button("重试") {
                        Task { await runCurrentTask() }
                    }
                    .buttonStyle(KachaSecondaryButtonStyle(compact: true))
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(KachaTheme.recessedBg))
            Spacer()
        } else if let res = result {
            switch mode {
            case .translate: translateResultView(res)
            case .documentMarkdown: documentResultView(res)
            case .tableCSV: tableResultView(res)
            case .formulaLaTeX: formulaResultView(res)
            case .askCopilot: EmptyView()
            }
        } else {
            Spacer()
        }
    }

    @ViewBuilder
    private func translateResultView(_ res: StructuredAIResult) -> some View {
        HStack {
            Text("翻译结果 · \(targetLanguage)")
                .font(.system(size: 13.5, weight: .semibold))
            Spacer()
            Button {
                ExportService.copyTextToPasteboard(res.primaryOutput)
                HUDToast.shared.show("译文已复制")
            } label: {
                Label("复制译文", systemImage: "doc.on.doc")
            }
            .buttonStyle(KachaPrimaryButtonStyle(compact: true))
        }

        TextEditor(text: .constant(res.primaryOutput))
            .font(.system(size: 13.5))
            .scrollContentBackground(.hidden)
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(KachaTheme.recessedBg.opacity(0.65)))

        if !res.secondaryOutput.isEmpty {
            Text("OCR 原文对照")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(KachaTheme.textMuted)
            ScrollView {
                Text(res.secondaryOutput)
                    .font(.system(size: 12.5))
                    .foregroundColor(KachaTheme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding(10)
            }
            .frame(maxHeight: 140)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(KachaTheme.recessedBg.opacity(0.45)))
        }
    }

    @ViewBuilder
    private func documentResultView(_ res: StructuredAIResult) -> some View {
        HStack(spacing: 8) {
            Text("文档重构")
                .font(.system(size: 13.5, weight: .semibold))
            Spacer()
            Button("导出 .md") {
                saveTextFile(res.primaryOutput, defaultName: "Kacha_Document.md")
            }
            .buttonStyle(KachaSecondaryButtonStyle(compact: true))

            Button("导出 .doc") {
                saveTextFile(res.secondaryOutput, defaultName: "Kacha_Document.doc")
            }
            .buttonStyle(KachaSecondaryButtonStyle(compact: true))

            Button("复制 Markdown") {
                ExportService.copyTextToPasteboard(res.primaryOutput)
                HUDToast.shared.show("已复制 Markdown")
            }
            .buttonStyle(KachaPrimaryButtonStyle(compact: true))
        }

        TextEditor(text: .constant(res.primaryOutput))
            .font(.system(size: 13, design: .monospaced))
            .scrollContentBackground(.hidden)
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(KachaTheme.recessedBg.opacity(0.65)))
    }

    @ViewBuilder
    private func tableResultView(_ res: StructuredAIResult) -> some View {
        HStack(spacing: 8) {
            Text("表格提取 (\(res.tableRows.count) 行)")
                .font(.system(size: 13.5, weight: .semibold))
            Spacer()
            Button("复制 Markdown") {
                ExportService.copyTextToPasteboard(res.secondaryOutput)
                HUDToast.shared.show("已复制 Markdown 表格")
            }
            .buttonStyle(KachaSecondaryButtonStyle(compact: true))

            Button("导出 CSV") {
                saveTextFile(res.primaryOutput, defaultName: "Kacha_Table.csv")
            }
            .buttonStyle(KachaSecondaryButtonStyle(compact: true))

            Button("复制 Excel (TSV)") {
                ExportService.copyTextToPasteboard(ProAIServices.rowsToTSV(res.tableRows))
                HUDToast.shared.show("已复制 TSV，可直接粘贴到 Excel / Numbers")
            }
            .buttonStyle(KachaPrimaryButtonStyle(compact: true))
        }

        if !res.tableRows.isEmpty {
            ScrollView([.horizontal, .vertical]) {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(res.tableRows.enumerated()), id: \.offset) { rowIdx, row in
                        HStack(spacing: 0) {
                            ForEach(Array(row.enumerated()), id: \.offset) { _, cell in
                                Text(cell)
                                    .font(.system(size: 12.5, weight: rowIdx == 0 ? .semibold : .regular))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .frame(minWidth: 92, alignment: .leading)
                                    .background(rowIdx == 0 ? KachaTheme.recessedBg : Color.clear)
                                    .border(KachaTheme.hairlineBorder, width: 0.5)
                                    .textSelection(.enabled)
                            }
                        }
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        } else {
            TextEditor(text: .constant(res.primaryOutput))
                .font(.system(size: 13, design: .monospaced))
                .scrollContentBackground(.hidden)
        }
    }

    @ViewBuilder
    private func formulaResultView(_ res: StructuredAIResult) -> some View {
        HStack(spacing: 8) {
            Text("LaTeX 公式提取")
                .font(.system(size: 13.5, weight: .semibold))
            Spacer()
            Button("复制公式块") {
                ExportService.copyTextToPasteboard("$$\n\(res.primaryOutput)\n$$")
                HUDToast.shared.show("已复制 Markdown 公式块")
            }
            .buttonStyle(KachaSecondaryButtonStyle(compact: true))

            Button("复制纯 LaTeX") {
                ExportService.copyTextToPasteboard(res.primaryOutput)
                HUDToast.shared.show("已复制 LaTeX 代码")
            }
            .buttonStyle(KachaPrimaryButtonStyle(compact: true))
        }

        TextEditor(text: .constant(res.primaryOutput))
            .font(.system(size: 14.5, design: .monospaced))
            .scrollContentBackground(.hidden)
            .frame(minHeight: 150)
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(KachaTheme.recessedBg.opacity(0.65)))

        if !res.secondaryOutput.isEmpty {
            Text("公式说明")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(KachaTheme.textMuted)
            Text(res.secondaryOutput)
                .font(.system(size: 13))
                .textSelection(.enabled)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(KachaTheme.recessedBg.opacity(0.5)))
        }
        Spacer()
    }

    // MARK: - Ask Screenshot AI Copilot

    private var copilotPane: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("问截图 AI 副驾驶")
                .font(.system(size: 14, weight: .semibold))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach([
                        "解释截图核心内容",
                        "分析报错并给修复方案",
                        "提炼待办事项",
                        "优化图中的代码",
                        "审查界面设计与文案"
                    ], id: \.self) { prompt in
                        Button(prompt) {
                            copilotInput = prompt
                            Task { await sendCopilotMessage() }
                        }
                        .buttonStyle(KachaSecondaryButtonStyle(compact: true))
                    }
                }
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.system(size: 12))
                    .foregroundColor(KachaTheme.brandAmber)
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(KachaTheme.brandAmber.opacity(0.10)))
            }

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    if copilotMessages.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 24, weight: .light))
                                .foregroundColor(KachaTheme.textMuted)
                            Text("点击上方快捷指令，或直接围绕当前截图提问")
                                .font(.system(size: 12.5))
                                .foregroundColor(KachaTheme.textMuted)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 48)
                    }
                    ForEach(copilotMessages) { msg in
                        HStack {
                            if msg.role == .user { Spacer(minLength: 44) }
                            VStack(alignment: .leading, spacing: 5) {
                                Text(msg.role == .user ? "你" : "Kacha AI")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundColor(KachaTheme.textMuted)
                                Text(msg.content)
                                    .font(.system(size: 13.5))
                                    .textSelection(.enabled)
                                if msg.role == .assistant {
                                    Button("复制回答") {
                                        ExportService.copyTextToPasteboard(msg.content)
                                        HUDToast.shared.show("已复制 AI 回答")
                                    }
                                    .buttonStyle(.plain)
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundColor(KachaTheme.accentCobalt)
                                }
                            }
                            .padding(12)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(msg.role == .user ? KachaTheme.accentCobalt.opacity(0.10) : KachaTheme.recessedBg)
                            )
                            if msg.role == .assistant { Spacer(minLength: 44) }
                        }
                    }
                }
                .padding(.vertical, 6)
            }

            // Borderless Recessed Composer Capsule
            HStack(spacing: 8) {
                TextField("针对当前截图提问（Enter 发送）…", text: $copilotInput)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .padding(.leading, 8)
                    .onSubmit {
                        Task { await sendCopilotMessage() }
                    }

                Button {
                    Task { await sendCopilotMessage() }
                } label: {
                    if isRunning {
                        ProgressView().scaleEffect(0.6)
                    } else {
                        Text("发送")
                    }
                }
                .buttonStyle(KachaPrimaryButtonStyle(compact: true))
                .disabled(isRunning || copilotInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(6)
            .background(Capsule(style: .continuous).fill(KachaTheme.recessedBg))
        }
    }

    // MARK: - Execution

    private func runCurrentTask() async {
        guard let provider = activeProvider else {
            errorMessage = AIProviderError.missingProvider.localizedDescription
            return
        }
        isRunning = true
        errorMessage = nil
        result = nil

        do {
            let output: StructuredAIResult
            switch mode {
            case .translate:
                output = try await ProAIServices.shared.translateScreenshot(
                    image: image,
                    targetLanguage: targetLanguage,
                    provider: provider,
                    ocrLanguages: configStore.config.ocrLanguages
                )
                if let trans = output.translation, !trans.blocks.isEmpty {
                    let rendered = ImageRenderer.renderInPlaceTranslation(base: image, translation: trans)
                    await MainActor.run {
                        self.inPlaceTranslatedImage = rendered
                        self.showInPlacePreview = true
                    }
                }
            case .documentMarkdown:
                output = try await ProAIServices.shared.recognizeDocument(image: image, provider: provider)
            case .tableCSV:
                output = try await ProAIServices.shared.recognizeTable(image: image, provider: provider)
            case .formulaLaTeX:
                output = try await ProAIServices.shared.recognizeFormula(image: image, provider: provider)
            case .askCopilot:
                return
            }
            await MainActor.run {
                self.result = output
                self.isRunning = false
            }
        } catch {
            await MainActor.run {
                self.errorMessage = error.localizedDescription
                self.isRunning = false
            }
        }
    }

    private func sendCopilotMessage() async {
        let q = copilotInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        guard let provider = activeProvider else {
            errorMessage = AIProviderError.missingProvider.localizedDescription
            return
        }
        let historySnapshot = copilotMessages
        copilotMessages.append(CopilotMessage(role: .user, content: q))
        copilotInput = ""
        isRunning = true
        errorMessage = nil

        do {
            let answer = try await ProAIServices.shared.askCopilot(
                image: image,
                history: historySnapshot,
                question: q,
                provider: provider
            )
            await MainActor.run {
                self.copilotMessages.append(CopilotMessage(role: .assistant, content: answer))
                self.isRunning = false
            }
        } catch {
            await MainActor.run {
                self.errorMessage = error.localizedDescription
                self.isRunning = false
            }
        }
    }

    private func shortTabLabel(for m: ProAITaskMode) -> String {
        switch m {
        case .translate: return "AI 翻译"
        case .documentMarkdown: return "文档 Markdown"
        case .tableCSV: return "表格 CSV"
        case .formulaLaTeX: return "LaTeX 公式"
        case .askCopilot: return "AI 副驾驶"
        }
    }

    private func saveTextFile(_ text: String, defaultName: String) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = defaultName
        if panel.runModal() == .OK, let url = panel.url {
            try? text.write(to: url, atomically: true, encoding: .utf8)
            HUDToast.shared.show("已保存 \(url.lastPathComponent)")
        }
    }
}
