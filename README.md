# Tap to Ask: AI-Powered Visual Assistant

iOS app (SwiftUI) that explains what the camera sees. YOLO11n (Core ML) detects and tracks common objects on the phone in real time. **Tap an object** and only that object's crop is sent, through a small FastAPI backend, to a vision LLM (Gemini by default, Groq optional). The AI names the object, describes it in one short sentence, and the answer is spoken with a natural Gemini voice (the iPhone voice is the fallback). Portuguese (pt-PT) and English.

## Features

- Live on-device detection and tracking (YOLO11n, 80 COCO classes) with steady, non-flickering boxes.
- Tap an object: the AI names it (shown on the box and card) and describes it. Only that crop leaves the phone.
- Ask follow-ups by text or push-to-talk; "Ler texto" reads and explains text in view (Vision OCR).
- Streaming answer, spoken sentence by sentence while it is still arriving, with natural Gemini TTS and automatic fallback to the iPhone voice.
- Language switch (pt-PT / English) applies to the very next question.
- Privacy consent gate: nothing is uploaded until you accept.
- Settings: backend URL with a "Testar ligação" connection check.

## Architecture

```mermaid
flowchart LR
    subgraph iPhone
        Camera --> CoreMLDetector --> Tracker
        Tracker --> SelectionTracker
        Tracker --> DetectionOverlay
        SelectionTracker --> DetectionOverlay

        SpeechListener["SpeechListener (STT)"] --> ChatPanel
        TextReader["TextReader (Vision OCR)"] --> ChatPanel
        ChatPanel --> Speaker["Speaker (streaming TTS)"]

        subgraph VACore
            AskCoordinator["AskCoordinator<br/>(crop, session, consent)"] --> AskClient
        end
        ChatPanel --> AskCoordinator
    end

    subgraph Mac["Mac (same Wi-Fi)"]
        FastAPI["FastAPI<br/>POST /ask (SSE) · POST /tts"]
        Sessions["sessions (history)"]
        LLM["llm: Gemini | Groq"]
        TTS["tts: Gemini TTS<br/>(model fallback)"]
        FastAPI --> Sessions
        FastAPI --> LLM
        FastAPI --> TTS
    end

    AskClient -- "HTTP multipart" --> FastAPI
    FastAPI -- "SSE deltas" --> AskClient
    Speaker -- "POST /tts (text)" --> FastAPI
    FastAPI -- "audio/wav" --> Speaker
    LLM <--> API["Gemini / Groq API"]
    TTS <--> API
```

More detail: [docs/architecture.md](docs/architecture.md) · backend endpoints: [docs/backend-api.md](docs/backend-api.md) · building, testing, troubleshooting: [docs/development.md](docs/development.md).

## Quick start

### 1. Run the backend

1. Get a key: Gemini at https://aistudio.google.com/apikey (Groq at https://console.groq.com/keys is optional). Both have a free tier.
2. `cd backend && cp .env.example .env`, then fill `GEMINI_API_KEY` (and `GROQ_API_KEY` if you use Groq) and set `LLM_PROVIDER` (`gemini` or `groq`). `.env` is gitignored.
3. Start it, listening on the network so the phone can reach it:

       cd backend && uv run uvicorn app.main:app --env-file .env --host 0.0.0.0

The natural voice (`POST /tts`) uses the same `GEMINI_API_KEY`. Without a Gemini key `/tts` answers 503 and the app uses the iPhone voice.

### 2. Run the app

- **iPhone** (free Apple ID): see [Install on an iPhone](#install-on-an-iphone-free-apple-id).
- **Apple Silicon Mac** ("Designed for iPhone", uses the Mac camera, handy for debugging): see [docs/development.md](docs/development.md#running-on-a-mac).

In the app tap the gear and set the backend URL (the Mac's LAN address for an iPhone, e.g. `http://192.168.1.10:8000`; `http://localhost:8000` when running on the Mac). Use "Testar ligação" to check it.

## Install on an iPhone (free Apple ID)

1. `brew install xcodegen && xcodegen generate && open VisualAssistant.xcodeproj`.
2. In Xcode, target VisualAssistant > Signing & Capabilities: tick "Automatically manage signing" and pick your Apple ID team (Xcode > Settings > Accounts to add it). Change the bundle id if it is already taken.
3. Plug in the iPhone, enable Developer Mode (Settings > Privacy & Security), select it as destination, Run. Trust the developer profile under Settings > General > VPN & Device Management.
4. A free Apple ID signs the app for **7 days**. After that it stops opening: run it from Xcode again to renew. Limit of 3 apps per device.
5. Accept the local-network prompt on first use.

## Configuration

Backend environment variables (`backend/.env`, template in [backend/.env.example](backend/.env.example)):

| Variable | Default | Meaning |
|---|---|---|
| `LLM_PROVIDER` | `gemini` | `gemini` or `groq` |
| `LLM_MODEL` | `gemini-3.5-flash-lite` / `meta-llama/llama-4-scout-17b-16e-instruct` | Vision model |
| `GEMINI_API_KEY` | none | Needed for Gemini and for the natural voice |
| `GROQ_API_KEY` | none | Needed when `LLM_PROVIDER=groq` |
| `TTS_MODEL` | `gemini-3.8-flash-lite-tts,gemini-3.8-flash-tts,gemini-3.1-flash-tts-preview,gemini-2.5-flash-preview-tts` | Comma list, tried in order; a model that answers 429/5xx is skipped for 60 s |
| `TTS_VOICE` | `Kore` | Gemini prebuilt voice name |

## Tests

    cd backend && uv run pytest -q
    cd Packages/VACore && swift test

## Export the YOLO model

`App/Models/yolo.mlpackage` is already committed. To regenerate it:

    uv run --no-project --python 3.12 --with ultralytics --with coremltools --with "torch==2.7.0" --with "numpy<2.4" tools/export_yolo.py

torch is pinned to 2.7 (coremltools 9 breaks on newer torch). The Ultralytics weights are AGPL-3.0: check the licence before distributing the app.

## Privacy

Nothing leaves the phone until you accept the consent screen. Then, only when you ask or tap, the crop of the tapped object (or the whole frame when nothing is selected) and the question go to the backend on your Mac, and from there to Gemini or Groq. After the answer, its text (not images) is sent to Gemini again to generate the voice. There is no continuous video upload. On free plans the providers may use requests to improve their products. Speech recognition runs on the device when the language supports it.

## Limits

- Detection knows the 80 COCO classes; the LLM names anything else from the crop, but it has no box of its own.
- The backend must be reachable on the local network. **`/ask` and `/tts` have no authentication** and `--host 0.0.0.0` exposes them on the LAN: run it only on a trusted network.
- Sessions are kept in backend memory and are lost on restart.
- Free-tier quotas apply per model (LLM and TTS). When the preferred voice model is exhausted the backend falls back to the next one, which can add latency.
- Verified on a Mac (Designed for iPhone, Mac camera) with a local backend. Phone-specific behaviour (rotation, permission prompts, audio session) follows the checklist in [docs/architecture.md](docs/architecture.md).

## Demo script (60 s)

1. (0-10 s) Open the app, point at a desk: boxes follow the objects.
2. (10-25 s) Tap an object: it is highlighted, then named ("Comando de consola") with a one-sentence description, read aloud.
3. (25-45 s) Hold the mic and ask a follow-up ("Para que serve?"): same conversation, history kept.
4. (45-55 s) Switch to English in the gear menu and tap another object: the answer and voice are English.
5. (55-60 s) Tap "Ler texto" on a label or sign: the text is read and explained.
