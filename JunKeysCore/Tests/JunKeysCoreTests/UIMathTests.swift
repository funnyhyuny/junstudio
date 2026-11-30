import Testing
@testable import JunKeysCore

@Suite struct UIMathTests {
    @Test func faderZeroDbAtThreeQuarters() {
        #expect(faderPosition(db: 0) == 0.75)
        #expect(abs(faderDb(position: faderPosition(db: -12)) - -12) < 1e-9)
        #expect(faderDb(position: 0) == -160)
        #expect(faderDb(position: 1) == 6)
        #expect(faderPosition(db: -200) == 0)
    }
}
