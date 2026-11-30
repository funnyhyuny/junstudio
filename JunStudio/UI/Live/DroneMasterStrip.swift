import JunStudioCore
import SwiftUI

/// ④ DRONE and MASTER strips (spec 5.6.3 ④). Master uses neutral white; red is for warnings only.
struct DroneMasterStrip: View {
    @Bindable var state: AppState

    var body: some View {
        HStack(spacing: Theme.gap) {
            RegionPanel(title: "DRONE", koTitle: "드론") {
                ToggleKey(title: "SET A", on: state.drone.set == .a, color: Theme.droneColor, width: 100) { setDrone { $0.set = .a } }
                ToggleKey(title: "SET B", on: state.drone.set == .b, color: Theme.droneColor, width: 100) { setDrone { $0.set = .b } }
                ToggleKey(title: "LOW CUT", on: state.drone.lowCut, color: Theme.droneColor, width: 100) { setDrone { $0.lowCut.toggle() } }
                Fader(db: faderDb(position: state.drone.volume), defaultDb: faderDb(position: 0.8), color: Theme.droneColor,
                      height: 230, label: "드론 볼륨") { db in setDrone { $0.volume = faderPosition(db: db) } }
                    .frame(maxWidth: .infinity)
            }
            RegionPanel(title: "MASTER", koTitle: "마스터") {
                ToggleKey(title: "MONO", on: state.mono, color: Theme.masterColor, width: 100) { state.setMasterOptions(mono: !state.mono) }
                ToggleKey(title: "BAND", on: state.band, color: Theme.masterColor, width: 100) { state.setMasterOptions(band: !state.band) }
                ToggleKey(title: "DIM", on: state.dim, color: Theme.masterColor, width: 100) { state.setMasterOptions(dim: !state.dim) }
                Fader(db: faderDb(position: state.masterVolume), defaultDb: faderDb(position: 0.8), color: Theme.masterColor,
                      height: 230, label: "마스터 볼륨") { db in state.setMasterOptions(volume: faderPosition(db: db)) }
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private func setDrone(_ change: (inout DroneState) -> Void) {
        var d = state.drone
        change(&d)
        state.setDrone(d)
    }
}
