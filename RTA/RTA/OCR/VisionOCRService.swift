import Vision
import Foundation

actor VisionOCRService: OCRService {
    func recognizeCards(in frame: CapturedFrame) async throws -> [String] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true

        let handler = VNImageRequestHandler(cgImage: frame.image)
        try handler.perform([request])

        return request.results?.compactMap { $0.topCandidates(1).first?.string } ?? []
    }
}
