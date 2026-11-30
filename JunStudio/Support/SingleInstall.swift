import AppKit
import JunStudioCore

/// One running JunStudio, one installed copy in /Applications (where the updater swaps it).
/// Runs before any window or audio starts. Skipped in Debug builds and tests.
@MainActor enum SingleInstall {
    private static var bundleID: String { Bundle.main.bundleIdentifier ?? "app.junstudio.JunStudio" }

    /// Call from `applicationWillFinishLaunching`. Exits the process when another copy takes over.
    static func enforce() {
        #if !DEBUG
        if let other = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .first(where: { $0.processIdentifier != getpid() }) {
            other.activate()
            exit(0)
        }
        let here = Bundle.main.bundleURL
        if InstallPlan.needsMove(running: here.path) {
            if offerMove(from: here) { exit(0) }
        } else {
            trashDuplicates()
        }
        #endif
    }

    private static func build(at url: URL) -> Int? {
        guard let info = NSDictionary(contentsOf: url.appendingPathComponent("Contents/Info.plist")),
              let v = info["CFBundleVersion"] as? String else { return nil }
        return Int(v)
    }

    /// Returns true when this process should quit (the installed copy is being opened instead).
    private static func offerMove(from source: URL) -> Bool {
        let alert = NSAlert()
        alert.messageText = "JunStudio를 응용 프로그램 폴더로 옮길까요?"
        alert.informativeText = "JunStudio는 응용 프로그램 폴더에 하나만 둡니다. 그래야 업데이트가 되고 중복 설치가 생기지 않아요. 예전 JunStudio가 있으면 휴지통으로 옮겨요."
        alert.addButton(withTitle: "옮기기")
        alert.addButton(withTitle: "이번만 여기서 실행")
        guard alert.runModal() == .alertFirstButtonReturn else { return false }

        let target = URL(fileURLWithPath: InstallPlan.target)
        let fm = FileManager.default
        let mine = build(at: source) ?? 0
        let installed = fm.fileExists(atPath: target.path) ? build(at: target) ?? 0 : nil
        do {
            switch InstallPlan.moveAction(runningBuild: mine, installedBuild: installed) {
            case .openInstalled:
                relaunch(target)
                return true
            case .replace:
                try fm.trashItem(at: target, resultingItemURL: nil)
            case .install:
                break
            }
            try run("/usr/bin/ditto", [source.path, target.path])
            // This copy already passed Gatekeeper (it is running). Without this the copy in
            // /Applications would be quarantined and translocated again on every launch.
            try run("/usr/bin/xattr", ["-dr", "com.apple.quarantine", target.path])
            if !source.path.contains("/AppTranslocation/") {
                try? fm.trashItem(at: source, resultingItemURL: nil)
            }
            relaunch(target)
            return true
        } catch {
            let fail = NSAlert()
            fail.messageText = "옮기지 못했어요"
            fail.informativeText = "\(error.localizedDescription)\n이번에는 지금 위치에서 실행합니다."
            fail.runModal()
            return false
        }
    }

    /// Older copies elsewhere (Downloads, Desktop…) go to the Trash; a newer download is left alone.
    private static func trashDuplicates() {
        let urls = NSWorkspace.shared.urlsForApplications(withBundleIdentifier: bundleID)
        let copies = urls.compactMap { u in build(at: u).map { InstallPlan.Copy(path: u.path, build: $0) } }
        let doomed = InstallPlan.duplicates(running: InstallPlan.target, build: build(at: Bundle.main.bundleURL) ?? 0, others: copies)
        let moved = doomed.filter { (try? FileManager.default.trashItem(at: URL(fileURLWithPath: $0), resultingItemURL: nil)) != nil }
        guard !moved.isEmpty else { return }
        let alert = NSAlert()
        alert.messageText = "중복된 JunStudio \(moved.count)개를 휴지통으로 옮겼어요"
        alert.informativeText = moved.joined(separator: "\n")
        alert.runModal()
    }

    /// Opens the app once this process has exited, so the single-instance check does not bounce it.
    private static func relaunch(_ app: URL) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "while kill -0 \(getpid()) 2>/dev/null; do sleep 0.2; done; /usr/bin/open \"$0\"", app.path]
        try? p.run()
    }

    private static func run(_ tool: String, _ args: [String]) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        try p.run()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else {
            throw NSError(domain: "JunStudio", code: Int(p.terminationStatus),
                          userInfo: [NSLocalizedDescriptionKey: "\(URL(fileURLWithPath: tool).lastPathComponent) 실패 (\(p.terminationStatus))"])
        }
    }
}
