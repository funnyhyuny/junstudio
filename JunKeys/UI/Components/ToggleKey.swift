import SwiftUI

/// Layer / strip button (spec 5.6.3 ③): on = category-colour face + lit LED dot + bold text.
struct ToggleKey: View {
    let title: String
    let on: Bool
    let color: Color
    var enabled = true
    var width: CGFloat = 72
    var height: CGFloat = 36
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Circle().fill(on ? Theme.bg : Theme.border).frame(width: 6, height: 6)
                Text(enabled ? title : "—")
                    .font(.system(size: 11, weight: on ? .bold : .medium))
                    .tracking(0.3)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(on ? Theme.bg : enabled ? Theme.text : Theme.textDim)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .frame(width: width, height: height)
            .background(RoundedRectangle(cornerRadius: 6).fill(on ? color : Theme.panelRaised))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(on ? color : Theme.border, lineWidth: 1))
            .shadow(color: on ? color.opacity(0.5) : .clear, radius: 6)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(title)
        .accessibilityValue(on ? "켜짐" : "꺼짐")
    }
}
