# Development

## Repository layout

| Path | Contents |
|---|---|
| `App/` | SwiftUI app: camera, Core ML detector, Speech/AVFoundation wrappers, views, `ChatModel` |
| `Packages/VACore/` | Pure Swift logic, tested with `swift test` |
| `backend/` | FastAPI backend (`app/`), tests (`tests/`), `pyproject.toml` (uv) |
| `tools/export_yolo.py` | Regenerates `App/Models/yolo.mlpackage` |
| `project.yml` | XcodeGen spec; `VisualAssistant.xcodeproj` is generated from it |
| `docs/` | Architecture, backend API, this guide |

## Tests

    cd backend && uv run pytest -q
    cd Packages/VACore && swift test

Backend tests use fake providers and `httpx.MockTransport`; no network or key is needed.

## Running on a Mac

Apple Silicon Macs can run the iOS app ("Designed for iPhone") with the Mac camera, which is the quickest way to debug without a phone.

1. Register the Mac in your developer account's provisioning (first time only):

       xcodebuild -project VisualAssistant.xcodeproj -scheme VisualAssistant \
         -destination 'platform=macOS,variant=Designed for iPhone' \
         -allowProvisioningUpdates -allowProvisioningDeviceRegistration build

2. In Xcode choose the destination "My Mac (Designed for iPhone)" and Run (running the built `.app` directly from Finder does not work).
3. Start the backend (see the README) and in the app's Settings use `http://localhost:8000`, then "Testar ligação".

The iOS Simulator is not useful here: it has no camera.

## Troubleshooting

| Symptom | Cause and fix |
|---|---|
| "Não foi possível ligar ao servidor" | The URL in Settings is wrong. On an iPhone `localhost` is the phone itself: use the Mac's LAN IP. Check both are on the same Wi-Fi, the backend runs with `--host 0.0.0.0`, and "Rede local" is allowed for the app. |
| `--env-file` error: path `.env` does not exist | Run uvicorn from `backend/` after `cp .env.example .env`. |
| `/tts` returns 404 | An old backend process is still running; restart it. |
| `/tts` returns 502 | Provider error (see server log). Quota (429) is handled by the model fallback; a 502 means every model failed. |
| Voice sounds robotic | The server voice failed once and the answer fell back to the iPhone voice, or no `GEMINI_API_KEY`. Check the server log for `tts model ... answered 429`. |
| "Programador não fidedigno" on the iPhone | Trust the profile in Settings > General > VPN & Device Management. |
| App stops opening after a week | Free Apple ID signatures last 7 days: run it from Xcode again. |
| zsh: `$var:generateContent` behaves oddly in curl probes | zsh reads `:g` as a history modifier. Write `${var}:generateContent`. |

## Conventions

- Commit messages follow Conventional Commits (`feat:`, `fix:`, `docs:`, `test:`).
- Never commit `.env` or API keys.
- Backend code and docs are in English; user-facing app strings are in Portuguese (pt-PT).
