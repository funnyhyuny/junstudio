import AVFoundation
import JunStudioCore

/// One loaded instrument layer: AU → EQ (4 bands) → fader → buses and sends.
@MainActor final class LayerSlot {
    let id: Int
    let patchName: String
    let layerIndex: Int
    let category: SoundCategory
    let isBackup: Bool
    let spec: LayerSpec
    let unit: AVAudioUnit
    let eq: AVAudioUnitEQ
    let fader = AVAudioMixerNode()
    let sender: MIDISender?

    var connected = false
    var buttons = [false, false, false]
    var volumeDb: Double
    /// Destination input buses on the shared mixers, filled when connected.
    var sendBuses: [ObjectIdentifier: AVAudioNodeBus] = [:]

    init(id: Int, patchName: String, layerIndex: Int, category: SoundCategory, isBackup: Bool, spec: LayerSpec, unit: AVAudioUnit) {
        self.id = id
        self.patchName = patchName
        self.layerIndex = layerIndex
        self.category = category
        self.isBackup = isBackup
        self.spec = spec
        self.unit = unit
        self.volumeDb = spec.volumeDb
        self.eq = AVAudioUnitEQ(numberOfBands: 4)
        self.sender = unit.auAudioUnit.scheduleMIDIEventBlock.map(MIDISender.init)
        configureEQ()
    }

    /// Band 0 high-pass (LOW CUT / patch low cut), 1 BRIGHT, 2 SOFT, 3 AIR.
    private func configureEQ() {
        let b = eq.bands
        b[0].filterType = .highPass; b[0].frequency = 200; b[0].bypass = true
        b[1].filterType = .highShelf; b[1].frequency = 4000; b[1].gain = 4; b[1].bypass = true
        b[2].filterType = .highShelf; b[2].frequency = 3000; b[2].gain = -4; b[2].bypass = true
        b[3].filterType = .highShelf; b[3].frequency = 10000; b[3].gain = 3; b[3].bypass = true
    }

    func applyEQ(patchLowCutHz: Double?) {
        let names = spec.buttons
        func on(_ n: String) -> Bool { names.indices.contains { names[$0] == n && buttons[$0] } }
        let lowCut = on("LOW CUT")
        if lowCut || patchLowCutHz != nil {
            eq.bands[0].frequency = Float(max(patchLowCutHz ?? 0, lowCut ? 200 : 0))
            eq.bands[0].bypass = false
        } else {
            eq.bands[0].bypass = true
        }
        eq.bands[1].bypass = !on("BRIGHT")
        eq.bands[2].bypass = !on("SOFT")
        eq.bands[3].bypass = !on("AIR")
    }

    func isOn(_ name: String) -> Bool { spec.buttons.indices.contains { spec.buttons[$0] == name && buttons[$0] } }
}

struct SongRig {
    let songIndex: Int
    /// Layers per part. Parts using the same patch share slot objects.
    let slots: [[LayerSlot]]
}
