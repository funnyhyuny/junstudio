import AVFoundation
import Testing
import JunStudioCore
@testable import JunStudio

@MainActor @Suite(.serialized) struct MIDIControlTests {
    let cc21 = ControlSource.cc(channel: 0, number: 21)

    func macroValue(_ a: ControlAction?) -> Double? {
        if case let .setMacro(_, v)? = a { v } else { nil }
    }

    @Test func learnsAbsoluteKnob() {
        let m = ControlMapper()
        m.learning = .macro(3)
        let results = [10, 12, 14, 16, 18, 20].map { m.handle(source: cc21, value: UInt8($0), now: 0) }
        #expect(results.prefix(5).allSatisfy { $0 == nil })
        #expect(results[5] == .learned(ControlBinding(source: cc21, target: .macro(3), mode: .absolute)))
        #expect(m.learning == nil)
        #expect(m.bindings.count == 1)
    }

    @Test func pickupBlocksJumpAfterPartChange() {
        let m = ControlMapper()
        m.bindings = [ControlBinding(source: cc21, target: .macro(3), mode: .absolute)]
        m.screenValue = { _ in 0.5 }
        m.resetPickups()
        #expect(m.handle(source: cc21, value: 13, now: 0) == nil)
        #expect(m.pickupDots[2] != nil)
        #expect(m.handle(source: cc21, value: 70, now: 0) == .setMacro(3, 70.0 / 127))
    }

    @Test func relativeKnobSteps() throws {
        let m = ControlMapper()
        m.bindings = [ControlBinding(source: cc21, target: .macro(3), mode: .relativeOffset)]
        m.screenValue = { _ in 0.5 }
        let v = try #require(macroValue(m.handle(source: cc21, value: 65, now: 0)))
        #expect(abs(v - 0.51) < 1e-9)
    }

    @Test func navNoteDebounced() {
        let m = ControlMapper()
        let key = ControlSource.note(channel: 0, number: 96)
        m.bindings = [ControlBinding(source: key, target: .nextPart, mode: .absolute)]
        let a = m.handle(source: key, value: 100, now: 0)
        let b = m.handle(source: key, value: 100, now: 0.1)
        let release = m.handle(source: key, value: 0, now: 0.5)
        #expect(a == .navigate(.nextPart))
        #expect(b == nil)
        #expect(release == nil)
    }

    @Test func processorRoutesNotesToEngine() async throws {
        let lib = TestPatches.library()
        let e = AudioEngine(mode: .offline(sampleRate: 48000, maxFrames: 4096))
        try e.start(settings: AppSettings())
        let rig = await e.loadRig(song: TestPatches.song(["dev-piano"]), index: 0, library: lib)
        let layers = e.activate(part: 0, rig: rig, patch: lib["dev-piano"]!, overrides: .init(), globalTranspose: 0)
        let p = MIDIProcessor(engine: e, onControl: { _, _ in }, onDrone: { _ in })
        p.update { $0.layers = layers }
        p.handle(.noteOn(channel: 0, note: 60, velocity: 100))
        #expect(TestPatches.rms(try e.renderOffline(seconds: 0.5)) > -60)
        #expect(p.activity.load(ordering: .relaxed) > 0)
        #expect(p.busySlots == [rig.slots[0][0].id])
    }
}
