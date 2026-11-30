import JunStudioCore
import SwiftUI

/// ⑧ Keyboard range strip (spec 5.6.3 ⑧): stacked layer range bars with sound names above a centred
/// keyboard, held keys lit in the receiving layer colour,
/// drone trigger octave tinted.
struct KeyboardStrip: View {
    @Bindable var state: AppState

    private var range: ClosedRange<UInt8> {
        switch state.settings.keyboardKeys {
        case 49: 36...84
        case 88: 21...108
        default: 36...96
        }
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1.0 / 30)) { _ in
            let held = state.processor?.heldNotes ?? []
            Canvas { ctx, size in draw(ctx, size, held: held) }
        }
        .stagePanel(padding: 0)
        .accessibilityElement()
        .accessibilityLabel("건반 음역 표시")
    }

    private static func isBlack(_ n: UInt8) -> Bool { [1, 3, 6, 8, 10].contains(Int(n) % 12) }

    private func draw(_ ctx: GraphicsContext, _ size: CGSize, held: Set<UInt8>) {
        let notes = Array(range)
        let whites = notes.filter { !Self.isBlack($0) }
        let pad: CGFloat = 8
        let barH: CGFloat = 11
        let layers = state.layerInfos
        let barsH = CGFloat(max(layers.count, 1)) * (barH + 1)
        // Keys sit at the bottom; the whole keyboard keeps a fixed key shape and is centred.
        let keyH = min(size.height - 2 * pad - barsH - 2, 56)
        let w = min((size.width - 2 * pad) / CGFloat(whites.count), keyH / 3)
        let left = (size.width - w * CGFloat(whites.count)) / 2
        let keyTop = size.height - pad - keyH
        let barTop = keyTop - 2 - barsH
        var x: [UInt8: CGFloat] = [:]
        var wi = 0
        for n in notes {
            if Self.isBlack(n) { x[n] = left + CGFloat(wi) * w - w * 0.3 } else { x[n] = left + CGFloat(wi) * w; wi += 1 }
        }
        func color(for n: UInt8) -> Color? {
            layers.first { $0.keyRange.contains(n) }.map { Theme.color($0.category) }
        }
        let trigger = state.settings.droneTrigger
        for n in whites {
            let r = CGRect(x: x[n]! + 0.5, y: keyTop, width: w - 1, height: keyH)
            var fill: Color = Theme.text.opacity(0.85)
            if trigger?.contains(n) == true { fill = Theme.droneColor.opacity(0.35) }
            if held.contains(n) { fill = (trigger?.contains(n) == true ? Theme.droneColor : color(for: n)) ?? Theme.text }
            ctx.fill(Path(roundedRect: r, cornerRadius: 2), with: .color(fill))
        }
        for n in notes where Self.isBlack(n) {
            let r = CGRect(x: x[n]!, y: keyTop, width: w * 0.6, height: keyH * 0.6)
            var fill: Color = Theme.bg
            if trigger?.contains(n) == true { fill = Theme.droneColor.opacity(0.5) }
            if held.contains(n) { fill = (trigger?.contains(n) == true ? Theme.droneColor : color(for: n)) ?? Theme.text }
            ctx.fill(Path(roundedRect: r, cornerRadius: 2), with: .color(fill))
        }
        for (i, l) in layers.enumerated() {
            let lo = max(l.keyRange.lowerBound, range.lowerBound), hi = min(l.keyRange.upperBound, range.upperBound)
            guard lo <= hi, let x0 = x[lo], let x1 = x[hi] else { continue }
            // Lowest layer sits nearest the keys.
            let row = layers.count - 1 - i
            let r = CGRect(x: x0, y: barTop + CGFloat(row) * (barH + 1), width: x1 - x0 + w * (Self.isBlack(hi) ? 0.6 : 1), height: barH)
            ctx.fill(Path(roundedRect: r, cornerRadius: 1), with: .color(Theme.color(l.category)))
            ctx.draw(Text(l.name).font(.system(size: 8, weight: .medium)).foregroundStyle(.black.opacity(0.75)),
                     at: CGPoint(x: r.midX, y: r.midY))
        }
    }
}
