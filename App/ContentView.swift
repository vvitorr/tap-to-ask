import SwiftUI
import VACore

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var service = CameraService()
    @State private var access = CameraAccess.undetermined
    @State private var detections: [Detection] = []
    @State private var fps = 0
    private let detector = try? CoreMLDetector()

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
                    .overlay(alignment: .topLeading) {
                        Text("\(fps) fps · \(detections.count) obj")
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
        guard let detector else { return }
        var count = 0
        var windowStart = ContinuousClock.now
        for await frame in service.frames {
            // detect is nonisolated async, so inference runs off the main actor.
            if let result = try? await detector.detect(frame) { detections = result }
            count += 1
            if ContinuousClock.now - windowStart >= .seconds(1) {
                fps = count
                count = 0
                windowStart = .now
            }
        }
    }
}
