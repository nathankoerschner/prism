import PencilKit
import SwiftUI

struct UserTurnView: View {
    let storedDrawing: PKDrawing?
    let storedOCRText: String?
    let storedCanvasSize: CGSize?

    @Binding var activeDrawing: PKDrawing
    @Binding var isFocused: Bool

    let showsDebugInfo: Bool
    let showsBoundingBox: Bool
    let isActive: Bool
    let canvasResetKey: Int
    let onClear: () -> Void
    let onSend: () -> Void

    init(
        storedDrawing: PKDrawing? = nil,
        storedOCRText: String? = nil,
        storedCanvasSize: CGSize? = nil,
        activeDrawing: Binding<PKDrawing> = .constant(PKDrawing()),
        isFocused: Binding<Bool> = .constant(false),
        showsDebugInfo: Bool = true,
        showsBoundingBox: Bool = true,
        isActive: Bool,
        canvasResetKey: Int = 0,
        onClear: @escaping () -> Void = {},
        onSend: @escaping () -> Void = {}
    ) {
        self.storedDrawing = storedDrawing
        self.storedOCRText = storedOCRText
        self.storedCanvasSize = storedCanvasSize
        _activeDrawing = activeDrawing
        _isFocused = isFocused
        self.showsDebugInfo = showsDebugInfo
        self.showsBoundingBox = showsBoundingBox
        self.isActive = isActive
        self.canvasResetKey = canvasResetKey
        self.onClear = onClear
        self.onSend = onSend
    }

    static func shouldShowStoredDrawing(_ drawing: PKDrawing?) -> Bool {
        drawing != nil
    }

    static func displayedStoredText(_ text: String?, showsDebugInfo: Bool) -> String? {
        guard showsDebugInfo else { return nil }
        guard let text, !text.isEmpty else { return nil }
        return text
    }

    static func storedDrawingPreviewSize(_ drawing: PKDrawing, storedCanvasSize: CGSize?) -> CGSize {
        if let storedCanvasSize { return storedCanvasSize }
        return drawing.bounds.insetBy(dx: -8, dy: -8).size
    }

    static func storedDrawingPreviewRect(_ drawing: PKDrawing, storedCanvasSize: CGSize?) -> CGRect {
        if let storedCanvasSize {
            return CGRect(origin: .zero, size: storedCanvasSize)
        }
        return drawing.bounds.insetBy(dx: -8, dy: -8)
    }

    private var canvasBackgroundColor: Color {
        showsBoundingBox ? Color(.secondarySystemBackground) : .black
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if isActive {
                CanvasView(drawing: $activeDrawing, isFocused: $isFocused)
                    .id(canvasResetKey)
                    .frame(height: max(300, min(700, activeDrawing.bounds.height + 120)))
                    .background(canvasBackgroundColor)
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                HStack {
                    Button("Clear", action: onClear)
                        .accessibilityLabel("Clear canvas")
                    Spacer()
                    Button("Send", action: onSend)
                        .buttonStyle(.borderedProminent)
                        .accessibilityLabel("Send handwritten prompt")
                }
            } else {
                if Self.shouldShowStoredDrawing(storedDrawing), let drawing = storedDrawing {
                    let previewSize = Self.storedDrawingPreviewSize(drawing, storedCanvasSize: storedCanvasSize)
                    let previewRect = Self.storedDrawingPreviewRect(drawing, storedCanvasSize: storedCanvasSize)
                    Image(uiImage: drawing.image(from: previewRect, scale: 2.0))
                        .resizable()
                        .scaledToFit()
                        .frame(width: previewSize.width, height: previewSize.height, alignment: .leading)
                        .padding(8)
                        .background(canvasBackgroundColor)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }

                if let text = Self.displayedStoredText(storedOCRText, showsDebugInfo: showsDebugInfo) {
                    Text(text)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityElement(children: .contain)
    }
}
