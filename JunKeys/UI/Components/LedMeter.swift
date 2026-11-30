import SwiftUI

/// Segmented level meter. Top LED turns red on clip.
struct LedMeter: View {
    let levelDb: Float
    var clipped = false
    var segments = 20
    var width: CGFloat = 8

    var body: some View {
        Canvas { ctx, size in
            let gap: CGFloat = 2
            let h = (size.height - gap * CGFloat(segments)) / CGFloat(segments + 1)
            let clipRect = CGRect(x: 0, y: 0, width: size.width, height: h)
            ctx.fill(Path(roundedRect: clipRect, cornerRadius: 1), with: .color(clipped ? Theme.danger : Theme.border))
            for i in 0..<segments {
                let segDb = -60 + Float(i + 1) * 60 / Float(segments)
                let y = size.height - CGFloat(i + 1) * (h + gap)
                let on = levelDb >= segDb - 60 / Float(segments)
                let c: Color = segDb > -3 ? Theme.danger : segDb > -12 ? Theme.warn : Theme.ok
                ctx.fill(Path(roundedRect: CGRect(x: 0, y: y, width: size.width, height: h), cornerRadius: 1),
                         with: .color(on ? c : Theme.border))
            }
        }
        .frame(width: width)
        .accessibilityHidden(true)
    }
}
