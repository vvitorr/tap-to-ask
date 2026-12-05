import SwiftUI
import VACore

/// Draws track boxes over an aspect-fill preview; a tap reports the tapped track (or nil for empty space).
struct DetectionOverlay: View {
    let tracks: [Track]
    let imageSize: CGSize
    let selectedID: Int?
    let selectedName: String? // the AI's name for the selected box; the YOLO label is not shown (often wrong)
    let onTap: (Track?) -> Void

    var body: some View {
        GeometryReader { geo in
            let mapper = CoordinateMapper(viewSize: geo.size, imageSize: imageSize)
            ZStack(alignment: .topLeading) {
                Color.clear.contentShape(Rectangle())
                ForEach(tracks) { t in
                    let r = mapper.viewRect(for: t.box)
                    let selected = t.id == selectedID
                    Rectangle()
                        .stroke(selected ? Color.yellow : Color.white.opacity(0.7), lineWidth: selected ? 4 : 2)
                        .frame(width: r.width, height: r.height)
                        .overlay(alignment: .topLeading) {
                            if selected, let name = selectedName { // only the tapped object, only once the AI named it
                                Text(name)
                                    .font(.caption.bold()).padding(3)
                                    .background(Color.yellow)
                                    .foregroundStyle(.black)
                                    .fixedSize()
                                    .offset(y: -22)
                            }
                        }
                        .offset(x: r.minX, y: r.minY)
                        .accessibilityElement()
                        .accessibilityLabel(selected ? (selectedName ?? "Objeto selecionado") : "Objeto detetado: \(t.label)")
                        .accessibilityHint("Toca duas vezes para analisar")
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { onTap(t) }
                }
            }
            .onTapGesture { p in
                onTap(track(at: mapper.normalizedPoint(for: p), in: tracks))
            }
        }
        .allowsHitTesting(true)
    }
}
