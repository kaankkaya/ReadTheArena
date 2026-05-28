import CoreGraphics
import Foundation

struct CapturedFrame: Sendable {
    let image: CGImage
    let timestamp: Date
}

enum CaptureError: Error {
    case hearthstoneNotRunning
    case windowNotFound
    case captureFailed
}

protocol CaptureService: Sendable {
    func captureHearthstoneWindow() async throws -> CapturedFrame
}
