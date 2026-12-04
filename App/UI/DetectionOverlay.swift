import SwiftUI
import VACore

/// Draws track boxes over an aspect-fill preview; a tap reports the tapped track (or nil for empty space).
struct DetectionOverlay: View {
    let tracks: [Track]
    let imageSize: CGSize
    let selectedID: Int?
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
                        .stroke(selected ? Color.yellow : Color.green, lineWidth: selected ? 4 : 2)
                        .frame(width: r.width, height: r.height)
                        .overlay(alignment: .topLeading) {
                            Text("\(t.label) \(Int((t.confidence * 100).rounded()))%")
                                .font(.caption2.bold()).padding(2)
                                .background(selected ? Color.yellow : Color.green)
                                .foregroundStyle(.black)
                                .fixedSize()
                                .offset(y: -18)
                        }
                        .offset(x: r.minX, y: r.minY)
                }
            }
            .onTapGesture { p in
                onTap(track(at: mapper.normalizedPoint(for: p), in: tracks))
            }
        }
        .allowsHitTesting(true)
    }
}
