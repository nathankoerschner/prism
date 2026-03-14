import Foundation
import PencilKit
import SwiftUI

@MainActor
final class Conversation: ObservableObject {
    @Published private(set) var turns: [Turn] = []

    func addUserTurn(drawing: PKDrawing, ocrText: String, canvasSize: CGSize? = nil) {
        turns.append(.user(drawing: drawing, ocrText: ocrText, canvasSize: canvasSize))
    }

    func addAssistantTurn() {
        turns.append(.assistant(text: "", isStreaming: true))
    }

    func appendToLastAssistantTurn(chunk: String) {
        guard !chunk.isEmpty else { return }
        guard let index = turns.indices.last else { return }
        guard case let .assistant(id, text, _, errorMessage) = turns[index] else { return }
        turns[index] = .assistant(id: id, text: text + chunk, isStreaming: true, errorMessage: errorMessage)
    }

    func setLastAssistantError(_ message: String) {
        guard let index = turns.indices.last else { return }
        guard case let .assistant(id, text, _, _) = turns[index] else { return }
        turns[index] = .assistant(id: id, text: text, isStreaming: false, errorMessage: message)
    }

    func finalizeLastAssistantTurn() {
        guard let index = turns.indices.last else { return }
        guard case let .assistant(id, text, _, errorMessage) = turns[index] else { return }
        turns[index] = .assistant(id: id, text: text, isStreaming: false, errorMessage: errorMessage)
    }

    func reset() {
        turns = []
    }

    func llmMessages(systemPrompt: String? = nil) -> [ChatMessage] {
        var messages: [ChatMessage] = []
        if let systemPrompt {
            messages.append(ChatMessage(role: .system, content: systemPrompt))
        }

        for turn in turns {
            switch turn {
            case let .user(_, _, ocrText, _):
                messages.append(ChatMessage(role: .user, content: ocrText))
            case let .assistant(_, text, _, _):
                guard !text.isEmpty else { continue }
                messages.append(ChatMessage(role: .assistant, content: text))
            }
        }

        return messages
    }
}
