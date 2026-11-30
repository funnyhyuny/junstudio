import Testing
@testable import JunStudioCore

@Suite struct ControllerInputTests {
    @Test func calibrateAverages() {
        #expect(VelocityMap.calibrate(soft: [20, 22, 18, 24], hard: [110, 115, 120, 118]) == VelocityMap(lo: 21, hi: 116))
    }

    @Test func calibrateRejectsNarrowRange() {
        #expect(VelocityMap.calibrate(soft: [60, 62, 61, 60], hard: [70, 72, 71, 70]) == VelocityMap())
    }

    func detect(_ values: [UInt8]) -> [KnobMode?] {
        var d = LearnDetector()
        return values.map { d.feed($0) }
    }

    @Test func detectsRelativeOffset() {
        let r = detect([65, 65, 63, 65, 63, 65])
        #expect(r.prefix(5).allSatisfy { $0 == nil })
        #expect(r[5] == .relativeOffset)
    }

    @Test func detectsRelativeTwos() {
        #expect(detect([1, 1, 127, 1, 2, 1]).last == .relativeTwos)
    }

    @Test func slowAbsoluteTurnNearMiddleIsAbsolute() {
        #expect(detect([63, 64, 65, 66, 67, 68]).last == .absolute)
    }

    @Test func relativeDeltas() {
        #expect(relativeDelta(63, mode: .relativeOffset) == -1)
        #expect(relativeDelta(127, mode: .relativeTwos) == -1)
        #expect(relativeDelta(3, mode: .relativeTwos) == 3)
        #expect(relativeDelta(90, mode: .absolute) == 0)
    }

    @Test func pickupWaitsUntilCrossing() {
        var p = Pickup()
        #expect(p.input(hardware: 0.2, screen: 0.5) == nil)
        #expect(p.input(hardware: 0.3, screen: 0.5) == nil)
        #expect(p.lastHardware == 0.3)
        #expect(p.input(hardware: 0.6, screen: 0.5) == 0.6)
        #expect(p.engaged)
        p.reset()
        #expect(!p.engaged)
    }

    @Test func pickupEngagesWithinTolerance() {
        var p = Pickup()
        #expect(p.input(hardware: 0.49, screen: 0.5) == 0.49)
    }
}
