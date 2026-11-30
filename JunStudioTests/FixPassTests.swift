import AVFoundation
import Foundation
import Testing
import JunStudioCore
@testable import JunStudio

/// Regression tests for the final review findings.
@MainActor @Suite(.serialized) struct FixPassTests {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("jk-fix-\(UUID().uuidString)")

    func started() async -> AppState {
        let s = AppState(dataRoot: root, engineMode: .offline(sampleRate: 48000, maxFrames: 4096))
        await s.start()
        return s
    }

    func settle() async { for _ in 0..<20 { await Task.yield() }; try? await Task.sleep(for: .milliseconds(50)) }

    // C1: learning must work through the real MIDI path, and a footswitch binds on one press.
    @Test func learnThroughProcessorBindsFootswitch() async {
        let s = await started()
        s.startLearning(.nextPart)
        s.processor.handle(.cc(channel: 0, number: 67, value: 127))
        await settle()
        #expect(s.settings.bindings == [ControlBinding(source: .cc(channel: 0, number: 67), target: .nextPart, mode: .absolute)])
        #expect(s.learningTarget == nil)
        s.processor.handle(.cc(channel: 0, number: 67, value: 0))
        s.processor.handle(.cc(channel: 0, number: 67, value: 127))
        await settle()
        #expect(s.cursor == SetCursor(song: 0, part: 1))
    }

    @Test func cancelLearningStopsCapture() async {
        let s = await started()
        s.startLearning(.macro(1))
        s.cancelLearning()
        #expect(s.learningTarget == nil)
        #expect(s.mapper.learning == nil)
    }

    // C2 + I1: drone commands while the engine is stopped must not crash; resume plays the wanted key.
    @Test func droneSurvivesStoppedEngineAndResumes() throws {
        let e = AudioEngine(mode: .offline(sampleRate: 48000, maxFrames: 4096))
        try e.start(settings: AppSettings())
        let d = DronePlayer(engine: e.engine, output: e.droneInput, shimmer: e.shimmerInput, folder: DronePlayerTests.droneFolder, autoFade: false)
        #expect(d.load())
        e.engine.stop()
        d.play(key: .g, state: DroneState())
        #expect(d.playingKeys.isEmpty)
        try e.engine.start()
        d.resumeAfterEngineRestart()
        #expect(d.playingKeys == [.g])
        #expect(TestPatches.rms(try e.renderOffline(seconds: 0.3)) > -60)
    }

    // I4: touching drone controls during a crossfade must not cut the old key.
    @Test func droneControlDuringFadeKeepsFade() throws {
        let e = AudioEngine(mode: .offline(sampleRate: 48000, maxFrames: 4096))
        try e.start(settings: AppSettings())
        let d = DronePlayer(engine: e.engine, output: e.droneInput, shimmer: e.shimmerInput, folder: DronePlayerTests.droneFolder, autoFade: false)
        #expect(d.load())
        d.play(key: .g, state: DroneState())
        d.advanceFade(seconds: 2.1)
        d.play(key: .a, state: DroneState())
        d.advanceFade(seconds: 0.5)
        var st = DroneState(); st.shimmer = 0.4
        d.play(key: .a, state: st)
        #expect(d.fading?.from == .g)
        #expect(d.playingKeys == [.g, .a])
        d.play(key: .c, state: st)
        #expect(d.fading?.to == .c)
        d.advanceFade(seconds: 2.1)
        #expect(d.playingKeys == [.c])
    }

    // C3 / I2: output choice and the red band.
    @Test func chosenOutputFallsBackToDefault() {
        let devices: [(id: AudioDeviceID, uid: String)] = [(10, "builtin"), (11, "usb")]
        #expect(AudioEngine.chooseOutput(preferredUID: "usb", available: devices, fallback: 10) == 11)
        #expect(AudioEngine.chooseOutput(preferredUID: "gone", available: devices, fallback: 10) == 10)
        #expect(AudioEngine.chooseOutput(preferredUID: nil, available: devices, fallback: 10) == 10)
    }

    @Test func outputMissingOnlyWhenChosenDeviceGoneOrNoOutput() {
        #expect(!AppState.outputMissing(preferredUID: nil, availableUIDs: ["a"], hasOutput: true))
        #expect(!AppState.outputMissing(preferredUID: "usb", availableUIDs: ["a", "usb"], hasOutput: true))
        #expect(AppState.outputMissing(preferredUID: "usb", availableUIDs: ["a"], hasOutput: true))
        #expect(AppState.outputMissing(preferredUID: nil, availableUIDs: [], hasOutput: false))
    }

    // I3: a slow song load must not activate a stale rig after a newer navigation.
    @Test func overlappingNavigationEndsConsistent() async {
        let s = await started()
        let a = Task { await s.navigate(.nextSong) }
        await Task.yield()
        await s.navigate(.prevSong)
        await a.value
        await settle()
        let expected = s.library[s.currentPart!.patch]!.category
        #expect(s.layerInfos.first?.category == expected)
        let label = s.library[s.currentPart!.patch]!.layers.first?.name ?? s.currentPart!.patch
        #expect(s.layerInfos.first?.name.lowercased().contains(label.replacingOccurrences(of: "dev-", with: "").lowercased()) == true)
    }

    // I5: applying the settings sheet must not undo learn/calibration done meanwhile.
    @Test func applySettingsKeepsLearnAndCalibration() async {
        let s = await started()
        let draft = s.settings
        s.startLearning(.nextPart)
        s.processor.handle(.cc(channel: 0, number: 67, value: 127))
        await settle()
        #expect(s.finishCalibration(soft: [20, 22, 18, 24], hard: [110, 115, 120, 118]))
        var edited = draft
        edited.keyboardKeys = 88
        await s.applySettings(edited)
        #expect(s.settings.keyboardKeys == 88)
        #expect(s.settings.bindings.count == 1)
        #expect(s.settings.velocity == VelocityMap(lo: 21, hi: 116))
    }

    // I6: problems are de-duplicated.
    @Test func missingPatchReportedOnce() async {
        let s = await started()
        await s.setPartPatch(song: 0, part: 0, patch: "nope")
        await s.navigate(.nextPart)
        await s.navigate(.prevPart)
        #expect(s.problems.filter { $0.contains("nope") }.count == 1)
    }

    // M2: settings keep backups and recover bindings after corruption.
    @Test func corruptSettingsRecoverBindings() async throws {
        let s = await started()
        s.startLearning(.nextPart)
        s.processor.handle(.cc(channel: 0, number: 67, value: 127))
        await settle()
        try Data("{".utf8).write(to: root.appendingPathComponent("settings.json"))
        let t = await started()
        #expect(t.settings.bindings.count == 1)
    }
}
