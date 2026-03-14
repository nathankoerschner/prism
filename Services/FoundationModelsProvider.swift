import Foundation

#if canImport(FoundationModels)
import FoundationModels
#endif

struct FoundationModelsProvider: LLMProvider {
    func streamResponse(messages: [ChatMessage]) -> AsyncThrowingStream<String, Error> {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, visionOS 26.0, *) {
            return streamFoundationResponse(messages: messages)
        }
        #endif

        return AsyncThrowingStream { continuation in
            continuation.finish(throwing: LLMError.unsupportedOS)
        }
    }

    #if canImport(FoundationModels)
    @available(iOS 26.0, macOS 26.0, visionOS 26.0, *)
    private func streamFoundationResponse(messages: [ChatMessage]) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    guard SystemLanguageModel.default.isAvailable else {
                        throw mapAvailability(SystemLanguageModel.default.availability)
                    }

                    let session = LanguageModelSession(instructions: systemInstructions(from: messages))
                    let prompt = promptText(from: messages)
                    var emittedLength = 0

                    for try await snapshot in session.streamResponse(to: prompt) {
                        let content = snapshot.content
                        guard content.count >= emittedLength else { continue }
                        let deltaStart = content.index(content.startIndex, offsetBy: emittedLength)
                        let delta = String(content[deltaStart...])
                        emittedLength = content.count

                        if !delta.isEmpty {
                            continuation.yield(delta)
                        }
                    }

                    continuation.finish()
                } catch {
                    continuation.finish(throwing: mapError(error))
                }
            }

            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    @available(iOS 26.0, macOS 26.0, visionOS 26.0, *)
    private func mapAvailability(_ availability: SystemLanguageModel.Availability) -> LLMError {
        switch availability {
        case .available:
            return .modelUnavailable()
        case .unavailable(.deviceNotEligible):
            return .unsupportedDevice
        case .unavailable(.appleIntelligenceNotEnabled):
            return .modelUnavailable("Enable Apple Intelligence in Settings to use on-device AI.")
        case .unavailable(.modelNotReady):
            return .modelUnavailable("Apple Intelligence is still preparing the on-device model.")
        @unknown default:
            return .modelUnavailable()
        }
    }

    @available(iOS 26.0, macOS 26.0, visionOS 26.0, *)
    private func mapError(_ error: Error) -> Error {
        if let llmError = error as? LLMError {
            return llmError
        }

        if let generationError = error as? LanguageModelSession.GenerationError {
            switch generationError {
            case .guardrailViolation:
                return LLMError.safetyRestricted
            case .assetsUnavailable, .unsupportedLanguageOrLocale:
                return LLMError.modelUnavailable(generationError.localizedDescription)
            case .refusal:
                return LLMError.safetyRestricted
            case .concurrentRequests, .decodingFailure, .exceededContextWindowSize, .rateLimited, .unsupportedGuide:
                return LLMError.generationFailed(generationError.localizedDescription)
            @unknown default:
                return LLMError.generationFailed(generationError.localizedDescription)
            }
        }

        return LLMError.generationFailed(error.localizedDescription)
    }
    #endif

    private func systemInstructions(from messages: [ChatMessage]) -> String? {
        messages.first(where: { $0.role == .system })?.content
    }

    private func promptText(from messages: [ChatMessage]) -> String {
        messages
            .filter { $0.role != .system }
            .map { message in
                "\(prefix(for: message.role)): \(message.content.trimmingCharacters(in: .whitespacesAndNewlines))"
            }
            .joined(separator: "\n\n")
            + "\n\nAssistant:"
    }

    private func prefix(for role: ChatRole) -> String {
        switch role {
        case .system:
            return "System"
        case .user:
            return "User"
        case .assistant:
            return "Assistant"
        }
    }
}
