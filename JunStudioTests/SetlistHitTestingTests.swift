import AppKit
import SwiftUI
import Testing
import JunStudioCore
@testable import JunStudio

@MainActor @Suite(.serialized) struct SetlistHitTestingTests {
    // AppKit-backed List controls must not inherit the live rig's scale transform:
    // their displayed positions can otherwise disagree with their mouse input regions.
    @Test(arguments: [CGSize(width: 1280, height: 800), CGSize(width: 1920, height: 1080)])
    func drawerNativeControlsUseWindowCoordinates(size: CGSize) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("jk-hit-\(UUID().uuidString)")
        let state = AppState(dataRoot: root, engineMode: .offline(sampleRate: 48000, maxFrames: 4096))
        state.setList = SetList(name: "테스트", songs: [.template(title: "테스트 곡")])
        state.openPanel(.setlist)
        let host = NSHostingView(rootView: LiveView(state: state))
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = host
        window.orderFront(nil)
        defer { window.orderOut(nil) }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(200))
        host.layoutSubtreeIfNeeded()
        var scrollViews: [NSScrollView] = []
        func collect(_ view: NSView) {
            if let scroll = view as? NSScrollView { scrollViews.append(scroll) }
            view.subviews.forEach(collect)
        }
        collect(host)
        #expect(!scrollViews.isEmpty)
        for scroll in scrollViews {
            let displayed = scroll.convert(scroll.bounds, to: host)
            #expect(abs(displayed.width - scroll.bounds.width) < 1)
            #expect(abs(displayed.height - scroll.bounds.height) < 1)
            #expect(displayed.minX >= 0 && displayed.maxX <= host.bounds.width + 1)
        }
    }
}
