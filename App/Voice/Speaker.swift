import AVFoundation
import VACore

/// Text to speech. Task 9: call `stop()` before starting `SpeechListener` (the app must not talk over the user).
final class Speaker: NSObject, AVSpeechSynthesizerDelegate {
    private let synth = AVSpeechSynthesizer()
    private var current: AVSpeechUtterance?

    override init() {
        super.init()
        synth.delegate = self
    }

    /// Starting a new utterance stops the current one. `language` is a BCP-47 tag, e.g. from `voiceLanguage(for:)`.
    func speak(_ text: String, language: String) {
        stop()
        guard !text.isEmpty else { return }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio)
        try? session.setActive(true)
        // Markdown marks would be read aloud ("asterisco"): strip them.
        let u = AVSpeechUtterance(string: text.replacingOccurrences(of: "[*#_`]", with: "", options: .regularExpression))
        u.voice = Self.bestVoice(language)
        u.rate = AVSpeechUtteranceDefaultSpeechRate * 0.95 // slightly slower sounds less robotic
        u.postUtteranceDelay = 0.1
        current = u
        synth.speak(u)
    }

    /// Best installed voice for the language: premium > enhanced > default. The user can download better ones in
    /// iOS Settings > Accessibility > Spoken Content > Voices.
    static func bestVoice(_ language: String) -> AVSpeechSynthesisVoice? {
        let all = AVSpeechSynthesisVoice.speechVoices()
        let exact = all.filter { $0.language == language }
        let pool = exact.isEmpty ? all.filter { $0.language.hasPrefix(String(language.prefix(2))) } : exact
        return pool.max { $0.quality.rawValue < $1.quality.rawValue } ?? AVSpeechSynthesisVoice(language: language)
    }

    /// Interrupts immediately and releases the audio session. Safe to call when idle.
    func stop() {
        guard current != nil || synth.isSpeaking else { return }
        current = nil // before stopSpeaking so the delegate ignores the cancel
        synth.stopSpeaking(at: .immediate)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        // Only the live utterance restores the session: a stale callback must not kill a newer session.
        DispatchQueue.main.async { [self] in
            guard utterance === current else { return }
            current = nil
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }
}
