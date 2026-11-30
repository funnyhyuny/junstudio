import JunStudioCore
import SwiftUI

/// Vertical fader (spec 5.6.3 ③): dark slot + cap with a colour line, tick at 0 dB, drag, double-click reset.
struct Fader: View {
    let db: Double
    let defaultDb: Double
    let color: Color
    var height: CGFloat = 260
    var label = "Volume"
    var onChange: (Double) -> Void

    @State private var dragStart: Double?
    static let width: CGFloat = 34

    var body: some View {
        Canvas { ctx, size in
            // Dark slot, no fill: position reads from the cap, like a hardware fader.
            let track = CGRect(x: size.width / 2 - 3, y: 10, width: 6, height: size.height - 20)
            ctx.fill(Path(roundedRect: track, cornerRadius: 2), with: .color(.black))
            ctx.stroke(Path(roundedRect: track, cornerRadius: 2), with: .color(Theme.unlit), lineWidth: 1)
            let pos = faderPosition(db: db)
            let y = track.maxY - track.height * pos
            let zero = track.maxY - track.height * 0.75
            var tick = Path()
            tick.move(to: CGPoint(x: 2, y: zero)); tick.addLine(to: CGPoint(x: 8, y: zero))
            tick.move(to: CGPoint(x: size.width - 8, y: zero)); tick.addLine(to: CGPoint(x: size.width - 2, y: zero))
            ctx.stroke(tick, with: .color(Theme.textDim), lineWidth: 1)
            let cap = CGRect(x: 4, y: y - 12, width: size.width - 8, height: 24)
            var shadowed = ctx
            shadowed.addFilter(.shadow(color: .black.opacity(0.8), radius: 3, y: 2))
            shadowed.fill(Path(roundedRect: cap, cornerRadius: 2), with: .linearGradient(
                Gradient(colors: [Color(hex: 0x4A4A4D), Color(hex: 0x1E1E20)]),
                startPoint: CGPoint(x: 0, y: cap.minY), endPoint: CGPoint(x: 0, y: cap.maxY)))
            ctx.stroke(Path(roundedRect: cap, cornerRadius: 2), with: .color(.black), lineWidth: 1)
            var line = Path()
            line.move(to: CGPoint(x: cap.minX + 3, y: y)); line.addLine(to: CGPoint(x: cap.maxX - 3, y: y))
            ctx.stroke(line, with: .color(color), lineWidth: 2)
        }
        .frame(width: Self.width, height: height)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 1)
            .onChanged { g in
                let start = dragStart ?? faderPosition(db: db)
                if dragStart == nil { dragStart = start }
                let p = min(max(start - g.translation.height / (height - 16), 0), 1)
                onChange(faderDb(position: p))
            }
            .onEnded { _ in dragStart = nil })
        .onTapGesture(count: 2) { onChange(defaultDb) }
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(db <= -60 ? "꺼짐" : String(format: "%.1f dB", db))
        .accessibilityAdjustableAction { dir in
            onChange(faderDb(position: min(max(faderPosition(db: db) + (dir == .increment ? 0.03 : -0.03), 0), 1)))
        }
    }
}
