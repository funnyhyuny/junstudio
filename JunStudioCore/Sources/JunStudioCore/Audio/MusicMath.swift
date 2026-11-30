import Foundation

/// Key the band actually hears: song drone key (or song key) moved by TRANSPOSE (spec 5.4).
public func soundingKey(song: Song, transpose: Int) -> PitchClass {
    (song.droneKey ?? song.key).transposed(transpose)
}

/// DRONE TOOLS INTERVALS knob in three steps (spec 5.6.3 ⑥).
public enum Intervals: Sendable, Equatable {
    case root, fifth, fifthOctave
    public init(knob: Double) {
        self = knob < 1.0 / 3 ? .root : knob < 2.0 / 3 ? .fifth : .fifthOctave
    }
}

public struct DroneVoice: Equatable, Sendable {
    public var file: PitchClass
    public var cents: Float
    public init(file: PitchClass, cents: Float) { self.file = file; self.cents = cents }
}

/// Which drone files to play. The fifth reuses the existing key file a fifth up; the octave is pitched by 1200 cents.
public func droneVoices(key: PitchClass, intervals: Intervals) -> [DroneVoice] {
    var v = [DroneVoice(file: key, cents: 0)]
    if intervals != .root { v.append(.init(file: key.transposed(7), cents: 0)) }
    if intervals == .fifthOctave { v.append(.init(file: key, cents: 1200)) }
    return v
}

public enum DelayNote: Sendable { case quarter, dottedEighth }

public func delaySeconds(tempo: Double, _ n: DelayNote) -> Double {
    let quarter = 60 / tempo
    return n == .quarter ? quarter : quarter * 0.75
}

public func outputLatencyMs(bufferFrames: Int, deviceLatency: Int, safetyOffset: Int, streamLatency: Int, sampleRate: Double) -> Double {
    Double(bufferFrames + deviceLatency + safetyOffset + streamLatency) / sampleRate * 1000
}

/// Fraction of one buffer period spent rendering (0 = idle, 1 = whole period).
public func dspLoad(elapsedNanos: UInt64, frames: Int, sampleRate: Double) -> Double {
    Double(elapsedNanos) / (Double(frames) / sampleRate * 1e9)
}

public func dbToGain(_ db: Double) -> Float { Float(pow(10, db / 20)) }

public func gainToDb(_ g: Float) -> Float { g <= 0 ? -160 : 20 * log10(g) }

/// General MIDI program for the macOS built-in sound bank emergency sound (spec 5.1.4).
public func fallbackProgram(for c: SoundCategory) -> UInt8 {
    switch c {
    case .piano: 0
    case .ep: 4
    case .organ: 16
    case .strings: 48
    case .pad, .arp, .synthLead, .synthBass, .drone: 89
    }
}

public enum StatusLevel: Sendable { case ok, warn, danger }

/// CPU indicator colour: 70 % warn, 85 % danger (spec 5.6.3 ①).
public func cpuColor(_ load: Double) -> StatusLevel {
    load >= 0.85 ? .danger : load >= 0.70 ? .warn : .ok
}
