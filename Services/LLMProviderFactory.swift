import Foundation

struct ResolvedLLMProvider {
    let backend: LLMBackend
    let provider: LLMProvider
}

@MainActor
protocol LLMProviderFactory {
    func makeProvider() throws -> ResolvedLLMProvider
}

@MainActor
final class DefaultLLMProviderFactory: LLMProviderFactory {
    private let settings: AppSettings
    private let keychainService: KeychainServicing
    private let foundationModelsSupportProvider: () -> FoundationModelsSupport

    init(
        settings: AppSettings,
        keychainService: KeychainServicing,
        foundationModelsSupportProvider: @escaping () -> FoundationModelsSupport = FoundationModelsAvailability.current
    ) {
        self.settings = settings
        self.keychainService = keychainService
        self.foundationModelsSupportProvider = foundationModelsSupportProvider
    }

    func makeProvider() throws -> ResolvedLLMProvider {
        switch settings.backend {
        case .foundationModels:
            return try makeFoundationModelsProvider()
        case .remote:
            return try makeRemoteProvider()
        case .auto:
            if let onDevice = try? makeFoundationModelsProvider() {
                return onDevice
            }

            guard settings.cloudFallbackEnabled else {
                throw makeFoundationModelsError()
            }

            return try makeRemoteProvider()
        }
    }

    private func makeFoundationModelsProvider() throws -> ResolvedLLMProvider {
        let support = foundationModelsSupportProvider()
        guard support.isAvailable else {
            throw mapSupportToError(support)
        }

        return ResolvedLLMProvider(
            backend: .foundationModels,
            provider: FoundationModelsProvider()
        )
    }

    private func makeRemoteProvider() throws -> ResolvedLLMProvider {
        guard let apiKey = try keychainService.loadAPIKey(), !apiKey.isEmpty else {
            throw LLMError.missingAPIKey
        }

        return ResolvedLLMProvider(
            backend: .remote,
            provider: OpenAIStreamingProvider(
                configuration: LLMConfiguration(
                    apiKey: apiKey,
                    model: settings.model,
                    baseURL: settings.baseURL
                )
            )
        )
    }

    private func makeFoundationModelsError() -> LLMError {
        mapSupportToError(foundationModelsSupportProvider())
    }

    private func mapSupportToError(_ support: FoundationModelsSupport) -> LLMError {
        switch support {
        case .available:
            return .modelUnavailable()
        case .unsupportedOS:
            return .unsupportedOS
        case .unsupportedDevice:
            return .unsupportedDevice
        case .disabledInSettings:
            return .modelUnavailable("Enable Apple Intelligence in Settings to use on-device AI.")
        case let .unavailableTemporarily(message):
            return .modelUnavailable(message)
        }
    }
}
