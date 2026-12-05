# Visual Assistant

iOS app (SwiftUI) that describes what the camera sees. YOLO11n (Core ML) detects and tracks common objects on the phone in real time. Tap an object, or just ask by voice, and a FastAPI backend sends the object crop to a vision LLM (Gemini or Groq) and streams the answer back, spoken in Portuguese (pt-PT) or English.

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
        ChatPanel --> Speaker["Speaker (TTS)"]

        subgraph VACore
            AskCoordinator["AskCoordinator<br/>(crop, session, consent)"] --> AskClient
        end
        ChatPanel --> AskCoordinator
    end

    subgraph Mac["Mac (same Wi-Fi)"]
        FastAPI["FastAPI<br/>POST /ask (SSE)"]
        Sessions["sessions (history)"]
        LLM["llm: Gemini | Groq"]
        FastAPI --> Sessions
        FastAPI --> LLM
    end

    AskClient -- "HTTP multipart" --> FastAPI
    FastAPI -- "SSE deltas" --> AskClient
    LLM <--> API["Gemini / Groq API"]
```

Details: [docs/architecture.md](docs/architecture.md).

## Run the backend

1. Get a key: Gemini at https://aistudio.google.com/apikey, Groq at https://console.groq.com/keys (both have a free tier).
2. `cd backend && cp .env.example .env`, then fill `GEMINI_API_KEY` and/or `GROQ_API_KEY` and set `LLM_PROVIDER` (`gemini` or `groq`). `.env` is gitignored.
3. Start it, listening on the network so the phone can reach it:

       cd backend && uv run uvicorn app.main:app --env-file .env --host 0.0.0.0

Tests: `cd backend && uv run pytest -q`. Core logic tests: `cd Packages/VACore && swift test`.

## Install on an iPhone (free Apple ID)

1. `brew install xcodegen && xcodegen generate && open VisualAssistant.xcodeproj`.
2. In Xcode, target VisualAssistant > Signing & Capabilities: tick "Automatically manage signing" and pick your Apple ID team (Xcode > Settings > Accounts to add it). Change the bundle id if it is already taken.
3. Plug in the iPhone, enable Developer Mode (Settings > Privacy & Security), select it as destination, Run. Trust the developer profile under Settings > General > VPN & Device Management.
4. A free Apple ID signs the app for **7 days**. After that it stops opening: run it from Xcode again to renew. Limit of 3 apps per device.
5. In the app, tap the gear and set the backend URL to your Mac's LAN address, e.g. `http://192.168.1.10:8000`. Accept the local-network prompt on first use.

## Export the YOLO model

`App/Models/yolo.mlpackage` is already committed. To regenerate it:

    uv run --no-project --python 3.12 --with ultralytics --with coremltools --with "torch==2.7.0" --with "numpy<2.4" tools/export_yolo.py

torch is pinned to 2.7 (coremltools 9 breaks on newer torch). The Ultralytics weights are AGPL-3.0: check the licence before distributing the app.

## Privacy

Nothing leaves the phone until you accept the consent screen. Then, only when you ask a question, the crop of the selected object (or the whole frame when nothing is selected), a reduced full frame when an object is selected, and the detection list go to the backend on your Mac, and from there to Gemini or Groq. There is no continuous video upload. On free plans the providers may use requests to improve their products. Speech recognition runs on the device when the language supports it.

## Limits

- Detection knows the 80 COCO classes; anything else is described by the LLM from the crop, with no box of its own.
- The backend must be reachable on the local network; no authentication, so only run it on a trusted network.
- Sessions are kept in backend memory and are lost on restart.
- Free-tier LLM quotas apply.
- **Not verified on a real device in this repo snapshot:** camera, detection fps, box alignment, tap selection, speech in and out. Only VACore logic (unit tests), the backend tests and the simulator build were run. See the checklist in [docs/architecture.md](docs/architecture.md).

## Demo script (60 s)

1. (0-10 s) Open the app, point at a desk: boxes with labels and confidence follow the objects, the fps counter shows the rate.
2. (10-25 s) Tap a boxed object (yellow box), or aim at something with no box (a plant tag, a gadget: not a COCO class) and leave nothing selected.
3. (25-45 s) Hold the mic and ask "O que é isto?" (a selected object sends its crop; with nothing selected the whole frame is sent). Release: the answer streams into the panel and is read aloud.
4. (45-55 s) Ask a follow-up ("Para que serve?"): same conversation, history kept.
5. (55-60 s) Tap "Ler texto" on a label or sign: the text is read and explained.
