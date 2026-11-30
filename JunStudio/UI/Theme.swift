import JunStudioCore
import SwiftUI

/// Colour tokens and type sizes from spec 5.6.4. Views use only these.
enum Theme {
    static let bg = Color(hex: 0x0B0D10)
    static let panel = Color(hex: 0x15181D)
    static let panelRaised = Color(hex: 0x1C2027)
    static let border = Color(hex: 0x2A2F38)
    static let text = Color(hex: 0xF2F4F7)
    static let textMuted = Color(hex: 0x9AA3AF)
    static let textDim = Color(hex: 0x5B6470)
    static let ok = Color(hex: 0x22C55E)
    static let warn = Color(hex: 0xFACC15)
    static let danger = Color(hex: 0xEF4444)
    static let droneColor = Color(hex: 0xB8E1FF)
    static let masterColor = Color(hex: 0xE5E7EB)

    static func color(_ c: SoundCategory) -> Color {
        switch c {
        case .piano: Color(hex: 0xF5B544)
        case .ep: Color(hex: 0x3ED6B0)
        case .organ: Color(hex: 0xD98A52)
        case .strings: Color(hex: 0xF2879B)
        case .pad: Color(hex: 0xA78BFA)
        case .arp: Color(hex: 0xE879F9)
        case .synthLead: Color(hex: 0x5AB0FF)
        case .synthBass: Color(hex: 0xA3E635)
        case .drone: droneColor
        }
    }

    static func status(_ s: StatusLevel) -> Color {
        switch s { case .ok: ok; case .warn: warn; case .danger: danger }
    }

    static let songTitle = Font.system(size: 28, weight: .semibold)
    static let hud = Font.system(size: 40, weight: .semibold)
    static let label = Font.system(size: 13, weight: .semibold)
    static let koLabel = Font.system(size: 11)
    static let value = Font.system(size: 12, design: .monospaced)
    static let gap: CGFloat = 8
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

/// English label (13 pt caps) over Korean label (11 pt muted).
struct DualLabel: View {
    let en: String
    let ko: String
    var cc: String?

    var body: some View {
        VStack(spacing: 1) {
            HStack(spacing: 4) {
                Text(en.uppercased()).font(Theme.label).tracking(0.5).foregroundStyle(Theme.text)
                if let cc { Text(cc).font(.system(size: 9, design: .monospaced)).foregroundStyle(Theme.textMuted) }
            }
            Text(ko).font(Theme.koLabel).foregroundStyle(Theme.textMuted)
        }
        .lineLimit(1)
    }
}
