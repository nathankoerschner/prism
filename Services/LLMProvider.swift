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

enum LLMError: LocalizedError, Equatable {
    case missingAPIKey
    case badResponse
    case serverError(String)
    case decodingError
    case transportError(String)
    case unsupportedDevice
    case unsupportedOS
    case modelUnavailable(String? = nil)
    case generationFailed(String)
    case safetyRestricted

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
        case .unsupportedDevice:
            return "This device does not support Apple Intelligence. Switch to Cloud in Settings to keep using AI."
        case .unsupportedOS:
            return "On-device AI requires iPadOS 26 or newer."
        case let .modelUnavailable(message):
            return message ?? "The on-device model is currently unavailable."
        case let .generationFailed(message):
            return "Generation failed: \(message)"
        case .safetyRestricted:
            return "The model couldn't respond to that request because of safety restrictions."
        }
    }
}
