public struct PartOverrides: Codable, Equatable, Sendable {
    public var knobs: [Int: Double]
    public var layerVolumeDb: [Int: Double]
    public var buttons: [Int: [Bool]]
    public init(knobs: [Int: Double] = [:], layerVolumeDb: [Int: Double] = [:], buttons: [Int: [Bool]] = [:]) {
        self.knobs = knobs; self.layerVolumeDb = layerVolumeDb; self.buttons = buttons
    }
    enum CodingKeys: String, CodingKey { case knobs, layerVolumeDb, buttons }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        knobs = try c.decodeIfPresent([Int: Double].self, forKey: .knobs) ?? [:]
        layerVolumeDb = try c.decodeIfPresent([Int: Double].self, forKey: .layerVolumeDb) ?? [:]
        // Always 3 buttons per layer, even in hand-edited files.
        buttons = (try c.decodeIfPresent([Int: [Bool]].self, forKey: .buttons) ?? [:])
            .mapValues { Array(($0 + [false, false, false]).prefix(3)) }
    }
}

public struct Part: Codable, Equatable, Sendable {
    public var name: String
    public var patch: String
    public var overrides: PartOverrides
    public init(name: String, patch: String, overrides: PartOverrides = .init()) {
        self.name = name; self.patch = patch; self.overrides = overrides
    }
}

public struct Song: Codable, Equatable, Sendable {
    public var title: String
    public var key: PitchClass
    public var tempo: Double
    public var droneKey: PitchClass?
    public var parts: [Part]
    public init(title: String, key: PitchClass, tempo: Double, droneKey: PitchClass? = nil, parts: [Part]) {
        self.title = title; self.key = key; self.tempo = tempo; self.droneKey = droneKey; self.parts = parts
    }
}

public struct SetList: Codable, Equatable, Sendable {
    public var name: String
    public var songs: [Song]
    public init(name: String, songs: [Song]) { self.name = name; self.songs = songs }
}

public struct SetCursor: Codable, Hashable, Sendable {
    public var song: Int
    public var part: Int
    public init(song: Int, part: Int) { self.song = song; self.part = part }
}
