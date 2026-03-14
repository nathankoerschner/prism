import UIKit
import XCTest

@testable import Prism

final class OCRServiceTests: XCTestCase {
    func testRecognizeTextThrowsNoTextWhenLinesEmpty() async {
        let sut = OCRService(recognizer: MockOCRRecognizer(lines: []))

        await XCTAssertThrowsErrorAsync(try await sut.recognizeText(from: UIImage(systemName: "pencil")!)) { error in
            guard case OCRServiceError.noTextDetected = error else {
                XCTFail("Expected noTextDetected")
                return
            }
        }
    }

    func testRecognizeTextNormalizesWhitespaceAndJoinsLines() async throws {
        let sut = OCRService(recognizer: MockOCRRecognizer(lines: [" hello  ", "", "world "]))

        let text = try await sut.recognizeText(from: UIImage(systemName: "pencil")!)

        XCTAssertEqual(text, "hello\nworld")
    }
}

private struct MockOCRRecognizer: OCRRecognizing {
    let lines: [String]

    func recognizeTextLines(from image: UIImage) async throws -> [String] {
        lines
    }
}

private extension XCTestCase {
    func XCTAssertThrowsErrorAsync<T>(
        _ expression: @autoclosure () async throws -> T,
        _ errorHandler: (Error) -> Void
    ) async {
        do {
            _ = try await expression()
            XCTFail("Expected expression to throw")
        } catch {
            errorHandler(error)
        }
    }
}
