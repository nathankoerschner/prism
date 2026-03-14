import Foundation
import PencilKit
import UIKit

enum DrawingRenderer {
    static func renderImage(from drawing: PKDrawing, size: CGSize, scale: CGFloat = UIScreen.main.scale) -> UIImage {
        drawing.image(from: CGRect(origin: .zero, size: size), scale: scale)
    }

    static func isEmpty(_ drawing: PKDrawing) -> Bool {
        drawing.strokes.isEmpty
    }
}
