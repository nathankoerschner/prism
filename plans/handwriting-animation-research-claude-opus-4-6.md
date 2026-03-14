# Handwriting Animation for LLM Responses — Research

## The Goal
Animate the LLM's text response so it appears to be drawn in by hand, stroke by stroke, as if an invisible pen is writing each letter in real time.

---

## Approaches Ranked (Best → Worst for Prism)

### 🏆 Approach 1: Core Text Path Extraction + SwiftUI `.trim()` Animation (RECOMMENDED)

**How it works:**
1. Convert each character of the LLM response into vector glyph paths using Core Text
2. Animate each glyph's path being "drawn" using SwiftUI's `.trim(from:to:)` modifier
3. Chain glyph animations letter-by-letter to simulate writing order

**Key APIs:**
```swift
// 1. Convert text → attributed string → Core Text line → glyph runs
let attrString = NSAttributedString(string: text, attributes: [.font: font])
let line = CTLineCreateWithAttributedString(attrString)
let runs = CTLineGetGlyphRuns(line) as! [CTRun]

// 2. Extract each glyph's vector outline
for run in runs {
    let runFont = /* extract CTFont from run attributes */
    for i in 0..<CTRunGetGlyphCount(run) {
        var glyph = CGGlyph()
        var position = CGPoint()
        CTRunGetGlyphs(run, CFRangeMake(i, 1), &glyph)
        CTRunGetPositions(run, CFRangeMake(i, 1), &position)
        
        if let letterPath = CTFontCreatePathForGlyph(runFont, glyph, nil) {
            // letterPath is a CGPath — convert to SwiftUI Path
            let swiftPath = Path(letterPath)
                .applying(CGAffineTransform(translationX: position.x, y: position.y))
        }
    }
}

// 3. Animate with .trim
Path { /* glyph path */ }
    .trim(from: 0, to: animationProgress) // animationProgress: 0→1
    .stroke(style: StrokeStyle(lineWidth: 2, lineCap: .round))
    .animation(.easeOut(duration: 0.3), value: animationProgress)
```

**Coordinate flip required** — Core Text uses bottom-left origin, SwiftUI uses top-left:
```swift
let flipped = path.applying(CGAffineTransform(scaleX: 1, y: -1))
let positioned = flipped.applying(CGAffineTransform(translationX: 0, y: boundsHeight))
```

**Pros:**
- Pure SwiftUI animation — no UIKit bridge needed for the animation layer
- Works with ANY font (use a handwriting font like Bradley Hand, Snell Roundhand, or a custom one)
- Smooth, GPU-accelerated via Metal under the hood
- Each glyph can be individually timed for natural writing cadence
- Integrates perfectly with your existing streaming architecture — animate new glyphs as chunks arrive

**Cons:**
- `.trim()` animates the *outline* (stroke) of the glyph, not a filled shape — this traces the letter's border, which looks like an outline being drawn rather than a pen writing
- Need to choose a monoline/single-stroke font for best results, OR use the mask approach (see variant below)

**⭐ Variant 1A: Stroke + Fill Reveal (Best Visual Result)**

Use the `.trim()` stroke animation as a **mask** over a filled version of the same text:

```swift
ZStack {
    // Bottom layer: filled text (the final result)
    Text(currentText)
        .font(.custom("BradleyHandITCTT-Bold", size: 20))
    
    // Top layer: white mask that gets "erased" by the animated stroke
    // As stroke animates, it reveals the filled text beneath
}
```

Or more precisely: render filled glyphs, then use a `CAShapeLayer` with animated `strokeEnd` as a mask. The stroke traces the centerline of each letter, and as it progresses, it reveals the filled letter beneath.

This gives you **filled, natural-looking handwritten letters that appear to be drawn by a pen**.

---

### Approach 2: CAShapeLayer + `strokeEnd` Animation (UIKit-based)

**How it works:**
Same Core Text path extraction, but animate using `CABasicAnimation` on a `CAShapeLayer`'s `strokeEnd` property.

```swift
let pathLayer = CAShapeLayer()
pathLayer.path = glyphPath.cgPath
pathLayer.strokeColor = UIColor.label.cgColor
pathLayer.fillColor = UIColor.clear.cgColor
pathLayer.lineWidth = 2.0
pathLayer.strokeEnd = 0

let animation = CABasicAnimation(keyPath: "strokeEnd")
animation.fromValue = 0
animation.toValue = 1
animation.duration = 0.4
pathLayer.add(animation, forKey: "strokeEnd")
```

**Pros:**
- Battle-tested, well-documented technique
- Very precise timing control
- Can use `CAAnimationGroup` to chain letter animations

**Cons:**
- Requires UIKit bridge (`UIViewRepresentable`) in your SwiftUI app
- Harder to integrate with SwiftUI's declarative animation model
- Same outline-vs-fill issue as Approach 1 (solve with masking)

---

### Approach 3: iOS 18 `TextRenderer` Protocol

**How it works:**
SwiftUI's new `TextRenderer` protocol gives you per-glyph control over rendering:

```swift
struct HandwritingRenderer: TextRenderer {
    var progress: Double // 0.0 to 1.0
    
    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        let allGlyphs = layout.flatMap { line in line.flatMap { run in run } }
        let visibleCount = Int(Double(allGlyphs.count) * progress)
        
        for (index, glyph) in allGlyphs.enumerated() {
            if index < visibleCount {
                context.draw(glyph)
            }
        }
    }
}

// Usage
Text(response)
    .font(.custom("BradleyHandITCTT-Bold", size: 20))
    .textRenderer(HandwritingRenderer(progress: animationProgress))
```

**Pros:**
- First-class SwiftUI API — cleanest integration
- Works with standard `Text` views, including all their layout features (word wrap, etc.)
- Per-glyph opacity, scale, offset animations are trivial
- Can add fade-in or scale-up per glyph for a "materializing" handwriting effect

**Cons:**
- iOS 18+ only (your target is iPadOS 17.0 — **not yet available**)
- Renders glyphs appearing one at a time, but doesn't animate the *stroke path* of each letter being drawn — more of a "typewriter reveal" than true handwriting
- Limited: you can't access the actual vector path of each glyph, just draw/skip it

---

### Approach 4: PencilKit `PKDrawing` Replay

**How it works:**
Since Prism already uses PencilKit, generate `PKStroke` objects programmatically that form letters, then replay them with timing.

**Cons:**
- No API to convert text/font → PKStrokes programmatically
- Would need a pre-recorded stroke database for every character
- Extremely complex, essentially building a handwriting synthesis engine
- **Not recommended**

---

## Recommended Implementation for Prism

### Strategy: **Approach 1A** (Core Text + mask-based fill reveal) for iPadOS 17, with a **future path to Approach 3** when you move to iPadOS 18+.

### Architecture

```
┌──────────────────────────────────────────┐
│         HandwritingTextView              │
│  (replaces current Text() in            │
│   AssistantTurnView)                     │
├──────────────────────────────────────────┤
│                                          │
│  GlyphExtractor                          │
│  - Input: String + Font                  │
│  - Output: [GlyphPath] (per-character    │
│    vector paths with positions)          │
│  - Uses: Core Text                       │
│                                          │
│  HandwritingAnimator                     │
│  - Manages timing of glyph reveals      │
│  - Syncs with LLM streaming chunks      │
│  - Controls per-glyph animation progress │
│                                          │
│  GlyphStrokeView (per glyph)            │
│  - Renders: filled glyph masked by      │
│    animated stroke path                  │
│  - SwiftUI Shape + .trim() animation    │
│                                          │
└──────────────────────────────────────────┘
```

### Font Choice

Use a **monoline handwriting font** for best stroke animation results:
- **Built-in:** "Bradley Hand", "Snell Roundhand", "Noteworthy"
- **Free options:** "Caveat", "Patrick Hand", "Kalam" (Google Fonts, bundled in app)
- **Key criterion:** Even stroke width throughout letters → cleaner `.trim()` animation

### Streaming Integration

```swift
// As LLM chunks arrive:
func onChunkReceived(_ chunk: String) {
    // 1. Append to full text
    fullText += chunk
    
    // 2. Extract glyph paths for new characters only
    let newGlyphs = GlyphExtractor.extract(chunk, font: handwritingFont, 
                                            startingX: currentXOffset)
    glyphQueue.append(contentsOf: newGlyphs)
    
    // 3. Animation timer draws them at a natural pace
    // (faster than streaming, so it catches up; 
    //  slower than instant, so it looks handwritten)
}
```

### Timing Model

- **Per-glyph stroke duration:** 80–150ms (varies by glyph complexity)
- **Inter-glyph gap:** 20–40ms
- **Word gap:** 60–100ms  
- **Add slight randomness** (±15%) to avoid mechanical feel
- **Queue-based:** if LLM streams faster than animation, glyphs queue up and play at natural speed; animation continues after streaming ends

### Line Wrapping

Core Text handles single-line layout. For multi-line, use `CTFramesetter`:
```swift
let frameSetter = CTFramesetterCreateWithAttributedString(attrString)
let framePath = CGPath(rect: CGRect(x: 0, y: 0, width: maxWidth, height: .greatestFiniteMagnitude), transform: nil)
let frame = CTFramesetterCreateFrame(frameSetter, CFRange(), framePath, nil)
let lines = CTFrameGetLines(frame) as! [CTLine]
// Extract glyph paths per line with proper Y offsets
```

---

## Key Gotchas

1. **Coordinate systems:** Core Text = bottom-left origin, SwiftUI = top-left. Always flip Y.
2. **Glyph outlines vs. centerlines:** `CTFontCreatePathForGlyph` returns the *outline* of a letter (the filled shape boundary). For stroke animation, you need to either:
   - Use the outline as a mask (Approach 1A) ✅
   - Compute a skeleton/centerline (complex, not worth it)
3. **Performance:** Extracting paths for 500+ characters on every frame is expensive. Cache `GlyphPath` objects and only extract for new chunks.
4. **Streaming race condition:** LLM chunks arrive at variable speed. The animation queue must decouple arrival rate from display rate.
5. **Scrolling:** As handwriting animates, auto-scroll must keep pace — tie scroll updates to the animation timer, not chunk arrival.

---

## Files to Create/Modify

| File | Purpose |
|------|---------|
| `Services/GlyphExtractor.swift` | NEW — Core Text path extraction |
| `Views/HandwritingTextView.swift` | NEW — Animated handwriting SwiftUI view |
| `Views/GlyphStrokeView.swift` | NEW — Single glyph animation with mask |
| `Views/AssistantTurnView.swift` | MODIFY — Replace `Text()` with `HandwritingTextView` |
| `Models/Turn.swift` | MODIFY — Add animation state tracking |

---

## Summary

**Use Core Text to convert each character to a vector path, then animate the stroke drawing using SwiftUI's `.trim()` modifier with a mask over the filled glyph.** This gives a natural handwriting appearance where each letter appears to be drawn by an invisible pen. Chain glyph animations with slight timing variations for realism. Sync with the LLM streaming pipeline using a queue-based animation scheduler.
