import SwiftUI

/// Hold to talk: `onStart` on press, `onStop` on release (or if the gesture is cancelled).
struct PushToTalkButton: View {
    let onStart: () -> Void
    let onStop: () -> Void
    @GestureState private var pressed = false

    var body: some View {
        Image(systemName: pressed ? "mic.fill" : "mic")
            .font(.title)
            .foregroundStyle(.white)
            .frame(width: 72, height: 72)
            .background(Circle().fill(pressed ? Color.red : Color.accentColor))
            .scaleEffect(pressed ? 1.1 : 1)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($pressed) { _, state, _ in
                        if !state { // first change of the gesture = press
                            state = true
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            onStart()
                        }
                    }
                    .onEnded { _ in
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        onStop()
                    }
            )
            .accessibilityLabel("Falar")
            .accessibilityHint("Mantém premido para fazer uma pergunta por voz. Larga para enviar.")
            .accessibilityAddTraits(.isButton)
    }
}
