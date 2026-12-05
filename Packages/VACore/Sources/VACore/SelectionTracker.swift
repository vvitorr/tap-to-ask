/// Keeps the selected track id through short detection gaps; clears it after `grace` consecutive absent frames.
public struct SelectionTracker: Sendable {
    public private(set) var selectedID: Int?
    public var grace: Int
    private var absent = 0

    public init(grace: Int = 5) { self.grace = grace }

    /// A tap: a track selects it, nil clears immediately.
    public mutating func select(_ track: Track?) {
        selectedID = track?.id
        absent = 0
    }

    /// Call once per frame (a failed detect is a frame with no tracks). Returns the selected track, nil when none or absent.
    @discardableResult
    public mutating func update(tracks: [Track]) -> Track? {
        guard let id = selectedID else { return nil }
        if let t = tracks.first(where: { $0.id == id }) {
            absent = 0
            return t
        }
        absent += 1
        if absent >= grace { selectedID = nil; absent = 0 }
        return nil
    }
}
