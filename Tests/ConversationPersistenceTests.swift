import PencilKit
import XCTest

@testable import Prism

final class ConversationPersistenceTests: XCTestCase {
    func testDTOEncodesAndDecodes() throws {
        let drawing = PKDrawing()
        let turns: [Turn] = [
            .user(drawing: drawing, ocrText: "What is 2+2?", canvasSize: CGSize(width: 400, height: 300)),
            .assistant(text: "4", isStreaming: false)
        ]

        let storedTurns = turns.map { turn -> ConversationDTO.StoredTurn in
            switch turn {
            case let .user(id, drawing, text, canvasSize):
                return .init(id: id, kind: .user, drawingData: drawing.dataRepresentation(), ocrText: text, canvasSize: canvasSize, assistantText: nil, isStreaming: nil, errorMessage: nil)
            case let .assistant(id, text, isStreaming, error):
                return .init(id: id, kind: .assistant, drawingData: nil, ocrText: nil, canvasSize: nil, assistantText: text, isStreaming: isStreaming, errorMessage: error)
            }
        }

        let dto = ConversationDTO(turns: storedTurns)
        let data = try JSONEncoder().encode(dto)
        let decoded = try JSONDecoder().decode(ConversationDTO.self, from: data)

        XCTAssertEqual(decoded.turns.count, 2)
        XCTAssertEqual(decoded.turns[0].kind, .user)
        XCTAssertEqual(decoded.turns[1].assistantText, "4")
    }
}
