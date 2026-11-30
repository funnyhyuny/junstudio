/// Remembers which slot and which (transposed) note each held input note went to,
/// so Note Off always reaches the original destination (spec 5.1.2).
public struct HeldNoteTracker: Sendable {
    private var held: [UInt8: [(slot: Int, note: UInt8)]] = [:]
    public internal(set) var sustainedSlots: Set<Int> = []

    public init() {}

    public mutating func record(input: UInt8, outputs: [(slot: Int, note: UInt8)]) {
        guard !outputs.isEmpty else { return }
        held[input, default: []] += outputs
    }

    public mutating func release(input: UInt8) -> [(slot: Int, note: UInt8)] {
        held.removeValue(forKey: input) ?? []
    }

    public mutating func clear() { held = [:]; sustainedSlots = [] }

    /// Slots with held notes or sustain held down.
    public var busySlots: Set<Int> {
        Set(held.values.flatMap { $0.map(\.slot) }).union(sustainedSlots)
    }
}
