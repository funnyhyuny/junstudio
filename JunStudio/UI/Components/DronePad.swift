import SwiftUI

/// One drone key pad (spec 5.6.3 ⑦): blank square that glows while playing, note name under it,
/// dot for the song key.
struct DronePad: View {
    let title: String
    let lit: Bool
    var songKey = false
    var enabled = true
    let action: () -> Void

    static let size: CGFloat = 40

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                ZStack(alignment: .bottom) {
                    ButtonFace(on: lit, color: Theme.droneColor, width: Self.size, height: Self.size)
                    if songKey {
                        Circle().fill(lit ? Theme.text : Theme.droneColor).frame(width: 5, height: 5).padding(.bottom, 5)
                    }
                }
                Text(title).font(.system(size: 10, weight: .medium))
                    .foregroundStyle(enabled ? Theme.text.opacity(0.85) : Theme.textDim)
                    .frame(height: 12)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel("드론 \(title)")
        .accessibilityValue(lit ? "재생 중" : "꺼짐")
        .accessibilityHint(songKey ? "곡 키" : "")
    }
}
