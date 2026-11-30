import Foundation
import Testing
import JunStudioCore
@testable import JunStudio

@MainActor @Suite(.serialized) struct SetlistEditingTests {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("jk-edit-\(UUID().uuidString)")

    func started() async -> AppState {
        let s = AppState(dataRoot: root, engineMode: .offline(sampleRate: 48000, maxFrames: 4096))
        await s.start()
        return s
    }

    func storedSetList() throws -> SetList? { try DataStore(root: root).load(SetList.self, name: "setlist") }

    @Test func addSongAppendsTemplateAndSaves() async throws {
        let s = await started()
        s.addSong(title: "새 곡")
        #expect(s.setList.songs.count == 5)
        #expect(s.setList.songs.last?.parts.map(\.name) == ["Verse"])
        #expect(try storedSetList()?.songs.count == 5)
    }

    @Test func moveSongKeepsCursorOnSameSong() async {
        let s = await started()
        let title = s.currentSong?.title
        s.moveSongs(from: IndexSet(integer: 0), to: 3)
        #expect(s.cursor.song == 2)
        #expect(s.currentSong?.title == title)
    }

    @Test func deleteCurrentSongClampsCursor() async {
        let s = await started()
        await s.navigate(.nextSong)
        await s.navigate(.nextSong)
        await s.navigate(.nextSong)
        await s.deleteSong(at: 3)
        #expect(s.setList.songs.count == 3)
        #expect(s.cursor == SetCursor(song: 2, part: 0))
    }

    @Test func setPartPatchReloadsCurrentLayers() async {
        let s = await started()
        await s.setPartPatch(song: 0, part: 0, patch: "dev-strings")
        #expect(s.layerInfos.first?.category == .strings)
    }

    @Test func calibrationUpdatesVelocityOnlyWhenRangeIsWide() async {
        let s = await started()
        #expect(s.finishCalibration(soft: [20, 22, 18, 24], hard: [110, 115, 120, 118]))
        #expect(s.settings.velocity == VelocityMap(lo: 21, hi: 116))
        #expect(!s.finishCalibration(soft: [60, 61, 60, 62], hard: [70, 71, 70, 72]))
        #expect(s.settings.velocity == VelocityMap(lo: 21, hi: 116))
    }

    @Test func settingsChangePersists() async throws {
        let s = await started()
        var n = s.settings
        n.keyboardKeys = 88
        n.droneTrigger = nil
        await s.applySettings(n)
        let stored = try DataStore(root: root).load(AppSettings.self, name: "settings")
        #expect(stored?.keyboardKeys == 88)
        #expect(stored?.droneTrigger == nil)
    }

    @Test func bindingModeCanBeChanged() async {
        let s = await started()
        s.mapper.learning = .macro(2)
        for v in [10, 12, 14, 16, 18, 20] { s.handleControl(.cc(channel: 0, number: 22), UInt8(v)) }
        #expect(s.settings.bindings.count == 1)
        s.setBindingMode(at: 0, .relativeTwos)
        #expect(s.settings.bindings[0].mode == .relativeTwos)
        s.deleteBinding(at: 0)
        #expect(s.settings.bindings.isEmpty)
    }
}
