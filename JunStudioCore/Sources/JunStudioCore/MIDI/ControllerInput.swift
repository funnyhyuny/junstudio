extension VelocityMap {
    /// Builds the app-wide input curve from 4 softest and 4 hardest hits (spec 5.2).
    /// Returns the default map when the range is too narrow to trust (< 20).
    public static func calibrate(soft: [UInt8], hard: [UInt8]) -> VelocityMap {
        guard !soft.isEmpty, !hard.isEmpty else { return VelocityMap() }
        func avg(_ a: [UInt8]) -> Int { Int((Double(a.reduce(0) { $0 + Int($1) }) / Double(a.count)).rounded()) }
        let lo = avg(soft), hi = avg(hard)
        guard hi - lo >= 20 else { return VelocityMap() }
        return VelocityMap(lo: UInt8(lo), hi: UInt8(hi))
    }
}

/// Decides absolute vs relative (endless encoder) knob from the first 6 values seen during MIDI Learn.
public struct LearnDetector: Sendable {
    private var values: [UInt8] = []
    public init() {}

    public mutating func feed(_ value: UInt8) -> KnobMode? {
        values.append(value)
        guard values.count >= 6 else { return nil }
        let distinct = Set(values)
        if distinct.count <= 3 {
            if distinct.allSatisfy({ (61...67).contains($0) }) { return .relativeOffset }
            if distinct.isSubset(of: [1, 2, 3, 125, 126, 127]) { return .relativeTwos }
        }
        return .absolute
    }
}

/// Encoder steps for one CC message. One step = 1/100 of the screen range.
public func relativeDelta(_ value: UInt8, mode: KnobMode) -> Int {
    switch mode {
    case .absolute: 0
    case .relativeOffset: Int(value) - 64
    case .relativeTwos: value < 64 ? Int(value) : Int(value) - 128
    }
}

/// Soft-takeover for absolute hardware knobs (spec 5.6.3 ②): ignore the knob
/// until it reaches or crosses the screen value.
public struct Pickup: Sendable {
    public private(set) var engaged = false
    public private(set) var lastHardware: Double?

    public init() {}

    public mutating func reset() { engaged = false; lastHardware = nil }

    public mutating func input(hardware: Double, screen: Double) -> Double? {
        defer { lastHardware = hardware }
        if engaged { return hardware }
        let crossed = lastHardware.map { ($0 - screen) * (hardware - screen) <= 0 } ?? false
        if abs(hardware - screen) <= 0.02 || crossed {
            engaged = true
            return hardware
        }
        return nil
    }
}
