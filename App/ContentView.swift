import SwiftUI
import VACore

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var service = CameraService()
    @State private var access = CameraAccess.undetermined
    @State private var tracks: [Track] = []
    @State private var imageSize = CGSize.zero
    @State private var selection = SelectionTracker()
    @State private var fps = 0
    @State private var detectorError: String?
    @State private var live: LiveContext
    @State private var chat: ChatModel
    @State private var showSettings = false

    init() {
        let l = LiveContext()
        _live = State(initialValue: l)
        _chat = State(initialValue: ChatModel(live: l))
    }

    var body: some View {
        Group {
            if access == .denied {
                VStack(spacing: 16) {
                    Text("Sem acesso à câmara. Ativa-o nas Definições.")
                    Button("Abrir Definições") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    }
                }
                .padding()
            } else {
                CameraPreview(service: service).ignoresSafeArea()
                    .overlay {
                        DetectionOverlay(tracks: tracks, imageSize: imageSize, selectedID: selection.selectedID, selectedName: chat.objectName) { // id survives the grace gap: no blinking
                            selection.select($0)
                            live.selected = $0
                            if let t = $0 { chat.analyze(t) } else { chat.newConversation() } // tap = analyse that object alone
                        }.ignoresSafeArea()
                    }
                    .overlay(alignment: .topLeading) {
                        if let detectorError {
                            Text(detectorError).font(.caption).padding(6)
                                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8)).padding(8)
                        }
                    }
                    .overlay(alignment: .topTrailing) {
                        Button { showSettings = true } label: {
                            Image(systemName: "gearshape.fill").padding(10).background(.black.opacity(0.5), in: Circle())
                        }.accessibilityLabel("Definições do servidor").padding(8)
                    }
                    .overlay(alignment: .bottom) {
                        ChatPanel(model: chat, hasSelection: selection.selectedID != nil) {
                            selection.select(nil)
                            live.selected = nil
                            chat.newConversation()
                        }
                    }
            }
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
        // Re-check on every foreground: covers granting/revoking in Settings.
        .task(id: scenePhase) { if scenePhase == .active { access = await service.start() } }
        .task { await runDetection() }
    }

    /// Sequential loop over a newest-1 stream: frames arriving during a detection are dropped, not queued.
    private func runDetection() async {
        let detector: CoreMLDetector
        do { detector = try CoreMLDetector() } catch {
            detectorError = "Erro ao carregar o modelo: \(error.localizedDescription)"
            return
        }
        let tracker = Tracker()
        var count = 0
        var windowStart = ContinuousClock.now
        defer { fps = 0 }
        for await frame in service.frames {
            // detect is nonisolated async, so inference runs off the main actor.
            // A failed frame clears the boxes instead of leaving stale ones.
            let result = (try? await detector.detect(frame)) ?? []
            let newTracks = tracker.update(result) // cheap, runs between frames
            let size = CGSize(width: CVPixelBufferGetWidth(frame), height: CVPixelBufferGetHeight(frame))
            live.buffer = frame // latest only; converted to CGImage when a question is sent
            live.tracks = newTracks
            if newTracks != tracks { tracks = newTracks }
            if size != imageSize { imageSize = size }
            // Selection survives short gaps (SelectionTracker grace); a thrown detect counts as an empty frame.
            let current = selection.update(tracks: newTracks)
            live.selected = current // nil during the grace gap: a question then uses the full frame
            count += 1
            if ContinuousClock.now - windowStart >= .seconds(1) {
                fps = count
                count = 0
                windowStart = .now
            }
        }
    }
}
