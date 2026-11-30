import Foundation
import Testing
@testable import JunStudioCore

@Suite struct StorageTests {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("jk-\(UUID().uuidString)")

    func sample(_ title: String = "A") -> SetList {
        SetList(name: "set", songs: [Song(title: title, key: .g, tempo: 72, parts: [Part(name: "Verse", patch: "p")])])
    }

    func patch(_ name: String, _ cat: SoundCategory, layers: Int = 1) -> Patch {
        let l = LayerSpec(component: .init(type: "aumu", subtype: "samp", manufacturer: "appl"), buttons: cat.defaultButtons)
        return Patch(name: name, category: cat, layers: Array(repeating: l, count: layers))
    }

    func write<T: Encodable>(_ v: T, to dir: URL, _ file: String) throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try JSONEncoder().encode(v).write(to: dir.appendingPathComponent(file))
    }

    @Test func roundTrips() throws {
        let s = DataStore(root: root)
        try s.save(sample(), name: "setlist", backup: false)
        #expect(try s.load(SetList.self, name: "setlist") == sample())
    }

    @Test func keepsTenBackups() throws {
        let s = DataStore(root: root)
        for i in 0..<12 { try s.save(sample("\(i)"), name: "setlist", backup: true) }
        let files = try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("Backups").path)
        #expect(files.filter { $0.hasPrefix("setlist-") }.count == 10)
    }

    @Test func recoversFromCorruptFile() throws {
        let s = DataStore(root: root)
        try s.save(sample("first"), name: "setlist", backup: true)
        try s.save(sample("second"), name: "setlist", backup: true)
        try Data("{garbage".utf8).write(to: root.appendingPathComponent("setlist.json"))
        let (value, recovered) = s.loadRecovering(SetList.self, name: "setlist")
        #expect(recovered)
        #expect(value == sample("second"))
        let files = try FileManager.default.contentsOfDirectory(atPath: root.path)
        #expect(files.contains { $0.hasPrefix("setlist.corrupt-") })
        #expect(try s.load(SetList.self, name: "setlist") == sample("second"))
    }

    @Test func missingFileIsNil() throws {
        #expect(try DataStore(root: root).load(Session.self, name: "session") == nil)
        let (v, recovered) = DataStore(root: root).loadRecovering(Session.self, name: "session")
        #expect(v == nil)
        #expect(!recovered)
    }

    @Test func userPatchOverridesBundled() throws {
        let bundled = root.appendingPathComponent("bundled"), user = root.appendingPathComponent("user")
        try write(patch("X", .pad), to: bundled, "x.json")
        try write(patch("Y", .piano), to: bundled, "y.json")
        try write(patch("X", .strings), to: user, "x.json")
        let lib = PatchLibrary(bundled: bundled, user: user)
        #expect(lib["X"]?.category == .strings)
        #expect(lib.all.map(\.name) == ["X", "Y"])
    }

    @Test func invalidPatchReported() throws {
        let bundled = root.appendingPathComponent("bundled")
        try write(patch("Empty", .pad, layers: 0), to: bundled, "empty.json")
        let lib = PatchLibrary(bundled: bundled, user: root.appendingPathComponent("none"))
        #expect(lib.all.isEmpty)
        #expect(lib.problems.count == 1)
    }
}
