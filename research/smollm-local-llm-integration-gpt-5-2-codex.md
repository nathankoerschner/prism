# Research: Integrating a high‑speed local SmolLM into Prism

## Summary (TL;DR)
Prism already supports OpenAI‑style streaming via `OpenAIStreamingProvider` and a configurable `baseURL` + `model`. The lowest‑risk path to a **local SmolLM** is to run an **OpenAI‑compatible server** (Ollama, LM Studio, llama.cpp server, vLLM) on the same machine or LAN and point Prism to it. This requires **no protocol changes** in the app and only small UX tweaks (optional API key, model suggestions, ATS exceptions for HTTP).

If you need **true on‑device** inference, you’ll need to embed a runtime (llama.cpp or MLC/MLX) and implement a new `LLMProvider` that streams tokens from the local runtime. That’s more work but avoids a background server and network calls.

---

## Current app integration points (important for SmolLM)
- **Streaming** is SSE‑based and assumes OpenAI chat completions schema:
  - `Services/LLMService.swift` → `OpenAIStreamingProvider.parseSSELine` expects `data: {"choices":[{"delta":{"content":"..."}}]}`.
- **Settings** already allow:
  - `baseURLString` (default `https://api.openai.com`)
  - `model` (freeform string)
- **ConversationViewModel** builds `LLMConfiguration` and requires an API key (currently **hard‑required** even if local).

This means any local SmolLM solution should ideally expose a **/v1/chat/completions** endpoint with OpenAI‑compatible streaming.

---

## Option A (recommended): Run SmolLM via an OpenAI‑compatible local server
This keeps the Swift code almost unchanged.

### A1) Ollama (fast, simple)
**Why:** easy install, OpenAI compatibility, good token streaming.

**Steps (host machine):**
1. Install Ollama: https://ollama.com
2. Pull a SmolLM model (names can vary; check `ollama search smollm`). Examples:
   ```bash
   ollama pull smollm2:135m
   # or
   ollama pull smollm2:360m
   ```
3. Ensure OpenAI‑compatible endpoint is enabled (Ollama provides this by default):
   - Base URL: `http://localhost:11434`
   - OpenAI path: `/v1/chat/completions`

**Prism settings changes:**
- Base URL → `http://localhost:11434`
- Model → `smollm2:135m` (or `smollm2:360m`, per `ollama list`)
- API key → can be left empty **if app allows it** (see code tweaks below); or enter a dummy key.

### A2) LM Studio (GUI + OpenAI server)
**Why:** simple GUI, can load SmolLM GGUF models.

**Steps:**
1. Download LM Studio and search for **SmolLM** GGUF models.
2. Enable “OpenAI compatible server” in LM Studio (it will show host/port).
3. Use the provided base URL in Prism.

### A3) llama.cpp server or vLLM
**Why:** higher performance tuning, more control.

**Steps (conceptual):**
1. Download SmolLM GGUF or convert from HF.
2. Run:
   - llama.cpp `./server` (OpenAI‑compatible mode)
   - vLLM `python -m vllm.entrypoints.openai.api_server`
3. Point Prism to that base URL.

---

## Required app tweaks for local servers (OpenAI‑compatible)
Minimal changes; mostly UX/robustness.

### 1) Make API key optional for local base URLs
Currently `OpenAIStreamingProvider.makeRequest` throws `missingAPIKey` when empty.

**Approach:**
- If `baseURL` is local (e.g., `http://localhost` / `http://127.0.0.1` / LAN IP), allow empty key.
- Or add a toggle: “Use API key” / “Local model (no key)” in Settings.

**Suggested logic:**
```swift
let isLocal = configuration.baseURL.host == "localhost" || configuration.baseURL.host == "127.0.0.1" || configuration.baseURL.scheme == "http"
if configuration.apiKey.isEmpty && !isLocal { throw LLMError.missingAPIKey }
```

### 2) ATS / HTTP exceptions
Local servers often run on **HTTP**, not HTTPS.
- Add ATS exceptions in target Info.plist (or use https if your server supports it).
- For iOS device, `localhost` refers to the device, not your Mac. Use your Mac’s LAN IP.

### 3) Add SmolLM to suggested models (optional)
`Services/AppSettings.swift` `availableModels` could include:
- `smollm2:135m`
- `smollm2:360m`
- `smollm2:1.7b`

(Exact tags depend on the local server / model registry.)

---

## Option B: On‑device SmolLM (no server)
This is a larger integration but removes the network dependency.

### B1) llama.cpp (GGUF) + Swift wrapper
**Pros:** battle‑tested, supports streaming, runs on iOS.
**Cons:** integration complexity, model size, memory constraints on iPad.

**Implementation plan:**
1. Convert SmolLM to GGUF (if not already).
2. Add a Swift package wrapper (e.g., llama.cpp Swift bindings or a custom C bridging module).
3. Implement a new `LLMProvider` (e.g., `LocalLlamaProvider`) that:
   - Loads the GGUF model from app bundle or documents.
   - Runs inference on a background queue.
   - Streams tokens into an `AsyncThrowingStream<String, Error>`.
4. Wire a **provider selection** into `ConversationViewModel`.

### B2) MLC/MLX
**Pros:** optimized on Apple Silicon.
**Cons:** iOS support and packaging complexity; model conversion required.

**Plan:**
- Convert SmolLM weights to MLC format.
- Use MLC Swift runtime to run locally.
- Implement streaming tokens in a new `LLMProvider`.

---

## Streaming compatibility considerations
Your SSE parser assumes **OpenAI’s delta schema**. For any local server:
- Must return: `data: {"choices":[{"delta":{"content":"..."}}]}`
- Must terminate with `data: [DONE]`

If the server uses a different schema (e.g., Ollama’s `/api/chat`), you must either:
- Switch to its OpenAI‑compatible endpoint, **or**
- Implement a provider that parses that server’s stream format.

---

## Concrete integration steps (recommended path)
1. **Run local SmolLM server** (Ollama or LM Studio) on the dev Mac.
2. **Update app settings:**
   - Base URL → `http://localhost:11434` (simulator) or `http://<mac‑ip>:11434` (device)
   - Model → `smollm2:135m` (or listed model)
3. **Relax API key requirement** for local URLs (small code change).
4. **(Optional) Add model suggestions** for SmolLM.
5. **Add ATS HTTP exception** if needed.

---

## Testing checklist
- ✅ Streaming works (tokens appear progressively).
- ✅ No API key required for local.
- ✅ Model name is valid (`ollama list`).
- ✅ Works on Simulator and Device (LAN IP vs localhost).
- ✅ Error message if server offline (use `LLMError.transportError`).

---

## Where code would change (if we implement)
- `Services/LLMService.swift`
  - Allow empty API key for local baseURL.
- `Services/AppSettings.swift`
  - Add SmolLM model suggestions (optional).
- `Views/SettingsView.swift`
  - Add helper text for local server use (optional).
- **Xcode target Info.plist**
  - Allow HTTP for local IP/localhost if needed.

---

## Notes on SmolLM model availability
“SmolLM” is a HuggingFace family of small LLMs; availability in local runtimes depends on conversions:
- **Ollama**: often hosts `smollm2` variants.
- **LM Studio**: can load SmolLM GGUF models from HF.
- **llama.cpp**: use GGUF or convert from HF.

If exact SmolLM tags are unclear, verify with:
```bash
ollama search smollm
ollama list
```

---

## Recommended path for Prism
Start with **Option A** (Ollama or LM Studio) to get fast local inference with minimal code changes. Once stable, consider **Option B** for fully on‑device inference if network dependency is unacceptable.
