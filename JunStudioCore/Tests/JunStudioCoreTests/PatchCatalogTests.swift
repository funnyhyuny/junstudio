import Foundation
import Testing
@testable import JunStudioCore

@Suite struct PatchCatalogTests {
    let comp = AUComponentID(type: "aumu", subtype: "pdst", manufacturer: "JunS")

    func layer(_ c: SoundCategory, _ range: ClosedRange<UInt8> = 0...127) -> LayerSpec {
        LayerSpec(component: comp, keyRange: range, buttons: c.defaultButtons, category: c)
    }

    var library: [Patch] {
        [Patch(name: "Warm Pad", category: .pad, layers: [layer(.pad)],
               macros: [MacroBinding(knob: 8, layer: 0, parameter: 0, min: 0.1, max: 0.7)], knobDefaults: [4: 0.1]),
         Patch(name: "Grand Piano", category: .piano, layers: [layer(.piano)]),
         Patch(name: "Morning Light", category: .piano, layers: [layer(.piano), layer(.pad)],
               macros: [MacroBinding(knob: 8, layer: 1, parameter: 0, min: 0.2, max: 0.6)])]
    }

    @Test func filtersByCategoryIncludingLayers() {
        #expect(PatchCatalog.filter(library, category: .pad, query: "").map(\.name) == ["Morning Light", "Warm Pad"])
        #expect(PatchCatalog.filter(library, category: nil, query: "").count == 3)
    }

    @Test func searchMatchesEveryWordInNameOrKoreanCategory() {
        #expect(PatchCatalog.filter(library, category: nil, query: "grand").map(\.name) == ["Grand Piano"])
        #expect(PatchCatalog.filter(library, category: nil, query: "패드").map(\.name) == ["Warm Pad"])
        #expect(PatchCatalog.filter(library, category: nil, query: "morning piano").map(\.name) == ["Morning Light"])
        #expect(PatchCatalog.filter(library, category: nil, query: "organ").isEmpty)
    }

    @Test func buildKeepsLayerSettingsAndMovesMacros() throws {
        var bass = PatchCatalog.DraftLayer(source: library[1])
        bass.keyRange = 0...59
        bass.volumeDb = -3
        let pad = PatchCatalog.DraftLayer(source: library[2], sourceLayer: 1)
        let p = try PatchCatalog.build(name: "  My Split ", layers: [bass, pad])
        #expect(p.name == "My Split")
        #expect(p.category == .piano)
        #expect(p.layers.map(\.keyRange) == [0...59, 0...127])
        #expect(p.layers[0].volumeDb == -3)
        #expect(p.layers[1].category == .pad)
        #expect(p.macros == [MacroBinding(knob: 8, layer: 1, parameter: 0, min: 0.2, max: 0.6)])
    }

    @Test func buildRejectsBadDrafts() {
        let row = PatchCatalog.DraftLayer(source: library[0])
        #expect(throws: PatchCatalog.DraftError.emptyName) { try PatchCatalog.build(name: " ", layers: [row]) }
        #expect(throws: PatchCatalog.DraftError.noLayers) { try PatchCatalog.build(name: "x", layers: []) }
        #expect(throws: PatchCatalog.DraftError.tooManyLayers) { try PatchCatalog.build(name: "x", layers: Array(repeating: row, count: 7)) }
    }

    @Test func fileNameIsSafe() {
        #expect(PatchCatalog.fileName(for: "My Split / Live!") == "user-my-split-live.json")
        #expect(PatchCatalog.fileName(for: "주일 피아노") == "user-주일-피아노.json")
        #expect(PatchCatalog.fileName(for: "///") == "user-patch.json")
    }

    @Test func savedPatchLoadsBackThroughLibrary() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("pc-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let store = DataStore(root: root)
        let p = try PatchCatalog.build(name: "My Pad", layers: [PatchCatalog.DraftLayer(source: library[0])])
        try store.savePatch(p)
        let lib = PatchLibrary(bundled: root.appendingPathComponent("none"), user: store.patchesFolder)
        #expect(lib.problems.isEmpty)
        #expect(lib["My Pad"] == p)
    }
}
