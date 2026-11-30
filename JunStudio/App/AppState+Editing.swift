import Foundation
import JunStudioCore

/// Setlist, settings, MIDI Learn list and calibration edits used by the panels (spec 5.6.7).
extension AppState {
    // MARK: Songs

    func addSong(title: String) {
        guard !locked else { return }
        setList.songs.append(.template(title: title))
        upcoming = setList.upcoming(after: cursor)
        saveSetList()
    }

    func deleteSong(at i: Int) async {
        guard !locked, setList.songs.indices.contains(i) else { return }
        let wasCurrent = i == cursor.song
        setList.songs.remove(at: i)
        if i < cursor.song { cursor.song -= 1 }
        cursor = setList.clamp(cursor)
        saveSetList()
        if wasCurrent { await reloadCurrent() } else { upcoming = setList.upcoming(after: cursor) }
        saveSession()
    }

    /// Reorders songs; the cursor stays on the same song.
    func moveSongs(from source: IndexSet, to destination: Int) {
        guard !locked else { return }
        var order = Array(setList.songs.indices)
        order.move(fromOffsets: source, toOffset: destination)
        setList.songs = order.map { setList.songs[$0] }
        if let newIndex = order.firstIndex(of: cursor.song) { cursor.song = newIndex }
        upcoming = setList.upcoming(after: cursor)
        saveSetList()
        saveSession()
    }

    func updateSong(_ i: Int, _ change: (inout Song) -> Void) {
        guard !locked, setList.songs.indices.contains(i) else { return }
        change(&setList.songs[i])
        if i == cursor.song, let song = currentSong { engine.setTempo(song.tempo) }
        upcoming = setList.upcoming(after: cursor)
        saveSetList()
    }

    // MARK: Parts

    func addPart(song i: Int, name: String) {
        guard !locked, setList.songs.indices.contains(i) else { return }
        let patch = setList.songs[i].parts.last?.patch ?? library.all.first?.name ?? ""
        setList.songs[i].parts.append(Part(name: name, patch: patch))
        upcoming = setList.upcoming(after: cursor)
        saveSetList()
    }

    func renamePart(song i: Int, part p: Int, to name: String) {
        guard !locked, setList.songs.indices.contains(i), setList.songs[i].parts.indices.contains(p) else { return }
        setList.songs[i].parts[p].name = name
        upcoming = setList.upcoming(after: cursor)
        saveSetList()
    }

    func deletePart(song i: Int, part p: Int) async {
        guard !locked, setList.songs.indices.contains(i), setList.songs[i].parts.indices.contains(p) else { return }
        setList.songs[i].parts.remove(at: p)
        if i == cursor.song, p < cursor.part { cursor.part -= 1 }
        cursor = setList.clamp(cursor)
        saveSetList()
        if i == cursor.song { await reloadCurrent() }
        saveSession()
    }

    func movePart(song i: Int, from source: IndexSet, to destination: Int) async {
        guard !locked, setList.songs.indices.contains(i) else { return }
        var order = Array(setList.songs[i].parts.indices)
        order.move(fromOffsets: source, toOffset: destination)
        setList.songs[i].parts = order.map { setList.songs[i].parts[$0] }
        if i == cursor.song, let newIndex = order.firstIndex(of: cursor.part) { cursor.part = newIndex }
        saveSetList()
        if i == cursor.song { await reloadCurrent() }
    }

    func setPartPatch(song i: Int, part p: Int, patch: String) async {
        guard !locked, setList.songs.indices.contains(i), setList.songs[i].parts.indices.contains(p) else { return }
        setList.songs[i].parts[p].patch = patch
        setList.songs[i].parts[p].overrides = PartOverrides()
        saveSetList()
        if i == cursor.song { await reloadCurrent() }
    }

    /// Jumps straight to a position (stress test loop, future setlist taps).
    func jump(to c: SetCursor) async {
        let target = setList.clamp(c)
        let songChanged = target.song != cursor.song
        cursor = target
        if songChanged {
            transpose = 0
            guard await switchSong() else { return }
        }
        activatePart()
        saveSession()
    }

    /// Reloads the current song's rig (its patch list changed) and re-activates the part.
    func reloadCurrent() async {
        guard await switchSong() else { return }
        activatePart()
    }

    // MARK: Settings

    /// Applies the fields the settings sheet edits. MIDI Learn bindings and the touch curve
    /// are saved by their own actions and are never overwritten by the sheet's draft.
    func applySettings(_ new: AppSettings) async {
        guard !locked else { return }
        let audioChanged = new.bufferFrames != settings.bufferFrames || new.sampleRate != settings.sampleRate
            || new.outputDeviceUID != settings.outputDeviceUID
        settings.outputDeviceUID = new.outputDeviceUID
        settings.bufferFrames = new.bufferFrames
        settings.sampleRate = new.sampleRate
        settings.bandLowCutHz = new.bandLowCutHz
        settings.keyboardKeys = new.keyboardKeys
        settings.droneTrigger = new.droneTrigger
        saveSettings()
        setMasterOptions()
        if audioChanged {
            do {
                try engine.applyAudio(settings: settings)
                drones?.resumeAfterEngineRestart()
            } catch { report("오디오 설정을 적용하지 못했어요") }
            refreshOutput()
        }
    }

    func setBindingMode(at i: Int, _ mode: KnobMode) {
        guard !locked, settings.bindings.indices.contains(i) else { return }
        settings.bindings[i].mode = mode
        saveSettings()
    }

    func deleteBinding(at i: Int) {
        guard !locked, settings.bindings.indices.contains(i) else { return }
        settings.bindings.remove(at: i)
        saveSettings()
    }

    // MARK: Touch calibration (spec 5.2)

    func beginCalibration() {
        calibrationHits = []
        processor.captureVelocities { [weak self] v in
            Task { @MainActor in self?.calibrationHits.append(v) }
        }
    }

    func endCalibration() { processor.captureVelocities(nil) }

    /// Saves the curve when the soft/hard range is wide enough. Returns false otherwise (settings unchanged).
    @discardableResult func finishCalibration(soft: [UInt8], hard: [UInt8]) -> Bool {
        endCalibration()
        let map = VelocityMap.calibrate(soft: soft, hard: hard)
        guard map != VelocityMap() else { return false }
        settings.velocity = map
        saveSettings()
        return true
    }
}
