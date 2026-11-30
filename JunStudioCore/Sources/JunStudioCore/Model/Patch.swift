import Foundation

public enum ModelError: Error, Equatable {
    case badFourCC(String)
    case invalidPatch(String)
}

public func fourCC(_ s: String) throws -> UInt32 {
    let bytes = Array(s.utf8)
    guard bytes.count == 4 else { throw ModelError.badFourCC(s) }
    return bytes.reduce(0) { $0 << 8 | UInt32($1) }
}

public struct AUComponentID: Codable, Hashable, Sendable {
    public var type: String
    public var subtype: String
    public var manufacturer: String
    public init(type: String, subtype: String, manufacturer: String) {
        self.type = type; self.subtype = subtype; self.manufacturer = manufacturer
    }
}

public struct ButtonParam: Codable, Equatable, Sendable {
    public var parameter: UInt64
    public var off: Float
    public var on: Float
    public init(parameter: UInt64, off: Float, on: Float) {
        self.parameter = parameter; self.off = off; self.on = on
    }
}

public struct LayerSpec: Codable, Equatable, Sendable {
    public var component: AUComponentID
    public var state: Data?
    public var keyRange: ClosedRange<UInt8>
    public var transpose: Int
    public var volumeDb: Double
    public var reverbSend: Double
    public var delaySend: Double
    public var buttons: [String]
    public var buttonParams: [Int: ButtonParam]
    public var category: SoundCategory?
    /// Sound name shown on this layer's strip (layered patches); nil shows the patch name.
    public var name: String?

    public init(component: AUComponentID, state: Data? = nil, keyRange: ClosedRange<UInt8> = 0...127,
                transpose: Int = 0, volumeDb: Double = 0, reverbSend: Double = 0, delaySend: Double = 0,
                buttons: [String], buttonParams: [Int: ButtonParam] = [:], category: SoundCategory? = nil, name: String? = nil) {
        self.component = component; self.state = state; self.keyRange = keyRange; self.transpose = transpose
        self.volumeDb = volumeDb; self.reverbSend = reverbSend; self.delaySend = delaySend
        self.buttons = buttons; self.buttonParams = buttonParams; self.category = category; self.name = name
    }

    enum CodingKeys: String, CodingKey {
        case component, state, keyRange, transpose, volumeDb, reverbSend, delaySend, buttons, buttonParams, category, name
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        component = try c.decode(AUComponentID.self, forKey: .component)
        state = try c.decodeIfPresent(Data.self, forKey: .state)
        let r = try c.decodeIfPresent([UInt8].self, forKey: .keyRange) ?? [0, 127]
        guard r.count == 2, r[0] <= r[1] else {
            throw DecodingError.dataCorruptedError(forKey: .keyRange, in: c, debugDescription: "keyRange must be [lo, hi]")
        }
        keyRange = r[0]...r[1]
        transpose = try c.decodeIfPresent(Int.self, forKey: .transpose) ?? 0
        volumeDb = try c.decodeIfPresent(Double.self, forKey: .volumeDb) ?? 0
        reverbSend = try c.decodeIfPresent(Double.self, forKey: .reverbSend) ?? 0
        delaySend = try c.decodeIfPresent(Double.self, forKey: .delaySend) ?? 0
        buttons = try c.decode([String].self, forKey: .buttons)
        buttonParams = try c.decodeIfPresent([Int: ButtonParam].self, forKey: .buttonParams) ?? [:]
        category = try c.decodeIfPresent(SoundCategory.self, forKey: .category)
        name = try c.decodeIfPresent(String.self, forKey: .name)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(component, forKey: .component)
        try c.encodeIfPresent(state, forKey: .state)
        try c.encode([keyRange.lowerBound, keyRange.upperBound], forKey: .keyRange)
        try c.encode(transpose, forKey: .transpose)
        try c.encode(volumeDb, forKey: .volumeDb)
        try c.encode(reverbSend, forKey: .reverbSend)
        try c.encode(delaySend, forKey: .delaySend)
        try c.encode(buttons, forKey: .buttons)
        if !buttonParams.isEmpty { try c.encode(buttonParams, forKey: .buttonParams) }
        try c.encodeIfPresent(category, forKey: .category)
        try c.encodeIfPresent(name, forKey: .name)
    }
}

public struct MacroBinding: Codable, Equatable, Sendable {
    public var knob: Int
    public var layer: Int
    public var parameter: UInt64
    public var min: Float
    public var max: Float
    public init(knob: Int, layer: Int, parameter: UInt64, min: Float, max: Float) {
        self.knob = knob; self.layer = layer; self.parameter = parameter; self.min = min; self.max = max
    }
}

public struct Patch: Codable, Equatable, Sendable, Identifiable {
    public var name: String
    public var category: SoundCategory
    public var layers: [LayerSpec]
    public var macros: [MacroBinding]
    public var knobDefaults: [Int: Double]
    public var lowCutHz: Double?

    public var id: String { name }

    public init(name: String, category: SoundCategory, layers: [LayerSpec], macros: [MacroBinding] = [],
                knobDefaults: [Int: Double] = [:], lowCutHz: Double? = nil) {
        self.name = name; self.category = category; self.layers = layers
        self.macros = macros; self.knobDefaults = knobDefaults; self.lowCutHz = lowCutHz
    }

    enum CodingKeys: String, CodingKey { case name, category, layers, macros, knobDefaults, lowCutHz }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        category = try c.decode(SoundCategory.self, forKey: .category)
        layers = try c.decode([LayerSpec].self, forKey: .layers)
        macros = try c.decodeIfPresent([MacroBinding].self, forKey: .macros) ?? []
        knobDefaults = try c.decodeIfPresent([Int: Double].self, forKey: .knobDefaults) ?? [:]
        lowCutHz = try c.decodeIfPresent(Double.self, forKey: .lowCutHz)
    }

    /// Default screen value (0...1) for knob 1...8.
    public func knobDefault(_ knob: Int) -> Double { knobDefaults[knob] ?? 0.5 }

    /// Category used for colour and bus routing of one layer.
    public func category(ofLayer i: Int) -> SoundCategory { layers[i].category ?? category }

    public func validate() throws {
        func fail(_ m: String) -> ModelError { .invalidPatch("\(name): \(m)") }
        guard (1...6).contains(layers.count) else { throw fail("layers must be 1...6, got \(layers.count)") }
        for (i, l) in layers.enumerated() where l.buttons.count != 3 {
            throw fail("layer \(i) needs 3 buttons")
        }
        for m in macros {
            guard (1...8).contains(m.knob) else { throw fail("macro knob \(m.knob) not in 1...8") }
            guard m.layer >= 0, m.layer < layers.count else { throw fail("macro layer \(m.layer) out of range") }
        }
        for (k, v) in knobDefaults {
            guard (1...8).contains(k), (0...1).contains(v) else { throw fail("knobDefaults \(k)=\(v) invalid") }
        }
    }
}
