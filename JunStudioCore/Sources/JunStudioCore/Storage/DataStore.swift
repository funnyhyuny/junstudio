import Foundation

/// JSON files under `~/Library/Application Support/JunStudio/` (spec 5.4.1).
/// Writes are atomic; setlist saves keep the newest 10 backups.
public struct DataStore: Sendable {
    public let root: URL
    public static let backupLimit = 10

    public init(root: URL) { self.root = root }

    public static var defaultRoot: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("JunStudio")
    }

    var backups: URL { root.appendingPathComponent("Backups") }
    func url(_ name: String) -> URL { root.appendingPathComponent("\(name).json") }

    static func stamp() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd-HHmmss-SSS"
        return f.string(from: Date())
    }

    public func save<T: Encodable>(_ v: T, name: String, backup: Bool) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try enc.encode(v)
        let tmp = root.appendingPathComponent("\(name).json.tmp")
        try data.write(to: tmp)
        if fm.fileExists(atPath: url(name).path) {
            _ = try fm.replaceItemAt(url(name), withItemAt: tmp)
        } else {
            try fm.moveItem(at: tmp, to: url(name))
        }
        if backup { try writeBackup(data, name: name) }
    }

    private func writeBackup(_ data: Data, name: String) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: backups, withIntermediateDirectories: true)
        let stamp = Self.stamp()
        var seq = 0
        var target: URL
        repeat {
            target = backups.appendingPathComponent(String(format: "%@-%@-%04d.json", name, stamp, seq))
            seq += 1
        } while fm.fileExists(atPath: target.path)
        try data.write(to: target, options: .atomic)
        let old = backupFiles(name).dropLast(Self.backupLimit)
        for f in old { try? fm.removeItem(at: f) }
    }

    /// Oldest first.
    func backupFiles(_ name: String) -> [URL] {
        let files = (try? FileManager.default.contentsOfDirectory(at: backups, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.lastPathComponent.hasPrefix("\(name)-") && $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    public func load<T: Decodable>(_ t: T.Type, name: String) throws -> T? {
        guard FileManager.default.fileExists(atPath: url(name).path) else { return nil }
        return try JSONDecoder().decode(T.self, from: Data(contentsOf: url(name)))
    }

    /// Loads, and if the file is corrupt keeps it aside and restores the newest backup that decodes.
    public func loadRecovering<T: Decodable>(_ t: T.Type, name: String) -> (value: T?, recovered: Bool) {
        do {
            return (try load(T.self, name: name), false)
        } catch {
            let fm = FileManager.default
            let aside = root.appendingPathComponent("\(name).corrupt-\(Self.stamp()).json")
            try? fm.moveItem(at: url(name), to: aside)
            for b in backupFiles(name).reversed() {
                guard let data = try? Data(contentsOf: b), let v = try? JSONDecoder().decode(T.self, from: data) else { continue }
                try? data.write(to: url(name), options: .atomic)
                return (v, true)
            }
            return (nil, true)
        }
    }
}
