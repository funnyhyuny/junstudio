import AppKit
import JunStudioCore
import SwiftUI

/// Macro knob (spec 5.6.3 ②): 64 pt, 270° LED ring, drag/⌥ fine/scroll/double-click reset,
/// pickup ghost dot with dashed ring, MIDI Learn context menu.
struct Knob: View {
    let label: String
    let koLabel: String
    let value: Double
    let defaultValue: Double
    let color: Color
    var pickupDot: Double?
    var learning = false
    var ccLabel: String?
    var onChange: (Double) -> Void
    var onLearn: (() -> Void)?

    @State private var dragStart: Double?
    @State private var flash = false
    @State private var blink = false
    @State private var scrollMonitor: Any?
    /// Latest value for the scroll monitor; the monitor closure outlives one body evaluation.
    @State private var live = LiveValue()

    static let size: CGFloat = 64
    private static let startAngle = 135.0, sweep = 270.0

    var body: some View {
        VStack(spacing: 6) {
            Canvas { ctx, size in draw(ctx, size) }
                .frame(width: Self.size, height: Self.size)
                .contentShape(Circle())
                .gesture(drag)
                .onTapGesture(count: 2) { onChange(defaultValue) }
                .onHover { hovering in hovering ? installScroll() : removeScroll() }
                .contextMenu { if let onLearn { Button("MIDI Learn", action: onLearn) } }
            DualLabel(en: label, ko: koLabel, cc: ccLabel)
            Text("\(Int((value * 100).rounded()))%").font(Theme.value).foregroundStyle(Theme.text)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label) \(koLabel)")
        .accessibilityValue("\(Int((value * 100).rounded())) 퍼센트")
        .accessibilityAdjustableAction { dir in
            onChange(min(max(value + (dir == .increment ? 0.05 : -0.05), 0), 1))
        }
        .onChange(of: pickupDot == nil) { wasCaught, caught in
            guard !wasCaught, caught else { return }
            flash = true
            Task { try? await Task.sleep(for: .milliseconds(180)); flash = false }
        }
        .task(id: learning) {
            blink = false
            while learning && !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(300))
                blink.toggle()
            }
            blink = false
        }
        .onChange(of: value) { _, v in live.value = v }
        .onDisappear(perform: removeScroll)
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 1)
            .onChanged { g in
                let start = dragStart ?? value
                if dragStart == nil { dragStart = value }
                onChange(knobValue(start: start, dragDeltaY: -g.translation.height,
                                   fine: NSEvent.modifierFlags.contains(.option)))
            }
            .onEnded { _ in dragStart = nil }
    }

    private func installScroll() {
        guard scrollMonitor == nil else { return }
        let live = self.live
        live.value = value
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { e in
            let fine = e.modifierFlags.contains(.option)
            let v = knobValue(start: live.value, dragDeltaY: e.scrollingDeltaY * (e.hasPreciseScrollingDeltas ? 1 : 8), fine: fine)
            live.value = v
            onChange(v)
            return nil
        }
    }

    private func removeScroll() {
        if let m = scrollMonitor { NSEvent.removeMonitor(m) }
        scrollMonitor = nil
    }

    private func angle(_ v: Double) -> Angle { .degrees(Self.startAngle + Self.sweep * v) }

    private func draw(_ ctx: GraphicsContext, _ size: CGSize) {
        let c = CGPoint(x: size.width / 2, y: size.height / 2)
        let r = size.width / 2 - 4
        let pending = pickupDot != nil
        let ringStyle = StrokeStyle(lineWidth: 4, lineCap: .round, dash: pending ? [3, 4] : [])
        var track = Path()
        track.addArc(center: c, radius: r, startAngle: angle(0), endAngle: angle(1), clockwise: false)
        ctx.stroke(track, with: .color(Theme.border), style: ringStyle)
        var lit = Path()
        lit.addArc(center: c, radius: r, startAngle: angle(0), endAngle: angle(value), clockwise: false)
        let ringColor = flash ? Theme.text : (learning && blink ? Theme.text : color)
        ctx.stroke(lit, with: .color(ringColor), style: ringStyle)
        let body = Path(ellipseIn: CGRect(x: c.x - r + 8, y: c.y - r + 8, width: 2 * (r - 8), height: 2 * (r - 8)))
        ctx.fill(body, with: .color(Theme.panelRaised))
        ctx.stroke(body, with: .color(Theme.border), lineWidth: 1)
        var pointer = Path()
        let a = angle(value).radians
        pointer.move(to: CGPoint(x: c.x + cos(a) * (r - 22), y: c.y + sin(a) * (r - 22)))
        pointer.addLine(to: CGPoint(x: c.x + cos(a) * (r - 10), y: c.y + sin(a) * (r - 10)))
        ctx.stroke(pointer, with: .color(Theme.text), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
        if let dot = pickupDot {
            let da = angle(min(max(dot, 0), 1)).radians
            let p = CGPoint(x: c.x + cos(da) * r, y: c.y + sin(da) * r)
            ctx.fill(Path(ellipseIn: CGRect(x: p.x - 3.5, y: p.y - 3.5, width: 7, height: 7)), with: .color(color.opacity(0.45)))
        }
    }
}

@MainActor final class LiveValue { var value = 0.0 }
