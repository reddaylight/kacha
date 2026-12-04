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

public struct FloatingToolbarView: View {
    @ObservedObject public var state: CaptureToolbarState

    private let primaryTools: [AnnotationToolKind] = [
        .select, .rectangle, .ellipse, .arrow, .line,
        .freehand, .highlighter, .stepNumber, .text,
        .mosaic, .blur, .smartErase
    ]

    public init(state: CaptureToolbarState) {
        self.state = state
    }

    public var body: some View {
        VStack(spacing: 7) {
            // Row 1: Precision Vector Annotation Tools + Smart Erase + Style Controls
            HStack(spacing: 3) {
                ForEach(primaryTools) { tool in
                    ToolbarIconButton(
                        symbol: tool.symbolName,
                        helpText: tool.displayName,
                        isSelected: state.activeTool == tool,
                        accentTint: tool == .smartErase ? Color(hex: 0xC084FC) : nil
                    ) {
                        withAnimation(.spring(response: 0.22, dampingFraction: 0.78)) {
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

                // Tactile Color Swatches
                HStack(spacing: 5) {
                    ForEach([RGBAColor.red, .orange, .yellow, .green, .blue, .purple, .white, .black], id: \.self) { color in
                        let selected = state.activeColor == color
                        Button {
                            withAnimation(.spring(response: 0.2, dampingFraction: 0.7)) {
                                state.activeColor = color
                            }
                        } label: {
                            ZStack {
                                if selected {
                                    Circle()
                                        .stroke(Color.white.opacity(0.92), lineWidth: 1.8)
                                        .frame(width: 18, height: 18)
                                }
                                Circle()
                                    .fill(Color(nsColor: color.nsColor))
                                    .frame(width: 13, height: 13)
                                    .overlay(Circle().stroke(Color.white.opacity(0.28), lineWidth: 0.7))
                            }
                            .frame(width: 19, height: 19)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 4)

                // Stroke Size Dots
                HStack(spacing: 4) {
                    ForEach([2.5, 4.5, 8.0], id: \.self) { w in
                        let active = abs(state.strokeWidth - w) < 0.6
                        Button {
                            withAnimation(.spring(response: 0.2, dampingFraction: 0.75)) {
                                state.strokeWidth = w
                            }
                        } label: {
                            Circle()
                                .fill(active ? AnyShapeStyle(KachaTheme.pillAccentGradient) : AnyShapeStyle(Color.white.opacity(0.42)))
                                .frame(width: CGFloat(w + 3.5), height: CGFloat(w + 3.5))
                                .frame(width: 17, height: 17)
                                .background(active ? Color.white.opacity(0.12) : Color.clear)
                                .clipShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .help("画笔粗细 \(Int(w))px")
                    }
                }

                // Fill Toggle (for Rectangle / Ellipse)
                if state.activeTool == .rectangle || state.activeTool == .ellipse {
                    ToolbarIconButton(
                        symbol: state.isFilled ? "square.inset.filled" : "square",
                        helpText: state.isFilled ? "填充模式：已开启" : "填充模式：仅描边",
                        isSelected: state.isFilled
                    ) {
                        state.isFilled.toggle()
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(frostedBarBackground)

            // Row 2: Privacy, Beautifier, OCR, AI Suite, Long Scroll, Record, Pin & Output
            HStack(spacing: 5) {
                ToolbarActionPill(
                    icon: state.isRedactingPrivacy ? "hourglass" : "shield.lefthalf.filled",
                    label: "隐私打码",
                    tint: KachaTheme.brandAmber,
                    helpText: "一键自动检测并遮挡 API Key、邮箱、手机号、JWT、身份证、银行卡"
                ) {
                    state.onAutoPrivacyRedact?()
                }

                ToolbarActionPill(
                    icon: "sparkles.rectangle.stack",
                    label: "美化套壳",
                    tint: Color(hex: 0xC084FC),
                    helpText: "一键渐变背景、圆角阴影与窗口标题栏美化套壳"
                ) {
                    state.onBeautify?()
                }

                glassDivider

                ToolbarActionPill(icon: "text.viewfinder", label: "OCR", tint: KachaTheme.brandCyan, helpText: "本地离线高精度 OCR 与二维码/工业条码识别") {
                    state.onOCR?()
                }

                ToolbarActionPill(icon: "globe", label: "AI 翻译", tint: Color(hex: 0x60A5FA), helpText: "原文对照 + 截图内自动采色就地替换译文") {
                    state.onProAI?(.translate)
                }

                Menu {
                    Button { state.onProAI?(.documentMarkdown) } label: {
                        Label("文档转 Markdown / Word", systemImage: "doc.richtext")
                    }
                    Button { state.onProAI?(.tableCSV) } label: {
                        Label("表格识别导出 CSV / Excel", systemImage: "tablecells")
                    }
                    Button { state.onProAI?(.formulaLaTeX) } label: {
                        Label("数学公式识别 LaTeX", systemImage: "function")
                    }
                    Divider()
                    Button { state.onProAI?(.askCopilot) } label: {
                        Label("问截图 AI 副驾驶", systemImage: "sparkles")
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 11, weight: .bold))
                        Text("AI 套件")
                            .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5.5)
                    .background(KachaTheme.pillAccentGradient)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color.white.opacity(0.24), lineWidth: 0.8))
                    .shadow(color: KachaTheme.brandIndigo.opacity(0.45), radius: 6, y: 2)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()

                glassDivider

                ToolbarActionPill(icon: "scroll", label: "长截图", tint: Color(hex: 0x34D399), helpText: "进入实时滚动长截图拼接模式") {
                    state.onLongCapture?()
                }

                ToolbarActionPill(icon: "record.circle", label: "录屏", tint: KachaTheme.brandRose, helpText: "录制当前选区为 GIF / WebP / MP4（支持键鼠轨迹与中段裁剪）") {
                    state.onStartRecording?()
                }

                ToolbarActionPill(icon: "pin.fill", label: "贴图", tint: Color(hex: 0xFBBF24), helpText: "置顶贴图到桌面 (快捷键 P)") {
                    state.onPin?()
                }

                Menu {
                    Button("保存为 PNG (无损)") { state.onSave?(.png) }
                    Button("保存为 JPEG") { state.onSave?(.jpeg) }
                    Button("保存为 WebP") { state.onSave?(.webp) }
                    Divider()
                    Button("导出为高分 PDF") { state.onSave?(.pdf) }
                } label: {
                    Image(systemName: "square.and.arrow.down")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.white.opacity(0.92))
                        .frame(width: 28, height: 26)
                        .background(Color.white.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("导出截图 (PNG / JPEG / WebP / PDF)")

                ToolbarIconButton(symbol: "xmark", helpText: "取消 (Esc)") {
                    state.onCancel?()
                }

                Button {
                    state.onCopy?()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 11, weight: .heavy))
                        Text("复制")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5.5)
                    .background(
                        LinearGradient(
                            colors: [Color(hex: 0x10B981), Color(hex: 0x059669)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color.white.opacity(0.25), lineWidth: 0.8))
                    .shadow(color: Color(hex: 0x10B981).opacity(0.45), radius: 6, y: 2)
                }
                .buttonStyle(.plain)
                .help("复制到剪贴板 (Return / ⌘C)")
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(frostedBarBackground)
        }
        .padding(8)
    }

    private var glassDivider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.15))
            .frame(width: 1, height: 18)
            .padding(.horizontal, 3)
    }

    private var frostedBarBackground: some View {
        ZStack {
            VisualEffectGlass(material: .hudWindow, blendingMode: .withinWindow, cornerRadius: 12)
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: NSColor(calibratedRed: 0.06, green: 0.07, blue: 0.11, alpha: 0.82)))
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(KachaTheme.specularBorder, lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.48), radius: 20, y: 8)
    }
}

private struct ToolbarIconButton: View {
    let symbol: String
    let helpText: String
    var isSelected: Bool = false
    var isDisabled: Bool = false
    var accentTint: Color? = nil
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: isSelected ? .bold : .medium))
                .foregroundColor(
                    isDisabled ? .white.opacity(0.25)
                    : (isSelected ? .white : (accentTint ?? .white.opacity(isHovering ? 1.0 : 0.86)))
                )
                .frame(width: 28, height: 26)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(
                            isSelected ? AnyShapeStyle(KachaTheme.pillAccentGradient)
                            : AnyShapeStyle(isHovering && !isDisabled ? Color.white.opacity(0.14) : Color.clear)
                        )
                )
                .shadow(color: isSelected ? KachaTheme.brandIndigo.opacity(0.45) : .clear, radius: 5, y: 1)
                .scaleEffect(isHovering && !isDisabled ? 1.05 : 1.0)
                .animation(.easeOut(duration: 0.12), value: isHovering)
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .onHover { isHovering = $0 }
        .help(helpText)
    }
}

private struct ToolbarActionPill: View {
    let icon: String
    let label: String
    let tint: Color
    let helpText: String
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4.5) {
                Image(systemName: icon)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(tint)
                Text(label)
                    .font(.system(size: 11.5, weight: .medium, design: .rounded))
                    .foregroundColor(.white.opacity(isHovering ? 1.0 : 0.92))
            }
            .padding(.horizontal, 8.5)
            .padding(.vertical, 5.5)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(isHovering ? Color.white.opacity(0.16) : Color.white.opacity(0.08))
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(isHovering ? tint.opacity(0.45) : Color.white.opacity(0.07), lineWidth: 0.8)
                    )
            )
            .scaleEffect(isHovering ? 1.03 : 1.0)
            .animation(.easeOut(duration: 0.12), value: isHovering)
        }
        .buttonStyle(.plain)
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
