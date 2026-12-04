import SwiftUI
import VACore

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var service = CameraService()
    @State private var access = CameraAccess.undetermined
    @State private var tracks: [Track] = []
    @State private var imageSize = CGSize.zero
    @State private var selectedTrack: Track? // read by the LLM flow (Task 9)
    @State private var fps = 0
    @State private var detectorError: String?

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
                        DetectionOverlay(tracks: tracks, imageSize: imageSize, selectedID: selectedTrack?.id) {
                            selectedTrack = $0
                        }.ignoresSafeArea()
                    }
                    .overlay(alignment: .topLeading) {
                        Text(detectorError ?? "\(fps) fps · \(tracks.count) obj")
                            .font(.caption.monospaced()).padding(4)
                            .background(.black.opacity(0.5)).foregroundStyle(.white)
                    }
            }
        }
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
            if newTracks != tracks { tracks = newTracks }
            if size != imageSize { imageSize = size }
            // Keep the selection fresh (latest box) and clear it once its track is gone.
            if let id = selectedTrack?.id {
                let current = newTracks.first { $0.id == id }
                if current != selectedTrack { selectedTrack = current }
            }
            count += 1
            if ContinuousClock.now - windowStart >= .seconds(1) {
                fps = count
                count = 0
                windowStart = .now
            }
        }
    }
}
