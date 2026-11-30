import SwiftUI

@main
struct JunKeysApp: App {
    @State private var dev = DevHarness()

    var body: some Scene {
        WindowGroup {
            ZStack(alignment: .bottomLeading) {
                Color.black
                Text(dev.status).font(.system(size: 12, design: .monospaced)).foregroundStyle(.white).padding(8)
            }
            .frame(minWidth: 1280, minHeight: 800)
        }
        .commands { if DevHarness.enabled { DevCommands(harness: dev) } }
    }
}
