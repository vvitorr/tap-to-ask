# Privacy

The camera sees a private environment, so nothing is uploaded without explicit consent, and then only what a question needs.

## Consent gate

![Consent gate](diagrams/consent-gate.svg)

- The first tap or question opens a privacy sheet that explains what is sent and where. Cancel sends nothing; Accept stores consent (`ConsentStore`) and sends the pending request.
- Consent is enforced inside `AskClient` (`requireConsent()` runs before a request is even built), not only in the UI, so no caller can skip it.

## What leaves the device

![Data flow](diagrams/data-flow.svg)

| Data | Leaves the device? |
|---|---|
| Video and camera frames | No. Only the crop of the tapped object, on a tap or a question. With nothing selected, the current frame (longest side at most 768 px). |
| Detections | Only the selected one with a tap; all current ones for a question with nothing selected |
| Question text | Yes, to the backend and the LLM |
| Speech audio | Not to this backend. Recognition runs on the device when the language supports it; otherwise iOS may use Apple's speech service. |
| Answer text | Sent again to Gemini to produce the voice |
| API keys | Never on the device: only in the backend's `.env` |

On free plans, Gemini and Groq may use requests to improve their products. The privacy sheet says so.

## Trust boundaries

- **Device:** camera, detection, OCR and speech recognition. Works offline.
- **Local network:** the backend, plain HTTP with no authentication. Run it only on a trusted network.
- **Cloud:** Gemini and Groq over HTTPS, with the key held by the backend.
- **Apple:** speech audio, only when on-device recognition is not available for the language.

## Code and tests

`App/UI/PrivacyConsent.swift`, `Packages/VACore/Sources/VACore/Network/{Settings,AskClient}.swift`. Tests: `AskClientTests` and `SettingsTests` (consent), `AskCoordinatorTests` (a selection sends only its crop).
