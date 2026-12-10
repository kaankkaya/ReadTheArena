import XCTest
@testable import RTA

final class VisionOCRServiceTests: XCTestCase {
    func testBlankImageReturnsNoCards() async throws {
        let service = VisionOCRService()
        let frame = CapturedFrame(image: try makeBlankImage(), timestamp: Date(), windowFrame: nil)
        let result = try await service.recognizeCards(in: frame)
        XCTAssertTrue(result.isEmpty)
    }

    func testBlankImageReturnsNoRecognizedText() async throws {
        let service = VisionOCRService()
        let frame = CapturedFrame(image: try makeBlankImage(), timestamp: Date(), windowFrame: nil)
        let result = try await service.recognizeText(in: frame)
        XCTAssertTrue(result.isEmpty)
    }

    /// Vision rejects tiny images, so use a realistic size.
    private func makeBlankImage() throws -> CGImage {
        let ctx = try XCTUnwrap(CGContext(
            data: nil, width: 320, height: 240,
            bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        ctx.setFillColor(CGColor(gray: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: 320, height: 240))
        return try XCTUnwrap(ctx.makeImage())
    }
}
