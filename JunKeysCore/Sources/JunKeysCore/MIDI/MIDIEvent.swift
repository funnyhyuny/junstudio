public enum MIDIEvent: Equatable, Sendable {
    case noteOn(channel: UInt8, note: UInt8, velocity: UInt8)
    case noteOff(channel: UInt8, note: UInt8)
    case cc(channel: UInt8, number: UInt8, value: UInt8)
    case pitchBend(channel: UInt8, value: UInt16)
    case other

    /// MIDI 1.0 bytes. A Note On with velocity 0 becomes `.noteOff`.
    public init(bytes: [UInt8]) {
        guard bytes.count >= 2 else { self = .other; return }
        let status = bytes[0] & 0xF0, ch = bytes[0] & 0x0F
        let d1 = bytes[1] & 0x7F, d2 = bytes.count > 2 ? bytes[2] & 0x7F : 0
        switch status {
        case 0x90 where bytes.count > 2: self = d2 == 0 ? .noteOff(channel: ch, note: d1) : .noteOn(channel: ch, note: d1, velocity: d2)
        case 0x80: self = .noteOff(channel: ch, note: d1)
        case 0xB0 where bytes.count > 2: self = .cc(channel: ch, number: d1, value: d2)
        case 0xE0 where bytes.count > 2: self = .pitchBend(channel: ch, value: UInt16(d2) << 7 | UInt16(d1))
        default: self = .other
        }
    }

    /// One 32-bit UMP word. Only message type 2 (MIDI 1.0 channel voice) is understood.
    public init(ump: UInt32) {
        guard ump >> 28 == 0x2 else { self = .other; return }
        self.init(bytes: [UInt8(ump >> 16 & 0xFF), UInt8(ump >> 8 & 0xFF), UInt8(ump & 0xFF)])
    }

    /// One event per UMP message. Multi-word messages (SysEx, MIDI 2.0, ...) are skipped whole,
    /// so their data words are never read as message heads.
    public static func events(ump words: some Collection<UInt32>) -> [MIDIEvent] {
        var out: [MIDIEvent] = []
        var i = words.startIndex
        while i != words.endIndex {
            let w = words[i]
            out.append(MIDIEvent(ump: w))
            let size = switch w >> 28 {
            case 0x3, 0x4, 0x8, 0x9, 0xA: 2
            case 0xB, 0xC: 3
            case 0x5, 0xD, 0xE, 0xF: 4
            default: 1
            }
            i = words.index(i, offsetBy: size, limitedBy: words.endIndex) ?? words.endIndex
        }
        return out
    }

    /// MIDI 1.0 bytes for sending to an Audio Unit. Empty for `.other`.
    public var bytes: [UInt8] {
        switch self {
        case let .noteOn(ch, n, v): [0x90 | ch, n, v]
        case let .noteOff(ch, n): [0x80 | ch, n, 0]
        case let .cc(ch, num, v): [0xB0 | ch, num, v]
        case let .pitchBend(ch, v): [0xE0 | ch, UInt8(v & 0x7F), UInt8(v >> 7 & 0x7F)]
        case .other: []
        }
    }
}

extension VelocityMap {
    /// Maps raw velocity through the calibrated input curve. Never returns 0
    /// (velocity 0 would mean Note Off).
    public func apply(_ v: UInt8) -> UInt8 {
        let lo = Int(lo), hi = Int(hi), x = Int(v)
        guard hi > lo else { return Swift.max(1, Swift.min(127, v)) }
        if x <= lo { return 1 }
        if x >= hi { return 127 }
        let y = 1 + Double(x - lo) * 126 / Double(hi - lo)
        return UInt8(Swift.max(1, Swift.min(127, y.rounded())))
    }
}
