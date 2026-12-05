import SwiftUI
import VACore

/// Bottom area: a hint or the answer card, then one question bar (text, read-text, hold-to-talk).
struct ChatPanel: View {
    @Environment(\.scenePhase) private var scenePhase
    let model: ChatModel
    let hasSelection: Bool
    let onClose: () -> Void
    @State private var draft = ""

    var body: some View {
        VStack(spacing: 10) {
            if let answer = model.messages.last(where: { !$0.isUser }), !answer.text.isEmpty || model.busy {
                HStack(alignment: .top) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 4) {
                            if let name = model.objectName { Text(name).font(.headline) }
                            Text(answer.text.isEmpty ? "A pensar…" : answer.text)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 140)
                    Button(action: onClose) {
                        Image(systemName: "xmark.circle.fill").font(.title2).foregroundStyle(.secondary)
                    }
                    .accessibilityLabel("Fechar")
                }
                .padding(12)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
            } else if !hasSelection {
                Text("Toca num objeto para o analisar")
                    .font(.callout.weight(.medium))
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(.regularMaterial, in: Capsule())
            }
            if let e = model.error {
                VStack(spacing: 6) {
                    Text(e).font(.footnote).multilineTextAlignment(.center)
                    Button("Tentar de novo") { model.retry() }.buttonStyle(.borderedProminent)
                }
                .padding(10)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
            if let n = model.notice {
                Text(n).font(.footnote).padding(8).background(.regularMaterial, in: Capsule())
            }
            HStack(spacing: 8) {
                TextField(hasSelection ? "Pergunta sobre este objeto…" : "Pergunta sobre a imagem…", text: $draft)
                    .textFieldStyle(.roundedBorder)
                    .submitLabel(.send)
                    .onSubmit { if model.send(draft) { draft = "" } }
                Button { model.readText() } label: {
                    Image(systemName: "text.viewfinder").font(.title2).frame(width: 40, height: 40)
                }
                .accessibilityLabel("Ler texto")
                PushToTalkButton(onStart: model.talkStart, onStop: model.talkRelease)
                    .scaleEffect(0.7).frame(width: 52, height: 52)
            }
            .padding(8)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        }
        .padding(10)
        .onDisappear { model.teardownVoice() }
        .onChange(of: scenePhase) { _, p in if p != .active { model.teardownVoice() } }
        .sheet(isPresented: .init(get: { model.needsConsent }, set: { model.needsConsent = $0 }), onDismiss: model.consentDismissed) {
            PrivacyConsent(onAccept: model.acceptConsent, onCancel: model.cancelConsent)
        }
    }
}
