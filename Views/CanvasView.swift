import PencilKit
import SwiftUI
import UIKit

struct CanvasView: UIViewRepresentable {
    @Binding var drawing: PKDrawing
    @Binding var isFocused: Bool

    final class Coordinator: NSObject, PKCanvasViewDelegate {
        var parent: CanvasView
        weak var canvasView: PKCanvasView?
        var toolPicker: PKToolPicker?

        init(parent: CanvasView) {
            self.parent = parent
        }

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            parent.drawing = canvasView.drawing
        }

        func configureToolPicker(for canvasView: PKCanvasView) {
            guard let window = canvasView.window,
                  let picker = PKToolPicker.shared(for: window)
            else {
                return
            }

            toolPicker = picker
            picker.addObserver(canvasView)
            picker.setVisible(parent.isFocused, forFirstResponder: canvasView)
            if parent.isFocused {
                canvasView.becomeFirstResponder()
            }
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    static func configureCanvas(
        _ canvas: PKCanvasView,
        drawing: PKDrawing,
        delegate: PKCanvasViewDelegate?
    ) {
        canvas.delegate = delegate
        canvas.drawing = drawing
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.drawingPolicy = .pencilOnly
        canvas.alwaysBounceVertical = true
    }

    func makeUIView(context: Context) -> PKCanvasView {
        let canvas = PKCanvasView()
        Self.configureCanvas(canvas, drawing: drawing, delegate: context.coordinator)

        context.coordinator.canvasView = canvas
        return canvas
    }

    func updateUIView(_ uiView: PKCanvasView, context: Context) {
        if uiView.drawing != drawing {
            uiView.drawing = drawing
        }

        if context.coordinator.toolPicker == nil {
            context.coordinator.configureToolPicker(for: uiView)
        }

        guard let picker = context.coordinator.toolPicker else { return }
        picker.setVisible(isFocused, forFirstResponder: uiView)
        if isFocused {
            uiView.becomeFirstResponder()
        }
    }
}
