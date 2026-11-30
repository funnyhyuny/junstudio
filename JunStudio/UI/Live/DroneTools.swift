import JunStudioCore
import SwiftUI

/// ⑥ DRONE TOOLS knobs and ⑦ the 12-key drone pad (spec 5.6.3 ⑥⑦).
struct DroneTools: View {
    @Bindable var state: AppState

    private static let black: [PitchClass?] = [.cSharp, .dSharp, nil, .fSharp, .gSharp, .aSharp, nil, nil]
    private static let white: [PitchClass] = [.c, .d, .e, .f, .g, .a, .b]

    var body: some View {
        RegionPanel(title: "DRONE TOOLS", koTitle: "드론 도구") {
            HStack(alignment: .top, spacing: 16) {
                HStack(spacing: 6) {
                    knob("Shimmer", "시머", \.shimmer)
                    knob("Cutoff", "밝기", \.cutoff)
                    knob("Intervals", "음정 쌓기", \.intervals)
                    knob("Layer 2", "세트 섞기", \.layer2)
                }
                Spacer(minLength: 0)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Spacer().frame(width: DronePad.size / 2)
                        ForEach(0..<Self.black.count - 1, id: \.self) { i in
                            if let k = Self.black[i] { pad(k) } else { Spacer().frame(width: DronePad.size) }
                        }
                    }
                    HStack(spacing: 6) {
                        ForEach(Self.white, id: \.self) { pad($0) }
                        DronePad(title: "OFF", lit: false, enabled: state.droneAvailable) { state.playDrone(nil) }
                    }
                }
            }
        }
    }

    private func knob(_ en: String, _ ko: String, _ path: WritableKeyPath<DroneState, Double>) -> some View {
        Knob(label: en, koLabel: ko, value: state.drone[keyPath: path], defaultValue: DroneState()[keyPath: path],
             color: Theme.droneColor, onChange: { v in
                 var d = state.drone
                 d[keyPath: path] = v
                 state.setDrone(d)
             })
            .frame(width: 92)
    }

    private func pad(_ k: PitchClass) -> some View {
        let fading = state.droneFading
        let lit = state.drone.key == k || fading?.from == k || fading?.to == k
        let songKey = state.currentSong.map { soundingKey(song: $0, transpose: state.transpose) } == k
        return DronePad(title: k.name, lit: lit, songKey: songKey, enabled: state.droneAvailable) { state.playDrone(k) }
    }
}
