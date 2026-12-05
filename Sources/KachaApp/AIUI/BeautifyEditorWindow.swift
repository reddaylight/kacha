import AppKit
import SwiftUI
import KachaCore

/// Instant Screenshot Beautification Studio — 2026 Gallery Edition.
public final class BeautifyEditorWindowController {
    private var window: NSWindow?

    public init() {}

    @MainActor
    public func show(
        image: CGImage,
        onPin: @escaping (CGImage) -> Void,
        onSave: @escaping (CGImage, ExportImageFormat) -> Void
    ) {
        let host = NSHostingController(rootView: BeautifyEditorView(image: image, onPin: onPin, onSave: onSave))
        let win = NSWindow(contentViewController: host)
        win.title = "Kacha · 样机美化工作室"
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

public struct BeautifyEditorView: View {
    public let image: CGImage
    public let onPin: (CGImage) -> Void
    public let onSave: (CGImage, ExportImageFormat) -> Void

    @State private var style: BeautifyStyle = BeautifyStyle.presets[0]

    public init(
        image: CGImage,
        onPin: @escaping (CGImage) -> Void,
        onSave: @escaping (CGImage, ExportImageFormat) -> Void
    ) {
        self.image = image
        self.onPin = onPin
        self.onSave = onSave
    }

    private var rendered: CGImage {
        ImageRenderer.renderBeautified(image: image, style: style)
    }

    public var body: some View {
        HStack(spacing: 16) {
            // Left: Concentric Gallery Preview Stage + Floating Studio Action Bar
            VStack(spacing: 14) {
                // Outer R=22 = Padding 6 + Inner Checkerboard R=16
                ZStack {
                    CheckerboardBackground(tileSize: 12)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                    Image(nsImage: NSImage(cgImage: rendered, size: NSSize(width: rendered.width, height: rendered.height)))
                        .resizable()
                        .scaledToFit()
                        .shadow(color: Color.black.opacity(0.16), radius: 20, y: 8)
                        .padding(28)
                }
                .padding(6)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .kachaConcentricCard(cornerRadius: 22)

                // Clean 90-9-1 Bottom Studio Capsule Bar
                HStack(spacing: 10) {
                    Text("\(rendered.width) × \(rendered.height) px")
                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                        .foregroundColor(KachaTheme.textMuted)
                        .padding(.leading, 6)

                    Spacer()

                    Button {
                        onPin(rendered)
                    } label: {
                        Label("置顶贴图", systemImage: "pin")
                    }
                    .buttonStyle(KachaSecondaryButtonStyle())

                    Button {
                        onSave(rendered, .png)
                    } label: {
                        Label("导出 PNG", systemImage: "square.and.arrow.down")
                    }
                    .buttonStyle(KachaSecondaryButtonStyle())

                    Button {
                        let img = rendered
                        ExportService.copyImageToPasteboard(img)
                        HUDToast.shared.show("美化样机已复制到剪贴板")
                    } label: {
                        Label("复制美化图", systemImage: "doc.on.doc")
                    }
                    .buttonStyle(KachaPrimaryButtonStyle())
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .kachaConcentricCard(cornerRadius: 20)
            }
            .frame(minWidth: 540, maxWidth: .infinity)

            // Right: Concentric Porcelain Inspector Card
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 10) {
                        sectionHeader("背景风格预设")

                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 78), spacing: 10)], spacing: 10) {
                            ForEach(BeautifyStyle.presets) { preset in
                                let selected = style.id == preset.id
                                VStack(spacing: 5) {
                                    ZStack(alignment: .topTrailing) {
                                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                                            .fill(presetPreviewFill(preset))
                                            .frame(height: 44)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                                    .strokeBorder(
                                                        selected ? KachaTheme.titaniumInk : KachaTheme.hairlineBorder,
                                                        lineWidth: selected ? 2.2 : 1
                                                    )
                                            )
                                        if selected {
                                            Circle()
                                                .fill(KachaTheme.titaniumInk)
                                                .frame(width: 16, height: 16)
                                                .overlay(
                                                    Image(systemName: "checkmark")
                                                        .font(.system(size: 8.5, weight: .bold))
                                                        .foregroundColor(KachaTheme.titaniumContrastFg)
                                                )
                                                .offset(x: 4, y: -4)
                                        }
                                    }
                                    Text(preset.name)
                                        .font(.system(size: 11, weight: selected ? .semibold : .regular))
                                        .foregroundColor(selected ? .primary : KachaTheme.textSecondary)
                                        .lineLimit(1)
                                }
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    withAnimation(.spring(response: 0.22, dampingFraction: 0.82)) {
                                        var next = preset
                                        next.aspectRatio = style.aspectRatio
                                        next.showWatermark = style.showWatermark
                                        next.watermarkText = style.watermarkText
                                        style = next
                                    }
                                }
                            }
                        }
                    }

                    hairline

                    VStack(alignment: .leading, spacing: 12) {
                        sectionHeader("画幅与外框")

                        HStack {
                            Text("画幅比例")
                                .font(.system(size: 12.5))
                                .foregroundColor(KachaTheme.textSecondary)
                            Spacer()
                            Picker("", selection: $style.aspectRatio) {
                                ForEach(BeautifyAspectRatio.allCases) { r in
                                    Text(r.displayName).tag(r)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 148)
                        }

                        HStack {
                            Text("窗口装饰")
                                .font(.system(size: 12.5))
                                .foregroundColor(KachaTheme.textSecondary)
                            Spacer()
                            Picker("", selection: $style.windowChrome) {
                                ForEach(WindowChromeStyle.allCases) { w in
                                    Text(w.displayName).tag(w)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 148)
                        }
                    }

                    hairline

                    VStack(alignment: .leading, spacing: 12) {
                        sectionHeader("几何与光影参数")
                        sliderRow(title: "留白边距", value: $style.padding, range: 0...180, unit: "px")
                        sliderRow(title: "截图圆角", value: $style.cornerRadius, range: 0...44, unit: "px")
                        sliderRow(title: "空气阴影", value: $style.shadowRadius, range: 0...80, unit: "px")
                        sliderRow(title: "光源角度", value: $style.gradientAngleDegrees, range: 0...360, unit: "°")
                    }

                    hairline

                    VStack(alignment: .leading, spacing: 10) {
                        Toggle(isOn: $style.showWatermark) {
                            Text("角标署名水印")
                                .font(.system(size: 12.5, weight: .medium))
                        }
                        .toggleStyle(.switch)
                        .controlSize(.small)

                        if style.showWatermark {
                            TextField("输入署名文字", text: $style.watermarkText)
                                .textFieldStyle(.plain)
                                .font(.system(size: 12.5))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(KachaTheme.recessedBg)
                                )
                        }
                    }
                }
                .padding(18)
            }
            .frame(width: 304)
            .kachaConcentricCard(cornerRadius: 22)
        }
        .padding(.top, 38)
        .padding([.horizontal, .bottom], 18)
        .background(
            ZStack {
                KachaTheme.canvasBg
                RadialGradient(
                    colors: [Color(hex: 0xC8DFFF, opacity: 0.35), .clear],
                    center: .topLeading,
                    startRadius: 20,
                    endRadius: 460
                )
            }
            .ignoresSafeArea()
        )
    }

    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold))
            .foregroundColor(KachaTheme.textSecondary)
            .tracking(-0.1)
    }

    private var hairline: some View {
        Rectangle()
            .fill(KachaTheme.hairlineBorder)
            .frame(height: 1)
    }

    private func sliderRow(title: String, value: Binding<Double>, range: ClosedRange<Double>, unit: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .font(.system(size: 12))
                    .foregroundColor(.primary.opacity(0.86))
                Spacer()
                Text("\(Int(value.wrappedValue))\(unit)")
                    .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                    .foregroundColor(KachaTheme.textMuted)
            }
            Slider(value: value, in: range)
                .tint(KachaTheme.titaniumInk)
                .controlSize(.small)
        }
    }

    private func presetPreviewFill(_ preset: BeautifyStyle) -> AnyShapeStyle {
        if preset.isTransparentBackground || preset.gradientColors.isEmpty {
            return AnyShapeStyle(KachaTheme.recessedBg)
        }
        return AnyShapeStyle(
            LinearGradient(
                colors: preset.gradientColors.map { Color(nsColor: $0.nsColor) },
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
    }
}
