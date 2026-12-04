/// Per-operation token: a new `next()` (or `invalidate()`) makes every earlier holder stale.
/// Async work checks `isCurrent` after each await, before touching shared state. Use from one actor.
public struct GenerationGate: Sendable {
    private var value = 0
    public init() {}
    public mutating func next() -> Int { value += 1; return value }
    public mutating func invalidate() { value += 1 }
    public func isCurrent(_ token: Int) -> Bool { token == value }
}
