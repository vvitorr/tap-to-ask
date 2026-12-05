# Tap to ask

Tap an object and the AI tells you what it is: a short name on the box and the card, then one sentence, read aloud. Follow-up questions (typed or spoken) continue the same conversation. The text-scan button reads and explains text in view.

## Tap analysis

![Tap to ask](diagrams/tap-to-ask-sequence.svg)

1. A tap calls `ChatModel.analyze(track)`: it starts a new conversation and asks for the object's name on the first line (1 to 3 words) and one short sentence after it, in the language chosen in Settings.
2. `AskCoordinator` (VACore) crops the selected box (longest side at most 768 px). Only that crop, the question and that one detection are sent: no scene frame and no other detections. With nothing selected, the whole frame becomes the crop, with all detections.
3. `AskClient` checks consent, posts multipart to `/ask` and parses the SSE stream (`{"delta"}`, `{"error"}`, `[DONE]`).
4. As deltas arrive, `splitObjectName` (VACore) takes line 1 as the name. It replaces the YOLO label on the yellow box and heads the card. If line 1 is too long to be a name (over 40 characters or 5 words), the model ignored the format and the whole answer is shown as text.
5. Each finished sentence is handed to [Voice](../voice/README.md) while the rest is still arriving.

## Other questions

- **Typed or spoken follow-up:** the question bar or the mic button. It goes to the same session, with the current selection's crop. The backend keeps the last 10 exchanges.
- **Text in view:** the text-scan button (next to the mic) runs Vision OCR on the current frame and sends the lines as "Texto lido pela câmara: ... Lê e explica este texto."

## Question lifecycle

![Question lifecycle](diagrams/question-lifecycle.svg)

- **New conversation:** a tap on another object, a tap on empty space, the close button on the card, or a language change. Every ask and OCR run holds a `GenerationGate` token; a new conversation invalidates it, so a late delta never reaches the new one.
- **Language:** every `/ask` carries the Settings language. Changing it starts a new conversation, so the next answer is already in the new language.
- **One question at a time:** while an answer streams, a new question shows "A responder… aguarda."

## Errors

| Situation | What the user sees |
|---|---|
| Backend unreachable | "Não foi possível ligar a URL..." or "Sem resposta de URL...", naming the URL. For `localhost` the hint is "... aponta para o próprio iPhone. Nas Definições, usa o IP do Mac ...". |
| `{"error"}` from the backend | The backend's message |
| HTTP 413 or 422 | "A imagem é demasiado grande para o servidor." / "O servidor não aceitou o pedido (dados inválidos)." |
| Other HTTP status | "Erro do servidor (N)." |
| Stream ends without `[DONE]` | "A resposta ficou incompleta. Tenta de novo." Nothing is spoken. |
| Consent not given | The privacy sheet, not an error ([Privacy](../privacy/README.md)) |

Every error shows "Tentar de novo", which resends the last question and frame, and is announced to VoiceOver. An ask runs in its own task, so a failure never stops detection.

## Code and tests

`App/UI/ChatModel.swift`, `App/UI/ChatPanel.swift`, `Packages/VACore/Sources/VACore/{AskCoordinator,TextReader,GenerationGate}.swift`, `Network/{AskClient,ImageCropper}.swift`, `Voice/ObjectName.swift`; backend `app/main.py`. Tests: `AskCoordinatorTests`, `AskClientTests`, `ObjectNameTests`, `TextReaderTests`, backend `tests/test_ask.py`. The endpoint is specified in [Backend API](../../system/README.md#backend-api).
