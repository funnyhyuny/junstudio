import Foundation

/// Patch browser search and patch designer assembly (spec 5.6.7). Pure functions; the UI calls them.
public enum PatchCatalog {
    /// Patches in `category` (nil = all) whose name or category contains every word of `query`, by name.
    public static func filter(_ patches: [Patch], category: SoundCategory?, query: String) -> [Patch] {
        let words = query.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
        return patches
            .filter { p in
                guard category == nil || p.category == category || p.layers.indices.contains(where: { p.category(ofLayer: $0) == category })
                else { return false }
                let hay = (p.name + " " + p.category.rawValue + " " + p.category.koName).lowercased()
                return words.allSatisfy { hay.contains($0) }
            }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// One row of the patch designer: a layer taken from an existing patch, with its own range and mix.
    public struct DraftLayer: Equatable, Sendable {
        public var source: Patch
        public var sourceLayer: Int
        public var keyRange: ClosedRange<UInt8>
        public var transpose: Int
        public var volumeDb: Double
        public var reverbSend: Double
        public var delaySend: Double

        public init(source: Patch, sourceLayer: Int = 0) {
            let l = source.layers[sourceLayer]
            self.source = source; self.sourceLayer = sourceLayer
            keyRange = l.keyRange; transpose = l.transpose; volumeDb = l.volumeDb
            reverbSend = l.reverbSend; delaySend = l.delaySend
        }
    }

    public enum DraftError: Error, Equatable { case emptyName, noLayers, tooManyLayers }

    /// Builds a patch from designer rows. Each row keeps its source sound, buttons and button actions;
    /// macros of the source layer follow it to its new position. Knob defaults come from the first row.
    public static func build(name: String, layers rows: [DraftLayer]) throws -> Patch {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw DraftError.emptyName }
        guard !rows.isEmpty else { throw DraftError.noLayers }
        guard rows.count <= 6 else { throw DraftError.tooManyLayers }
        var layers: [LayerSpec] = []
        var macros: [MacroBinding] = []
        for (i, row) in rows.enumerated() {
            var l = row.source.layers[row.sourceLayer]
            l.keyRange = row.keyRange
            l.transpose = row.transpose
            l.volumeDb = row.volumeDb
            l.reverbSend = row.reverbSend
            l.delaySend = row.delaySend
            l.category = row.source.category(ofLayer: row.sourceLayer)
            layers.append(l)
            for m in row.source.macros where m.layer == row.sourceLayer {
                macros.append(MacroBinding(knob: m.knob, layer: i, parameter: m.parameter, min: m.min, max: m.max))
            }
        }
        let first = rows[0].source
        let patch = Patch(name: name, category: layers[0].category ?? first.category, layers: layers, macros: macros,
                          knobDefaults: first.knobDefaults, lowCutHz: first.lowCutHz)
        try patch.validate()
        return patch
    }

    /// File name for a user patch: letters, digits, Korean and `-` only.
    public static func fileName(for name: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-"))
        let slug = name.lowercased().unicodeScalars.map { allowed.contains($0) ? String($0) : "-" }.joined()
            .split(separator: "-").joined(separator: "-")
        return "user-" + (slug.isEmpty ? "patch" : slug) + ".json"
    }
}

extension SoundCategory {
    /// Korean label for tabs and search.
    public var koName: String {
        switch self {
        case .piano: "피아노"
        case .ep: "EP"
        case .organ: "오르간"
        case .strings: "스트링"
        case .pad: "패드"
        case .arp: "아르페지오"
        case .synthLead: "신스 리드"
        case .synthBass: "신스 베이스"
        case .drone: "드론"
        }
    }
}

extension DataStore {
    /// Folder of the user's own patches (read by `PatchLibrary` as the user directory).
    public var patchesFolder: URL { root.appendingPathComponent("Patches") }

    /// Saves a designer patch as JSON in the user patch folder. Returns the file.
    @discardableResult public func savePatch(_ p: Patch) throws -> URL {
        try FileManager.default.createDirectory(at: patchesFolder, withIntermediateDirectories: true)
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        let url = patchesFolder.appendingPathComponent(PatchCatalog.fileName(for: p.name))
        try enc.encode(p).write(to: url, options: .atomic)
        return url
    }
}
