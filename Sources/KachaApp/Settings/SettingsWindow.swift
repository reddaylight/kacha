import AppKit
import SwiftUI
import Carbon
import KachaCore

public final class SettingsWindowController {
    private var window: NSWindow?

    public init() {}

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
        win.titlebarAppearsTransparent = true
        win.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
        win.backgroundColor = NSColor(calibratedRed: 0.965, green: 0.969, blue: 0.980, alpha: 1.0)
        win.setContentSize(NSSize(width: 820, height: 590))
        win.center()
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.window = win
    }
}

private enum SettingsSection: String, CaseIterable, Identifiable {
    case general = "通用与快捷键"
    case ai = "AI 引擎"
    case recording = "录屏增强"
    case privacy = "隐私打码"
    case sync = "跨端同步"
    case about = "关于 Kacha"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .general: return "command"
        case .ai: return "sparkles"
        case .recording: return "record.circle"
        case .privacy: return "shield.lefthalf.filled"
        case .sync: return "arrow.triangle.2.circlepath.icloud"
        case .about: return "camera.aperture"
        }
    }
}

public struct SettingsRootView: View {
    @ObservedObject private var store = ConfigStore.shared
    @State private var selectedSection: SettingsSection = .general

    public init() {}

    public var body: some View {
        HStack(spacing: 0) {
            // Quiet Tactile Porcelain Sidebar — Zero Rainbow Icon Pollution
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(KachaTheme.titaniumInk)
                            .frame(width: 30, height: 30)
                        Image(systemName: "camera.aperture")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(KachaTheme.titaniumContrastFg)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Kacha 咔嚓")
                            .font(.system(size: 13.5, weight: .semibold))
                            .tracking(-0.2)
                        Text("v0.4 · Studio Edition")
                            .font(.system(size: 10.5))
                            .foregroundColor(KachaTheme.textMuted)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 38)
                .padding(.bottom, 14)

                ForEach(SettingsSection.allCases) { section in
                    let isSelected = selectedSection == section
                    Button {
                        withAnimation(.easeOut(duration: 0.14)) {
                            selectedSection = section
                        }
                    } label: {
                        // Concentric Sidebar Item: Outer R=11 = Padding 4 + Badge R=7
                        HStack(spacing: 10) {
                            SidebarIconBadge(symbol: section.symbol, isSelected: isSelected)
                            Text(section.rawValue)
                                .font(.system(size: 12.5, weight: isSelected ? .semibold : .regular))
                                .foregroundColor(isSelected ? .primary : KachaTheme.textSecondary)
                            Spacer()
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .fill(isSelected ? KachaTheme.cardBg : Color.clear)
                                .shadow(color: isSelected ? Color.black.opacity(0.04) : .clear, radius: 6, y: 2)
                        )
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 10)
                }

                Spacer()
            }
            .frame(width: 204)
            .background(KachaTheme.sidebarBg)

            Rectangle()
                .fill(KachaTheme.hairlineBorder)
                .frame(width: 1)

            // Detail Content Area
            Group {
                switch selectedSection {
                case .general: GeneralSettingsTab(store: store)
                case .ai: AISettingsTab(store: store)
                case .recording: RecordingSettingsTab(store: store)
                case .privacy: PrivacySettingsTab(store: store)
                case .sync: SyncSettingsTab(store: store)
                case .about: AboutKachaTab()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.top, 14)
            .background(KachaTheme.canvasBg)
        }
        .frame(width: 820, height: 590)
        .onChange(of: store.config) { _, _ in
            store.save()
        }
    }
}

// MARK: - Live Interactive Shortcut Recorder Button

private struct ShortcutRecorderButton: View {
    @Binding var binding: ShortcutBinding
    @State private var isRecording = false
    @State private var monitor: Any?

    var body: some View {
        Button {
            if isRecording {
                stopRecording()
            } else {
                startRecording()
            }
        } label: {
            KeycapBadge(binding.label, isRecording: isRecording)
        }
        .buttonStyle(.plain)
        .help("点击后直接按下新的组合键即可修改（按 Esc 取消）")
        .onDisappear { stopRecording() }
    }

    private func startRecording() {
        isRecording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53 {
                stopRecording()
                return nil
            }
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            var carbonMods: UInt32 = 0
            if flags.contains(.command) { carbonMods |= UInt32(cmdKey) }
            if flags.contains(.option) { carbonMods |= UInt32(optionKey) }
            if flags.contains(.control) { carbonMods |= UInt32(controlKey) }
            if flags.contains(.shift) { carbonMods |= UInt32(shiftKey) }

            let keyCode = UInt32(event.keyCode)
            let isFunctionKey = (event.keyCode == 122 || event.keyCode == 120 || event.keyCode == 99 || event.keyCode == 118 || event.keyCode == 96 || event.keyCode == 97 || event.keyCode == 98 || event.keyCode == 100)
            guard carbonMods != 0 || isFunctionKey else { return nil }

            let label = ShortcutBinding.formatLabel(keyCode: keyCode, modifiers: carbonMods)
            binding = ShortcutBinding(keyCode: keyCode, modifiers: carbonMods, label: label)
            stopRecording()
            HUDToast.shared.show("快捷键已更新为 \(label)", icon: "keyboard")
            return nil
        }
    }

    private func stopRecording() {
        isRecording = false
        if let m = monitor {
            NSEvent.removeMonitor(m)
            monitor = nil
        }
    }
}

// MARK: - Tab 1: General & Shortcuts

private struct GeneralSettingsTab: View {
    @ObservedObject var store: ConfigStore

    var body: some View {
        Form {
            Section {
                shortcutRow("截屏与标注", binding: $store.config.captureShortcut)
                shortcutRow("贴图剪贴板 (图片 / 文字)", binding: $store.config.pinClipboardShortcut)
                shortcutRow("滚动长截图", binding: $store.config.longCaptureShortcut)
                shortcutRow("区域录屏 / GIF / WebP", binding: $store.config.recordShortcut)
                shortcutRow("快捷离线 OCR", binding: $store.config.quickOCRShortcut)
                shortcutRow("显示 / 隐藏全部贴图", binding: $store.config.togglePinsShortcut)

                HStack {
                    Text("点击任意键帽即可自定义按键组合")
                        .font(.caption)
                        .foregroundColor(KachaTheme.textMuted)
                    Spacer()
                    Button("恢复默认 (⌥ 1 ~ ⌥ 6)") {
                        store.config.captureShortcut = .defaultCapture
                        store.config.pinClipboardShortcut = .defaultPinClipboard
                        store.config.longCaptureShortcut = .defaultLongCapture
                        store.config.recordShortcut = .defaultRecord
                        store.config.quickOCRShortcut = .defaultQuickOCR
                        store.config.togglePinsShortcut = .defaultTogglePins
                        store.save()
                        HUDToast.shared.show("已恢复默认快捷键 ⌥ 1 ~ ⌥ 6", icon: "keyboard")
                    }
                    .buttonStyle(KachaSecondaryButtonStyle(compact: true))
                }
            } header: {
                Text("全局快捷键 · 单手数字键直达")
            }

            Section("截屏体验") {
                Toggle("智能窗口吸附识别", isOn: $store.config.enableSmartWindowSnap)
                Toggle("显示像素网格放大镜与开发者吸色器 (HEX / OKLCH / Tailwind)", isOn: $store.config.showMagnifierInCapture)
                Toggle("复制截图时自动同步保存到目录", isOn: $store.config.autoSaveToDiskOnCopy)
                Toggle("截屏完成播放快门提示音", isOn: $store.config.playShutterSound)

                Picker("默认导出格式", selection: $store.config.defaultExportFormat) {
                    ForEach(ExportImageFormat.allCases) { f in
                        Text(f.displayName).tag(f)
                    }
                }

                HStack {
                    TextField("自动保存目录", text: $store.config.autoSaveDirectory)
                    Button("选择目录…") {
                        let panel = NSOpenPanel()
                        panel.canChooseFiles = false
                        panel.canChooseDirectories = true
                        if panel.runModal() == .OK, let url = panel.url {
                            store.config.autoSaveDirectory = url.path
                        }
                    }
                    .buttonStyle(KachaSecondaryButtonStyle(compact: true))
                }
            }

            Section("系统权限状态") {
                HStack {
                    let granted = ScreenCaptureService.shared.hasScreenRecordingPermission()
                    HStack(spacing: 7) {
                        Circle()
                            .fill(granted ? KachaTheme.brandEmerald : KachaTheme.brandAmber)
                            .frame(width: 7, height: 7)
                        Text(granted ? "屏幕录制权限：已授权" : "屏幕录制权限：尚未授权")
                            .font(.system(size: 12.5, weight: .medium))
                    }
                    Spacer()
                    Button("打开系统设置") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .buttonStyle(KachaSecondaryButtonStyle(compact: true))
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }

    private func shortcutRow(_ title: String, binding: Binding<ShortcutBinding>) -> some View {
        HStack {
            Text(title)
            Spacer()
            ShortcutRecorderButton(binding: binding)
        }
    }
}

// MARK: - Tab 2: BYOK AI Engine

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
        HStack(spacing: 14) {
            VStack(spacing: 10) {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 5) {
                        ForEach(store.config.providers) { provider in
                            let isSelected = (selectedIndex.map { store.config.providers[$0].id == provider.id } ?? false)
                            Button {
                                selectedID = provider.id
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(provider.name)
                                            .font(.system(size: 12.5, weight: .semibold))
                                            .lineLimit(1)
                                        Text(provider.model)
                                            .font(.system(size: 10.5, design: .monospaced))
                                            .foregroundColor(KachaTheme.textMuted)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    if store.config.activeProviderID == provider.id {
                                        Text("默认")
                                            .font(.system(size: 10, weight: .semibold))
                                            .foregroundColor(KachaTheme.titaniumContrastFg)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Capsule().fill(KachaTheme.titaniumInk))
                                    }
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(isSelected ? KachaTheme.recessedBg : Color.clear)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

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
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(KachaSecondaryButtonStyle(compact: true))
            }
            .padding(12)
            .frame(width: 210)
            .kachaConcentricCard(cornerRadius: 18)
            .padding(.leading, 14)
            .padding(.bottom, 14)

            if let idx = selectedIndex {
                Form {
                    Section("服务商配置（支持自带 Key 或本地离线 Ollama）") {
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
                            Text("本地 Ollama 模式无需 API Key，请确保本地已运行 ollama serve。")
                                .font(.caption)
                                .foregroundColor(KachaTheme.textMuted)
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
                        HStack(spacing: 8) {
                            Button("设为默认引擎") {
                                store.config.activeProviderID = store.config.providers[idx].id
                                store.save()
                                HUDToast.shared.show("已设为默认 AI 引擎")
                            }
                            .buttonStyle(KachaPrimaryButtonStyle(compact: true))
                            .disabled(store.config.activeProviderID == store.config.providers[idx].id)

                            Button(isTesting ? "测试中…" : "测试连通性") {
                                testProvider(store.config.providers[idx])
                            }
                            .buttonStyle(KachaSecondaryButtonStyle(compact: true))
                            .disabled(isTesting)

                            Spacer()

                            if store.config.providers.count > 1 {
                                Button("删除") {
                                    let removedID = store.config.providers[idx].id
                                    store.config.providers.remove(at: idx)
                                    if store.config.activeProviderID == removedID {
                                        store.config.activeProviderID = store.config.providers.first?.id
                                    }
                                    selectedID = store.config.providers.first?.id
                                }
                                .buttonStyle(KachaDestructiveGhostButtonStyle())
                            }
                        }

                        if !testingStatus.isEmpty {
                            Text(testingStatus)
                                .font(.caption)
                                .foregroundColor(testingStatus.hasPrefix("✓") ? KachaTheme.brandEmerald : KachaTheme.brandAmber)
                        }
                    }
                }
                .formStyle(.grouped)
                .scrollContentBackground(.hidden)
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

// MARK: - Tab 3: Recording

private struct RecordingSettingsTab: View {
    @ObservedObject var store: ConfigStore

    var body: some View {
        Form {
            Section("录屏演示增强（原生硬件加速）") {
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
        .scrollContentBackground(.hidden)
    }
}

// MARK: - Tab 4: Privacy Auto-Redaction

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
                    .buttonStyle(KachaSecondaryButtonStyle(compact: true))
                }
                ForEach(store.config.privacy.customRegexPatterns, id: \.self) { pat in
                    HStack {
                        Text(pat).font(.caption.monospaced())
                        Spacer()
                        Button("移除") {
                            store.config.privacy.customRegexPatterns.removeAll { $0 == pat }
                        }
                        .buttonStyle(KachaDestructiveGhostButtonStyle())
                    }
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }
}

// MARK: - Tab 5: Open Vendor-Free Config Sync

private struct SyncSettingsTab: View {
    @ObservedObject var store: ConfigStore
    @State private var includeSecrets = false
    @State private var syncStatus: String = ""
    @State private var isSyncing = false

    var body: some View {
        Form {
            Section("开放多端配置同步（macOS ↔ Windows 互通）") {
                Picker("同步方式", selection: $store.config.sync.mode) {
                    ForEach(SyncMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }

                if store.config.sync.mode == .localFolder {
                    HStack {
                        TextField("本地 / Git / Syncthing / OneDrive 同步目录", text: $store.config.sync.folderPath)
                        Button("选择目录…") {
                            let panel = NSOpenPanel()
                            panel.canChooseFiles = false
                            panel.canChooseDirectories = true
                            if panel.runModal() == .OK, let url = panel.url {
                                store.config.sync.folderPath = url.path
                            }
                        }
                        .buttonStyle(KachaSecondaryButtonStyle(compact: true))
                    }
                } else if store.config.sync.mode == .iCloudDrive {
                    Text("同步路径：\(ConfigSyncEngine.shared.iCloudDriveSyncFileURL().path)")
                        .font(.caption)
                        .foregroundColor(KachaTheme.textMuted)
                } else if store.config.sync.mode == .webDAV {
                    TextField("WebDAV 目录或文件 URL", text: $store.config.sync.webDAVURL)
                    TextField("用户名", text: $store.config.sync.webDAVUsername)
                    SecureField("应用密码", text: $store.config.sync.webDAVPassword)
                }

                Toggle("同步时包含 API Key（默认剥离密钥以保障安全）", isOn: $includeSecrets)
            }

            Section("同步操作") {
                HStack(spacing: 10) {
                    Button {
                        runSync(push: true)
                    } label: {
                        Label("上传本地配置", systemImage: "arrow.up.circle")
                    }
                    .buttonStyle(KachaPrimaryButtonStyle(compact: true))
                    .disabled(isSyncing || store.config.sync.mode == .disabled)

                    Button {
                        runSync(push: false)
                    } label: {
                        Label("拉取远端配置", systemImage: "arrow.down.circle")
                    }
                    .buttonStyle(KachaSecondaryButtonStyle(compact: true))
                    .disabled(isSyncing || store.config.sync.mode == .disabled)

                    if isSyncing { ProgressView().scaleEffect(0.7) }
                }

                if !syncStatus.isEmpty {
                    Text(syncStatus)
                        .font(.caption)
                        .foregroundColor(syncStatus.hasPrefix("✓") ? KachaTheme.brandEmerald : KachaTheme.brandAmber)
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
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

// MARK: - Tab 6: About Kacha

private struct AboutKachaTab: View {
    var body: some View {
        VStack(spacing: 20) {
            Spacer()

            // Sculptural Dark Titanium Aperture Emblem
            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(KachaTheme.titaniumInk)
                    .frame(width: 78, height: 78)
                    .shadow(color: Color.black.opacity(0.16), radius: 18, y: 8)
                Image(systemName: "camera.aperture")
                    .font(.system(size: 36, weight: .semibold))
                    .foregroundColor(KachaTheme.titaniumContrastFg)
            }

            VStack(spacing: 6) {
                Text("Kacha 咔嚓")
                    .font(.system(size: 24, weight: .semibold))
                    .tracking(-0.5)
                Text("原生跨平台开源截图 · 贴图 · 离线 OCR · AI 工作台 · 录屏工作室")
                    .font(.system(size: 13))
                    .foregroundColor(KachaTheme.textSecondary)
            }

            HStack(spacing: 8) {
                badgePill("macOS Apple Silicon & Intel")
                badgePill("Windows 10/11 x64")
                badgePill("MIT Open Source")
            }

            Button {
                if let url = URL(string: "https://github.com/reddaylight/kacha") {
                    NSWorkspace.shared.open(url)
                }
            } label: {
                Label("访问 GitHub 开源仓库", systemImage: "arrow.up.right")
            }
            .buttonStyle(KachaPrimaryButtonStyle())
            .padding(.top, 6)

            Spacer()
        }
        .padding(24)
    }

    private func badgePill(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .medium))
            .foregroundColor(KachaTheme.textSecondary)
            .padding(.horizontal, 11)
            .padding(.vertical, 5)
            .background(Capsule().fill(KachaTheme.recessedBg))
    }
}
