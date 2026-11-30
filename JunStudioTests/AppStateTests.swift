import Foundation
import Testing
import JunStudioCore
@testable import JunStudio

@MainActor @Suite(.serialized) struct AppStateTests {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("jk-state-\(UUID().uuidString)")

    func started() async -> AppState {
        let s = AppState(dataRoot: root, engineMode: .offline(sampleRate: 48000, maxFrames: 4096))
        await s.start()
        return s
    }

    @Test func firstRunCopiesExampleSetlist() async {
        let s = await started()
        #expect(s.setList.songs.count == 3)
        #expect(s.cursor == SetCursor(song: 0, part: 0))
        #expect(s.problems.isEmpty)
    }

    @Test func sessionRestoredAfterRestart() async {
        let s = await started()
        await s.navigate(.nextPart)
        await s.navigate(.nextPart)
        s.setKnob(3, 0.8)
        s.setLocked(true)
        let cursor = s.cursor
        let t = await started()
        #expect(t.cursor == cursor)
        #expect(t.knobs[2] == 0.8)
        #expect(t.locked)
        t.setLocked(false)
    }

    @Test func transposeMovesDrone() async throws {
        let s = await started()
        let song = try #require(s.currentSong)
        let k = soundingKey(song: song, transpose: 0)
        s.playDrone(k)
        s.setTranspose(2)
        #expect(s.drone.key == k.transposed(2))
    }

    @Test func lockBlocksSavePart() async {
        let s = await started()
        let before = s.setList.songs[0].parts.count
        s.setLocked(true)
        s.saveCurrentAsPart(name: "X")
        #expect(s.setList.songs[0].parts.count == before)
        s.setLocked(false)
    }

    @Test func savePartStoresOnlyChangedKnobs() async throws {
        let s = await started()
        s.setKnob(3, 0.93)
        s.saveCurrentAsPart(name: "New")
        let part = try #require(s.setList.songs[0].parts.last)
        #expect(part.name == "New")
        #expect(Array(part.overrides.knobs.keys) == [3])
    }

    @Test func corruptSetlistRecovered() async throws {
        _ = await started()
        try Data("{garbage".utf8).write(to: root.appendingPathComponent("setlist.json"))
        let t = await started()
        #expect(t.setList.songs.count == 3)
        #expect(!t.problems.isEmpty)
    }

    @Test func navigatePastLastPartGoesToNextSong() async {
        let s = await started()
        let parts = s.setList.songs[0].parts.count
        for _ in 0..<parts { await s.navigate(.nextPart) }
        #expect(s.cursor == SetCursor(song: 1, part: 0))
        #expect(s.transpose == 0)
    }
}
