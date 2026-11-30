import Foundation

public enum StressItem: Equatable, Sendable {
    case midi(MIDIEvent)
    case navigate(NavCommand)
}

/// Deterministic 2-hour practice performance for the stress test (spec 5.7.3):
/// I–V–vi–IV four-note chords with sustain, a quarter-note melody, and NEXT every `barsPerPart` bars.
/// Notes stay above the drone trigger octave (36...47).
public struct StressScript: Sendable {
    public var tempo: Double
    public var barsPerPart: Int

    public init(tempo: Double = 72, barsPerPart: Int = 16) {
        self.tempo = tempo
        self.barsPerPart = barsPerPart
    }

    static let chords: [[UInt8]] = [[48, 60, 64, 67], [55, 59, 62, 67], [57, 60, 64, 69], [53, 60, 65, 69]]
    static let melody: [UInt8] = [72, 74, 76, 79]

    var beat: Double { 60 / tempo }
    var bar: Double { 4 * beat }

    /// Events with `from <= time < to`, in time order.
    public func events(from: TimeInterval, to: TimeInterval) -> [(time: TimeInterval, item: StressItem)] {
        guard to > from else { return [] }
        var out: [(time: TimeInterval, item: StressItem)] = []
        let firstBar = max(0, Int((from / bar).rounded(.down)) - 1)
        let lastBar = Int((to / bar).rounded(.up))
        for b in firstBar...lastBar {
            let t0 = Double(b) * bar
            if b > 0, b % barsPerPart == 0 { out.append((t0, .navigate(.nextPart))) }
            out.append((t0, .midi(.cc(channel: 0, number: 64, value: 127))))
            for n in Self.chords[b % 4] { out.append((t0, .midi(.noteOn(channel: 0, note: n, velocity: 80)))) }
            for k in 0..<4 {
                let n = Self.melody[(b + k) % 4]
                out.append((t0 + Double(k) * beat, .midi(.noteOn(channel: 0, note: n, velocity: 96))))
                out.append((t0 + (Double(k) + 0.9) * beat, .midi(.noteOff(channel: 0, note: n))))
            }
            for n in Self.chords[b % 4] { out.append((t0 + bar - 0.05, .midi(.noteOff(channel: 0, note: n)))) }
            out.append((t0 + bar - 0.02, .midi(.cc(channel: 0, number: 64, value: 0))))
        }
        return out.enumerated()
            .filter { $0.element.time >= from && $0.element.time < to }
            .sorted { ($0.element.time, $0.offset) < ($1.element.time, $1.offset) }
            .map(\.element)
    }
}
