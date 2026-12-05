# Development

Requirements and the quick start are in the [README](../../README.md#requirements).

## Repository layout

| Path | Contents |
|---|---|
| `App/` | SwiftUI app: camera, Core ML detector, Speech and AVFoundation wrappers, views, `ChatModel` |
| `Packages/VACore/` | Pure Swift logic, tested with `swift test` |
| `backend/` | FastAPI backend (`app/`), tests (`tests/`), `pyproject.toml` for uv |
| `tools/` | `export_yolo.py` (model), `render_diagrams.sh` and `mermaid.json` (diagrams) |
| `project.yml` | XcodeGen spec; `VisualAssistant.xcodeproj` is generated from it |
| `docs/` | `system/` for the whole system, `features/<name>/` per feature, each with `diagrams/` |

## Tests

```bash
cd backend && uv run pytest -q
cd Packages/VACore && swift test
```

Backend tests use fake providers and `httpx.MockTransport`: no network and no key are needed. The App target has no unit tests; logic worth testing lives in VACore.

## Running on a Mac

Apple Silicon Macs can run the iOS app ("Designed for iPhone") with the Mac camera. It is the quickest way to debug without a phone.

1. Register the Mac in your team's provisioning (first time only):

   ```bash
   xcodebuild -project VisualAssistant.xcodeproj -scheme VisualAssistant \
     -destination 'platform=macOS,variant=Designed for iPhone' \
     -allowProvisioningUpdates -allowProvisioningDeviceRegistration build
   ```

2. In Xcode choose "My Mac (Designed for iPhone)" and Run. Opening the built `.app` from Finder does not work.
3. Start the backend. The app's default URL, `http://localhost:8000`, already points at it; tap "Testar ligação" in Settings to check.

The iOS Simulator is not useful here: it has no camera.

## Regenerating the YOLO model

`App/Models/yolo.mlpackage` is committed. To regenerate it:

```bash
uv run --no-project --python 3.12 --with ultralytics --with coremltools --with "torch==2.7.0" --with "numpy<2.4" tools/export_yolo.py
```

torch is pinned to 2.7 because coremltools 9 breaks on newer versions. NMS is exported inside the model.

## Diagrams

Diagrams live next to the page that uses them, in a `diagrams/` folder: the Mermaid source (`.mmd`) and the rendered `.svg`. The SVGs use plain SVG text (`tools/mermaid.json` turns HTML labels off), so they render on GitHub and in any viewer.

After editing a `.mmd`, regenerate every SVG:

```bash
npm i -g @mermaid-js/mermaid-cli
tools/render_diagrams.sh
```

Set `CHROME` to a local Chrome binary to skip Puppeteer's own browser download, and `MMDC` if `mmdc` is not on the `PATH`.

## Troubleshooting

| Symptom | Cause and fix |
|---|---|
| "Não foi possível ligar a ..." | Wrong URL in Settings. On an iPhone, `localhost` is the phone itself: use the Mac's LAN IP. Both devices must be on the same Wi-Fi, the backend must run with `--host 0.0.0.0`, and "Rede local" must be allowed for the app. |
| `--env-file`: path `.env` does not exist | Run uvicorn from `backend/` after `cp .env.example .env`. |
| `/tts` returns 404 | An old backend process is still running; restart it. |
| `/tts` returns 502 | Every voice model failed. The server log names each model and the reason (`tts model ... failed (429)`). |
| The voice sounds robotic | The server voice failed and the answer fell back to the iPhone voice, or there is no `GEMINI_API_KEY`. Check the server log. Better iPhone voices can be downloaded in iOS Settings > Accessibility > Spoken Content > Voices. |
| "Programador não fidedigno" on the iPhone | Trust the profile in Settings > General > VPN & Device Management. |
| The app stops opening after a week | Free Apple ID signatures last 7 days: run it from Xcode again. |

## Conventions

- Commit messages follow Conventional Commits (`feat:`, `fix:`, `docs:`, `test:`).
- Never commit `.env` or API keys.
- Code, comments and docs are in English; user-facing app strings are in Portuguese (pt-PT).
