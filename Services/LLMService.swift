import Foundation

struct LLMConfiguration {
    var apiKey: String
    var model: String
    var baseURL: URL
}

final class OpenAIStreamingProvider: LLMProvider {
    private let configuration: LLMConfiguration
    private let urlSession: URLSession

    init(configuration: LLMConfiguration, urlSession: URLSession = .shared) {
        self.configuration = configuration
        self.urlSession = urlSession
    }

    func streamResponse(messages: [ChatMessage]) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let request = try makeRequest(messages: messages)
                    let (bytes, response) = try await urlSession.bytes(for: request)

                    guard let httpResponse = response as? HTTPURLResponse else {
                        throw LLMError.badResponse
                    }

                    guard (200 ... 299).contains(httpResponse.statusCode) else {
                        throw LLMError.serverError("HTTP \(httpResponse.statusCode)")
                    }

                    for try await line in bytes.lines {
                        let chunks = Self.parseSSELine(line)
                        for chunk in chunks {
                            continuation.yield(chunk)
                        }
                    }

                    continuation.finish()
                } catch {
                    if let llmError = error as? LLMError {
                        continuation.finish(throwing: llmError)
                    } else {
                        continuation.finish(throwing: LLMError.transportError(error.localizedDescription))
                    }
                }
            }

            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    func makeRequest(messages: [ChatMessage]) throws -> URLRequest {
        guard !configuration.apiKey.isEmpty else {
            throw LLMError.missingAPIKey
        }

        let endpoint = configuration.baseURL.appending(path: "/v1/chat/completions")
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(configuration.apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")

        struct RequestBody: Codable {
            let model: String
            let stream: Bool
            let messages: [ChatMessage]
        }

        let body = RequestBody(model: configuration.model, stream: true, messages: messages)
        request.httpBody = try JSONEncoder().encode(body)
        return request
    }

    static func parseSSELine(_ line: String) -> [String] {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("data:") else { return [] }

        let payload = trimmed.dropFirst("data:".count).trimmingCharacters(in: .whitespaces)
        guard payload != "[DONE]" else { return [] }

        struct DeltaEnvelope: Decodable {
            struct Choice: Decodable {
                struct Delta: Decodable {
                    let content: String?
                }
                let delta: Delta
            }
            let choices: [Choice]
        }

        guard let data = payload.data(using: .utf8),
              let envelope = try? JSONDecoder().decode(DeltaEnvelope.self, from: data)
        else {
            return []
        }

        return envelope.choices.compactMap { $0.delta.content }
    }
}

final class LLMService {
    private let provider: LLMProvider

    init(provider: LLMProvider) {
        self.provider = provider
    }

    func streamResponse(messages: [ChatMessage]) -> AsyncThrowingStream<String, Error> {
        provider.streamResponse(messages: messages)
    }

    func streamResponseByWord(messages: [ChatMessage]) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    var pendingText = ""

                    for try await chunk in provider.streamResponse(messages: messages) {
                        pendingText += chunk

                        let completedText = Self.completedWordPrefix(from: &pendingText)
                        if !completedText.isEmpty {
                            continuation.yield(completedText)
                        }
                    }

                    if !pendingText.isEmpty {
                        continuation.yield(pendingText)
                    }

                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }

            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    static func completedWordPrefix(from text: inout String) -> String {
        guard let boundaryIndex = text.lastIndex(where: { $0.isWhitespace }) else {
            return ""
        }

        let prefixEnd = text.index(after: boundaryIndex)
        let completedText = String(text[..<prefixEnd])
        text.removeSubrange(..<prefixEnd)
        return completedText
    }
}
