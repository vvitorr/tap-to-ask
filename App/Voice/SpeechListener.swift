import AVFoundation
import Speech

/// Push-to-talk speech recognition. Task 9: stop `Speaker` before calling `start`.
@MainActor
final class SpeechListener {
    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var continuation: AsyncStream<String>.Continuation?
    private var observers: [NSObjectProtocol] = []
    private var running = false

    /// Partial transcripts are yielded as they arrive; the last one yielded is the final.
    /// Throws `VoiceError` when permission or recognizer is missing. A second call stops the first session.
    func start(locale: Locale) async throws -> AsyncStream<String> {
        stop()
        try await authorize()
        guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.isAvailable else {
            throw VoiceError.recognizerUnavailable
        }
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        // Only when supported: forcing it on an unsupported locale makes recognition fail.
        req.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition

        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.record, mode: .measurement, options: .duckOthers)
        try session.setActive(true, options: .notifyOthersOnDeactivation)

        let input = engine.inputNode
        input.installTap(onBus: 0, bufferSize: 1024, format: input.outputFormat(forBus: 0)) { buffer, _ in
            req.append(buffer)
        }
        engine.prepare()
        do { try engine.start() } catch {
            input.removeTap(onBus: 0)
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
            throw error
        }
        request = req
        running = true

        let (stream, cont) = AsyncStream<String>.makeStream()
        continuation = cont
        cont.onTermination = { [weak self] _ in Task { @MainActor in self?.stop() } }
        task = recognizer.recognitionTask(with: req) { [weak self] result, error in
            let text = result?.bestTranscription.formattedString
            let done = result?.isFinal == true || error != nil
            Task { @MainActor in
                guard let self, self.request === req else { return } // stale callback from an older session
                if let text { cont.yield(text) }
                if done { self.stop() }
            }
        }
        let nc = NotificationCenter.default
        observers = [
            nc.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.stop() }
            },
            nc.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] n in
                let raw = n.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
                if raw.flatMap(AVAudioSession.RouteChangeReason.init) == .oldDeviceUnavailable {
                    MainActor.assumeIsolated { self?.stop() }
                }
            },
        ]
        return stream
    }

    /// Ends the stream, removes the tap, stops the engine, cancels recognition, restores the audio session. Idempotent.
    func stop() {
        guard running else { return }
        running = false
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        request?.endAudio()
        task?.cancel()
        task = nil
        request = nil
        continuation?.finish()
        continuation = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func authorize() async throws {
        let speech = await withCheckedContinuation { c in
            SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0) }
        }
        switch speech {
        case .authorized: break
        case .restricted: throw VoiceError.speechRestricted
        default: throw VoiceError.speechDenied
        }
        guard await AVAudioApplication.requestRecordPermission() else { throw VoiceError.microphoneDenied }
    }
}
