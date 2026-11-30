import AVFoundation
import Foundation
import JunKeysCore
import Observation

/// The one piece of screen state (spec 5.6). Sends commands to the engine; reads meters back.
@MainActor @Observable final class AppState {
    // MARK: Observed state

    var setList = SetList(name: "", songs: [])
    var cursor = SetCursor(song: 0, part: 0)
    /// Index 0 = knob 1.
    var knobs = [Double](repeating: 0.5, count: 8)
    var pickupDots: [Double?] = Array(repeating: nil, count: 8)
    var layerVolumes: [Double] = []
    var buttons: [[Bool]] = []
    var transpose = 0
    var drone = DroneState()
    var locked = false
    var settings = AppSettings()
    var library = PatchLibrary(patches: [])
    var hud: String?
    var upcoming: Upcoming?
    var midiActive = false
    var dspLoad = 0.0
    var thermalSerious = false
    var outputName = ""
    var outputMissing = false
    var problems: [String] = []
    var masterVolume = 0.8
    var mono = false
    var band = false
    var dim = false
    var learningTarget: ControlTarget?
    var droneAvailable = false
    var layerInfos: [LayerInfo] = []
    var calibrationHits: [UInt8] = []
    var panel: Panel?

    // MARK: Dependencies

    @ObservationIgnored let store: DataStore
    @ObservationIgnored let engine: AudioEngine
    @ObservationIgnored let mapper = ControlMapper()
    @ObservationIgnored private let bundle: Bundle
    @ObservationIgnored private(set) var processor: MIDIProcessor!
    @ObservationIgnored private var midiInput: MIDIInput?
    @ObservationIgnored private var drones: DronePlayer?
    @ObservationIgnored private let power = PowerAssertion()
    @ObservationIgnored private var rig: SongRig?
    @ObservationIgnored private var timers: [Timer] = []
    @ObservationIgnored private var tapTimes: [TimeInterval] = []
    @ObservationIgnored private var hudTask: Task<Void, Never>?
    @ObservationIgnored private var expectedOutputUID: String?
    @ObservationIgnored private var configObserver: NSObjectProtocol?
    @ObservationIgnored private var started = false
    @ObservationIgnored var isStarted: Bool { started }

    private var isRealtime: Bool { if case .realtime = engine.mode { true } else { false } }

    init(dataRoot: URL = DataStore.defaultRoot, engineMode: EngineMode = .realtime, bundle: Bundle = .main) {
        store = DataStore(root: dataRoot)
        engine = AudioEngine(mode: engineMode)
        self.bundle = bundle
    }

    var currentSong: Song? { setList.songs.indices.contains(cursor.song) ? setList.songs[cursor.song] : nil }
    var currentPart: Part? { currentSong.flatMap { $0.parts.indices.contains(cursor.part) ? $0.parts[cursor.part] : nil } }
    var currentPatch: Patch? { currentPart.flatMap { library[$0.patch] } }

    // MARK: Start (spec 5.7.1)

    func start() async {
        guard !started else { return }
        started = true
        let (s, sRecovered) = store.loadRecovering(AppSettings.self, name: "settings")
        settings = s ?? AppSettings()
        if sRecovered { problems.append("설정 파일이 손상되어 복구했어요") }

        let bundled = bundle.url(forResource: "Patches", withExtension: nil) ?? store.root.appendingPathComponent("none")
        library = PatchLibrary(bundled: bundled, user: store.root.appendingPathComponent("Patches"))
        problems += library.problems

        let (list, recovered) = store.loadRecovering(SetList.self, name: "setlist")
        if recovered { problems.append(list == nil ? "셋리스트 파일이 손상되어 예시로 시작해요" : "셋리스트 파일이 손상되어 백업에서 복구했어요") }
        if let list {
            setList = list
        } else if let url = bundle.url(forResource: "example-setlist", withExtension: "json"),
                  let data = try? Data(contentsOf: url), let example = try? JSONDecoder().decode(SetList.self, from: data) {
            setList = example
            try? store.save(example, name: "setlist", backup: true)
        }

        let session = (try? store.load(Session.self, name: "session")) ?? nil
        if let session {
            cursor = setList.clamp(session.cursor)
            transpose = session.transpose
            drone = session.drone
            locked = session.locked
        } else {
            cursor = setList.clamp(cursor)
        }

        do { try engine.start(settings: settings) } catch {
            problems.append("오디오를 시작하지 못했어요: \(error.localizedDescription)")
            outputMissing = true
        }
        engine.setMaster(volume: masterVolume, mono: mono, band: band, bandHz: settings.bandLowCutHz, dim: dim)

        processor = MIDIProcessor(engine: engine, onControl: { [weak self] s, v in
            Task { @MainActor in self?.handleControl(s, v) }
        }, onDrone: { [weak self] key in
            Task { @MainActor in self?.playDrone(key) }
        })
        configureControls()

        let droneFolder = bundle.url(forResource: "Drones", withExtension: nil) ?? store.root.appendingPathComponent("none")
        let d = DronePlayer(engine: engine.engine, output: engine.droneInput, shimmer: engine.shimmerInput, folder: droneFolder, autoFade: isRealtime)
        droneAvailable = d.load()
        drones = d
        if !droneAvailable { problems.append("드론 파일이 없어요") }

        await switchSong()
        activatePart(restoringKnobs: session?.knobs)
        if drone.key != nil { drones?.play(key: drone.key, state: drone) }
        if locked { power.begin() }

        if isRealtime { startRealtimeServices() }
    }

    func configureControls() {
        mapper.bindings = settings.bindings
        mapper.screenValue = { [unowned self] t in
            switch t {
            case let .macro(k): knobs[k - 1]
            case .firstPadFader: firstPadLayer.map { faderPosition(db: layerVolumes[$0]) } ?? 0
            case .droneVolume: drone.volume
            case .masterVolume: masterVolume
            default: 0
            }
        }
        let bound = mapper.boundSources, trigger = settings.droneTrigger, velocity = settings.velocity
        processor.update {
            $0.boundSources = bound
            $0.droneTrigger = trigger
            $0.velocity = velocity
        }
    }

    private func startRealtimeServices() {
        midiInput = try? MIDIInput { [processor] e in processor?.handle(e) }
        if midiInput == nil { problems.append("MIDI 입력을 열지 못했어요") }
        refreshOutput(initial: true)
        configObserver = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine.engine, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.handleConfigurationChange() }
        }
        let fast = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tickFast() }
        }
        let slow = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tickSlow() }
        }
        timers = [fast, slow]
    }

    private func tickFast() {
        engine.tickSleep(now: ProcessInfo.processInfo.systemUptime, busy: processor.busySlots)
        let last = processor.activity.load(ordering: .relaxed)
        let now = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
        let active = last > 0 && now &- last < 150_000_000
        if active != midiActive { midiActive = active }
    }

    private func tickSlow() {
        dspLoad = engine.meters.dspLoad
        thermalSerious = ProcessInfo.processInfo.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue
    }

    // MARK: Output device (Review Focus 4)

    func refreshOutput(initial: Bool) {
        guard let out = DeviceInfo.defaultOutput() else {
            outputMissing = true
            outputName = "출력 장치 없음"
            return
        }
        let uid = DeviceInfo.uid(out)
        if initial { expectedOutputUID = settings.outputDeviceUID ?? uid }
        outputName = DeviceInfo.name(out)
        outputMissing = uid != expectedOutputUID
    }

    func handleConfigurationChange() {
        refreshOutput(initial: false)
        guard DeviceInfo.defaultOutput() != nil else { return }
        do { try engine.restart() } catch { problems.append("오디오를 다시 시작하지 못했어요") }
        if drone.key != nil { drones?.play(key: drone.key, state: drone) }
    }

    // MARK: Song and part

    func switchSong() async {
        guard let song = currentSong else { rig = nil; return }
        rig = await engine.loadRig(song: song, index: cursor.song, library: library)
        processor.armBeatOrigin()
        let next = setList.songs.indices.contains(cursor.song + 1) ? setList.songs[cursor.song + 1] : nil
        engine.release(keeping: [song] + (next.map { [$0] } ?? []))
        if let next {
            let index = cursor.song + 1, lib = library
            Task { _ = await self.engine.loadRig(song: next, index: index, library: lib) }
        }
    }

    func activatePart(restoringKnobs restored: [Double]? = nil) {
        upcoming = setList.upcoming(after: cursor)
        guard let song = currentSong, let part = currentPart, let rig else { return }
        let patch = library[part.patch] ?? Patch(name: part.patch, category: .pad, layers: [])
        if library[part.patch] == nil, !part.patch.isEmpty { problems.append("패치 없음: \(part.patch)") }
        let layers = engine.activate(part: cursor.part, rig: rig, patch: patch, overrides: part.overrides, globalTranspose: transpose)
        knobs = restored?.count == 8 ? restored! : (1...8).map { part.overrides.knobs[$0] ?? patch.knobDefault($0) }
        for k in 1...8 { engine.setMacro(k, knobs[k - 1]) }
        layerVolumes = engine.active.map(\.volumeDb)
        buttons = engine.active.map(\.buttons)
        layerInfos = engine.active.enumerated().map { i, s in
            LayerInfo(slotID: s.id, name: s.patchName.replacingOccurrences(of: "dev-", with: "Dev "), category: s.category,
                      buttonTitles: s.spec.buttons, buttonEnabled: (0..<3).map { engine.buttonEnabled(layer: i, index: $0) },
                      defaultDb: s.spec.volumeDb, keyRange: s.spec.keyRange, isBackup: s.isBackup)
        }
        engine.setTempo(song.tempo)
        processor.update { $0.layers = layers }
        mapper.resetPickups()
        pickupDots = mapper.pickupDots
    }

    func navigate(_ cmd: NavCommand) async {
        let next = setList.move(cursor, cmd)
        guard next != cursor else { return }
        let songChanged = next.song != cursor.song
        cursor = next
        if songChanged {
            transpose = 0
            await switchSong()
        }
        activatePart()
        if songChanged, drone.key != nil, let song = currentSong { playDrone(soundingKey(song: song, transpose: transpose)) }
        showHUD(currentPart?.name ?? "", seconds: 1)
        saveSession()
    }

    // MARK: Controls

    func setKnob(_ k: Int, _ v: Double) {
        guard (1...8).contains(k) else { return }
        knobs[k - 1] = min(max(v, 0), 1)
        engine.setMacro(k, knobs[k - 1])
    }

    func setLayerVolume(_ i: Int, _ db: Double) {
        guard layerVolumes.indices.contains(i) else { return }
        layerVolumes[i] = db
        engine.setLayerVolume(layer: i, db: db)
    }

    func toggleButton(layer: Int, index: Int) {
        guard buttons.indices.contains(layer), engine.buttonEnabled(layer: layer, index: index) else { return }
        buttons[layer][index].toggle()
        engine.setButton(layer: layer, index: index, on: buttons[layer][index])
        let layers = engine.routeLayers(globalTranspose: transpose)
        processor.update { $0.layers = layers }
    }

    var midiSourceNames: [String] { midiInput?.sourceNames ?? [] }

    var firstPadLayer: Int? { engine.active.firstIndex { $0.category == .pad } }

    func setTranspose(_ n: Int) {
        transpose = max(-12, min(12, n))
        let layers = engine.routeLayers(globalTranspose: transpose)
        processor.update { $0.layers = layers }
        if drone.key != nil, let song = currentSong { playDrone(soundingKey(song: song, transpose: transpose)) }
        saveSession()
    }

    func setTempo(_ bpm: Double) {
        guard currentSong != nil else { return }
        let t = min(max(bpm, 30), 240)
        setList.songs[cursor.song].tempo = t
        engine.setTempo(t)
        saveSetList()
    }

    /// Long-press TEMPO: average of the last taps within 2 seconds of each other.
    func tapTempo(now: TimeInterval) {
        if let last = tapTimes.last, now - last > 2 { tapTimes = [] }
        tapTimes.append(now)
        tapTimes = Array(tapTimes.suffix(5))
        guard tapTimes.count >= 3 else { return }
        let gaps = zip(tapTimes.dropFirst(), tapTimes).map { $0 - $1 }
        setTempo((60 / (gaps.reduce(0, +) / Double(gaps.count))).rounded())
    }

    func setMasterOptions(volume: Double? = nil, mono: Bool? = nil, band: Bool? = nil, dim: Bool? = nil) {
        if let volume { masterVolume = min(max(volume, 0), 1) }
        if let mono { self.mono = mono }
        if let band { self.band = band }
        if let dim { self.dim = dim }
        engine.setMaster(volume: masterVolume, mono: self.mono, band: self.band, bandHz: settings.bandLowCutHz, dim: self.dim)
    }

    // MARK: Drone

    func playDrone(_ key: PitchClass?) {
        drone.key = key
        drones?.play(key: key, state: drone)
        saveSession()
    }

    func setDrone(_ s: DroneState) {
        drone = s
        drones?.play(key: s.key, state: s)
    }

    var droneFading: (from: PitchClass?, to: PitchClass?)? { drones?.fading }

    // MARK: Panels

    func openPanel(_ p: Panel?) {
        guard !locked || p == nil else { return }
        panel = panel == p ? nil : p
    }

    // MARK: Lock, panic, parts

    func setLocked(_ on: Bool) {
        locked = on
        if on {
            panel = nil
            power.begin()
            showHUD("방해 금지 켜기 · 전원 연결 · 다른 앱 종료", seconds: 3)
        } else {
            power.end()
        }
        saveSession()
    }

    func panic() { processor.panic() }

    /// Saves knobs, layer volumes and buttons that differ from the patch defaults as a new part.
    func saveCurrentAsPart(name: String) {
        guard !locked, let part = currentPart, let patch = currentPatch else { return }
        var o = PartOverrides()
        for k in 1...8 where abs(knobs[k - 1] - patch.knobDefault(k)) > 1e-6 { o.knobs[k] = knobs[k - 1] }
        for (i, s) in engine.active.enumerated() {
            if layerVolumes.indices.contains(i), abs(layerVolumes[i] - s.spec.volumeDb) > 1e-6 { o.layerVolumeDb[i] = layerVolumes[i] }
            if buttons.indices.contains(i), buttons[i].contains(true) { o.buttons[i] = buttons[i] }
        }
        setList.songs[cursor.song].parts.append(Part(name: name, patch: part.patch, overrides: o))
        upcoming = setList.upcoming(after: cursor)
        saveSetList()
    }

    // MARK: MIDI controls

    func startLearning(_ t: ControlTarget) {
        guard !locked else { return }
        mapper.learning = t
        learningTarget = t
    }

    func handleControl(_ source: ControlSource, _ value: UInt8) {
        let action = mapper.handle(source: source, value: value, now: ProcessInfo.processInfo.systemUptime)
        pickupDots = mapper.pickupDots
        switch action {
        case let .setMacro(k, v)?: setKnob(k, v)
        case let .setFirstPadFader(v)?: if let i = firstPadLayer { setLayerVolume(i, faderDb(position: v)) }
        case let .setDroneVolume(v)?: drone.volume = v; drones?.apply(drone)
        case let .setMasterVolume(v)?: setMasterOptions(volume: v)
        case let .navigate(cmd)?: Task { await navigate(cmd) }
        case .learned?:
            learningTarget = nil
            settings.bindings = mapper.bindings
            saveSettings()
            let bound = mapper.boundSources
            processor.update { $0.boundSources = bound }
        case nil: break
        }
    }

    // MARK: Saving

    func saveSession() {
        let s = Session(cursor: cursor, knobs: knobs, transpose: transpose, drone: drone, locked: locked)
        try? store.save(s, name: "session", backup: false)
    }

    func saveSetList() { try? store.save(setList, name: "setlist", backup: true) }

    func saveSettings() {
        try? store.save(settings, name: "settings", backup: false)
        configureControls()
    }

    private func showHUD(_ text: String, seconds: Double) {
        hud = text
        hudTask?.cancel()
        hudTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { self?.hud = nil }
        }
    }
}

struct LayerInfo: Equatable {
    let slotID: Int
    let name: String
    let category: SoundCategory
    let buttonTitles: [String]
    let buttonEnabled: [Bool]
    let defaultDb: Double
    let keyRange: ClosedRange<UInt8>
    let isBackup: Bool
}

enum Panel: Equatable { case setlist, settings }
