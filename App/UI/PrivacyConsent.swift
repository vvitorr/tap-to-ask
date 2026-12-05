import SwiftUI
import VACore

/// Shown before the first send. Nothing leaves the phone unless `onAccept` ran (`ConsentStore.grant()`).
struct PrivacyConsent: View {
    let onAccept: () -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Privacidade").font(.title2).bold()
            Text("Quando fazes uma pergunta, a imagem do objeto (e, se for preciso, da cena) sai do telemóvel: vai para o servidor no teu Mac e daí para um fornecedor de IA (Gemini ou Groq).")
            Text("Nos planos gratuitos, os fornecedores podem usar os pedidos para melhorar os seus produtos.")
            Text("O texto da resposta também é enviado ao Google (Gemini) para gerar a voz natural. Se isso falhar, a voz do iPhone lê a resposta.")
            Text("A imagem só é enviada quando pedes, nunca em vídeo contínuo.")
            Spacer()
            Button("Aceitar", action: onAccept).buttonStyle(.borderedProminent).frame(maxWidth: .infinity)
            Button("Cancelar", role: .cancel, action: onCancel).frame(maxWidth: .infinity)
        }
        .padding()
    }
}
