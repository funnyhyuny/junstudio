import Foundation

/// Bundled patches plus the user's own (`Patches/`); a user patch replaces a bundled one with the same name.
public struct PatchLibrary: Sendable {
    private var byName: [String: Patch] = [:]
    public private(set) var problems: [String] = []

    public init(bundled: URL, user: URL) {
        for dir in [bundled, user] {
            let files = ((try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [])
                .filter { $0.pathExtension == "json" }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
            for f in files {
                do {
                    let p = try JSONDecoder().decode(Patch.self, from: Data(contentsOf: f))
                    try p.validate()
                    byName[p.name] = p
                } catch {
                    problems.append("\(f.lastPathComponent): \(error)")
                }
            }
        }
    }

    public init(patches: [Patch]) {
        for p in patches { byName[p.name] = p }
    }

    public subscript(name: String) -> Patch? { byName[name] }

    public var all: [Patch] { byName.values.sorted { $0.name < $1.name } }
}
