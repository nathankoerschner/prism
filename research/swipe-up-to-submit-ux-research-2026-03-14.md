# Swipe-up-to-submit UX research for Prism

**Date:** 2026-03-14  
**Project:** Prism  
**Question:** What would it take to introduce a gesture where the user can scroll upward from anywhere in the conversation, reach the bottom just below their active writing, feel resistance there, then break through into upward motion that submits the handwritten prompt and starts LLM generation?

---

## Executive summary

This interaction is feasible in Prism.

The most important clarification is:

- **Apple Pencil should not participate in the submit gesture.**
- The gesture should be **finger-only**.
- The Pencil should keep doing what it already does: drawing inside `PKCanvasView`.

That makes the design and implementation much more tractable.

### Recommended product direction

With your clarification, the target interaction is:

1. The user can start a **finger scroll from anywhere in the scrollable conversation**.
2. Normal upward scrolling continues until they reach the very bottom, just below the active handwritten entry.
3. If they keep dragging upward past the bottom edge, the interface should switch into a **resisted overscroll state**.
4. After enough pull distance, that resistance should **give way** into a commit / breakthrough animation.
5. On release after commit, the interface should **not snap back closed**. It should leave behind newly created vertical space below the submitted entry.
6. That new space should become the place where the generated response begins to appear, reinforcing a strong “submission” feeling.
7. Submission should then start the existing OCR + LLM flow.
8. Apple Pencil should remain excluded from all of this and continue drawing normally.

So this is no longer best modeled as a local hitbox interaction.

It is best modeled as a **finger-only bottom-overscroll submission interaction layered onto the conversation scroll view**.

### Recommended implementation approach

For Prism specifically, the best implementation path is now:

- Keep the main conversation in `ScrollView`
- Detect when the user has reached the **bottom of the scrollable content**
- Track continued **finger-only upward drag** beyond that bottom edge
- Convert that overscroll distance into a custom `submitProgress`
- Apply non-linear resistance before threshold and a release animation after threshold
- Keep `PKCanvasView` in `.pencilOnly` drawing mode
- Trigger existing `startSendFlow(canvasSize:)` once the overscroll gesture commits

This is more complex than a dedicated bottom gesture zone, but it matches the interaction you want much more closely.

---

## Prism-specific codebase observations

Relevant current files:

- `Views/ConversationView.swift`
- `Views/UserTurnView.swift`
- `Views/CanvasView.swift`
- `Views/ConversationViewModel.swift`

### Existing architecture already helps

Prism already has the core send pipeline:

- `UserTurnView` exposes `onSend`
- `ConversationView` passes `onSend` to the active input
- `ConversationViewModel.startSendFlow(canvasSize:)` runs OCR
- `ConversationViewModel.confirmSend()` starts streaming the LLM response

So the new UX does **not** require backend or model changes. It is primarily a gesture and animation problem.

### Important current behavior

`Views/CanvasView.swift` currently configures:

- `PKCanvasView`
- `drawingPolicy = .pencilOnly`
- `alwaysBounceVertical = true`

That is good news.

`drawingPolicy = .pencilOnly` means Pencil is reserved for drawing and finger input is available for non-drawing interactions like scrolling or custom gestures.

This is aligned with Apple’s PencilKit guidance: in pencil-only mode, Pencil draws, while finger input can be used for scrolling or selection-like interactions.

---

## What kind of interaction this actually is

The requested UX is not just “swipe to send.” It is closer to a hybrid of:

- **pull-to-refresh**
- **bottom-sheet rubber-banding**
- **overscroll with a commit threshold**
- **spring-loaded confirmation**

The key behavioral ingredients are:

1. **Allow the user to begin scrolling from anywhere** in the conversation
2. **Detect when normal scrolling has reached the bottom edge** just below the active entry
3. **Oppose continued upward drag initially** with a non-linear overscroll mapping
4. **Signal the threshold** with visual and haptic feedback
5. **Once threshold is crossed, let the content give way**
6. **On committed release, preserve the opened space rather than snapping back**
7. **Use that preserved space as the insertion region for the generated response**
8. **Commit submission** when the gesture ends beyond threshold, or when breakthrough occurs depending on feel testing

That means the implementation should not use a plain `SwipeGesture`.

It should use a **continuous vertical drag / pan gesture** with custom progress mapping.

---

## Research findings

## 1) Pencil exclusion is straightforward and should be explicit

UIKit gesture recognizers support limiting recognized touch types.

The key API is:

- `UIGestureRecognizer.allowedTouchTypes`

For a finger-only gesture:

- allow `UITouch.TouchType.direct`

For Pencil-only gesture:

- allow `UITouch.TouchType.pencil`

### Why this matters here

This is the cleanest way to guarantee:

- Pencil keeps drawing into `PKCanvasView`
- finger performs the submit pull gesture
- the two inputs don’t fight each other conceptually

### Practical implication for Prism

If you implement the submit gesture using a UIKit recognizer, configure it as finger-only.

Example:

```swift
let pan = UIPanGestureRecognizer(target: coordinator, action: #selector(Coordinator.handlePan(_:)))
pan.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
```

That is more reliable than trying to infer touch type from drag data after recognition.

---

## 2) SwiftUI-only gestures are possible, but UIKit is safer here

A pure SwiftUI `DragGesture` can model the interaction, but Prism has two complicating factors:

- `PKCanvasView` is a UIKit view wrapped in SwiftUI
- gesture conflict between SwiftUI parent views and PencilKit-hosted UIKit views is a common source of friction

Research and community reports consistently show that gestures attached above or around `PKCanvasView` can conflict with drawing or become unreliable.

### Recommendation

Use a **small UIKit bridge** for the finger-only submit gesture rather than relying on a top-level SwiftUI `DragGesture`.

That gives you:

- touch-type filtering
- more predictable simultaneous recognition rules
- easier coordination with `UIScrollView` if needed later

---

## 3) Whole-scroll-view overscroll interception is the right model for the requested UX

There are still two broad ways to build this interaction, but with your clarification the recommendation changes.

### Option A — Gesture zone attached to active composer

Example mental model:

- the active handwriting area has a bottom handle / gradient / affordance
- user starts dragging upward from that zone
- card stretches with resistance
- threshold crossed -> submit

**Pros**
- clear ownership of gesture
- easier to exclude Pencil
- easier to animate the active input only
- simpler to implement robustly

**Cons**
- does **not** match the desired behavior of starting a scroll from anywhere
- feels more like a local shortcut than a natural bottom-of-page interaction
- requires a hitbox or explicit affordance

### Option B — Detect overscroll at bottom of conversation and convert it into submit

Example mental model:

- user scrolls upward from anywhere in the conversation
- normal scrolling continues until the bottom of the conversation is reached
- continued upward drag beyond the bottom becomes a resisted overscroll state
- threshold crossed -> submit

**Pros**
- matches the requested behavior closely
- feels more immersive and “system-like”
- preserves the sense that submission is a continuation of natural scrolling
- no dedicated hitbox required

**Cons**
- harder to implement robustly
- needs bottom-edge detection and overscroll state tracking
- competes with normal scroll physics
- more likely to need UIKit-level coordination with the underlying scroll view
- can still be confusing if visual and haptic threshold cues are weak

### Recommendation for Prism

**Choose Option B.**

If the product goal is “start scrolling from anywhere, then submit only when the user keeps dragging after reaching the bottom,” then Prism should explicitly treat this as a **bottom-overscroll submission interaction on the whole conversation**, not a local gesture zone on `UserTurnView`.

---

## 4) Resistance should be non-linear, not a hard threshold

The requested feel — “feel some resistance there, but then have the resistance give way” — maps well to a non-linear transfer function.

Instead of mapping finger travel 1:1 to UI movement, use something like:

```swift
visualOffset = maxTravel * (1 - exp(-rawDrag / constant))
```

or a rubber-band style formula:

```swift
f(x, d, c) = (x * d * c) / (d + c * x)
```

where:

- `x` = raw upward drag distance
- `d` = available dimension or max effective distance
- `c` = resistance coefficient

### Best feel for this UX

Use **three regimes**:

1. **Pre-threshold**: strong resistance
2. **Post-threshold / pre-release**: reduced resistance or a quick breakthrough sensation
3. **Committed release**: preserve some or all of the opened space instead of springing back shut

That creates the intended “give way, then submit” sensation.

### Suggested numbers for a first prototype

- bottom-edge overscroll arming tolerance: `0–12pt` past true bottom before custom visuals begin
- minimum intentional post-bottom drag before visual response: `8–12pt`
- commit threshold: `80–140pt` of overscroll distance
- pre-threshold multiplier: `0.25–0.45x` visual movement
- post-threshold multiplier: `0.8–1.0x` or immediate spring-to-submit animation

These should be tuned on device.

---

## 5) Haptics are important for the threshold moment

This interaction will feel unclear without haptics.

### Recommended haptic sequence

- `prepare()` as drag approaches threshold
- **soft or rigid impact** at threshold crossing
- optional **medium impact** on commit release when the space is preserved open
- existing success notification can remain when response completes

For the threshold moment, `UIImpactFeedbackGenerator(style: .rigid)` or `.soft` is likely the right fit depending on whether you want the interaction to feel like:

- **rigid snap** through a barrier, or
- **elastic give** through a membrane

### Recommendation

Try:

- `.soft` for resistance movement cues
- `.rigid` when crossing the send threshold

---

## 6) Apple HIG implications

Apple’s HIG guidance around gestures strongly suggests:

- prefer standard gestures
- avoid redefining familiar gestures for unrelated meanings
- don’t rely on hidden gestures as the only way to complete important actions

### Implication for Prism

A swipe-up-to-submit interaction can work, but it should be treated as:

- a **delightful shortcut**, not the only mechanism
- backed by a visible send affordance
- introduced with an affordance or onboarding hint

### Recommended UI safeguards

Keep at least one of these visible:

- existing Send button
- a bottom “Pull up to send” label that fades in when content exists
- a handle / gradient / arrow glyph at the bottom edge of the active input

If you remove all visible send affordance, discoverability and accessibility will suffer.

---

## 7) Accessibility implications

This interaction should not be the only path.

### Risks

- hidden gesture is hard for first-time users
- VoiceOver users may not use drag interactions the same way
- motor-impaired users may find threshold-based drags difficult

### Recommendation

Provide:

- visible Send button fallback
- explicit accessibility label/hint on the overscroll submission state or visible send control
- alternative keyboard or toolbar action if future text modes exist

Possible accessibility label:

- “Pull up past the bottom to send handwritten prompt”

Possible hint:

- “Scroll to the bottom, then keep dragging upward with one finger to submit. Send button is also available.”

---

## 8) Current Prism deployment target changes the options

The Xcode project currently shows `IPHONEOS_DEPLOYMENT_TARGET = 26.0`, which implies a very new SDK/runtime target.

That means Prism can likely use modern SwiftUI scroll APIs if desired, including newer scroll geometry APIs.

However, those APIs are genuinely helpful here because this interaction now depends on **knowing when the user is truly at the bottom** and then layering a custom overscroll submission behavior on top.

Even so, Prism will likely still need some UIKit-level coordination for the most reliable implementation because SwiftUI’s stock scroll behavior does not expose all the low-level control needed for custom overscroll physics.

So this higher deployment target helps materially, but it does not eliminate the integration complexity.

---

## Recommended implementation design for Prism

## Preferred v1 architecture

### Interaction model

Add bottom-overscroll submission to the conversation itself:

- the user can begin a finger scroll from anywhere in the conversation
- normal scrolling proceeds until the bottom of the conversation is reached
- only when the scroll view is at the bottom and the active canvas contains strokes does custom submission logic arm
- continued upward drag updates an overscroll-driven `submitProgress`
- threshold crossing triggers haptic and visual state change
- releasing beyond threshold calls `onSend`
- Pencil remains excluded and continues drawing in `PKCanvasView`

### State model

This likely needs to live at the conversation level rather than purely inside `UserTurnView`.

Suggested state:

- `isAtBottomOfConversation: Bool`
- `isSubmitOverscrollActive: Bool`
- `submitOverscrollDistance: CGFloat`
- `submitProgress: CGFloat` (`0...1` pre-threshold; can exceed 1 if useful)
- `hasCrossedSubmitThreshold: Bool`
- `isSubmittingByGesture: Bool`
- `isScrollGestureFingerDriven: Bool`
- `preservedSubmissionGapHeight: CGFloat`
- `isSubmissionGapPinnedOpen: Bool`

This state will probably be coordinated between `ConversationView` and a small UIKit scroll/gesture bridge.

### Visual model

Animate one or more of:

- bottom-of-content compression / stretch once the scroll reaches the end
- upward translation of the active handwritten card and possibly the whole bottom stack
- fade-in of “Release to send” only during post-bottom overscroll
- arrow or chevron morph near the bottom boundary
- background glow / tint shift near threshold
- **preserved vertical gap after committed release**, which remains open as the assistant response begins rendering into it

That last point is important: the motion should read as **opening space for the response**, not as a temporary elastic distortion that disappears.

### Submission model

On successful commit:

1. lock the active input UI
2. preserve an opened gap below the submitted entry rather than letting the layout collapse back
3. call existing `startSendFlow(canvasSize:)`
4. mount or reveal the assistant streaming region inside that preserved gap
5. let the current send pipeline continue unchanged

This is a meaningful behavioral choice: the preserved gap makes the interaction feel like a submission that has created room for the answer, rather than a cancelled overscroll that happened to trigger sending.

---

## Concrete code changes likely needed

## 1) `Views/ConversationView.swift`

Likely the main integration point.

Add logic for:

- detecting when the conversation is scrolled to bottom
- tracking overscroll submission progress
- coordinating visual changes at the bottom of the conversation
- temporarily disabling conflicting auto-scroll behavior during active submit overscroll
- calling through to the existing send flow on commit

## 2) New bridge view or wrapper around the conversation scroll view

Recommended new file, likely something like:

- `Views/OverscrollSubmitScrollView.swift`
- or `Views/FingerOverscrollBridgeView.swift`

Purpose:

- observe real scroll position / bottom-edge state
- host a finger-only `UIPanGestureRecognizer` or coordinate with the underlying scroll view pan recognizer
- expose begin/change/end callbacks for post-bottom overscroll
- keep Pencil excluded via `allowedTouchTypes = [.direct]`

Example responsibilities:

- finger-only recognition via `allowedTouchTypes`
- detecting “at bottom” reliably
- measuring extra upward drag after bottom is reached
- threshold crossing callbacks
- pinning open a preserved submission gap on committed release
- optionally allowing normal scrolling to remain untouched before bottom is reached

## 3) `Views/UserTurnView.swift`

Still needs changes, but less as the gesture owner and more as a participant in the visual response.

Add:

- visual transforms driven by overscroll submission progress
- optional prompt text like “Pull up to send” / “Release to send”
- animation hooks for threshold crossing and commit
- a layout mode that can render beneath a preserved submission gap so the assistant response appears to grow into newly opened space

Potential API additions:

```swift
let submitProgress: CGFloat
let isSubmitThresholdReached: Bool
```

## 4) `Views/CanvasView.swift`

Probably minimal changes.

Current `.pencilOnly` is already correct.

Possible future enhancement:

- more explicit recognizer coordination with the surrounding scroll view if finger scroll routing becomes inconsistent
- but the main goal remains: finger drives scroll/overscroll, Pencil drives drawing

## 5) `Views/ConversationViewModel.swift`

No fundamental architectural change needed.

You may optionally add:

- `isSubmitting` guard if duplicate submit attempts are possible
- a dedicated entry point like `submitCurrentDrawing(canvasSize:source:)`

But this is mostly polish, not a blocker.

---

## Suggested technical prototype

## Phase 1 — prove bottom-overscroll detection and isolation

Implement a prototype that:

- lets the user scroll normally from anywhere
- detects when the conversation is truly at bottom
- starts tracking only the **extra upward drag beyond bottom**
- ignores Pencil input entirely
- logs or displays overscroll progress
- calls existing `onSend` when released beyond threshold

At this phase, visuals can be minimal.

### Prototype success criteria

- Pencil drawing is unaffected
- finger scrolling behaves normally before bottom is reached
- post-bottom overscroll is reliably detected
- threshold is stable and not jittery
- accidental sends are rare

## Phase 2 — add resistance and visual feedback

Add:

- non-linear mapping
- spring animation back when cancelled
- post-threshold “give way” transition
- visual prompt changes such as:
  - “Pull up to send”
  - “Release to send”
- bottom-of-content stretch / active card lift
- preserved-gap behavior on committed release so successful submission does **not** visually collapse back

## Phase 3 — polish interaction with real scroll physics

Add or tune:

- tighter coordination with the underlying scroll view pan gesture
- better bottom-state detection under dynamic content changes
- auto-scroll suppression while overscroll submission is active
- whether the Send button should remain fully visible, reduced, or secondary

---

## Key risks

## 1) Distinguishing normal scroll from submit overscroll

Because the gesture can start from anywhere, the hardest product risk is incorrectly converting a normal scroll into a send.

**Mitigation:** only arm submission once the scroll view is verifiably at the bottom and the active canvas contains content, then require intentional extra drag distance beyond that point.

## 2) Gesture conflict with PencilKit

If the overscroll logic is attached too broadly or via SwiftUI in the wrong layer, it may interfere with `PKCanvasView` or mis-handle finger vs Pencil routing.

**Mitigation:** coordinate at the scroll/gesture-recognizer level and keep submission recognition explicitly finger-only.

## 3) Hidden interaction / poor discoverability

Users may not know the feature exists.

**Mitigation:** keep Send visible, and add a visible prompt or handle.

## 4) Accidental submission

Threshold too low or visuals too subtle will cause mistaken sends.

**Mitigation:** require an intentional drag distance and clear threshold state.

## 5) OCR latency makes the gesture feel disconnected

If the gesture feels great but OCR/send takes too long, the delight disappears.

**Mitigation:** preserve the opened gap immediately on commit, show a submitting state inside it, and let the assistant response stream into that region as soon as data is available.

---

## Recommendation

### Ship strategy

Prism should pursue this as a **research prototype**, not a full replacement for the Send button yet.

### Best v1 choice

Implement a **finger-only bottom-overscroll-to-send interaction on the conversation scroll view**.

That gives Prism:

- the requested “start scrolling from anywhere” behavior
- a natural continuation of the conversation scroll gesture
- controllable resistance and breakthrough behavior
- a stronger **submission** feel because committed release can leave behind space for the answer
- no Pencil involvement
- reuse of the current OCR/LLM architecture

### What to be careful about first

Do not start by:

- using a plain `SwipeGesture`
- attaching the send logic directly to Pencil input
- assuming stock SwiftUI scroll behavior alone will provide enough control for custom overscroll physics
- removing the visible Send fallback too early

---

## Practical next step if you want implementation

A good next task would be:

1. add a scroll bridge such as `OverscrollSubmitScrollView.swift`
2. detect real bottom-of-conversation state
3. measure finger-only post-bottom drag distance
4. map that distance to `submitProgress` with non-linear resistance
5. fire threshold haptic
6. call existing `onSend` on release beyond threshold
7. keep the current Send button during evaluation

That is the smallest slice that actually matches the intended UX.

---

## Sources consulted

- Apple Human Interface Guidelines on gestures and accessibility
- Apple / WWDC PencilKit guidance on finger vs Pencil behavior
- UIKit gesture recognizer input filtering via `allowedTouchTypes`
- SwiftUI / UIKit gesture conflict references around `PKCanvasView`
- Overscroll / rubber-band implementation references for non-linear resistance
