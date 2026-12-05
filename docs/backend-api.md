# Backend API

FastAPI app in `backend/app/main.py`. No authentication: run it only on a trusted network.

## `GET /health`

Returns `200` with a small JSON body. The app's "Testar ligação" button calls it (5 s timeout).

## `POST /ask`

`multipart/form-data`. Streams the answer as Server-Sent Events.

| Field | Type | Notes |
|---|---|---|
| `session_id` | string, 1-128 chars | Conversation key; history is kept in memory per session |
| `question` | string | The user's question |
| `context` | JSON string, default `{}` | Detections and `selected_index` |
| `language` | string, default `pt-PT` | `pt-PT` appends "Responde em português de Portugal."; anything else appends "Answer in English." |
| `crop` | file | JPEG of the tapped object (or the whole frame when nothing is selected) |
| `frame` | file, optional | Reduced full frame, for context |

Response (`text/event-stream`), one event per line:

    data: {"delta": "Comando"}
    data: {"delta": " de consola"}
    data: {"error": "message"}      (on failure)
    data: [DONE]

A stream that ends without `[DONE]` is treated by the app as incomplete and is never spoken.

Errors: `413` image too large, `422` invalid fields.

When a tap starts the request the app asks for the object's name on the **first line** and one short sentence after it. The app splits on the first newline (`ChatModel.splitName`).

## `POST /tts`

JSON body `{"text": "..."}` (1-2000 characters after trimming). Returns `audio/wav` (24 kHz, mono, 16-bit).

| Status | Meaning |
|---|---|
| 200 | WAV audio |
| 422 | Empty, blank or too long text |
| 503 | `GEMINI_API_KEY` not set |
| 502 | Provider failed (generic message, details only in the server log) |

Implementation (`backend/app/tts.py`):

- Calls Gemini `generateContent` with `responseModalities: ["AUDIO"]` and the voice from `TTS_VOICE`. The language is detected from the text.
- Newer (3.8) models return a WAV; older ones return raw PCM, which is wrapped in a WAV header. A RIFF response is kept as is.
- Free-tier quotas are per model. `TTS_MODEL` is an ordered list: on `429`, `500` or `503` the next model is tried, and the failing model is skipped for 60 s so later sentences do not repeat the failed attempt. If every model is in cooldown they are all tried again. Other errors (for example `400`) are not retried.

## Client side (for reference)

`Speaker` splits the streaming answer into sentences (`sentenceBreak`), requests `/tts` for each in parallel, and plays them in order. After the first failed request, the rest of that answer uses the iPhone voice (`AVSpeechSynthesizer`).
