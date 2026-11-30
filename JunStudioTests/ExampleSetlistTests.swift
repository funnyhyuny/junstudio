import Foundation
import Testing
@testable import JunStudio
@testable import JunStudioCore

/// A fresh install opens the bundled example setlist, so it must use the built-in Pad Studio
/// sounds, not the dev patches that only exist for tests.
@Suite struct ExampleSetlistTests {
    @Test func usesBuiltInPresetsThatExist() throws {
        let url = try #require(Bundle.main.url(forResource: "example-setlist", withExtension: "json"))
        let list = try JSONDecoder().decode(SetList.self, from: Data(contentsOf: url))
        let lib = TestPatches.library()
        let used = list.songs.flatMap { $0.parts.map(\.patch) }
        #expect(!used.isEmpty)
        for name in used {
            #expect(lib[name] != nil, "missing patch \(name)")
            #expect(!name.hasPrefix("dev-"), "dev patch \(name) in example setlist")
        }
    }
}
