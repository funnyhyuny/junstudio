import JunStudioCore
import SwiftUI

/// ⑥ DRONE TOOLS (spec 5.6.3 ⑥⑦): title and current key on the left, 2×2 knobs, then the 12-key pad
/// laid out like a keyboard (sharps on top) with OFF at the end.
struct DroneTools: View {
    @Bindable var state: AppState

    private static let black: [PitchClass?] = [.cSharp, .dSharp, nil, .fSharp, .gSharp, .aSharp]
    private static let white: [PitchClass] = [.c, .d, .e, .f, .g, .a, .b]
    private static let gap: CGFloat = 6

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 10) {
                Text("DRONE TOOLS").font(.system(size: 16, weight: .regular, design: .serif)).tracking(1).foregroundStyle(Theme.text)
                    .lineLimit(1).fixedSize()
                Text("드론 도구").font(Theme.koLabel).foregroundStyle(Theme.textMuted)
                Text(state.drone.key?.name ?? "OFF")
                    .font(.system(size: 26, weight: .semibold, design: .rounded))
                    .foregroundStyle(state.drone.key == nil ? Theme.textDim : Theme.droneColor)
                    .frame(width: 96, height: 44)
                    .background(RoundedRectangle(cornerRadius: 3).fill(Color(hex: 0x070707)))
                    .overlay(RoundedRectangle(cornerRadius: 3).stroke(.black))
                    .accessibilityLabel("드론 키 \(state.drone.key?.name ?? "꺼짐")")
            }
            .frame(width: 130, alignment: .leading)
            Grid(horizontalSpacing: 4, verticalSpacing: 6) {
                GridRow { knob("Shimmer", "시머", \.shimmer); knob("Cutoff", "밝기", \.cutoff) }
                GridRow { knob("Intervals", "음정 쌓기", \.intervals); knob("Layer 2", "세트 섞기", \.layer2) }
            }
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: Self.gap) {
                    Spacer().frame(width: (DronePad.size + Self.gap) / 2 - Self.gap)
                    ForEach(0..<Self.black.count, id: \.self) { i in
                        if let k = Self.black[i] { pad(k) } else { Spacer().frame(width: DronePad.size) }
                    }
                }
                HStack(spacing: Self.gap) {
                    ForEach(Self.white, id: \.self) { pad($0) }
                    DronePad(title: "OFF", lit: false, enabled: state.droneAvailable) { state.playDrone(nil) }
                }
            }
        }
        .stagePanel()
    }

    private func knob(_ en: String, _ ko: String, _ path: WritableKeyPath<DroneState, Double>) -> some View {
        Knob(label: en, koLabel: ko, value: state.drone[keyPath: path], defaultValue: DroneState()[keyPath: path],
             color: Theme.lime, size: 44, showValue: false, onChange: { v in
                 var d = state.drone
                 d[keyPath: path] = v
                 state.setDrone(d)
             })
            .frame(width: 80)
    }

    private func pad(_ k: PitchClass) -> some View {
        let fading = state.droneFading
        let lit = state.drone.key == k || fading?.from == k || fading?.to == k
        let songKey = state.currentSong.map { soundingKey(song: $0, transpose: state.transpose) } == k
        return DronePad(title: k.name, lit: lit, songKey: songKey, enabled: state.droneAvailable) { state.playDrone(k) }
    }
}
