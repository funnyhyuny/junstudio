import JunStudioCore
import SwiftUI

/// ③ Six fixed layer channels (spec 5.6.3 ③). Empty rows are dimmed and marked EMPTY.
struct LayerStrips: View {
    @Bindable var state: AppState

    var body: some View {
        HStack(spacing: Theme.gap) {
            ForEach(0..<6, id: \.self) { i in
                if state.layerInfos.indices.contains(i) {
                    LayerChannel(state: state, index: i, info: state.layerInfos[i])
                } else {
                    EmptyChannel(index: i)
                }
            }
        }
    }
}

struct EmptyChannel: View {
    let index: Int
    var body: some View {
        RegionPanel(title: "L\(index + 1)") {
            Spacer()
            Text("EMPTY").font(Theme.label).tracking(1).foregroundStyle(Theme.textDim).frame(maxWidth: .infinity)
            Text("비어 있음").font(Theme.koLabel).foregroundStyle(Theme.textDim).frame(maxWidth: .infinity)
            Spacer()
        }
        .opacity(0.35)
        .accessibilityElement(children: .combine)
    }
}

struct LayerChannel: View {
    @Bindable var state: AppState
    let index: Int
    let info: LayerInfo

    var body: some View {
        let color = Theme.color(info.category)
        RegionPanel {
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 3).fill(color).frame(width: 10, height: 22)
                VStack(alignment: .leading, spacing: 0) {
                    Text("L\(index + 1)").font(Theme.value).foregroundStyle(Theme.textMuted)
                    Text(info.name).font(.system(size: 14, weight: .semibold)).foregroundStyle(color).lineLimit(1)
                }
                Spacer(minLength: 0)
                if info.isBackup {
                    Text("BACKUP").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.bg)
                        .padding(.horizontal, 5).padding(.vertical, 2).background(Capsule().fill(Theme.warn))
                        .accessibilityLabel("비상 소리 사용 중")
                }
            }
            HStack(alignment: .top, spacing: 8) {
                VStack(spacing: 8) {
                    ForEach(0..<3, id: \.self) { b in
                        ToggleKey(title: info.buttonTitles[b], on: state.buttons.indices.contains(index) && state.buttons[index][b],
                                  color: color, enabled: info.buttonEnabled[b], width: 84) {
                            state.toggleButton(layer: index, index: b)
                        }
                    }
                }
                Spacer(minLength: 0)
                Fader(db: state.layerVolumes.indices.contains(index) ? state.layerVolumes[index] : info.defaultDb,
                      defaultDb: info.defaultDb, color: color, height: 300, label: "L\(index + 1) \(info.name) 볼륨") {
                    state.setLayerVolume(index, $0)
                }
                TimelineView(.periodic(from: .now, by: 1.0 / 30)) { _ in
                    LedMeter(levelDb: state.engine.meters.level(info.slotID)).frame(height: 300)
                }
            }
            Text(String(format: "%.1f dB", state.layerVolumes.indices.contains(index) ? state.layerVolumes[index] : info.defaultDb))
                .font(Theme.value).foregroundStyle(Theme.textMuted).frame(maxWidth: .infinity, alignment: .trailing)
        }
    }
}
