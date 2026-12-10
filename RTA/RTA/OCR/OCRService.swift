import Foundation

/// A recognized line of text and its position in normalized image coordinates (origin bottom-left).
nonisolated struct RecognizedText: Sendable, Equatable {
    let text: String
    let boundingBox: CGRect
}

protocol OCRService: Sendable {
    func recognizeCards(in frame: CapturedFrame) async throws -> [String]
    /// Returns every recognized line with its bounding box.
    func recognizeText(in frame: CapturedFrame) async throws -> [RecognizedText]
}
