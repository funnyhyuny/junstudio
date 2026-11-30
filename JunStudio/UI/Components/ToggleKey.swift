import SwiftUI

/// Hardware-style button (spec 5.6.3 ③): blank square face that glows in its colour when on,
/// label printed under it.
struct ToggleKey: View {
    let title: String
    let on: Bool
    let color: Color
    var enabled = true
    var width: CGFloat = 60
    var height: CGFloat = 26
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                ButtonFace(on: on, color: color, width: width, height: height)
                Text(enabled ? title.uppercased() : "")
                    .font(.system(size: 10, weight: .medium))
                    .tracking(0.3)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(Theme.text.opacity(0.85))
                    .frame(width: width + 24, height: 12)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(title)
        .accessibilityValue(on ? "켜짐" : "꺼짐")
    }
}

/// The blank button face shared by ToggleKey and the PREV / NEXT keys.
struct ButtonFace: View {
    let on: Bool
    let color: Color
    var width: CGFloat = 60
    var height: CGFloat = 26

    var body: some View {
        RoundedRectangle(cornerRadius: 3)
            .fill(on ? AnyShapeStyle(LinearGradient(colors: [color.opacity(0.95), color.opacity(0.7)], startPoint: .top, endPoint: .bottom))
                     : AnyShapeStyle(LinearGradient(colors: [Color(hex: 0x2B2B2D), Color(hex: 0x1D1D1F)], startPoint: .top, endPoint: .bottom)))
            .overlay(RoundedRectangle(cornerRadius: 3).stroke(on ? color : .black, lineWidth: 1))
            .overlay(RoundedRectangle(cornerRadius: 3).inset(by: 1).stroke(.white.opacity(on ? 0.35 : 0.06), lineWidth: 1))
            .shadow(color: on ? color.opacity(0.7) : .black.opacity(0.6), radius: on ? 7 : 1, y: on ? 0 : 1)
            .frame(width: width, height: height)
    }
}
