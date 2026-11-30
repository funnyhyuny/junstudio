import Testing
@testable import JunStudioCore

@Suite struct StressScriptTests {
    @Test func everyNoteOnHasNoteOff() {
        let ev = StressScript().events(from: 0, to: 600)
        var open: [UInt8: Double] = [:]
        for (t, item) in ev {
            guard case let .midi(e) = item else { continue }
            switch e {
            case let .noteOn(_, n, _):
                #expect(open[n] == nil, "note \(n) retriggered at \(t) before release")
                open[n] = t
            case let .noteOff(_, n): open[n] = nil
            default: break
            }
        }
        // Notes still sounding at the 600 s cut are allowed only if they started in the last bar.
        #expect(open.values.allSatisfy { $0 > 600 - 4 * 60 / 72 })
    }

    @Test func navigatesEverySixteenBars() {
        let navs = StressScript(tempo: 72, barsPerPart: 16).events(from: 0, to: 120).filter { $0.item == .navigate(.nextPart) }
        #expect(navs.count == 2)
        #expect(abs(navs[0].time - 160.0 / 3) < 1e-9)
        #expect(abs(navs[1].time - 320.0 / 3) < 1e-9)
    }

    @Test func deterministic() {
        let s = StressScript()
        #expect(s.events(from: 30, to: 90).map(\.time) == s.events(from: 30, to: 90).map(\.time))
        #expect(s.events(from: 30, to: 90).map(\.item) == s.events(from: 30, to: 90).map(\.item))
    }

    @Test func windowsDoNotOverlap() {
        let s = StressScript()
        let whole = s.events(from: 0, to: 20)
        let split = s.events(from: 0, to: 7.3) + s.events(from: 7.3, to: 20)
        #expect(whole.map(\.time) == split.map(\.time))
    }

    @Test func avoidsDroneTriggerOctave() {
        let notes = StressScript().events(from: 0, to: 120).compactMap { e -> UInt8? in
            if case let .midi(.noteOn(_, n, _)) = e.item { n } else { nil }
        }
        #expect(notes.allSatisfy { !(36...47).contains($0) })
    }
}
