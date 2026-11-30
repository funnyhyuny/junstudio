/// Arpeggiator note order and timing (spec 5.2.1). Pure and allocation-free, so the synth's
/// render thread can call it.
public enum ArpMode: Int, Sendable, CaseIterable { case up, down, upDown }

/// Step length: 1/8, 1/16 or 1/8 triplet.
public enum ArpRate: Int, Sendable, CaseIterable {
    case eighth, sixteenth, eighthTriplet

    public var beats: Double {
        switch self {
        case .eighth: 0.5
        case .sixteenth: 0.25
        case .eighthTriplet: 1.0 / 3
        }
    }
}

public enum ArpPattern {
    /// Note to play at `step` (0 = first key press). `held` is sorted ascending.
    /// The run covers `octaves` octaves; up-down does not repeat the top and bottom notes.
    public static func note(step: Int, held: UnsafeBufferPointer<UInt8>, mode: ArpMode, octaves: Int) -> UInt8? {
        let count = held.count
        guard count > 0, step >= 0 else { return nil }
        let n = count * max(1, min(octaves, 3))
        let index: Int
        switch mode {
        case .up:
            index = step % n
        case .down:
            index = n - 1 - step % n
        case .upDown:
            if n == 1 {
                index = 0
            } else {
                let pos = step % (2 * n - 2)
                index = pos < n ? pos : 2 * n - 2 - pos
            }
        }
        let value = Int(held[index % count]) + 12 * (index / count)
        return UInt8(min(value, 127))
    }

    /// Step length in seconds. `halfTime` doubles it (HALF TIME button).
    public static func stepSeconds(tempo: Double, rate: ArpRate, halfTime: Bool) -> Double {
        60 / max(tempo, 20) * rate.beats * (halfTime ? 2 : 1)
    }
}
