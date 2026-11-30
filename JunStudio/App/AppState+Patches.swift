import Foundation
import JunStudioCore

/// Patch browser audition and patch designer saving (spec 5.6.7).
/// Audition swaps the current part's patch in memory only; the set list file changes on `keepPreview`.
extension AppState {
    /// Where the browser started: the part to put back when it closes without applying.
    struct PreviewOrigin: Equatable {
        let cursor: SetCursor
        let part: Part
    }

    /// Current position and part, or nil when the set list is empty.
    func previewOrigin() -> PreviewOrigin? {
        guard let part = currentPart else { return nil }
        return PreviewOrigin(cursor: cursor, part: part)
    }

    /// Plays `name` on the origin part (layers, knobs and buttons start fresh). Nothing is saved.
    func previewPatch(_ name: String, from origin: PreviewOrigin) async {
        guard setPart(Part(name: origin.part.name, patch: name), at: origin.cursor) else { return }
        if cursor == origin.cursor, await switchSong() { activatePart() }
    }

    /// Puts the origin part back (browser closed without applying).
    func endPreview(_ origin: PreviewOrigin) async {
        guard setPart(origin.part, at: origin.cursor) else { return }
        if cursor == origin.cursor, await switchSong() { activatePart() }
    }

    /// Keeps the previewed patch in the set list.
    func keepPreview() { saveSetList() }

    /// Puts `name` on the current part, saves the set list and plays it (designer "이 파트에 적용").
    func applyPatch(_ name: String) async {
        guard let origin = previewOrigin(), setPart(Part(name: origin.part.name, patch: name), at: origin.cursor) else { return }
        saveSetList()
        if await switchSong() { activatePart() }
    }

    private func setPart(_ p: Part, at c: SetCursor) -> Bool {
        guard setList.songs.indices.contains(c.song), setList.songs[c.song].parts.indices.contains(c.part) else { return false }
        if setList.songs[c.song].parts[c.part] == p { return false }
        setList.songs[c.song].parts[c.part] = p
        return true
    }

    func reloadLibrary() {
        let bundled = Bundle.main.url(forResource: "Patches", withExtension: nil) ?? store.root.appendingPathComponent("none")
        library = PatchLibrary(bundled: bundled, user: store.patchesFolder)
        library.problems.forEach(report)
    }

    /// Saves a designer patch to the user folder and reloads the library. Returns a message for the user on failure.
    func saveDesignedPatch(_ p: Patch) -> String? {
        do {
            try store.savePatch(p)
            reloadLibrary()
            return nil
        } catch {
            return "저장하지 못했어요: \(error.localizedDescription)"
        }
    }
}
