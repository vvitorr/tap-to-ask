import SwiftUI
import VACore

struct ChatPanel: View {
    @Environment(\.scenePhase) private var scenePhase
    let model: ChatModel
    @State private var draft = ""
    @State private var language = AppSettings().speechLanguage

    var body: some View {
        VStack(spacing: 8) {
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(model.messages) { m in
                        Text(m.text.isEmpty && !m.isUser ? "…" : m.text)
                            .padding(8)
                            .background(m.isUser ? Color.blue.opacity(0.7) : Color.gray.opacity(0.6), in: RoundedRectangle(cornerRadius: 8))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, alignment: m.isUser ? .trailing : .leading)
                    }
                }
            }
            .frame(maxHeight: 160)
            if let e = model.error {
                HStack {
                    Text(e).font(.footnote).foregroundStyle(.white)
                    Button("Tentar de novo") { model.retry() }.buttonStyle(.borderedProminent).tint(.red)
                }
            }
            if let n = model.notice { Text(n).font(.footnote).foregroundStyle(.white) }
            HStack {
                TextField("Pergunta…", text: $draft).textFieldStyle(.roundedBorder)
                    .submitLabel(.send)
                    .onSubmit { if model.send(draft) { draft = "" } }
                PushToTalkButton(onStart: model.talkStart, onStop: model.talkRelease)
                    .scaleEffect(0.7).frame(width: 52, height: 52)
            }
            HStack {
                Button("Ler texto") { model.readText() }
                Picker("Idioma", selection: $language) { Text("PT").tag("pt-PT"); Text("EN").tag("en-US") }
                    .pickerStyle(.segmented).frame(width: 90)
                    .onChange(of: language) { _, l in AppSettings().speechLanguage = l }
                Button("Nova conversa") { model.newConversation() }
                if model.busy { ProgressView() }
            }
            .buttonStyle(.bordered)
        }
        .padding(10)
        .background(.black.opacity(0.5))
        .onDisappear { model.teardownVoice() }
        .onChange(of: scenePhase) { _, p in if p != .active { model.teardownVoice() } }
        .sheet(isPresented: .init(get: { model.needsConsent }, set: { model.needsConsent = $0 }), onDismiss: model.consentDismissed) {
            PrivacyConsent(onAccept: model.acceptConsent, onCancel: model.cancelConsent)
        }
    }
}
