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
/// Anti-flicker: a new object shows only after `minHits` consecutive detections, a shown object keeps its
/// last box for up to `maxMisses` missed frames, and boxes are smoothed (`smoothing` 1 = raw, lower = steadier).
public final class Tracker {
    private struct Entry { var track: Track; var misses: Int; var hits: Int }
    private let iouThreshold: Float
    private let maxMisses: Int
    private let minHits: Int
    private let smoothing: CGFloat
    private var nextID = 1
    private var live: [Entry] = []

    public init(iouThreshold: Float = 0.3, maxMisses: Int = 6, minHits: Int = 2, smoothing: CGFloat = 0.5) {
        self.iouThreshold = iouThreshold
        self.maxMisses = maxMisses
        self.minHits = minHits
        self.smoothing = smoothing
    }

    /// Returns the confirmed tracks: seen this frame, or coasting on their last box after a missed frame.
    public func update(_ detections: [Detection]) -> [Track] {
        var pairs: [(iou: Float, t: Int, d: Int)] = []
        for (t, l) in live.enumerated() {
            for (d, det) in detections.enumerated() where det.label == l.track.label {
                let v = iou(l.track.box, det.box)
                if v >= iouThreshold { pairs.append((v, t, d)) }
            }
        }
        // Ties (duplicate detections) break by index, so ids never swap at random between equal matches.
        pairs.sort { $0.iou != $1.iou ? $0.iou > $1.iou : ($0.t, $0.d) < ($1.t, $1.d) }
        var matchedT = Set<Int>(), matchedD: [Int: Int] = [:]
        for p in pairs where !matchedT.contains(p.t) && matchedD[p.d] == nil {
            matchedT.insert(p.t)
            matchedD[p.d] = p.t
        }
        var next: [Entry] = []
        for (d, det) in detections.enumerated() {
            if let t = matchedD[d] {
                let old = live[t]
                let box = smooth(old.track.box, toward: det.box)
                next.append(Entry(track: Track(id: old.track.id, label: det.label, confidence: det.confidence, box: box),
                                  misses: 0, hits: old.hits + 1))
            } else {
                next.append(Entry(track: Track(id: nextID, label: det.label, confidence: det.confidence, box: det.box),
                                  misses: 0, hits: 1))
                nextID += 1
            }
        }
        // Unconfirmed noise is dropped at once; a confirmed track coasts up to `maxMisses` frames.
        for (t, l) in live.enumerated() where !matchedT.contains(t) && l.hits >= minHits && l.misses < maxMisses {
            next.append(Entry(track: l.track, misses: l.misses + 1, hits: l.hits))
        }
        live = next
        return next.filter { $0.hits >= minHits }.map(\.track)
    }

    private func smooth(_ old: CGRect, toward new: CGRect) -> CGRect {
        let a = smoothing
        return CGRect(x: old.minX + a * (new.minX - old.minX), y: old.minY + a * (new.minY - old.minY),
                      width: old.width + a * (new.width - old.width), height: old.height + a * (new.height - old.height))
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
