import Vision
import Foundation

actor VisionOCRService: OCRService {
    func recognizeCards(in frame: CapturedFrame) async throws -> [String] {
        try await recognizeText(in: frame).map(\.text)
    }

    /// Returns recognized lines sorted left to right so callers can map them to on-screen slots.
    func recognizeText(in frame: CapturedFrame) async throws -> [RecognizedText] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true

        let handler = VNImageRequestHandler(cgImage: frame.image)
        try handler.perform([request])

        return (request.results ?? [])
            .compactMap { observation in
                observation.topCandidates(1).first.map {
                    RecognizedText(text: $0.string, boundingBox: observation.boundingBox)
                }
            }
            .sorted { $0.boundingBox.minX < $1.boundingBox.minX }
    }
}
