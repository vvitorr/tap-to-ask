import SwiftUI
import VACore

struct SettingsView: View {
    private let settings = AppSettings()
    @State private var text = AppSettings().backendURL.absoluteString

    var body: some View {
        Form {
            Section("Servidor") {
                TextField("http://192.168.1.10:8000", text: $text)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .onChange(of: text) { _, new in
                        if let url = AppSettings.validate(new) { settings.backendURL = url }
                    }
                if AppSettings.validate(text) == nil {
                    Text("URL inválido. Usa http:// ou https://.").foregroundStyle(.red)
                }
            }
        }
    }
}
