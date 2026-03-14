import Foundation
import XCTest

@testable import Prism

final class LLMServiceTests: XCTestCase {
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
}


