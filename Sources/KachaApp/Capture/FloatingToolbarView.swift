import SwiftUI
import KachaCore

public final class CaptureToolbarState: ObservableObject {
    @Published public var activeTool: AnnotationToolKind = .select
    @Published public var activeColor: RGBAColor = .red
    @Published public var strokeWidth: Double = 4.0
    @Published public var isFilled: Bool = false
    @Published public var canUndo: Bool = false
    @Published public var canRedo: Bool = false
    @Published public var isRedactingPrivacy: Bool = false

    public var onSelectTool: ((AnnotationToolKind) -> Void)?
    public var onUndo: (() -> Void)?
    public var onRedo: (() -> Void)?
    public var onAutoPrivacyRedact: (() -> Void)?
    public var onBeautify: (() -> Void)?
    public var onOCR: (() -> Void)?
    public var onProAI: ((ProAITaskMode) -> Void)?
    public var onLongCapture: (() -> Void)?
    public var onStartRecording: (() -> Void)?
    public var onPin: (() -> Void)?
    public var onSave: ((ExportImageFormat) -> Void)?
    public var onCopy: (() -> Void)?
    public var onCancel: (() -> Void)?

    public init() {}
}

/// CleanShot X / Raycast Grade 90-9-1 Unified Studio Floating Toolbar.
/// Zero rainbow pills: 90% monochrome frosted obsidian, 9% translucent silver glass, 1 crisp pure-white primary CTA (`复制`).
public struct FloatingToolbarView: View {
    @ObservedObject public var state: CaptureToolbarState
    @State private var showStylePopover = false
    @State private var showAISuitePopover = false
    @State private var showExportPopover = false

    private let primaryTools: [AnnotationToolKind] = [
        .select, .rectangle, .ellipse, .arrow, .line,
        .freehand, .highlighter, .stepNumber, .text,
        .mosaic, .blur, .smartErase
    ]

    private let paletteChoices: [(String, RGBAColor)] = [
        ("绯红 (默认)", .red),
        ("琥珀橙", .orange),
        ("明黄", .yellow),
        ("翠绿", .green),
        ("钴蓝", .blue),
        ("暮紫", .purple),
        ("纯白", .white),
        ("曜黑", .black)
    ]

    public init(state: CaptureToolbarState) {
        self.state = state
    }

    public var body: some View {
        // Unified Concentric Studio Dock: Outer R=16px = Padding 6px + Inner Button R=10px
        VStack(spacing: 6) {
            // Tier 1: Precision Vector Tools + Undo/Redo + Compact Single-Dot Style Pill
            HStack(spacing: 3) {
                ForEach(primaryTools) { tool in
                    ToolbarIconButton(
                        symbol: tool == .text ? "character.cursor.ibeam" : tool.symbolName,
                        helpText: tool.displayName,
                        isSelected: state.activeTool == tool
                    ) {
                        withAnimation(.spring(response: 0.2, dampingFraction: 0.8)) {
                            state.activeTool = tool
                        }
                        state.onSelectTool?(tool)
                    }
                }

                glassDivider

                ToolbarIconButton(symbol: "arrow.uturn.backward", helpText: "撤销 (⌘Z)", isDisabled: !state.canUndo) {
                    state.onUndo?()
                }
                ToolbarIconButton(symbol: "arrow.uturn.forward", helpText: "重做 (⌘⇧Z)", isDisabled: !state.canRedo) {
                    state.onRedo?()
                }

                glassDivider

                // Collapsed Style Capsule: 1 True-Color Dot + Stroke Weight Label (Opens clean tactile popover)
                Button {
                    showStylePopover.toggle()
                } label: {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(Color(nsColor: state.activeColor.nsColor))
                            .frame(width: 11, height: 11)
                            .overlay(Circle().stroke(Color.white.opacity(0.85), lineWidth: 1.2))
                        Text("\(Int(round(state.strokeWidth)))pt")
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundColor(.white.opacity(0.9))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundColor(.white.opacity(0.55))
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.white.opacity(0.10))
                    )
                }
                .buttonStyle(.plain)
                .fixedSize()
                .help("画笔色彩与线条粗细")
                .popover(isPresented: $showStylePopover, arrowEdge: .bottom) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("标注色彩")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.secondary)
                        HStack(spacing: 8) {
                            ForEach(paletteChoices, id: \.0) { item in
                                let selected = state.activeColor == item.1
                                Button {
                                    state.activeColor = item.1
                                } label: {
                                    Circle()
                                        .fill(Color(nsColor: item.1.nsColor))
                                        .frame(width: 18, height: 18)
                                        .overlay(
                                            Circle()
                                                .strokeBorder(selected ? Color.primary : Color.gray.opacity(0.3), lineWidth: selected ? 2 : 1)
                                        )
                                }
                                .buttonStyle(.plain)
                                .help(item.0)
                            }
                        }

                        Text("线条粗细")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.secondary)
                        HStack(spacing: 6) {
                            ForEach([(2.5, "细 2pt"), (4.0, "标准 4pt"), (8.0, "粗 8pt")], id: \.0) { preset in
                                let active = abs(state.strokeWidth - preset.0) < 0.8
                                Button {
                                    state.strokeWidth = preset.0
                                } label: {
                                    Text(preset.1)
                                        .font(.system(size: 11.5, weight: active ? .semibold : .regular))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(
                                            Capsule().fill(active ? Color.primary.opacity(0.14) : Color.clear)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        if state.activeTool == .rectangle || state.activeTool == .ellipse {
                            Toggle("实心填充模式", isOn: $state.isFilled)
                                .font(.system(size: 12))
                                .controlSize(.small)
                        }
                    }
                    .padding(14)
                }
            }

            // Ultra-subtle studio hairline separating vector tools & workflow actions
            Rectangle()
                .fill(Color.white.opacity(0.08))
                .frame(width: 496, height: 1)

            // Tier 2: Quiet Monochrome Workflow Actions + 1 Pure White Primary CTA ("复制")
            HStack(spacing: 4) {
                ToolbarQuietPill(
                    icon: state.isRedactingPrivacy ? "hourglass" : "shield.lefthalf.filled",
                    label: "打码",
                    helpText: "一键自动检测并遮挡 API Key、邮箱、手机号、身份证、银行卡"
                ) {
                    state.onAutoPrivacyRedact?()
                }

                ToolbarQuietPill(
                    icon: "sparkles.rectangle.stack",
                    label: "美化",
                    helpText: "背景、圆角阴影与窗口样机套壳工作室"
                ) {
                    state.onBeautify?()
                }

                glassDivider

                ToolbarQuietPill(
                    icon: "text.viewfinder",
                    label: "OCR",
                    helpText: "本地离线高精度 OCR 与二维码识别"
                ) {
                    state.onOCR?()
                }

                ToolbarQuietPill(
                    icon: "globe",
                    label: "翻译",
                    helpText: "原文对照 + 截图内自动采色就地替换译文"
                ) {
                    state.onProAI?(.translate)
                }

                Button {
                    showAISuitePopover.toggle()
                } label: {
                    HStack(spacing: 4.5) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 11, weight: .medium))
                        Text("AI 套件")
                            .font(.system(size: 11.5, weight: .medium))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundColor(.white.opacity(0.5))
                    }
                    .foregroundColor(.white.opacity(0.9))
                    .padding(.horizontal, 9)
                    .frame(height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.white.opacity(0.08))
                    )
                }
                .buttonStyle(.plain)
                .fixedSize()
                .popover(isPresented: $showAISuitePopover, arrowEdge: .bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        popoverActionRow("文档转 Markdown / Word", icon: "doc.richtext") {
                            showAISuitePopover = false
                            state.onProAI?(.documentMarkdown)
                        }
                        popoverActionRow("表格识别导出 CSV / Excel", icon: "tablecells") {
                            showAISuitePopover = false
                            state.onProAI?(.tableCSV)
                        }
                        popoverActionRow("数学公式识别 LaTeX", icon: "function") {
                            showAISuitePopover = false
                            state.onProAI?(.formulaLaTeX)
                        }
                        Divider().padding(.vertical, 2)
                        popoverActionRow("问截图 AI 副驾驶", icon: "sparkles") {
                            showAISuitePopover = false
                            state.onProAI?(.askCopilot)
                        }
                    }
                    .padding(8)
                    .frame(width: 210)
                }

                glassDivider

                ToolbarQuietPill(
                    icon: "scroll",
                    label: "长截图",
                    helpText: "进入实时滚动长截图拼接模式"
                ) {
                    state.onLongCapture?()
                }

                ToolbarQuietPill(
                    icon: "record.circle",
                    label: "录屏",
                    helpText: "录制当前选区为 GIF / WebP / MP4"
                ) {
                    state.onStartRecording?()
                }

                ToolbarQuietPill(
                    icon: "pin",
                    label: "贴图",
                    helpText: "置顶贴图到桌面 (快捷键 P)"
                ) {
                    state.onPin?()
                }

                glassDivider

                Button {
                    showExportPopover.toggle()
                } label: {
                    Image(systemName: "square.and.arrow.down")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.88))
                        .frame(width: 28, height: 28)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color.white.opacity(0.08))
                        )
                }
                .buttonStyle(.plain)
                .fixedSize()
                .help("导出截图 (PNG / JPEG / WebP / PDF)")
                .popover(isPresented: $showExportPopover, arrowEdge: .bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        popoverActionRow("保存为 PNG (无损)", icon: "photo") {
                            showExportPopover = false
                            state.onSave?(.png)
                        }
                        popoverActionRow("保存为 JPEG", icon: "photo.fill") {
                            showExportPopover = false
                            state.onSave?(.jpeg)
                        }
                        popoverActionRow("保存为 WebP", icon: "sparkles.rectangle.stack") {
                            showExportPopover = false
                            state.onSave?(.webp)
                        }
                        Divider().padding(.vertical, 2)
                        popoverActionRow("导出为高分 PDF", icon: "doc.richtext") {
                            showExportPopover = false
                            state.onSave?(.pdf)
                        }
                    }
                    .padding(8)
                    .frame(width: 176)
                }

                ToolbarIconButton(symbol: "xmark", helpText: "取消 (Esc)") {
                    state.onCancel?()
                }

                // Single 1% High-Contrast Primary CTA — Pure White Studio Pill
                Button {
                    state.onCopy?()
                } label: {
                    HStack(spacing: 4.5) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 11, weight: .bold))
                        Text("复制")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundColor(Color(red: 0.07, green: 0.08, blue: 0.11))
                    .padding(.horizontal, 13)
                    .frame(height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.white)
                            .shadow(color: Color.black.opacity(0.22), radius: 6, y: 2)
                    )
                }
                .buttonStyle(.plain)
                .fixedSize()
                .help("复制到剪贴板 (Return / ⌘C)")
            }
        }
        .padding(7)
        .background(frostedDockShell)
        .environment(\.colorScheme, .dark)
        .fixedSize()
        .padding(8)
    }

    private var glassDivider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.12))
            .frame(width: 1, height: 16)
            .padding(.horizontal, 3)
    }

    private func popoverActionRow(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.secondary)
                    .frame(width: 16)
                Text(title)
                    .font(.system(size: 12.5))
                    .foregroundColor(.primary)
                Spacer()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var frostedDockShell: some View {
        ZStack {
            VisualEffectGlass(material: .hudWindow, blendingMode: .withinWindow, cornerRadius: 16)
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(nsColor: NSColor(calibratedRed: 0.065, green: 0.075, blue: 0.105, alpha: 0.88)))
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(KachaTheme.specularBorder, lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.38), radius: 22, y: 10)
    }
}

private struct ToolbarIconButton: View {
    let symbol: String
    let helpText: String
    var isSelected: Bool = false
    var isDisabled: Bool = false
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                .foregroundColor(
                    isDisabled ? .white.opacity(0.24)
                    : (isSelected ? .white : .white.opacity(isHovering ? 1.0 : 0.82))
                )
                .frame(width: 28, height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(
                            isSelected ? Color.white.opacity(0.20)
                            : (isHovering && !isDisabled ? Color.white.opacity(0.10) : Color.clear)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(isSelected ? Color.white.opacity(0.24) : Color.clear, lineWidth: 0.8)
                        )
                )
                .scaleEffect(isHovering && !isDisabled ? 1.03 : 1.0)
                .animation(.easeOut(duration: 0.12), value: isHovering)
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .onHover { isHovering = $0 }
        .help(helpText)
    }
}

private struct ToolbarQuietPill: View {
    let icon: String
    let label: String
    let helpText: String
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4.5) {
                Image(systemName: icon)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(.white.opacity(isHovering ? 1.0 : 0.78))
                Text(label)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(.white.opacity(isHovering ? 1.0 : 0.88))
            }
            .padding(.horizontal, 8.5)
            .frame(height: 28)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isHovering ? Color.white.opacity(0.14) : Color.white.opacity(0.06))
            )
            .scaleEffect(isHovering ? 1.02 : 1.0)
            .animation(.easeOut(duration: 0.12), value: isHovering)
        }
        .buttonStyle(.plain)
        .fixedSize()
        .onHover { isHovering = $0 }
        .help(helpText)
    }
}

public extension Color {
    init(hex: UInt32, opacity: Double = 1.0) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: opacity
        )
    }
}
