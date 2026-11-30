public enum KnobMode: String, Codable, Sendable { case absolute, relativeOffset, relativeTwos }

public enum ControlSource: Codable, Hashable, Sendable {
    case cc(channel: UInt8, number: UInt8)
    case note(channel: UInt8, number: UInt8)
}

public enum ControlTarget: Codable, Hashable, Sendable {
    case macro(Int)
    case firstPadFader, droneVolume, masterVolume
    case nextPart, prevPart, nextSong, prevSong
}

public struct ControlBinding: Codable, Hashable, Sendable {
    public var source: ControlSource
    public var target: ControlTarget
    public var mode: KnobMode
    public init(source: ControlSource, target: ControlTarget, mode: KnobMode) {
        self.source = source; self.target = target; self.mode = mode
    }
}

public struct VelocityMap: Codable, Equatable, Sendable {
    public var lo: UInt8 = 1
    public var hi: UInt8 = 127
    public init(lo: UInt8 = 1, hi: UInt8 = 127) { self.lo = lo; self.hi = hi }
}

public struct AppSettings: Codable, Equatable, Sendable {
    public var keyboardKeys = 61
    /// MIDI notes that trigger the drone (C1~B1 in C3=60 naming). nil = off.
    public var droneTrigger: ClosedRange<UInt8>? = 36...47
    public var bandLowCutHz = 120.0
    public var bufferFrames = 128
    public var sampleRate = 48000.0
    public var outputDeviceUID: String?
    public var bindings: [ControlBinding] = []
    public var velocity = VelocityMap()
    public init() {}
}
