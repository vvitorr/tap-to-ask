import SwiftUI
import VACore

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var service = CameraService()
    @State private var access = CameraAccess.undetermined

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
            }
        }
        // Re-check on every foreground: covers granting/revoking in Settings.
        .task(id: scenePhase) { if scenePhase == .active { access = await service.start() } }
    }
}
