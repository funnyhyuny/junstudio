import JunStudioCore
import SwiftUI

/// ③ Six fixed layer channels in one panel (spec 5.6.3 ③): LAYER n on top, three buttons on the left,
/// LED meter and fader on the right, sound name at the bottom. Empty layers keep their place, dimmed.
struct LayerStrips: View {
    @Bindable var state: AppState

    var body: some View {
        HStack(spacing: 0) {
            ForEach(0..<6, id: \.self) { i in
                if state.layerInfos.indices.contains(i) {
                    LayerChannel(state: state, index: i, info: state.layerInfos[i])
                } else {
                    EmptyChannel(index: i)
                }
            }
        }
        .stagePanel()
    }
}

/// Shared strip frame: coloured title, button column, meter + fader, coloured name at the bottom.
struct StripFrame<Buttons: View, Meter: View, Slider: View>: View {
    let title: String
    let name: String
    let color: Color
    var badge: String?
    @ViewBuilder var buttons: Buttons
    @ViewBuilder var meter: Meter
    @ViewBuilder var fader: Slider

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 4) {
                Text(title.uppercased()).font(.system(size: 12, weight: .medium)).foregroundStyle(color)
                Spacer(minLength: 0)
                if let badge {
                    Text(badge).font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.bg)
                        .padding(.horizontal, 4).padding(.vertical, 1).background(Capsule().fill(Theme.warn))
                        .accessibilityLabel("비상 소리 사용 중")
                }
            }
            HStack(alignment: .center, spacing: 6) {
                VStack(spacing: 0) { buttons }
                    .frame(maxHeight: .infinity)
                meter
                fader
            }
            .frame(maxHeight: .infinity)
            Text(name.uppercased()).font(.system(size: 12, weight: .medium)).foregroundStyle(color)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct EmptyChannel: View {
    let index: Int
    var body: some View {
        StripFrame(title: "Layer \(index + 1)", name: "—", color: Theme.textDim) {
            ForEach(0..<3, id: \.self) { b in
                if b > 0 { Spacer() }
                ButtonFace(on: false, color: Theme.textDim).padding(.bottom, 16)
            }
        } meter: {
            LedMeter(levelDb: -120).frame(maxHeight: .infinity)
        } fader: {
            Fader(db: -120, defaultDb: -120, color: Theme.textDim, height: 290, label: "비어 있음") { _ in }.disabled(true)
        }
        .opacity(0.4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("레이어 \(index + 1) 비어 있음")
    }
}

struct LayerChannel: View {
    @Bindable var state: AppState
    let index: Int
    let info: LayerInfo

    var body: some View {
        let color = Theme.color(info.category)
        let db = state.layerVolumes.indices.contains(index) ? state.layerVolumes[index] : info.defaultDb
        StripFrame(title: "Layer \(index + 1)", name: info.name, color: color, badge: info.isBackup ? "BACKUP" : nil) {
            ForEach(0..<3, id: \.self) { b in
                if b > 0 { Spacer() }
                ToggleKey(title: info.buttonTitles[b], on: state.buttons.indices.contains(index) && state.buttons[index][b],
                          color: color, enabled: info.buttonEnabled[b]) {
                    state.toggleButton(layer: index, index: b)
                }
            }
        } meter: {
            TimelineView(.periodic(from: .now, by: 1.0 / 30)) { _ in
                LedMeter(levelDb: state.engine.meters.level(info.slotID), color: color).frame(maxHeight: .infinity)
            }
        } fader: {
            Fader(db: db, defaultDb: info.defaultDb, color: color, height: 290, label: "레이어 \(index + 1) \(info.name) 볼륨") {
                state.setLayerVolume(index, $0)
            }
        }
    }
}
