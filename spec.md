# Prism — Implementation Spec

A handwriting-first iPad app that lets you write naturally with Apple Pencil, OCR your input, converse with an LLM, and continue writing — all in a seamless notebook-style interface.

---

## Vision

The experience should feel like writing in a smart notebook. You write a question or thought, tap send, and a typed response appears below. Then you write again. The conversation scrolls naturally like a paper journal, alternating between your handwriting and the model's typed replies.

---

## Architecture Overview

```
┌─────────────────────────────────────┐
│          SwiftUI App Shell          │
│  (navigation, settings, key mgmt)  │
└────────────────┬────────────────────┘
                 │
┌────────────────▼────────────────────┐
│        ConversationView             │
│  (scrollable list of turns)         │
│                                     │
│  ┌─────────────────────────────┐    │
│  │  UserTurnView               │    │
│  │  PKCanvasView (PencilKit)   │    │
│  │  + Send Button              │    │
│  └─────────────────────────────┘    │
│  ┌─────────────────────────────┐    │
│  │  AssistantTurnView          │    │
│  │  Streamed text response     │    │
│  └─────────────────────────────┘    │
│  ┌─────────────────────────────┐    │
│  │  UserTurnView (next turn)   │    │
│  │  ...                        │    │
│  └─────────────────────────────┘    │
└────────────────┬────────────────────┘
                 │
   ┌─────────────┼─────────────┐
   │             │             │
┌──▼──┐    ┌────▼────┐   ┌────▼────┐
│OCR  │    │LLM      │   │Settings │
│Svc  │    │Service  │   │/ Keys   │
└─────┘    └─────────┘   └─────────┘
```

---

## Milestones

### Milestone 1 — Handwriting Canvas (PencilKit)
**Goal:** A user can write on a canvas with Apple Pencil and clear it.

**Tasks:**
- Create a SwiftUI wrapper (`CanvasView`) around `PKCanvasView`
- Set up `PKToolPicker` so the user can choose pen, pencil, eraser
- Display the canvas in a fixed-height container (e.g. 300pt tall)
- Add a "Clear" button to reset the canvas
- Wire up tool picker visibility to canvas focus state

**Acceptance criteria:**
- Writing with Apple Pencil appears on screen with palm rejection
- Clear button wipes the canvas
- Tool picker appears/disappears correctly

---

### Milestone 2 — On-Device OCR
**Goal:** Tapping "Send" extracts text from the canvas and displays it as plain text.

**Tasks:**
- Add `OCRService` that accepts a `UIImage` and returns `String` using `VNRecognizeTextRequest`
- Render the `PKCanvasView` drawing to a `UIImage` at canvas resolution
- Add a "Send" button that triggers OCR and prints result to console (debug)
- Show a loading indicator while OCR runs
- Handle empty canvas / no-text-detected gracefully

**Acceptance criteria:**
- OCR output appears in the console within ~1s of tapping Send
- Recognizes reasonably neat handwriting reliably
- Empty canvas shows a user-facing error rather than crashing

---

### Milestone 3 — Conversation Data Model
**Goal:** A clean model layer to represent the conversation.

**Tasks:**
- Define `Turn` model with two cases: `.user(drawing: PKDrawing, ocrText: String)` and `.assistant(text: String, isStreaming: Bool)`
- Define `Conversation` as an `ObservableObject` holding an array of `Turn`s
- Add methods: `addUserTurn(drawing:ocrText:)`, `addAssistantTurn()`, `appendToLastAssistantTurn(chunk:)`, `finalizeLastAssistantTurn()`
- Write unit tests for all model methods

**Acceptance criteria:**
- All model unit tests pass
- Model state changes trigger SwiftUI view updates correctly

---

### Milestone 4 — LLM Integration (Streaming)
**Goal:** OCR text is sent to an LLM API and the streamed response is displayed.

**Tasks:**
- Add `LLMService` that takes a conversation history and streams a response via `URLSession` with `text/event-stream`
- Support OpenAI Chat Completions API initially; abstract behind a `LLMProvider` protocol for future providers
- Wire the Send button flow: OCR → add user turn → call LLM → stream into assistant turn
- Display streaming text in `AssistantTurnView` updating word-by-word
- Handle network errors gracefully (show error message in place of response)

**Acceptance criteria:**
- Full round-trip: write → send → see streamed LLM response
- Response updates in real time as chunks arrive
- Network failure shows a recoverable error state (retry button)

---

### Milestone 5 — Conversation UI (Scrollable Turns)
**Goal:** The full conversation is displayed as a scrollable notebook.

**Tasks:**
- Build `ConversationView` as a `ScrollView` + `LazyVStack` of turns
- `UserTurnView`: shows the `PKDrawing` rendered as an image + the OCR'd text in a small caption
- `AssistantTurnView`: shows streamed/completed text, styled distinctly (e.g. different background)
- Auto-scroll to bottom when a new turn is added or streaming text grows
- After send, append a new blank `UserTurnView` (canvas) at the bottom for the next input
- Maintain full conversation context when building LLM API requests (all prior turns as messages)

**Acceptance criteria:**
- Multiple back-and-forth turns display correctly in sequence
- View auto-scrolls to the latest content
- LLM receives full conversation history (multi-turn context works)

---

### Milestone 6 — Settings & API Key Management
**Goal:** Users can securely enter and store their API key.

**Tasks:**
- Build a `SettingsView` (sheet or sidebar) with a field for API key entry
- Store the key in the iOS Keychain (never in `UserDefaults`)
- Add a `KeychainService` wrapper for read/write/delete
- On first launch with no key, prompt the user to enter one before they can send
- Support selecting LLM model (e.g. `gpt-4o`, `gpt-4-turbo`) from a picker
- Add a field for API base URL to support OpenAI-compatible endpoints

**Acceptance criteria:**
- Key persists across app restarts
- Key is stored in Keychain, not plain storage
- Missing key blocks Send and shows a clear prompt

---

### Milestone 7 — Polish & UX Refinements
**Goal:** The app feels smooth and production-ready.

**Tasks:**
- OCR review step: after tapping Send, show a popover with the recognized text and "Edit / Confirm / Cancel" before sending to LLM
- Haptic feedback on send and on response complete
- Dark mode support throughout
- Empty state illustration/prompt on first launch
- Conversation persistence: save/load conversations using `Codable` + local file storage
- "New conversation" button to start fresh
- Canvas height: allow the canvas to grow if the user writes a lot (dynamic height)
- Accessibility: VoiceOver labels on all interactive elements

**Acceptance criteria:**
- OCR review popover appears and editing works
- Conversations survive app restart
- App looks correct in light and dark mode

---

## Project Structure

```
Prism/
├── App/
│   └── PrismApp.swift
├── Models/
│   ├── Turn.swift
│   └── Conversation.swift
├── Services/
│   ├── OCRService.swift
│   ├── LLMService.swift
│   ├── LLMProvider.swift        # protocol
│   └── KeychainService.swift
├── Views/
│   ├── ConversationView.swift
│   ├── UserTurnView.swift
│   ├── AssistantTurnView.swift
│   ├── CanvasView.swift         # PKCanvasView wrapper
│   └── SettingsView.swift
└── Tests/
    ├── OCRServiceTests.swift
    ├── LLMServiceTests.swift
    └── ConversationTests.swift
```

---

## Tech Stack

| Concern | Technology |
|---|---|
| Language | Swift 5.9+ |
| UI Framework | SwiftUI |
| Handwriting | PencilKit (`PKCanvasView`, `PKToolPicker`) |
| OCR | Vision framework (`VNRecognizeTextRequest`) |
| Networking | `URLSession` with async/await + AsyncStream for SSE |
| LLM API | OpenAI Chat Completions (streaming) |
| Key Storage | iOS Keychain via `Security` framework |
| Persistence | `Codable` + local JSON files in app Documents directory |
| Testing | XCTest + Swift Testing |
| Min Deployment | iPadOS 17.0 |

---

## Out of Scope (for now)

- iPhone support (canvas UX is iPad/Pencil specific)
- Audio input
- Image attachments in prompts
- On-device LLM (quality tradeoff not worth it yet)
- iCloud sync
- Sharing / exporting conversations
