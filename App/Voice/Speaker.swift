import AVFoundation
import VACore

/// Text to speech, started while the answer is still streaming: `beginStream()`, `feed(delta)` for every chunk,
/// `endStream()`. Each finished sentence is turned into audio by Gemini TTS through the backend (`/tts`, natural
/// voice), downloaded ahead (at most `prefetch` at a time) and played in order; if the server fails, that and the
/// next sentences use the iPhone voice. Call `stop()` before starting `SpeechListener` (the app must not talk
/// over the user): it also closes the stream, so late deltas of the same answer are ignored.
@MainActor
final class Speaker: NSObject, AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate {
    private struct Item { let text: String; var audio: Task<Data?, Never>? }
    private static let prefetch = 3   // /tts requests in flight: enough to stay ahead, gentle on the free quota

    private let synth = AVSpeechSynthesizer()
    private var current: AVSpeechUtterance?
    private var player: AVAudioPlayer?
    private var queue: [Item] = []
    private var buffer = ""          // text of the sentence still being written
    private var pump: Task<Void, Never>?
    private var generation = 0       // a newer stream/stop makes late downloads and callbacks harmless
    private var remoteFailed = false // after one server failure the rest of the stream uses the iPhone voice
    private var ended = false        // endStream() was called
    private var isOpen = false       // between beginStream() and endStream()/stop(): only then is text accepted
    private var sessionActive = false
    private var playbackDone: CheckedContinuation<Void, Never>?

    override init() {
        super.init()
        synth.delegate = self
    }

    // MARK: Streaming API

    /// Stops whatever is playing and starts a new, empty stream.
    func beginStream() {
        stop()
        ended = false
        isOpen = true
    }

    func feed(_ delta: String) {
        guard isOpen else { return } // stopped (mic pressed, app in background): the rest of this answer stays silent
        buffer += delta
        while let end = sentenceBreak(in: buffer) {
            enqueue(String(buffer[..<end]))
            buffer = String(buffer[end...])
        }
    }

    /// The answer is complete: speak whatever is left.
    func endStream() {
        guard isOpen else { return }
        isOpen = false
        enqueue(buffer)
        buffer = ""
        ended = true
        if pump == nil { deactivateSession() }
    }

    /// Interrupts immediately and releases the audio session. Safe to call when idle.
    func stop() {
        generation += 1
        isOpen = false
        queue.forEach { $0.audio?.cancel() }
        queue = []
        buffer = ""
        pump?.cancel()
        pump = nil
        remoteFailed = false
        player?.stop()
        player = nil
        current = nil // before stopSpeaking so the delegate ignores the cancel
        if synth.isSpeaking { synth.stopSpeaking(at: .immediate) }
        playbackDone?.resume() // unblocks the old pump, which then sees the new generation and exits
        playbackDone = nil
        deactivateSession()
    }

    // MARK: Queue

    private func enqueue(_ raw: String) {
        // Markdown marks would be read aloud ("asterisco"): strip emphasis, code ticks and heading marks.
        let text = raw.replacingOccurrences(of: "(?m)[*`]|^#+\\s*", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        queue.append(Item(text: text, audio: nil))
        prefetchAudio()
        startPump()
    }

    /// Starts the downloads for the next `prefetch` sentences. After a failure nothing more is fetched.
    private func prefetchAudio() {
        guard !remoteFailed else { return }
        for i in queue.indices.prefix(Self.prefetch) where queue[i].audio == nil {
            let text = queue[i].text
            queue[i].audio = Task.detached { try? await Self.fetchAudio(text) }
        }
    }

    private func startPump() {
        guard pump == nil else { return }
        let gen = generation
        pump = Task {
            while gen == generation, let item = queue.first {
                let data = await item.audio?.value
                guard gen == generation else { return }
                queue.removeFirst()
                prefetchAudio()
                activateSession()
                // One voice per answer: once the server failed, already downloaded sentences use the iPhone voice too.
                if !remoteFailed, let data, play(data) {
                    await waitForEnd()
                } else {
                    remoteFailed = true
                    speakLocally(item.text)
                    await waitForEnd()
                }
            }
            guard gen == generation else { return }
            pump = nil
            if ended { deactivateSession() }
        }
    }

    private func waitForEnd() async { await withCheckedContinuation { playbackDone = $0 } }

    private func playbackFinished() {
        playbackDone?.resume()
        playbackDone = nil
    }

    // MARK: Audio

    private nonisolated static func fetchAudio(_ text: String) async throws -> Data {
        var req = URLRequest(url: AppSettings().backendURL.appendingPathComponent("tts"))
        req.httpMethod = "POST"
        req.timeoutInterval = 15
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONEncoder().encode(["text": text])
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200, data.count > 44 else { throw URLError(.badServerResponse) }
        return data
    }

    private func play(_ data: Data) -> Bool {
        guard let p = try? AVAudioPlayer(data: data) else { return false }
        p.delegate = self
        player = p
        return p.play()
    }

    /// Best installed iPhone voice: premium > enhanced > default. Better ones can be downloaded in
    /// iOS Settings > Accessibility > Spoken Content > Voices.
    private func speakLocally(_ text: String) {
        let u = AVSpeechUtterance(string: text)
        u.voice = Self.bestVoice(voiceLanguage(for: text))
        u.rate = AVSpeechUtteranceDefaultSpeechRate * 0.95
        current = u
        synth.speak(u)
    }

    static func bestVoice(_ language: String) -> AVSpeechSynthesisVoice? {
        let all = AVSpeechSynthesisVoice.speechVoices()
        let exact = all.filter { $0.language == language }
        let pool = exact.isEmpty ? all.filter { $0.language.hasPrefix(String(language.prefix(2))) } : exact
        return pool.max { $0.quality.rawValue < $1.quality.rawValue } ?? AVSpeechSynthesisVoice(language: language)
    }

    private func activateSession() {
        guard !sessionActive else { return }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio)
        try? session.setActive(true)
        sessionActive = true
    }

    private func deactivateSession() {
        guard sessionActive else { return }
        sessionActive = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    // MARK: Delegates (callbacks arrive off the main actor; only an id crosses to it, the objects are not Sendable)

    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in
            guard let current, ObjectIdentifier(current) == id else { return } // stale, or cancelled by stop()
            self.current = nil
            playbackFinished()
        }
    }

    /// iOS cancels speech on interruptions (call, Siri): without this the queue would wait forever.
    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        speechSynthesizer(s, didFinish: utterance)
    }

    nonisolated func audioPlayerDidFinishPlaying(_ p: AVAudioPlayer, successfully flag: Bool) { playerEnded(p) }

    nonisolated func audioPlayerDecodeErrorDidOccur(_ p: AVAudioPlayer, error: Error?) { playerEnded(p) }

    private nonisolated func playerEnded(_ p: AVAudioPlayer) {
        let id = ObjectIdentifier(p)
        Task { @MainActor in
            guard let player, ObjectIdentifier(player) == id else { return }
            self.player = nil
            playbackFinished()
        }
    }
}
