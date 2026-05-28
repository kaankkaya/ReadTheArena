import ScreenCaptureKit
import AppKit

actor ScreenCaptureService: CaptureService {
    func captureHearthstoneWindow() async throws -> CapturedFrame {
        let content = try await SCShareableContent.current

        guard content.applications.contains(where: {
            $0.applicationName.lowercased().contains("hearthstone")
        }) else {
            throw CaptureError.hearthstoneNotRunning
        }

        guard let display = content.displays.first else {
            throw CaptureError.captureFailed
        }

        let filter = SCContentFilter(display: display, excludingWindows: [])
        let config = SCStreamConfiguration()

        let hsWindow = content.windows.first(where: {
            $0.owningApplication?.applicationName.lowercased().contains("hearthstone") == true
        })

        let image = try await SCScreenshotManager.captureImage(contentFilter: filter,
                                                                configuration: config)
        return CapturedFrame(image: image, timestamp: Date(), windowFrame: hsWindow?.frame)
    }
}
