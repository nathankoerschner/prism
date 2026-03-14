import Foundation
import PencilKit

/// A single conversation turn.
enum Turn: Identifiable {
    case user(id: UUID = UUID(), drawing: PKDrawing, ocrText: String, canvasSize: CGSize? = nil)
    case assistant(id: UUID = UUID(), text: String, isStreaming: Bool, errorMessage: String? = nil)

    var id: UUID {
        switch self {
        case let .user(id, _, _, _):
            return id
        case let .assistant(id, _, _, _):
            return id
        }
    }

    var isUser: Bool {
        if case .user = self { return true }
        return false
    }

    var isAssistant: Bool {
        if case .assistant = self { return true }
        return false
    }

    var userOCRText: String? {
        if case let .user(_, _, ocrText, _) = self {
            return ocrText
        }
        return nil
    }

    var userCanvasSize: CGSize? {
        if case let .user(_, _, _, canvasSize) = self {
            return canvasSize
        }
        return nil
    }

    var assistantText: String? {
        if case let .assistant(_, text, _, _) = self {
            return text
        }
        return nil
    }

    var assistantIsStreaming: Bool {
        if case let .assistant(_, _, isStreaming, _) = self {
            return isStreaming
        }
        return false
    }

    var assistantErrorMessage: String? {
        if case let .assistant(_, _, _, errorMessage) = self {
            return errorMessage
        }
        return nil
    }
}
