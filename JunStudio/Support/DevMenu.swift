import AVFoundation
import AppKit
import JunStudioCore
import SwiftUI

/// P0 harness (spec 8 P0): load one AU, play it from MIDI, dump/restore state, show latency.
/// Shown when the app is launched with ⌥ held, or in Debug builds.
@MainActor @Observable final class DevHarness {
    static var enabled: Bool {
        #if DEBUG
        true
        #else
        NSEvent.modifierFlags.contains(.option)
        #endif
    }

    var status = ""
    private let engine = AVAudioEngine()
    private var unit: AVAudioUnit?
    private var midi: MIDIInput?
    private var overloads: AnyObject?
    private var overloadCount = 0

    func load(_ id: AUComponentID) async {
        do {
            if let u = unit { engine.disconnectNodeOutput(u); engine.detach(u) }
            let u = try await PluginHost.instantiate(id)
            engine.attach(u)
            engine.connect(u, to: engine.mainMixerNode, format: nil)
            if let out = DeviceInfo.defaultOutput() {
                try? DeviceInfo.setBufferFrames(128, out)
                if overloads == nil {
                    overloads = DeviceInfo.onOverload(out) { Task { @MainActor in DevHarness.shared?.overloadCount += 1 } }
                }
            }
            if !engine.isRunning { try engine.start() }
            unit = u
            let sender = u.auAudioUnit.scheduleMIDIEventBlock.map(MIDISender.init)
            midi = try MIDIInput { e in sender?.send(e) }
            status = "Loaded \(u.auAudioUnit.componentName ?? "?") — MIDI: \(midi?.sourceNames.joined(separator: ", ") ?? "-")"
        } catch {
            status = "Load failed: \(error)"
        }
    }

    func dumpState() {
        guard let u = unit else { status = "No unit"; return }
        do {
            let data = try PluginHost.state(of: u)
            let name = (try? JSONEncoder().encode(u.auAudioUnit.componentName ?? "unit")).map { String(decoding: $0, as: UTF8.self) } ?? "unit"
            let url = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("junstudio-state-\(name.filter(\.isLetter)).plist")
            try data.write(to: url)
            status = "State written: \(url.path)"
        } catch { status = "Dump failed: \(error)" }
    }

    func restoreState() {
        guard let u = unit else { status = "No unit"; return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.propertyList]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try PluginHost.restore(Data(contentsOf: url), into: u)
            status = "State restored from \(url.lastPathComponent)"
        } catch { status = "Restore failed: \(error)" }
    }

    func showLatency() {
        guard let out = DeviceInfo.defaultOutput() else { status = "No output device"; return }
        let l = DeviceInfo.latencyFrames(out)
        let ms = outputLatencyMs(bufferFrames: DeviceInfo.bufferFrames(out), deviceLatency: l.device, safetyOffset: l.safety,
                                 streamLatency: l.stream, sampleRate: DeviceInfo.nominalSampleRate(out))
        status = String(format: "%@ — buffer %d @ %.0f Hz → %.2f ms — overloads %d", DeviceInfo.name(out),
                        DeviceInfo.bufferFrames(out), DeviceInfo.nominalSampleRate(out), ms, overloadCount)
    }

    static weak var shared: DevHarness?
    init() { DevHarness.shared = self }
}

struct DevCommands: Commands {
    let harness: DevHarness
    let stress: StressTest
    @State private var showLoad = false

    var body: some Commands {
        CommandMenu("Developer") {
            Button("Load Vital (aumu/Vita/Tyte)") { Task { await harness.load(.init(type: "aumu", subtype: "Vita", manufacturer: "Tyte")) } }
            Button("Load Apple Sampler") { Task { await harness.load(.init(type: "aumu", subtype: "samp", manufacturer: "appl")) } }
            Button("Load AU…") { DevLoadPanel.show(harness) }
            Divider()
            Button("Dump State to Desktop") { harness.dumpState() }
            Button("Restore State from File…") { harness.restoreState() }
            Button("Show Latency") { harness.showLatency() }
            Divider()
            Button("Run Stress Test (2h)") { stress.run(duration: 7200) }
            Button("Run Stress Test (5 min)") { stress.run(duration: 300) }
            Button("Stop Stress Test") { stress.stop() }
        }
    }
}

/// Asks for "type subtype manufacturer" (e.g. `aumu Vita Tyte`).
enum DevLoadPanel {
    @MainActor static func show(_ harness: DevHarness) {
        let alert = NSAlert()
        alert.messageText = "Load AU (type subtype manufacturer)"
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        field.stringValue = "aumu Vita Tyte"
        alert.accessoryView = field
        alert.addButton(withTitle: "Load")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let p = field.stringValue.split(separator: " ").map(String.init)
        guard p.count == 3 else { harness.status = "Need 3 four-char codes"; return }
        Task { await harness.load(.init(type: p[0], subtype: p[1], manufacturer: p[2])) }
    }
}
