import AVFoundation
import Darwin
import JunStudioCore
import Synchronization

enum EngineMode {
    case realtime
    case offline(sampleRate: Double, maxFrames: AVAudioFrameCount)
}

/// Values written off the main thread (level taps, render observer) and read by the UI.
/// Taps run on a non-realtime thread, so they use a Mutex; the render observer uses atomics only.
final class Meters: Sendable {
    private let levels = Mutex<[Int: Float]>([:])
    private let masterState = Mutex<(l: Float, r: Float, clipAt: UInt64)>((-160, -160, 0))
    private let dspLoadBits = Atomic<UInt64>(0)
    fileprivate let renderStart = Atomic<UInt64>(0)

    func setLevel(_ slot: Int, _ db: Float) { levels.withLock { $0[slot] = db } }
    func level(_ slot: Int) -> Float { levels.withLock { $0[slot] ?? -160 } }

    func setMaster(l: Float, r: Float, peak: Float) {
        let now = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
        masterState.withLock { $0 = (l, r, peak >= 0.999 ? now : $0.clipAt) }
    }

    /// Master L/R dB and whether a clip happened within the last 2 seconds.
    var master: (l: Float, r: Float, clipped: Bool) {
        let s = masterState.withLock { $0 }
        let now = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
        return (s.l, s.r, s.clipAt != 0 && now - s.clipAt < 2_000_000_000)
    }

    var dspLoad: Double { Double(bitPattern: dspLoadBits.load(ordering: .relaxed)) }
    fileprivate func storeDspLoad(_ v: Double) { dspLoadBits.store(v.bitPattern, ordering: .relaxed) }

    static func rmsDb(_ b: AVAudioPCMBuffer) -> (db: [Float], peak: Float) {
        guard let ch = b.floatChannelData, b.frameLength > 0 else { return ([-160], 0) }
        var out: [Float] = []
        var peak: Float = 0
        for c in 0..<Int(b.format.channelCount) {
            var sum: Float = 0
            for i in 0..<Int(b.frameLength) {
                let x = ch[c][i]
                sum += x * x
                peak = max(peak, abs(x))
            }
            out.append(gainToDb(sqrt(sum / Float(b.frameLength))))
        }
        return (out, peak)
    }
}

/// Host tempo for plugins' tempo-synced LFOs and delays (spec 5.1.3). Read on the render thread via atomics.
final class TempoClock: Sendable {
    private let tempoBits = Atomic<UInt64>(72.0.bitPattern)
    private let origin = Atomic<UInt64>(0)

    var tempo: Double {
        get { Double(bitPattern: tempoBits.load(ordering: .relaxed)) }
        set { tempoBits.store(newValue.bitPattern, ordering: .relaxed) }
    }

    func markOrigin() { origin.store(clock_gettime_nsec_np(CLOCK_UPTIME_RAW), ordering: .relaxed) }

    var block: AUHostMusicalContextBlock {
        { tempoOut, numOut, denOut, beatOut, offsetOut, downbeatOut in
            let tempo = Double(bitPattern: self.tempoBits.load(ordering: .relaxed))
            let o = self.origin.load(ordering: .relaxed)
            let beats = o == 0 ? 0 : Double(clock_gettime_nsec_np(CLOCK_UPTIME_RAW) &- o) / 1e9 * tempo / 60
            tempoOut?.pointee = tempo
            numOut?.pointee = 4
            denOut?.pointee = 4
            beatOut?.pointee = beats
            offsetOut?.pointee = 0
            downbeatOut?.pointee = (beats / 4).rounded(.down) * 4
            return true
        }
    }
}

/// The audio graph (spec 5, 5.6.3 ②): layer slots → group buses / sends → master → MONO/BAND/DIM → output.
@MainActor final class AudioEngine {
    let mode: EngineMode
    let engine = AVAudioEngine()
    nonisolated let meters = Meters()
    nonisolated let clock = TempoClock()

    let keysBus = AVAudioMixerNode()
    let padsBus = AVAudioMixerNode()
    let synthBus = AVAudioMixerNode()
    let keysEQ = AVAudioUnitEQ(numberOfBands: 1)
    let keysComp = AVAudioUnitEffect(audioComponentDescription: AudioComponentDescription(
        componentType: kAudioUnitType_Effect, componentSubType: kAudioUnitSubType_DynamicsProcessor,
        componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0, componentFlagsMask: 0))
    let reverbSend = AVAudioMixerNode()
    let reverb = AVAudioUnitReverb()
    let delay1Send = AVAudioMixerNode()
    let delay1 = AVAudioUnitDelay()
    let delay2Send = AVAudioMixerNode()
    let delay2 = AVAudioUnitDelay()
    /// Entry of the SHIMMER chain (octave-up pitch → long reverb). Also used by the drone player.
    let shimmerInput = AVAudioMixerNode()
    let shimmerPitch = AVAudioUnitTimePitch()
    let shimmerReverb = AVAudioUnitReverb()
    let master = AVAudioMixerNode()
    let masterEQ = AVAudioUnitEQ(numberOfBands: 1)
    let stereoOut = AVAudioMixerNode()
    let monoOut = AVAudioMixerNode()
    /// Drone player output joins the master here.
    let droneInput = AVAudioMixerNode()

    private(set) var format: AVAudioFormat!
    private nonisolated let senders = Mutex<[Int: MIDISender]>([:])
    private var rigs: [String: SongRig] = [:]
    private var loading: [String: Task<SongRig, Never>] = [:]
    private var slots: [Int: LayerSlot] = [:]
    private(set) var active: [LayerSlot] = []
    private var activePatch: Patch?
    private(set) var knobs = [Double](repeating: 0.5, count: 8)
    private var nextSlotID = 0
    private var sleepPolicy = SleepPolicy()
    private var renderToken: Int?
    private var built = false

    init(mode: EngineMode) {
        self.mode = mode
        PadSynth.register()
    }

    // MARK: Start

    func start(settings: AppSettings) throws {
        audioSettings = settings
        if case let .offline(sr, maxFrames) = mode {
            let f = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 2)!
            try engine.enableManualRenderingMode(.offline, format: f, maximumFrameCount: maxFrames)
            format = f
        } else {
            pinOutputDevice()
            let sr = engine.outputNode.outputFormat(forBus: 0).sampleRate
            format = AVAudioFormat(standardFormatWithSampleRate: sr > 0 ? sr : settings.sampleRate, channels: 2)!
        }
        if !built { buildGraph() }
        engine.prepare()
        try engine.start()
    }

    /// Settings in effect for device choice and buffer size.
    private(set) var audioSettings = AppSettings()

    /// The chosen output device if it is present, otherwise the system default (spec 5.6.5).
    static func chooseOutput(preferredUID: String?, available: [(id: AudioDeviceID, uid: String)], fallback: AudioDeviceID?) -> AudioDeviceID? {
        if let uid = preferredUID, let d = available.first(where: { $0.uid == uid }) { return d.id }
        return fallback
    }

    /// Points the output node at the chosen device (or the default when it is gone) and sets its sample rate and buffer size.
    private func pinOutputDevice() {
        let all = DeviceInfo.outputs().map { (id: $0.id, uid: $0.uid) }
        guard let id = Self.chooseOutput(preferredUID: audioSettings.outputDeviceUID, available: all, fallback: DeviceInfo.defaultOutput()) else { return }
        try? engine.outputNode.auAudioUnit.setDeviceID(id)
        // Devices that lack the rate keep their own; the mixer converts (spec 5.1: 48 kHz, changeable in settings).
        try? DeviceInfo.setSampleRate(audioSettings.sampleRate, id)
        try? DeviceInfo.setBufferFrames(UInt32(audioSettings.bufferFrames), id)
    }

    /// Output device the engine is actually using.
    var currentOutputDevice: AudioDeviceID? {
        guard case .realtime = mode else { return nil }
        let id = engine.outputNode.auAudioUnit.deviceID
        return id == 0 ? nil : id
    }

    var isRunning: Bool { engine.isRunning }

    /// Applies output device and buffer size from settings (realtime only), then restarts.
    func applyAudio(settings: AppSettings) throws {
        audioSettings = settings
        try restart()
    }

    /// After an output device or configuration change: re-pin (falling back to the default output) and start.
    func restart() throws {
        guard case .realtime = mode else { return }
        engine.stop()
        pinOutputDevice()
        engine.prepare()
        try engine.start()
    }

    private func buildGraph() {
        built = true
        let fixed: [AVAudioNode] = [keysBus, padsBus, synthBus, keysEQ, keysComp, reverbSend, reverb, delay1Send, delay1,
                                    delay2Send, delay2, shimmerInput, shimmerPitch, shimmerReverb, master, masterEQ,
                                    stereoOut, monoOut, droneInput]
        fixed.forEach(engine.attach)
        let f = format!
        engine.connect(keysBus, to: keysEQ, format: f)
        engine.connect(keysEQ, to: keysComp, format: f)
        engine.connect(keysComp, to: master, format: f)
        for n in [padsBus, synthBus, droneInput] { engine.connect(n, to: master, format: f) }
        engine.connect(reverbSend, to: reverb, format: f)
        engine.connect(reverb, to: master, format: f)
        engine.connect(delay1Send, to: delay1, format: f)
        engine.connect(delay1, to: master, format: f)
        engine.connect(delay2Send, to: delay2, format: f)
        engine.connect(delay2, to: master, format: f)
        engine.connect(shimmerInput, to: shimmerPitch, format: f)
        engine.connect(shimmerPitch, to: shimmerReverb, format: f)
        engine.connect(shimmerReverb, to: master, format: f)
        engine.connect(master, to: masterEQ, format: f)
        engine.connect(masterEQ, to: [AVAudioConnectionPoint(node: stereoOut, bus: 0), AVAudioConnectionPoint(node: monoOut, bus: 0)],
                       fromBus: 0, format: f)
        engine.connect(stereoOut, to: engine.mainMixerNode, format: f)
        engine.connect(monoOut, to: engine.mainMixerNode, format: AVAudioFormat(standardFormatWithSampleRate: f.sampleRate, channels: 1))
        monoOut.outputVolume = 0

        let k = keysEQ.bands[0]
        k.filterType = .highShelf; k.frequency = 3000; k.gain = 0; k.bypass = false
        let m = masterEQ.bands[0]
        m.filterType = .highPass; m.frequency = 120; m.bypass = true
        reverb.loadFactoryPreset(.largeHall2); reverb.wetDryMix = 100
        shimmerReverb.loadFactoryPreset(.cathedral); shimmerReverb.wetDryMix = 100
        shimmerPitch.pitch = 1200
        for d in [delay1, delay2] { d.wetDryMix = 100; d.feedback = 35 }
        setTempo(72)

        engine.mainMixerNode.installTap(onBus: 0, bufferSize: 1024, format: nil, block: Self.masterTap(meters))
        renderToken = engine.mainMixerNode.auAudioUnit.token(byAddingRenderObserver: Self.loadObserver(meters, sampleRate: f.sampleRate))
    }

    // Closures for audio/tap threads are built outside the main actor so they carry no actor isolation.
    private nonisolated static func masterTap(_ meters: Meters) -> AVAudioNodeTapBlock {
        { b, _ in
            let r = Meters.rmsDb(b)
            meters.setMaster(l: r.db.first ?? -160, r: r.db.last ?? -160, peak: r.peak)
        }
    }

    private nonisolated static func levelTap(_ meters: Meters, slot id: Int) -> AVAudioNodeTapBlock {
        { b, _ in meters.setLevel(id, Meters.rmsDb(b).db.max() ?? -160) }
    }

    private nonisolated static func loadObserver(_ meters: Meters, sampleRate sr: Double) -> AURenderObserver {
        { flags, _, frames, _ in
            let now = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
            if flags.contains(.unitRenderAction_PreRender) {
                meters.renderStart.store(now, ordering: .relaxed)
            } else if flags.contains(.unitRenderAction_PostRender) {
                let start = meters.renderStart.load(ordering: .relaxed)
                if start > 0 { meters.storeDspLoad(dspLoad(elapsedNanos: now &- start, frames: Int(frames), sampleRate: sr)) }
            }
        }
    }

    // MARK: Rigs

    /// Rig cache key: rigs depend only on the patch names of a song's parts,
    /// so reordering or retitling songs keeps their loaded plugins.
    static func rigKey(_ song: Song) -> String { song.parts.map(\.patch).joined(separator: "\u{1F}") }

    /// Instantiates every layer of every part (shared per patch name). Slots start asleep.
    /// Concurrent requests for the same rig share one load.
    func loadRig(song: Song, index: Int, library: PatchLibrary) async -> SongRig {
        let key = Self.rigKey(song)
        if let r = rigs[key] { return SongRig(songIndex: index, slots: r.slots) }
        if let t = loading[key] { return SongRig(songIndex: index, slots: await t.value.slots) }
        let task = Task { await self.buildRig(song: song, index: index, library: library) }
        loading[key] = task
        let rig = await task.value
        rigs[key] = rig
        loading[key] = nil
        return rig
    }

    private func buildRig(song: Song, index: Int, library: PatchLibrary) async -> SongRig {
        var byPatch: [String: [LayerSlot]] = [:]
        var parts: [[LayerSlot]] = []
        for part in song.parts {
            if let s = byPatch[part.patch] { parts.append(s); continue }
            var made: [LayerSlot] = []
            if let patch = library[part.patch] {
                for i in patch.layers.indices { made.append(await makeSlot(patch: patch, layer: i)) }
            }
            byPatch[part.patch] = made
            parts.append(made)
        }
        return SongRig(songIndex: index, slots: parts)
    }

    /// Frees rigs not needed by `keeping` (the active rig is always kept).
    func release(keeping songs: [Song]) {
        let keep = Set(songs.map(Self.rigKey))
        let activeIDs = Set(active.map(\.id))
        for (key, rig) in rigs where !keep.contains(key) {
            let ids = Set(rig.slots.flatMap { $0.map(\.id) })
            guard ids.isDisjoint(with: activeIDs) else { continue }
            for id in ids { if let s = slots[id] { destroy(s) } }
            rigs[key] = nil
        }
    }

    private func makeSlot(patch: Patch, layer i: Int) async -> LayerSlot {
        let spec = patch.layers[i]
        let category = patch.category(ofLayer: i)
        var unit: AVAudioUnit
        var useGM = false
        var backup = false
        let sf2 = FallbackSound.isAppleSampler(spec.component) ? BundledSampler.bank(in: spec.state) : nil
        if sf2 != nil {
            unit = AVAudioUnitSampler()
        } else if FallbackSound.isAppleSampler(spec.component) && spec.state == nil {
            unit = AVAudioUnitSampler()
            useGM = true
        } else {
            do {
                unit = try await PluginHost.instantiate(spec.component)
                if let st = spec.state { try PluginHost.restore(st, into: unit) }
            } catch {
                unit = AVAudioUnitSampler()
                useGM = true
                backup = true
            }
        }
        engine.attach(unit)
        if let sf2, let s = unit as? AVAudioUnitSampler {
            // Missing or broken sample bank: same-kind GM sound, marked as backup.
            do { try BundledSampler.load(s, sf2) } catch { useGM = true; backup = true }
        }
        if useGM, let s = unit as? AVAudioUnitSampler { try? FallbackSound.load(s, category) }
        let slot = LayerSlot(id: nextSlotID, patchName: patch.name, layerIndex: i, category: category, isBackup: backup, spec: spec, unit: unit)
        nextSlotID += 1
        engine.attach(slot.eq)
        engine.attach(slot.fader)
        engine.connect(unit, to: slot.eq, format: format)
        engine.connect(slot.eq, to: slot.fader, format: format)
        unit.auAudioUnit.musicalContextBlock = clock.block
        let id = slot.id
        slot.fader.installTap(onBus: 0, bufferSize: 1024, format: nil, block: Self.levelTap(meters, slot: id))
        slots[slot.id] = slot
        if let s = slot.sender { senders.withLock { $0[id] = s } }
        return slot
    }

    private func destroy(_ s: LayerSlot) {
        if s.connected { sleep(s) }
        s.fader.removeTap(onBus: 0)
        for n in [s.unit, s.eq, s.fader] as [AVAudioNode] { engine.detach(n) }
        slots[s.id] = nil
        senders.withLock { $0[s.id] = nil }
    }

    // MARK: Wake / sleep (spec 5.1.1)

    private func groupBus(_ c: SoundCategory) -> AVAudioMixerNode {
        switch c.bus { case .keys: keysBus; case .pads: padsBus; case .synth: synthBus }
    }

    private func sendMixers(_ s: LayerSlot) -> [AVAudioMixerNode] {
        var m = [groupBus(s.category), reverbSend, delay1Send, delay2Send]
        if s.category.bus == .pads { m.append(shimmerInput) }
        return m
    }

    private func wake(_ s: LayerSlot) {
        guard !s.connected else { return }
        let mixers = sendMixers(s)
        var points: [AVAudioConnectionPoint] = []
        s.sendBuses = [:]
        for m in mixers {
            let bus = m.nextAvailableInputBus
            s.sendBuses[ObjectIdentifier(m)] = bus
            points.append(AVAudioConnectionPoint(node: m, bus: bus))
        }
        engine.connect(s.fader, to: points, fromBus: 0, format: format)
        s.connected = true
        updateSends(s)
    }

    private func sleep(_ s: LayerSlot) {
        guard s.connected else { return }
        engine.disconnectNodeOutput(s.fader)
        s.connected = false
        s.sendBuses = [:]
        meters.setLevel(s.id, -160)
    }

    func tickSleep(now: TimeInterval, busy: Set<Int>) {
        let activeIDs = Set(active.map(\.id))
        for s in slots.values where s.connected {
            let st = sleepPolicy.evaluate(slot: s.id, levelDb: meters.level(s.id), active: activeIDs.contains(s.id),
                                          busy: busy.contains(s.id), now: now)
            if st == .asleep { sleep(s) }
        }
    }

    func slotState(_ id: Int) -> SlotState { slots[id]?.connected == true ? .awake : .asleep }

    func slot(_ id: Int) -> LayerSlot? { slots[id] }

    // MARK: Part, knobs, buttons

    /// Makes `part` current: wakes its layers, applies part overrides and knobs. Returns router layers.
    func activate(part: Int, rig: SongRig, patch: Patch, overrides: PartOverrides, globalTranspose: Int) -> [RouteLayer] {
        active = rig.slots.indices.contains(part) ? rig.slots[part] : []
        activePatch = patch
        for (i, s) in active.enumerated() {
            s.volumeDb = overrides.layerVolumeDb[i] ?? s.spec.volumeDb
            s.buttons = overrides.buttons[i] ?? [false, false, false]
            s.fader.outputVolume = dbToGain(s.volumeDb)
            s.applyEQ(patchLowCutHz: patch.lowCutHz)
            applyButtonParams(s)
            wake(s)
        }
        for k in 1...8 { setMacro(k, knobs[k - 1]) }
        return routeLayers(globalTranspose: globalTranspose)
    }

    func routeLayers(globalTranspose: Int) -> [RouteLayer] {
        active.map { RouteLayer(slot: $0.id, keyRange: $0.spec.keyRange,
                                transpose: $0.spec.transpose + ($0.isOn("OCTAVE") ? 12 : 0) + globalTranspose) }
    }

    private func destination(_ s: LayerSlot, _ m: AVAudioMixerNode, _ v: Double) {
        guard let bus = s.sendBuses[ObjectIdentifier(m)] else { return }
        s.fader.destination(forMixer: m, bus: bus)?.volume = Float(max(0, v))
    }

    private func updateSends(_ s: LayerSlot) {
        guard s.connected else { return }
        let keys = s.category.bus == .keys
        destination(s, reverbSend, s.spec.reverbSend * (keys ? knobs[1] : knobs[2]))
        let delay = s.spec.delaySend + (s.isOn("DELAY") ? 0.3 : 0)
        destination(s, delay1Send, delay * knobs[4])
        destination(s, delay2Send, delay * knobs[5])
        if s.category.bus == .pads { destination(s, shimmerInput, knobs[3]) }
    }

    /// Knob 1...8 (spec 5.6.3 ②), plus any patch macro bound to the same knob.
    func setMacro(_ knob: Int, _ value: Double) {
        guard (1...8).contains(knob) else { return }
        let v = min(max(value, 0), 1)
        knobs[knob - 1] = v
        switch knob {
        case 1: keysEQ.bands[0].gain = Float((v - 0.5) * 24)
        case 7: AudioUnitSetParameter(keysComp.audioUnit, kDynamicsProcessorParam_Threshold, kAudioUnitScope_Global, 0, Float(-30 * v), 0)
        default: active.forEach(updateSends)
        }
        for m in activePatch?.macros ?? [] where m.knob == knob && active.indices.contains(m.layer) {
            active[m.layer].unit.auAudioUnit.parameterTree?.parameter(withAddress: m.parameter)?.value = m.min + (m.max - m.min) * Float(v)
        }
    }

    func setButton(layer: Int, index: Int, on: Bool) {
        guard active.indices.contains(layer), (0..<3).contains(index) else { return }
        let s = active[layer]
        s.buttons[index] = on
        s.applyEQ(patchLowCutHz: activePatch?.lowCutHz)
        applyButtonParams(s)
        updateSends(s)
    }

    /// Whether button `index` of `layer` does anything (built-in action or a `buttonParams` entry).
    func buttonEnabled(layer: Int, index: Int) -> Bool {
        guard active.indices.contains(layer) else { return false }
        let s = active[layer]
        let builtIn: Set<String> = ["OCTAVE", "LOW CUT", "BRIGHT", "SOFT", "AIR", "DELAY"]
        return builtIn.contains(s.spec.buttons[index]) || s.spec.buttonParams[index] != nil
    }

    private func applyButtonParams(_ s: LayerSlot) {
        for (i, p) in s.spec.buttonParams where s.buttons.indices.contains(i) {
            s.unit.auAudioUnit.parameterTree?.parameter(withAddress: p.parameter)?.value = s.buttons[i] ? p.on : p.off
        }
    }

    func setLayerVolume(layer: Int, db: Double) {
        guard active.indices.contains(layer) else { return }
        active[layer].volumeDb = db
        active[layer].fader.outputVolume = dbToGain(db)
    }

    func setTempo(_ bpm: Double) {
        clock.tempo = bpm
        delay1.delayTime = min(2, delaySeconds(tempo: bpm, .quarter))
        delay2.delayTime = min(2, delaySeconds(tempo: bpm, .dottedEighth))
    }

    func markBeatOrigin() { clock.markOrigin() }

    func setMaster(volume: Double, mono: Bool, band: Bool, bandHz: Double, dim: Bool) {
        stereoOut.outputVolume = mono ? 0 : 1
        monoOut.outputVolume = mono ? 1 : 0
        masterEQ.bands[0].frequency = Float(bandHz)
        masterEQ.bands[0].bypass = !band
        engine.mainMixerNode.outputVolume = Float(volume) * (dim ? dbToGain(-12) : 1)
    }

    // MARK: MIDI (called on the MIDI thread)

    nonisolated func send(_ targets: [RouteTarget]) {
        let map = senders.withLock { $0 }
        for case let .layer(slot, event) in targets { map[slot]?.send(event) }
    }

    // MARK: Offline rendering (tests)

    func renderOffline(seconds: Double) throws -> AVAudioPCMBuffer {
        guard case let .offline(sr, maxFrames) = mode else { throw NSError(domain: "JunStudio", code: 1) }
        let total = AVAudioFrameCount(seconds * sr)
        let out = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: total)!
        let chunk = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: maxFrames)!
        while out.frameLength < total {
            let n = min(maxFrames, total - out.frameLength)
            let st = try engine.renderOffline(n, to: chunk)
            guard st == .success else { throw NSError(domain: "JunStudio", code: 2) }
            for c in 0..<Int(out.format.channelCount) {
                (out.floatChannelData![c] + Int(out.frameLength)).update(from: chunk.floatChannelData![c], count: Int(chunk.frameLength))
            }
            out.frameLength += chunk.frameLength
        }
        return out
    }
}
