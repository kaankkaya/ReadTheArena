import ScreenCaptureKit
import AppKit

actor ScreenCaptureService: CaptureService {
    func captureHearthstoneWindow() async throws -> CapturedFrame {
        // Calling SCShareableContent without permission re-triggers the system prompt on every scan.
        guard ScreenRecordingPermission.isGranted else {
            throw CaptureError.permissionDenied
        }

        let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)

        let hsWindows = content.windows.filter {
            $0.owningApplication?.applicationName.lowercased().contains("hearthstone") == true
        }
        guard !hsWindows.isEmpty else {
            throw CaptureError.hearthstoneNotRunning
        }

        // Hearthstone can own small helper windows; the game is the largest one.
        guard let hsWindow = hsWindows.max(by: { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }),
              hsWindow.frame.width > 0, hsWindow.frame.height > 0 else {
            throw CaptureError.windowNotFound
        }

        // Capturing a display would OCR whatever is on that screen (e.g. Xcode), not the game.
        let filter = SCContentFilter(desktopIndependentWindow: hsWindow)
        let scale  = CGFloat(SCShareableContent.info(for: filter).pointPixelScale)
        let config = SCStreamConfiguration()
        config.width  = Int(hsWindow.frame.width * scale)
        config.height = Int(hsWindow.frame.height * scale)
        config.showsCursor = false

        let image = try await SCScreenshotManager.captureImage(contentFilter: filter,
                                                                configuration: config)
        return CapturedFrame(image: image, timestamp: Date(), windowFrame: hsWindow.frame)
    }
}
