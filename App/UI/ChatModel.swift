import CoreVideo
import Foundation
import Observation
import VACore

/// Latest detection state, written by the frame loop and read when a question is sent.
/// Holds one pixel buffer only; it is converted to a CGImage at send time.
@MainActor
final class LiveContext {
    var tracks: [Track] = []
    var selected: Track?
    var buffer: CVPixelBuffer?
}

/// Reads the backend URL at call time so a Settings change applies to the next question.
private struct LiveClient: AskClienting {
    func ask(_ r: AskRequest) -> AsyncThrowingStream<String, Error> {
        AskClient(baseURL: AppSettings().backendURL, consent: ConsentStore()).ask(r)
    }
}

@MainActor
@Observable
final class ChatModel {
    struct Message: Identifiable { let id = UUID(); let isUser: Bool; var text: String }
    private struct Pending {
        let question: String; let selected: Track?; let tracks: [Track]; let frame: CGImage
        var namesObject = false // first line of the answer is the object's name (replaces the YOLO label)
    }

    private(set) var messages: [Message] = []
    private(set) var busy = false
    private(set) var error: String?
    private(set) var notice: String? // short hint, no retry button
    private(set) var objectName: String? // the AI's name for the tapped object; shown instead of the YOLO label
    var needsConsent = false

    @ObservationIgnored private let live: LiveContext
    @ObservationIgnored private let coordinator = AskCoordinator(client: LiveClient())
    @ObservationIgnored private let consent = ConsentStore()
    @ObservationIgnored private let speaker = Speaker()
    @ObservationIgnored private var conversationLanguage: String? // language of the current conversation
    @ObservationIgnored private let listener = SpeechListener()
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var gate = GenerationGate() // stale asks/OCR must not touch state
    @ObservationIgnored private var pending: Pending? // waiting for consent
    @ObservationIgnored private var last: Pending?    // for "Tentar de novo"
    // Voice: pendingStart is true from button press until release, so a release that happens while
    // `start` is still awaiting is not lost (the listener cannot know the button is already up).
    @ObservationIgnored private var pendingStart = false
    @ObservationIgnored private var finishedByUs = false
    @ObservationIgnored private var voiceSession = 0
    @ObservationIgnored private var voiceTask: Task<Void, Never>?

    init(live: LiveContext) { self.live = live }

    // MARK: Asking

    /// Returns true when the question was accepted (sent, or parked for the consent sheet).
    @discardableResult
    func send(_ question: String, namesObject: Bool = false) -> Bool {
        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return false }
        notice = nil
        guard !busy else { notice = "A responder… aguarda."; return false }
        // Language changed in Settings: the old conversation is in the other language, start clean.
        let lang = AppSettings().speechLanguage
        if let c = conversationLanguage, c != lang { newConversation() }
        conversationLanguage = lang
        guard var p = snapshot(q) else { notice = "Sem imagem da câmara."; return false }
        p.namesObject = namesObject
        submit(p, appendUser: true)
        return true
    }

    /// Tap on an object: fresh conversation about that object alone (the coordinator sends only its crop).
    func analyze(_ track: Track) {
        newConversation()
        live.selected = track
        send(AppSettings().speechLanguage == "en-US"
             ? "What is this? On the first line write only the object's name (1 to 3 words). Then describe it in one short sentence."
             : "O que é isto? Na primeira linha escreve só o nome do objeto (1 a 3 palavras). Depois descreve-o numa frase curta.",
             namesObject: true)
    }

    func retry() {
        guard let p = last, !busy else { return }
        if messages.last?.isUser == false { messages.removeLast() } // drop the failed/partial answer
        submit(p, appendUser: false)
    }

    func newConversation() {
        gate.invalidate()
        task?.cancel()
        speaker.stop()
        coordinator.newConversation()
        messages = []; error = nil; notice = nil; busy = false; last = nil; objectName = nil
    }

    /// OCR on the current frame; the lines become context of a normal question.
    func readText() {
        guard !busy, let frame = live.buffer.flatMap(ImageCropper.cgImage(from:)) else { notice = "Sem imagem da câmara ainda."; return }
        speaker.stop()
        busy = true; error = nil; notice = nil
        let tracks = live.tracks
        let gen = gate.next()
        task = Task {
            // TextReader.perform is synchronous: keep it off the main actor.
            let lines = try? await Task.detached { try await TextReader().read(frame) }.value
            guard gate.isCurrent(gen), !Task.isCancelled else { return } // "Nova conversa" during OCR
            busy = false
            guard let lines, !lines.isEmpty else { notice = "Não encontrei texto na imagem."; return }
            let q = "Texto lido pela câmara: \(lines.joined(separator: " | ")). Lê e explica este texto."
            submit(Pending(question: q, selected: nil, tracks: tracks, frame: frame), appendUser: true)
        }
    }

    func acceptConsent() {
        let p = pending
        pending = nil
        consent.grant()
        needsConsent = false
        if let p { submit(p, appendUser: true, skipConsentCheck: true) }
    }

    func cancelConsent() { pending = nil; needsConsent = false } // nothing is sent

    /// Sheet dismissed by swipe: same as cancel.
    func consentDismissed() { pending = nil }

    private func snapshot(_ q: String) -> Pending? {
        guard let frame = live.buffer.flatMap(ImageCropper.cgImage(from:)) else { return nil }
        return Pending(question: q, selected: live.selected, tracks: live.tracks, frame: frame)
    }

    private func submit(_ p: Pending, appendUser: Bool, skipConsentCheck: Bool = false) {
        if !skipConsentCheck && !consent.hasConsented { pending = p; needsConsent = true; return }
        speaker.beginStream() // sentences are spoken while the answer is still arriving
        last = p
        error = nil; notice = nil; busy = true
        let gen = gate.next()
        let user = Message(isUser: true, text: p.question), answer = Message(isUser: false, text: "")
        if appendUser { messages.append(user) }
        messages.append(answer)
        task = Task {
            var full = ""
            do {
                // Own task: a failure here never reaches the detection loop. coordinator.ask does two small
                // crops synchronously on the main actor: accepted, images are small.
                guard gate.isCurrent(gen) else { return }
                for try await d in coordinator.ask(question: p.question, selected: p.selected, tracks: p.tracks, frame: p.frame,
                                                   language: AppSettings().speechLanguage) {
                    guard gate.isCurrent(gen), !Task.isCancelled else { return }
                    full += d
                    speaker.feed(d)
                    let shown = p.namesObject ? Self.splitName(full) : (name: nil, body: full)
                    if let n = shown.name { objectName = n }
                    if let i = messages.firstIndex(where: { $0.id == answer.id }) { messages[i].text = shown.body }
                }
                // The model ignored the "name on the first line" format: show everything as the answer.
                if p.namesObject, Self.splitName(full).name == nil, let i = messages.firstIndex(where: { $0.id == answer.id }) {
                    messages[i].text = full
                }
                // Cancelling ends the loop quietly: check before writing state or speaking.
                guard gate.isCurrent(gen), !Task.isCancelled else { return }
                busy = false
                speaker.endStream()
            } catch {
                guard gate.isCurrent(gen), !Task.isCancelled else { return }
                busy = false
                speaker.stop() // an error mid-answer: do not read out a partial answer
                if case ConsentError.notGranted = error {
                    messages.removeAll { $0.id == answer.id || (appendUser && $0.id == user.id) } // re-added on resend
                    pending = p; needsConsent = true
                } else {
                    self.error = Self.describe(error)
                }
            }
        }
    }

    /// First line = object name, the rest = description. Until the first newline arrives there is no name yet.
    static func splitName(_ s: String) -> (name: String?, body: String) {
        guard let nl = s.firstIndex(of: "\n") else { return (nil, "") }
        let name = s[..<nl].trimmingCharacters(in: CharacterSet(charactersIn: " *#_`.").union(.whitespaces))
        return (name.isEmpty ? nil : name, s[s.index(after: nl)...].trimmingCharacters(in: .whitespacesAndNewlines))
    }

    static func describe(_ e: Error) -> String {
        switch e {
        case AskError.server(let m): m
        case AskError.http(413): "A imagem é demasiado grande para o servidor."
        case AskError.http(422): "O servidor não aceitou o pedido (dados inválidos)."
        case AskError.http(let c): "Erro do servidor (\(c))."
        case AskError.encodingFailed: "Não foi possível preparar a imagem."
        case AskError.incomplete: "A resposta ficou incompleta. Tenta de novo."
        case is URLError: connectionHint(for: e, url: AppSettings().backendURL)
        default: e.localizedDescription
        }
    }

    /// Why the phone could not reach the server, naming the URL it tried.
    static func connectionHint(for e: Error, url: URL) -> String {
        let target = url.absoluteString
        if ["localhost", "127.0.0.1"].contains(url.host ?? "") {
            return "\(target) aponta para o próprio iPhone. Nas Definições, usa o IP do Mac (por exemplo 192.168.1.10:8000)."
        }
        switch (e as? URLError)?.code {
        case .timedOut:
            return "Sem resposta de \(target). O Mac e o iPhone estão na mesma Wi-Fi? O servidor está a correr?"
        default:
            return "Não foi possível ligar a \(target). Confirma o IP e a Wi-Fi, e em Definições do iPhone > VisualAssistant ativa \"Rede local\"."
        }
    }

    // MARK: Voice

    func talkStart() {
        pendingStart = true
        speaker.stop() // never talk over the user
        voiceTask?.cancel()
        voiceSession += 1
        let id = voiceSession
        finishedByUs = false
        voiceTask = Task {
            guard pendingStart else { return }
            var text = ""
            do {
                let stream = try await listener.start(locale: Locale(identifier: AppSettings().speechLanguage))
                // The button may have been released (or a newer press started) while start was awaiting.
                guard id == voiceSession else { listener.stop(); return }
                // Released but never gracefully finished (release came before the mic opened): stop.
                // If finish() already ran on the open listener, let it complete: the question is valid.
                guard pendingStart || finishedByUs else { listener.stop(); return }
                for await t in stream { text = t }
            } catch {
                if id == voiceSession { self.notice = error.localizedDescription }
                return
            }
            guard id == voiceSession else { return }
            // A hard stop also ends the stream: only text from our own finish() counts.
            guard finishedByUs, !text.isEmpty else { return }
            send(text)
        }
    }

    func talkRelease() {
        pendingStart = false
        finishedByUs = listener.isRunning // true only if finish() really ends an open recording
        listener.finish() // graceful: waits for the final transcript
    }

    /// Scene inactive/background or view gone: hard stop, text discarded.
    func teardownVoice() {
        pendingStart = false
        voiceSession += 1
        voiceTask?.cancel()
        listener.stop()
        speaker.stop()
    }
}
