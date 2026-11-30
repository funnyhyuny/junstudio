import JunStudioCore
import SwiftUI

/// Vertical fader (spec 5.6.3 ③): 260 pt, tick at 0 dB, drag, double-click reset.
struct Fader: View {
    let db: Double
    let defaultDb: Double
    let color: Color
    var height: CGFloat = 260
    var label = "Volume"
    var onChange: (Double) -> Void

    @State private var dragStart: Double?
    static let width: CGFloat = 36

    var body: some View {
        Canvas { ctx, size in
            let track = CGRect(x: size.width / 2 - 3, y: 8, width: 6, height: size.height - 16)
            ctx.fill(Path(roundedRect: track, cornerRadius: 3), with: .color(Theme.border))
            let pos = faderPosition(db: db)
            let y = track.maxY - track.height * pos
            ctx.fill(Path(roundedRect: CGRect(x: track.minX, y: y, width: track.width, height: track.maxY - y), cornerRadius: 3),
                     with: .color(color.opacity(0.7)))
            let zero = track.maxY - track.height * 0.75
            var tick = Path()
            tick.move(to: CGPoint(x: 4, y: zero)); tick.addLine(to: CGPoint(x: size.width - 4, y: zero))
            ctx.stroke(tick, with: .color(Theme.textMuted), lineWidth: 1)
            let cap = CGRect(x: 2, y: y - 9, width: size.width - 4, height: 18)
            ctx.fill(Path(roundedRect: cap, cornerRadius: 4), with: .color(Theme.panelRaised))
            ctx.stroke(Path(roundedRect: cap, cornerRadius: 4), with: .color(Theme.text.opacity(0.8)), lineWidth: 1)
            var line = Path()
            line.move(to: CGPoint(x: cap.minX + 5, y: y)); line.addLine(to: CGPoint(x: cap.maxX - 5, y: y))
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
