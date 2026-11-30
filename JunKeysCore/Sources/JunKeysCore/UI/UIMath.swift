import Foundation

/// Fader position 0...1 → dB. 0 = off (-160), 0.75 = 0 dB, 1 = +6 dB; -60…0 dB linear below 0.75.
public func faderDb(position p: Double) -> Double {
    if p <= 0 { return -160 }
    if p <= 0.75 { return -60 + p / 0.75 * 60 }
    return (min(p, 1) - 0.75) / 0.25 * 6
}

public func faderPosition(db: Double) -> Double {
    if db <= -60 { return 0 }
    if db <= 0 { return (db + 60) / 60 * 0.75 }
    return 0.75 + min(db, 6) / 6 * 0.25
}

/// Vertical knob drag: 200 pt up = full range; fine (⌥) = 1/10 (spec 5.6.3 ②).
public func knobValue(start: Double, dragDeltaY: Double, fine: Bool) -> Double {
    min(max(start + dragDeltaY / 200 * (fine ? 0.1 : 1), 0), 1)
}

/// Scale for the fixed 1440×900 live layout inside a window (spec 5.6.9).
/// Plain Doubles: a CGSize signature crashed the Release compiler (cross-module optimisation).
public func scaleToFit(width: Double, height: Double, baseWidth: Double = 1440, baseHeight: Double = 900) -> Double {
    min(width / baseWidth, height / baseHeight)
}
