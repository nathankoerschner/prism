import Foundation
import UIKit
import Vision

enum OCRServiceError: LocalizedError {
    case emptyImage
    case noTextDetected
    case visionFailure(String)

    var errorDescription: String? {
        switch self {
        case .emptyImage:
            return "The canvas is empty. Write something before sending."
        case .noTextDetected:
            return "No text detected. Try writing more clearly and send again."
        case let .visionFailure(message):
            return "Text recognition failed: \(message)"
        }
    }
}

protocol OCRRecognizing {
    func recognizeTextLines(from image: UIImage) async throws -> [String]
}

final class VisionOCRRecognizer: OCRRecognizing {
    func recognizeTextLines(from image: UIImage) async throws -> [String] {
        guard let cgImage = image.cgImage else {
            throw OCRServiceError.emptyImage
        }

        return try await withCheckedThrowingContinuation { continuation in
            let request = VNRecognizeTextRequest { request, error in
                if let error {
                    continuation.resume(throwing: OCRServiceError.visionFailure(error.localizedDescription))
                    return
                }

                let observations = request.results as? [VNRecognizedTextObservation] ?? []
                let lines = observations.compactMap { observation in
                    observation.topCandidates(1).first?.string
                }
                continuation.resume(returning: lines)
            }

            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            do {
                try handler.perform([request])
            } catch {
                continuation.resume(throwing: OCRServiceError.visionFailure(error.localizedDescription))
            }
        }
    }
}

protocol OCRServicing {
    func recognizeText(from image: UIImage) async throws -> String
}

final class OCRService: OCRServicing {
    private let recognizer: OCRRecognizing

    init(recognizer: OCRRecognizing = VisionOCRRecognizer()) {
        self.recognizer = recognizer
    }

    func recognizeText(from image: UIImage) async throws -> String {
        guard image.size.width > 0, image.size.height > 0 else {
            throw OCRServiceError.emptyImage
        }

        let lines = try await recognizer.recognizeTextLines(from: image)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        guard !lines.isEmpty else {
            throw OCRServiceError.noTextDetected
        }

        return lines.joined(separator: "\n")
    }
}
