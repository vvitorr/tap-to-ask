import SwiftUI
import VACore

struct SettingsView: View {
    private let settings = AppSettings()
    @State private var text = AppSettings().backendURL.absoluteString
    @State private var language = AppSettings().speechLanguage
    @State private var status: Status = .idle

    private enum Status: Equatable { case idle, testing, ok, failed(String) }

    var body: some View {
        Form {
            Section {
                TextField("http://192.168.1.10:8000", text: $text)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .onChange(of: text) { _, new in
                        status = .idle
                        if let url = AppSettings.normalize(new) { settings.backendURL = url }
                    }
                if AppSettings.normalize(text) == nil {
                    Text("Endereço inválido. Exemplo: 192.168.1.10:8000").foregroundStyle(.red)
                }
                Button("Testar ligação") { Task { await test() } }
                    .disabled(AppSettings.normalize(text) == nil || status == .testing)
                switch status {
                case .idle: EmptyView()
                case .testing: ProgressView()
                case .ok: Label("Ligado ao servidor", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                case .failed(let m): Text(m).foregroundStyle(.red)
                }
            } header: {
                Text("Servidor no teu Mac")
            } footer: {
                Text("O Mac tem de estar na mesma rede Wi-Fi e com o servidor a correr. \"localhost\" não funciona no iPhone: usa o endereço IP do Mac.")
            }
            Section("Idioma da voz") {
                Picker("Idioma", selection: $language) {
                    Text("Português").tag("pt-PT")
                    Text("English").tag("en-US")
                }
                .pickerStyle(.segmented)
                .onChange(of: language) { _, l in settings.speechLanguage = l }
            }
        }
    }

    private func test() async {
        guard let base = AppSettings.normalize(text) else { return }
        status = .testing
        var req = URLRequest(url: base.appendingPathComponent("health"))
        req.timeoutInterval = 5
        do {
            let (_, resp) = try await URLSession.shared.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            status = (200..<300).contains(code) ? .ok : .failed("O servidor respondeu com o erro \(code). Confirma o endereço e a porta.")
        } catch {
            status = .failed(ChatModel.connectionHint(for: error, url: base))
        }
    }
}
