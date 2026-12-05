# Architecture

Why it is built this way: [design.md](design.md). All diagrams (C4 context, containers, components, code, sequences, states, deployment): [diagrams.md](diagrams.md).

## Flow of a question

1. The camera delivers BGRA frames (newest-1 stream, late frames dropped). `CoreMLDetector` runs YOLO11n, `Tracker` gives stable ids, `DetectionOverlay` draws the boxes.
2. A tap selects a track (`SelectionTracker`) and immediately starts an analysis of that object alone (`ChatModel.analyze`): a fresh conversation, only its crop is sent. The selected id survives up to 5 frames without detection, and the overlay highlights by id, so the box does not blink. `Tracker` confirms a track after 2 hits, keeps it 6 missed frames (coasting) and smooths the box (factor 0.5) against flicker.
3. A question comes from the text field, push-to-talk, or "Ler texto" (Vision OCR on the current frame, lines sent as "Texto lido pela câmara: ...").
4. `ChatModel` takes a snapshot (latest frame converted to CGImage, tracks, selection). If consent was not given it shows `PrivacyConsent` first and sends only after Accept; Cancel sends nothing.
5. `AskCoordinator` (VACore) builds the request: selected object, its box cropped (max 768 px) plus a reduced full frame (max 1024 px) and `selected_index`; none, the full frame as the crop. The session id is stable until "Nova conversa".
6. `AskClient` posts multipart to `/ask` and reads the SSE stream (`{"delta": ...}`, `{"error": ...}`, `[DONE]`). Deltas are appended to the panel and fed to `Speaker` as they arrive. After a tap the first line of the answer is the object's name (`ChatModel.splitName`): it replaces the YOLO label on the box and the card headline, so the AI and the overlay agree.
7. `Speaker` speaks each finished sentence (`sentenceBreak`) with Gemini TTS through `POST /tts` (natural voice), downloading in parallel and playing in order. After the first server failure the rest of the answer uses the iPhone voice (`AVSpeechSynthesizer`, best installed voice). A partial answer is never spoken after an error.
8. Language: every `/ask` carries the `language` setting; changing it starts a new conversation so the next answer is in the new language immediately.

## Layers

- `Packages/VACore`: pure logic, testable with `swift test` (tracker, selection, coordinate mapping, cropping, ask client, consent and settings, language choice, OCR line ordering, `AskCoordinator`).
- `App/`: camera, Core ML detector, Speech and AVFoundation wrappers, SwiftUI views, `ChatModel` (state of the conversation and the voice flow).
- `backend/`: FastAPI, per-session history, Gemini or Groq behind one interface, Gemini TTS (`app/tts.py`) with a per-model fallback and cooldown. Endpoints: [backend-api.md](backend-api.md).

## Voice rules

- `Speaker.stop()` before `SpeechListener.start()`. `Speaker.beginStream()` also stops whatever is playing.
- Button release calls `finish()` (graceful, waits for the final transcript). `stop()` is only for teardown: view disappears, scene not active.
- A pending-start flag covers a release that happens while `start` is still awaiting permission: the listener is stopped right after.
- A hard stop ends the stream like a final, so the question is submitted only if `ChatModel` itself called `finish()` on the open recording (that is, the user released the button). Before release, an interruption, scene inactive, view gone or a new press discard the text. After release, an interruption or the 2 s finish timeout ends the stream and the best partial transcript is submitted (it is what the user said). An empty stream sends nothing.
- Stale work: every ask and OCR run holds a `GenerationGate` token; "Nova conversa" invalidates it, so a late delta, answer or OCR result never touches the new conversation or speaks.

## Error handling

- Ask runs in its own Task; errors never reach the frame loop, so detection keeps running.
- `{"error"}` from the backend becomes `AskError.server(message)`: shown in the panel with "Tentar de novo", which re-sends the last question and frame.
- `ConsentError.notGranted` opens the consent sheet, not an error banner.
- HTTP 413 and 422 show pt-PT messages; network failures point to the URL in Settings.
- A partial answer is never spoken: a stream that closes without `[DONE]` throws `AskError.incomplete`.

## Privacy

Consent gate in `AskClient` (`requireConsent()` before anything is built) and in the UI. Images are sent only on request. See the README.

## Verified and not verified

Verified: VACore unit tests (`swift test`), backend tests (`uv run pytest -q`), and a manual run on an Apple Silicon Mac ("Designed for iPhone", Mac camera) against a local backend: detection, tap, AI name on the box and card, `/ask` and `/tts` (including the model fallback on 429).

Not verified: on a physical iPhone (rotation, permission prompts, audio session, fps), the spoken audio quality by ear, and no demo video was recorded.

Device checklist:

- [ ] Rotation mapping (portrait and landscape)
- [ ] Denied camera permission message and the "Abrir Definições" button
- [ ] Settings round trip (change URL, next question uses it)
- [ ] fps >= 15
- [ ] Box alignment, portrait and landscape
- [ ] Tap selection and highlight through the grace gap
- [ ] STT and TTS in pt-PT and English (PT/EN toggle in the panel; backend answers in the question language)
- [ ] Local-network permission prompt
- [ ] End-to-end ask (crop, streaming, spoken answer, follow-up, "Nova conversa", "Ler texto", consent Cancel and Accept)
- [ ] After several questions, confirm fps stays >= 15 (pixel-buffer pool starvation); if it drops, copy the CGImage via CGContext in `ImageCropper.cgImage(from:)`
- [ ] Smoke test: one real /ask with Gemini and one with Groq (model IDs and image input unverified)
