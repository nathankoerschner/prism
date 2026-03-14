# Local LLM Integration Research: SmolLM2 for Prism

**Date:** March 14, 2026  
**Status:** Research / Proposal

---

## Executive Summary

Prism currently relies on cloud-based LLM APIs (OpenAI-compatible endpoints) for generating responses. This document explores integrating **SmolLM2** — a family of compact language models from HuggingFace — to run **entirely on-device** on iPad. This would enable offline use, eliminate API costs, and provide instant responses with zero network latency.

**Recommendation:** Use **Apple's MLX Swift** framework with the **SmolLM2-1.7B-Instruct** model (4-bit quantized). MLX is Apple's first-party ML framework optimized for Apple Silicon, has native Swift/SwiftUI support, runs on iPad (iPadOS 17+), and provides streaming text generation out of the box. The existing `LLMProvider` protocol makes this a clean addition.

---

## 1. SmolLM2 Model Options

SmolLM2 comes in three sizes:

| Model | Parameters | RAM (FP16) | RAM (Q4) | Quality | Speed on iPad |
|-------|-----------|------------|----------|---------|---------------|
| SmolLM2-135M | 135M | ~270MB | ~100MB | Low — basic completions, poor reasoning | Very fast (100+ tok/s) |
| SmolLM2-360M | 360M | ~720MB | ~250MB | Low-medium — better coherence | Fast (60-80 tok/s) |
| SmolLM2-1.7B-Instruct | 1.7B | ~3.4GB | **~1.2GB** | **Medium — usable for short Q&A** | Moderate (15-30 tok/s) |

### Quality Assessment

- **135M/360M:** Too small for conversational use. Responses are often incoherent or repetitive. Suitable only for autocomplete-style tasks.
- **1.7B-Instruct:** The sweet spot. Trained with SFT + DPO, supports instruction following, summarization, and basic Q&A. Quality is noticeably below GPT-4o or Claude, but **usable for quick offline answers**. Some users report issues with punctuation and reasoning compared to Qwen2.5-1.5B.
- **Benchmarks (1.7B-Instruct):** IFEval ~50%, MT-Bench ~4.9, HellaSwag ~66%, ARC ~55%

### Recommendation

Use **SmolLM2-1.7B-Instruct** as the default local model. Optionally offer 360M as a "fast/lightweight" option for older iPads with less RAM. The 135M is not worth offering for conversational use.

---

## 2. Runtime Framework Options

Three viable approaches for running SmolLM2 on iPad:

### Option A: Apple MLX Swift ⭐ **RECOMMENDED**

- **Repo:** `ml-explore/mlx-swift` + `ml-explore/mlx-swift-lm`
- **What it is:** Apple's official ML array framework for Apple Silicon, with a dedicated LLM library
- **Pros:**
  - First-party Apple framework, optimized for Metal GPU on A-series/M-series chips
  - Native Swift API with async/await streaming
  - `mlx-swift-lm` provides ready-to-use LLM loading + text generation
  - Supports HuggingFace model download built-in
  - Works on iOS 17+ / iPadOS 17+ (matches Prism's deployment target)
  - Active development with examples: `LLMEval`, `MLXChatExample`, `LLMBasic`
  - MIT license
- **Cons:**
  - Metal shaders must be built via Xcode (not pure SwiftPM CLI)
  - Newer framework, API may evolve
  - Model format is MLX-specific (need MLX-format weights from HuggingFace `mlx-community`)

### Option B: llama.cpp via LocalLLMClient or StanfordBDHG

- **What it is:** C++ inference engine wrapped for Swift via SPM
- **Pros:**
  - Extremely mature, battle-tested engine
  - GGUF format has huge model ecosystem
  - `LocalLLMClient` package provides clean Swift streaming API
  - Can run both llama.cpp and MLX backends
- **Cons:**
  - C++ interop requires `unsafeFlags` in SPM (breaks semantic versioning)
  - Stanford fork packages it as XCFramework binary to work around this
  - More complex build setup
  - Not Apple-native; doesn't leverage Neural Engine as efficiently

### Option C: Core ML Conversion

- **What it is:** Convert SmolLM2 to `.mlmodel` format via `coremltools`
- **Pros:**
  - Deepest Apple hardware integration (Neural Engine + GPU + CPU scheduling)
  - Standard Apple deployment path
- **Cons:**
  - Complex conversion pipeline (Python, coremltools, tracing)
  - Large model files (~2x the quantized weight size)
  - Less community tooling for LLM-style autoregressive generation
  - KV-cache management is manual and complex
  - Apple's own research blog shows this is significantly more work than MLX

### Verdict

**MLX Swift is the clear winner.** It's Apple-native, has the simplest integration path, provides streaming LLM generation out of the box, and the `mlx-community` on HuggingFace already hosts SmolLM2 models in the right format.

---

## 3. Implementation Plan

### 3.1 Add SPM Dependencies

In `Prism.xcodeproj`, add two package dependencies:

```
https://github.com/ml-explore/mlx-swift-lm  (from: "1.0.0")
```

This pulls in:
- `MLXLLM` — LLM model loading and generation
- `MLXLMCommon` — Shared types (GenerateResult, etc.)
- `MLX` — Core array framework (transitive)

### 3.2 Create `LocalLLMProvider`

Implement the existing `LLMProvider` protocol with an MLX-backed local provider:

```swift
import MLXLLM
import MLXLMCommon
import MLX

final class LocalLLMProvider: LLMProvider {
    
    private var modelContainer: ModelContainer?
    private let modelID: String  // e.g. "mlx-community/SmolLM2-1.7B-Instruct-4bit"
    
    enum LocalLLMError: LocalizedError {
        case modelNotLoaded
        case generationFailed(String)
        
        var errorDescription: String? {
            switch self {
            case .modelNotLoaded: return "Local model is not loaded yet."
            case .generationFailed(let msg): return "Generation failed: \(msg)"
            }
        }
    }
    
    init(modelID: String = "mlx-community/SmolLM2-1.7B-Instruct-4bit") {
        self.modelID = modelID
    }
    
    /// Download and load the model into memory. Call once at startup or on-demand.
    func loadModel(onProgress: @escaping (Double) -> Void) async throws {
        let configuration = ModelConfiguration(id: modelID)
        let container = try await MLXLLM.load(configuration: configuration) { progress in
            onProgress(progress.fractionCompleted)
        }
        self.modelContainer = container
    }
    
    var isLoaded: Bool { modelContainer != nil }
    
    func streamResponse(messages: [ChatMessage]) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            Task {
                guard let container = modelContainer else {
                    continuation.finish(throwing: LocalLLMError.modelNotLoaded)
                    return
                }
                
                do {
                    // Convert Prism ChatMessages to MLX prompt format
                    let prompt = Self.formatPrompt(messages)
                    
                    let result = try await container.perform { (model, tokenizer) in
                        // Tokenize
                        let tokens = tokenizer.encode(text: prompt)
                        let inputIDs = MLXArray(tokens).expandedDimensions(axis: 0)
                        
                        // Generate with streaming
                        var generatedTokens: [Int] = []
                        for try await token in model.generate(inputIDs) {
                            generatedTokens.append(token)
                            let text = tokenizer.decode(generatedTokens)
                            // Yield incremental text
                            let prevText = tokenizer.decode(Array(generatedTokens.dropLast()))
                            let newChunk = String(text.dropFirst(prevText.count))
                            if !newChunk.isEmpty {
                                continuation.yield(newChunk)
                            }
                        }
                    }
                    
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: LocalLLMError.generationFailed(error.localizedDescription))
                }
            }
        }
    }
    
    /// Format messages into SmolLM2 chat template
    private static func formatPrompt(_ messages: [ChatMessage]) -> String {
        // SmolLM2-Instruct uses a simple chat template:
        // <|im_start|>system\n{system}<|im_end|>\n
        // <|im_start|>user\n{user}<|im_end|>\n
        // <|im_start|>assistant\n
        var prompt = ""
        for msg in messages {
            prompt += "<|im_start|>\(msg.role.rawValue)\n\(msg.content)<|im_end|>\n"
        }
        prompt += "<|im_start|>assistant\n"
        return prompt
    }
}
```

> **Note:** The exact MLX Swift LM API may differ slightly from the pseudocode above. Consult the `LLMBasic` and `LLMEval` example apps in `mlx-swift-examples` for the current canonical usage pattern. The key classes are `ModelContainer`, `ModelConfiguration`, and the `generate()` streaming API.

### 3.3 Add Model Management

Create a `LocalModelManager` to handle download, storage, and lifecycle:

```swift
@MainActor
final class LocalModelManager: ObservableObject {
    @Published var downloadProgress: Double = 0
    @Published var isDownloading = false
    @Published var isModelReady = false
    @Published var error: String?
    
    private let provider: LocalLLMProvider
    
    init(provider: LocalLLMProvider) {
        self.provider = provider
    }
    
    func downloadAndLoad() async {
        isDownloading = true
        error = nil
        do {
            try await provider.loadModel { [weak self] progress in
                Task { @MainActor in
                    self?.downloadProgress = progress
                }
            }
            isModelReady = true
        } catch {
            self.error = error.localizedDescription
        }
        isDownloading = false
    }
}
```

### 3.4 Update Settings UI

Add a new section to `SettingsView` for local model configuration:

```swift
Section("Local Model") {
    Toggle("Use on-device model", isOn: $settings.useLocalModel)
    
    if settings.useLocalModel {
        Picker("Model Size", selection: $settings.localModelSize) {
            Text("SmolLM2-1.7B (Best quality)").tag("1.7B")
            Text("SmolLM2-360M (Faster)").tag("360M")
        }
        
        if localModelManager.isDownloading {
            ProgressView("Downloading model…", value: localModelManager.downloadProgress)
        } else if localModelManager.isModelReady {
            Label("Model ready", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
        } else {
            Button("Download Model") {
                Task { await localModelManager.downloadAndLoad() }
            }
        }
        
        Text("The model will be stored locally (~1.2 GB). No internet needed after download.")
            .font(.footnote)
            .foregroundStyle(.secondary)
    }
}
```

### 3.5 Wire Up Provider Selection

In `ConversationViewModel` (or wherever the LLM provider is initialized), switch based on settings:

```swift
func makeProvider() -> LLMProvider {
    if settings.useLocalModel, localLLMProvider.isLoaded {
        return localLLMProvider
    } else {
        // Fall back to cloud API
        guard let apiKey = try? keychainService.loadAPIKey() else {
            // handle missing key
        }
        let config = LLMConfiguration(
            apiKey: apiKey,
            model: settings.model,
            baseURL: settings.baseURL
        )
        return OpenAIStreamingProvider(configuration: config)
    }
}
```

### 3.6 Update AppSettings

```swift
@Published var useLocalModel: Bool {
    didSet { defaults.set(useLocalModel, forKey: Keys.useLocalModel) }
}

@Published var localModelSize: String {
    didSet { defaults.set(localModelSize, forKey: Keys.localModelSize) }
}

var localModelID: String {
    switch localModelSize {
    case "360M": return "mlx-community/SmolLM2-360M-Instruct-4bit"
    default: return "mlx-community/SmolLM2-1.7B-Instruct-4bit"
    }
}
```

---

## 4. Architecture Diagram

```
┌──────────────────────────────────────────┐
│              ConversationViewModel        │
│                                          │
│  makeProvider() ──► LLMProvider protocol  │
│                         │                │
│           ┌─────────────┼──────────────┐ │
│           │             │              │ │
│    ┌──────▼──────┐ ┌────▼─────────┐    │ │
│    │ OpenAI      │ │ LocalLLM     │    │ │
│    │ Streaming   │ │ Provider     │    │ │
│    │ Provider    │ │ (MLX Swift)  │    │ │
│    └──────┬──────┘ └────┬─────────┘    │ │
│           │             │              │ │
│      Cloud API     On-Device           │ │
│      (network)     MLX + Metal GPU     │ │
│                    SmolLM2 weights     │ │
└──────────────────────────────────────────┘
```

---

## 5. Memory & Performance Considerations

### iPad Memory Budgets

| iPad | RAM | Available for App | Can Run 1.7B Q4? |
|------|-----|-------------------|-------------------|
| iPad Air (M1/M2) | 8GB | ~5-6GB | ✅ Yes, comfortably |
| iPad Pro (M1-M4) | 8-16GB | ~5-12GB | ✅ Yes |
| iPad (10th gen, A14) | 4GB | ~2-3GB | ⚠️ Tight — may crash |
| iPad mini (A15/A17) | 4-8GB | ~2-5GB | ⚠️ 4GB models risky |

### Recommended Approach
- **Default to 1.7B-Q4** on iPads with 8GB+ RAM
- **Auto-select 360M-Q4** on 4GB devices
- Detect available memory at runtime via `os_proc_available_memory()`
- Unload model when app backgrounds (respond to `scenePhase` changes)

### Expected Performance (1.7B-Q4 on M-series iPad)
- **Model load time:** 2-4 seconds (from disk after initial download)
- **First token latency:** ~200-500ms
- **Generation speed:** 15-30 tokens/second
- **Download size:** ~1.2 GB (one-time)

---

## 6. UX Considerations

### First-Time Experience
1. User sees "Try offline mode" option in Settings
2. Tapping it shows model size info and a Download button
3. Progress bar during download (~1.2 GB, requires WiFi)
4. Once downloaded, a toggle enables local mode
5. Cloud mode remains available as fallback

### Quality Expectations
- Add a subtle banner when using local mode: *"Using on-device model · Responses may be less detailed"*
- Consider a "Switch to cloud for better answer" button on each response
- Local model excels at: short Q&A, summarization, brainstorming
- Local model struggles with: complex reasoning, code generation, long-form writing

### Offline Indicator
- Show a chip/badge in the conversation view: "🟢 Local" or "☁️ Cloud"
- When offline with no local model, show clear messaging about what's needed

---

## 7. File Changes Summary

| File | Action | Description |
|------|--------|-------------|
| `Prism.xcodeproj` | Modify | Add `mlx-swift-lm` SPM dependency |
| `Services/LocalLLMProvider.swift` | **New** | MLX-based `LLMProvider` implementation |
| `Services/LocalModelManager.swift` | **New** | Download, load, and lifecycle management |
| `Services/AppSettings.swift` | Modify | Add `useLocalModel`, `localModelSize` properties |
| `Views/SettingsView.swift` | Modify | Add Local Model settings section |
| `Views/ConversationView.swift` | Modify | Add local/cloud indicator badge |
| `Views/ConversationViewModel.swift` | Modify | Provider selection logic |
| `Models/Turn.swift` | Modify (optional) | Track which provider generated a response |

---

## 8. Risks & Mitigations

| Risk | Likelihood | Mitigation |
|------|-----------|------------|
| SmolLM2-1.7B quality disappoints users | Medium | Clear UX messaging; easy toggle back to cloud; consider also offering Qwen2.5-1.5B or Phi-3.5-mini as alternatives |
| Model too large for older iPads | Medium | Runtime memory check + auto-select smaller model |
| MLX Swift API changes | Low | Pin to specific version; MLX is backed by Apple |
| App rejected by App Store for model size | Low | Model downloaded on-demand (not bundled), common pattern |
| Metal shader compilation fails on CI | Low | Build via Xcode/xcodebuild, not pure SwiftPM CLI |

---

## 9. Alternative Models Worth Considering

If SmolLM2 quality doesn't meet the bar, these are drop-in alternatives via the same MLX Swift infrastructure:

| Model | Size (Q4) | Quality | Notes |
|-------|-----------|---------|-------|
| Qwen2.5-1.5B-Instruct | ~1.1GB | Better reasoning than SmolLM2 | Strong multilingual support |
| Phi-3.5-mini-Instruct (3.8B) | ~2.2GB | Significantly better | Needs 8GB+ iPad |
| Gemma-2-2B-Instruct | ~1.5GB | Comparable to SmolLM2 | Google model, good at short tasks |
| SmolLM2-1.7B-Instruct | ~1.2GB | Decent for size | Our primary candidate |

The `LLMProvider` protocol + MLX Swift architecture means swapping models is trivial — just change the HuggingFace model ID string.

---

## 10. Implementation Phases

### Phase 1: Foundation (1-2 days)
- Add `mlx-swift-lm` dependency to Xcode project
- Create `LocalLLMProvider` conforming to `LLMProvider`
- Test basic generation with SmolLM2-1.7B in a standalone view

### Phase 2: Integration (1-2 days)
- Wire `LocalLLMProvider` into `ConversationViewModel`
- Add provider selection logic
- Update `AppSettings` with local model preferences

### Phase 3: Model Management UX (1 day)
- Download progress UI in Settings
- Memory detection + model auto-selection
- Model deletion option

### Phase 4: Polish (1 day)
- Local/cloud indicator in conversation view
- Quality disclaimer banner
- Background/foreground model lifecycle
- Error handling for OOM scenarios

**Total estimated effort: 4-6 days**

---

## References

- [SmolLM2 on HuggingFace](https://huggingface.co/HuggingFaceTB/SmolLM2-1.7B-Instruct)
- [SmolLM2 GGUF quantizations](https://huggingface.co/QuantFactory/SmolLM2-135M-GGUF)
- [MLX Swift](https://github.com/ml-explore/mlx-swift)
- [MLX Swift LM](https://github.com/ml-explore/mlx-swift-lm)
- [MLX Swift Examples (LLMEval, MLXChatExample)](https://github.com/ml-explore/mlx-swift-examples)
- [MLX Community models on HuggingFace](https://huggingface.co/mlx-community)
- [LocalLLMClient (alternative)](https://github.com/tattn/LocalLLMClient)
- [Stanford SpeziLLM](https://github.com/StanfordSpezi/SpeziLLM)
- [Apple: On-device Llama 3.1 with Core ML](https://machinelearning.apple.com/research/core-ml-on-device-llama)
