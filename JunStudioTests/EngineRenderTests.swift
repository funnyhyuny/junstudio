import AVFoundation
import Testing
import JunStudioCore
@testable import JunStudio

@MainActor @Suite(.serialized) struct EngineRenderTests {
    func makeEngine() throws -> AudioEngine {
        let e = AudioEngine(mode: .offline(sampleRate: 48000, maxFrames: 4096))
        try e.start(settings: AppSettings())
        return e
    }

    func note(_ slot: LayerSlot, _ on: Bool, _ n: UInt8 = 60) -> [RouteTarget] {
        [.layer(slot: slot.id, event: on ? .noteOn(channel: 0, note: n, velocity: 100) : .noteOff(channel: 0, note: n))]
    }

    @Test func activePartMakesSound() async throws {
        let lib = TestPatches.library()
        let e = try makeEngine()
        let rig = await e.loadRig(song: TestPatches.song(["dev-piano", "dev-pad"]), index: 0, library: lib)
        _ = e.activate(part: 0, rig: rig, patch: lib["dev-piano"]!, overrides: .init(), globalTranspose: 0)
        e.send(note(rig.slots[0][0], true))
        let b = try e.renderOffline(seconds: 0.5)
        #expect(TestPatches.rms(b) > -60)
    }

    @Test func previousPartSleepsAfterTail() async throws {
        let lib = TestPatches.library()
        let e = try makeEngine()
        let rig = await e.loadRig(song: TestPatches.song(["dev-piano", "dev-pad"]), index: 0, library: lib)
        let piano = rig.slots[0][0], pad = rig.slots[1][0]
        _ = e.activate(part: 0, rig: rig, patch: lib["dev-piano"]!, overrides: .init(), globalTranspose: 0)
        e.send(note(piano, true))
        _ = try e.renderOffline(seconds: 0.2)
        e.send(note(piano, false))
        _ = e.activate(part: 1, rig: rig, patch: lib["dev-pad"]!, overrides: .init(), globalTranspose: 0)
        var t = 0.0
        for _ in 0..<60 {
            _ = try e.renderOffline(seconds: 0.1)
            // Level taps arrive asynchronously; offline rendering runs faster than real time.
            try await Task.sleep(for: .milliseconds(15))
            t += 0.1
            e.tickSleep(now: t, busy: [])
        }
        #expect(e.slotState(piano.id) == .asleep)
        #expect(e.slotState(pad.id) == .awake)
    }

    @Test func missingComponentFallsBack() async throws {
        var p = TestPatches.library()["dev-piano"]!
        p.name = "broken"
        p.layers[0].component = AUComponentID(type: "aumu", subtype: "ZZZZ", manufacturer: "ZZZZ")
        let lib = PatchLibrary(patches: [p])
        let e = try makeEngine()
        let rig = await e.loadRig(song: TestPatches.song(["broken"]), index: 0, library: lib)
        let slot = rig.slots[0][0]
        #expect(slot.isBackup)
        _ = e.activate(part: 0, rig: rig, patch: p, overrides: .init(), globalTranspose: 0)
        e.send(note(slot, true))
        #expect(TestPatches.rms(try e.renderOffline(seconds: 0.5)) > -60)
    }

    @Test func dimLowersOutput() async throws {
        func render(dim: Bool) async throws -> Float {
            let lib = TestPatches.library()
            let e = try makeEngine()
            let rig = await e.loadRig(song: TestPatches.song(["dev-pad"]), index: 0, library: lib)
            _ = e.activate(part: 0, rig: rig, patch: lib["dev-pad"]!, overrides: .init(), globalTranspose: 0)
            e.setMaster(volume: 1, mono: false, band: false, bandHz: 120, dim: dim)
            e.send(note(rig.slots[0][0], true))
            return TestPatches.rms(try e.renderOffline(seconds: 1.0), from: 0.5)
        }
        let diff = try await render(dim: false) - render(dim: true)
        #expect((11...13).contains(diff))
    }
}
