import PencilKit
import UIKit
import XCTest

@testable import Prism

@MainActor
final class ConversationTests: XCTestCase {
    func testAddUserTurnAppendsUserTurn() {
        let sut = Conversation()
        let drawing = PKDrawing()

        sut.addUserTurn(drawing: drawing, ocrText: "hello", canvasSize: CGSize(width: 320, height: 300))

        XCTAssertEqual(sut.turns.count, 1)
        guard case let .user(_, _, text, canvasSize) = sut.turns[0] else {
            XCTFail("Expected user turn")
            return
        }
        XCTAssertEqual(text, "hello")
        XCTAssertNotNil(canvasSize)
        XCTAssertEqual(canvasSize!.width, 320, accuracy: 0.001)
        XCTAssertEqual(canvasSize!.height, 300, accuracy: 0.001)
    }

    func testAddAssistantTurnCreatesStreamingAssistant() {
        let sut = Conversation()

        sut.addAssistantTurn()

        guard case let .assistant(_, text, isStreaming, _) = sut.turns.first else {
            XCTFail("Expected assistant turn")
            return
        }
        XCTAssertEqual(text, "")
        XCTAssertTrue(isStreaming)
    }

    func testAppendToLastAssistantTurnAppendsChunk() {
        let sut = Conversation()
        sut.addAssistantTurn()

        sut.appendToLastAssistantTurn(chunk: "Hello")
        sut.appendToLastAssistantTurn(chunk: " world")

        guard case let .assistant(_, text, _, _) = sut.turns.first else {
            XCTFail("Expected assistant turn")
            return
        }
        XCTAssertEqual(text, "Hello world")
    }

    func testFinalizeLastAssistantTurnSetsStreamingFalse() {
        let sut = Conversation()
        sut.addAssistantTurn()

        sut.finalizeLastAssistantTurn()

        guard case let .assistant(_, _, isStreaming, _) = sut.turns.first else {
            XCTFail("Expected assistant turn")
            return
        }
        XCTAssertFalse(isStreaming)
    }

    func testReflectionSystemPromptRequestsBriefResponsesWithoutEmojis() {
        let prompt = ConversationViewModel.reflectionSystemPrompt.lowercased()

        XCTAssertTrue(prompt.contains("shouldn't be too extensive"))
        XCTAssertTrue(prompt.contains("do not use emojis"))
        XCTAssertFalse(prompt.contains("helpful friend"))
    }

    func testStartSendFlowWithDebugEnabledShowsOCRReviewAndDoesNotAutoSend() async {
        let defaults = UserDefaults(suiteName: #function)!
        defaults.removePersistentDomain(forName: #function)
        let settings = AppSettings(defaults: defaults)
        settings.debugModeEnabled = true

        let sut = ConversationViewModel(
            conversation: Conversation(),
            ocrService: MockOCRService(result: .success("hello")),
            keychainService: MockKeychainService(apiKey: nil),
            settings: settings,
            storage: ConversationStorage()
        )
        sut.activeDrawing = makeNonEmptyDrawing()

        await sut.startSendFlow(canvasSize: CGSize(width: 120, height: 120))

        XCTAssertTrue(sut.showOCRReview)
        XCTAssertFalse(sut.showSettings)
        XCTAssertEqual(sut.draftOCRText, "hello")
    }

    func testStartSendFlowWithDebugDisabledAutoSendsWithoutReview() async {
        let defaults = UserDefaults(suiteName: #function)!
        defaults.removePersistentDomain(forName: #function)
        let settings = AppSettings(defaults: defaults)
        settings.debugModeEnabled = false
        settings.backend = .remote

        let sut = ConversationViewModel(
            conversation: Conversation(),
            ocrService: MockOCRService(result: .success("hello")),
            keychainService: MockKeychainService(apiKey: nil),
            settings: settings,
            storage: ConversationStorage()
        )
        sut.activeDrawing = makeNonEmptyDrawing()

        await sut.startSendFlow(canvasSize: CGSize(width: 120, height: 120))

        XCTAssertFalse(sut.showOCRReview)
        XCTAssertTrue(sut.showSettings)
        XCTAssertEqual(sut.errorMessage, LLMError.missingAPIKey.localizedDescription)
    }

    func testDisplayedStoredTextHidesOCRTextWhenDebugIsDisabled() {
        let text = UserTurnView.displayedStoredText("Solve x+2=5", showsDebugInfo: false)

        XCTAssertNil(text)
    }

    func testShouldShowStoredDrawingReturnsTrueWhenDrawingExists() {
        XCTAssertTrue(UserTurnView.shouldShowStoredDrawing(PKDrawing()))
    }

    func testStoredDrawingPreviewSizeUsesStoredCanvasSizeWhenAvailable() {
        let drawing = makeNonEmptyDrawing()

        let size = UserTurnView.storedDrawingPreviewSize(drawing, storedCanvasSize: CGSize(width: 500, height: 300))

        XCTAssertEqual(size.width, 500, accuracy: 0.001)
        XCTAssertEqual(size.height, 300, accuracy: 0.001)
    }

    func testStoredDrawingPreviewSizeMatchesDrawingBoundsWithPadding() {
        let drawing = makeNonEmptyDrawing()

        let size = UserTurnView.storedDrawingPreviewSize(drawing, storedCanvasSize: nil)
        let expected = drawing.bounds.insetBy(dx: -8, dy: -8).size

        XCTAssertEqual(size.width, expected.width, accuracy: 0.001)
        XCTAssertEqual(size.height, expected.height, accuracy: 0.001)
    }

    func testConfigureCanvasUsesPencilOnlyInput() {
        let canvas = PKCanvasView()

        CanvasView.configureCanvas(canvas, drawing: PKDrawing(), delegate: nil)

        XCTAssertEqual(canvas.drawingPolicy, .pencilOnly)
    }

    func testClearActiveDrawingResetsCanvasRevision() {
        let defaults = UserDefaults(suiteName: #function)!
        defaults.removePersistentDomain(forName: #function)
        let settings = AppSettings(defaults: defaults)

        let sut = ConversationViewModel(
            conversation: Conversation(),
            ocrService: MockOCRService(result: .success("hello")),
            keychainService: MockKeychainService(apiKey: nil),
            settings: settings,
            storage: ConversationStorage()
        )
        sut.activeDrawing = makeNonEmptyDrawing()
        let initialRevision = sut.activeCanvasRevision

        sut.clearActiveDrawing()

        XCTAssertTrue(sut.activeDrawing.strokes.isEmpty)
        XCTAssertEqual(sut.activeCanvasRevision, initialRevision + 1)
    }

    func testSetInputFocusForModalPresentationDisablesAndRestoresCanvasFocus() {
        let defaults = UserDefaults(suiteName: #function)!
        defaults.removePersistentDomain(forName: #function)
        let settings = AppSettings(defaults: defaults)

        let sut = ConversationViewModel(
            conversation: Conversation(),
            ocrService: MockOCRService(result: .success("hello")),
            keychainService: MockKeychainService(apiKey: nil),
            settings: settings,
            storage: ConversationStorage()
        )

        sut.setInputFocus(forModalPresentation: true)
        XCTAssertFalse(sut.isCanvasFocused)

        sut.setInputFocus(forModalPresentation: false)
        XCTAssertTrue(sut.isCanvasFocused)
    }

    func testStartNewConversationClearsAllEntryData() {
        let defaults = UserDefaults(suiteName: #function)!
        defaults.removePersistentDomain(forName: #function)
        let settings = AppSettings(defaults: defaults)

        let conversation = Conversation()
        conversation.addUserTurn(drawing: makeNonEmptyDrawing(), ocrText: "hello")

        let sut = ConversationViewModel(
            conversation: conversation,
            ocrService: MockOCRService(result: .success("hello")),
            keychainService: MockKeychainService(apiKey: nil),
            settings: settings,
            storage: ConversationStorage()
        )
        sut.activeDrawing = makeNonEmptyDrawing()
        sut.draftOCRText = "draft"
        sut.showOCRReview = true
        sut.errorMessage = "some error"

        sut.startNewConversation()

        XCTAssertTrue(sut.conversation.turns.isEmpty)
        XCTAssertTrue(sut.activeDrawing.strokes.isEmpty)
        XCTAssertEqual(sut.draftOCRText, "")
        XCTAssertFalse(sut.showOCRReview)
        XCTAssertNil(sut.errorMessage)
    }

    private func makeNonEmptyDrawing() -> PKDrawing {
        let ink = PKInk(.pen, color: .black)
        let points = [
            PKStrokePoint(
                location: CGPoint(x: 0, y: 0),
                timeOffset: 0,
                size: CGSize(width: 4, height: 4),
                opacity: 1,
                force: 1,
                azimuth: 0,
                altitude: .pi / 2
            ),
            PKStrokePoint(
                location: CGPoint(x: 20, y: 20),
                timeOffset: 0.1,
                size: CGSize(width: 4, height: 4),
                opacity: 1,
                force: 1,
                azimuth: 0,
                altitude: .pi / 2
            )
        ]
        let path = PKStrokePath(controlPoints: points, creationDate: Date())
        let stroke = PKStroke(ink: ink, path: path)
        return PKDrawing(strokes: [stroke])
    }
}

private struct MockOCRService: OCRServicing {
    let result: Result<String, Error>

    func recognizeText(from image: UIImage) async throws -> String {
        try result.get()
    }
}

private struct MockKeychainService: KeychainServicing {
    let apiKey: String?

    func saveAPIKey(_ key: String) throws {}

    func loadAPIKey() throws -> String? {
        apiKey
    }

    func deleteAPIKey() throws {}
}
