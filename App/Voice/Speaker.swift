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
        let u = AVSpeechUtterance(string: text)
        u.voice = AVSpeechSynthesisVoice(language: language)
        current = u
        synth.speak(u)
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
