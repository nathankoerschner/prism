import SwiftUI

struct HandwritingTextView: UIViewRepresentable {
    let text: String
    let isStreaming: Bool
    let pointsPerSecond: CGFloat
    let characterDelay: CFTimeInterval
    let letterSpacing: CGFloat
    let spaceWidth: CGFloat

    @Environment(\.colorScheme) private var colorScheme

    func makeUIView(context: Context) -> HandwritingTextUIView {
        HandwritingTextUIView()
    }

    func updateUIView(_ uiView: HandwritingTextUIView, context: Context) {
        let color: UIColor = colorScheme == .dark ? .white : .label
        let measuredWidth = context.coordinator.lastProposedWidth ?? 0
        let currentWidth = uiView.bounds.width
        let width = max(currentWidth, measuredWidth)
        uiView.prepare(
            text: text,
            isStreaming: isStreaming,
            color: color,
            width: width,
            pointsPerSecond: pointsPerSecond,
            characterDelay: characterDelay,
            letterSpacing: letterSpacing,
            spaceWidth: spaceWidth
        )
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: HandwritingTextUIView, context: Context) -> CGSize? {
        let width = proposal.width ?? UIScreen.main.bounds.width - 48
        context.coordinator.lastProposedWidth = width
        return uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    final class Coordinator {
        var lastProposedWidth: CGFloat?
    }
}
