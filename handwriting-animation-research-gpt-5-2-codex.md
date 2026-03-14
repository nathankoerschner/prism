# Research: animate LLM text as handwriting (per‑stroke)

## Summary (best‑practice path)
**Best results come from single‑stroke (a.k.a. stroke/engraving) fonts** or explicitly traced stroke paths, then animating each path in sequence. Outline fonts (TTF/OTF) are filled shapes; they do **not** include stroke order, so you must either:

1) **Use a stroke font** (Hershey/SVG stroke fonts) so each glyph is already a line path, then animate each path via SVG stroke‑dasharray/dashoffset or a JS timeline; or
2) **Trace a continuous pen path** over the outline text and use it as a **mask/clip** to reveal the filled glyphs—this is the most convincing for calligraphic variable‑width strokes; or
3) **Generate your own pen‑path per glyph** (custom stroke order data), then animate using `getTotalLength()` and `getPointAtLength()` for a moving pen tip, revealing a mask/clip on the filled text.

## Core techniques and evidence

### 1) SVG stroke animation for single‑stroke paths
- **stroke‑dasharray / stroke‑dashoffset** is the standard technique to simulate a path being drawn over time.
- Works best when each letter (or sub‑stroke) is a **single continuous path**.

Source: CSS‑Tricks handwriting animation references the classic stroke‑dasharray/dashoffset approach for line‑drawing, but notes it breaks down on calligraphy/outline text; recommends masking instead for variable stroke width.
- https://css-tricks.com/how-to-get-handwriting-animation-with-irregular-svg-strokes/

### 2) Mask/clip to reveal filled outline text (calligraphy)
- Outline fonts are filled shapes; you can’t “draw” their fill directly with stroke‑dashoffset.
- The workaround: **create a pen‑path mask** over the text and animate the mask to reveal the filled glyphs underneath.

Source: CSS‑Tricks shows a mask‑based method and explains why pure stroke‑dash won’t work for variable‑width calligraphy.
- https://css-tricks.com/how-to-get-handwriting-animation-with-irregular-svg-strokes/

### 3) Stroke fonts (Hershey / engraving fonts)
- Regular fonts are outlines; stroke fonts are explicitly **defined by the stroke** (single‑line paths), which is ideal for per‑stroke animation.
- Hershey Text (Inkscape extension) and SVG stroke fonts are designed for plotting and draw‑style rendering.

Source: Evil Mad Scientist explains the distinction between outline fonts and stroke fonts and why stroke fonts are needed when the pen width matters.
- https://www.evilmadscientist.com/2019/hershey-text-v30/

### 4) Sequencing and pen‑tip animation
- You can animate per‑path timing in JS and move a pen tip along the path using `getPointAtLength()`.
- This is a natural way to sync a pen nib with the stroke animation.

Source: Stack Overflow example uses `pathLength`, `stroke‑dash*`, and `getPointAtLength()` to move a pen along a path.
- https://stackoverflow.com/questions/65975967/how-to-animate-shape-or-image-file-along-svg-paths-with-the-vivus-js

### 5) Libraries for SVG “draw” animations
- **Vivus.js** is a lightweight library that animates SVG paths to look hand‑drawn and allows ordering and timing.

Source: Vivus.js homepage.
- https://maxwellito.github.io/vivus/

## Recommended pipeline (LLM → handwriting)

### A) Fastest & most reliable (single‑stroke fonts)
1. Pick a **stroke/engraving font** (e.g., Hershey/SVG stroke fonts).
2. Convert text → SVG paths (glyphs already single‑line).
3. Animate each path using stroke‑dasharray/dashoffset; sequence per glyph and per stroke.
4. Optionally draw a pen tip along the path with `getPointAtLength()`.

Pros: clean per‑stroke control, simple timing.  
Cons: limited font styles; not true calligraphy thickness.

### B) Best‑looking calligraphy (mask/clip reveal)
1. Render your text as outline paths (TTF/OTF → SVG paths via an outline converter).
2. Create a **separate pen‑path** that follows how the word would be written (one or more paths).
3. Animate that pen‑path (stroke‑dasharray/dashoffset).
4. Use it as an **SVG mask/clip** to reveal the filled outline text below.

Pros: realistic variable‑width strokes; works with any calligraphic font.  
Cons: you must draw/compute the pen‑path; stroke order not available from outline fonts.

### C) Custom stroke‑order data (most control)
1. Build a per‑glyph stroke path dataset (e.g., for a custom alphabet or a limited character set).
2. Convert text into a sequence of stroke paths (with joins between letters if desired).
3. Animate sequentially using a JS timeline.

Pros: most accurate stroke order, supports pen‑lift effects, pressure, speed curves.  
Cons: data creation is the hard part.

## Practical “best way” recommendation
If you want **per‑stroke letter animation** for arbitrary LLM text, the **best overall approach** is:

1) Use a **single‑stroke font** (Hershey/SVG stroke fonts) so each glyph is already a stroke path.  
2) Render text to **SVG paths**.  
3) Animate each path in sequence with **stroke‑dasharray/dashoffset** (or a library like Vivus).  
4) Optionally add a moving pen tip using `getPointAtLength()`.

If you require calligraphic thickness/brush strokes, then:  
- Keep the outline text as filled paths, and **animate a traced pen‑path mask** (clip/mask) to reveal it.

## Notes / pitfalls
- Outline fonts do **not** provide stroke order; you must supply it (stroke font or traced path).  
- Multi‑move `M` commands in a single path are drawn simultaneously with dash animations; split into separate paths per stroke for sequencing.  
- For long sentences, compute duration proportional to path length for natural speed.

## Links used
- CSS‑Tricks – SVG handwriting with irregular strokes (masking): https://css-tricks.com/how-to-get-handwriting-animation-with-irregular-svg-strokes/
- Evil Mad Scientist – Hershey Text (stroke fonts vs outlines): https://www.evilmadscientist.com/2019/hershey-text-v30/
- Vivus.js (SVG draw animation lib): https://maxwellito.github.io/vivus/
- Stack Overflow – animate pen tip along SVG path with getPointAtLength(): https://stackoverflow.com/questions/65975967/how-to-animate-shape-or-image-file-along-svg-paths-with-the-vivus-js
