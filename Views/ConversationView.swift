import PencilKit
import SwiftUI

struct ConversationView: View {
    @ObservedObject var viewModel: ConversationViewModel
    @ObservedObject var settings: AppSettings
    let keychainService: KeychainServicing

    @State private var canvasSize: CGSize = CGSize(width: 1024, height: 300)

    private var lastAssistantText: String {
        viewModel.conversation.turns.last?.assistantText ?? ""
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        if viewModel.conversation.turns.isEmpty {
                            ContentUnavailableView(
                                "Start writing",
                                systemImage: "pencil.tip",
                                description: Text("Write a prompt with Apple Pencil and tap Send.")
                            )
                            .padding(.vertical, 40)
                        }

                        ForEach(viewModel.conversation.turns) { turn in
                            switch turn {
                            case .user(_, let drawing, let text, let canvasSize):
                                UserTurnView(
                                    storedDrawing: drawing,
                                    storedOCRText: text,
                                    storedCanvasSize: canvasSize,
                                    showsDebugInfo: settings.debugModeEnabled,
                                    isActive: false
                                )
                            case let .assistant(_, text, isStreaming, error):
                                AssistantTurnView(
                                    text: text,
                                    isStreaming: isStreaming,
                                    errorMessage: error,
                                    pointsPerSecond: settings.handwritingPointsPerSecond,
                                    wordDelay: settings.handwritingWordDelay,
                                    letterSpacing: settings.handwritingLetterSpacing,
                                    spaceWidth: settings.handwritingSpaceWidth,
                                    onRetry: {
                                        Task { await viewModel.confirmSend() }
                                    }
                                )
                            }
                        }

                        UserTurnView(
                            activeDrawing: $viewModel.activeDrawing,
                            isFocused: $viewModel.isCanvasFocused,
                            isActive: true,
                            canvasResetKey: viewModel.activeCanvasRevision,
                            onClear: viewModel.clearActiveDrawing,
                            onSend: {
                                Task { await viewModel.startSendFlow(canvasSize: canvasSize) }
                            }
                        )
                        .background(
                            GeometryReader { proxy in
                                Color.clear
                                    .onAppear { canvasSize = proxy.size }
                                    .onChange(of: proxy.size) { _, newValue in
                                        canvasSize = newValue
                                    }
                            }
                        )
                        .id("active-input")
                    }
                    .padding()
                }
                .onChange(of: viewModel.conversation.turns.count) { _, _ in
                    withAnimation {
                        reader.scrollTo("active-input", anchor: .bottom)
                    }
                }
                .onChange(of: lastAssistantText) { _, _ in
                    withAnimation {
                        reader.scrollTo("active-input", anchor: .bottom)
                    }
                }
                .onAppear {
                    viewModel.loadPersistedConversation()
                }
            }
            .navigationTitle("Prism")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("New") {
                        viewModel.startNewConversation()
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        viewModel.setInputFocus(forModalPresentation: true)
                        viewModel.showSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                    }
                }
            }
            .sheet(isPresented: $viewModel.showSettings) {
                SettingsView(settings: settings, keychainService: keychainService)
            }
            .onChange(of: viewModel.showSettings) { _, isPresented in
                viewModel.setInputFocus(forModalPresentation: isPresented)
            }
            .alert("Error", isPresented: Binding(
                get: { viewModel.errorMessage != nil },
                set: { _ in viewModel.errorMessage = nil }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(viewModel.errorMessage ?? "")
            }
            .sheet(isPresented: $viewModel.showOCRReview) {
                NavigationStack {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Review recognized text")
                            .font(.headline)

                        TextEditor(text: $viewModel.draftOCRText)
                            .frame(minHeight: 240)
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(.gray.opacity(0.3)))

                        HStack {
                            Button("Cancel") { viewModel.cancelSend() }
                            Spacer()
                            Button("Confirm") {
                                Task { await viewModel.confirmSend() }
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                    .padding()
                    .navigationTitle("OCR Review")
                    .navigationBarTitleDisplayMode(.inline)
                }
                .presentationDetents([.medium, .large])
            }
            .onChange(of: viewModel.showOCRReview) { _, isPresented in
                viewModel.setInputFocus(forModalPresentation: isPresented)
            }
            .overlay {
                if viewModel.isOCRLoading {
                    ProgressView("Recognizing handwriting…")
                        .padding()
                        .background(.ultraThinMaterial)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }
        }
    }
}
