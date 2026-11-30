import JunStudioCore
import SwiftUI

/// ② Eight macro knobs, 1:1 with hardware knobs 1...8 (spec 5.6.3 ②).
struct MacroRow: View {
    @Bindable var state: AppState

    static let knobs: [(en: String, ko: String, color: Color)] = [
        ("Piano Tone", "피아노 톤", Theme.color(.piano)),
        ("Piano Verb", "피아노 리버브", Theme.color(.piano)),
        ("Pad Verb", "패드 리버브", Theme.color(.pad)),
        ("Shimmer", "시머", Theme.color(.pad)),
        ("Delay 1", "딜레이 1", Theme.color(.synthLead)),
        ("Delay 2", "딜레이 2", Theme.color(.synthLead)),
        ("Compressor", "컴프레서", Theme.masterColor),
        ("Synth Tone", "신스 톤", Theme.color(.arp)),
    ]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(0..<8, id: \.self) { i in
                let k = Self.knobs[i]
                Knob(label: k.en, koLabel: k.ko, value: state.knobs[i],
                     defaultValue: state.currentPatch?.knobDefault(i + 1) ?? 0.5, color: k.color,
                     pickupDot: state.pickupDots[i], learning: state.learningTarget == .macro(i + 1),
                     ccLabel: ccLabel(i + 1), onChange: { state.setKnob(i + 1, $0) },
                     onLearn: state.locked ? nil : { state.startLearning(.macro(i + 1)) })
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 10).fill(Theme.panel))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.border))
    }

    private func ccLabel(_ knob: Int) -> String? {
        guard let b = state.settings.bindings.first(where: { $0.target == .macro(knob) }) else { return nil }
        switch b.source {
        case let .cc(_, n): return "CC \(n)"
        case let .note(_, n): return "N \(n)"
        }
    }
}
