import AppKit
import SwiftUI
import KachaCore

public final class SettingsWindowController {
    private var window: NSWindow?

    @MainActor
    public func show() {
        if let existing = window {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let host = NSHostingController(rootView: SettingsRootView())
        let win = NSWindow(contentViewController: host)
        win.title = "Kacha 偏好设置"
        win.styleMask = [.titled, .closable, .miniaturizable]
        win.setContentSize(NSSize(width: 720, height: 540))
        win.center()
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.window = win
    }
}

private struct SettingsRootView: View {
    @ObservedObject private var store = ConfigStore.shared

    var body: some View {
        TabView {
            GeneralSettingsTab(store: store)
                .tabItem { Label("通用与快捷键", systemImage: "gearshape") }

            AISettingsTab(store: store)
                .tabItem { Label("AI 引擎 (Pro)", systemImage: "sparkles") }

            RecordingSettingsTab(store: store)
                .tabItem { Label("录屏与动图", systemImage: "record.circle") }

            PrivacySettingsTab(store: store)
                .tabItem { Label("隐私自动打码", systemImage: "shield.lefthalf.filled") }

            SyncSettingsTab(store: store)
                .tabItem { Label("开放云同步", systemImage: "icloud.and.arrow.up") }
        }
        .padding(16)
        .frame(width: 720, height: 540)
        .onChange(of: store.config) { _, _ in
            store.save()
        }
    }
}

// MARK: - Tab 1: General & Shortcuts

private struct GeneralSettingsTab: View {
    @ObservedObject var store: ConfigStore

    var body: some View {
        Form {
            Section("全局快捷键") {
                shortcutRow("截屏与标注", store.config.captureShortcut.label)
                shortcutRow("贴图剪贴板 (图片 / 文字)", store.config.pinClipboardShortcut.label)
                shortcutRow("滚动长截图", store.config.longCaptureShortcut.label)
                shortcutRow("区域录屏 / GIF / WebP", store.config.recordShortcut.label)
                shortcutRow("快捷离线 OCR", store.config.quickOCRShortcut.label)
                shortcutRow("显示 / 隐藏全部贴图", store.config.togglePinsShortcut.label)
            }

            Section("截屏体验") {
                Toggle("智能窗口吸附识别", isOn: $store.config.enableSmartWindowSnap)
                Toggle("显示像素放大镜与开发者吸色器 (HEX / OKLCH / Tailwind)", isOn: $store.config.showMagnifierInCapture)
                Toggle("复制截图时自动同步保存到目录", isOn: $store.config.autoSaveToDiskOnCopy)
                Toggle("截屏完成播放快门提示音", isOn: $store.config.playShutterSound)

                Picker("默认导出格式", selection: $store.config.defaultExportFormat) {
                    ForEach(ExportImageFormat.allCases) { f in
                        Text(f.displayName).tag(f)
                    }
                }

                HStack {
                    TextField("自动保存目录", text: $store.config.autoSaveDirectory)
                    Button("选择目录...") {
                        let panel = NSOpenPanel()
                        panel.canChooseFiles = false
                        panel.canChooseDirectories = true
                        if panel.runModal() == .OK, let url = panel.url {
                            store.config.autoSaveDirectory = url.path
                        }
                    }
                }
            }

            Section("系统权限状态") {
                HStack {
                    let granted = ScreenCaptureService.shared.hasScreenRecordingPermission()
                    Label(
                        granted ? "屏幕录制权限：已授权" : "屏幕录制权限：尚未授权",
                        systemImage: granted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
                    )
                    .foregroundColor(granted ? .green : .orange)
                    Spacer()
                    Button("打开系统设置") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private func shortcutRow(_ title: String, _ shortcut: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(shortcut)
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color.accentColor.opacity(0.14))
                .clipShape(RoundedRectangle(cornerRadius: 5))
        }
    }
}

// MARK: - Tab 2: BYOK AI Engine (All PixPin Pro AI features free via your own key or local Ollama!)

private struct AISettingsTab: View {
    @ObservedObject var store: ConfigStore
    @State private var selectedID: UUID?
    @State private var testingStatus: String = ""
    @State private var isTesting = false

    private var selectedIndex: Int? {
        if let id = selectedID, let idx = store.config.providers.firstIndex(where: { $0.id == id }) {
            return idx
        }
        if let activeID = store.config.activeProviderID,
           let idx = store.config.providers.firstIndex(where: { $0.id == activeID }) {
            return idx
        }
        return store.config.providers.isEmpty ? nil : 0
    }

    var body: some View {
        HSplitView {
            VStack(spacing: 8) {
                List(selection: $selectedID) {
                    ForEach(store.config.providers) { provider in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(provider.name).font(.subheadline.bold())
                                Text(provider.model).font(.caption2).foregroundColor(.secondary)
                            }
                            Spacer()
                            if store.config.activeProviderID == provider.id {
                                Text("默认")
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.accentColor.opacity(0.2))
                                    .clipShape(Capsule())
                            }
                        }
                        .tag(provider.id)
                    }
                }

                HStack {
                    Button {
                        let custom = AIProviderConfig(
                            name: "自定义 OpenAI 兼容模型",
                            kind: .openAICompatible,
                            baseURL: "https://api.siliconflow.cn/v1",
                            apiKey: "",
                            model: "Qwen/Qwen2.5-VL-72B-Instruct"
                        )
                        store.config.providers.append(custom)
                        selectedID = custom.id
                    } label: {
                        Label("添加服务商", systemImage: "plus")
                    }
                    .controlSize(.small)
                    Spacer()
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 6)
            }
            .frame(minWidth: 210, maxWidth: 240)

            if let idx = selectedIndex {
                Form {
                    Section("服务商配置（支持自带 Key 或完全离线 Ollama）") {
                        TextField("显示名称", text: $store.config.providers[idx].name)
                        Picker("接口协议", selection: $store.config.providers[idx].kind) {
                            ForEach(AIProviderKind.allCases) { kind in
                                Text(kind.displayName).tag(kind)
                            }
                        }
                        TextField("Base URL", text: $store.config.providers[idx].baseURL)
                        TextField("视觉模型名称 (Model)", text: $store.config.providers[idx].model)

                        if store.config.providers[idx].kind != .ollama {
                            SecureField("API Key (仅保存在本地 config.json)", text: $store.config.providers[idx].apiKey)
                        } else {
                            Text("本地 Ollama 模式无需 API Key，请确保本地已运行 `ollama serve` 并拉取视觉模型（如 `ollama pull qwen2.5vl:7b`）。")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }

                    Section("翻译默认目标语言") {
                        Picker("目标语言", selection: $store.config.targetTranslationLanguage) {
                            ForEach(["简体中文", "English", "日本語", "한국어", "Français", "Deutsch"], id: \.self) { lang in
                                Text(lang).tag(lang)
                            }
                        }
                    }

                    Section {
                        HStack {
                            Button("设为默认 AI 引擎") {
                                store.config.activeProviderID = store.config.providers[idx].id
                                store.save()
                                HUDToast.shared.show("已设为默认 AI 引擎")
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(store.config.activeProviderID == store.config.providers[idx].id)

                            Button(isTesting ? "测试中..." : "测试连通性") {
                                testProvider(store.config.providers[idx])
                            }
                            .disabled(isTesting)

                            Spacer()

                            if store.config.providers.count > 1 {
                                Button("删除", role: .destructive) {
                                    let removedID = store.config.providers[idx].id
                                    store.config.providers.remove(at: idx)
                                    if store.config.activeProviderID == removedID {
                                        store.config.activeProviderID = store.config.providers.first?.id
                                    }
                                    selectedID = store.config.providers.first?.id
                                }
                            }
                        }

                        if !testingStatus.isEmpty {
                            Text(testingStatus)
                                .font(.caption)
                                .foregroundColor(testingStatus.hasPrefix("✓") ? .green : .orange)
                        }
                    }
                }
                .formStyle(.grouped)
            }
        }
    }

    private func testProvider(_ provider: AIProviderConfig) {
        isTesting = true
        testingStatus = "正在连接 \(provider.name)..."
        Task {
            do {
                let reply = try await AIProviderClient.shared.testConnection(provider: provider)
                await MainActor.run {
                    isTesting = false
                    testingStatus = "✓ 连接成功！模型响应: \(reply)"
                }
            } catch {
                await MainActor.run {
                    isTesting = false
                    testingStatus = "✗ 连接失败: \(error.localizedDescription)"
                }
            }
        }
    }
}

// MARK: - Tab 3: Recording & Pro Overlays

private struct RecordingSettingsTab: View {
    @ObservedObject var store: ConfigStore

    var body: some View {
        Form {
            Section("录屏增强 (PixPin Pro 特性，macOS 原生支持)") {
                Toggle("实时显示键盘按键 HUD 悬浮提示", isOn: $store.config.recording.showKeystrokeHUD)
                Toggle("实时显示鼠标左/右键点击波纹动画", isOn: $store.config.recording.showMouseClicks)
                Toggle("默认开启圆形摄像头画中画 (可自由拖拽)", isOn: $store.config.recording.showWebcamPiP)
            }

            Section("导出参数") {
                Picker("默认导出格式", selection: $store.config.recording.defaultFormat) {
                    ForEach(RecordingExportFormat.allCases) { f in
                        Text(f.displayName).tag(f)
                    }
                }
                Stepper("视频录制帧率: \(store.config.recording.videoFPS) FPS", value: $store.config.recording.videoFPS, in: 15...60, step: 5)
                Stepper("动图默认帧率: \(store.config.recording.gifFPS) FPS", value: $store.config.recording.gifFPS, in: 6...30, step: 1)
                Stepper("动图最大宽度: \(store.config.recording.maxGifWidth) px", value: $store.config.recording.maxGifWidth, in: 480...1920, step: 80)
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Tab 4: Privacy Auto-Redaction (Innovation!)

private struct PrivacySettingsTab: View {
    @ObservedObject var store: ConfigStore
    @State private var newRegex: String = ""

    var body: some View {
        Form {
            Section("一键隐私自动打码识别类型") {
                Picker("遮挡样式", selection: $store.config.privacy.redactionStyle) {
                    ForEach(RedactionStyle.allCases) { s in
                        Text(s.displayName).tag(s)
                    }
                }
                Toggle("API Key / Secret / Password Token (sk-, AIza, ghp_, AKIA...)", isOn: $store.config.privacy.autoDetectAPIKeys)
                Toggle("JWT 令牌 (eyJ...)", isOn: $store.config.privacy.autoDetectJWT)
                Toggle("电子邮箱地址", isOn: $store.config.privacy.autoDetectEmails)
                Toggle("手机与国际电话号码", isOn: $store.config.privacy.autoDetectPhones)
                Toggle("公网 / 内网 IPv4 地址", isOn: $store.config.privacy.autoDetectIPs)
                Toggle("中国 18 位身份证号码", isOn: $store.config.privacy.autoDetectIDCards)
                Toggle("银行卡 / 信用卡号 (Luhn 校验防误报)", isOn: $store.config.privacy.autoDetectBankCards)
            }

            Section("自定义敏感词正则表达式") {
                HStack {
                    TextField("例如：INTERNAL-[0-9]{6}", text: $newRegex)
                    Button("添加") {
                        let trimmed = newRegex.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !trimmed.isEmpty {
                            store.config.privacy.customRegexPatterns.append(trimmed)
                            newRegex = ""
                        }
                    }
                }
                ForEach(store.config.privacy.customRegexPatterns, id: \.self) { pat in
                    HStack {
                        Text(pat).font(.caption.monospaced())
                        Spacer()
                        Button("移除") {
                            store.config.privacy.customRegexPatterns.removeAll { $0 == pat }
                        }
                        .controlSize(.mini)
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Tab 5: Open Vendor-Free Config Sync (PixPin Pro!)

private struct SyncSettingsTab: View {
    @ObservedObject var store: ConfigStore
    @State private var includeSecrets = false
    @State private var syncStatus: String = ""
    @State private var isSyncing = false

    var body: some View {
        Form {
            Section("开放多端配置同步（不绑定厂商账号）") {
                Picker("同步方式", selection: $store.config.sync.mode) {
                    ForEach(SyncMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }

                if store.config.sync.mode == .localFolder {
                    HStack {
                        TextField("本地 / Git / Syncthing / Dropbox 同步目录", text: $store.config.sync.folderPath)
                        Button("选择目录...") {
                            let panel = NSOpenPanel()
                            panel.canChooseFiles = false
                            panel.canChooseDirectories = true
                            if panel.runModal() == .OK, let url = panel.url {
                                store.config.sync.folderPath = url.path
                            }
                        }
                    }
                } else if store.config.sync.mode == .iCloudDrive {
                    Text("同步路径：\(ConfigSyncEngine.shared.iCloudDriveSyncFileURL().path)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                } else if store.config.sync.mode == .webDAV {
                    TextField("WebDAV 目录或文件 URL", text: $store.config.sync.webDAVURL)
                    TextField("用户名", text: $store.config.sync.webDAVUsername)
                    SecureField("应用密码", text: $store.config.sync.webDAVPassword)
                }

                Toggle("同步时包含 API Key（默认剥离密钥以保障安全）", isOn: $includeSecrets)
            }

            Section("同步操作") {
                HStack(spacing: 12) {
                    Button {
                        runSync(push: true)
                    } label: {
                        Label("上传本地配置", systemImage: "arrow.up.circle")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isSyncing || store.config.sync.mode == .disabled)

                    Button {
                        runSync(push: false)
                    } label: {
                        Label("拉取远端配置", systemImage: "arrow.down.circle")
                    }
                    .disabled(isSyncing || store.config.sync.mode == .disabled)

                    if isSyncing { ProgressView().scaleEffect(0.7) }
                }

                if !syncStatus.isEmpty {
                    Text(syncStatus)
                        .font(.caption)
                        .foregroundColor(syncStatus.hasPrefix("✓") ? .green : .orange)
                }
            }
        }
        .formStyle(.grouped)
    }

    private func runSync(push: Bool) {
        isSyncing = true
        syncStatus = push ? "正在上传配置..." : "正在拉取远端配置..."
        let snapshot = store.config
        let withSecrets = includeSecrets

        Task {
            do {
                if push {
                    try await ConfigSyncEngine.shared.pushConfig(snapshot, includeSecrets: withSecrets)
                    await MainActor.run {
                        store.config.sync.lastSyncedAt = Date()
                        store.save()
                        isSyncing = false
                        syncStatus = "✓ 配置上传成功"
                    }
                } else {
                    let imported = try await ConfigSyncEngine.shared.pullConfig(using: snapshot)
                    await MainActor.run {
                        store.config = imported
                        store.save()
                        isSyncing = false
                        syncStatus = "✓ 配置已同步并生效"
                    }
                }
            } catch {
                await MainActor.run {
                    isSyncing = false
                    syncStatus = "✗ 同步失败: \(error.localizedDescription)"
                }
            }
        }
    }
}
