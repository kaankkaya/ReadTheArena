internal import CoreGraphics
import Foundation

struct CapturedFrame: Sendable {
    let image: CGImage
    let timestamp: Date
    /// Hearthstone window frame in macOS screen coordinates (origin = bottom-left)
    let windowFrame: CGRect?
}

enum CaptureError: Error {
    case hearthstoneNotRunning
    case windowNotFound
    case captureFailed
    case permissionDenied
}

protocol CaptureService: Sendable {
    func captureHearthstoneWindow() async throws -> CapturedFrame
}

/// Screen Recording (TCC) permission helpers.
enum ScreenRecordingPermission {
    /// Checks the permission without showing any system prompt.
    static var isGranted: Bool { CGPreflightScreenCaptureAccess() }

    /// Shows the system prompt at most once per launch; macOS only applies a new grant after relaunch.
    @discardableResult
    static func request() -> Bool { CGRequestScreenCaptureAccess() }
}
