import AppKit
import CryptoKit
import Foundation
import JunKeysCore
import Observation

/// In-app update (spec 5.7.2): every push to main publishes a build to the public releases repo.
/// The app checks it, shows `새 버전` in the song band, and on click downloads, verifies,
/// swaps the app bundle with a small shell script after quitting, and relaunches.
@MainActor @Observable final class Updater {
    enum Status: Equatable {
        case idle
        case available(ReleaseInfo)
        case downloading
        case installing
        case failed(String, ReleaseInfo)
    }

    private(set) var status: Status = .idle

    static let feed = URL(string: "https://api.github.com/repos/funnyhyuny/junkeys-releases/releases/latest")!
    @ObservationIgnored private var loop: Task<Void, Never>?

    var localBuild: Int { Int(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "") ?? 0 }

    /// Checks now, then every 6 hours. Offline or no release yet: stays quiet.
    func startChecking(every interval: Duration = .seconds(6 * 3600)) {
        guard loop == nil else { return }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                await self?.check()
                try? await Task.sleep(for: interval)
            }
        }
    }

    func check() async {
        switch status {
        case .downloading, .installing, .failed: return
        case .idle, .available: break
        }
        var req = URLRequest(url: Self.feed, timeoutInterval: 20)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let info = try? ReleaseInfo.parse(data) else { return }
        status = info.isNewer(thanBuild: localBuild) ? .available(info) : .idle
    }

    func install(_ info: ReleaseInfo) async {
        let app = Bundle.main.bundleURL
        do {
            if app.path.contains("/AppTranslocation/") {
                throw UpdateError("JunStudio를 응용 프로그램 폴더로 옮긴 뒤 다시 실행해 주세요")
            }
            guard FileManager.default.isWritableFile(atPath: app.deletingLastPathComponent().path) else {
                throw UpdateError("\(app.deletingLastPathComponent().path) 폴더에 쓸 권한이 없어요")
            }
            status = .downloading
            let work = FileManager.default.temporaryDirectory.appendingPathComponent("JunStudioUpdate-\(info.build)")
            try? FileManager.default.removeItem(at: work)
            try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)

            let (tmp, resp) = try await URLSession.shared.download(from: info.zipURL)
            guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw UpdateError("새 버전을 받지 못했어요") }
            let zip = work.appendingPathComponent(ReleaseInfo.assetName)
            try FileManager.default.moveItem(at: tmp, to: zip)
            if let want = info.sha256 {
                let got = SHA256.hash(data: try Data(contentsOf: zip, options: .mappedIfSafe)).map { String(format: "%02x", $0) }.joined()
                guard got == want else { throw UpdateError("받은 파일이 손상됐어요. 다시 시도해 주세요") }
            }

            status = .installing
            try run("/usr/bin/ditto", ["-x", "-k", zip.path, work.path])
            let newApp = work.appendingPathComponent("JunStudio.app")
            try verify(newApp, build: info.build)
            try launchSwap(newApp: newApp, target: app, work: work)
            NSApp.terminate(nil)
        } catch {
            status = .failed((error as? UpdateError)?.message ?? "업데이트하지 못했어요: \(error.localizedDescription)", info)
        }
    }

    /// The downloaded bundle must be our app, the promised build, and intact.
    private func verify(_ newApp: URL, build: Int) throws {
        guard let plist = NSDictionary(contentsOf: newApp.appendingPathComponent("Contents/Info.plist")),
              plist["CFBundleIdentifier"] as? String == Bundle.main.bundleIdentifier,
              Int(plist["CFBundleVersion"] as? String ?? "") == build else {
            throw UpdateError("받은 파일이 JunStudio 새 버전이 아니에요")
        }
        try run("/usr/bin/codesign", ["--verify", "--deep", "--strict", newApp.path])
    }

    /// Waits for this process to exit, keeps the old app as a one-step backup, puts the new one in place,
    /// and relaunches. If the copy fails, the old app goes back and is reopened.
    private func launchSwap(newApp: URL, target: URL, work: URL) throws {
        let backup = DataStore.defaultRoot.appendingPathComponent("AppBackup")
        let script = work.appendingPathComponent("swap.sh")
        try Self.swapScript.write(to: script, atomically: true, encoding: .utf8)
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = [script.path, String(ProcessInfo.processInfo.processIdentifier), target.path, newApp.path, backup.path]
        try p.run()
    }

    static let swapScript = #"""
    #!/bin/sh
    pid="$1"; target="$2"; new="$3"; backup="$4"
    i=0
    while kill -0 "$pid" 2>/dev/null; do
      sleep 0.2; i=$((i+1))
      [ "$i" -gt 300 ] && exit 1   # quit was cancelled: leave everything as is
    done
    mkdir -p "$backup" && rm -rf "$backup/JunStudio.app"
    if mv "$target" "$backup/JunStudio.app"; then
      if ditto "$new" "$target"; then
        xattr -dr com.apple.quarantine "$target" 2>/dev/null
      else
        rm -rf "$target"; mv "$backup/JunStudio.app" "$target"
      fi
    fi
    open "$target"
    """#

    private func run(_ tool: String, _ args: [String]) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        try p.run()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { throw UpdateError("\(URL(fileURLWithPath: tool).lastPathComponent) 실패 (\(p.terminationStatus))") }
    }
}

struct UpdateError: Error {
    let message: String
    init(_ message: String) { self.message = message }
}
