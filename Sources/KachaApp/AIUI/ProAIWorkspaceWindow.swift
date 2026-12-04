import AppKit
import SwiftUI
import KachaCore

/// Unified PixPin Pro AI Workspace + Kacha Ask-Screenshot Copilot.
public final class ProAIWorkspaceWindowController {
    private var window: NSWindow?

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
        win.title = "Kacha AI Pro 工作台 — \(initialMode.displayName)"
        win.styleMask = [.titled, .closable, .resizable, .miniaturizable]
        win.setContentSize(NSSize(width: 980, height: 660))
        win.center()
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.window = win
    }
}

private struct ProAIWorkspaceView: View {
    let image: CGImage
    let sourcePin: PinWindowController?
    let onPinImage: (CGImage) -> Void
    let onOpenSettings: () -> Void

    @ObservedObject private var configStore = ConfigStore.shared
    @State private var mode: ProAITaskMode
    @State private var targetLanguage: String = ConfigStore.shared.config.targetTranslationLanguage
    @State private var selectedProviderID: UUID? = ConfigStore.shared.config.activeProvider?.id

    @State private var isRunning = false
    @State private var result: StructuredAIResult?
    @State private var inPlaceTranslatedImage: CGImage?
    @State private var showInPlacePreview = true
    @State private var errorMessage: String?

    // Copilot state
    @State private var copilotMessages: [CopilotMessage] = []
    @State private var copilotInput: String = ""

    private let languages = ["简体中文", "English", "日本語", "한국어", "Français", "Deutsch", "Español"]

    init(
        image: CGImage,
        initialMode: ProAITaskMode,
        sourcePin: PinWindowController?,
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

    var body: some View {
        VStack(spacing: 0) {
            // Top bar: Mode selector + BYOK provider picker + action button
            HStack(spacing: 10) {
                Picker("功能", selection: $mode) {
                    ForEach(ProAITaskMode.allCases) { m in
                        Label(m.displayName, systemImage: m.symbolName).tag(m)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 560)

                Spacer()

                Picker("AI 模型", selection: Binding(
                    get: { selectedProviderID ?? configStore.config.providers.first?.id ?? UUID() },
                    set: { selectedProviderID = $0 }
                )) {
                    ForEach(configStore.config.providers) { p in
                        Text("\(p.name) (\(p.model))").tag(p.id)
                    }
                }
                .labelsHidden()
                .frame(width: 220)

                Button {
                    onOpenSettings()
                } label: {
                    Image(systemName: "gearshape")
                }
                .help("配置 API Key 或本地 Ollama")
            }
            .padding(12)
            .background(Color(nsColor: .windowBackgroundColor))

            Divider()

            HSplitView {
                // Left Pane: Original / In-Place Translated Image Preview
                VStack(spacing: 10) {
                    if mode == .translate && inPlaceTranslatedImage != nil {
                        Picker("预览", selection: $showInPlacePreview) {
                            Text("就地译文替换 (Pro)").tag(true)
                            Text("原始截图").tag(false)
                        }
                        .pickerStyle(.segmented)
                    }

                    let previewCG = (mode == .translate && showInPlacePreview) ? (inPlaceTranslatedImage ?? image) : image
                    Image(nsImage: NSImage(cgImage: previewCG, size: NSSize(width: previewCG.width, height: previewCG.height)))
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.black.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 8))

                    if mode == .translate, let rendered = inPlaceTranslatedImage {
                        HStack(spacing: 8) {
                            Button {
                                ExportService.copyImageToPasteboard(rendered)
                                HUDToast.shared.show("就地译文图已复制")
                            } label: {
                                Label("复制译文图", systemImage: "doc.on.doc")
                            }
                            if let pin = sourcePin {
                                Button {
                                    pin.applyInPlaceTranslation(rendered)
                                } label: {
                                    Label("应用到当前贴图", systemImage: "pin.fill")
                                }
                                .buttonStyle(.borderedProminent)
                            } else {
                                Button {
                                    onPinImage(rendered)
                                } label: {
                                    Label("贴出译文图", systemImage: "pin.fill")
                                }
                                .buttonStyle(.borderedProminent)
                            }
                        }
                        .controlSize(.small)
                    }
                }
                .padding(14)
                .frame(minWidth: 320, idealWidth: 420)

                // Right Pane: Mode-specific Pro Workspace
                VStack(alignment: .leading, spacing: 12) {
                    if mode == .askCopilot {
                        copilotPane
                    } else {
                        structuredRecognitionPane
                    }
                }
                .padding(14)
                .frame(minWidth: 400)
            }
        }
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
                Text("目标语言:")
                    .font(.caption)
                    .foregroundColor(.secondary)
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
                Label(isRunning ? "识别中..." : "重新执行", systemImage: "arrow.clockwise")
            }
            .disabled(isRunning)

            Spacer()

            if let res = result {
                Text("\(res.durationMs) ms")
                    .font(.caption.monospacedDigit())
                    .foregroundColor(.secondary)
            }
        }

        if isRunning {
            VStack(spacing: 12) {
                Spacer()
                ProgressView()
                Text("正在调用 \(activeProvider?.name ?? "AI 引擎") 执行「\(mode.displayName)」...")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                Spacer()
            }
            .frame(maxWidth: .infinity)
        } else if let errorMessage {
            VStack(alignment: .leading, spacing: 12) {
                Label("无法执行 AI 识别", systemImage: "exclamationmark.triangle.fill")
                    .font(.headline)
                    .foregroundColor(.orange)
                Text(errorMessage)
                    .font(.body)
                    .textSelection(.enabled)
                HStack {
                    Button("打开 AI 引擎配置 (填 API Key 或选 Ollama)") {
                        onOpenSettings()
                    }
                    .buttonStyle(.borderedProminent)
                    Button("重试") {
                        Task { await runCurrentTask() }
                    }
                }
                Spacer()
            }
            .padding()
            .background(Color.orange.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: 10))
        } else if let res = result {
            switch mode {
            case .translate:
                translateResultView(res)
            case .documentMarkdown:
                documentResultView(res)
            case .tableCSV:
                tableResultView(res)
            case .formulaLaTeX:
                formulaResultView(res)
            case .askCopilot:
                EmptyView()
            }
        } else {
            Spacer()
        }
    }

    @ViewBuilder
    private func translateResultView(_ res: StructuredAIResult) -> some View {
        HStack {
            Text("翻译结果 (\(targetLanguage))").font(.headline)
            Spacer()
            Button {
                ExportService.copyTextToPasteboard(res.primaryOutput)
                HUDToast.shared.show("译文已复制")
            } label: {
                Label("复制译文", systemImage: "doc.on.doc")
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }

        TextEditor(text: .constant(res.primaryOutput))
            .font(.system(size: 14))
            .padding(6)
            .background(Color(nsColor: .textBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 8))

        if !res.secondaryOutput.isEmpty {
            Text("OCR 原文对照").font(.caption.bold()).foregroundColor(.secondary)
            ScrollView {
                Text(res.secondaryOutput)
                    .font(.system(size: 12.5))
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding(8)
            }
            .frame(maxHeight: 150)
            .background(Color(nsColor: .controlBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
    }

    @ViewBuilder
    private func documentResultView(_ res: StructuredAIResult) -> some View {
        HStack {
            Text("文档重构 (Markdown / Word)").font(.headline)
            Spacer()
            Button("复制 Markdown") {
                ExportService.copyTextToPasteboard(res.primaryOutput)
                HUDToast.shared.show("已复制 Markdown")
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)

            Button("导出 .md") {
                saveTextFile(res.primaryOutput, defaultName: "Kacha_Document.md")
            }
            .controlSize(.small)

            Button("导出 Word (.doc)") {
                saveTextFile(res.secondaryOutput, defaultName: "Kacha_Document.doc")
            }
            .controlSize(.small)
        }

        TextEditor(text: .constant(res.primaryOutput))
            .font(.system(size: 13, design: .monospaced))
            .padding(6)
            .background(Color(nsColor: .textBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    @ViewBuilder
    private func tableResultView(_ res: StructuredAIResult) -> some View {
        HStack {
            Text("表格识别 (\(res.tableRows.count) 行)").font(.headline)
            Spacer()
            Button("复制 Excel (TSV)") {
                ExportService.copyTextToPasteboard(ProAIServices.rowsToTSV(res.tableRows))
                HUDToast.shared.show("已复制 TSV，可直接粘贴到 Excel / Numbers")
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)

            Button("复制 Markdown") {
                ExportService.copyTextToPasteboard(res.secondaryOutput)
                HUDToast.shared.show("已复制 Markdown 表格")
            }
            .controlSize(.small)

            Button("导出 CSV") {
                saveTextFile(res.primaryOutput, defaultName: "Kacha_Table.csv")
            }
            .controlSize(.small)
        }

        if !res.tableRows.isEmpty {
            ScrollView([.horizontal, .vertical]) {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(res.tableRows.enumerated()), id: \.offset) { rowIdx, row in
                        HStack(spacing: 0) {
                            ForEach(Array(row.enumerated()), id: \.offset) { _, cell in
                                Text(cell)
                                    .font(.system(size: 12.5, weight: rowIdx == 0 ? .bold : .regular))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .frame(minWidth: 90, alignment: .leading)
                                    .background(rowIdx == 0 ? Color.accentColor.opacity(0.14) : (rowIdx % 2 == 0 ? Color.clear : Color.gray.opacity(0.06)))
                                    .border(Color.gray.opacity(0.22), width: 0.5)
                                    .textSelection(.enabled)
                            }
                        }
                    }
                }
            }
            .background(Color(nsColor: .textBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 8))
        } else {
            TextEditor(text: .constant(res.primaryOutput))
                .font(.system(size: 13, design: .monospaced))
        }
    }

    @ViewBuilder
    private func formulaResultView(_ res: StructuredAIResult) -> some View {
        HStack {
            Text("LaTeX 公式识别").font(.headline)
            Spacer()
            Button("复制纯 LaTeX") {
                ExportService.copyTextToPasteboard(res.primaryOutput)
                HUDToast.shared.show("已复制 LaTeX 代码")
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)

            Button("复制 $$ 公式块") {
                ExportService.copyTextToPasteboard("$$\n\(res.primaryOutput)\n$$")
                HUDToast.shared.show("已复制 Markdown 公式块")
            }
            .controlSize(.small)
        }

        TextEditor(text: .constant(res.primaryOutput))
            .font(.system(size: 15, design: .monospaced))
            .frame(minHeight: 160)
            .padding(8)
            .background(Color(nsColor: .textBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 8))

        if !res.secondaryOutput.isEmpty {
            Text("公式说明").font(.caption.bold()).foregroundColor(.secondary)
            Text(res.secondaryOutput)
                .font(.body)
                .textSelection(.enabled)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(nsColor: .controlBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 8))
        }
        Spacer()
    }

    // MARK: - Innovation: Ask Screenshot AI Copilot

    private var copilotPane: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("问截图 AI 副驾驶").font(.headline)

            // Quick prompt chips
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach([
                        "解释这张截图的核心内容",
                        "分析报错原因并给出修复方案",
                        "提炼待办事项清单",
                        "把图里的代码重写得更优雅",
                        "审查界面设计与文案问题"
                    ], id: \.self) { prompt in
                        Button(prompt) {
                            copilotInput = prompt
                            Task { await sendCopilotMessage() }
                        }
                        .controlSize(.small)
                        .buttonStyle(.bordered)
                    }
                }
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundColor(.orange)
                    .padding(8)
                    .background(Color.orange.opacity(0.1))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    if copilotMessages.isEmpty {
                        Text("点击上方快捷指令，或直接输入关于这张截图的任何问题。")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .padding(.top, 24)
                    }
                    ForEach(copilotMessages) { msg in
                        HStack {
                            if msg.role == .user { Spacer(minLength: 40) }
                            VStack(alignment: .leading, spacing: 4) {
                                Text(msg.role == .user ? "你" : "Kacha AI")
                                    .font(.caption2.bold())
                                    .foregroundColor(.secondary)
                                Text(msg.content)
                                    .font(.system(size: 13.5))
                                    .textSelection(.enabled)
                                if msg.role == .assistant {
                                    Button("复制回答") {
                                        ExportService.copyTextToPasteboard(msg.content)
                                        HUDToast.shared.show("已复制 AI 回答")
                                    }
                                    .buttonStyle(.plain)
                                    .font(.caption2)
                                    .foregroundColor(.accentColor)
                                }
                            }
                            .padding(10)
                            .background(msg.role == .user ? Color.accentColor.opacity(0.18) : Color(nsColor: .controlBackgroundColor))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            if msg.role == .assistant { Spacer(minLength: 40) }
                        }
                    }
                }
                .padding(.vertical, 6)
            }

            HStack(spacing: 8) {
                TextField("针对截图提问（回车发送）...", text: $copilotInput)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit {
                        Task { await sendCopilotMessage() }
                    }
                Button {
                    Task { await sendCopilotMessage() }
                } label: {
                    if isRunning {
                        ProgressView().scaleEffect(0.6)
                    } else {
                        Label("发送", systemImage: "paperplane.fill")
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(isRunning || copilotInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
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

    private func saveTextFile(_ text: String, defaultName: String) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = defaultName
        if panel.runModal() == .OK, let url = panel.url {
            try? text.write(to: url, atomically: true, encoding: .utf8)
            HUDToast.shared.show("已保存 \(url.lastPathComponent)")
        }
    }
}
