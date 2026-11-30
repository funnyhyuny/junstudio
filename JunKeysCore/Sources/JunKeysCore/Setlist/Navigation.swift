import Foundation

public enum NavCommand: Sendable, Equatable { case nextPart, prevPart, nextSong, prevSong }

public enum Upcoming: Equatable, Sendable { case part(String), song(String) }

extension SetList {
    private func songsWithParts(after i: Int) -> Int? { songs.indices.first { $0 > i && !songs[$0].parts.isEmpty } }
    private func songsWithParts(before i: Int) -> Int? { songs.indices.last { $0 < i && !songs[$0].parts.isEmpty } }

    /// Moves the cursor. At either end of the set the cursor stays where it is.
    public func move(_ c: SetCursor, _ cmd: NavCommand) -> SetCursor {
        let c = clamp(c)
        guard songs.indices.contains(c.song) else { return c }
        switch cmd {
        case .nextPart:
            if c.part + 1 < songs[c.song].parts.count { return SetCursor(song: c.song, part: c.part + 1) }
            return songsWithParts(after: c.song).map { SetCursor(song: $0, part: 0) } ?? c
        case .prevPart:
            if c.part > 0 { return SetCursor(song: c.song, part: c.part - 1) }
            return songsWithParts(before: c.song).map { SetCursor(song: $0, part: songs[$0].parts.count - 1) } ?? c
        case .nextSong:
            return songsWithParts(after: c.song).map { SetCursor(song: $0, part: 0) } ?? c
        case .prevSong:
            return songsWithParts(before: c.song).map { SetCursor(song: $0, part: 0) } ?? c
        }
    }

    /// What NEXT would show next: another part of this song or the next song.
    public func upcoming(after c: SetCursor) -> Upcoming? {
        let n = move(c, .nextPart)
        guard n != clamp(c) else { return nil }
        return n.song == c.song ? .part(songs[n.song].parts[n.part].name) : .song(songs[n.song].title)
    }

    /// Brings a stale cursor (songs or parts removed) back to the nearest valid position.
    public func clamp(_ c: SetCursor) -> SetCursor {
        guard !songs.isEmpty else { return SetCursor(song: 0, part: 0) }
        var s = min(max(c.song, 0), songs.count - 1)
        if songs[s].parts.isEmpty {
            guard let near = songsWithParts(before: s) ?? songsWithParts(after: s) else { return SetCursor(song: s, part: 0) }
            s = near
        }
        return SetCursor(song: s, part: min(max(c.part, 0), songs[s].parts.count - 1))
    }
}

/// Drops a second navigation press within `interval` seconds (pedal bounce).
public struct NavDebouncer: Sendable {
    public var interval: TimeInterval = 0.3
    private var last: TimeInterval?
    public init(interval: TimeInterval = 0.3) { self.interval = interval }

    public mutating func accept(now: TimeInterval) -> Bool {
        if let l = last, now - l < interval { return false }
        last = now
        return true
    }
}

extension Song {
    public static func template(title: String) -> Song {
        Song(title: title, key: .c, tempo: 72, parts: [Part(name: "Verse", patch: "")])
    }
}
