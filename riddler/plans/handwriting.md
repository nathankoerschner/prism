# Handwritten AI Response — Technical Spec

## Overview

The AI assistant responds with handwritten text rendered via PencilKit, animated stroke-by-stroke as the LLM streams tokens. The user's PencilKit canvas input and the AI's generated handwriting create a fully handwritten conversation experience.

---

## Architecture

### Stroke Generation Pipeline

```
LLM token stream
    → Text accumulation + token buffer
    → Per-character lookup in pre-built stroke atlas (JSON)
    → Apply layout (position, line wrapping to device width)
    → Apply natural variation (subtle jitter on size, baseline, rotation, pressure)
    → Convert to PKStrokePoints (Catmull-Rom smoothing, velocity-based pressure)
    → Append PKStrokes to PKCanvasView
    → Animate stroke-by-stroke at ~10-15 words/sec
```

### Glyph Skeleton Extraction (Atlas Build)

- **Source font**: Bradley Hand (system font)
- **Algorithm**: Voronoi-based medial axis extraction
  - Extract glyph outlines via CoreText (`CTFontCreatePathForGlyph`)
  - Compute Voronoi diagram of outline sample points
  - Extract medial axis (skeleton) from Voronoi edges interior to the glyph
  - This produces accurate centerline paths suitable for single-stroke rendering
- **Smoothing**: Catmull-Rom spline interpolation on raw skeleton polylines
  - Passes through all skeleton points
  - C1 continuous — natural for handwriting curves
  - Straightforward conversion to PKStrokePoint sequences
- **Coverage**: ASCII printable characters only (~95 glyphs)
- **Output**: JSON atlas file, checked into the repo
- **Build process**: One-time generation via standalone tool. Regenerate manually only if font or algorithm changes

### Atlas Format (JSON)

```json
{
  "font": "Bradley Hand",
  "version": 1,
  "glyphs": {
    "A": {
      "advance": 14.5,
      "strokes": [
        {
          "points": [
            { "x": 0.0, "y": 20.0, "pressure": 0.5 },
            { "x": 7.0, "y": 0.0, "pressure": 0.7 },
            { "x": 14.0, "y": 20.0, "pressure": 0.5 }
          ]
        },
        {
          "points": [
            { "x": 3.5, "y": 10.0, "pressure": 0.4 },
            { "x": 10.5, "y": 10.0, "pressure": 0.4 }
          ]
        }
      ]
    }
  }
}
```

Each glyph stores:
- `advance`: horizontal advance width (for positioning the next character)
- `strokes`: array of stroke paths, each an ordered array of `{x, y, pressure}` points in glyph-local coordinates

---

## Text Layout Engine

### Line Wrapping
- Wrap at current view width minus margins (responsive to device width)
- Use CoreText-style word boundary detection to determine break points
- On device rotation or Split View resize: **discard and re-generate** the PKDrawing from stored text with new line wrapping

### Character Placement
- **Isolated glyphs** — no connecting strokes between letters. Bradley Hand is a disconnected script, so this matches the font's character
- Position each glyph using the atlas `advance` value plus inter-character spacing
- Word spacing: ~1.5x character advance
- Line height: ~1.4x glyph body height

### Natural Variation (Applied at Render Time)
Subtle (2-5%) random perturbations per character:
- **Size**: ±2% scale jitter
- **Baseline**: ±1pt vertical offset
- **Rotation**: ±1° slant variation
- **Pressure**: ±5% on base pressure values

Variation is **non-deterministic** — fresh random values on each conversation load. Acceptable since text is always legible and the variation is subtle.

---

## Pressure Simulation

**Velocity-based**: pressure inversely proportional to stroke velocity along the path.
- Slow segments → heavier pressure → thicker strokes
- Fast segments → lighter pressure → thinner strokes
- Mimics natural writing physics where pen lingers on direction changes and lifts through straight runs
- Applied as a multiplier on the atlas's base pressure values

---

## Streaming & Animation

### Token Buffering
- As LLM tokens arrive via `AsyncThrowingStream`, accumulate into a text buffer
- A separate animation loop consumes from the buffer at a **constant rate of ~10-15 words/sec**
- Animation is decoupled from network speed

### Buffer Management
- **Queue and catch up**: if the stream finishes before the animation, the writing animation continues at the same speed until the buffer is exhausted
- No speed-up or skip behavior — consistent writing pace throughout

### Animation Mechanics
- Each character's strokes are added to the PKCanvasView sequentially
- Stroke points are appended progressively to simulate the pen moving
- Inter-character delay calculated from target words/sec rate
- The canvas auto-scrolls to keep the writing position visible

### Skip Animation
- **Tap to complete**: tapping the canvas instantly renders all buffered and remaining text without animation
- After skip, behaves identically to a completed response

---

## Rendering

### Display
- **PKCanvasView** in read-only mode (`isUserInteractionEnabled = false`, except for tap-to-complete gesture)
- Guarantees visual consistency with the user's PencilKit canvas
- Trust PencilKit to handle stroke counts for long responses (PK is optimized for thousands of strokes)

### Ink Color
- **Matches system appearance**: black in light mode, white in dark mode
- Uses `PKInkingTool(.pen, color: .label, width: <from atlas>)`

### Canvas Sizing
- **Auto-expanding**: canvas height grows as more lines are written
- Embedded in the conversation's ScrollView, just like current AssistantTurnView
- No internal scrolling — the conversation scroll handles overflow

### Turn Differentiation
- None required. The AI's Bradley Hand handwriting style is visually distinct from the user's natural handwriting. Users can tell whose writing is whose by the style alone.

---

## Persistence & Reload

### Storage
- **Text only**: assistant turns continue to store just the `text: String` (no PKDrawing data)
- Keeps conversation.json small and avoids PKDrawing serialization overhead

### Conversation Load
- On load, re-run the text → stroke pipeline for each assistant turn
- Render **without animation** (instant full render)
- Natural variation is re-randomized each load (non-deterministic)

---

## Non-ASCII / Special Content Handling

- Characters not in the ASCII stroke atlas (code blocks, URLs, accented characters, special symbols) **fall back to typed text rendered inline**
- Implementation: detect runs of non-atlas characters, render them as a SwiftUI `Text` view (monospace for code, system font otherwise) embedded between handwriting segments
- The transition between handwriting and typed text should be visually clean (aligned baselines, matching vertical rhythm)

---

## Settings Integration

### New Setting: Response Display Mode
- **Location**: SettingsView
- **Options**: "Handwritten" (default) | "Typed"
- **Stored in**: AppSettings (UserDefaults)
- When "Typed" is selected, AssistantTurnView behaves exactly as it does today (streamed text)
- When "Handwritten" is selected, AssistantTurnView uses the new handwriting renderer

### View Architecture
- `AssistantTurnView` checks the setting and delegates to either:
  - `HandwrittenResponseView` (new) — PKCanvasView-based handwriting renderer
  - Existing text-based rendering (current implementation)
- Both share the same `Turn.assistant` data model — no model changes needed

---

## Resize / Rotation Behavior

- On width change (rotation, Split View), **discard and re-generate** handwriting from text
- Re-generation is instant (no animation) since it's a layout correction
- If animation was in progress during resize, resume animation from current text position with new layout

---

## New Files

| File | Purpose |
|------|---------|
| `Services/StrokeAtlas.swift` | Load and decode the JSON stroke atlas. Provide glyph lookup API |
| `Services/HandwritingLayoutEngine.swift` | Text → positioned glyph sequences with line wrapping and variation |
| `Services/VoronoiSkeletonizer.swift` | Voronoi-based medial axis extraction (used by atlas generator only) |
| `Services/HandwritingAnimator.swift` | Token buffer management, animation timing, progressive stroke rendering |
| `Views/HandwrittenResponseView.swift` | UIViewRepresentable wrapping read-only PKCanvasView for AI responses |
| `Resources/stroke_atlas.json` | Pre-built stroke atlas for Bradley Hand ASCII glyphs |
| `Tools/AtlasGenerator.swift` | Standalone CLI tool for generating the stroke atlas |

### Modified Files

| File | Changes |
|------|---------|
| `Views/AssistantTurnView.swift` | Conditional rendering: handwritten vs typed based on setting |
| `Views/ConversationViewModel.swift` | Feed streaming tokens to HandwritingAnimator when in handwriting mode |
| `Services/AppSettings.swift` | Add `responseDisplayMode` setting |
| `Views/SettingsView.swift` | Add response display mode picker |
| `Models/Turn.swift` | No changes — assistant turn model stays as-is |

---

## Implementation Order

1. **VoronoiSkeletonizer + AtlasGenerator** — Build the atlas generation tool, generate and check in `stroke_atlas.json`
2. **StrokeAtlas** — Atlas loading and glyph lookup service
3. **HandwritingLayoutEngine** — Text → positioned strokes with line wrapping and variation
4. **HandwrittenResponseView** — Read-only PKCanvasView wrapper, instant rendering (no animation yet)
5. **HandwritingAnimator** — Token buffering, animation loop, tap-to-complete
6. **Integration** — Wire into ConversationViewModel streaming flow, AssistantTurnView conditional, Settings toggle
7. **Polish** — Resize handling, non-ASCII fallback, edge cases
