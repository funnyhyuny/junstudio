import AppKit
import JunStudioCore
import SwiftUI

/// Knob (spec 5.6.3 ②): 270° ring of LED dots, drag/⌥ fine/scroll/double-click reset,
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
    var size: CGFloat = 64
    var showValue = true
    /// Replaces the percentage under the label.
    var valueText: String?
    var onChange: (Double) -> Void
    var onLearn: (() -> Void)?

    @State private var dragStart: Double?
    @State private var flash = false
    @State private var blink = false
    @State private var scrollMonitor: Any?
    /// Latest value for the scroll monitor; the monitor closure outlives one body evaluation.
    @State private var live = LiveValue()

    private static let startAngle = 135.0, sweep = 270.0

    var body: some View {
        VStack(spacing: 6) {
            Canvas { ctx, size in draw(ctx, size) }
                .frame(width: size, height: size)
                .contentShape(Circle())
                .gesture(drag)
                .onTapGesture(count: 2) { onChange(defaultValue) }
                .onHover { hovering in hovering ? installScroll() : removeScroll() }
                .contextMenu { if let onLearn { Button("MIDI Learn", action: onLearn) } }
            DualLabel(en: label, ko: koLabel, cc: ccLabel)
            if showValue {
                Text(valueText ?? "\(Int((value * 100).rounded()))%").font(Theme.value).foregroundStyle(Theme.textMuted)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label) \(koLabel)")
        .accessibilityValue(valueText ?? "\(Int((value * 100).rounded())) 퍼센트")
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
        let r = size.width / 2 - 3
        let dot = max(2.5, size.width / 22)
        let pending = pickupDot != nil
        let ringColor = flash ? Theme.text : (learning && blink ? Theme.text : color)
        // LED dots along the 270° arc; lit up to the value.
        let count = 21
        for i in 0..<count {
            let t = Double(i) / Double(count - 1)
            let a = angle(t).radians
            let p = CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r)
            let rect = CGRect(x: p.x - dot / 2, y: p.y - dot / 2, width: dot, height: dot)
            let on = t <= value + 0.001
            if on {
                var glow = ctx
                glow.addFilter(.shadow(color: ringColor.opacity(0.8), radius: dot))
                glow.fill(Path(ellipseIn: rect), with: .color(ringColor.opacity(pending ? 0.4 : 1)))
            } else {
                ctx.fill(Path(ellipseIn: rect), with: .color(Theme.unlit))
            }
        }
        // Knob body: dark cap with a soft top highlight.
        let br = r - dot - 4
        let bodyRect = CGRect(x: c.x - br, y: c.y - br, width: 2 * br, height: 2 * br)
        var shadowed = ctx
        shadowed.addFilter(.shadow(color: .black.opacity(0.7), radius: 3, y: 2))
        shadowed.fill(Path(ellipseIn: bodyRect), with: .linearGradient(
            Gradient(colors: [Color(hex: 0x3A3A3D), Color(hex: 0x111112)]),
            startPoint: CGPoint(x: c.x, y: bodyRect.minY), endPoint: CGPoint(x: c.x, y: bodyRect.maxY)))
        ctx.stroke(Path(ellipseIn: bodyRect), with: .color(.black), lineWidth: 1)
        var pointer = Path()
        let a = angle(value).radians
        pointer.move(to: CGPoint(x: c.x + cos(a) * br * 0.35, y: c.y + sin(a) * br * 0.35))
        pointer.addLine(to: CGPoint(x: c.x + cos(a) * br * 0.9, y: c.y + sin(a) * br * 0.9))
        ctx.stroke(pointer, with: .color(ringColor), style: StrokeStyle(lineWidth: 2, lineCap: .round))
        if let pd = pickupDot {
            let da = angle(min(max(pd, 0), 1)).radians
            let p = CGPoint(x: c.x + cos(da) * r, y: c.y + sin(da) * r)
            ctx.stroke(Path(ellipseIn: CGRect(x: p.x - dot, y: p.y - dot, width: 2 * dot, height: 2 * dot)), with: .color(Theme.text), lineWidth: 1)
        }
    }
}

@MainActor final class LiveValue { var value = 0.0 }
