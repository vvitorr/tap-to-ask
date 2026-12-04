import SwiftUI

/// Hold to talk: `onStart` when the press begins, `onStop` when it ends for any reason (release, system
/// cancellation such as an alert or call, view disappearing). Both are driven from the gesture state, which
/// SwiftUI resets on cancellation. VoiceOver: double-tap toggles talking (the hold gesture is not usable).
struct PushToTalkButton: View {
    let onStart: () -> Void
    let onStop: () -> Void
    @GestureState private var pressed = false
    @State private var voiceOverTalking = false

    var body: some View {
        Image(systemName: pressed || voiceOverTalking ? "mic.fill" : "mic")
            .font(.title)
            .foregroundStyle(.white)
            .frame(width: 72, height: 72)
            .background(Circle().fill(pressed || voiceOverTalking ? Color.red : Color.accentColor))
            .scaleEffect(pressed ? 1.1 : 1)
            .gesture(DragGesture(minimumDistance: 0).updating($pressed) { _, state, _ in state = true })
            .onChange(of: pressed) { old, new in
                guard old != new else { return }
                UIImpactFeedbackGenerator(style: new ? .medium : .light).impactOccurred()
                new ? onStart() : onStop()
            }
            .onDisappear {
                if pressed || voiceOverTalking { voiceOverTalking = false; onStop() }
            }
            .accessibilityLabel("Falar")
            .accessibilityHint("Mantém premido para fazer uma pergunta por voz. Com o VoiceOver, toca duas vezes para começar e outra vez para parar.")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction {
                voiceOverTalking.toggle()
                voiceOverTalking ? onStart() : onStop()
            }
    }
}
