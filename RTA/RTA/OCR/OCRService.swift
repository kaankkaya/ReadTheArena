import Foundation

protocol OCRService: Sendable {
    func recognizeCards(in frame: CapturedFrame) async throws -> [String]
}
