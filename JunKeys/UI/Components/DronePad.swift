import SwiftUI

/// One drone key pad (spec 5.6.3 ⑦): 52×52, glows while playing, dot for the song key.
struct DronePad: View {
    let title: String
    let lit: Bool
    var songKey = false
    var enabled = true
    let action: () -> Void

    static let size: CGFloat = 52

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 8)
                    .fill(lit ? Theme.droneColor : Theme.panelRaised)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(lit ? Theme.droneColor : Theme.border, lineWidth: 1))
                    .shadow(color: lit ? Theme.droneColor.opacity(0.6) : .clear, radius: 8)
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(lit ? Theme.bg : enabled ? Theme.text : Theme.textDim)
                    .frame(maxHeight: .infinity)
                if songKey {
                    Circle().fill(lit ? Theme.bg : Theme.droneColor).frame(width: 6, height: 6).padding(.bottom, 6)
                }
            }
            .frame(width: Self.size, height: Self.size)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel("드론 \(title)")
        .accessibilityValue(lit ? "재생 중" : "꺼짐")
        .accessibilityHint(songKey ? "곡 키" : "")
    }
}
