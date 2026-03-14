import Foundation

enum ChatRole: String, Codable {
    case system
    case user
    case assistant
}

struct ChatMessage: Codable, Equatable {
    let role: ChatRole
    let content: String
}

protocol LLMProvider {
    func streamResponse(messages: [ChatMessage]) -> AsyncThrowingStream<String, Error>
}

enum LLMError: LocalizedError {
    case missingAPIKey
    case badResponse
    case serverError(String)
    case decodingError
    case transportError(String)

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "Missing API key. Add one in Settings before sending."
        case .badResponse:
            return "The server returned an invalid response."
        case let .serverError(message):
            return message
        case .decodingError:
            return "Failed to decode streaming response."
        case let .transportError(message):
            return "Network error: \(message)"
        }
    }
}
