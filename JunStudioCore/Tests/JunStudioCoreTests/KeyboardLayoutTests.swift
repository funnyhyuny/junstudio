import Foundation
import Testing
@testable import JunStudioCore

@Suite struct KeyboardLayoutTests {
    // 61 keys (36...96) → 36 white keys. 8pt padding, 2 layer bars.
    let k = KeyboardLayout(range: 36...96, width: 1000, height: 132, layerCount: 2)

    @Test func geometryIsCentredAndFixedShape() {
        #expect(k.whiteCount == 36)
        #expect(k.keyHeight == 56)
        #expect(abs(k.whiteWidth - 56.0 / 3) < 0.001)
        #expect(abs((k.left + k.whiteWidth * 36) - (1000 - k.left)) < 0.001)
        #expect(k.keyTop == 132 - 8 - 56)
    }

    @Test func hitsWhiteKeysInLowerHalf() {
        let y = k.keyTop + k.keyHeight * 0.9
        #expect(k.note(atX: k.left + 1, y: y) == 36)                       // C2
        #expect(k.note(atX: k.left + k.whiteWidth * 1.5, y: y) == 38)     // D2
        #expect(k.note(atX: k.left + k.whiteWidth * 35.5, y: y) == 96)    // C7
    }

    @Test func blackKeysWinInUpperPart() {
        let y = k.keyTop + 5
        // C#2 sits across the C/D boundary.
        #expect(k.note(atX: k.left + k.whiteWidth * 1.0, y: y) == 37)
        // Below the black key's height the same x is a white key.
        #expect(k.note(atX: k.left + k.whiteWidth * 1.0 - 0.5, y: k.keyTop + k.keyHeight * 0.9) == 36)
    }

    @Test func missesOutsideTheKeys() {
        #expect(k.note(atX: k.left - 2, y: k.keyTop + 10) == nil)
        #expect(k.note(atX: 500, y: k.keyTop - 1) == nil)
        #expect(k.note(atX: k.left + k.whiteWidth * 36 + 2, y: k.keyTop + 10) == nil)
    }
}
