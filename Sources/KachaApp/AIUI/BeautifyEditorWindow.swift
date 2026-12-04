import AppKit
import SwiftUI
import KachaCore

/// Instant Screenshot Beautification Studio.
public final class BeautifyEditorWindowController {
    private var window: NSWindow?

    @MainActor
    public func show(
        image: CGImage,
        onPin: @escaping (CGImage) -> Void,
        onSave: @escaping (CGImage, ExportImageFormat) -> Void
    ) {
        let host = NSHostingController(rootView: BeautifyEditorView(image: image, onPin: onPin, onSave: onSave))
        let win = NSWindow(contentViewController: host)
        win.title = "Kacha — 智能美化套壳工作室"
        win.titlebarAppearsTransparent = true
        win.styleMask = [.titled, .closable, .resizable, .miniaturizable]
        win.setContentSize(NSSize(width: 980, height: 660))
        win.center()
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.window = win
    }
}

private struct BeautifyEditorView: View {
    let image: CGImage
    let onPin: (CGImage) -> Void
    let onSave: (CGImage, ExportImageFormat) -> Void

    @State private var style: BeautifyStyle = BeautifyStyle.presets[0]

    private var rendered: CGImage {
        ImageRenderer.renderBeautified(image: image, style: style)
    }

    var body: some View {
        HSplitView {
            // Live Preview Stage with studio checkerboard backdrop for transparent exports
            ZStack {
                CheckerboardBackground(tileSize: 12)
                Image(nsImage: NSImage(cgImage: rendered, size: NSSize(width: rendered.width, height: rendered.height)))
                    .resizable()
                    .scaledToFit()
                    .shadow(color: .black.opacity(0.22), radius: 16, y: 6)
                    .padding(28)
            }
            .frame(minWidth: 520)

            // Inspector Sidebar
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("背景风格预设").font(.headline)

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 74))], spacing: 10) {
                        ForEach(BeautifyStyle.presets) { preset in
                            let selected = style.id == preset.id
                            VStack(spacing: 5) {
                                ZStack(alignment: .topTrailing) {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(presetPreviewFill(preset))
                                        .frame(height: 44)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .stroke(selected ? KachaTheme.brandIndigo : Color.white.opacity(0.22), lineWidth: selected ? 2.5 : 1)
                                        )
                                        .shadow(color: selected ? KachaTheme.brandIndigo.opacity(0.35) : .clear, radius: 6, y: 2)
                                    if selected {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.system(size: 13))
                                            .foregroundStyle(.white, KachaTheme.brandIndigo)
                                            .offset(x: 4, y: -4)
                                    }
                                }
                                Text(preset.name)
                                    .font(.system(size: 11, weight: selected ? .semibold : .regular))
                                    .foregroundColor(selected ? .primary : .secondary)
                                    .lineLimit(1)
                            }
                            .onTapGesture {
                                withAnimation(.spring(response: 0.22, dampingFraction: 0.78)) {
                                    var next = preset
                                    next.aspectRatio = style.aspectRatio
                                    next.showWatermark = style.showWatermark
                                    next.watermarkText = style.watermarkText
                                    style = next
                                }
                            }
                        }
                    }

                    Divider()

                    VStack(alignment: .leading, spacing: 8) {
                        Text("画幅比例").font(.subheadline.bold())
                        Picker("", selection: $style.aspectRatio) {
                            ForEach(BeautifyAspectRatio.allCases) { r in
                                Text(r.displayName).tag(r)
                            }
                        }
                        .labelsHidden()
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("窗口外框装饰").font(.subheadline.bold())
                        Picker("", selection: $style.windowChrome) {
                            ForEach(WindowChromeStyle.allCases) { w in
                                Text(w.displayName).tag(w)
                            }
                        }
                        .labelsHidden()
                    }

                    Divider()

                    sliderRow(title: "外边距 (Padding)", value: $style.padding, range: 0...180, unit: "px")
                    sliderRow(title: "卡片圆角 (Radius)", value: $style.cornerRadius, range: 0...44, unit: "px")
                    sliderRow(title: "环境阴影 (Shadow)", value: $style.shadowRadius, range: 0...80, unit: "px")
                    sliderRow(title: "渐变角度", value: $style.gradientAngleDegrees, range: 0...360, unit: "°")

                    Divider()

                    Toggle("显示角标水印", isOn: $style.showWatermark)
                    if style.showWatermark {
                        TextField("水印文字", text: $style.watermarkText)
                            .textFieldStyle(.roundedBorder)
                    }

                    Divider()

                    VStack(spacing: 8) {
                        Button {
                            let img = rendered
                            ExportService.copyImageToPasteboard(img)
                            HUDToast.shared.show("美化大图已复制到剪贴板")
                        } label: {
                            Label("复制美化图", systemImage: "doc.on.doc")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)

                        HStack(spacing: 8) {
                            Button {
                                onPin(rendered)
                            } label: {
                                Label("贴图 Pin", systemImage: "pin.fill")
                                    .frame(maxWidth: .infinity)
                            }
                            Button {
                                onSave(rendered, .png)
                            } label: {
                                Label("保存 PNG", systemImage: "square.and.arrow.down")
                                    .frame(maxWidth: .infinity)
                            }
                        }
                    }
                }
                .padding(16)
            }
            .frame(minWidth: 270, maxWidth: 310)
            .background(Color(nsColor: .windowBackgroundColor))
        }
    }

    private func sliderRow(title: String, value: Binding<Double>, range: ClosedRange<Double>, unit: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.caption)
                Spacer()
                Text("\(Int(value.wrappedValue))\(unit)")
                    .font(.caption.monospacedDigit())
                    .foregroundColor(.secondary)
            }
            Slider(value: value, in: range)
        }
    }

    private func presetPreviewFill(_ preset: BeautifyStyle) -> AnyShapeStyle {
        if preset.isTransparentBackground || preset.gradientColors.isEmpty {
            return AnyShapeStyle(Color.gray.opacity(0.25))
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
