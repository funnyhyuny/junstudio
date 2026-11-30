/// Keeps exactly one JunStudio installed, in /Applications (the updater swaps it in place there).
public enum InstallPlan {
    public static let target = "/Applications/JunStudio.app"

    public struct Copy: Equatable, Sendable {
        public let path: String
        public let build: Int
        public init(path: String, build: Int) { self.path = path; self.build = build }
    }

    public enum MoveAction: Equatable, Sendable { case install, replace, openInstalled }

    public static func needsMove(running: String) -> Bool { running != target }

    /// What a copy running outside /Applications does when the user agrees to move it.
    /// A newer installed copy wins, so an old download never overwrites it.
    public static func moveAction(runningBuild: Int, installedBuild: Int?) -> MoveAction {
        guard let installed = installedBuild else { return .install }
        return installed > runningBuild ? .openInstalled : .replace
    }

    /// Other copies to send to the Trash: not newer than the running one, CI-built (build > 1),
    /// and not in a place the app or the developer owns (translocation mounts, build folders,
    /// ~/Library such as the updater's AppBackup, or any Trash).
    public static func duplicates(running: String, build: Int, others: [Copy]) -> [String] {
        others.filter { c in
            c.path != running && c.path != target && c.build > 1 && c.build <= build && !isProtected(c.path)
        }.map(\.path)
    }

    static func isProtected(_ path: String) -> Bool {
        let p = path.lowercased()
        let parts = p.split(separator: "/")
        return parts.contains { ["build", "deriveddata", ".trash", "apptranslocation", "library"].contains(String($0)) }
    }
}
