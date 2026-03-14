import SwiftUI

struct AssistantTurnView: View {
    let text: String
    let isStreaming: Bool
    let errorMessage: String?
    let pointsPerSecond: CGFloat
    let characterDelay: CFTimeInterval
    let letterSpacing: CGFloat
    let spaceWidth: CGFloat
    let showsBoundingBox: Bool
    let onRetry: (() -> Void)?

    private var backgroundColor: Color {
        showsBoundingBox ? Color(.tertiarySystemBackground) : .black
    }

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
                if !text.isEmpty {
                    HandwritingTextView(
                        text: text,
                        isStreaming: isStreaming,
                        pointsPerSecond: pointsPerSecond,
                        characterDelay: characterDelay,
                        letterSpacing: letterSpacing,
                        spaceWidth: spaceWidth
                    )
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

            }
        }
        .padding(12)
        .background(backgroundColor)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}
