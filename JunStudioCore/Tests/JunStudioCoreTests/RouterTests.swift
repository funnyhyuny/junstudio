import Testing
@testable import JunStudioCore

@Suite struct RouterTests {
    func router(_ layers: [RouteLayer]) -> MIDIRouter {
        var r = MIDIRouter()
        r.layers = layers
        return r
    }

    func slots(_ ts: [RouteTarget]) -> Set<Int> {
        Set(ts.compactMap { if case let .layer(slot, _) = $0 { slot } else { nil } })
    }

    @Test func splitsByKeyRange() {
        var r = router([.init(slot: 0, keyRange: 0...59, transpose: 0), .init(slot: 1, keyRange: 60...127, transpose: 0)])
        #expect(r.process(.noteOn(channel: 0, note: 64, velocity: 100)) == [.layer(slot: 1, event: .noteOn(channel: 0, note: 64, velocity: 100))])
    }

    @Test func appliesTranspose() {
        var r = router([.init(slot: 0, keyRange: 0...127, transpose: 2)])
        #expect(r.process(.noteOn(channel: 0, note: 60, velocity: 100)) == [.layer(slot: 0, event: .noteOn(channel: 0, note: 62, velocity: 100))])
    }

    @Test func noteOffReachesOriginalSlotAfterPartChange() {
        var r = router([.init(slot: 0, keyRange: 0...127, transpose: 0)])
        _ = r.process(.noteOn(channel: 0, note: 60, velocity: 100))
        r.layers = [.init(slot: 1, keyRange: 0...127, transpose: 12)]
        #expect(r.process(.noteOff(channel: 0, note: 60)) == [.layer(slot: 0, event: .noteOff(channel: 0, note: 60))])
    }

    @Test func noteOffUsesOriginalTransposedNote() {
        var r = router([.init(slot: 0, keyRange: 0...127, transpose: 2)])
        _ = r.process(.noteOn(channel: 0, note: 60, velocity: 100))
        r.layers = [.init(slot: 0, keyRange: 0...127, transpose: 5)]
        #expect(r.process(.noteOff(channel: 0, note: 60)) == [.layer(slot: 0, event: .noteOff(channel: 0, note: 62))])
    }

    @Test func sustainReleaseReachesOldSlots() {
        var r = router([.init(slot: 0, keyRange: 0...127, transpose: 0)])
        _ = r.process(.cc(channel: 0, number: 64, value: 127))
        r.layers = [.init(slot: 1, keyRange: 0...127, transpose: 0)]
        #expect(slots(r.process(.cc(channel: 0, number: 64, value: 0))) == [0, 1])
        #expect(r.busySlots.isEmpty)
    }

    @Test func droneOctaveTriggersDrone() {
        var r = router([.init(slot: 0, keyRange: 0...127, transpose: 0)])
        r.droneTrigger = AppSettings().droneTrigger
        #expect(r.process(.noteOn(channel: 0, note: 43, velocity: 90)) == [.drone(.g)])
        #expect(r.process(.noteOff(channel: 0, note: 43)) == [])
    }

    @Test func outOfRangeTransposeDropped() {
        var r = router([.init(slot: 0, keyRange: 0...127, transpose: 12)])
        #expect(r.process(.noteOn(channel: 0, note: 120, velocity: 90)) == [])
        #expect(r.process(.noteOff(channel: 0, note: 120)) == [])
    }

    @Test func velocityZeroIsNoteOff() {
        #expect(MIDIEvent(bytes: [0x90, 60, 0]) == .noteOff(channel: 0, note: 60))
    }

    @Test func applyNeverReturnsZero() {
        let m = VelocityMap(lo: 30, hi: 100)
        for v in UInt8(0)...127 { #expect((1...127).contains(m.apply(v))) }
        #expect(m.apply(30) == 1)
        #expect(m.apply(100) == 127)
    }

    @Test func parsesUMP() {
        #expect(MIDIEvent(ump: 0x2090_3C64) == .noteOn(channel: 0, note: 60, velocity: 100))
    }

    @Test func boundCCIsControlOnly() {
        var r = router([.init(slot: 0, keyRange: 0...127, transpose: 0)])
        r.boundSources = [.cc(channel: 0, number: 21)]
        #expect(r.process(.cc(channel: 0, number: 21, value: 10)) == [.control(.cc(channel: 0, number: 21), value: 10)])
    }

    @Test func panicSilencesEverySeenSlot() {
        var r = router([.init(slot: 0, keyRange: 0...59, transpose: 0), .init(slot: 1, keyRange: 60...127, transpose: 0)])
        _ = r.process(.noteOn(channel: 0, note: 40, velocity: 90))
        _ = r.process(.noteOn(channel: 0, note: 70, velocity: 90))
        let out = r.panic()
        for s in [0, 1] {
            #expect(out.contains(.layer(slot: s, event: .cc(channel: 0, number: 123, value: 0))))
        }
        #expect(r.busySlots.isEmpty)
    }

    @Test func learningRoutesEverythingAsControl() {
        var r = router([.init(slot: 0, keyRange: 0...127, transpose: 0)])
        r.learning = true
        #expect(r.process(.cc(channel: 0, number: 67, value: 127)) == [.control(.cc(channel: 0, number: 67), value: 127)])
        #expect(r.process(.noteOn(channel: 0, note: 60, velocity: 100)) == [.control(.note(channel: 0, number: 60), value: 100)])
        #expect(r.process(.noteOff(channel: 0, note: 60)) == [.control(.note(channel: 0, number: 60), value: 0)])
        #expect(r.busySlots.isEmpty)
    }

    @Test func sustainCarriesIntoNewPart() {
        var r = router([.init(slot: 0, keyRange: 0...127, transpose: 0)])
        _ = r.process(.cc(channel: 0, number: 64, value: 127))
        let sent = r.setLayers([.init(slot: 1, keyRange: 0...127, transpose: 0)])
        #expect(sent == [.layer(slot: 1, event: .cc(channel: 0, number: 64, value: 127))])
        #expect(slots(r.process(.cc(channel: 0, number: 64, value: 0))) == [0, 1])
    }

    @Test func noteHeldBeforeLearningStillReleasesLayer() {
        var r = router([.init(slot: 0, keyRange: 0...127, transpose: 0)])
        _ = r.process(.noteOn(channel: 0, note: 60, velocity: 100))
        r.learning = true
        let out = r.process(.noteOff(channel: 0, note: 60))
        #expect(out.contains(.layer(slot: 0, event: .noteOff(channel: 0, note: 60))))
        #expect(out.contains(.control(.note(channel: 0, number: 60), value: 0)))
        #expect(r.busySlots.isEmpty)
    }

    @Test func noteHeldBeforeBindingStillReleasesLayer() {
        var r = router([.init(slot: 0, keyRange: 0...127, transpose: 0)])
        _ = r.process(.noteOn(channel: 0, note: 60, velocity: 100))
        r.boundSources = [.note(channel: 0, number: 60)]
        #expect(r.process(.noteOff(channel: 0, note: 60)).contains(.layer(slot: 0, event: .noteOff(channel: 0, note: 60))))
        #expect(r.busySlots.isEmpty)
    }

    @Test func multiWordUMPDataWordsAreNotEvents() {
        // SysEx7 (type 3, 2 words) whose 2nd word starts with 0x2_ would look like a Note On if parsed alone.
        let words: [UInt32] = [0x3006_7E7F, 0x2090_3C64, 0x2080_3C00]
        #expect(MIDIEvent.events(ump: words) == [.other, .noteOff(channel: 0, note: 60)])
        // 128-bit (type 5) message: 4 words, only the first is a message head.
        #expect(MIDIEvent.events(ump: [0x5000_0000, 0x2090_3C64, 0x2090_3C64, 0x2090_3C64]) == [.other])
        #expect(MIDIEvent.events(ump: [0x2090_3C64, 0x2090_3E64]).count == 2)
    }

    @Test func setLayersWithoutSustainSendsNothing() {
        var r = router([.init(slot: 0, keyRange: 0...127, transpose: 0)])
        #expect(r.setLayers([.init(slot: 1, keyRange: 0...127, transpose: 0)]).isEmpty)
    }
}
