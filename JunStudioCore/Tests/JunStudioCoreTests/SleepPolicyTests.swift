import Testing
@testable import JunStudioCore

@Suite struct SleepPolicyTests {
    func run(_ steps: [(t: Double, db: Float, active: Bool, busy: Bool)]) -> [SlotState] {
        var p = SleepPolicy()
        return steps.map { p.evaluate(slot: 0, levelDb: $0.db, active: $0.active, busy: $0.busy, now: $0.t) }
    }

    @Test func sleepsAfterOneQuietSecond() {
        #expect(run([(0, -120, false, false), (0.9, -120, false, false), (1.0, -120, false, false)]) == [.awake, .awake, .asleep])
    }

    @Test func busyOrActiveNeverSleeps() {
        let busy = run((0...5).map { (Double($0), Float(-120), false, true) })
        #expect(busy.allSatisfy { $0 == .awake })
        let active = run((0...5).map { (Double($0), Float(-120), true, false) })
        #expect(active.allSatisfy { $0 == .awake })
    }

    @Test func soundResetsTimer() {
        let r = run([(0, -120, false, false), (0.8, -40, false, false), (1.5, -120, false, false),
                     (2.4, -120, false, false), (2.5, -120, false, false)])
        #expect(r == [.awake, .awake, .awake, .awake, .asleep])
    }

    @Test func slotsAreIndependent() {
        var p = SleepPolicy()
        _ = p.evaluate(slot: 0, levelDb: -120, active: false, busy: false, now: 0)
        _ = p.evaluate(slot: 1, levelDb: -120, active: false, busy: false, now: 0.9)
        #expect(p.evaluate(slot: 0, levelDb: -120, active: false, busy: false, now: 1.0) == .asleep)
        #expect(p.evaluate(slot: 1, levelDb: -120, active: false, busy: false, now: 1.0) == .awake)
    }
}
