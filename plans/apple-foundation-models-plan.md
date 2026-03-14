# Apple Foundation Models plan

## Goal
Replace Prism’s current API-key-based cloud LLM path with an Apple-native on-device provider built on the Foundation Models framework, while preserving the existing conversation flow and keeping room for a cloud fallback if needed.

## Product decision
Use **Apple Foundation Models** as Prism’s primary next implementation target for supported devices.

That choice changes the project in two important ways:

1. Prism should stop assuming every send requires an API key and base URL.
2. Prism must explicitly handle **OS and hardware availability**, because Foundation Models only works on newer Apple Intelligence-capable devices and newer OS versions than Prism’s current iPadOS 17 target.

## Current app shape
From the current codebase:

- `Services/LLMProvider.swift` already gives Prism a useful provider seam.
- `Services/LLMService.swift` wraps provider streaming behavior.
- `Views/ConversationViewModel.swift` currently constructs `OpenAIStreamingProvider` directly during send.
- `Services/AppSettings.swift` and `Views/SettingsView.swift` are currently centered around remote API configuration.
- `Prism.xcodeproj/project.pbxproj` still targets **iPadOS 17.0**.

That means the architecture is partly ready, but the app is still operationally designed around a remote backend.

## Biggest constraint to resolve first
Before implementation, decide the deployment strategy:

### Option A — Raise the minimum OS for the app
If Prism is going all-in on Foundation Models, raise the deployment target to the minimum OS required by the framework and only support eligible iPads.

Best when:
- local on-device intelligence is now core to the app
- dropping older iPads is acceptable
- you want the cleanest implementation

### Option B — Keep the current minimum target and gate the feature
Keep iPadOS 17 support for the app overall, but make Foundation Models available only on supported OS/device combinations.

Best when:
- you still want Prism to run on older iPads
- you are willing to show an unavailable state or fallback mode

### Recommendation
If you want Foundation Models specifically, I would still recommend **Option B first**:
- keep the current app target if possible
- add compile-time / runtime availability gates
- show a clear unsupported-device message
- only raise the minimum target later if Prism fully commits to Apple Intelligence-era devices

This keeps the migration lower risk.

## Recommended implementation approach

## 1. Refactor backend selection out of `ConversationViewModel`
Right now `ConversationViewModel.confirmSend()` creates `OpenAIStreamingProvider` directly. That tightly couples the UI flow to the cloud implementation.

### Planned change
Introduce a backend factory/resolver layer.

Suggested additions:
- `Services/LLMBackend.swift`
- `Services/LLMProviderFactory.swift`

Example shape:

```swift
enum LLMBackend: String, Codable {
    case foundationModels
    case remote
    case auto
}
```

```swift
protocol LLMProviderFactory {
    func makeProvider(settings: AppSettings, keychainService: KeychainServicing) throws -> LLMProvider
}
```

Responsibilities:
- choose Foundation Models when available and selected
- fall back to remote if the user chose remote
- optionally support an `auto` mode later
- centralize availability and configuration errors

This is the most important structural change in the plan.

## 2. Extend the provider layer for local availability and non-network errors
The current `LLMProvider` protocol is simple and still usable:

```swift
protocol LLMProvider {
    func streamResponse(messages: [ChatMessage]) -> AsyncThrowingStream<String, Error>
}
```

Keep that surface for v1.

But extend `LLMError` to represent local-model conditions, for example:
- `unsupportedDevice`
- `unsupportedOS`
- `modelUnavailable`
- `generationFailed(String)`
- `safetyRestricted`

This will let Settings and the conversation UI show actionable messages instead of generic transport failures.

## 3. Add a `FoundationModelsProvider`
Create:
- `Services/FoundationModelsProvider.swift`

This provider should:
- translate `ChatMessage` history into the framework’s session/input format
- start generation from the existing conversation turns
- stream partial output back through `AsyncThrowingStream`
- map framework-specific errors into `LLMError`
- remain isolated behind availability checks

### Design notes
Because the Foundation Models framework is app-feature-oriented rather than a generic hosted-chat clone, Prism should not try to mirror the remote provider exactly.

Instead, adapt Prism to the framework’s strengths:
- concise responses
- summarization/reflection
- structured or guided generation where useful
- app-specific system instructions

### Prompting recommendation
Keep the system instruction short and local-model-friendly.

Current prompt:
- `Responses shouldn't be too extensive. Do not use emojis.`

That is already a good start. For Foundation Models, use a compact version like:
- concise
- grounded in the user’s handwritten note
- no unnecessary flourish
- no emojis

Avoid large, elaborate system prompts.

## 4. Add explicit availability gating
Foundation Models must not be treated as universally available.

Create a small capability helper:
- `Services/FoundationModelsAvailability.swift`

Responsibilities:
- compile-time availability wrapping with `@available(...)`
- runtime checks for OS support
- runtime checks for supported hardware class if needed
- a user-facing availability status enum

Suggested shape:

```swift
enum FoundationModelsSupport {
    case available
    case unsupportedOS
    case unsupportedDevice
    case unavailableTemporarily(String)
}
```

Use this in both:
- Settings UI
- provider factory

This avoids scattering availability logic around the app.

## 5. Rework Settings from “API config” to “AI backend config”
Current settings are heavily remote-centric:
- API key
- model
- base URL

That no longer fits the product if Foundation Models is the chosen direction.

### Planned changes in `Services/AppSettings.swift`
Add persisted settings for:
- `backend`
- `preferOnDeviceWhenAvailable` or `auto` backend mode
- optional `cloudFallbackEnabled`
- optional response-length/style settings if you want tuning later

Keep current remote settings only if you still want fallback.

Suggested additions:

```swift
@Published var backend: LLMBackend
@Published var cloudFallbackEnabled: Bool
```

### Planned changes in `Views/SettingsView.swift`
Replace the API-first section with something like:

#### AI section
- Backend: On Device / Cloud / Auto
- Foundation Models status: Available / Unsupported OS / Unsupported device
- Short note about privacy and offline behavior

#### Cloud fallback section
- API key
- model
- base URL
- only shown when Cloud or Auto is enabled

This reframes Prism correctly.

## 6. Update send flow to stop requiring an API key in all cases
Current behavior in `ConversationViewModel.confirmSend()`:
- loads API key first
- if missing, shows an error and opens Settings

That must change.

### New send flow
1. OCR completes
2. View model asks the provider factory for the selected backend
3. If backend is Foundation Models and available, proceed without API-key checks
4. If backend is Cloud, require API key as today
5. If backend is Auto, prefer Foundation Models and fall back to Cloud only when configured
6. Surface precise errors for unsupported device/OS or missing cloud config

### Important refactor
`ConversationViewModel` should no longer know how to construct providers directly.
It should depend on either:
- a ready-made `LLMService`, or
- a provider factory / backend coordinator

That will make testing much cleaner too.

## 7. Add a graceful unsupported-state UX
If the user is on an unsupported OS/device, the app should explain that clearly.

Recommended UX:
- disable the On Device backend option when unavailable
- show a short reason in Settings
- if the user somehow reaches send with an unavailable backend, present a recoverable error
- if Cloud fallback exists, offer a one-tap switch

This is especially important if Prism keeps iPadOS 17 support.

## 8. Keep conversation context smaller for on-device generation
Even though Foundation Models is OS-provided, context size still matters.

Prism currently builds message history from the conversation. For on-device generation, add a lightweight context policy:

Suggested v1 policy:
- include the system prompt
- include the most recent N turns
- cap total characters or turns
- drop older turns first

Possible later enhancement:
- summarize older turns into a compact memory note

Do not send unlimited history into the on-device path.

## 9. Add response-style guardrails tuned for on-device use
Prism is a handwriting-to-reflection app, not a broad chatbot.

That works in your favor.

For Foundation Models, tune the assistant around:
- reflection on the OCR’d text
- brief, useful responses
- clarification over speculation
- low verbosity by default

Add a tiny local prompt policy helper if needed:
- `Services/PromptBuilder.swift`

This is optional for v1, but it will help keep behavior stable across backends.

## 10. Add test coverage for backend routing and availability
Current tests cover `LLMService`, OCR, conversation persistence, and glyph behavior. Add backend-selection tests before wiring in the framework deeply.

Recommended new tests:
- `Tests/LLMProviderFactoryTests.swift`
- `Tests/FoundationModelsAvailabilityTests.swift`
- `Tests/ConversationViewModelBackendTests.swift`

Test cases:
- On Device selected + supported => Foundation provider used
- On Device selected + unsupported => precise error
- Cloud selected + missing API key => current error path
- Auto selected + on-device available => local provider preferred
- Auto selected + on-device unavailable + fallback enabled => remote provider used

## Proposed phases

## Phase 0 — Decision and platform validation
Goal: confirm the exact OS/device support boundary for Foundation Models in Prism.

Tasks:
- verify the exact minimum OS/Xcode requirements for the framework
- decide whether Prism raises its minimum deployment target or gates the feature
- decide whether Cloud fallback remains in scope
- define the supported-device message shown in Settings

Deliverable:
- a final compatibility matrix for Prism

## Phase 1 — Backend architecture refactor
Goal: make backend choice pluggable before introducing the framework.

Tasks:
- add `LLMBackend`
- add provider factory/coordinator
- move provider construction out of `ConversationViewModel`
- extend `AppSettings` with backend selection
- update `SettingsView` to show backend selection
- add tests for backend routing

Deliverable:
- app can switch between backends structurally, even if Foundation Models is still stubbed

## Phase 2 — Foundation Models provider spike
Goal: prove Prism can generate and stream on-device responses using the framework.

Tasks:
- implement `FoundationModelsProvider`
- add availability helper
- adapt `ChatMessage` history into the framework’s session/input format
- stream text back into `conversation.appendToLastAssistantTurn(chunk:)`
- validate on a real supported iPad

Success criteria:
- send works without API key in On Device mode
- responses stream into the existing assistant turn UI
- cancellation still works correctly if supported by the generation task model
- unsupported devices fail gracefully

## Phase 3 — Productize the user experience
Goal: make the on-device path feel intentional, not hidden.

Tasks:
- add Foundation Models status messaging in Settings
- explain privacy/offline behavior
- tighten local prompt defaults
- trim context for on-device generation
- improve error copy for unsupported states

Deliverable:
- user can understand when and why on-device AI works

## Phase 4 — Optional cloud fallback polish
Goal: preserve resilience for unsupported devices or quality-sensitive use cases.

Tasks:
- keep remote provider available behind Settings
- add Auto mode if still desired
- only require API key when remote path is selected or used as fallback
- optionally label responses as On Device or Cloud for debugging

Deliverable:
- Prism works across a wider range of iPads without confusing setup

## Files likely to change

### New files
- `Services/LLMBackend.swift`
- `Services/LLMProviderFactory.swift`
- `Services/FoundationModelsProvider.swift`
- `Services/FoundationModelsAvailability.swift`
- `Services/PromptBuilder.swift` (optional)
- `Tests/LLMProviderFactoryTests.swift`
- `Tests/FoundationModelsAvailabilityTests.swift`
- `Tests/ConversationViewModelBackendTests.swift`

### Existing files to modify
- `Services/LLMProvider.swift`
- `Services/AppSettings.swift`
- `Views/SettingsView.swift`
- `Views/ConversationViewModel.swift`
- `Prism.xcodeproj/project.pbxproj`

## Acceptance criteria

1. Prism can generate assistant responses using Apple Foundation Models on supported devices.
2. On-device mode does not require an API key or base URL.
3. Unsupported OS/device combinations are detected and explained clearly.
4. Existing conversation streaming UI continues to work.
5. Cloud mode still works if retained.
6. Backend selection lives in Settings instead of being hardcoded in the send flow.
7. The implementation keeps Foundation Models-specific logic isolated behind the provider layer.

## Risks and mitigations

### Risk 1: Deployment target conflict
Foundation Models may require a newer OS than Prism currently targets.

Mitigation:
- gate with availability first
- only raise deployment target if product direction is confirmed

### Risk 2: Framework behavior differs from remote chat APIs
The framework is not meant to be a drop-in hosted-chat clone.

Mitigation:
- tailor Prism’s prompt and UX for concise note reflection
- do not force one-to-one parity with cloud behavior

### Risk 3: Unsupported-device confusion
Users may expect “on-device AI” to work everywhere.

Mitigation:
- expose clear status in Settings
- provide Cloud fallback if desired
- make errors actionable

### Risk 4: Context growth hurts quality or latency
Even on-device frameworks benefit from smaller prompts.

Mitigation:
- trim older turns
- keep prompts short
- optimize for short assistant responses

## Recommendation summary
Build this in two steps:

1. **Refactor Prism around selectable backends first**
2. **Add `FoundationModelsProvider` as the primary on-device implementation for supported iPads**

That gives you the Apple-native path you want without entangling the rest of the app with OS-specific assumptions. It also preserves the option to keep Cloud fallback during the transition.
