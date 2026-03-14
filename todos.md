# Prism Implementation TODO Checklist

## 0) Bootstrap / Project Setup

- [ ] Create Xcode project structure:
  - [ ] `App/`
  - [ ] `Models/`
  - [ ] `Services/`
  - [ ] `Views/`
  - [ ] `Tests/`
- [ ] Set iPadOS deployment target to 17.0
- [ ] Add test targets and confirm test runner works
- [ ] Add lint/format/pre-commit hooks and confirm they pass
- [ ] Add `README` dev section with test-first rule (red/green)

---

## 1) Models

### `Models/Turn.swift`
- [ ] Define turn role/type model:
  - [ ] `enum Turn { case user(drawing: PKDrawing, ocrText: String), assistant(text: String, isStreaming: Bool) }`
- [ ] Add identity support for list rendering (`id`/`Identifiable` wrapper as needed)
- [ ] Add helper accessors:
  - [ ] `var isUser: Bool`
  - [ ] `var isAssistant: Bool`

### `Models/Conversation.swift`
- [ ] Implement `@MainActor final class Conversation: ObservableObject`
- [ ] Add `@Published var turns: [Turn] = []`
- [ ] Implement methods:
  - [ ] `addUserTurn(drawing: PKDrawing, ocrText: String)`
  - [ ] `addAssistantTurn()`
  - [ ] `appendToLastAssistantTurn(chunk: String)`
  - [ ] `finalizeLastAssistantTurn()`
  - [ ] `reset()`
- [ ] Add message-history mapper for LLM requests

### `Tests/ConversationTests.swift` (write first)
- [ ] Red: adding user turn appends correct `.user`
- [ ] Red: adding assistant turn appends streaming `.assistant`
- [ ] Red: appending chunks mutates only last assistant text
- [ ] Red: finalize flips `isStreaming` to `false`
- [ ] Red: no-op/error behavior when no last assistant exists
- [ ] Green: implement minimal code to satisfy tests

---

## 2) Canvas + Drawing UI

### `Views/CanvasView.swift`
- [ ] Implement `UIViewRepresentable` wrapper around `PKCanvasView`
- [ ] Expose binding/state for `PKDrawing`
- [ ] Configure Pencil input + finger policy if needed
- [ ] Integrate `PKToolPicker` lifecycle:
  - [ ] show on focus
  - [ ] hide on blur
- [ ] Add clear support API:
  - [ ] `func clear()` or bound command trigger

### `Views/UserTurnView.swift`
- [ ] For history turn: render saved drawing as image
- [ ] Show OCR caption text beneath drawing
- [ ] For active turn: host `CanvasView` + action bar

### UI checks
- [ ] Fixed initial canvas height (~300pt)
- [ ] Clear button resets drawing immediately

---

## 3) OCR

### `Services/OCRService.swift`
- [ ] Define protocol:
  - [ ] `protocol OCRServicing { func recognizeText(from image: UIImage) async throws -> String }`
- [ ] Implement `OCRService` using `VNRecognizeTextRequest`
- [ ] Configure request options (recognition level/language correction)
- [ ] Normalize output text (trim/join lines)
- [ ] Define OCR errors (`emptyImage`, `noTextDetected`, `visionFailure`)

### Drawing render helper
- [ ] Add utility to render `PKDrawing` to `UIImage` at view scale/size
- [ ] Guard empty drawing before OCR call

### `Tests/OCRServiceTests.swift` (write first)
- [ ] Red: empty input handling
- [ ] Red: no-text result handling
- [ ] Red: recognition output normalization
- [ ] Red: error propagation mapping
- [ ] Green: implement minimal OCR service logic

---

## 4) LLM Streaming

### `Services/LLMProvider.swift`
- [ ] Define request/response primitives:
  - [ ] `ChatMessage` model (`role`, `content`)
  - [ ] `LLMStreamEvent`/chunk model
- [ ] Define protocol:
  - [ ] `func streamResponse(messages: [ChatMessage]) -> AsyncThrowingStream<String, Error>`

### `Services/LLMService.swift`
- [ ] Implement OpenAI-compatible streaming with `URLSession`
- [ ] Build chat-completions request body (`stream: true`)
- [ ] Implement SSE parser for `data:` lines and `[DONE]`
- [ ] Emit text deltas chunk-by-chunk
- [ ] Map network/API failures to user-friendly errors

### `Tests/LLMServiceTests.swift` (write first)
- [ ] Red: request construction includes model + base URL + history
- [ ] Red: SSE chunk parsing yields expected text sequence
- [ ] Red: done event closes stream cleanly
- [ ] Red: malformed/error events map to typed errors
- [ ] Green: implement minimal streaming behavior

---

## 5) Conversation Screen

### `Views/AssistantTurnView.swift`
- [ ] Render assistant text with streaming/completed style variants
- [ ] Show error + retry action when request fails

### `Views/ConversationView.swift`
- [ ] Build `ScrollViewReader` + `ScrollView` + `LazyVStack`
- [ ] Render mixed turns in sequence
- [ ] Auto-scroll on:
  - [ ] turn appended
  - [ ] assistant text chunk appended
- [ ] Keep active input canvas at bottom
- [ ] Send flow orchestration:
  - [ ] render drawing to image
  - [ ] OCR
  - [ ] add `.user`
  - [ ] add streaming `.assistant`
  - [ ] stream LLM chunks into last assistant
  - [ ] finalize assistant
  - [ ] prepare next blank input

### Integration checks
- [ ] Multi-turn context passed to LLM each request
- [ ] Empty canvas blocked with clear user message

---

## 6) Settings + Secure Key Storage

### `Services/KeychainService.swift`
- [ ] Define protocol:
  - [ ] `saveAPIKey(_:)`
  - [ ] `loadAPIKey() -> String?`
  - [ ] `deleteAPIKey()`
- [ ] Implement via `Security` framework (Keychain)
- [ ] Add service/account namespacing constants

### `Views/SettingsView.swift`
- [ ] API key secure text field
- [ ] Model picker (`gpt-4o`, `gpt-4-turbo`, ...)
- [ ] Base URL text field
- [ ] Save/validate actions and inline feedback

### App gating
- [ ] On first launch without key, block Send and present setup prompt
- [ ] Do not store secrets in `UserDefaults`

### Tests
- [ ] Keychain save/load/delete behavior
- [ ] Missing key gating logic

---

## 7) Persistence + Polish

### Conversation persistence
- [ ] Add codable DTOs for conversation serialization
- [ ] Save conversation JSON to Documents directory
- [ ] Load on app launch
- [ ] Add “New Conversation” action

### OCR review UX
- [ ] On Send, show OCR review popover:
  - [ ] Edit
  - [ ] Confirm
  - [ ] Cancel

### UX refinement
- [ ] Haptics on send and response completion
- [ ] Dark mode styling audit
- [ ] Empty-state onboarding prompt
- [ ] Dynamic canvas height as writing grows
- [ ] VoiceOver labels for all controls

### Tests
- [ ] Persistence round-trip tests (encode/decode/save/load)
- [ ] New conversation reset test

---

## 8) App entry + Wiring

### `App/PrismApp.swift`
- [ ] Create root composition with dependencies injected:
  - [ ] `Conversation`
  - [ ] `OCRServicing`
  - [ ] `LLMProvider/LLMService`
  - [ ] `KeychainService`
- [ ] Present `ConversationView` as main screen
- [ ] Add Settings presentation (sheet/sidebar)

---

## 9) Definition of Done (per milestone)

- [ ] Tests written first and observed failing (red)
- [ ] Minimal implementation added (green)
- [ ] Refactor with tests staying green
- [ ] Pre-commit hooks pass
- [ ] Manual acceptance criteria verified from `spec.md`
