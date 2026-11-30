public enum PitchClass: Int, CaseIterable, Sendable, Hashable {
    case c, cSharp, d, dSharp, e, f, fSharp, g, gSharp, a, aSharp, b

    public static let names = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]

    public var name: String { Self.names[rawValue] }

    public func transposed(_ semitones: Int) -> PitchClass {
        PitchClass(rawValue: ((rawValue + semitones) % 12 + 12) % 12)!
    }

    public init?(name: String) {
        guard let i = Self.names.firstIndex(of: name) else { return nil }
        self = PitchClass(rawValue: i)!
    }

    /// Pitch class of a MIDI note number.
    public init(note: UInt8) { self = PitchClass(rawValue: Int(note) % 12)! }
}

extension PitchClass: Codable {
    public init(from decoder: Decoder) throws {
        let s = try decoder.singleValueContainer().decode(String.self)
        guard let p = PitchClass(name: s) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "bad pitch class \(s)"))
        }
        self = p
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(name)
    }
}
