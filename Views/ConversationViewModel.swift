import Foundation
import PencilKit
import SwiftUI
import UIKit

@MainActor
final class ConversationViewModel: ObservableObject {
    static let reflectionSystemPrompt = "Responses shouldn't be too extensive. Do not use emojis."

    @Published var activeDrawing = PKDrawing()
    @Published var isCanvasFocused = true
    @Published var activeCanvasRevision = 0
    @Published var isOCRLoading = false
    @Published var errorMessage: String?
    @Published var showSettings = false
    @Published var showOCRReview = false
    @Published var draftOCRText = ""

    let conversation: Conversation
    private let ocrService: OCRServicing
    private let keychainService: KeychainServicing
    private let settings: AppSettings
    private let storage: ConversationStorage
    private var pendingCanvasSize: CGSize?

    init(
        conversation: Conversation,
        ocrService: OCRServicing,
        keychainService: KeychainServicing,
        settings: AppSettings,
        storage: ConversationStorage
    ) {
        self.conversation = conversation
        self.ocrService = ocrService
        self.keychainService = keychainService
        self.settings = settings
        self.storage = storage
    }

    func loadPersistedConversation() {
        do {
            let loaded = try storage.load()
            conversation.reset()
            for turn in loaded {
                switch turn {
                case let .user(_, drawing, text, canvasSize):
                    conversation.addUserTurn(drawing: drawing, ocrText: text, canvasSize: canvasSize)
                case let .assistant(_, text, isStreaming, error):
                    conversation.addAssistantTurn()
                    conversation.appendToLastAssistantTurn(chunk: text)
                    if isStreaming {
                        conversation.finalizeLastAssistantTurn()
                    } else {
                        conversation.finalizeLastAssistantTurn()
                    }
                    if let error {
                        conversation.setLastAssistantError(error)
                    }
                }
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func clearActiveDrawing() {
        resetActiveCanvas()
    }

    func startSendFlow(canvasSize: CGSize) async {
        guard !DrawingRenderer.isEmpty(activeDrawing) else {
            errorMessage = OCRServiceError.emptyImage.localizedDescription
            return
        }

        isOCRLoading = true
        errorMessage = nil
        pendingCanvasSize = canvasSize

        defer { isOCRLoading = false }

        do {
            let image = DrawingRenderer.renderImage(from: activeDrawing, size: canvasSize)
            let text = try await ocrService.recognizeText(from: image)
            draftOCRText = text

            if settings.debugModeEnabled {
                showOCRReview = true
            } else {
                await confirmSend()
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func confirmSend() async {
        showOCRReview = false

        do {
            guard let apiKey = try keychainService.loadAPIKey(), !apiKey.isEmpty else {
                errorMessage = LLMError.missingAPIKey.localizedDescription
                showSettings = true
                return
            }

            let userDrawing = activeDrawing
            let userText = draftOCRText
            conversation.addUserTurn(drawing: userDrawing, ocrText: userText, canvasSize: pendingCanvasSize)
            resetActiveCanvas()
            pendingCanvasSize = nil

            let provider = OpenAIStreamingProvider(
                configuration: LLMConfiguration(
                    apiKey: apiKey,
                    model: settings.model,
                    baseURL: settings.baseURL
                )
            )
            let llmService = LLMService(provider: provider)

            conversation.addAssistantTurn()
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()

            let messages = conversation.llmMessages(systemPrompt: Self.reflectionSystemPrompt)
            for try await chunk in llmService.streamResponseByWord(messages: messages) {
                conversation.appendToLastAssistantTurn(chunk: chunk)
            }
            conversation.finalizeLastAssistantTurn()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            try storage.save(turns: conversation.turns)
        } catch {
            conversation.setLastAssistantError(error.localizedDescription)
            errorMessage = error.localizedDescription
        }
    }

    func cancelSend() {
        showOCRReview = false
        pendingCanvasSize = nil
    }

    func setInputFocus(forModalPresentation isPresented: Bool) {
        isCanvasFocused = !isPresented
    }

    func startNewConversation() {
        conversation.reset()
        resetActiveCanvas()
        draftOCRText = ""
        showOCRReview = false
        errorMessage = nil

        do {
            try storage.save(turns: [])
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func resetActiveCanvas() {
        activeDrawing = PKDrawing()
        activeCanvasRevision += 1
    }
}
