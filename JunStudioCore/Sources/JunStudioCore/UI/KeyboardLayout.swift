/// Geometry of the live screen's keyboard strip (spec 5.6.3 ⑧): a fixed-shape keyboard
/// centred at the bottom with the layer range bars stacked above it.
/// Drawing and mouse hit-testing both use it so a click lands on the key you see.
public struct KeyboardLayout: Sendable {
    public static let pad = 8.0
    public static let barHeight = 11.0

    public let notes: [UInt8]
    public let whiteCount: Int
    public let keyHeight: Double
    public let whiteWidth: Double
    public let left: Double
    public let keyTop: Double
    public let barTop: Double
    private let xs: [UInt8: Double]

    public static func isBlack(_ n: UInt8) -> Bool { [1, 3, 6, 8, 10].contains(Int(n) % 12) }

    public init(range: ClosedRange<UInt8>, width: Double, height: Double, layerCount: Int) {
        notes = Array(range)
        whiteCount = notes.filter { !Self.isBlack($0) }.count
        let barsH = Double(max(layerCount, 1)) * (Self.barHeight + 1)
        keyHeight = min(height - 2 * Self.pad - barsH - 2, 56)
        whiteWidth = min((width - 2 * Self.pad) / Double(whiteCount), keyHeight / 3)
        left = (width - whiteWidth * Double(whiteCount)) / 2
        keyTop = height - Self.pad - keyHeight
        barTop = keyTop - 2 - barsH
        var xs: [UInt8: Double] = [:]
        var wi = 0.0
        for n in notes {
            if Self.isBlack(n) { xs[n] = left + wi * whiteWidth - whiteWidth * 0.3 } else { xs[n] = left + wi * whiteWidth; wi += 1 }
        }
        self.xs = xs
    }

    /// Left edge of a key.
    public func x(of note: UInt8) -> Double? { xs[note] }
    public var blackWidth: Double { whiteWidth * 0.6 }
    public var blackHeight: Double { keyHeight * 0.6 }

    /// The key under a point, black keys first in their upper part.
    public func note(atX x: Double, y: Double) -> UInt8? {
        guard y >= keyTop, y <= keyTop + keyHeight else { return nil }
        if y <= keyTop + blackHeight,
           let b = notes.first(where: { Self.isBlack($0) && x >= xs[$0]! && x < xs[$0]! + blackWidth }) {
            return b
        }
        guard x >= left else { return nil }
        let i = Int((x - left) / whiteWidth)
        let whites = notes.filter { !Self.isBlack($0) }
        return i < whites.count ? whites[i] : nil
    }
}
