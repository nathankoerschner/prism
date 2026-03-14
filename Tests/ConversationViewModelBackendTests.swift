import Foundation
import PencilKit
import UIKit
import XCTest

@testable import Prism

@MainActor
final class ConversationViewModelBackendTests: XCTestCase {
    func testConfirmSendUsesInjectedProviderFactoryWithoutAPIKey() async {
        let defaults = UserDefaults(suiteName: #function)!
        defaults.removePersistentDomain(forName: #function)
        let settings = AppSettings(defaults: defaults)
        settings.backend = .foundationModels

        let conversation = Conversation()
        let sut = ConversationViewModel(
            conversation: conversation,
            ocrService: BackendMockOCRService(result: .success("hello")),
            keychainService: BackendMockKeychainService(apiKey: nil),
            settings: settings,
            storage: ConversationStorage(),
            providerFactory: StubProviderFactory(
                backend: .foundationModels,
                provider: MockConversationStreamingProvider(chunks: ["hello ", "there"])
            )
        )

        sut.activeDrawing = makeNonEmptyDrawing()
        sut.draftOCRText = "hello"

        await sut.confirmSend()

        XCTAssertNil(sut.errorMessage)
        XCTAssertEqual(conversation.turns.count, 2)
        guard case let .assistant(_, text, isStreaming, errorMessage) = conversation.turns[1] else {
            XCTFail("Expected assistant turn")
            return
        }
        XCTAssertEqual(text, "hello there")
        XCTAssertFalse(isStreaming)
        XCTAssertNil(errorMessage)
    }

    private func makeNonEmptyDrawing() -> PKDrawing {
        let ink = PKInk(.pen, color: .black)
        let points = [
            PKStrokePoint(
                location: CGPoint(x: 0, y: 0),
                timeOffset: 0,
                size: CGSize(width: 4, height: 4),
                opacity: 1,
                force: 1,
                azimuth: 0,
                altitude: .pi / 2
            ),
            PKStrokePoint(
                location: CGPoint(x: 20, y: 20),
                timeOffset: 0.1,
                size: CGSize(width: 4, height: 4),
                opacity: 1,
                force: 1,
                azimuth: 0,
                altitude: .pi / 2
            )
        ]
        let path = PKStrokePath(controlPoints: points, creationDate: Date())
        let stroke = PKStroke(ink: ink, path: path)
        return PKDrawing(strokes: [stroke])
    }
}

private struct StubProviderFactory: LLMProviderFactory {
    let backend: LLMBackend
    let provider: LLMProvider

    func makeProvider() throws -> ResolvedLLMProvider {
        ResolvedLLMProvider(backend: backend, provider: provider)
    }
}

private struct MockConversationStreamingProvider: LLMProvider {
    let chunks: [String]

    func streamResponse(messages: [ChatMessage]) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            for chunk in chunks {
                continuation.yield(chunk)
            }
            continuation.finish()
        }
    }
}

private struct BackendMockOCRService: OCRServicing {
    let result: Result<String, Error>

    func recognizeText(from image: UIImage) async throws -> String {
        try result.get()
    }
}

private struct BackendMockKeychainService: KeychainServicing {
    let apiKey: String?

    func saveAPIKey(_ key: String) throws {}
    func loadAPIKey() throws -> String? { apiKey }
    func deleteAPIKey() throws {}
}
