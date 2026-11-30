import AVFoundation
import JunStudioCore

/// Drone pads (spec 5.5, 5.6.3 ⑥⑦): 2 sets × 12 keys of looping files, 2-second crossfade on key change.
/// Graph per set: 2 decks (old/new) × 3 voices (root, fifth, octave via TimePitch) → set mixer
/// → drone EQ (low-pass CUTOFF, high-pass LOW CUT) → drone mixer (volume) → output, with a send to the shimmer chain.
@MainActor final class DronePlayer {
    static let fadeSeconds = 2.0

    private final class Deck {
        let players = (0..<3).map { _ in AVAudioPlayerNode() }
        let octave = AVAudioUnitTimePitch()
        let mixer = AVAudioMixerNode()
        var key: PitchClass?
    }

    private let engine: AVAudioEngine
    private let output: AVAudioMixerNode
    private let shimmer: AVAudioMixerNode
    private let folder: URL
    private var buffers: [DroneSet: [PitchClass: AVAudioPCMBuffer]] = [:]
    private var decks: [DroneSet: [Deck]] = [:]
    private var setMixers: [DroneSet: AVAudioMixerNode] = [:]
    private let eq = AVAudioUnitEQ(numberOfBands: 2)
    private let mixer = AVAudioMixerNode()
    private var current = 0
    private var currentIntervals = Intervals.root
    private var fadeProgress = 0.0
    private var timer: Timer?
    private let autoFade: Bool
    private var state = DroneState()
    private var shimmerBus: AVAudioNodeBus?
    private var wantedKey: PitchClass?
    private var fadeStartOld: Float = 1

    private(set) var available = false
    private(set) var fading: (from: PitchClass?, to: PitchClass?)?

    init(engine: AVAudioEngine, output: AVAudioMixerNode, shimmer: AVAudioMixerNode, folder: URL, autoFade: Bool = true) {
        self.engine = engine
        self.output = output
        self.shimmer = shimmer
        self.folder = folder
        self.autoFade = autoFade
    }

    static func fileName(_ set: DroneSet, _ key: PitchClass) -> String {
        String(format: "drone-%@-%02d.caf", set.rawValue, key.rawValue)
    }

    /// Reads all 24 files into memory and builds the graph. False when any file is missing.
    @discardableResult func load() -> Bool {
        var loaded: [DroneSet: [PitchClass: AVAudioPCMBuffer]] = [:]
        for set in [DroneSet.a, .b] {
            for key in PitchClass.allCases {
                let url = folder.appendingPathComponent(Self.fileName(set, key))
                guard let file = try? AVAudioFile(forReading: url),
                      let buf = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
                      (try? file.read(into: buf)) != nil else { available = false; return false }
                loaded[set, default: [:]][key] = buf
            }
        }
        buffers = loaded
        buildGraph(format: loaded[.a]![.c]!.format)
        available = true
        return true
    }

    private func buildGraph(format: AVAudioFormat) {
        engine.attach(eq)
        engine.attach(mixer)
        let b = eq.bands
        b[0].filterType = .lowPass; b[0].frequency = 20000; b[0].bypass = false
        b[1].filterType = .highPass; b[1].frequency = 150; b[1].bypass = true
        for set in [DroneSet.a, .b] {
            let sm = AVAudioMixerNode()
            engine.attach(sm)
            setMixers[set] = sm
            var ds: [Deck] = []
            for _ in 0..<2 {
                let d = Deck()
                d.players.forEach(engine.attach)
                engine.attach(d.octave)
                engine.attach(d.mixer)
                d.octave.pitch = 1200
                engine.connect(d.players[0], to: d.mixer, format: format)
                engine.connect(d.players[1], to: d.mixer, format: format)
                engine.connect(d.players[2], to: d.octave, format: format)
                engine.connect(d.octave, to: d.mixer, format: format)
                engine.connect(d.mixer, to: sm, format: nil)
                d.mixer.outputVolume = 0
                ds.append(d)
            }
            decks[set] = ds
        }
        // Both set mixers feed one EQ through a summing mixer.
        let sum = AVAudioMixerNode()
        engine.attach(sum)
        for set in [DroneSet.a, .b] { engine.connect(setMixers[set]!, to: sum, format: nil) }
        engine.connect(sum, to: eq, format: nil)
        engine.connect(eq, to: mixer, format: nil)
        let outBus = output.nextAvailableInputBus
        let shBus = shimmer.nextAvailableInputBus
        engine.connect(mixer, to: [AVAudioConnectionPoint(node: output, bus: outBus), AVAudioConnectionPoint(node: shimmer, bus: shBus)],
                       fromBus: 0, format: nil)
        shimmerBus = shBus
        apply(state)
    }

    /// Keys of decks that are currently playing.
    var playingKeys: Set<PitchClass> {
        var s = Set<PitchClass>()
        for ds in decks.values { for d in ds where d.players[0].isPlaying { if let k = d.key { s.insert(k) } } }
        return s
    }

    /// Plays `key` (nil = OFF). A different key or INTERVALS step crossfades over 2 seconds.
    /// Other drone controls (volume, cutoff, shimmer, sets) apply immediately and never restart a fade.
    /// While the engine is stopped only the wanted key is remembered (see `resumeAfterEngineRestart`).
    func play(key: PitchClass?, state: DroneState) {
        guard available else { return }
        wantedKey = key
        apply(state)
        guard engine.isRunning else { return }
        let intervals = Intervals(knob: state.intervals)
        let heading = fading.map { $0.to } ?? decks[.a]?[current].key
        if key == heading && intervals == currentIntervals { return }

        // Pick the deck that fades out: if a fade is running, keep the louder deck and drop the quieter one.
        let keep: Int
        if fading != nil {
            let cur = decks[.a]![current].mixer.outputVolume, old = decks[.a]![1 - current].mixer.outputVolume
            keep = cur >= old ? current : 1 - current
            stopDeck(1 - keep)
            fadeStartOld = max(cur, old)
        } else {
            keep = current
            fadeStartOld = decks[.a]?[current].key == nil ? 0 : 1
        }
        let oldKey = decks[.a]?[keep].key
        let next = 1 - keep
        currentIntervals = intervals
        if let key {
            for set in [DroneSet.a, .b] {
                let d = decks[set]![next]
                start(d, key: key, set: set, intervals: intervals)
                d.mixer.outputVolume = 0
            }
        }
        fading = (oldKey, key)
        fadeProgress = 0
        current = next
        if autoFade {
            timer?.invalidate()
            let t = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.advanceFade(seconds: 1.0 / 30) }
            }
            RunLoop.main.add(t, forMode: .common)
            timer = t
        }
    }

    /// After the engine restarts (device change, buffer change) player nodes must be started again.
    func resumeAfterEngineRestart() {
        guard available, engine.isRunning else { return }
        timer?.invalidate()
        timer = nil
        fading = nil
        stopDeck(0)
        stopDeck(1)
        currentIntervals = Intervals(knob: state.intervals)
        guard let key = wantedKey else { return }
        for set in [DroneSet.a, .b] {
            let d = decks[set]![current]
            start(d, key: key, set: set, intervals: currentIntervals)
            d.mixer.outputVolume = 1
        }
    }

    private func stopDeck(_ i: Int) {
        for set in [DroneSet.a, .b] {
            guard let d = decks[set]?[i] else { continue }
            d.players.forEach { $0.stop() }
            d.key = nil
            d.mixer.outputVolume = 0
        }
    }

    private func start(_ d: Deck, key: PitchClass, set: DroneSet, intervals: Intervals) {
        d.players.forEach { $0.stop() }
        d.key = key
        let voices = droneVoices(key: key, intervals: intervals)
        for v in voices {
            let player = v.cents > 0 ? d.players[2] : (v.file == key ? d.players[0] : d.players[1])
            guard let buf = buffers[set]?[v.file] else { continue }
            player.scheduleBuffer(buf, at: nil, options: .loops)
            player.play()
        }
    }

    /// Moves the crossfade forward. Called by the 30 Hz timer (or directly by tests).
    func advanceFade(seconds: Double) {
        guard fading != nil else { return }
        fadeProgress = min(1, fadeProgress + seconds / Self.fadeSeconds)
        let newKey = fading?.to
        for set in [DroneSet.a, .b] {
            guard let ds = decks[set] else { continue }
            ds[current].mixer.outputVolume = newKey == nil ? 0 : Float(fadeProgress)
            ds[1 - current].mixer.outputVolume = fadeStartOld * Float(1 - fadeProgress)
        }
        if fadeProgress >= 1 { finishFade() }
    }

    private func finishFade() {
        guard fading != nil else { return }
        timer?.invalidate()
        timer = nil
        for set in [DroneSet.a, .b] {
            guard let ds = decks[set] else { continue }
            let old = ds[1 - current]
            old.players.forEach { $0.stop() }
            old.key = nil
            old.mixer.outputVolume = 0
            if fading?.to == nil {
                ds[current].players.forEach { $0.stop() }
                ds[current].key = nil
            } else {
                ds[current].mixer.outputVolume = 1
            }
        }
        fading = nil
    }

    /// Volume, SET A/B + LAYER 2, CUTOFF, LOW CUT, SHIMMER (spec 5.6.3 ④⑥).
    func apply(_ s: DroneState) {
        state = s
        guard available || !decks.isEmpty else { return }
        setMixers[.a]?.outputVolume = Float(s.set == .a ? 1 : s.layer2)
        setMixers[.b]?.outputVolume = Float(s.set == .b ? 1 : s.layer2)
        eq.bands[0].frequency = Float(300 * pow(20000.0 / 300, s.cutoff))
        eq.bands[1].bypass = !s.lowCut
        mixer.outputVolume = Float(s.volume)
        if let bus = shimmerBus { mixer.destination(forMixer: shimmer, bus: bus)?.volume = Float(s.shimmer) }
    }
}
