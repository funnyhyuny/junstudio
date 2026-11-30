public struct RouteLayer: Equatable, Sendable {
    public var slot: Int
    public var keyRange: ClosedRange<UInt8>
    /// Layer transpose + OCTAVE button + global TRANSPOSE, summed by the caller.
    public var transpose: Int
    public init(slot: Int, keyRange: ClosedRange<UInt8>, transpose: Int) {
        self.slot = slot; self.keyRange = keyRange; self.transpose = transpose
    }
}

public enum RouteTarget: Equatable, Sendable {
    case layer(slot: Int, event: MIDIEvent)
    case drone(PitchClass)
    case control(ControlSource, value: UInt8)
}

/// Pure routing from keyboard events to layer slots, drone and controls (spec 5.1.2, 5.2).
public struct MIDIRouter: Sendable {
    public var layers: [RouteLayer] = []
    public var droneTrigger: ClosedRange<UInt8>?
    public var velocity = VelocityMap()
    public var boundSources: Set<ControlSource> = []
    private var tracker = HeldNoteTracker()
    private var seenSlots: Set<Int> = []

    public init() {}

    public var busySlots: Set<Int> { tracker.busySlots }

    public mutating func process(_ e: MIDIEvent) -> [RouteTarget] {
        switch e {
        case let .noteOn(ch, note, vel):
            if boundSources.contains(.note(channel: ch, number: note)) { return [.control(.note(channel: ch, number: note), value: vel)] }
            if let d = droneTrigger, d.contains(note) { return [.drone(PitchClass(note: note))] }
            let v = velocity.apply(vel)
            var outs: [(slot: Int, note: UInt8)] = []
            for l in layers where l.keyRange.contains(note) {
                let n = Int(note) + l.transpose
                guard (0...127).contains(n) else { continue }
                outs.append((l.slot, UInt8(n)))
            }
            tracker.record(input: note, outputs: outs)
            seenSlots.formUnion(outs.map(\.slot))
            return outs.map { .layer(slot: $0.slot, event: .noteOn(channel: ch, note: $0.note, velocity: v)) }

        case let .noteOff(ch, note):
            if boundSources.contains(.note(channel: ch, number: note)) { return [.control(.note(channel: ch, number: note), value: 0)] }
            return tracker.release(input: note).map { .layer(slot: $0.slot, event: .noteOff(channel: ch, note: $0.note)) }

        case let .cc(ch, num, value):
            if boundSources.contains(.cc(channel: ch, number: num)) { return [.control(.cc(channel: ch, number: num), value: value)] }
            let current = Set(layers.map(\.slot))
            var targets = current
            if num == 64 {
                if value >= 64 {
                    tracker.sustainedSlots.formUnion(current)
                } else {
                    targets.formUnion(tracker.sustainedSlots)
                    tracker.sustainedSlots = []
                }
            }
            seenSlots.formUnion(targets)
            return targets.sorted().map { .layer(slot: $0, event: e) }

        case .pitchBend:
            return layers.map { .layer(slot: $0.slot, event: e) }

        case .other:
            return []
        }
    }

    /// All Notes Off + sustain release on every slot that ever received an event.
    public mutating func panic() -> [RouteTarget] {
        let slots = seenSlots.union(layers.map(\.slot)).union(tracker.busySlots).sorted()
        tracker.clear()
        return slots.flatMap { s in
            [RouteTarget.layer(slot: s, event: .cc(channel: 0, number: 123, value: 0)),
             .layer(slot: s, event: .cc(channel: 0, number: 64, value: 0))]
        }
    }
}
