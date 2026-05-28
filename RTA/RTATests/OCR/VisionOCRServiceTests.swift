import XCTest
@testable import RTA

final class VisionOCRServiceTests: XCTestCase {
    func testBlankImageReturnsNoCards() async throws {
        let service = VisionOCRService()
        let frame = CapturedFrame(image: makeBlankImage(), timestamp: Date())
        let result = try await service.recognizeCards(in: frame)
        XCTAssertTrue(result.isEmpty)
    }

    private func makeBlankImage() -> CGImage {
        let ctx = CGContext(
            data: nil, width: 1, height: 1,
            bitsPerComponent: 8, bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        return ctx.makeImage()!
    }
}
