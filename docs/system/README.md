# System overview

## Purpose

Tap to Ask is an iOS app that sees through the camera, detects objects in real time, and lets the user find out what anything is by tapping it. It shows on-device machine learning, a backend, and a multimodal LLM, each placed where it makes sense.

**Goals**

- Boxes and tracking in real time, on the device, without a network.
- Tap any object, including ones outside the detector's classes, and get its name and a short description.
- Voice in and out with conversation context, and OCR for text in view.
- Portuguese (pt-PT) and English.

**Non-goals:** a domain-specific assistant or RAG over documents; open-vocabulary detection (YOLO-World, possible future work); accounts, multiple devices, App Store distribution.

**Principles**

- No API key in the app. Keys live only in the backend environment.
- No continuous video upload. Only the tapped object's crop (or the frame when nothing is selected) is sent, on user action, after consent.
- Detection works offline. Only answers and the natural voice need the network.

## Approach

Hybrid: detection, tracking and OCR run on the iPhone; the LLM, the conversation history and text to speech run behind a small backend on the local network.

| Option | Verdict |
|---|---|
| Everything on the phone, LLM called directly | Simplest, but puts the API key in the app |
| Thin client, detection on the backend | Network latency on every frame; the demo depends on the server |
| **Hybrid (chosen)** | Real-time detection stays local; keys stay on the server |

## Key decisions

| Decision | Reason |
|---|---|
| YOLO11n on Core ML for boxes, the LLM for everything else | Real time and offline for the 80 COCO classes; the LLM identifies anything from a crop. The AI's name replaces the YOLO label on the box, so both agree. |
| Simple IoU tracker with confirmation (2 hits), coasting (6 missed frames) and smoothing (0.5) | Stable boxes without flicker, fully unit-tested |
| One LLM interface, provider chosen by `LLM_PROVIDER` and `LLM_MODEL` | Gemini by default (image understanding, free tier); Groq as a faster alternative |
| Server-Sent Events, not WebSockets | One direction is enough; works with plain HTTP |
| Gemini TTS through the backend, per sentence while the answer streams | Natural voice in pt-PT and English, first words early; the iPhone voice is the fallback |
| TTS model list with a 60 s cooldown per failing model | Free-tier quotas are per model |
| Consent enforced inside `AskClient`, not only in the UI | The privacy rule cannot depend on the caller |
| Testable logic in the `VACore` Swift package | `swift test` runs on the Mac without a device or simulator |

## Architecture (C4)

### Level 1: system context

![System context](diagrams/c4-context.svg)

### Level 2: containers

![Containers](diagrams/c4-containers.svg)

| Container | Path | Responsibility |
|---|---|---|
| iOS app | `App/` | Camera, Core ML detector, Speech and AVFoundation wrappers, SwiftUI views, `ChatModel` |
| VACore | `Packages/VACore/` | Pure logic: tracker, selection, coordinate mapping, cropping, ask client, consent, settings, sentence and name parsing |
| Backend | `backend/` | FastAPI: `/ask`, `/tts`, `/health`, per-session history, LLM providers, Gemini TTS |
| Model | `App/Models/yolo.mlpackage` | YOLO11n exported with NMS by `tools/export_yolo.py` |

### Level 3: components

iOS app and VACore:

![iOS components](diagrams/c4-components-app.svg)

Backend:

![Backend components](diagrams/c4-components-backend.svg)

### Level 4: code

![iOS core types](diagrams/c4-code-ios.svg)

![Backend types](diagrams/c4-code-backend.svg)

## Domain model

![Domain model](diagrams/domain-model.svg)

## Deployment

![Deployment](diagrams/deployment.svg)

## Backend API

FastAPI app in `backend/app/main.py`. There is no authentication: run it only on a trusted network.

### `GET /health`

Returns `200` with `{"status": "ok"}`. The app's "Testar ligação" button calls it with a 5 s timeout.

### `POST /ask`

`multipart/form-data`; the answer streams back as Server-Sent Events.

| Field | Type | Notes |
|---|---|---|
| `session_id` | string, 1-128 characters | Conversation key; history kept in memory, last 10 exchanges, at most 200 sessions |
| `question` | string, up to 2000 characters | The prompt or the user's question |
| `context` | JSON string, up to 20000 characters, default `{}` | `{"detections": [...], "selected_index": n}` |
| `language` | string, up to 16 characters, default `pt-PT` | Any `en*` value appends "Answer in English."; anything else "Responde em português de Portugal." |
| `crop` | JPEG or PNG, up to 4 MB | The tapped object, or the whole frame when nothing is selected |
| `frame` | JPEG or PNG, up to 4 MB, optional | Extra scene image. Accepted, but the current app does not send it. |

Response (`text/event-stream`):

```
data: {"delta": "Comando"}
data: {"delta": " de consola\n..."}
data: [DONE]
```

A provider failure or an empty answer is sent as `data: {"error": "..."}` followed by `[DONE]`, still with status 200. Request errors: `413` for an image over 4 MB; `422` for an empty or too long question, invalid `context`, a missing `crop`, a file that is not JPEG or PNG, a `language` over 16 characters, or a bad `session_id`. The app treats a stream that ends without `[DONE]` as incomplete and never speaks it.

### `POST /tts`

JSON body `{"text": "..."}` (1-2000 characters after trimming). Returns `audio/wav`, 24 kHz mono 16-bit.

| Status | Meaning |
|---|---|
| 200 | WAV audio |
| 422 | Empty, blank or too long text |
| 503 | `GEMINI_API_KEY` not set |
| 502 | Every voice model failed (details only in the server log) |

How the fallback works is described in [Voice](../features/voice/README.md#server-side-fallback).

## Verification

Verified:

- VACore unit tests (`swift test`, 64 tests) and backend tests (`uv run pytest -q`, 35 tests).
- `xcodebuild` for iOS, with no warnings.
- A manual run on an Apple Silicon Mac ("Designed for iPhone", Mac camera) against a local backend with the real Gemini API: detection boxes, tap, the AI name on the box and the card, `/ask` and `/tts` including the fallback on 429.

Not yet verified on a physical iPhone:

- [ ] Box alignment in portrait and landscape
- [ ] Denied camera permission message and the "Abrir Definições" button
- [ ] Local network permission prompt
- [ ] Speech recognition and spoken answers in pt-PT and English, including the audio session after push-to-talk
- [ ] Detection rate stays smooth after many questions
- [ ] VoiceOver: boxes as buttons, error announcements
- [ ] One `/ask` with Groq
