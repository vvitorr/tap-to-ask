# AI-Powered Visual Assistant Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** App iOS no iPhone 13 que deteta objetos em tempo real e responde por voz a perguntas sobre o que vê, com um backend FastAPI a chamar um LLM multimodal.

**Architecture:** Deteção (YOLO Core ML), tracking e OCR correm no iPhone. Ao tocar num objeto ou perguntar, a app recorta a zona e envia ao backend, que chama o LLM (Gemini por defeito, Groq alternativa) e devolve a resposta em streaming SSE. Voz com Speech e AVSpeechSynthesizer.

**Tech Stack:** Swift/SwiftUI, AVFoundation, Vision, Core ML, Speech, XcodeGen; Python, FastAPI, pytest, ultralytics (só para exportar o modelo).

**Spec:** `docs/superpowers/specs/2026-12-04-ai-visual-assistant-design.md`

## Global Constraints

- iPhone 13 (A15, 4 GB RAM); Mac M3 como backend e máquina de desenvolvimento.
- Deteção em tempo real ≥15 fps; deteção funciona offline.
- Detetor: YOLO (80 classes COCO) via Core ML, com caixas, confiança e tracking.
- Chave do LLM só no backend (`.env` fora do Git); fornecedor por `LLM_PROVIDER` e `LLM_MODEL`; nomes de modelos confirmados nas docs na implementação.
- Nunca enviar vídeo contínuo ao LLM: só recortes/frames sob ação do utilizador, com aviso de privacidade antes do primeiro envio.
- Streaming por SSE; HTTP em LAN com exceção ATS local; URL do backend configurável na app.
- STT no dispositivo em pt-PT e en; TTS com voz do sistema.
- Conta Apple gratuita: a app expira em 7 dias.
- Commits sem linha `Co-Authored-By` nem atribuição ao Claude (preferência do Vitor, autor exclusivo: Vitor).
- Repositório novo `visual-assistant` em `~/Documents/GitHub/`, backend em `backend/`.

## Review Focus

1. Permissão da câmara negada ou revogada: mensagem clara com atalho às Definições, sem crash.
2. Backend inalcançável ou ligação cortada a meio do stream: a app mostra erro e a deteção local continua.
3. Toque em caixas sobrepostas: escolhe a caixa mais pequena que contém o ponto.
4. Zero deteções: perguntar continua a funcionar sobre o frame inteiro.
5. Backend recebe imagem enorme/não-imagem ou pergunta vazia: responde 422 sem chamar o LLM.
6. Orientação: caixas alinhadas em retrato e paisagem.

---

### Task 1: Repositório, projeto Xcode e backend esqueleto

**Files:**
- Create: `project.yml`, `App/VisualAssistantApp.swift`, `App/ContentView.swift`, `backend/app/main.py`, `backend/pyproject.toml`, `backend/tests/test_health.py`, `.gitignore`, `README.md`
- Move: os dois documentos de `docs/superpowers/` desta sessão para o novo repositório

**Interfaces:**
- Produces: alvo iOS `VisualAssistant` (deployment target 17.0, bundle id `dev.vitor.visualassistant`); `GET /health` → `{"status":"ok"}`.

- [ ] **Step 1:** Pedir a pasta com `request_directory`/`change_directory` para `~/Documents/GitHub/visual-assistant`, `git init`, propor branch.
- [ ] **Step 2: Write failing test** `test_health_returns_ok`: `TestClient(app).get("/health").json() == {"status": "ok"}`.
- [ ] **Step 3:** Run `cd backend && pytest -q`. Expected: FAIL (app não existe).
- [ ] **Step 4:** Implementar `app = FastAPI()` com `/health` em `backend/app/main.py`; `.gitignore` inclui `.env`, `*.xcodeproj`, `*.mlpackage`.
- [ ] **Step 5:** `project.yml` (XcodeGen) com chaves `NSCameraUsageDescription`, `NSMicrophoneUsageDescription`, `NSSpeechRecognitionUsageDescription`, `NSAppTransportSecurity/NSAllowsLocalNetworking`. Run `xcodegen && xcodebuild -scheme VisualAssistant -destination 'generic/platform=iOS Simulator' build`. Expected: BUILD SUCCEEDED.
- [ ] **Step 6:** Run `pytest -q`. Expected: PASS. Commit `chore: scaffold app and backend`.

### Task 2: Câmara

**Files:**
- Create: `App/Camera/CameraService.swift`, `App/Camera/CameraPreview.swift`
- Test: `Tests/CameraPermissionTests.swift`

**Interfaces:**
- Produces: `enum CameraAccess { case granted, denied, undetermined }`; `func CameraAccess.from(_ s: AVAuthorizationStatus) -> CameraAccess`; `final class CameraService { var frames: AsyncStream<CVPixelBuffer> { get }; func start() async -> CameraAccess; func stop() }`.

- [ ] **Step 1: Write failing test** `test_denied_and_restricted_map_to_denied`, `test_notDetermined_maps_to_undetermined`.
- [ ] **Step 2:** Run `xcodebuild test -scheme VisualAssistant -destination 'platform=iOS Simulator,name=iPhone 15'`. Expected: FAIL.
- [ ] **Step 3:** Implementar o mapeamento e `CameraService` (AVCaptureSession, 1280x720, `kCVPixelFormatType_32BGRA`, descarta frames atrasados). `ContentView` mostra preview ou, se `denied`, mensagem com botão que abre `UIApplication.openSettingsURLString`.
- [ ] **Step 4:** Testes PASS. Verificação manual no iPhone: preview aparece; negar permissão mostra a mensagem. Commit `feat: camera preview`.

### Task 3: Detetor YOLO em Core ML

**Files:**
- Create: `tools/export_yolo.py`, `App/Detection/Detection.swift`, `App/Detection/Detector.swift`, `App/Detection/CoordinateMapper.swift`
- Test: `Tests/DetectorTests.swift`

**Interfaces:**
- Produces: `struct Detection { let label: String; let confidence: Float; let box: CGRect }` (`box` normalizado 0–1, origem em cima à esquerda); `protocol Detector { func detect(_ frame: CVPixelBuffer) async throws -> [Detection] }`; `struct CoordinateMapper { init(viewSize: CGSize, imageSize: CGSize); func viewRect(for box: CGRect) -> CGRect }` (aspect-fill); `final class CoreMLDetector: Detector { init(minConfidence: Float = 0.4) }`.

- [ ] **Step 1:** `tools/export_yolo.py` exporta YOLO11n (alternativa YOLOv8n) com `format="coreml", nms=True, imgsz=640` para `App/Models/yolo.mlpackage`. Run `python tools/export_yolo.py`. Expected: pasta `yolo.mlpackage` criada.
- [ ] **Step 2: Write failing tests** `test_viewRect_aspectFill_centersCrop` (imagem 1280x720 em vista 390x844: caixa `(0,0,1,1)` ocupa a vista inteira com corte lateral), `test_detections_below_minConfidence_are_dropped`.
- [ ] **Step 3:** Run testes. Expected: FAIL.
- [ ] **Step 4:** Implementar `CoordinateMapper` e `CoreMLDetector` (VNCoreMLRequest, converte observações para `Detection`, inverte o eixo Y do Vision).
- [ ] **Step 5:** Testes PASS. Medir fps no iPhone com um contador no ecrã; se <15 fps, trocar para o modelo menor/`imgsz=480` e anotar o resultado no README. Commit `feat: yolo core ml detector`.

### Task 4: Tracking e overlay

**Files:**
- Create: `App/Detection/Tracker.swift`, `App/UI/DetectionOverlay.swift`
- Test: `Tests/TrackerTests.swift`

**Interfaces:**
- Consumes: `Detection` (Task 3), `CoordinateMapper` (Task 3).
- Produces: `struct Track { let id: Int; let label: String; let confidence: Float; let box: CGRect }`; `final class Tracker { init(iouThreshold: Float = 0.3, maxMisses: Int = 5); func update(_ detections: [Detection]) -> [Track] }`; `func track(at point: CGPoint, in tracks: [Track]) -> Track?` (ponto e caixas normalizados).

- [ ] **Step 1: Write failing tests** `test_id_is_stable_across_frames_when_box_moves_slightly`, `test_id_dropped_after_maxMisses`, `test_new_object_gets_new_id`, `test_tap_on_overlap_picks_smallest_box`, `test_tap_outside_returns_nil`.
- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implementar tracker IoU guloso por label; `track(at:)` escolhe a menor área entre as que contêm o ponto. Overlay com caixa, etiqueta e confiança em %, ligado ao fluxo de frames em `ContentView`.
- [ ] **Step 4:** Testes PASS; verificação manual com o telemóvel em retrato e paisagem (caixas alinhadas). Commit `feat: tracking and overlay`.

### Task 5: OCR

**Files:**
- Create: `App/Vision/TextReader.swift`
- Test: `Tests/TextReaderTests.swift`

**Interfaces:**
- Produces: `struct TextReader { func read(_ image: CGImage) async throws -> [String] }` (uma entrada por linha, na ordem de leitura).

- [ ] **Step 1: Write failing test** `test_reads_rendered_text`: renderiza "ROUTER 2911" num CGImage e verifica que alguma linha contém "2911".
- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implementar com `VNRecognizeTextRequest` (`.accurate`, `recognitionLanguages = ["pt-PT","en-US"]`).
- [ ] **Step 4:** PASS. Commit `feat: ocr`.

### Task 6: Backend `/ask` com streaming

**Files:**
- Create: `backend/app/llm/base.py`, `backend/app/llm/gemini.py`, `backend/app/llm/groq.py`, `backend/app/llm/factory.py`, `backend/app/sessions.py`, `backend/app/schemas.py`, `backend/.env.example`
- Modify: `backend/app/main.py`
- Test: `backend/tests/test_ask.py`

**Interfaces:**
- Produces: `class LLMProvider(Protocol): def stream(self, history: list[Message], question: str, images: list[bytes]) -> AsyncIterator[str]`; `def make_provider(env: Mapping[str,str]) -> LLMProvider` (`LLM_PROVIDER` ∈ `gemini|groq`); `POST /ask` multipart: `session_id: str`, `question: str`, `context: str` (JSON com deteções), `crop: file`, `frame: file` (opcional) → `text/event-stream` com eventos `data: {"delta": "..."}` e final `data: [DONE]`.

- [ ] **Step 1: Write failing tests** com `FakeProvider` injetado: `test_ask_streams_deltas_then_done`, `test_second_call_with_same_session_sees_history`, `test_empty_question_returns_422_and_provider_not_called`, `test_non_image_crop_returns_422`, `test_image_over_4MB_returns_413`, `test_unknown_provider_env_fails_at_startup`.
- [ ] **Step 2:** Run `pytest -q`. Expected: FAIL.
- [ ] **Step 3:** Implementar schemas, memória de sessão em dicionário limitada a 20 mensagens por sessão, endpoint com `StreamingResponse`, validação de tipo por magic bytes (JPEG/PNG), limite 4 MB. Prompt de sistema: assistente visual que responde em pt-PT, curto, usando a lista de deteções como contexto, sem inventar o que não vê.
- [ ] **Step 4:** Implementar `gemini.py` e `groq.py` com SDK/HTTP oficial; confirmar nome do modelo de visão nas docs e pô-lo em `.env.example`. Teste manual com `curl -N -F ... http://localhost:8000/ask`.
- [ ] **Step 5:** PASS. Commit `feat: ask endpoint with sse`.

### Task 7: Cliente da app e privacidade

**Files:**
- Create: `App/Network/AskClient.swift`, `App/Network/ImageCropper.swift`, `App/Settings/AppSettings.swift`, `App/UI/PrivacyConsent.swift`
- Test: `Tests/AskClientTests.swift`, `Tests/ImageCropperTests.swift`

**Interfaces:**
- Consumes: `Track` (Task 4).
- Produces: `struct AskRequest { let sessionID: String; let question: String; let detections: [Track]; let crop: CGImage; let frame: CGImage? }`; `final class AskClient { init(baseURL: URL, session: URLSession = .shared); func ask(_ r: AskRequest) -> AsyncThrowingStream<String, Error> }`; `enum ImageCropper { static func crop(_ image: CGImage, to normalized: CGRect, maxSide: Int = 768) -> CGImage; static func jpeg(_ image: CGImage, quality: CGFloat = 0.7) -> Data }`; `AppSettings.backendURL: URL` (UserDefaults).

- [ ] **Step 1: Write failing tests** com `URLProtocol` falso: `test_parses_sse_deltas_in_order`, `test_stops_on_DONE`, `test_connection_error_is_thrown_not_swallowed`; `test_crop_clamps_box_outside_image`, `test_crop_downscales_to_maxSide`.
- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implementar. O primeiro envio mostra `PrivacyConsent` (aviso de que a imagem sai do telemóvel para um fornecedor de IA); sem consentimento, nada é enviado. Ecrã de definições para `backendURL`.
- [ ] **Step 4:** PASS. Commit `feat: ask client and privacy consent`.

### Task 8: Voz

**Files:**
- Create: `App/Voice/SpeechListener.swift`, `App/Voice/Speaker.swift`
- Test: `Tests/VoiceTests.swift`

**Interfaces:**
- Produces: `final class SpeechListener { func start(locale: Locale) async throws -> AsyncStream<String>; func stop() }` (transcrição parcial, última é a final; `requiresOnDeviceRecognition = true` quando suportado); `final class Speaker { func speak(_ text: String, language: String); func stop() }`; `func voiceLanguage(for text: String) -> String` (devolve `"pt-PT"` ou `"en-US"` pela deteção de idioma).

- [ ] **Step 1: Write failing tests** `test_language_detection_portuguese`, `test_language_detection_english`.
- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implementar com `NLLanguageRecognizer`; botão push-to-talk; iniciar nova fala interrompe o `Speaker`.
- [ ] **Step 4:** PASS. Verificação manual no iPhone: perguntar em pt-PT e em inglês, ouvir a resposta. Commit `feat: voice in and out`.

### Task 9: Integração, conversa e demo

**Files:**
- Create: `App/UI/ChatPanel.swift`, `App/AskCoordinator.swift`, `docs/architecture.md`
- Modify: `App/ContentView.swift`, `README.md`
- Test: `Tests/AskCoordinatorTests.swift`

**Interfaces:**
- Consumes: tudo acima.
- Produces: `final class AskCoordinator { func ask(question: String, selected: Track?, tracks: [Track], frame: CGImage) -> AsyncThrowingStream<String, Error> }`; sem objeto selecionado, usa o frame inteiro como `crop`.

- [ ] **Step 1: Write failing tests** com cliente falso: `test_without_selection_uses_full_frame`, `test_with_selection_uses_cropped_track_box`, `test_same_sessionID_across_questions_until_reset`, `test_backend_error_does_not_stop_detection` (o erro chega ao chamador, o fluxo de frames continua).
- [ ] **Step 2:** Run. Expected: FAIL; implementar e voltar a correr. Expected: PASS.
- [ ] **Step 3:** Painel de conversa (texto em streaming, botão falar, botão OCR "ler texto" que envia as linhas lidas como contexto), estado de erro com "tentar de novo", botão para nova conversa.
- [ ] **Step 4:** README com diagrama, como correr backend (`uvicorn`) e instalar no iPhone (aviso dos 7 dias); `docs/architecture.md` com o fluxo. Gravar demo de 60 s: apontar, caixas, tocar num objeto fora do COCO, ouvir a explicação. Commit `feat: integration and demo`.
