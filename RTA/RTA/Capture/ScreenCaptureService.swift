import ScreenCaptureKit
import Foundation

actor ScreenCaptureService: CaptureService {
    func captureHearthstoneWindow() async throws -> CapturedFrame {
        let content = try await SCShareableContent.current

        guard let hsApp = content.applications.first(where: {
            $0.applicationName.lowercased().contains("hearthstone")
        }) else {
            throw CaptureError.hearthstoneNotRunning
        }

        guard let hsWindow = content.windows.first(where: {
            $0.owningApplication?.bundleIdentifier == hsApp.bundleIdentifier
        }) else {
            throw CaptureError.windowNotFound
        }

        let filter = SCContentFilter(desktopIndependentWindow: hsWindow)
        let config = SCStreamConfiguration()
        config.width = Int(hsWindow.frame.width)
        config.height = Int(hsWindow.frame.height)

        let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        return CapturedFrame(image: image, timestamp: Date())
    }
}
