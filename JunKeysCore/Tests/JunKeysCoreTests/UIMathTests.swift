import Foundation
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

    @Test func knobDragMapsTwoHundredPointsToFullRange() {
        #expect(knobValue(start: 0.5, dragDeltaY: 100, fine: false) == 1.0)
        #expect(abs(knobValue(start: 0.5, dragDeltaY: 100, fine: true) - 0.55) < 1e-9)
        #expect(knobValue(start: 0.2, dragDeltaY: -100, fine: false) == 0)
    }

    @Test func scaleToFitUsesSmallerRatio() {
        #expect(abs(scaleToFit(window: CGSize(width: 1470, height: 956)) - 956.0 / 900) > 0.01)
        #expect(abs(scaleToFit(window: CGSize(width: 1470, height: 956)) - 1470.0 / 1440) < 1e-9)
        #expect(scaleToFit(window: CGSize(width: 1280, height: 800)) == 800.0 / 900)
    }
}
