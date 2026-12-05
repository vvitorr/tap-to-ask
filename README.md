# Tap to Ask: AI Visual Assistant for iOS

Point the camera at something, tap it, and hear what it is. The iPhone detects and tracks objects in real time with YOLO11n (Core ML). Tapping an object sends only that object's crop, through a small FastAPI backend, to a vision LLM (Gemini by default, Groq optional). The AI names the object, describes it in one sentence, and the answer is spoken with a natural Gemini voice. Portuguese (pt-PT) and English.

## Features

- Real-time on-device object detection and tracking
- Tap-to-ask: the AI identifies and describes the selected object
- Text and voice questions, with OCR for text in view
- Streaming answers with natural spoken output
- Portuguese (pt-PT) and English
- Privacy by design: explicit consent, only the selected crop is uploaded

## Architecture

![Containers](docs/system/diagrams/c4-containers.svg)

The full documentation is in [docs/](docs/README.md): the system overview and design decisions, the backend API, the development guide, and one page per feature, each with its diagrams.

## Requirements

- macOS with Xcode 16 or later (the VACore package uses Swift tools 6.0) and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)
- An iPhone on iOS 17 or later, or an Apple Silicon Mac to run the app as "Designed for iPhone"
- [uv](https://docs.astral.sh/uv/) and Python 3.11 or later for the backend
- A Gemini API key (free tier) from https://aistudio.google.com/apikey. A Groq key is optional.

## Quick start

### 1. Backend

```bash
cd backend
cp .env.example .env   # then set GEMINI_API_KEY (and GROQ_API_KEY to use Groq)
uv run uvicorn app.main:app --env-file .env --host 0.0.0.0
```

`--host 0.0.0.0` lets the phone reach it on the local network. `.env` is gitignored.

### 2. App

```bash
xcodegen generate
open VisualAssistant.xcodeproj
```

- **iPhone (free Apple ID):** under target VisualAssistant > Signing & Capabilities, tick "Automatically manage signing" and pick your team. Plug in the iPhone, enable Developer Mode (Settings > Privacy & Security), select it and Run. Trust the developer profile under Settings > General > VPN & Device Management. A free Apple ID signs the app for 7 days: run it from Xcode again to renew it.
- **Apple Silicon Mac:** choose "My Mac (Designed for iPhone)". It uses the Mac camera. See [Running on a Mac](docs/system/development.md#running-on-a-mac).

Then open Settings in the app (gear icon, top right). The default backend URL `http://localhost:8000` works on the Mac; on an iPhone enter the Mac's LAN address, for example `http://192.168.1.10:8000`. Tap "Testar ligação" to check it, and allow local network access when iOS asks.

## Configuration

Backend environment variables (`backend/.env`, template in [backend/.env.example](backend/.env.example)):

| Variable | Default | Meaning |
|---|---|---|
| `LLM_PROVIDER` | `gemini` | `gemini` or `groq` |
| `LLM_MODEL` | `gemini-3.5-flash-lite` (Gemini) or `meta-llama/llama-4-scout-17b-16e-instruct` (Groq) | Vision model. Leave unset to use the provider's default. |
| `GEMINI_API_KEY` | none | Required for Gemini and for the natural voice |
| `GROQ_API_KEY` | none | Required when `LLM_PROVIDER=groq` |
| `TTS_MODEL` | `gemini-3.8-flash-lite-tts,gemini-3.8-flash-tts,gemini-3.1-flash-tts-preview,gemini-2.5-flash-preview-tts` | Voice models, tried in order. A failing model is skipped for 60 s. |
| `TTS_VOICE` | `Kore` | Gemini prebuilt voice |

With `LLM_PROVIDER=groq` and no Gemini key, `/tts` answers 503 and the app uses the iPhone voice.

## Tests

Backend (`pytest`) and Swift (`swift test`) suites: see [Development](docs/system/development.md#tests).

## Privacy

Nothing leaves the device until you accept the consent screen. After that, only on a tap or a question, the crop of the tapped object (the whole frame when nothing is selected) and the question go to your backend, and from there to Gemini or Groq. The answer text is sent to Gemini again to produce the voice. There is no continuous video upload, and API keys never reach the app. On free plans, providers may use requests to improve their products. Details: [Privacy](docs/features/privacy/README.md).

## Limitations

- The detector knows the 80 COCO classes. The LLM names anything else from the crop, but only detected objects get a box.
- The backend has no authentication and listens on the LAN: run it only on a trusted network.
- Conversations live in backend memory and are lost on restart.
- Free-tier quotas apply per model. When the preferred voice model is exhausted the backend falls back to the next one, which adds latency.
- Verified on an Apple Silicon Mac (Designed for iPhone, Mac camera) against a local backend. Not yet verified on a physical iPhone; see [Verification](docs/system/README.md#verification).

## Demo script (60 s)

1. (0-10 s) Open the app and point it at a desk: boxes follow the objects.
2. (10-25 s) Tap an object: its box turns yellow, the AI names it ("Comando de consola") and the description is read aloud.
3. (25-40 s) Hold the mic button and ask a follow-up ("Para que serve?"): same conversation, history kept.
4. (40-50 s) In Settings switch the language to English, tap another object: the answer and the voice are in English.
5. (50-60 s) Tap the text-scan button next to the mic while pointing at a label: the text is read and explained.

## Licence

No licence has been chosen yet, so all rights are reserved. The YOLO11n weights in `App/Models/yolo.mlpackage` come from Ultralytics and are AGPL-3.0: check that licence before distributing the app.
