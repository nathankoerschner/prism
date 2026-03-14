# Local LLMs in an iOS App: Research for Prism

**Date:** 2026-03-14  
**Project:** Prism  
**Scope:** Deep research into replacing Prism’s current network LLM dependency with an on-device or otherwise local LLM strategy for iPadOS/iOS.

---

## Executive summary

Prism is a good candidate for a local-LLM pivot.

The app is already:
- iPad-first
- on iPadOS 17
- using a provider abstraction (`LLMProvider`)
- sending short text prompts derived from OCR rather than huge multimodal contexts

That makes the migration materially easier than in many apps.

### Bottom-line recommendation

**Recommended primary path: use Apple MLX Swift / MLX Swift LM for Prism’s first local-LLM implementation.**

Why:
- It has the best fit with Prism’s current stack: native Swift, async/await, streaming, iOS support, Hugging Face model download support, and working example apps.
- It preserves Prism’s current provider architecture cleanly: add a `LocalLLMProvider` beside the current OpenAI-compatible provider.
- It is much lower effort than building a full custom Core ML conversion + runtime stack.
- It is more Apple-native and less integration-heavy than embedding C++-first llama.cpp directly.

### Important caveat

Apple describes **MLX as intended for research rather than production deployment of models in apps**. In practice, Apple also ships and maintains iOS/macOS MLX Swift examples that run LLMs locally, and the ecosystem is moving quickly. So I would treat MLX as the **best pragmatic path for a product spike and likely first shipping version**, but not as the only long-term option.

### Strategic view

For Prism, the best long-term architecture is likely:

1. **Near-term:** MLX-backed local provider for iPadOS 17+
2. **Optional medium-term:** add **Foundation Models** as a second provider on newer Apple Intelligence devices/OS versions
3. **Optional long-term:** move selected models to **Core ML** only if you need tighter hardware optimization, stricter packaging, or more control over memory/perf
4. Keep the current remote provider as a fallback for older devices or “high quality” mode

---

## Prism-specific context

From the current codebase:
- Prism currently uses an **OpenAI-compatible streaming provider** in `Services/LLMService.swift`
- The provider boundary is already abstracted via `Services/LLMProvider.swift`
- Deployment target is **iPadOS 17.0**
- The app target is **iPad-only** (`TARGETED_DEVICE_FAMILY = 2`)

That matters because:
- iPad hardware is generally better for local inference than older iPhones
- the existing `LLMProvider` protocol means the app does **not** need a wholesale conversation architecture rewrite
- Prism’s prompt shape is relatively friendly to local models: OCR text + prior turns, not giant tool-heavy agent loops

---

## What “local LLM” can mean on Apple platforms

There are really four different paths:

### 1. Apple Foundation Models framework
Use Apple’s built-in on-device model exposed by the OS.

### 2. MLX Swift / MLX Swift LM
Run open-weight models in Apple’s MLX runtime from Swift.

### 3. llama.cpp
Run GGUF models locally using the llama.cpp runtime, typically via Metal on Apple hardware.

### 4. Core ML converted custom model
Convert a model to Core ML, then own the full runtime and generation loop yourself.

These are not interchangeable. They optimize for different things.

---

## Comparative recommendation matrix

| Option | Best for | Biggest upside | Biggest downside | Fit for Prism |
|---|---|---|---|---|
| **Foundation Models** | Newest Apple devices and newest OS only | Easiest Apple-native API, guided generation, no model download burden | Requires Apple Intelligence-compatible devices and newer OS; Apple’s model is not meant as a general world-knowledge chatbot | Good secondary option, not primary today |
| **MLX Swift / MLX Swift LM** | Fastest path to local open models in Swift | Native Swift APIs, examples on iOS, model download + streaming support | Apple still frames MLX as research-oriented; model/device tuning still needed | **Best primary choice** |
| **llama.cpp** | Broadest model compatibility and mature local runtime | Huge GGUF ecosystem, very mature, prebuilt XCFramework available | More C++/binary integration burden, more platform glue in Swift | Strong backup option |
| **Core ML custom conversion** | Maximum Apple-specific optimization/control | Potentially best hardware integration and smallest polished runtime | Highest engineering cost, conversion pipeline complexity, KV-cache/runtime work | Good later optimization path |

---

## Research findings by option

## Option A: Apple Foundation Models framework

### What it is
Apple’s Foundation Models framework gives apps access to Apple’s on-device language model.

Apple says it is for:
- language understanding
- structured output
- tool calling
- app-specific intelligent features

From Apple’s 2025 model update writeup:
- the on-device model is approximately **3B parameters**
- it is optimized for Apple silicon
- it is exposed to developers through the Foundation Models framework
- it supports guided generation and tool calling
- Apple explicitly says it is **not designed to be a chatbot for general world knowledge**

### Why it is attractive
- Most Apple-native option
- No custom model packaging if the model is provided by the OS
- Strong support for typed output / constrained decoding
- Potentially excellent UX for extraction, summarization, refinement, and app-specific tasks
- Privacy story is extremely strong

### Why it is not the primary recommendation for Prism
- It depends on **newer OS versions** and **Apple Intelligence-compatible hardware**
- Prism is currently iPadOS 17, so this does not cover current minimum deployment
- Apple positions the model around app features, summarization, extraction, and tool use rather than as a broad replacement for Claude-class chat quality

### Best use in Prism
Treat Foundation Models as a **future provider**, not the only local strategy.

It could be excellent for:
- OCR cleanup
- summarization
- rewriting handwriting into clearer prose
- extracting tasks, dates, tags, or notes from handwritten content

It may be less ideal if Prism’s goal is “replace Claude with a comparable general-purpose chat model” on all supported devices.

### Verdict
**Promising as a future Apple-native provider, but not enough coverage for Prism’s current deployment target.**

---

## Option B: MLX Swift / MLX Swift LM

### What it is
MLX is Apple’s array framework for Apple silicon. MLX Swift brings it into Swift, and **MLX Swift LM** provides reusable LLM/VLM libraries.

Relevant findings:
- Apple’s Swift.org post says MLX is intended for **research** and not specifically for production app deployment
- Apple maintains **MLX Swift examples**, including iOS/macOS LLM apps
- `mlx-swift-examples` includes:
  - `LLMBasic`
  - `LLMEval`
  - `MLXChatExample`
- `LLMEval` runs on both **iOS and macOS**, downloads models from Hugging Face, and streams output
- `MLX Swift LM` has simple APIs like loading a model and creating a `ChatSession`

### Why it is the best fit for Prism
1. **Swift-native integration**  
   No need to build your app around a C++ runtime.

2. **Streaming support**  
   Prism already streams text into the conversation UI. MLX examples already do this.

3. **Hugging Face model download support**  
   This is important because bundling multi-GB weights inside the app is usually the wrong first move.

4. **Working iOS examples**  
   Apple’s examples are directly relevant to Prism.

5. **Flexible model experimentation**  
   You can try several small instruct models before committing.

### iOS-specific notes from Apple’s examples
The `LLMEval` example explicitly notes:
- it downloads models from Hugging Face
- it enables **Outgoing Connections (Client)** in sandboxed contexts
- it uses the **Increased Memory Limit entitlement** on iOS
- it sets `Memory.cacheLimit = 20 * 1024 * 1024` to limit buffer cache growth

These are important real-world signals that local LLMs on iOS are feasible, but memory pressure is a first-class concern.

### Strengths
- Very low impedance mismatch with Prism’s codebase
- Apple ecosystem momentum
- Good for text-only local chat
- Good path for on-device experimentation and iteration

### Weaknesses
- MLX is still framed as research-oriented
- You still have to manage device compatibility, model download, cache paths, and memory lifecycle carefully
- Model quality varies a lot; the runtime is not the whole story

### Best use in Prism
**Primary implementation path.**

I would use MLX to build:
- `LocalLLMProvider`
- `LocalModelManager`
- downloadable model catalog
- per-device model gating
- streamed local generation

### Verdict
**Best first implementation choice for Prism.**

---

## Option C: llama.cpp

### What it is
`llama.cpp` is the most widely used portable local-LLM runtime in the open ecosystem. It supports Apple hardware well, including Metal acceleration, and it supports the GGUF model format.

Important findings:
- Apple silicon is a first-class target in llama.cpp
- llama.cpp now offers a prebuilt **XCFramework** for iOS/macOS/tvOS/visionOS consumption
- it exposes an OpenAI-compatible server, but that server path is more relevant on desktop than inside an iOS app
- it supports a very wide range of model families and quantizations

### Why it is attractive
- Most mature open local-LLM ecosystem
- GGUF is everywhere
- Easier to find community-tested models and quantizations
- Broad model coverage often arrives faster than on more Apple-specific runtimes

### Why it is not the first recommendation here
- Integration is less idiomatic for a pure Swift app
- You’re likely dealing with binary targets or C/C++ bridging
- You inherit more lower-level runtime/platform complexity
- It is a better fit when “support the broadest set of models” matters more than “ship fast in SwiftUI”

### Why it still matters a lot
If MLX gives you trouble with:
- model coverage
n- generation bugs
- memory behavior on certain devices
- or packaging friction

then llama.cpp is the most credible fallback.

### Good pragmatic middle ground
There are emerging Swift packages such as **LocalLLMClient** that wrap:
- MLX
- llama.cpp
- Foundation Models

behind a single Swift API.

That kind of abstraction is attractive for experimentation, but I would still be cautious about making a young wrapper your core dependency before validating the underlying runtimes directly.

### Verdict
**Strong backup path, especially if you want GGUF ecosystem breadth or MLX becomes painful.**

---

## Option D: Core ML custom-converted model

### What it is
Convert an open model to Core ML and own the app-side inference loop.

### Why it is attractive
Apple’s own Core ML Llama research shows the ceiling here can be impressive if you do the work:
- fused SDPA
- stateful KV cache
- flexible inputs
- int4 quantization

Apple reports that on a Mac M1 Max, an int4 Core ML Llama 3.1 8B configuration reached about **33 tokens/s** with a model size reduction from roughly **16 GB to 4.2 GB**.

That writeup is valuable because it shows the shape of the optimization problem:
- KV cache management matters enormously
- quantization matters enormously
- stateful inference matters enormously
- naive conversion is not enough

### Why it is not the first recommendation
For Prism, this is probably too much complexity up front.

You would be taking on:
- model conversion pipeline
- tokenizer packaging
- generation loop ownership
- KV-cache handling
- shape management
- quantization experimentation
- per-model maintenance burden

That is justified only if you need:
- maximal control
- tighter offline packaging
- predictable production runtime behavior
- or substantially better perf than MLX/llama.cpp can offer for your target devices

### Verdict
**Not the right first step for Prism, but a strong later optimization path if local LLM becomes a core differentiator.**

---

## Recommended architecture for Prism

## 1. Keep the provider boundary

Prism already has:

```swift
protocol LLMProvider {
    func streamResponse(messages: [ChatMessage]) -> AsyncThrowingStream<String, Error>
}
```

This is exactly the seam you want.

Recommended provider set:
- `OpenAIStreamingProvider` or rename to `RemoteLLMProvider`
- `LocalMLXProvider`
- later: `FoundationModelsProvider`
- later if needed: `LlamaCPPProvider`

## 2. Add a model manager, not just a provider

A local model is not just another network request. You need explicit lifecycle management.

Recommended new component:
- `Services/LocalModelManager.swift`

Responsibilities:
- download model files
- track download progress
- verify local availability
- load/unload model
- handle memory pressure
- expose model state to settings/UI
- pick default model based on device class

## 3. Separate “conversation provider” from “model asset management”

Do not bury model download logic inside `streamResponse`.

You want:
- a clean provider that assumes a model is available or returns a specific error
- a manager that owns preload, upgrade, delete, and storage policy

---

## What model size is realistic on iPad/iPhone?

This is the most important product question.

### Practical guidance
For a handwriting-to-chat app, the most realistic starting class is:
- **1B to 4B instruct models**, quantized

Why:
- They are much more feasible on-device than 7B+
- They are good enough for rewriting, summarization, short Q&A, note expansion, and reflection
- They fit Prism’s likely interaction style better than giant chat-first agentic workloads

### Suggested model tiers

#### Tier 1: broadest feasibility
- ~0.5B to 1.7B, quantized
- Best for: OCR cleanup, lightweight journaling reflection, short answers
- Tradeoff: quality ceiling is limited

#### Tier 2: likely sweet spot
- ~1.5B to 4B, quantized
- Best for: decent conversational quality while still being feasible on newer iPads
- This is the likely Prism target tier

#### Tier 3: premium-device mode
- ~7B to 8B, quantized
- Feasible on stronger devices with memory entitlement and patience
- More likely to be “Pro device only” rather than universal

### Strong recommendation
Do **not** start by chasing “Claude replacement quality” on-device.

Start by asking:
- What local tasks matter most in Prism?
- Do we need deep reasoning, or mainly reflective notebook assistance?
- Can the local path be framed as “private / instant / offline mode” rather than “best possible answer mode”?

That product framing makes the local pivot much more realistic.

---

## Candidate model families to test first

I would not hard-code one model without a bakeoff.

Instead, run a short evaluation across a few small instruct models in the **1B–4B quantized** class.

Suggested shortlist for an MLX-based spike:
- Qwen 1.5B–4B class, quantized MLX variants
- Gemma 1B–4B class, quantized variants
- SmolLM2 1.7B instruct, quantized

Selection criteria for Prism:
- response helpfulness on handwritten prompts
- adherence to concise tone
- low repetition rate
- acceptable time-to-first-token
- acceptable sustained tokens/sec
- memory stability on actual target iPads

For Prism specifically, I would optimize for:
- instruction-following
- concise writing assistance
- text cleanup / reflection
- low hallucination tendency on personal notes

---

## iOS-specific operational constraints

## 1. Memory pressure is the main risk

This is the biggest practical constraint, not raw compute.

Signals from the research:
- Apple’s MLX iOS example uses the **Increased Memory Limit entitlement**
- Apple’s own Core ML writeup is heavily focused on reducing KV-cache and weight memory
- local-LLM wrapper projects also explicitly call out the increased-memory entitlement

Implications for Prism:
- model choice must be gated by device class
- load only one active model at a time
- support explicit unload/delete
- respond to memory warnings aggressively
- keep conversation context trimmed or summarized

## 2. First-run model download is a product feature, not an implementation detail

Bundling multi-GB models directly in the app is usually a poor starting point.

Prefer:
- ship the app without large model weights
- let users opt into downloading a model
- show size, device recommendation, and offline tradeoffs clearly

Storage location:
- app support / documents-like managed storage
- versioned model folders
- room for future delete/re-download

## 3. Warm-up latency matters

Even after download, the first model load may be expensive.

UX recommendations:
- explicit “Prepare model” step
- progress UI
- ability to preload from settings
- avoid doing first load at the exact moment the user taps Send

## 4. Thermal/battery behavior matters

Long local generations can heat the device and drain battery.

For Prism, this suggests:
- default shorter outputs
- cancel generation aggressively
- prefer concise assistant style
- set sensible max token defaults

## 5. Context windows are not free

Your existing app sends the whole conversation history to the remote model.

Local inference changes that tradeoff.

Recommended adaptation:
- window recent turns
- summarize old turns into a compact memory block
- cap context per device tier

## 6. Licensing and redistribution matter

For open-weight models, you must check:
- redistribution rights
- commercial-use rights
- attribution requirements
- whether bundling weights in-app is allowed

This is manageable, but it means model choice is partly legal/product, not only technical.

---

## What a good first Prism implementation looks like

## Phase 1: technical spike

Goal: prove local generation works inside Prism with minimal UI churn.

Implement:
- `LocalMLXProvider`
- a hard-coded test model
- streamed output into the existing assistant turn UI
- manual “Load model” action in Settings

Success criteria:
- loads on a real target iPad
- streams reliably
- can cancel
- does not crash under memory pressure for normal prompts

## Phase 2: productize model management

Add:
- downloadable model catalog
- progress UI
- storage usage UI
- delete/unload actions
- device recommendations per model
- local-vs-remote mode picker

## Phase 3: context and quality tuning

Add:
- prompt template tuned for local models
- shorter system prompt
- context trimming/summarization
- generation parameter tuning
- local-model bakeoff harness

## Phase 4: optional provider expansion

Add one or both:
- `FoundationModelsProvider` on supported new devices/OS
- `LlamaCPPProvider` if you need broader GGUF coverage than MLX gives you

---

## Concrete recommendation for Prism

### Recommended first ship target

**Build a local provider on top of MLX Swift LM, and frame it as an on-device/offline mode for newer iPads.**

### Product positioning I’d recommend

Offer users modes such as:
- **On-device**: private, offline, faster startup after download, lower quality ceiling
- **Cloud**: best quality, requires network/API key

This avoids overpromising that the local path matches Claude-class quality.

### Technical recommendation

Implement these new concepts:
- `LocalMLXProvider`
- `LocalModelManager`
- `LocalModelDescriptor`
- `LLMBackend` enum in settings

Suggested settings options:
- Backend: Cloud / On-device / Auto
- Local model selection
- Preload on launch
- Delete model
- Max response length

### Why not jump straight to Core ML?

Because Prism’s biggest immediate need is **shipping a good local experience**, not maximizing benchmark elegance.

MLX gets you there faster.

### Why not jump straight to llama.cpp?

Because Prism is already a clean SwiftUI app with a small provider surface. MLX fits that shape better.

If MLX disappoints on model compatibility or stability, then switch or add llama.cpp.

---

## Risks and mitigations

| Risk | Why it matters | Mitigation |
|---|---|---|
| Local model quality disappoints users | Small models are weaker than Claude/GPT-class APIs | Position local mode for privacy/offline; keep cloud fallback |
| Memory crashes on some devices | Biggest on-device failure mode | Device gating, increased-memory entitlement, smaller default model |
| First-run setup is too heavy | Multi-GB download can feel like friction | Clear onboarding, optional download, progress UI, recommended model badges |
| Context gets too expensive | Local inference degrades with long chats | Summarize older turns, trim prompt window |
| MLX API/runtime changes | Apple still frames MLX as research-oriented | Keep provider abstraction; isolate MLX-specific code |
| Model licensing surprises | Some open models have usage constraints | Vet licenses before bundling or auto-downloading |

---

## Final recommendation

If I were making the call for Prism, I would do this:

1. **Proceed with a local LLM spike now**
2. **Use MLX Swift / MLX Swift LM as the first implementation path**
3. Start with a **small instruct model in the 1B–4B quantized range**
4. Keep the current cloud provider as fallback
5. Add a future Foundation Models provider later for the latest Apple devices
6. Only invest in custom Core ML conversion if local inference becomes central to the product and MLX/llama.cpp are no longer enough

That is the best balance of:
- shipping speed
- technical risk
- UX quality
- maintainability
- and fit with Prism’s current architecture

---

## Source notes

Primary sources used in this research:

### Apple / official
- Apple Machine Learning Research — **On Device Llama 3.1 with Core ML**  
  https://machinelearning.apple.com/research/core-ml-on-device-llama
- Swift.org — **On-device ML research with MLX and Swift**  
  https://www.swift.org/blog/mlx-swift/
- Apple ML Research — **Updates to Apple’s On-Device and Server Foundation Language Models**  
  https://machinelearning.apple.com/research/apple-foundation-models-2025-updates
- Apple Newsroom — **Foundation Models framework unlocks new app experiences powered by Apple Intelligence**  
  https://www.apple.com/newsroom/2025/09/apples-foundation-models-framework-unlocks-new-intelligent-app-experiences/
- Apple Developer search result / docs entry — **Foundation Models**  
  https://developer.apple.com/documentation/FoundationModels

### MLX
- `ml-explore/mlx-swift-examples`  
  https://github.com/ml-explore/mlx-swift-examples
- `ml-explore/mlx-swift-examples` — `LLMEval` README  
  https://github.com/ml-explore/mlx-swift-examples/blob/main/Applications/LLMEval/README.md
- `ml-explore/mlx-swift-lm`  
  https://github.com/ml-explore/mlx-swift-lm

### llama.cpp / local wrappers
- `ggml-org/llama.cpp`  
  https://github.com/ggml-org/llama.cpp
- `tattn/LocalLLMClient`  
  https://github.com/tattn/LocalLLMClient
- llama.cpp discussion re: iOS usage  
  https://github.com/ggml-org/llama.cpp/discussions/4423

### Additional Core ML / Swift ecosystem context
- Hugging Face — **Releasing Swift Transformers: Run On-Device LLMs in Apple Devices**  
  https://huggingface.co/blog/swift-coreml-llm
- `huggingface/swift-transformers`  
  https://github.com/huggingface/swift-transformers

---

## Suggested next step

If you want, I can take the next step and turn this into a concrete Prism implementation plan, including:
- recommended package dependencies
- new Swift types/files to add
- a proposed `LocalMLXProvider` design
- settings/UI changes
- and a phased migration plan from the current OpenAI-compatible provider.
