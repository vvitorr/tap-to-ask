# Diagrams

All diagrams are [Mermaid](https://mermaid.js.org) and render on GitHub. They follow the [C4 model](https://c4model.com) (context, containers, components, code) and add dynamic, deployment, state, data and domain views.

| # | View | Question it answers |
|---|---|---|
| 1 | System context (C4 L1) | Who uses the system and what does it depend on? |
| 2 | Containers (C4 L2) | What runs where? |
| 3 | Components: iOS app (C4 L3) | How is the app built? |
| 4 | Components: backend (C4 L3) | How is the backend built? |
| 5 | Code: core types (C4 L4) | Which types do the core library and the backend hold? |
| 6 | Domain model | Which concepts exist and how do they relate? |
| 7 | Sequence: tap to ask | What happens when the user taps an object? |
| 8 | Sequence: streamed voice | How is the answer spoken while it arrives? |
| 9 | Sequence: push-to-talk question | How does a spoken question flow? |
| 10 | Sequence: TTS model fallback | What happens when a voice model is out of quota? |
| 11 | State: track lifecycle | How does a detection become a stable box? |
| 12 | State: Speaker | How does speech playback behave? |
| 13 | State: question lifecycle | What states does a question go through? |
| 14 | Activity: consent gate | When is anything uploaded? |
| 15 | Data flow and trust boundaries | Which data leaves the device? |
| 16 | Deployment | Which machines and networks are involved? |
| 17 | Frame pipeline | What happens to each camera frame? |

---

## 1. System context (C4 level 1)

```mermaid
flowchart TB
    user(["<b>User</b><br/>Points the camera, taps objects,<br/>asks questions"])
    system["<b>Tap to Ask</b><br/>[Software system]<br/>Detects objects live, explains<br/>the tapped one, speaks the answer"]
    gemini["<b>Google Gemini API</b><br/>[External system]<br/>Vision LLM and text to speech"]
    groq["<b>Groq API</b><br/>[External system, optional]<br/>Alternative vision LLM"]

    user -- "Uses<br/>(camera, touch, voice)" --> system
    system -- "Image crop + question,<br/>answer text for the voice<br/>[HTTPS]" --> gemini
    system -. "Image crop + question<br/>[HTTPS]" .-> groq

    classDef person fill:#08427b,stroke:#052e56,color:#fff
    classDef sys fill:#1168bd,stroke:#0b4884,color:#fff
    classDef ext fill:#999,stroke:#6b6b6b,color:#fff
    class user person
    class system sys
    class gemini,groq ext
```

## 2. Containers (C4 level 2)

```mermaid
flowchart TB
    user(["<b>User</b>"])

    subgraph boundary["Tap to Ask"]
        app["<b>iOS app</b><br/>[SwiftUI, Core ML, AVFoundation]<br/>Camera, on-device detection and tracking,<br/>OCR, speech in/out, UI"]
        core["<b>VACore</b><br/>[Swift package]<br/>Pure logic: tracker, selection, cropping,<br/>ask client, consent, settings"]
        backend["<b>Backend</b><br/>[Python, FastAPI]<br/>/ask (SSE), /tts, /health<br/>Conversation memory, provider choice"]
        model[("<b>yolo.mlpackage</b><br/>[Core ML]<br/>YOLO11n, 80 COCO classes")]
    end

    gemini["<b>Gemini API</b><br/>[External]"]
    groq["<b>Groq API</b><br/>[External, optional]"]

    user -- "Touch, voice" --> app
    app -- "Uses" --> core
    app -- "Loads" --> model
    app -- "multipart (crop, question, language)<br/>JSON text for voice<br/>[HTTP on the LAN]" --> backend
    backend -- "SSE deltas, audio/wav" --> app
    backend -- "generateContent<br/>[HTTPS]" --> gemini
    backend -. "chat completions<br/>[HTTPS]" .-> groq

    classDef person fill:#08427b,stroke:#052e56,color:#fff
    classDef cont fill:#438dd5,stroke:#2e6295,color:#fff
    classDef ext fill:#999,stroke:#6b6b6b,color:#fff
    class user person
    class app,core,backend,model cont
    class gemini,groq ext
```

## 3. Components: iOS app (C4 level 3)

```mermaid
flowchart LR
    subgraph app["iOS app container"]
        direction LR
        camera["<b>CameraService</b><br/>AVFoundation capture,<br/>newest frame only"]
        detector["<b>CoreMLDetector</b><br/>YOLO11n inference,<br/>NMS, normalised boxes"]
        view["<b>ContentView</b><br/>Tap handling, composes the screen"]
        overlay["<b>DetectionOverlay</b><br/>Boxes, AI name on the<br/>selected box"]
        chat["<b>ChatModel</b><br/>Question state, naming,<br/>language, consent, errors"]
        panel["<b>ChatPanel</b><br/>Answer card, question bar,<br/>consent sheet"]
        live["<b>LiveContext</b><br/>Latest tracks, selection,<br/>pixel buffer"]
        speaker["<b>Speaker</b><br/>Sentence queue, Gemini TTS,<br/>iPhone voice fallback"]
        listener["<b>SpeechListener</b><br/>On-device speech to text"]
        settings["<b>SettingsView</b><br/>Backend URL, test, language"]
    end

    subgraph vacore["VACore package"]
        direction LR
        tracker["<b>Tracker</b><br/>IoU tracking, smoothing"]
        selection["<b>SelectionTracker</b><br/>Selected id survives gaps"]
        coord["<b>AskCoordinator</b><br/>Builds request: crop, session"]
        client["<b>AskClient</b><br/>Multipart POST, SSE parsing,<br/>consent check"]
        cropper["<b>ImageCropper</b>"]
        ocr["<b>TextReader</b><br/>Vision OCR"]
        store["<b>AppSettings / ConsentStore</b>"]
    end

    backend[("Backend<br/>/ask, /tts")]

    camera --> detector --> tracker --> live
    tracker --> selection --> overlay
    live --> view
    view --> overlay
    view --> chat
    chat --> panel
    chat --> coord --> cropper
    coord --> client --> backend
    chat --> speaker -- "POST /tts" --> backend
    chat --> ocr
    listener --> chat
    settings --> store
    client --> store
    speaker --> store

    classDef c fill:#85bbf0,stroke:#5d82a8,color:#000
    class camera,detector,view,overlay,chat,panel,live,speaker,listener,settings,tracker,selection,coord,client,cropper,ocr,store c
```

## 4. Components: backend (C4 level 3)

```mermaid
flowchart TB
    app(["iOS app"])

    subgraph backend["Backend container (FastAPI)"]
        direction TB
        routes["<b>main.py routes</b><br/>GET /health · POST /ask · POST /tts<br/>validation, SSE, error mapping"]
        images["<b>read_image</b><br/>Size limit, MIME sniffing"]
        ctx["<b>AskContext / Detection</b><br/>Parsed detections and selected_index"]
        sessions["<b>SessionStore</b><br/>History per session_id (memory)"]
        factory["<b>make_provider</b><br/>LLM_PROVIDER, LLM_MODEL"]
        llm["<b>LLMProvider</b> (protocol)<br/>stream(history, question, images)"]
        gem["<b>GeminiProvider</b>"]
        grq["<b>GroqProvider</b>"]
        tts["<b>GeminiTTS</b><br/>Model list, fallback, 60 s cooldown,<br/>WAV wrapping"]
    end

    gapi["Gemini API"]
    qapi["Groq API"]

    app -- "multipart" --> routes
    app -- "JSON text" --> routes
    routes --> images
    routes --> ctx
    routes --> sessions
    routes --> factory --> llm
    llm --- gem
    llm --- grq
    gem --> gapi
    grq --> qapi
    routes --> tts --> gapi

    classDef c fill:#85bbf0,stroke:#5d82a8,color:#000
    class routes,images,ctx,sessions,factory,llm,gem,grq,tts c
```

## 5. Code: core types (C4 level 4)

Swift (VACore):

```mermaid
classDiagram
    class Detector {
        <<protocol>>
        +detect(frame) Detection[]
    }
    class Detection
    class Track {
        +id
        +box
    }
    class Tracker {
        iouThreshold 0.3
        maxMisses 6
        minHits 2
        smoothing 0.5
        +update(detections) Track[]
    }
    class SelectionTracker {
        +select(track)
        +update(tracks) Track?
    }
    class AskCoordinator {
        +ask(question, selected, tracks, frame, language)
        +newConversation()
    }
    class AskRequest {
        sessionId
        question
        detections
        selectedIndex
        crop
        language
    }
    class AskClienting {
        <<protocol>>
        +ask(AskRequest) Stream
    }
    class AskClient {
        baseURL
    }
    class ConsentStore {
        +hasConsented
        +grant()
        +requireConsent()
    }
    class AppSettings {
        backendURL
        speechLanguage
        +normalize(String) URL?
    }
    class GenerationGate {
        +next() Int
        +invalidate()
        +isCurrent(Int) Bool
    }

    Detector ..> Detection : returns
    Tracker --> Track : produces
    Tracker ..> Detection : consumes
    SelectionTracker --> Track
    AskCoordinator --> AskClienting
    AskCoordinator ..> AskRequest : builds
    AskClient ..|> AskClienting
    AskClient --> ConsentStore
    AskClient ..> AppSettings
```

Python (backend):

```mermaid
classDiagram
    class LLMProvider {
        <<protocol>>
        +stream(history, question, images) AsyncIterator
    }
    class GeminiProvider
    class GroqProvider
    class Message
    class SessionStore {
        +history(session_id) Message[]
        +append(session_id, user, assistant)
    }
    class TTS {
        <<protocol>>
        +speak(text) bytes
    }
    class GeminiTTS {
        models
        voice
        cooldown 60 s
        +speak(text) bytes
    }
    class AskContext {
        detections
        selected_index
        +as_text() str
    }

    LLMProvider <|.. GeminiProvider
    LLMProvider <|.. GroqProvider
    LLMProvider ..> Message
    SessionStore o-- Message
    TTS <|.. GeminiTTS
```

## 6. Domain model

```mermaid
classDiagram
    class Conversation {
        sessionId
        language
    }
    class Question {
        text
        source : typed, voice, OCR, tap
    }
    class Answer {
        objectName
        description
        streamed
    }
    class DetectedObject {
        trackId
        yoloLabel
        confidence
        box
    }
    class Selection {
        trackId
    }
    class Crop {
        jpeg
    }
    class Utterance {
        sentence
        audio : server WAV or iPhone voice
    }
    class Consent {
        granted
    }

    Conversation "1" o-- "*" Question
    Question "1" --> "1" Answer
    Question "1" --> "0..1" Crop : attaches
    Selection "0..1" --> "1" DetectedObject : points to
    DetectedObject "1" --> "0..1" Crop : cut from frame
    Answer "1" --> "*" Utterance : spoken as
    Consent ..> Question : required before upload
    Answer ..> DetectedObject : AI name replaces yoloLabel
```

## 7. Sequence: tap to ask

```mermaid
sequenceDiagram
    autonumber
    actor U as User
    participant V as ContentView
    participant S as SelectionTracker
    participant M as ChatModel
    participant C as AskCoordinator
    participant K as AskClient
    participant B as Backend /ask
    participant L as LLM (Gemini or Groq)

    U->>V: tap on a box
    V->>S: select(track)
    V->>M: analyze(track)
    M->>M: newConversation(), set live.selected
    alt consent not given
        M-->>U: consent sheet
        U->>M: Accept
    end
    M->>C: ask(prompt, selected, frame, language)
    C->>C: crop the selected box only (no full frame)
    C->>K: AskRequest
    K->>B: POST multipart (crop, question, context, language, session_id)
    B->>B: validate image, add language rule, load history
    B->>L: stream(history, question, images)
    loop for each chunk
        L-->>B: text delta
        B-->>K: data: {"delta": "..."}
        K-->>M: delta
        M->>M: splitName(): first line = object name
        M-->>U: name on box and card, text grows
    end
    B-->>K: data: [DONE]
    K-->>M: stream finished
    M-->>U: answer complete
```

## 8. Sequence: streamed voice

```mermaid
sequenceDiagram
    autonumber
    participant M as ChatModel
    participant P as Speaker
    participant B as Backend /tts
    participant G as Gemini TTS
    participant A as Audio output

    M->>P: beginStream() (stops current speech)
    loop deltas arrive
        M->>P: feed(delta)
        P->>P: sentenceBreak(): finished sentence?
        opt sentence complete
            P->>B: POST /tts {text} (in parallel, in background)
            B->>G: generateContent (audio)
            G-->>B: PCM or WAV
            B-->>P: audio/wav
        end
    end
    M->>P: endStream() (speak the remainder)
    loop in order
        P->>P: wait for sentence N audio
        alt audio ok
            P->>A: play WAV (AVAudioPlayer)
        else server failed
            P->>A: iPhone voice (AVSpeechSynthesizer)
            Note over P: remaining sentences use the iPhone voice
        end
    end
```

## 9. Sequence: push-to-talk question

```mermaid
sequenceDiagram
    autonumber
    actor U as User
    participant T as PushToTalkButton
    participant M as ChatModel
    participant P as Speaker
    participant R as SpeechListener
    participant S as Speech framework

    U->>T: press and hold
    T->>M: talkStart()
    M->>P: stop() (never talk over the user)
    M->>R: start(locale)
    R->>S: begin recognition (on device when supported)
    S-->>R: partial transcripts
    U->>T: release
    T->>M: talkRelease()
    M->>R: finish() (graceful)
    S-->>R: final transcript
    R-->>M: text
    alt text not empty and released by the user
        M->>M: send(text)
    else interrupted or empty
        M-->>U: nothing sent
    end
```

## 10. Sequence: TTS model fallback

```mermaid
sequenceDiagram
    autonumber
    participant S as Speaker
    participant B as Backend /tts
    participant T as GeminiTTS
    participant M1 as Model 1 (lite)
    participant M2 as Model 2

    S->>B: POST /tts "sentence 1"
    B->>T: speak()
    T->>M1: generateContent
    M1-->>T: 429 quota
    T->>T: skip Model 1 for 60 s
    T->>M2: generateContent
    M2-->>T: audio
    T-->>B: WAV
    B-->>S: 200 audio/wav

    S->>B: POST /tts "sentence 2"
    B->>T: speak()
    Note over T: Model 1 in cooldown, go straight to Model 2
    T->>M2: generateContent
    M2-->>T: audio
    T-->>S: WAV (via B)

    Note over T,M1: after 60 s Model 1 is tried again
    alt every model failed
        B-->>S: 502 (generic message)
        S->>S: switch to the iPhone voice
    end
```

## 11. State: track lifecycle

```mermaid
stateDiagram-v2
    [*] --> Candidate : detection with no match
    Candidate --> Confirmed : hits >= minHits (2)
    Candidate --> [*] : missed once (noise dropped)
    Confirmed --> Confirmed : matched (IoU >= 0.3), box smoothed
    Confirmed --> Coasting : not detected this frame
    Coasting --> Confirmed : matched again
    Coasting --> Coasting : misses < maxMisses (6), box kept
    Coasting --> [*] : misses >= maxMisses
    note right of Confirmed
        Only confirmed and coasting tracks are drawn,
        so boxes neither flicker in nor out
    end note
```

## 12. State: Speaker

```mermaid
stateDiagram-v2
    [*] --> Idle
    Idle --> Streaming : beginStream()
    Streaming --> Draining : endStream()
    Draining --> Idle : queue empty (audio session released)
    Streaming --> Idle : stop()
    Draining --> Idle : stop()

    state Streaming {
        [*] --> WaitingAudio
        WaitingAudio --> PlayingServer : audio ready
        WaitingAudio --> PlayingLocal : server failed
        PlayingServer --> WaitingAudio : finished
        PlayingLocal --> WaitingAudio : finished
    }
```

## 13. State: question lifecycle

```mermaid
stateDiagram-v2
    [*] --> Idle
    Idle --> NeedsConsent : send(), no consent yet
    NeedsConsent --> Busy : Accept
    NeedsConsent --> Idle : Cancel (nothing sent)
    Idle --> Busy : send()
    Busy --> Answered : stream ends with DONE
    Busy --> Failed : network, server or incomplete stream
    Busy --> Idle : newConversation or language change
    Failed --> Busy : retry
    Failed --> Idle : close
    Answered --> Idle : new tap or close
    Answered --> Busy : follow-up question
```

## 14. Activity: consent gate

```mermaid
flowchart TD
    start([User taps an object or asks]) --> consent{Consent given?}
    consent -- no --> sheet[Show privacy sheet]
    sheet --> choice{Accept?}
    choice -- no --> none([Nothing is sent])
    choice -- yes --> store[Store consent]
    store --> build
    consent -- yes --> build[Build request]
    build --> sel{Object selected?}
    sel -- yes --> crop[Crop that object only]
    sel -- no --> full[Use the whole frame]
    crop --> send[POST /ask]
    full --> send
    send --> answer[Stream answer]
    answer --> voice[Send answer text to /tts for the voice]
    voice --> done([Done])
```

## 15. Data flow and trust boundaries

```mermaid
flowchart LR
    subgraph device["Trust zone: the user's iPhone or Mac (no network needed)"]
        cam["Camera frames"] --> det["Detection and tracking"]
        det --> boxes["Boxes on screen"]
        mic["Microphone"] --> stt["On-device speech to text"]
        cam --> ocrn["Vision OCR"]
        keep["Never leaves the device:<br/>continuous video, API keys"]
    end

    subgraph lan["Trust zone: local network (plain HTTP, no auth)"]
        be["Backend"]
    end

    subgraph cloud["Trust zone: Google / Groq (HTTPS, API key held by the backend)"]
        llmn["Vision LLM"]
        ttsn["Text to speech"]
    end

    det -- "crop of the tapped object" --> be
    stt -- "question text" --> be
    ocrn -- "recognised text" --> be
    be -- "crop + question" --> llmn
    llmn -- "answer text" --> be
    be -- "answer text (sentences)" --> ttsn
    ttsn -- "audio" --> be
    be -- "answer stream, audio" --> device
```

## 16. Deployment

```mermaid
flowchart TB
    subgraph iphone["iPhone (iOS 17+, free Apple ID build, 7-day signature)"]
        iapp["VisualAssistant.app<br/>SwiftUI + Core ML"]
    end
    subgraph mac["Mac (also the development machine)"]
        direction TB
        xcode["Xcode / xcodegen"]
        uv["uv run uvicorn app.main:app<br/>--host 0.0.0.0 (port 8000)"]
        env[(".env<br/>GEMINI_API_KEY, GROQ_API_KEY<br/>LLM_PROVIDER, TTS_MODEL, TTS_VOICE")]
        macapp["Same app as 'Designed for iPhone'<br/>(Mac camera, debugging)"]
        uv --- env
    end
    subgraph cloud["Internet"]
        gapi["generativelanguage.googleapis.com"]
        qapi["api.groq.com"]
    end

    xcode -- "installs over USB / Wi-Fi" --> iphone
    iapp -- "HTTP, same Wi-Fi<br/>http://MAC_IP:8000" --> uv
    macapp -- "http://localhost:8000" --> uv
    uv -- "HTTPS" --> gapi
    uv -. "HTTPS" .-> qapi
```

## 17. Frame pipeline

```mermaid
flowchart LR
    f["Camera frame<br/>(BGRA, newest only,<br/>late frames dropped)"] --> inf["YOLO11n inference<br/>(Core ML)"]
    inf --> nms["NMS, filter by confidence"]
    nms --> map["CoordinateMapper<br/>image to view, rotation"]
    map --> trk["Tracker<br/>IoU match, confirm,<br/>coast, smooth"]
    trk --> sel["SelectionTracker<br/>keep selected id<br/>through gaps"]
    sel --> ov["DetectionOverlay<br/>white boxes, selected box<br/>highlighted with AI name"]
    trk --> lc["LiveContext<br/>tracks + latest buffer<br/>for the next question"]
```
