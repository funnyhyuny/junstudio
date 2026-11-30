import JunStudioCore
import SwiftUI

/// ④ DRONE PAD and MASTER VOLUME strips (spec 5.6.3 ④), same frame as the layer strips, in stage red.
struct DroneMasterStrip: View {
    @Bindable var state: AppState

    var body: some View {
        HStack(spacing: 0) {
            StripFrame(title: "Drone", name: "Drone Pad", color: Theme.droneColor) {
                ToggleKey(title: "Set A", on: state.drone.set == .a, color: Theme.droneColor) { setDrone { $0.set = .a } }
                Spacer()
                ToggleKey(title: "Set B", on: state.drone.set == .b, color: Theme.droneColor) { setDrone { $0.set = .b } }
                Spacer()
                ToggleKey(title: "Low Cut", on: state.drone.lowCut, color: Theme.droneColor) { setDrone { $0.lowCut.toggle() } }
            } meter: {
                Color.clear.frame(width: 6) // the engine has no separate drone level
            } fader: {
                Fader(db: faderDb(position: state.drone.volume), defaultDb: faderDb(position: 0.8), color: Theme.droneColor,
                      height: 290, label: "드론 볼륨") { db in setDrone { $0.volume = faderPosition(db: db) } }
            }
            StripFrame(title: "Master", name: "Master Volume", color: Theme.masterColor) {
                ToggleKey(title: "Mono", on: state.mono, color: Theme.masterColor) { state.setMasterOptions(mono: !state.mono) }
                Spacer()
                ToggleKey(title: "Band", on: state.band, color: Theme.masterColor) { state.setMasterOptions(band: !state.band) }
                Spacer()
                ToggleKey(title: "Dim", on: state.dim, color: Theme.masterColor) { state.setMasterOptions(dim: !state.dim) }
            } meter: {
                TimelineView(.periodic(from: .now, by: 1.0 / 30)) { _ in
                    let m = state.engine.meters.master
                    LedMeter(levelDb: max(m.l, m.r), clipped: m.clipped, color: Theme.masterColor).frame(maxHeight: .infinity)
                }
            } fader: {
                Fader(db: faderDb(position: state.masterVolume), defaultDb: faderDb(position: 0.8), color: Theme.masterColor,
                      height: 290, label: "마스터 볼륨") { db in state.setMasterOptions(volume: faderPosition(db: db)) }
            }
        }
        .stagePanel()
    }

    private func setDrone(_ change: (inout DroneState) -> Void) {
        var d = state.drone
        change(&d)
        state.setDrone(d)
    }
}
