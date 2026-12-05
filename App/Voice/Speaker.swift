import AVFoundation
import VACore

/// Text to speech, started while the answer is still streaming: `beginStream()`, `feed(delta)` for every chunk,
/// `endStream()`. Each finished sentence is turned into audio by Gemini TTS through the backend (`/tts`, natural
/// voice), downloaded in parallel and played in order; if the server fails, that and the next sentences use the
/// iPhone voice. Call `stop()` before starting `SpeechListener` (the app must not talk over the user).
@MainActor
final class Speaker: NSObject, AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate {
    private struct Item { let text: String; let audio: Task<Data?, Never> }

    private let synth = AVSpeechSynthesizer()
    private var current: AVSpeechUtterance?
    private var player: AVAudioPlayer?
    private var queue: [Item] = []
    private var buffer = ""          // text of the sentence still being written
    private var pump: Task<Void, Never>?
    private var generation = 0       // a newer stream/stop makes late downloads and callbacks harmless
    private var remoteFailed = false // after one server failure the rest of the stream uses the iPhone voice
    private var ended = false        // endStream() was called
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
    }

    func feed(_ delta: String) {
        buffer += delta
        while let end = sentenceBreak(in: buffer) {
            enqueue(String(buffer[..<end]))
            buffer = String(buffer[end...])
        }
    }

    /// The answer is complete: speak whatever is left.
    func endStream() {
        enqueue(buffer)
        buffer = ""
        ended = true
        if pump == nil { deactivateSession() }
    }

    /// Interrupts immediately and releases the audio session. Safe to call when idle.
    func stop() {
        generation += 1
        queue.forEach { $0.audio.cancel() }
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
        // Markdown marks would be read aloud ("asterisco"): strip them.
        let text = raw.replacingOccurrences(of: "[*#_`]", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let audio: Task<Data?, Never> = remoteFailed ? Task { nil } : Task.detached { try? await Self.fetchAudio(text) }
        queue.append(Item(text: text, audio: audio))
        startPump()
    }

    private func startPump() {
        guard pump == nil else { return }
        let gen = generation
        pump = Task {
            while gen == generation, let item = queue.first {
                let data = await item.audio.value
                guard gen == generation else { return }
                queue.removeFirst()
                activateSession()
                if let data, play(data) {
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

    // MARK: Delegates (callbacks arrive off the main actor)

    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { [self] in
            MainActor.assumeIsolated {
                guard utterance === current else { return } // stale callback or cancelled by stop()
                current = nil
                playbackFinished()
            }
        }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ p: AVAudioPlayer, successfully flag: Bool) {
        DispatchQueue.main.async { [self] in
            MainActor.assumeIsolated {
                guard p === player else { return }
                player = nil
                playbackFinished()
            }
        }
    }

    nonisolated func audioPlayerDecodeErrorDidOccur(_ p: AVAudioPlayer, error: Error?) {
        DispatchQueue.main.async { [self] in
            MainActor.assumeIsolated {
                guard p === player else { return }
                player = nil
                playbackFinished()
            }
        }
    }
}
