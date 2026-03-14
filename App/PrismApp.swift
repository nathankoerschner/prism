import SwiftUI

@main
struct PrismApp: App {
    private let keychainService: KeychainService

    @StateObject private var settings: AppSettings
    @StateObject private var viewModel: ConversationViewModel

    init() {
        let conversation = Conversation()
        let settings = AppSettings()
        let keychain = KeychainService()
        let ocr = OCRService()
        let storage = ConversationStorage()

        self.keychainService = keychain
        _settings = StateObject(wrappedValue: settings)
        _viewModel = StateObject(
            wrappedValue: ConversationViewModel(
                conversation: conversation,
                ocrService: ocr,
                keychainService: keychain,
                settings: settings,
                storage: storage
            )
        )
    }

    var body: some Scene {
        WindowGroup {
            ConversationView(
                viewModel: viewModel,
                settings: settings,
                keychainService: keychainService
            )
        }
    }
}
