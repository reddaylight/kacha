import AppKit
import SwiftUI

public final class HUDToast {
    public static let shared = HUDToast()
    private var panel: NSPanel?
    private var hideWorkItem: DispatchWorkItem?

    private init() {}

    @MainActor
    public func show(_ message: String, icon: String = "checkmark.circle.fill", duration: TimeInterval = 1.9) {
        hideWorkItem?.cancel()

        let content = HStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(KachaTheme.pillAccentGradient)
                    .frame(width: 22, height: 22)
                Image(systemName: icon)
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundColor(.white)
            }
            Text(message)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundColor(.white)
        }
        .padding(.leading, 10)
        .padding(.trailing, 16)
        .padding(.vertical, 8)
        .background(
            ZStack {
                VisualEffectGlass(material: .hudWindow, blendingMode: .behindWindow, cornerRadius: 20)
                Capsule()
                    .fill(Color(nsColor: NSColor(calibratedRed: 0.07, green: 0.08, blue: 0.12, alpha: 0.72)))
                Capsule()
                    .strokeBorder(KachaTheme.specularBorder, lineWidth: 1)
            }
        )
        .shadow(color: .black.opacity(0.38), radius: 18, y: 6)
        .padding(10)

        let hosting = NSHostingView(rootView: content)
        let fitting = hosting.fittingSize
        let size = NSSize(width: max(150, fitting.width), height: max(56, fitting.height))

        let screen = NSScreen.main ?? NSScreen.screens.first
        let screenFrame = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let startOrigin = NSPoint(x: screenFrame.midX - size.width * 0.5, y: screenFrame.minY + 54)
        let targetOrigin = NSPoint(x: screenFrame.midX - size.width * 0.5, y: screenFrame.minY + 68)

        if panel == nil {
            let p = NSPanel(
                contentRect: NSRect(origin: startOrigin, size: size),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            p.isOpaque = false
            p.backgroundColor = .clear
            p.level = .statusBar
            p.ignoresMouseEvents = true
            p.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle]
            panel = p
        }

        guard let panel else { return }
        panel.contentView = hosting
        panel.setFrame(NSRect(origin: startOrigin, size: size), display: true)
        panel.alphaValue = 0
        panel.orderFrontRegardless()

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.22
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
            panel.animator().setFrame(NSRect(origin: targetOrigin, size: size), display: true)
        }

        let work = DispatchWorkItem { [weak self] in
            guard let panel = self?.panel else { return }
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.24
                ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
                panel.animator().alphaValue = 0
            }, completionHandler: {
                panel.orderOut(nil)
            })
        }
        hideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
    }
}
