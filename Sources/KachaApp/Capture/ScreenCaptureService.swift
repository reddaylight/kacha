import Foundation
import AppKit
import CoreGraphics
import ScreenCaptureKit

public struct DetectedWindowInfo {
    public let windowID: CGWindowID
    public let title: String
    public let ownerName: String
    /// Frame in AppKit display-local coordinates (origin bottom-left of the target NSScreen).
    public let screenLocalFrame: CGRect
}

public struct DisplayCaptureSnapshot {
    public let displayID: CGDirectDisplayID
    public let screen: NSScreen
    public let backingScale: CGFloat
    public let image: CGImage
    public let windows: [DetectedWindowInfo]
}

public enum ScreenCaptureError: Error, LocalizedError {
    case permissionDenied
    case displayNotFound
    case captureFailed(String)

    public var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return "Kacha 需要「屏幕录制」权限才能截屏与录屏。请在「系统设置 → 隐私与安全性 → 屏幕录制」中勾选 Kacha。"
        case .displayNotFound:
            return "未找到当前鼠标所在的显示器"
        case .captureFailed(let msg):
            return "截屏失败: \(msg)"
        }
    }
}

public final class ScreenCaptureService {
    public static let shared = ScreenCaptureService()

    private init() {}

    public func hasScreenRecordingPermission() -> Bool {
        CGPreflightScreenCaptureAccess()
    }

    public func requestPermissionPrompt() {
        CGRequestScreenCaptureAccess()
    }

    @MainActor
    public func showPermissionGuideAlert() {
        let alert = NSAlert()
        alert.messageText = "需要开启「屏幕录制」权限"
        alert.informativeText = "Kacha（咔嚓）使用 Apple ScreenCaptureKit 进行高清截屏、长截图与录屏。\n请在系统设置中允许 Kacha 录制屏幕，然后重试。"
        alert.alertStyle = .informational
        alert.addButton(withTitle: "打开系统设置")
        alert.addButton(withTitle: "稍后再说")
        if alert.runModal() == .alertFirstButtonReturn {
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                NSWorkspace.shared.open(url)
            }
        }
    }

    /// Captures the display currently under the mouse cursor along with visible window bounds for smart hover snapping.
    public func captureActiveDisplay(excludingWindowNumbers: Set<Int> = []) async throws -> DisplayCaptureSnapshot {
        let mouseLoc = await MainActor.run { NSEvent.mouseLocation }
        let targetScreen: NSScreen = await MainActor.run {
            NSScreen.screens.first(where: { NSMouseInRect(mouseLoc, $0.frame, false) })
                ?? NSScreen.main
                ?? NSScreen.screens[0]
        }

        guard let displayID = targetScreen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else {
            throw ScreenCaptureError.displayNotFound
        }

        let content: SCShareableContent
        do {
            content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        } catch {
            requestPermissionPrompt()
            throw ScreenCaptureError.permissionDenied
        }

        guard let scDisplay = content.displays.first(where: { $0.displayID == displayID }) ?? content.displays.first else {
            throw ScreenCaptureError.displayNotFound
        }

        let myPID = ProcessInfo.processInfo.processIdentifier
        let excludedWindows = content.windows.filter {
            $0.owningApplication?.processID == myPID || excludingWindowNumbers.contains(Int($0.windowID))
        }

        let filter = SCContentFilter(display: scDisplay, excludingWindows: excludedWindows)
        let backingScale = await MainActor.run { targetScreen.backingScaleFactor }

        let config = SCStreamConfiguration()
        config.width = Int(CGFloat(scDisplay.width) * backingScale)
        config.height = Int(CGFloat(scDisplay.height) * backingScale)
        config.showsCursor = false
        config.capturesAudio = false
        config.pixelFormat = kCVPixelFormatType_32BGRA

        let cgImage: CGImage
        do {
            cgImage = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        } catch {
            throw ScreenCaptureError.captureFailed(error.localizedDescription)
        }

        // Convert SCWindow frames (top-left global CG display coords) to screen-local AppKit coords (bottom-left)
        let displayBounds = CGDisplayBounds(scDisplay.displayID)
        let screenFrame = await MainActor.run { targetScreen.frame }

        let visibleWindows: [DetectedWindowInfo] = content.windows.compactMap { win in
            guard win.isOnScreen,
                  win.owningApplication?.processID != myPID,
                  win.windowLayer == 0,
                  win.frame.width >= 30,
                  win.frame.height >= 30 else { return nil }
            let f = win.frame
            guard f.intersects(displayBounds) else { return nil }
            let localX = f.origin.x - displayBounds.origin.x
            // Convert top-left Y relative to display -> bottom-left Y for AppKit view
            let localTopY = f.origin.y - displayBounds.origin.y
            let localBottomY = screenFrame.height - localTopY - f.height
            let localRect = CGRect(x: localX, y: localBottomY, width: f.width, height: f.height)
                .intersection(CGRect(origin: .zero, size: screenFrame.size))
            guard !localRect.isNull, localRect.width >= 24, localRect.height >= 24 else { return nil }
            return DetectedWindowInfo(
                windowID: win.windowID,
                title: win.title ?? "",
                ownerName: win.owningApplication?.applicationName ?? "",
                screenLocalFrame: localRect
            )
        }

        return DisplayCaptureSnapshot(
            displayID: scDisplay.displayID,
            screen: targetScreen,
            backingScale: backingScale,
            image: cgImage,
            windows: visibleWindows
        )
    }

    /// Captures a specific screen-space rect (AppKit global screen coords) live — used for Long Screenshot & live re-capture.
    public func captureLiveRect(
        appKitGlobalRect: CGRect,
        on screen: NSScreen,
        excludingPID: pid_t = ProcessInfo.processInfo.processIdentifier
    ) async throws -> CGImage {
        guard let displayID = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else {
            throw ScreenCaptureError.displayNotFound
        }
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let scDisplay = content.displays.first(where: { $0.displayID == displayID }) ?? content.displays.first else {
            throw ScreenCaptureError.displayNotFound
        }
        let excluded = content.windows.filter { $0.owningApplication?.processID == excludingPID }
        let filter = SCContentFilter(display: scDisplay, excludingWindows: excluded)

        let screenFrame = await MainActor.run { screen.frame }
        let backingScale = await MainActor.run { screen.backingScaleFactor }

        // Convert AppKit global rect (bottom-left origin) -> display-local top-left sourceRect in points
        let localX = max(0, appKitGlobalRect.minX - screenFrame.minX)
        let localTopY = max(0, screenFrame.maxY - appKitGlobalRect.maxY)
        let sourceRect = CGRect(
            x: localX,
            y: localTopY,
            width: min(screenFrame.width - localX, appKitGlobalRect.width),
            height: min(screenFrame.height - localTopY, appKitGlobalRect.height)
        )

        let config = SCStreamConfiguration()
        config.sourceRect = sourceRect
        config.width = max(2, Int(round(sourceRect.width * backingScale)))
        config.height = max(2, Int(round(sourceRect.height * backingScale)))
        config.showsCursor = false

        return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
    }
}
