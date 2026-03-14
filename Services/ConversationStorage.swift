import Foundation
import PencilKit

struct ConversationDTO: Codable {
    struct StoredTurn: Codable {
        enum Kind: String, Codable, Equatable {
            case user
            case assistant
        }

        let id: UUID
        let kind: Kind
        let drawingData: Data?
        let ocrText: String?
        let canvasSize: CGSize?
        let assistantText: String?
        let isStreaming: Bool?
        let errorMessage: String?
    }

    let turns: [StoredTurn]
}

final class ConversationStorage {
    private let filename = "conversation.json"

    private var fileURL: URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        return documents.appendingPathComponent(filename)
    }

    func save(turns: [Turn]) throws {
        let dtoTurns = turns.map { turn -> ConversationDTO.StoredTurn in
            switch turn {
            case let .user(id, drawing, ocrText, canvasSize):
                return ConversationDTO.StoredTurn(
                    id: id,
                    kind: .user,
                    drawingData: drawing.dataRepresentation(),
                    ocrText: ocrText,
                    canvasSize: canvasSize,
                    assistantText: nil,
                    isStreaming: nil,
                    errorMessage: nil
                )
            case let .assistant(id, text, isStreaming, errorMessage):
                return ConversationDTO.StoredTurn(
                    id: id,
                    kind: .assistant,
                    drawingData: nil,
                    ocrText: nil,
                    canvasSize: nil,
                    assistantText: text,
                    isStreaming: isStreaming,
                    errorMessage: errorMessage
                )
            }
        }

        let dto = ConversationDTO(turns: dtoTurns)
        let data = try JSONEncoder().encode(dto)
        try data.write(to: fileURL, options: .atomic)
    }

    func load() throws -> [Turn] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return []
        }

        let data = try Data(contentsOf: fileURL)
        let dto = try JSONDecoder().decode(ConversationDTO.self, from: data)

        return dto.turns.compactMap { stored in
            switch stored.kind {
            case .user:
                guard let drawingData = stored.drawingData,
                      let ocrText = stored.ocrText,
                      let drawing = try? PKDrawing(data: drawingData)
                else {
                    return nil
                }
                return .user(id: stored.id, drawing: drawing, ocrText: ocrText, canvasSize: stored.canvasSize)
            case .assistant:
                return .assistant(
                    id: stored.id,
                    text: stored.assistantText ?? "",
                    isStreaming: stored.isStreaming ?? false,
                    errorMessage: stored.errorMessage
                )
            }
        }
    }
}
