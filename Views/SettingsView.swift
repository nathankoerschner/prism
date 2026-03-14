import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss

    @ObservedObject var settings: AppSettings
    let keychainService: KeychainServicing

    @State private var apiKey: String = ""
    @State private var statusMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("API") {
                    SecureField("API Key", text: $apiKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    TextField("Model (e.g. anthropic/claude-opus-4.1)", text: $settings.model)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    if !settings.availableModels.isEmpty {
                        Menu("Use suggested model") {
                            ForEach(settings.availableModels, id: \.self) { model in
                                Button(model) {
                                    settings.model = model
                                }
                            }
                        }
                    }

                    TextField("Base URL", text: $settings.baseURLString)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    Button("Save Key") {
                        do {
                            try keychainService.saveAPIKey(apiKey)
                            statusMessage = "API key saved."
                        } catch {
                            statusMessage = error.localizedDescription
                        }
                    }

                    Button("Delete Key", role: .destructive) {
                        do {
                            try keychainService.deleteAPIKey()
                            apiKey = ""
                            statusMessage = "API key removed."
                        } catch {
                            statusMessage = error.localizedDescription
                        }
                    }
                }

                Section("Handwriting") {
                    Toggle("Show conversation boxes", isOn: $settings.showTurnBoxes)

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Path draw speed")
                            Spacer()
                            Text("\(Int(settings.handwritingPointsPerSecond)) px/s")
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: $settings.handwritingPointsPerSecond, in: 40...1000, step: 10)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Delay between characters")
                            Spacer()
                            Text(String(format: "%.2f s", settings.handwritingCharacterDelay))
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: $settings.handwritingCharacterDelay, in: 0...1.2, step: 0.02)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Letter spacing")
                            Spacer()
                            Text(String(format: "%.1f pt", settings.handwritingLetterSpacing))
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: $settings.handwritingLetterSpacing, in: -20...20, step: 0.5)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Space width")
                            Spacer()
                            Text(String(format: "%.1f pt", settings.handwritingSpaceWidth))
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: $settings.handwritingSpaceWidth, in: 4...48, step: 1)
                    }
                }

                Section("Debug") {
                    Toggle("Show OCR internals", isOn: $settings.debugModeEnabled)
                    Text("When enabled, the app shows captured images and OCR text, and asks for confirmation before sending.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                if let statusMessage {
                    Section {
                        Text(statusMessage)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .task {
                apiKey = (try? keychainService.loadAPIKey()) ?? ""
            }
        }
    }
}
