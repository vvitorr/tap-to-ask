import AVFoundation
import Speech

/// Push-to-talk speech recognition. Task 9: stop `Speaker` before calling `start`.
/// On button release call `finish()` (graceful: waits for the final transcript). Use `stop()` (hard, drops
/// the pending final) only for teardown: interruption, scene inactive, view gone.
@MainActor
final class SpeechListener {
    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var continuation: AsyncStream<String>.Continuation?
    private var observers: [NSObjectProtocol] = []
    private var recognizer: SFSpeechRecognizer? // Apple requires a strong reference for the session lifetime
    private var running = false
    var isRunning: Bool { running }
    private var finishing = false
    /// Session token: bumped by every start/stop/finish-timeout so stale awaits, timers and stream
    /// terminations never act on a newer session.
    private var generation = 0

    /// Partial transcripts are yielded as they arrive; the last one yielded is the final.
    /// Throws `VoiceError` when permission or recognizer is missing. A second call supersedes the first
    /// (also while it awaits permission). If `stop()`/`finish()`/a newer `start` happens during the permission
    /// wait, this returns an already finished empty stream and the mic is never opened.
    func start(locale: Locale) async throws -> AsyncStream<String> {
        stop()
        let id = generation
        try await authorize()
        guard id == generation else { return AsyncStream { $0.finish() } }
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
        let format = input.outputFormat(forBus: 0)
        // installTap raises an NSException (crash) on an invalid format, e.g. no input route.
        guard format.sampleRate > 0, format.channelCount > 0 else {
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
            throw VoiceError.inputUnavailable
        }
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            req.append(buffer)
        }
        engine.prepare()
        do { try engine.start() } catch {
            input.removeTap(onBus: 0)
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
            throw error
        }
        request = req
        self.recognizer = recognizer
        running = true
        finishing = false

        let (stream, cont) = AsyncStream<String>.makeStream()
        continuation = cont
        cont.onTermination = { [weak self] _ in Task { @MainActor in if self?.generation == id { self?.stop() } } }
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

    /// Graceful end for button release: stops capturing, then waits (max ~2 s) for the final transcript
    /// before the full teardown. Idempotent.
    func finish() {
        guard running else { generation += 1; return } // release during the permission wait: cancel start
        guard !finishing else { return }
        finishing = true
        let id = generation
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        request?.endAudio()
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(2))
            if self?.generation == id { self?.stop() }
        }
    }

    /// Hard stop. Ends the stream, removes the tap, stops the engine, cancels recognition, restores the audio session. Idempotent.
    func stop() {
        generation += 1
        guard running else { return }
        running = false
        finishing = false
        recognizer = nil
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
