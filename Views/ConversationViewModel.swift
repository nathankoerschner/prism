import Foundation
import PencilKit
import SwiftUI
import UIKit

@MainActor
final class ConversationViewModel: ObservableObject {
    static let reflectionSystemPrompt = "Responses shouldn't be too extensive. Do not use emojis. Focus on quick reflections of the user's message and asking them questions that will unviel their blindspots for them."

    @Published var activeDrawing = PKDrawing()
    @Published var isCanvasFocused = true
    @Published var activeCanvasRevision = 0
    @Published var isOCRLoading = false
    @Published var isSubmitting = false
    @Published var errorMessage: String?
    @Published var showSettings = false
    @Published var showOCRReview = false
    @Published var draftOCRText = ""

    let conversation: Conversation
    private let ocrService: OCRServicing
    private let settings: AppSettings
    private let storage: ConversationStorage
    private let providerFactory: LLMProviderFactory
    private var pendingCanvasSize: CGSize?
    private var isConfirmingSend = false

    init(
        conversation: Conversation,
        ocrService: OCRServicing,
        keychainService: KeychainServicing,
        settings: AppSettings,
        storage: ConversationStorage,
        providerFactory: LLMProviderFactory? = nil
    ) {
        self.conversation = conversation
        self.ocrService = ocrService
        self.settings = settings
        self.storage = storage
        self.providerFactory = providerFactory ?? DefaultLLMProviderFactory(
            settings: settings,
            keychainService: keychainService
        )
    }

    func loadPersistedConversation() {
        do {
            let loaded = try storage.load()
            conversation.reset()
            for turn in loaded {
                switch turn {
                case let .user(_, drawing, text, canvasSize):
                    conversation.addUserTurn(drawing: drawing, ocrText: text, canvasSize: canvasSize)
                case let .assistant(_, text, _, error):
                    conversation.addAssistantTurn()
                    conversation.appendToLastAssistantTurn(chunk: text)
                    conversation.finalizeLastAssistantTurn()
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
        guard !isSubmitting, !isOCRLoading else { return }
        guard !DrawingRenderer.isEmpty(activeDrawing) else {
            errorMessage = OCRServiceError.emptyImage.localizedDescription
            return
        }

        isSubmitting = true
        isOCRLoading = true
        errorMessage = nil
        pendingCanvasSize = canvasSize

        do {
            let image = DrawingRenderer.renderImage(from: activeDrawing, size: canvasSize)
            let text = try await ocrService.recognizeText(from: image)
            draftOCRText = text
            isOCRLoading = false

            if settings.debugModeEnabled {
                showOCRReview = true
            } else {
                await confirmSend()
            }
        } catch {
            isOCRLoading = false
            isSubmitting = false
            pendingCanvasSize = nil
            errorMessage = error.localizedDescription
        }
    }

    func confirmSend() async {
        guard isSubmitting || (!draftOCRText.isEmpty && !DrawingRenderer.isEmpty(activeDrawing)) else {
            return
        }
        guard !isConfirmingSend else { return }

        isSubmitting = true
        isConfirmingSend = true
        showOCRReview = false

        defer {
            isConfirmingSend = false
        }

        do {
            let resolvedProvider = try providerFactory.makeProvider()
            let userDrawing = activeDrawing
            let userText = draftOCRText

            conversation.addUserTurn(drawing: userDrawing, ocrText: userText, canvasSize: pendingCanvasSize)
            resetActiveCanvas()
            pendingCanvasSize = nil
            draftOCRText = ""

            let llmService = LLMService(provider: resolvedProvider.provider)
            conversation.addAssistantTurn()
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()

            let messages = PromptBuilder.buildMessages(
                from: conversation.llmMessages(systemPrompt: Self.reflectionSystemPrompt),
                backend: resolvedProvider.backend
            )

            for try await chunk in llmService.streamResponseByWord(messages: messages) {
                conversation.appendToLastAssistantTurn(chunk: chunk)
            }

            conversation.finalizeLastAssistantTurn()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            try storage.save(turns: conversation.turns)
            isSubmitting = false
        } catch {
            conversation.setLastAssistantError(error.localizedDescription)
            errorMessage = error.localizedDescription
            isSubmitting = false

            if shouldShowSettings(for: error) {
                showSettings = true
            }
        }
    }

    func cancelSend() {
        showOCRReview = false
        pendingCanvasSize = nil
        isOCRLoading = false
        isSubmitting = false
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
        pendingCanvasSize = nil
        isOCRLoading = false
        isSubmitting = false

        do {
            try storage.save(turns: [])
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func shouldShowSettings(for error: Error) -> Bool {
        guard let llmError = error as? LLMError else {
            return false
        }

        switch llmError {
        case .missingAPIKey, .unsupportedDevice, .unsupportedOS, .modelUnavailable:
            return true
        case .badResponse, .serverError, .decodingError, .transportError, .generationFailed, .safetyRestricted:
            return false
        }
    }

    private func resetActiveCanvas() {
        activeDrawing = PKDrawing()
        activeCanvasRevision += 1
    }
}
