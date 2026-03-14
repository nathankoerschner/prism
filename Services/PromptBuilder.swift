import Foundation

enum PromptBuilder {
    static func buildMessages(from messages: [ChatMessage], backend: LLMBackend) -> [ChatMessage] {
        switch backend {
        case .foundationModels:
            return trim(messages: messages, maxTurns: 8, maxCharacters: 4_000)
        case .auto, .remote:
            return trim(messages: messages, maxTurns: 14, maxCharacters: 8_000)
        }
    }

    private static func trim(messages: [ChatMessage], maxTurns: Int, maxCharacters: Int) -> [ChatMessage] {
        let systemMessages = messages.filter { $0.role == .system }
        let conversationMessages = messages.filter { $0.role != .system }
        let suffix = Array(conversationMessages.suffix(maxTurns))

        var kept: [ChatMessage] = suffix
        while totalCharacters(systemMessages + kept) > maxCharacters, kept.count > 1 {
            kept.removeFirst()
        }

        return systemMessages + kept
    }

    private static func totalCharacters(_ messages: [ChatMessage]) -> Int {
        messages.reduce(into: 0) { partialResult, message in
            partialResult += message.content.count
        }
    }
}
