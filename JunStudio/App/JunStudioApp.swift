import AppKit
import SwiftUI

@main
struct JunStudioApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var state = AppState()
    @State private var dev = DevHarness()
    @State private var stress: StressTest?

    var body: some Scene {
        WindowGroup {
            LiveView(state: state)
                .frame(minWidth: 1280, minHeight: 800)
                .task {
                    delegate.state = state
                    stress = StressTest(state: state)
                    await state.start()
                    // Headless check: `open JunStudio.app --args -stressSeconds 300 -stressMute YES -stressQuit YES`
                    let d = UserDefaults.standard
                    let seconds = d.double(forKey: "stressSeconds")
                    if seconds > 0, let stress {
                        if d.bool(forKey: "stressMute") { state.setMasterOptions(volume: 0) }
                        stress.run(duration: seconds)
                        if d.bool(forKey: "stressQuit") {
                            while stress.running { try? await Task.sleep(for: .seconds(1)) }
                            NSApp.terminate(nil)
                        }
                    }
                }
                .preferredColorScheme(.dark)
                // Spec 5.6.6: closing the window is blocked while locked (close button and ⌘W).
                .windowDismissBehavior(state.locked ? .disabled : .enabled)
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button("설정…") { state.openPanel(.settings) }.keyboardShortcut(",", modifiers: .command).disabled(state.locked)
            }
            CommandMenu("연주") {
                Button("다음 파트") { Task { await state.navigate(.nextPart) } }.keyboardShortcut(.rightArrow, modifiers: [])
                Button("이전 파트") { Task { await state.navigate(.prevPart) } }.keyboardShortcut(.leftArrow, modifiers: [])
                Button("다음 곡") { Task { await state.navigate(.nextSong) } }.keyboardShortcut(.rightArrow, modifiers: .option)
                Button("이전 곡") { Task { await state.navigate(.prevSong) } }.keyboardShortcut(.leftArrow, modifiers: .option)
                Divider()
                Button("PANIC (모든 음 끄기)") { state.panic() }.keyboardShortcut(".", modifiers: .command)
                Button("셋리스트") { state.openPanel(.setlist) }.keyboardShortcut("l", modifiers: .command).disabled(state.locked)
                Button("패치 브라우저") { state.openPanel(.browser) }.keyboardShortcut("b", modifiers: .command).disabled(state.locked)
                Button("패치 디자이너") { state.designerStart = nil; state.openPanel(.designer) }.keyboardShortcut("d", modifiers: .command).disabled(state.locked)
                Button("패널 닫기") { state.openPanel(nil) }.keyboardShortcut(.escape, modifiers: [])
            }
            if DevHarness.enabled, let stress { DevCommands(harness: dev, stress: stress) }
        }
    }
}

/// Confirms quitting while worship lock is on (spec 5.6.6).
final class AppDelegate: NSObject, NSApplicationDelegate {
    @MainActor var state: AppState?

    func applicationWillFinishLaunching(_ notification: Notification) {
        // A live instrument must never be quit by macOS to reclaim memory (automatic/sudden termination).
        ProcessInfo.processInfo.automaticTerminationSupportEnabled = false
        ProcessInfo.processInfo.disableSuddenTermination()
        MainActor.assumeIsolated { SingleInstall.enforce() }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        MainActor.assumeIsolated {
            state?.saveSession()
            guard state?.locked == true else { return .terminateNow }
            let alert = NSAlert()
            alert.messageText = "예배 잠금 중이에요"
            alert.informativeText = "정말 JunStudio를 종료할까요? 소리가 멈춥니다."
            alert.addButton(withTitle: "계속 연주")
            alert.addButton(withTitle: "종료")
            return alert.runModal() == .alertSecondButtonReturn ? .terminateNow : .terminateCancel
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
