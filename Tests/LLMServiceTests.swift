import Foundation
import XCTest

@testable import Prism

final class LLMServiceTests: XCTestCase {
    func testCompletedWordPrefixReturnsEmptyWithoutBoundary() {
        var text = "Hello"

        let completed = LLMService.completedWordPrefix(from: &text)

        XCTAssertEqual(completed, "")
        XCTAssertEqual(text, "Hello")
    }

    func testCompletedWordPrefixEmitsCompletedWordsAndKeepsPartialTail() {
        var text = "Hello world ag"

        let completed = LLMService.completedWordPrefix(from: &text)

        XCTAssertEqual(completed, "Hello world ")
        XCTAssertEqual(text, "ag")
    }

    func testParseSSELineParsesContentDelta() {
        let line = "data: {\"choices\":[{\"delta\":{\"content\":\"Hello\"}}]}"

        let chunks = OpenAIStreamingProvider.parseSSELine(line)

        XCTAssertEqual(chunks, ["Hello"])
    }

    func testParseSSELineIgnoresDone() {
        let line = "data: [DONE]"

        let chunks = OpenAIStreamingProvider.parseSSELine(line)

        XCTAssertTrue(chunks.isEmpty)
    }

    func testMakeRequestIncludesModelAndHeaders() throws {
        let provider = OpenAIStreamingProvider(
            configuration: LLMConfiguration(
                apiKey: "secret",
                model: "gpt-4o",
                baseURL: URL(string: "https://api.openai.com")!
            )
        )

        let request = try provider.makeRequest(messages: [ChatMessage(role: .user, content: "Hi")])

        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer secret")
        XCTAssertEqual(request.url?.absoluteString, "https://api.openai.com/v1/chat/completions")

        let body = try XCTUnwrap(request.httpBody)
        let json = try JSONSerialization.jsonObject(with: body) as? [String: Any]
        XCTAssertEqual(json?["model"] as? String, "gpt-4o")
        XCTAssertEqual(json?["stream"] as? Bool, true)
    }

    @MainActor
    func testAppSettingsAvailableModelsIncludesClaudeOpus() {
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        let sut = AppSettings(defaults: defaults)

        XCTAssertTrue(sut.availableModels.contains("anthropic/claude-opus-4.1"))
    }

    @MainActor
    func testAppSettingsPersistsFreeformModelIdentifier() {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        let model = "anthropic/claude-opus-4.1"

        let sut = AppSettings(defaults: defaults)
        sut.model = model

        let reloaded = AppSettings(defaults: defaults)
        XCTAssertEqual(reloaded.model, model)
    }

    func testStreamResponseByWordYieldsCompletedWordsAndFinalTail() async throws {
        let provider = MockStreamingProvider(chunks: ["Hel", "lo wor", "ld ", "again"])
        let sut = LLMService(provider: provider)

        var received: [String] = []
        for try await chunk in sut.streamResponseByWord(messages: []) {
            received.append(chunk)
        }

        XCTAssertEqual(received, ["Hello ", "world ", "again"])
    }

    func testStreamResponseByWordPreservesNewlineBoundaries() async throws {
        let provider = MockStreamingProvider(chunks: ["Line 1\nLi", "ne 2\n"])
        let sut = LLMService(provider: provider)

        var received: [String] = []
        for try await chunk in sut.streamResponseByWord(messages: []) {
            received.append(chunk)
        }

        XCTAssertEqual(received, ["Line 1\n", "Line 2\n"])
    }
}

private struct MockStreamingProvider: LLMProvider {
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


