# Design

## Goal

A portfolio-grade iOS app that sees through the camera, detects objects in real time and lets the user find out what anything is by tapping it. It shows on-device ML, a backend and a multimodal LLM, each placed where it makes sense.

## Goals

- Boxes, labels and tracking in real time, on the device, without network.
- Tap any object, including ones outside the detector's classes, and get its name and a short description.
- Voice in and out, with conversation context; OCR for text in view.
- Portuguese (pt-PT) and English.

## Non-goals

- Domain-specific assistant or RAG over documents.
- Open-vocabulary detection (YOLO-World): possible future work.
- Detecting changes in the environment, accounts, multi-device, App Store distribution.

## Principles

- **No API key in the app.** Keys live only in the backend environment.
- **No continuous video upload.** Only the tapped object's crop (or the frame when nothing is selected) is sent, on user action, after consent.
- **Detection works offline.** Only answers and the natural voice need the network.

## Approach

Hybrid: detection, tracking and OCR run on the iPhone; the LLM, conversation history and text to speech run behind a small backend on the local network.

Alternatives considered:

| Option | Why not |
|---|---|
| Everything on the phone, LLM called directly | Simplest, but puts the API key in the app |
| Thin client, detection on the backend | Network latency on every frame; demo depends on the server |
| **Hybrid (chosen)** | Real-time detection stays local; keys stay on the server |

## Key decisions

- **Two layers of "detecting everything":** YOLO11n (Core ML, 80 COCO classes) for real-time boxes; the LLM for anything else, from a crop of the tapped area. The AI's name for the object replaces the YOLO label so both agree.
- **Tracker:** simple IoU tracker with confirmation (2 hits), coasting (6 missed frames) and box smoothing, chosen over Vision tracking for stability.
- **LLM provider:** one interface, switchable by `LLM_PROVIDER` / `LLM_MODEL`. Gemini by default (image understanding, generous free tier), Groq as a faster alternative.
- **Streaming:** Server-Sent Events rather than WebSockets; one direction is enough.
- **Voice out:** Gemini TTS through the backend, sentence by sentence while the answer streams, for a natural voice in pt-PT and English. The iPhone voice is the automatic fallback. Free-tier quotas are per model, so the backend falls back across a model list and puts a failing model in a 60 s cooldown.
- **Voice in:** on-device speech recognition when the language supports it.
- **Backend discovery:** configurable URL in Settings with a connection test.
- **Privacy:** consent screen before the first upload. On free plans providers may use requests to improve products.

## Constraints

- Free Apple ID: the installed app expires after 7 days.
- The backend must be reachable on the same local network (plain HTTP on the LAN).
- Per-image LLM cost: only chosen crops and frames are sent.

## Success criteria

- A 60 s demo: point, see live boxes, tap an object (also one outside COCO), hear the explanation.
- Detection works offline.
- Repository with README, diagram and run instructions.

See [architecture.md](architecture.md) for the flows and [backend-api.md](backend-api.md) for the endpoints.
