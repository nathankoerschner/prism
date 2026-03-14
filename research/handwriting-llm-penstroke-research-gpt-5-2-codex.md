# Handwriting animation plan: Swift app

## Chosen approach
- Platform: Swift app.
- Rendering model: **single-line / stroke geometry**, not filled outlines.
- Animation model: animate vector paths directly with Core Animation.

## Swift-native equivalents
- `opentype.js` / SVG glyph extraction → `CoreText` glyph shaping + `CTFontCreatePathForGlyph`
- SVG path data → `CGPath`
- CSS `stroke-dasharray` / `stroke-dashoffset` → `CAShapeLayer.strokeStart` / `strokeEnd`
- SVG `getTotalLength()` → custom `CGPath` length utility or a small path-length library
- SVG grouping / DOM metadata → Swift structs describing letters and strokes

## Core technical constraint
This plan only works directly if the app has access to **stroke paths**.

Important distinction:
- Standard TTF/OTF fonts are usually **outline fonts**.
- Outline fonts produce closed filled contours.
- Animating `strokeEnd` on an outline glyph draws the glyph boundary, not a handwriting stroke.
- A handwriting effect requires either:
  1. a real single-line/stroke font that yields centerline-style paths, or
  2. prebuilt stroke-path data per glyph.

## Recommended Swift pipeline

### Option A: Native font pipeline via CoreText
Use this if the chosen font can be loaded in the app and its glyph paths are suitable for stroke animation.

### 1. Shape text into glyph runs
- Build an `NSAttributedString` with the target font.
- Create a `CTLine` from the attributed string.
- Read glyph runs with `CTLineGetGlyphRuns`.
- For each `CTRun`:
  - get the run font from attributes
  - get glyph ids with `CTRunGetGlyphs`
  - get glyph positions with `CTRunGetPositions`

### 2. Convert each glyph to a path
- For each glyph, call `CTFontCreatePathForGlyph`.
- Translate the returned path to the glyph position using `CGAffineTransform(translationX:y:)`.
- Store one `CGPath` per letter or split into multiple stroke paths if the source data provides them.

### 3. Normalize coordinates for display
- CoreText and UIKit/SwiftUI may use different coordinate conventions.
- Apply transforms as needed for:
  - baseline alignment
  - y-axis flip
  - scaling into the target rect
  - line positioning

### 4. Render with `CAShapeLayer`
- Create one `CAShapeLayer` per animated stroke or per letter.
- Configure:
  - `path`
  - `fillColor = nil` or `.clear`
  - `strokeColor`
  - `lineWidth`
  - `lineCap = .round`
  - `lineJoin = .round`
  - `strokeStart = 0`
  - `strokeEnd = 0`

### 5. Animate drawing
- Animate `strokeEnd` from `0` to `1` using `CABasicAnimation`.
- For sequential writing:
  - compute duration from path length
  - apply cumulative `beginTime`
  - animate strokes in the intended order

Example animation setup:
```swift
let animation = CABasicAnimation(keyPath: "strokeEnd")
animation.fromValue = 0
animation.toValue = 1
animation.duration = duration
animation.beginTime = beginTime
animation.fillMode = .forwards
animation.isRemovedOnCompletion = false
shapeLayer.add(animation, forKey: "write")
```

### 6. Optional pen-tip animation
- Add a separate pen layer.
- Move it along the same path using `CAKeyframeAnimation` on `position`.
- Use the same timing as the stroke animation.

## Risk in Option A
Many so-called single-line fonts are distributed for SVG/plotter workflows rather than native Apple text rendering.

That means:
- the font may not behave as a normal installable font
- `CTFontCreatePathForGlyph` may return outline geometry instead of usable centerline strokes
- multi-stroke ordering may be unavailable from the font API

Because of that, Option A must be validated early with a real candidate font.

Validation checklist:
1. Load the font in the app.
2. Extract glyph paths with `CTFontCreatePathForGlyph`.
3. Inspect whether the path is a true stroke path or just an outline contour.
4. Verify letters with multiple strokes (`i`, `j`, `t`, script capitals).
5. Confirm spacing, baseline, and Unicode coverage.

## Fallback Swift pipeline

### Option B: Precomputed stroke-path assets
Use this if native font extraction does not yield true stroke geometry.

Instead of asking CoreText to generate glyph paths at runtime:
- preprocess the selected stroke font outside the app
- export per-glyph stroke paths as SVG path data or JSON/Bezier control points
- ship those paths as assets
- do text layout in Swift using your own glyph metrics and kerning data

This is often the more reliable path for a handwriting effect in a native app.

### Asset format
Store, for each glyph:
- advance width
- optional left/right bearings
- one or more ordered stroke paths
- optional baseline metrics
- optional ligature/substitution mapping

Example conceptual model:
```swift
struct StrokeGlyph {
    let scalar: String
    let advance: CGFloat
    let strokes: [CGPath]
}
```

### Runtime pipeline for Option B
1. Convert text into characters or grapheme clusters.
2. Look up each glyph asset.
3. Place its strokes using custom layout logic.
4. Create one `CAShapeLayer` per stroke.
5. Animate each layer with `strokeEnd`.

### Advantages of Option B
- guaranteed stroke geometry
- explicit stroke order
- consistent results across iOS/macOS
- no dependence on CoreText returning the right glyph topology

### Costs of Option B
- custom text layout work
- custom kerning/spacing rules
- harder Unicode coverage
- larger asset pipeline

## Path-length timing in Swift
There is no direct native equivalent to SVG `getTotalLength()` on `CGPath`.

Use one of these:
- a small `CGPath` extension that walks path elements and approximates line / quad / cubic lengths
- a lightweight library such as `bezierpath-length`

Timing rule:
- `duration = baseDuration * (pathLength / referenceLength)`

This keeps long strokes slower than short strokes.

## Best implementation choice for the Swift app
Preferred order:
1. Test **Option A** with a real candidate stroke font.
2. If CoreText returns true stroke-like glyph paths, use:
   - `CoreText`
   - `CGPath`
   - `CAShapeLayer`
   - `CABasicAnimation`
3. If not, switch to **Option B** and ship precomputed stroke-path assets.

## Non-selected approach
- Filled calligraphy fonts with mask-based reveal are not the current plan.
- In Swift, the analogue would be filled glyph layers plus animated mask layers.
- This is more complex and only needed if variable-width calligraphy becomes a hard requirement.

## References
- Apple `CTFontCreatePathForGlyph`: https://developer.apple.com/documentation/coretext/ctfontcreatepathforglyph(_:_:_:)
- Apple `CAShapeLayer.strokeEnd`: https://developer.apple.com/documentation/quartzcore/cashapelayer/1522252-strokeend
- Ole Begemann on animating `CGPath` with `CAShapeLayer`: https://oleb.net/blog/2010/12/animating-drawing-of-cgpath-with-cashapelayer/
- Stack Overflow example using CoreText glyph paths + `CAShapeLayer`: https://stackoverflow.com/questions/34465201/animating-the-drawing-of-letters-with-cgpaths-and-cashapelayers
- `bezierpath-length` for Swift path length calculation: https://github.com/louisdh/bezierpath-length
- PocketSVG for importing SVG paths as `CGPath` if precomputed SVG assets are used: https://github.com/pocketsvg/PocketSVG
- Background on why common fonts are outline fonts, not stroke fonts: https://www.evilmadscientist.com/2019/hershey-text-v30/
