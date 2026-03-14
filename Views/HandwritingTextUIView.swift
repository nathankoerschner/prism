import QuartzCore
import SwiftUI
import UIKit

final class HandwritingTextUIView: UIView {
    private enum Constants {
        static let defaultPointsPerSecond: CGFloat = 140
        static let minimumStrokeDuration: CFTimeInterval = 0.08
        static let maximumStrokeDuration: CFTimeInterval = 0.75
        static let defaultCharacterDelay: CFTimeInterval = 0.22
    }

    private let glyphStore: HandwritingGlyphStore
    private var layoutEngine = HandwritingLayoutEngine()
    private var pointsPerSecond: CGFloat = Constants.defaultPointsPerSecond
    private var characterDelay: CFTimeInterval = Constants.defaultCharacterDelay

    private var renderedText = ""
    private var lastWidth: CGFloat = 0
    private var layoutCursor = HandwritingLayoutCursor(contentHeight: 42)
    private var contentSizeValue = CGSize(width: 1, height: 42)
    private var scheduledAnimationTime: CFTimeInterval = 0

    var textColor: UIColor = .label {
        didSet {
            if oldValue != textColor {
                rerenderWithoutAnimation()
            }
        }
    }

    var text: String = "" {
        didSet {
            guard oldValue != text else { return }
            setNeedsLayout()
        }
    }

    var isStreaming: Bool = false {
        didSet {
            guard oldValue != isStreaming else { return }
            setNeedsLayout()
        }
    }

    init(glyphStore: HandwritingGlyphStore = .shared) {
        self.glyphStore = glyphStore
        super.init(frame: .zero)
        isOpaque = false
        accessibilityTraits = .staticText
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let width = max(bounds.width, 1)
        updateIfNeeded(forWidth: width)
    }

    override func sizeThatFits(_ size: CGSize) -> CGSize {
        let width = max(size.width, 1)
        let layout = layoutEngine.layout(text: text, maxWidth: width, glyphStore: glyphStore)
        return CGSize(width: width, height: layout.size.height)
    }

    override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: contentSizeValue.height)
    }

    func prepare(
        text: String,
        isStreaming: Bool,
        color: UIColor,
        width: CGFloat,
        pointsPerSecond: CGFloat,
        characterDelay: CFTimeInterval,
        letterSpacing: CGFloat,
        spaceWidth: CGFloat
    ) {
        self.text = text
        self.isStreaming = isStreaming
        self.textColor = color

        let settingsChanged = self.pointsPerSecond != pointsPerSecond
            || self.characterDelay != characterDelay
            || layoutEngine.letterSpacing != letterSpacing
            || layoutEngine.spaceWidth != spaceWidth

        self.pointsPerSecond = pointsPerSecond
        self.characterDelay = characterDelay
        layoutEngine.letterSpacing = letterSpacing
        layoutEngine.spaceWidth = spaceWidth

        let resolvedWidth = max(width, bounds.width)
        guard resolvedWidth > 1 else {
            setNeedsLayout()
            return
        }

        if settingsChanged {
            renderedText = ""
        }

        updateIfNeeded(forWidth: resolvedWidth)
    }

    private func updateIfNeeded(forWidth width: CGFloat) {
        accessibilityLabel = text

        let canAppend = width == lastWidth && text.hasPrefix(renderedText)
        if canAppend {
            appendMissingTextIfNeeded(width: width)
            return
        }

        fullRender(width: width, animate: renderedText.isEmpty && !UIAccessibility.isReduceMotionEnabled)
    }

    private func appendMissingTextIfNeeded(width: CGFloat) {
        guard renderedText != text else { return }
        let suffix = String(text[renderedText.endIndex...])
        let result = layoutEngine.layout(text: suffix, maxWidth: width, glyphStore: glyphStore, cursor: layoutCursor)
        append(layoutItems: result.items, animate: !UIAccessibility.isReduceMotionEnabled)
        layoutCursor = result.cursor
        contentSizeValue = result.size
        renderedText = text
        lastWidth = width
        invalidateIntrinsicContentSize()
    }

    private func fullRender(width: CGFloat, animate: Bool) {
        layer.sublayers?.forEach { $0.removeFromSuperlayer() }
        renderedText = ""
        lastWidth = width
        layoutCursor = HandwritingLayoutCursor(contentHeight: layoutEngine.lineHeight)
        contentSizeValue = CGSize(width: width, height: layoutEngine.lineHeight)
        scheduledAnimationTime = 0

        let layout = layoutEngine.layout(text: text, maxWidth: width, glyphStore: glyphStore)
        append(layoutItems: layout.items, animate: animate)
        layoutCursor = layout.cursor
        contentSizeValue = layout.size
        renderedText = text
        invalidateIntrinsicContentSize()
    }

    private func rerenderWithoutAnimation() {
        guard lastWidth > 0 else { return }
        fullRender(width: lastWidth, animate: false)
    }

    private func append(layoutItems: [HandwritingLayoutItem], animate: Bool) {
        let shouldAnimate = animate && !text.isEmpty
        let now = CACurrentMediaTime()
        if shouldAnimate {
            scheduledAnimationTime = max(scheduledAnimationTime, now)
        } else {
            scheduledAnimationTime = 0
        }

        for item in layoutItems {
            switch item.content {
            case .glyph(let glyph):
                appendGlyph(glyph, item: item, animate: shouldAnimate)
            case .fallback(let character):
                appendFallback(character: character, frame: item.frame, animate: shouldAnimate)
            case .space:
                appendCharacterDelayIfNeeded(animate: shouldAnimate)
            }
        }
    }

    private func appendGlyph(_ glyph: HandwritingGlyph, item: HandwritingLayoutItem, animate: Bool) {
        var glyphEndTime = scheduledAnimationTime

        for path in glyph.paths {
            let transformedPath = transformed(path: path, for: glyph, item: item)
            let shapeLayer = CAShapeLayer()
            shapeLayer.path = transformedPath
            shapeLayer.fillColor = UIColor.clear.cgColor
            shapeLayer.strokeColor = textColor.cgColor
            shapeLayer.lineWidth = max(1.2, glyph.strokeWidth * item.scale)
            shapeLayer.lineCap = .round
            shapeLayer.lineJoin = .round
            shapeLayer.strokeEnd = 1
            layer.addSublayer(shapeLayer)

            guard animate else { continue }

            let duration = strokeDuration(for: transformedPath.estimatedLength)
            shapeLayer.actions = ["strokeEnd": NSNull()]
            shapeLayer.strokeEnd = 0

            let animation = CABasicAnimation(keyPath: "strokeEnd")
            animation.fromValue = 0
            animation.toValue = 1
            animation.duration = duration
            animation.beginTime = layer.convertTime(glyphEndTime, from: nil)
            animation.fillMode = .both
            animation.isRemovedOnCompletion = false
            shapeLayer.add(animation, forKey: "strokeEnd")
            shapeLayer.strokeEnd = 1

            glyphEndTime += duration
        }

        if animate {
            scheduledAnimationTime = glyphEndTime
        }

        appendCharacterDelayIfNeeded(animate: animate)
    }

    private func appendFallback(character: Character, frame: CGRect, animate: Bool) {
        let textLayer = CATextLayer()
        textLayer.contentsScale = UIScreen.main.scale
        textLayer.string = String(character)
        textLayer.foregroundColor = textColor.cgColor
        textLayer.font = UIFont.systemFont(ofSize: layoutEngine.fallbackFontSize)
        textLayer.fontSize = layoutEngine.fallbackFontSize
        textLayer.frame = frame
        textLayer.alignmentMode = .left
        textLayer.isWrapped = false
        layer.addSublayer(textLayer)

        appendCharacterDelayIfNeeded(animate: animate)
    }

    private func appendCharacterDelayIfNeeded(animate: Bool) {
        guard animate else { return }
        scheduledAnimationTime += characterDelay
    }

    private func transformed(path: CGPath, for glyph: HandwritingGlyph, item: HandwritingLayoutItem) -> CGPath {
        var transform = CGAffineTransform.identity
        transform = transform.translatedBy(x: item.frame.minX, y: item.frame.minY)
        transform = transform.scaledBy(x: item.scale, y: item.scale)
        transform = transform.translatedBy(x: -glyph.viewBox.minX, y: -glyph.viewBox.minY)
        return path.copy(using: &transform) ?? path
    }

    private func strokeDuration(for length: CGFloat) -> CFTimeInterval {
        let rawDuration = length / max(pointsPerSecond, 1)
        return min(Constants.maximumStrokeDuration, max(Constants.minimumStrokeDuration, rawDuration))
    }
}
