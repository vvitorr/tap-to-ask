import CoreGraphics

public struct Track: Equatable, Sendable, Identifiable {
    public let id: Int
    public let label: String
    public let confidence: Float
    /// Normalized 0-1, origin top-left; the latest detection box.
    public let box: CGRect

    public init(id: Int, label: String, confidence: Float, box: CGRect) {
        self.id = id
        self.label = label
        self.confidence = confidence
        self.box = box
    }
}

/// Greedy IoU tracker, same label only. Not thread-safe: use from one task.
public final class Tracker {
    private let iouThreshold: Float
    private let maxMisses: Int
    private var nextID = 1
    private var live: [(track: Track, misses: Int)] = []

    public init(iouThreshold: Float = 0.3, maxMisses: Int = 5) {
        self.iouThreshold = iouThreshold
        self.maxMisses = maxMisses
    }

    /// Returns only the tracks seen in this frame. Unmatched ones survive up to `maxMisses` frames.
    public func update(_ detections: [Detection]) -> [Track] {
        var pairs: [(iou: Float, t: Int, d: Int)] = []
        for (t, l) in live.enumerated() {
            for (d, det) in detections.enumerated() where det.label == l.track.label {
                let v = iou(l.track.box, det.box)
                if v >= iouThreshold { pairs.append((v, t, d)) }
            }
        }
        pairs.sort { $0.iou > $1.iou }
        var matchedT = Set<Int>(), matchedD: [Int: Int] = [:]
        for p in pairs where !matchedT.contains(p.t) && matchedD[p.d] == nil {
            matchedT.insert(p.t)
            matchedD[p.d] = p.t
        }
        var seen: [Track] = []
        var next: [(track: Track, misses: Int)] = []
        for (d, det) in detections.enumerated() {
            let id: Int
            if let t = matchedD[d] { id = live[t].track.id } else { id = nextID; nextID += 1 }
            let track = Track(id: id, label: det.label, confidence: det.confidence, box: det.box)
            seen.append(track)
            next.append((track, 0))
        }
        for (t, l) in live.enumerated() where !matchedT.contains(t) && l.misses < maxMisses {
            next.append((l.track, l.misses + 1))
        }
        live = next
        return seen
    }
}

private func iou(_ a: CGRect, _ b: CGRect) -> Float {
    let i = a.intersection(b)
    guard !i.isNull else { return 0 }
    let inter = i.width * i.height
    let union = a.width * a.height + b.width * b.height - inter
    return union > 0 ? Float(inter / union) : 0
}

/// Point and boxes are normalized. Overlaps resolve to the smallest box.
public func track(at point: CGPoint, in tracks: [Track]) -> Track? {
    tracks.filter { $0.box.contains(point) }.min { $0.box.width * $0.box.height < $1.box.width * $1.box.height }
}
