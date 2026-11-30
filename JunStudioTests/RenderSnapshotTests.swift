import AppKit
import SwiftUI
import Testing
import JunStudioCore
@testable import JunStudio

/// Writes PNGs of UI pieces to /tmp/claude-501 for visual review; asserts they render.
@MainActor @Suite struct RenderSnapshotTests {
    static func write(_ view: some View, _ name: String, scale: CGFloat = 1) -> Bool {
        let r = ImageRenderer(content: view)
        r.scale = scale
        guard let img = r.nsImage, let tiff = img.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { return false }
        try? FileManager.default.createDirectory(atPath: "/tmp/claude-501", withIntermediateDirectories: true)
        return (try? png.write(to: URL(fileURLWithPath: "/tmp/claude-501/\(name).png"))) != nil
    }

    @Test func componentsRender() {
        let v = HStack(alignment: .top, spacing: 16) {
            Knob(label: "Pad Verb", koLabel: "패드 리버브", value: 0.62, defaultValue: 0.5, color: Theme.color(.pad), ccLabel: "CC 21", onChange: { _ in })
            Knob(label: "Shimmer", koLabel: "시머", value: 0.3, defaultValue: 0.5, color: Theme.color(.pad), pickupDot: 0.8, onChange: { _ in })
            Fader(db: -6, defaultDb: -6, color: Theme.color(.piano), onChange: { _ in })
            LedMeter(levelDb: -8, clipped: true).frame(height: 260)
            VStack {
                ToggleKey(title: "OCTAVE", on: true, color: Theme.color(.piano), action: {})
                ToggleKey(title: "BRIGHT", on: false, color: Theme.color(.piano), action: {})
                ToggleKey(title: "LESLIE FAST", on: false, color: Theme.color(.organ), enabled: false, action: {})
            }
            HStack {
                DronePad(title: "G", lit: true, songKey: true, action: {})
                DronePad(title: "A", lit: false, action: {})
            }
        }
        .padding(20)
        .background(Theme.panel)
        #expect(Self.write(v, "jk-components", scale: 2))
    }

    @Test func liveViewRenders() async {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("jk-live-\(UUID().uuidString)")
        let state = AppState(dataRoot: root, engineMode: .offline(sampleRate: 48000, maxFrames: 4096))
        await state.start()
        await state.go(to: SetCursor(song: 1, part: 1)) // Full Band Keys: 5 layers
        state.setTranspose(2)
        state.playDrone(.a)
        #expect(Self.write(LiveView(state: state).frame(width: 1470, height: 956), "jk-live", scale: 1))
    }
}
