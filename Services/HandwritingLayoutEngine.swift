import CoreGraphics
import UIKit

enum HandwritingLayoutContent {
    case glyph(HandwritingGlyph)
    case fallback(Character)
    case space
}

struct HandwritingLayoutItem {
    let content: HandwritingLayoutContent
    let frame: CGRect
    let scale: CGFloat
}

struct HandwritingLayoutCursor {
    var x: CGFloat = 0
    var y: CGFloat = 0
    var contentWidth: CGFloat = 0
    var contentHeight: CGFloat
}

struct HandwritingLayoutResult {
    let items: [HandwritingLayoutItem]
    let cursor: HandwritingLayoutCursor
    let size: CGSize
}

struct HandwritingLayoutEngine {
    var targetGlyphHeight: CGFloat = 34
    var lineHeight: CGFloat = 42
    var letterSpacing: CGFloat = 6
    var lineSpacing: CGFloat = 10
    var spaceWidth: CGFloat = 16
    var fallbackFontSize: CGFloat = 24

    func layout(text: String, maxWidth: CGFloat, glyphStore: HandwritingGlyphStore) -> HandwritingLayoutResult {
        layout(text: text, maxWidth: maxWidth, glyphStore: glyphStore, cursor: HandwritingLayoutCursor(contentHeight: lineHeight))
    }

    func layout(
        text: String,
        maxWidth: CGFloat,
        glyphStore: HandwritingGlyphStore,
        cursor: HandwritingLayoutCursor
    ) -> HandwritingLayoutResult {
        let usableWidth = max(maxWidth, 1)
        var items: [HandwritingLayoutItem] = []
        var state = cursor

        for character in text {
            if character == "\n" {
                state.x = 0
                state.y += lineHeight + lineSpacing
                state.contentHeight = max(state.contentHeight, state.y + lineHeight)
                continue
            }

            if character == " " {
                if state.x > 0, state.x + spaceWidth > usableWidth {
                    state.x = 0
                    state.y += lineHeight + lineSpacing
                    state.contentHeight = max(state.contentHeight, state.y + lineHeight)
                } else {
                    items.append(HandwritingLayoutItem(content: .space, frame: CGRect(x: state.x, y: state.y, width: spaceWidth, height: lineHeight), scale: 1))
                    state.x += spaceWidth
                    state.contentWidth = max(state.contentWidth, state.x)
                }
                continue
            }

            if let glyph = glyphStore.glyph(for: character) {
                let scale = glyph.viewBox.height > 0 ? targetGlyphHeight / glyph.viewBox.height : 1
                let width = glyph.viewBox.width * scale
                if state.x > 0, state.x + width > usableWidth {
                    state.x = 0
                    state.y += lineHeight + lineSpacing
                    state.contentHeight = max(state.contentHeight, state.y + lineHeight)
                }

                let frame = CGRect(x: state.x, y: state.y, width: width, height: targetGlyphHeight)
                items.append(HandwritingLayoutItem(content: .glyph(glyph), frame: frame, scale: scale))
                state.x += width + letterSpacing
                state.contentWidth = max(state.contentWidth, frame.maxX)
                state.contentHeight = max(state.contentHeight, frame.maxY)
            } else {
                let attributes: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: fallbackFontSize)
                ]
                let fallback = String(character)
                let width = ceil((fallback as NSString).size(withAttributes: attributes).width)
                if state.x > 0, state.x + width > usableWidth {
                    state.x = 0
                    state.y += lineHeight + lineSpacing
                    state.contentHeight = max(state.contentHeight, state.y + lineHeight)
                }

                let frame = CGRect(x: state.x, y: state.y + 6, width: width, height: lineHeight)
                items.append(HandwritingLayoutItem(content: .fallback(character), frame: frame, scale: 1))
                state.x += width + letterSpacing
                state.contentWidth = max(state.contentWidth, frame.maxX)
                state.contentHeight = max(state.contentHeight, frame.maxY)
            }
        }

        let size = CGSize(width: min(max(state.contentWidth, 1), usableWidth), height: max(state.contentHeight, lineHeight))
        return HandwritingLayoutResult(items: items, cursor: state, size: size)
    }
}
