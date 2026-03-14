# Assistant handwriting SVG plan

## Goal
Render the AI's response with the same handwritten draw-on effect used in `~/handwritingcapture`, using the SVG glyph files from that directory as the source of truth.

## Technique review: what `~/handwritingcapture` is doing

The effect in `handwriting-animation.html` is straightforward and solid:

1. **Each character maps to a local SVG file**
   - Example: `A -> A.svg`, `a -> a (1).svg`, punctuation -> `uXX.svg`.
   - The mapping is explicit and supports uppercase, lowercase, digits, and some punctuation.

2. **Each SVG is treated as stroke geometry, not a filled icon**
   - The files contain one or more `<path>` elements.
   - Those paths are already centerline-style handwriting strokes.
   - This is why the animation looks like writing instead of revealing an outline.

3. **The animation is path-length based**
   - For each SVG path, the demo measures `getTotalLength()`.
   - It sets `stroke-dasharray` and `stroke-dashoffset` to that length.
   - Then it animates `stroke-dashoffset` from full length to `0`.
   - Result: each path appears to be drawn progressively.

4. **Letters are laid out manually**
   - The demo uses the SVG's `width`/`height` and a shared baseline.
   - It advances a cursor horizontally for each glyph.
   - Spaces and unsupported characters are handled explicitly.

5. **Stroke order is preserved by SVG path order**
   - Multi-stroke letters like `A` render path 1, then path 2.
   - This is important for a convincing handwriting effect.

## Why this is the right approach for Prism

This is a better fit than generating `PKStroke`s in real time:

- `PKStroke` is great for user input, but not ideal for deterministic text layout and animation.
- The SVGs already contain the exact handwriting shape and stroke order we want.
- The app's AI response is text-first, so a **glyph pipeline** is simpler than simulating real drawing physics.
- We can keep the existing conversation model mostly intact and only change assistant rendering.

## Recommended implementation approach

Use a **native iOS vector renderer** driven by the SVG glyph assets.

### Core idea
Build a new assistant response renderer that:
- maps streamed text to SVG glyph files
- parses their `path d` values
- converts them into `CGPath`
- displays them with `CAShapeLayer`
- animates each path by changing `strokeEnd` or `strokeDashOffset`

This mirrors the web demo closely, but with native Apple APIs.

## Proposed architecture

### 1. Bundle the SVG glyphs into Prism
Create an app resource folder, for example:

- `Resources/HandwritingGlyphs/`

Copy in the SVG files from `~/handwritingcapture`.

Also add a manifest file such as:
- `Resources/HandwritingGlyphs/glyph-map.json`

The manifest should contain:
- character -> filename
- width
- height
- viewBox
- optional fallback rules

Note: width/height can also be parsed from each SVG at runtime, but a manifest makes startup cheaper and behavior more predictable.

### 2. Add a glyph-loading layer
Create a service, e.g.:
- `Services/HandwritingGlyphStore.swift`

Responsibilities:
- resolve a character to a bundled SVG file
- parse the SVG file
- extract:
  - `viewBox`
  - `width`
  - `height`
  - ordered list of path `d` strings
- cache parsed glyphs in memory

Suggested model:

```swift
struct HandwritingGlyph {
    let character: Character
    let filename: String
    let size: CGSize
    let viewBox: CGRect
    let paths: [String]
}
```

Because these SVGs are simple, we likely do **not** need a full SVG library initially. A lightweight XML parser is probably enough.

### 3. Add a path conversion layer
Create something like:
- `Services/SVGPathParser.swift`
- or use a tiny dependency if needed

Responsibilities:
- convert each SVG path `d` string into a `CGPath`
- preserve multiple paths per glyph
- expose path bounds/length helpers

If implementing in-house, confirm the parser supports the commands present in these files. The sampled glyphs appear to use simple `M` and `L`, which makes this much easier.

### 4. Build a native handwriting renderer view
Create:
- `Views/HandwritingTextView.swift`

Implementation choice:
- `UIViewRepresentable` wrapping a `HandwritingTextUIView`
- inside it, use a backing `UIView` layer tree with `CAShapeLayer`s

Why this choice:
- `CAShapeLayer` animation is the closest native equivalent to the HTML stroke reveal
- easier timing control than pure SwiftUI `Path`
- better for incremental streaming updates

Responsibilities:
- receive the current assistant text
- lay out glyphs on one or more lines
- create one shape layer per stroke path
- animate newly added paths only
- support instant rendering when Reduce Motion is enabled

### 5. Layout glyphs like the demo
Use a simple custom layout engine.

Each glyph needs:
- advance width (start with SVG width)
- baseline alignment
- inter-glyph gap
- line wrapping rules for long responses

Plan:
- set a shared baseline per line
- place each glyph at `cursorX`
- advance by `glyph.width + gap`
- for spaces, advance by a fixed width
- when the row exceeds available width, wrap to the next line

This should be implemented in a dedicated helper, e.g.:
- `Services/HandwritingLayoutEngine.swift`

### 6. Animate by stroke sequence
For each glyph:
- preserve SVG path order
- compute a duration per path based on path length
- append animations sequentially
- add a small delay between letters

Native equivalents:
- web `stroke-dashoffset` -> iOS `lineDashPattern` + `lineDashPhase`, or more simply `strokeEnd`
- web `getTotalLength()` -> custom `CGPath` length helper

Recommended first version:
- animate `strokeEnd` from `0` to `1`
- duration proportional to estimated path length

### 7. Support streaming without restarting the whole animation
This is the key app-specific part.

Current app behavior:
- `Conversation.appendToLastAssistantTurn(chunk:)` keeps appending plain text
- `AssistantTurnView` just renders `Text(...)`

New behavior should be:
- `AssistantTurnView` renders `HandwritingTextView`
- the renderer tracks how many characters/strokes are already committed
- when new streamed text arrives, only the new glyphs are appended and animated
- existing glyph layers remain untouched

This avoids a bad UX where the full response redraws from the beginning on every chunk.

### 8. Add fallback behavior for unsupported characters
Not every response character will exist in the SVG set.

Recommended fallback policy:
1. exact char match
2. uppercase/lowercase fallback
3. if still unsupported:
   - render a standard `Text` fallback inline for that character, or
   - skip it visibly but keep spacing, or
   - replace with a placeholder glyph

Best UX for v1:
- keep a typed fallback for unsupported characters rather than silently dropping them

### 9. Reduce Motion and accessibility
Match the demo's behavior.

If `UIAccessibility.isReduceMotionEnabled`:
- render the final strokes immediately
- do not animate the write-on effect

Also consider:
- expose the full assistant text for VoiceOver even if the visible rendering is custom layers
- keep text selectable elsewhere if needed, perhaps with a hidden accessibility label or copy action

## Changes needed in the current app

### Replace assistant text rendering
Current file:
- `Views/AssistantTurnView.swift`

Current behavior:
- uses plain `Text(text)`

Planned change:
- use `HandwritingTextView(text: text, isStreaming: isStreaming)`
- keep error and retry UI as-is
- optionally provide a toggle to fall back to plain text for debugging

### Keep the conversation model mostly unchanged
Current `Turn.assistant` shape is still workable:

```swift
case assistant(id: UUID = UUID(), text: String, isStreaming: Bool, errorMessage: String? = nil)
```

No schema change is strictly required for a first implementation.

Potential later enhancement:
- store rendering metadata if we need persistence of partially animated state

### Auto-scroll behavior
`ConversationView` already scrolls when turn count changes.

But handwriting animation will also change the assistant turn's visual height over time as text grows.

Plan:
- also scroll when the last assistant text length changes during streaming
- avoid overly aggressive scrolling if the user has scrolled up manually

## Implementation phases

### Phase 1 — Asset ingestion
- Copy `~/handwritingcapture` SVGs into app resources
- Create explicit glyph map
- Verify build system bundles them correctly
- Add unit tests for character -> file resolution

### Phase 2 — Parsing and models
- Implement `HandwritingGlyphStore`
- Parse simple SVG metadata and ordered paths
- Convert path strings into `CGPath`
- Add caching
- Add tests for representative glyphs: `a`, `A`, `i`, `?`, `@`

### Phase 3 — Static renderer
- Build `HandwritingTextView` with no animation first
- Render a full assistant string using the SVG assets
- Add line wrapping and baseline alignment
- Validate dark mode / colors / scale

### Phase 4 — Draw-on animation
- Add per-stroke `CAShapeLayer` animation
- Add path-length-based timing
- Add letter delay controls as constants
- Respect Reduce Motion

### Phase 5 — Streaming integration
- Swap `Text` out in `AssistantTurnView`
- Append/animate only newly received glyphs
- Handle spaces, newlines, and punctuation
- Ensure conversation scrolling still feels right

### Phase 6 — Fallbacks and polish
- Unsupported character strategy
- Copy/share assistant text support
- VoiceOver label for full response
- Performance testing on long responses

## Risks and mitigations

### Risk 1: SVG parsing complexity
Mitigation:
- these files appear intentionally simple
- start with a minimal parser for only the commands actually used
- only add a dependency if needed

### Risk 2: Streaming chunk boundaries are arbitrary
LLM chunks can split words or even Unicode sequences.

Mitigation:
- buffer incoming text by grapheme cluster, not raw bytes
- only append complete Swift `Character`s to the renderer

### Risk 3: Long responses may create many layers
Mitigation:
- flatten completed lines into a cached backing layer or image if needed
- cap animation for off-screen content
- reuse timing constants conservatively

### Risk 4: Unsupported glyph coverage
Mitigation:
- typed fallback for missing characters
- log missing characters during development to expand the glyph set

## Acceptance criteria

1. AI responses render as hand-drawn strokes using the bundled SVG glyphs.
2. Streaming text appears incrementally; existing letters do not restart animation.
3. Multi-path glyphs preserve stroke order.
4. Unsupported characters degrade gracefully.
5. Reduce Motion disables animation but still shows the handwritten style.
6. Performance remains smooth for normal response lengths.

## Recommended files to add

- `Services/HandwritingGlyphStore.swift`
- `Services/HandwritingLayoutEngine.swift`
- `Services/SVGPathParser.swift`
- `Services/CGPath+Length.swift`
- `Views/HandwritingTextView.swift`
- `Views/HandwritingTextUIView.swift`
- `Resources/HandwritingGlyphs/*`
- `Tests/HandwritingGlyphStoreTests.swift`
- `Tests/HandwritingLayoutTests.swift`

## Recommendation summary

Use the `~/handwritingcapture` technique directly:
- **local per-character SVGs**
- **manual glyph layout**
- **sequential per-path stroke animation**

In Prism, implement it natively with:
- **bundled SVG assets**
- **custom glyph loader/cache**
- **`CGPath` + `CAShapeLayer` rendering**
- **incremental streaming append logic in `AssistantTurnView`**

This is the cleanest way to reproduce the effect faithfully in the app while staying compatible with the current conversation model.
