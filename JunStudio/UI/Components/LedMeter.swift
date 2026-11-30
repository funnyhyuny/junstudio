import SwiftUI

/// Column of round LED dots in the strip colour. Top dot turns red on clip.
struct LedMeter: View {
    let levelDb: Float
    var clipped = false
    var segments = 20
    var width: CGFloat = 6
    var color: Color = Theme.ok

    var body: some View {
        Canvas { ctx, size in
            let d = min(size.width, size.height / CGFloat(segments + 1) * 0.7)
            let step = size.height / CGFloat(segments + 1)
            let x = (size.width - d) / 2
            ctx.fill(Path(ellipseIn: CGRect(x: x, y: (step - d) / 2, width: d, height: d)), with: .color(clipped ? Theme.danger : Theme.unlit))
            for i in 0..<segments {
                let segDb = -60 + Float(i + 1) * 60 / Float(segments)
                let y = size.height - CGFloat(i + 1) * step + (step - d) / 2
                let on = levelDb >= segDb - 60 / Float(segments)
                let rect = CGRect(x: x, y: y, width: d, height: d)
                if on {
                    var glow = ctx
                    glow.addFilter(.shadow(color: color.opacity(0.8), radius: d / 1.5))
                    glow.fill(Path(ellipseIn: rect), with: .color(color))
                } else {
                    ctx.fill(Path(ellipseIn: rect), with: .color(Theme.unlit))
                }
            }
        }
        .frame(width: width)
        .accessibilityHidden(true)
    }
}
