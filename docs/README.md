# Documentation

## System

| Page | Contents |
|---|---|
| [System overview](system/README.md) | Purpose, design decisions, C4 diagrams (context, containers, components, code), domain model, deployment, backend API, verification status |
| [Development](system/development.md) | Repository layout, tests, running on a Mac, regenerating the model and the diagrams, troubleshooting |

## Features

| Feature | What it covers |
|---|---|
| [Detection and tracking](features/detection-tracking/README.md) | Camera, YOLO11n on Core ML, tracker, selection, overlay |
| [Tap to ask](features/tap-to-ask/README.md) | Tap analysis, the AI's object name, follow-up questions, OCR, language, errors |
| [Voice](features/voice/README.md) | Streamed Gemini TTS with iPhone fallback, push-to-talk speech recognition |
| [Privacy](features/privacy/README.md) | Consent gate, what leaves the device, trust boundaries |

## Diagrams

Diagram sources (`.mmd`) and the rendered `.svg` sit in each page's `diagrams/` folder; see [Development](system/development.md#diagrams).
