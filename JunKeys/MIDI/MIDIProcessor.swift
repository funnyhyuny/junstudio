import Foundation
import JunKeysCore
import Synchronization

/// Runs the router on CoreMIDI's thread and sends layer events straight to the AUs.
/// Controls and drone keys are handed to the main actor through callbacks.
final class MIDIProcessor: Sendable {
    private let router = Mutex(MIDIRouter())
    private let beatArmed = Atomic<Bool>(true)
    /// Last input time (ns, CLOCK_UPTIME_RAW) for the MIDI indicator.
    let activity = Atomic<UInt64>(0)
    private let engine: AudioEngine
    private let onControl: @Sendable (ControlSource, UInt8) -> Void
    private let onDrone: @Sendable (PitchClass) -> Void

    init(engine: AudioEngine, onControl: @escaping @Sendable (ControlSource, UInt8) -> Void,
         onDrone: @escaping @Sendable (PitchClass) -> Void) {
        self.engine = engine
        self.onControl = onControl
        self.onDrone = onDrone
    }

    func handle(_ e: MIDIEvent) {
        guard e != .other else { return }
        activity.store(clock_gettime_nsec_np(CLOCK_UPTIME_RAW), ordering: .relaxed)
        let targets = router.withLock { $0.process(e) }
        engine.send(targets)
        for t in targets {
            switch t {
            case let .control(s, v): onControl(s, v)
            case let .drone(p): onDrone(p)
            case let .layer(_, ev):
                if case .noteOn = ev, beatArmed.exchange(false, ordering: .relaxed) { engine.clock.markOrigin() }
            }
        }
    }

    func update(_ change: (inout MIDIRouter) -> Void) { router.withLock { change(&$0) } }

    var busySlots: Set<Int> { router.withLock { $0.busySlots } }

    /// The next Note On sets beat 1 (after a song loads, spec 5.1.3).
    func armBeatOrigin() { beatArmed.store(true, ordering: .relaxed) }

    func panic() { engine.send(router.withLock { $0.panic() }) }
}

enum ControlAction: Equatable {
    case setMacro(Int, Double)
    case setFirstPadFader(Double)
    case setDroneVolume(Double)
    case setMasterVolume(Double)
    case navigate(NavCommand)
    case learned(ControlBinding)
}

/// Turns bound CC/note input into app actions: MIDI Learn, pickup, encoders, debounced navigation.
@MainActor final class ControlMapper {
    var bindings: [ControlBinding] = []
    var learning: ControlTarget? {
        didSet { detector = LearnDetector(); learnSource = nil }
    }
    /// Current screen value (0...1) of a continuous target, supplied by the app state.
    var screenValue: (ControlTarget) -> Double = { _ in 0.5 }
    private var detector = LearnDetector()
    private var learnSource: ControlSource?
    private var pickups: [ControlTarget: Pickup] = [:]
    private var debouncer = NavDebouncer()

    var boundSources: Set<ControlSource> { Set(bindings.map(\.source)) }

    /// Faint hardware position for knobs 1...8 while not yet picked up (index 0 = knob 1).
    var pickupDots: [Double?] {
        (1...8).map { k in pickups[.macro(k)].flatMap { $0.engaged ? nil : $0.lastHardware } }
    }

    func resetPickups() { for k in pickups.keys { pickups[k]?.reset() } }

    func handle(source: ControlSource, value: UInt8, now: TimeInterval) -> ControlAction? {
        if let target = learning { return learn(target, source, value) }
        guard let b = bindings.first(where: { $0.source == source }) else { return nil }
        switch b.target {
        case .nextPart, .prevPart, .nextSong, .prevSong:
            guard value >= 64, debouncer.accept(now: now) else { return nil }
            let cmd: NavCommand = switch b.target {
            case .nextPart: .nextPart
            case .prevPart: .prevPart
            case .nextSong: .nextSong
            default: .prevSong
            }
            return .navigate(cmd)
        default:
            let screen = screenValue(b.target)
            let v: Double
            if b.mode == .absolute {
                guard let picked = pickups[b.target, default: Pickup()].input(hardware: Double(value) / 127, screen: screen) else { return nil }
                v = picked
            } else {
                v = min(max(screen + Double(relativeDelta(value, mode: b.mode)) * 0.01, 0), 1)
            }
            return action(b.target, v)
        }
    }

    private func action(_ t: ControlTarget, _ v: Double) -> ControlAction? {
        switch t {
        case let .macro(k): .setMacro(k, v)
        case .firstPadFader: .setFirstPadFader(v)
        case .droneVolume: .setDroneVolume(v)
        case .masterVolume: .setMasterVolume(v)
        default: nil
        }
    }

    private func learn(_ target: ControlTarget, _ source: ControlSource, _ value: UInt8) -> ControlAction? {
        let mode: KnobMode
        switch source {
        case .note:
            guard value > 0 else { return nil }
            mode = .absolute
        case .cc:
            if learnSource != source { detector = LearnDetector(); learnSource = source }
            guard let m = detector.feed(value) else { return nil }
            mode = m
        }
        let b = ControlBinding(source: source, target: target, mode: mode)
        bindings.removeAll { $0.source == source || $0.target == target }
        bindings.append(b)
        learning = nil
        return .learned(b)
    }
}
