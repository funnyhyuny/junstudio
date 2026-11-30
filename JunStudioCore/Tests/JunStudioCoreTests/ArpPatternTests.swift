import Testing
@testable import JunStudioCore

@Suite struct ArpPatternTests {
    func run(_ held: [UInt8], _ mode: ArpMode, octaves: Int, steps: Int) -> [UInt8] {
        held.withUnsafeBufferPointer { b in (0..<steps).compactMap { ArpPattern.note(step: $0, held: b, mode: mode, octaves: octaves) } }
    }

    @Test func upOverTwoOctaves() {
        #expect(run([60, 64, 67], .up, octaves: 2, steps: 7) == [60, 64, 67, 72, 76, 79, 60])
    }

    @Test func downStartsAtTop() {
        #expect(run([60, 64, 67], .down, octaves: 1, steps: 4) == [67, 64, 60, 67])
    }

    @Test func upDownDoesNotRepeatEnds() {
        #expect(run([60, 64, 67], .upDown, octaves: 1, steps: 6) == [60, 64, 67, 64, 60, 64])
    }

    @Test func singleNoteRepeats() {
        #expect(run([62], .upDown, octaves: 1, steps: 3) == [62, 62, 62])
    }

    @Test func noHeldNotesPlaysNothing() {
        #expect(run([], .up, octaves: 2, steps: 4).isEmpty)
    }

    @Test func clampsToMidiRange() {
        #expect(run([120], .up, octaves: 3, steps: 3) == [120, 127, 127])
    }

    @Test func stepLengthFollowsTempoAndHalfTime() {
        #expect(ArpPattern.stepSeconds(tempo: 120, rate: .sixteenth, halfTime: false) == 0.125)
        #expect(ArpPattern.stepSeconds(tempo: 120, rate: .sixteenth, halfTime: true) == 0.25)
        #expect(abs(ArpPattern.stepSeconds(tempo: 60, rate: .eighthTriplet, halfTime: false) - 1.0 / 3) < 1e-12)
    }
}
