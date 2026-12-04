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
        VStack(spacing: 6) {
            // Row 1: Annotation tools, smart erase (Pro), privacy auto-redact (Innovation), style picker
            HStack(spacing: 4) {
                ForEach(primaryTools) { tool in
                    toolButton(tool)
                }

                Divider().frame(height: 18).background(Color.white.opacity(0.2)).padding(.horizontal, 2)

                // Undo / Redo
                iconActionButton(symbol: "arrow.uturn.backward", help: "撤销 (⌘Z)", disabled: !state.canUndo) {
                    state.onUndo?()
                }
                iconActionButton(symbol: "arrow.uturn.forward", help: "重做 (⌘⇧Z)", disabled: !state.canRedo) {
                    state.onRedo?()
                }

                Divider().frame(height: 18).background(Color.white.opacity(0.2)).padding(.horizontal, 2)

                // Color dots
                HStack(spacing: 4) {
                    ForEach([RGBAColor.red, .orange, .yellow, .green, .blue, .purple, .white, .black], id: \.self) { color in
                        Circle()
                            .fill(Color(nsColor: color.nsColor))
                            .frame(width: 14, height: 14)
                            .overlay(
                                Circle()
                                    .stroke(state.activeColor == color ? Color.white : Color.white.opacity(0.3), lineWidth: state.activeColor == color ? 2 : 0.8)
                            )
                            .scaleEffect(state.activeColor == color ? 1.15 : 1.0)
                            .onTapGesture { state.activeColor = color }
                    }
                }
                .padding(.horizontal, 3)

                // Stroke size stepper pills
                HStack(spacing: 3) {
                    ForEach([2.5, 4.5, 8.0], id: \.self) { w in
                        Circle()
                            .fill(abs(state.strokeWidth - w) < 0.6 ? Color.accentColor : Color.white.opacity(0.45))
                            .frame(width: CGFloat(w + 4), height: CGFloat(w + 4))
                            .frame(width: 16, height: 16)
                            .contentShape(Rectangle())
                            .onTapGesture { state.strokeWidth = w }
                    }
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(toolbarGlassBackground)

            // Row 2: PixPin Core + Pro AI + Innovations + Outputs
            HStack(spacing: 5) {
                pillButton(
                    icon: state.isRedactingPrivacy ? "hourglass" : "shield.lefthalf.filled",
                    label: "隐私打码",
                    tint: .orange,
                    help: "自动检测并遮挡截图中的 API Key、邮箱、手机号、JWT、身份证、银行卡"
                ) {
                    state.onAutoPrivacyRedact?()
                }

                pillButton(
                    icon: "sparkles.rectangle.stack",
                    label: "美化套壳",
                    tint: .purple,
                    help: "CleanShot 风格渐变背景、圆角阴影与窗口标题栏美化"
                ) {
                    state.onBeautify?()
                }

                Divider().frame(height: 18).background(Color.white.opacity(0.2))

                pillButton(icon: "text.viewfinder", label: "OCR", tint: .cyan, help: "本地离线高精度 OCR 与二维码/工业条码识别") {
                    state.onOCR?()
                }

                pillButton(icon: "globe", label: "AI 翻译", tint: .blue, help: "PixPin Pro 同款：原文对照 + 截图内就地替换译文") {
                    state.onProAI?(.translate)
                }

                Menu {
                    Button {
                        state.onProAI?(.documentMarkdown)
                    } label: {
                        Label("文档转 Markdown / Word (Pro)", systemImage: "doc.richtext")
                    }
                    Button {
                        state.onProAI?(.tableCSV)
                    } label: {
                        Label("表格识别导出 CSV / Excel (Pro)", systemImage: "tablecells")
                    }
                    Button {
                        state.onProAI?(.formulaLaTeX)
                    } label: {
                        Label("数学公式识别 LaTeX (Pro)", systemImage: "function")
                    }
                    Divider()
                    Button {
                        state.onProAI?(.askCopilot)
                    } label: {
                        Label("问截图 AI 副驾驶 (创新)", systemImage: "sparkles")
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "wand.and.rays")
                            .font(.system(size: 11, weight: .semibold))
                        Text("AI Pro")
                            .font(.system(size: 11.5, weight: .semibold))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(
                        LinearGradient(
                            colors: [Color(hex: 0x6366F1), Color(hex: 0x8B5CF6)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()

                Divider().frame(height: 18).background(Color.white.opacity(0.2))

                pillButton(icon: "scroll", label: "长截图", tint: .mint, help: "进入滚动长截图拼接模式") {
                    state.onLongCapture?()
                }

                pillButton(icon: "record.circle", label: "录屏", tint: .red, help: "录制当前选区为 GIF / WebP / MP4（支持键鼠轨迹与双向裁剪）") {
                    state.onStartRecording?()
                }

                pillButton(icon: "pin.fill", label: "贴图", tint: .yellow, help: "置顶贴图到桌面 (快捷键 P)") {
                    state.onPin?()
                }

                Menu {
                    Button("保存为 PNG (无损)") { state.onSave?(.png) }
                    Button("保存为 JPEG") { state.onSave?(.jpeg) }
                    Button("保存为 WebP") { state.onSave?(.webp) }
                    Divider()
                    Button("导出为高分 PDF (Pro)") { state.onSave?(.pdf) }
                } label: {
                    Image(systemName: "square.and.arrow.down")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.white)
                        .frame(width: 26, height: 24)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("导出截图 (PNG / JPEG / WebP / PDF)")

                iconActionButton(symbol: "xmark", help: "取消 (Esc)", disabled: false) {
                    state.onCancel?()
                }

                Button {
                    state.onCopy?()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 11.5, weight: .bold))
                        Text("复制")
                            .font(.system(size: 11.5, weight: .bold))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.green.opacity(0.88))
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(.plain)
                .help("复制到剪贴板 (Return / ⌘C)")
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(toolbarGlassBackground)
        }
        .padding(4)
    }

    private func toolButton(_ tool: AnnotationToolKind) -> some View {
        let isSelected = state.activeTool == tool
        return Button {
            state.activeTool = tool
            state.onSelectTool?(tool)
        } label: {
            Image(systemName: tool.symbolName)
                .font(.system(size: 13, weight: isSelected ? .bold : .medium))
                .foregroundColor(isSelected ? .white : (tool == .smartErase ? Color(hex: 0xC084FC) : .white.opacity(0.86)))
                .frame(width: 26, height: 24)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isSelected ? Color.accentColor : Color.clear)
                )
        }
        .buttonStyle(.plain)
        .help(tool.displayName)
    }

    private func iconActionButton(symbol: String, help: String, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundColor(disabled ? .white.opacity(0.28) : .white.opacity(0.9))
                .frame(width: 24, height: 24)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .help(help)
    }

    private func pillButton(icon: String, label: String, tint: Color, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(tint)
                Text(label)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(.white)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 5)
            .background(Color.white.opacity(0.1))
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private var toolbarGlassBackground: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(Color(nsColor: NSColor(calibratedRed: 0.09, green: 0.09, blue: 0.12, alpha: 0.92)))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.16), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.42), radius: 14, y: 4)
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
