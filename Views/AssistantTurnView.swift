import SwiftUI

struct AssistantTurnView: View {
    let text: String
    let isStreaming: Bool
    let errorMessage: String?
    let pointsPerSecond: CGFloat
    let wordDelay: CFTimeInterval
    let letterSpacing: CGFloat
    let spaceWidth: CGFloat
    let onRetry: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let errorMessage {
                Text(errorMessage)
                    .foregroundStyle(.red)
                if let onRetry {
                    Button("Retry", action: onRetry)
                        .buttonStyle(.bordered)
                }
            } else {
                if text.isEmpty && isStreaming {
                    Text("Thinking…")
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    HandwritingTextView(
                        text: text,
                        isStreaming: isStreaming,
                        pointsPerSecond: pointsPerSecond,
                        wordDelay: wordDelay,
                        letterSpacing: letterSpacing,
                        spaceWidth: spaceWidth
                    )
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                if isStreaming {
                    ProgressView()
                        .controlSize(.small)
                }
            }
        }
        .padding(12)
        .background(Color(.tertiarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}
