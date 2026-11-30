import JunStudioCore
import SwiftUI

/// ⑧ Keyboard range strip (spec 5.6.3 ⑧): stacked layer range bars with sound names above a centred
/// keyboard, held keys lit in the receiving layer colour,
/// drone trigger octave tinted. Clicking or dragging on the keys plays them (no MIDI keyboard needed).
struct KeyboardStrip: View {
    @Bindable var state: AppState
    /// Note sounding from the mouse, so a drag can glide key to key and release cleanly.
    @State private var mouseNote: UInt8?

    private var range: ClosedRange<UInt8> {
        switch state.settings.keyboardKeys {
        case 49: 36...84
        case 88: 21...108
        default: 36...96
        }
    }

    var body: some View {
        GeometryReader { geo in
            TimelineView(.periodic(from: .now, by: 1.0 / 30)) { _ in
                let held = state.processor?.heldNotes ?? []
                Canvas { ctx, size in draw(ctx, size, held: held) }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { v in play(layout(geo.size).note(atX: v.location.x, y: v.location.y)) }
                .onEnded { _ in play(nil) })
        }
        .onDisappear { play(nil) }
        .stagePanel(padding: 0)
        .accessibilityElement()
        .accessibilityLabel("건반. 눌러서 소리를 들어 볼 수 있어요")
    }

    private static func isBlack(_ n: UInt8) -> Bool { KeyboardLayout.isBlack(n) }

    private func layout(_ size: CGSize) -> KeyboardLayout {
        KeyboardLayout(range: range, width: size.width, height: size.height, layerCount: state.layerInfos.count)
    }

    /// Sends the mouse note through the same path as a MIDI keyboard (layers, drone trigger, held lights).
    private func play(_ note: UInt8?) {
        guard note != mouseNote, let p = state.processor else { return }
        if let old = mouseNote { p.handle(.noteOff(channel: 0, note: old)) }
        if let new = note { p.handle(.noteOn(channel: 0, note: new, velocity: 96)) }
        mouseNote = note
    }

    private func draw(_ ctx: GraphicsContext, _ size: CGSize, held: Set<UInt8>) {
        let k = layout(size)
        let notes = k.notes
        let whites = notes.filter { !Self.isBlack($0) }
        let barH = KeyboardLayout.barHeight
        let layers = state.layerInfos
        let keyH = k.keyHeight, w = k.whiteWidth, keyTop = k.keyTop, barTop = k.barTop
        var x: [UInt8: CGFloat] = [:]
        for n in notes { x[n] = k.x(of: n).map { CGFloat($0) } }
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
