import AppKit
import SwiftUI
import KachaCore

/// Developer Innovation: Interactive Visual Diff Comparator between two screenshots/pins.
public final class VisualDiffWindowController {
    private var window: NSWindow?

    @MainActor
    public func show(imageA: CGImage, imageB: CGImage) {
        let view = VisualDiffView(imageA: imageA, imageB: imageB)
        let host = NSHostingController(rootView: view)
        let win = NSWindow(contentViewController: host)
        win.title = "Kacha — 视觉 Diff 对比"
        win.styleMask = [.titled, .closable, .resizable, .miniaturizable]
        win.setContentSize(NSSize(width: 920, height: 640))
        win.center()
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.window = win
    }
}

private struct VisualDiffView: View {
    let imageA: CGImage
    let imageB: CGImage

    @State private var mode: VisualDiffMode = .splitSlider
    @State private var ratio: Double = 0.5

    private var renderedImage: CGImage {
        ImageRenderer.renderVisualDiff(imageA: imageA, imageB: imageB, splitRatio: ratio, mode: mode)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Picker("对比模式", selection: $mode) {
                    ForEach(VisualDiffMode.allCases) { m in
                        Text(m.rawValue).tag(m)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 360)

                if mode != .pixelHeatmap {
                    HStack(spacing: 8) {
                        Text(mode == .splitSlider ? "分屏位置" : "叠影比例")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Slider(value: $ratio, in: 0.0...1.0)
                            .frame(width: 180)
                        Text("\(Int(ratio * 100))%")
                            .font(.caption.monospacedDigit())
                            .frame(width: 36)
                    }
                } else {
                    Text("紫红色高亮表示两图存在像素级差异的区域")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                Spacer()

                Button {
                    ExportService.copyImageToPasteboard(renderedImage)
                    HUDToast.shared.show("对比结果图已复制")
                } label: {
                    Label("复制对比图", systemImage: "doc.on.doc")
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(12)
            .background(Color(nsColor: .windowBackgroundColor))

            Divider()

            ZStack {
                Color(nsColor: .underPageBackgroundColor)
                Image(nsImage: NSImage(cgImage: renderedImage, size: NSSize(width: renderedImage.width, height: renderedImage.height)))
                    .resizable()
                    .scaledToFit()
                    .padding(16)
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { val in
                                if mode == .splitSlider {
                                    // Smooth horizontal scrub
                                    let width = max(200.0, 820.0)
                                    ratio = max(0.02, min(0.98, val.location.x / width))
                                }
                            }
                    )
            }
        }
    }
}
