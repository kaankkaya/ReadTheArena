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
}

protocol CaptureService: Sendable {
    func captureHearthstoneWindow() async throws -> CapturedFrame
}
