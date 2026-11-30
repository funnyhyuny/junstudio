public enum BusGroup: Sendable, Hashable { case keys, pads, synth }

public enum SoundCategory: String, CaseIterable, Codable, Sendable, Hashable {
    case piano, ep, organ, strings, pad, arp
    case synthLead = "synth-lead"
    case synthBass = "synth-bass"
    case drone

    /// Spec 5.6.3 ③ button defaults per sound type.
    public var defaultButtons: [String] {
        switch self {
        case .piano: ["OCTAVE", "BRIGHT", "SOFT"]
        case .ep: ["TREMOLO", "DRIVE", "OCTAVE"]
        case .organ: ["LESLIE FAST", "DRIVE", "PERC"]
        case .pad, .drone: ["MOD", "AIR", "LOW CUT"]
        case .strings: ["OCTAVE", "AIR", "LOW CUT"]
        case .arp: ["HALF TIME", "DELAY", "LOW CUT"]
        case .synthLead: ["OCTAVE", "GLIDE", "DELAY"]
        case .synthBass: ["OCTAVE", "DRIVE", "MONO"]
        }
    }

    public var bus: BusGroup {
        switch self {
        case .piano, .ep, .organ: .keys
        case .pad, .strings, .arp, .drone: .pads
        case .synthLead, .synthBass: .synth
        }
    }
}
