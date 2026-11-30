import Darwin
import Foundation
import JunStudioCore
import Synchronization

/// Plays `StressScript` through the real MIDI path for `duration` seconds and logs
/// dsp load, overloads, heat and memory once a second to Logs/stress-<date>.csv (spec 5.7.3).
@MainActor final class StressTest {
    private let state: AppState
    private var task: Task<Void, Never>?
    private let overloads = Atomic<Int>(0)
    private var listener: AnyObject?
    private(set) var report = ""
    var running: Bool { task != nil }

    init(state: AppState) { self.state = state }

    func run(duration: TimeInterval = 7200) {
        guard task == nil, let processor = state.processor else { return }
        let script = StressScript(tempo: state.currentSong?.tempo ?? 72)
        let logs = state.store.root.appendingPathComponent("Logs")
        try? FileManager.default.createDirectory(at: logs, withIntermediateDirectories: true)
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd-HHmmss"
        let url = logs.appendingPathComponent("stress-\(f.string(from: Date())).csv")
        overloads.store(0, ordering: .relaxed)
        if let out = DeviceInfo.defaultOutput() {
            listener = DeviceInfo.onOverload(out) { [weak self] in self?.countOverload() }
        }
        task = Task { [weak self] in
            guard let self else { return }
            var lines = ["elapsed,dspLoad,overloads,thermal,memoryMB,song,part"]
            var maxLoad = 0.0, maxMem = 0.0
            let start = ProcessInfo.processInfo.systemUptime
            var last = 0.0, nextLog = 0.0
            while !Task.isCancelled {
                let now = ProcessInfo.processInfo.systemUptime - start
                if now >= duration { break }
                for (_, item) in script.events(from: last, to: now) {
                    switch item {
                    case let .midi(e): processor.handle(e)
                    case .navigate:
                        let before = state.cursor
                        await state.navigate(.nextPart)
                        if state.cursor == before { await state.jump(to: SetCursor(song: 0, part: 0)) }
                    }
                }
                last = now
                if now >= nextLog {
                    let load = state.engine.meters.dspLoad, mem = Self.memoryMB()
                    maxLoad = max(maxLoad, load); maxMem = max(maxMem, mem)
                    lines.append(String(format: "%.0f,%.3f,%d,%d,%.1f,%d,%d", now, load, overloads.load(ordering: .relaxed),
                                        ProcessInfo.processInfo.thermalState.rawValue, mem, state.cursor.song, state.cursor.part))
                    nextLog += 1
                    if lines.count % 60 == 0 { try? lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8) }
                }
                try? await Task.sleep(for: .milliseconds(5))
            }
            processor.panic()
            report = String(format: "Stress test: %.0f s, overloads %d, max dsp %.0f%%, max memory %.0f MB — %@",
                            ProcessInfo.processInfo.systemUptime - start, overloads.load(ordering: .relaxed), maxLoad * 100, maxMem, url.lastPathComponent)
            lines.append("# " + report)
            try? lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
            state.hud = report
            listener = nil
            task = nil
        }
    }

    func stop() { task?.cancel() }

    private nonisolated func countOverload() { overloads.add(1, ordering: .relaxed) }

    static func memoryMB() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let kr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return kr == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : 0
    }
}
