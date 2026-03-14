# Handwriting Stroke Animation for LLM Responses — Deep Research

## The Requirement
Animate the LLM's text response so each letter appears to be **drawn stroke-by-stroke** by an invisible pen. The penstroke itself must be animated — not a typewriter reveal, not a fade-in, but a visible pen tip tracing each letter into existence.

---

## The Core Problem: Outline Fonts vs. Stroke Paths

Every approach to this problem hits the same fundamental issue:

**Fonts are outlines, not strokes.** `CTFontCreatePathForGlyph` returns the *boundary* of a filled glyph — a closed shape, not the pen path that would create it. Animating `strokeEnd` on this outline traces the letter's *border*, which looks like tracing around a cookie cutter, not writing.

To animate a genuine penstroke, you need the **centerline** — the path a pen would follow to write the letter. There are exactly four ways to get it:

1. **Use a single-stroke / monoline font** (glyphs ARE the centerline)
2. **Pre-record stroke paths** per character (handwriting database)
3. **Compute a medial axis / skeleton** from the outline (algorithmic)
4. **Use PencilKit stroke data** from a pre-drawn alphabet (Apple's own approach)

---

## Approaches Ranked for Prism

### 🏆 Approach 1: PencilKit Stroke Replay (RECOMMENDED)

**This is the approach Apple themselves use in their WWDC 2020 sample code** for a handwriting practice app. It is the most natural fit for Prism because the app already uses PencilKit.

#### How It Works

1. **Pre-record a handwriting alphabet**: Write each letter (a-z, A-Z, 0-9, punctuation) by hand using Apple Pencil on a `PKCanvasView`. Save the `PKDrawing` data for each character.
2. **Each `PKStroke` contains full parametric data**: location, timeOffset, size, opacity, force, azimuth, altitude at every sample point. This IS the pen path with real timing data.
3. **To render LLM text**: Map each character to its pre-recorded `PKDrawing`, position them sequentially, and animate by progressively building up strokes.

#### Stroke Animation Technique

From the WWDC 2020 talk "Inspect, Modify, and Construct PencilKit Drawings" and the associated sample code:

```swift
// PKStrokePath is a uniform cubic B-spline of PKStrokePoints
// You can interpolate along it parametrically

let stroke: PKStroke = // from pre-recorded alphabet
let path = stroke.path

// The path has a parametricValue range from 0 to path.count - 1
// You can get interpolated points at any parametric value:
let point = path.interpolatedPoint(at: parametricValue)

// Animation: use a CAShapeLayer tracing the stroke path
// Build a CGPath by sampling interpolated points over time
func buildPartialPath(stroke: PKStroke, upToParameter t: CGFloat) -> CGPath {
    let path = CGMutablePath()
    let step: CGFloat = 0.1
    var param: CGFloat = 0
    
    let firstPoint = stroke.path.interpolatedPoint(at: 0)
    path.move(to: firstPoint.location)
    
    while param < t {
        param += step
        let pt = stroke.path.interpolatedPoint(at: min(param, t))
        path.addLine(to: pt.location)
    }
    return path
}
```

#### Progressive Reveal via CADisplayLink

```swift
class StrokeAnimator {
    var displayLink: CADisplayLink?
    var currentStrokeIndex = 0
    var currentParameter: CGFloat = 0
    var strokes: [PKStroke] = []
    var shapeLayer = CAShapeLayer()
    
    func startAnimation() {
        displayLink = CADisplayLink(target: self, selector: #selector(tick))
        displayLink?.add(to: .main, forMode: .common)
    }
    
    @objc func tick(_ link: CADisplayLink) {
        let speed: CGFloat = 3.0 // parametric units per second
        currentParameter += CGFloat(link.duration) * speed
        
        let stroke = strokes[currentStrokeIndex]
        let maxParam = CGFloat(stroke.path.count - 1)
        
        if currentParameter >= maxParam {
            // Move to next stroke
            currentParameter = 0
            currentStrokeIndex += 1
            if currentStrokeIndex >= strokes.count {
                displayLink?.invalidate()
                return
            }
        }
        
        // Update the rendered path
        updateRendering()
    }
}
```

#### Rendering Options

**Option A — CAShapeLayer overlay (Apple's approach from WWDC sample)**:
- Use a `CAShapeLayer` that traces along the stroke path
- Set `lineWidth` to match the stroke's size at each point
- Animate by updating the layer's `path` property each frame via `CADisplayLink`
- The shape layer acts as a "pen tip" drawing on screen

**Option B — Progressive PKDrawing construction**:
- Build up the `PKDrawing` incrementally by adding partial strokes
- Create a new `PKStroke` from a subset of the original stroke points
- Set `canvasView.drawing` each frame
- Slower but produces authentic PencilKit rendering (with ink texture)

**Option C — Render to image incrementally**:
- Each frame, render the PKDrawing-so-far to a `UIImage`
- Display in a `UIImageView` (avoids PKCanvasView overhead for non-interactive display)
- Use `PKDrawing.image(from:scale:)` 

#### Why This Is Best for Prism

| Factor | PencilKit Replay | Core Text + trim() | TextRenderer |
|--------|-----------------|--------------------|----|
| **Real pen strokes** | ✅ Actual handwriting data | ❌ Traces outline border | ❌ No path access |
| **Stroke animation** | ✅ Parametric interpolation | ⚠️ Outline only, needs mask hack | ❌ Glyph appear/disappear only |
| **Matches app aesthetic** | ✅ Same PencilKit look as user input | ❌ Different rendering engine | ❌ Standard text rendering |
| **Natural timing** | ✅ Real timeOffset data from recording | ⚠️ Synthetic timing | ⚠️ Synthetic timing |
| **Variable stroke width** | ✅ Force/azimuth data preserved | ❌ Uniform lineWidth | N/A |
| **iPadOS 17 support** | ✅ | ✅ | ❌ (iOS 18+) |
| **Effort** | Medium (record alphabet once) | Medium (complex masking) | Low (but wrong effect) |

---

### Approach 2: Core Text Path Extraction + Animated Mask Reveal

This is the best **fallback** if PencilKit replay proves too complex, or if you want to support arbitrary fonts.

#### How It Works

1. Convert text → glyph outlines via Core Text
2. Create a **centerline pen-path** for each glyph (manually or algorithmically)
3. Animate the pen-path using `CAShapeLayer.strokeEnd`
4. Use the animated pen-path as a **mask** to progressively reveal the filled glyph beneath

#### Step 1: Extract Glyph Outlines

```swift
func extractGlyphPaths(text: String, font: UIFont) -> [(path: CGPath, position: CGPoint)] {
    let attrString = NSAttributedString(string: text, attributes: [.font: font])
    let line = CTLineCreateWithAttributedString(attrString)
    let runs = CTLineGetGlyphRuns(line) as! [CTRun]
    
    var results: [(CGPath, CGPoint)] = []
    
    for run in runs {
        let attrs = CTRunGetAttributes(run) as! [String: Any]
        let ctFont = attrs[kCTFontAttributeName as String] as! CTFont
        
        for i in 0..<CTRunGetGlyphCount(run) {
            var glyph = CGGlyph()
            var position = CGPoint()
            CTRunGetGlyphs(run, CFRangeMake(i, 1), &glyph)
            CTRunGetPositions(run, CFRangeMake(i, 1), &position)
            
            if let glyphPath = CTFontCreatePathForGlyph(ctFont, glyph, nil) {
                // Flip Y axis (Core Text = bottom-left origin)
                var transform = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, 
                                                   tx: position.x, ty: position.y)
                if let flipped = glyphPath.copy(using: &transform) {
                    results.append((flipped, position))
                }
            }
        }
    }
    return results
}
```

#### Step 2: The Mask Trick (Critical for Realistic Look)

The outline from `CTFontCreatePathForGlyph` is the *boundary* of the letter. To animate it looking like handwriting:

```swift
// Layer stack:
// 1. Bottom: CAShapeLayer with filled glyph (the final letter)
// 2. Top: CAShapeLayer with centerline path, used as MASK

let filledLayer = CAShapeLayer()
filledLayer.path = glyphPath
filledLayer.fillColor = UIColor.label.cgColor

let maskLayer = CAShapeLayer()
maskLayer.path = centerlinePath  // The pen path through the middle of the letter
maskLayer.strokeColor = UIColor.white.cgColor
maskLayer.fillColor = UIColor.clear.cgColor
maskLayer.lineWidth = letterWidth * 1.5  // Wide enough to reveal the filled glyph
maskLayer.lineCap = .round
maskLayer.strokeEnd = 0

filledLayer.mask = maskLayer

// Animate the mask's strokeEnd
let anim = CABasicAnimation(keyPath: "strokeEnd")
anim.fromValue = 0
anim.toValue = 1
anim.duration = 0.3
maskLayer.add(anim, forKey: "reveal")
maskLayer.strokeEnd = 1
```

#### The Centerline Problem

This is the hardest part. Options for getting centerlines:

**A. Manual definition** — Define pen paths for each character (a-z, A-Z, 0-9, common punctuation). ~80 characters × a few minutes each = a few hours of work. Store as arrays of CGPoints.

**B. Use a monoline/single-stroke font** — Fonts where glyphs ARE single strokes:
  - Hershey fonts (open source, vector data available)
  - Single Line Fonts™ (commercial)
  - Custom: trace your own in a font editor

**C. Algorithmic skeletonization** — Compute the medial axis of the glyph outline. Complex but automated:
  - Voronoi diagram of outline → prune to skeleton
  - Not available in any iOS framework
  - Would need a third-party library or custom implementation

**Recommendation**: Option A (manual) or Option B (monoline font). Option C is a research project.

---

### Approach 3: SwiftUI `.trim()` on Shape Path

#### How It Works

```swift
struct GlyphShape: Shape {
    let glyphPath: CGPath
    
    func path(in rect: CGRect) -> Path {
        Path(glyphPath)
    }
}

// In view:
GlyphShape(glyphPath: extractedPath)
    .trim(from: 0, to: animationProgress)
    .stroke(style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
    .animation(.easeOut(duration: 0.3), value: animationProgress)
```

#### Why This Doesn't Satisfy the Requirement

`.trim()` on an outline font traces the **boundary** of the letter. For the letter "O", it draws a circle (the outer edge), then another circle (the inner edge). It does NOT look like someone writing an "O" — it looks like someone tracing around the outline of an "O" with a very thin pen.

**This is fundamentally the wrong visual effect for handwriting animation.**

It can be rescued with the mask technique from Approach 2, but at that point you're doing Approach 2 with extra SwiftUI overhead.

---

### Approach 4: iOS 18 TextRenderer Protocol

Available on iPadOS 18+. Provides per-glyph rendering control.

```swift
struct HandwritingRenderer: TextRenderer {
    var progress: Double // 0→1, animatable
    
    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }
    
    func draw(layout: Text.Layout, in ctx: inout GraphicsContext) {
        let allGlyphs = layout.flatMap { line in line.flatMap { run in run } }
        let visibleCount = Int(Double(allGlyphs.count) * progress)
        
        for (index, glyph) in allGlyphs.enumerated() {
            guard index < visibleCount else { break }
            
            // Could add per-glyph effects: opacity fade, slight offset
            var glyphCtx = ctx
            if index == visibleCount - 1 {
                // Fade in the most recent glyph
                let glyphProgress = (progress * Double(allGlyphs.count)) - Double(index)
                glyphCtx.opacity = glyphProgress
            }
            glyphCtx.draw(glyph, options: .disablesSubpixelQuantization)
        }
    }
}
```

#### Verdict
- ❌ **Does NOT animate pen strokes** — glyphs appear/fade in, they don't get drawn
- ❌ Requires iPadOS 18+ (Prism targets 17)
- ✅ Cleanest SwiftUI integration
- ✅ Great for a "typewriter" effect, but that's not what we want

---

## Recommended Implementation Plan

### Phase 1: Pre-Record Handwriting Alphabet

1. Create a utility screen in Prism (or a separate tool app) with a `PKCanvasView`
2. Write each character one at a time with Apple Pencil
3. Save each character's `PKDrawing` as a named asset (e.g., `letter_a.pkdrawing`)
4. Include: `a-z`, `A-Z`, `0-9`, `. , ! ? ' " - : ; ( ) / @ # & + = * newline space`
5. Store as a `[Character: PKDrawing]` dictionary, serialized to the app bundle

**Time estimate**: 1-2 hours of careful handwriting

**Pro tip**: Write in a consistent baseline/size. Each letter's drawing can be normalized later.

### Phase 2: Text → PKDrawing Composition

```swift
struct HandwritingComposer {
    let alphabet: [Character: PKDrawing]
    let letterSpacing: CGFloat = 2.0
    let lineHeight: CGFloat = 40.0
    let maxWidth: CGFloat // container width
    
    func compose(text: String) -> (drawing: PKDrawing, strokeTimings: [StrokeTiming]) {
        var allStrokes: [PKStroke] = []
        var timings: [StrokeTiming] = []
        var cursor = CGPoint.zero
        
        for char in text {
            if char == "\n" {
                cursor.x = 0
                cursor.y += lineHeight
                continue
            }
            if char == " " {
                cursor.x += 15 // space width
                continue
            }
            
            guard let letterDrawing = alphabet[char] else { continue }
            let bounds = letterDrawing.bounds
            
            // Word wrap
            if cursor.x + bounds.width > maxWidth {
                cursor.x = 0
                cursor.y += lineHeight
            }
            
            // Transform each stroke to the cursor position
            let offset = CGAffineTransform(translationX: cursor.x - bounds.minX,
                                            ty: cursor.y - bounds.minY)
            for stroke in letterDrawing.strokes {
                let transformed = stroke.applying(offset)
                let timing = StrokeTiming(
                    strokeIndex: allStrokes.count,
                    characterIndex: timings.count,
                    duration: estimateDuration(stroke: stroke)
                )
                allStrokes.append(transformed)
                timings.append(timing)
            }
            
            cursor.x += bounds.width + letterSpacing
        }
        
        return (PKDrawing(strokes: allStrokes), timings)
    }
    
    func estimateDuration(stroke: PKStroke) -> TimeInterval {
        // Use the actual time data from recording, or estimate from path length
        let lastTime = stroke.path[stroke.path.count - 1].timeOffset
        let firstTime = stroke.path[0].timeOffset
        return max(lastTime - firstTime, 0.05) // minimum 50ms per stroke
    }
}

struct StrokeTiming {
    let strokeIndex: Int
    let characterIndex: Int
    let duration: TimeInterval
}
```

### Phase 3: Animated Rendering

Two sub-approaches for the actual animation:

#### Option A: CAShapeLayer Trace + Final PKDrawing Swap (Recommended)

1. Convert each `PKStroke` to a `CGPath` by sampling its interpolated points
2. Animate a `CAShapeLayer` tracing along that path (the "pen in motion" effect)
3. Behind the animation layer, progressively render completed strokes as a `PKDrawing`
4. When all strokes for a character are done, the real PencilKit rendering is visible

```swift
class HandwritingAnimationView: UIView {
    private var completedDrawing = PKDrawing()
    private var pendingStrokes: [PKStroke] = []
    private var activeLayer: CAShapeLayer?
    private var displayLink: CADisplayLink?
    private var currentParam: CGFloat = 0
    
    func animateStrokes(_ strokes: [PKStroke]) {
        pendingStrokes = strokes
        animateNextStroke()
    }
    
    private func animateNextStroke() {
        guard !pendingStrokes.isEmpty else { return }
        let stroke = pendingStrokes.removeFirst()
        
        // Build the full CGPath for this stroke
        let cgPath = cgPathFromStroke(stroke)
        
        let layer = CAShapeLayer()
        layer.path = cgPath
        layer.strokeColor = stroke.ink.color.cgColor
        layer.fillColor = UIColor.clear.cgColor
        layer.lineWidth = stroke.path[0].size.width
        layer.lineCap = .round
        layer.lineJoin = .round
        layer.strokeEnd = 0
        self.layer.addSublayer(layer)
        activeLayer = layer
        
        // Animate strokeEnd
        let duration = estimateDuration(stroke)
        let anim = CABasicAnimation(keyPath: "strokeEnd")
        anim.fromValue = 0
        anim.toValue = 1
        anim.duration = duration
        anim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        anim.delegate = self // onComplete → add to completedDrawing, remove layer, next
        layer.strokeEnd = 1
        layer.add(anim, forKey: "draw")
    }
    
    private func cgPathFromStroke(_ stroke: PKStroke) -> CGPath {
        let path = CGMutablePath()
        let step: CGFloat = 0.5
        var t: CGFloat = 0
        let maxT = CGFloat(stroke.path.count - 1)
        
        let first = stroke.path.interpolatedPoint(at: 0)
        path.move(to: first.location)
        
        while t < maxT {
            t = min(t + step, maxT)
            let pt = stroke.path.interpolatedPoint(at: t)
            path.addLine(to: pt.location)
        }
        return path
    }
}
```

#### Option B: Progressive Image Rendering

Each frame, render a growing subset of strokes to an image:

```swift
// On each tick of CADisplayLink:
let partialDrawing = PKDrawing(strokes: Array(allStrokes[0...currentStrokeIndex]))
let image = partialDrawing.image(from: bounds, scale: UIScreen.main.scale)
imageView.image = image
```

Simpler but more CPU-intensive (re-renders all strokes each frame).

### Phase 4: Streaming Integration

```swift
class HandwritingStreamController: ObservableObject {
    @Published var currentImage: UIImage?
    
    private let composer = HandwritingComposer(alphabet: loadAlphabet())
    private let animator = HandwritingAnimationView()
    private var strokeQueue: [PKStroke] = []
    private var isAnimating = false
    
    func onLLMChunk(_ chunk: String) {
        // Compose new characters into strokes
        let (drawing, timings) = composer.compose(text: chunk)
        strokeQueue.append(contentsOf: drawing.strokes)
        
        if !isAnimating {
            drainQueue()
        }
    }
    
    private func drainQueue() {
        guard !strokeQueue.isEmpty else {
            isAnimating = false
            return
        }
        isAnimating = true
        let nextStroke = strokeQueue.removeFirst()
        animator.animateStroke(nextStroke) { [weak self] in
            self?.drainQueue()
        }
    }
}
```

**Key timing design**: The animation queue decouples LLM streaming speed from handwriting speed. If the LLM streams faster than writing speed, strokes queue up and play at natural pace. The animation continues after streaming ends.

### Phase 5: Polish

- **Variable speed**: Use actual `timeOffset` data from recordings for natural rhythm
- **Pen-lift gaps**: Add 30-50ms pause between strokes (pen lifting between letters)
- **Word gaps**: Add 60-100ms pause at space characters
- **Slight jitter**: Add ±1pt random offset to character positions for organic feel
- **Pen tip indicator**: Optional: draw a small dot/circle at the current writing position
- **Ink texture**: Use PencilKit's native rendering for completed strokes (realistic ink)
- **Auto-scroll**: Scroll the view as new lines are written

---

## Alternative: Hybrid Approach (Fastest to Ship)

If pre-recording an alphabet feels like too much effort, combine approaches:

1. **Use a handwriting font** (e.g., "Bradley Hand", "Noteworthy", "Caveat")
2. **Extract glyph outlines** via Core Text
3. **Approximate centerlines** by scaling down the outline path and using it as a thick-stroked mask
4. **Animate the mask** with `strokeEnd` to reveal the filled glyph

This won't be perfect — the stroke order won't match how a human writes — but it's 80% of the effect for 20% of the effort.

```swift
// Quick and dirty centerline approximation:
// Use the glyph outline itself as the mask path, but with a very thick stroke
let maskLayer = CAShapeLayer()
maskLayer.path = glyphOutline
maskLayer.strokeColor = UIColor.white.cgColor
maskLayer.fillColor = UIColor.clear.cgColor
maskLayer.lineWidth = fontSize * 0.8  // thick enough to cover the filled area
maskLayer.lineCap = .round
maskLayer.strokeEnd = 0

filledGlyphLayer.mask = maskLayer

// Animate
let anim = CABasicAnimation(keyPath: "strokeEnd")
anim.fromValue = 0
anim.toValue = 1
anim.duration = 0.25
maskLayer.add(anim, forKey: "write")
```

**Gotcha**: The outline traces the *boundary*, so the animation will follow the letter's edge rather than its centerline. For monoline fonts where the outline IS close to the centerline, this looks good. For thick/serif fonts, it looks wrong.

---

## File Structure for Implementation

```
Prism/
├── Resources/
│   └── HandwritingAlphabet.pkdrawing     # Pre-recorded alphabet
├── Services/
│   ├── HandwritingComposer.swift         # Text → positioned PKStrokes
│   └── GlyphExtractor.swift              # Core Text fallback
├── Views/
│   ├── HandwritingAnimationView.swift    # UIView with CAShapeLayer animation
│   ├── HandwritingTextView.swift         # SwiftUI wrapper
│   └── AssistantTurnView.swift           # Modified to use HandwritingTextView
├── Models/
│   └── StrokeTiming.swift                # Animation timing model
```

---

## Summary & Recommendation

| Approach | Stroke Animation? | Visual Quality | Effort | Fits Prism? |
|----------|-------------------|---------------|--------|------------|
| **PencilKit Replay** | ✅ Real strokes | ⭐⭐⭐⭐⭐ | Medium | ✅ Perfect |
| Core Text + Mask | ⚠️ Approximated | ⭐⭐⭐ | Medium | ✅ Good fallback |
| SwiftUI `.trim()` | ❌ Outline trace | ⭐⭐ | Low | ❌ Wrong effect |
| TextRenderer | ❌ No stroke anim | ⭐⭐ | Low | ❌ Wrong effect + iOS 18 |

**The best approach is PencilKit Stroke Replay.** It produces genuine handwriting animation with real pen dynamics (pressure, tilt, speed), perfectly matches Prism's existing PencilKit-based aesthetic, and Apple has demonstrated exactly this technique in their WWDC 2020 sample code. The main upfront cost is recording the handwriting alphabet once.

---

## Key References

- **WWDC 2020 — "Inspect, Modify, and Construct PencilKit Drawings"**: https://developer.apple.com/videos/play/wwdc2020/10148/ — Apple's own handwriting animation demo
- **Apple Sample Code — PencilKit Drawing**: https://developer.apple.com/documentation/PencilKit/inspecting-modifying-and-constructing-pencilkit-drawings
- **PKStrokePath interpolation**: `interpolatedPoint(at:)` for parametric stroke sampling
- **CAShapeLayer strokeEnd animation**: https://www.hackingwithswift.com/example-code/calayer/how-to-make-a-shape-draw-itself-using-strokeend
- **Core Text glyph paths**: `CTFontCreatePathForGlyph` — https://developer.apple.com/documentation/coretext/1510921-ctfontcreatepathforglyph
- **Stack Overflow — Human-written stroke animation**: https://stackoverflow.com/questions/29365732/how-to-animate-a-human-written-stroke-using-swift-ios
- **SwiftUI TextRenderer (iOS 18)**: https://fatbobman.com/en/posts/creating-stunning-dynamic-text-effects-with-textrender/
- **Handwriting animation in SwiftUI (Core Text + trim)**: https://justdoswift.substack.com/p/how-to-animate-handwriting-in-swiftui
