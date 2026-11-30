import Testing
@testable import JunStudioCore

@Suite struct NavigationTests {
    func song(_ title: String, _ parts: [String]) -> Song {
        Song(title: title, key: .g, tempo: 72, parts: parts.map { Part(name: $0, patch: "p") })
    }

    var set: SetList {
        SetList(name: "s", songs: [song("주 은혜임을", ["Verse", "Chorus"]), song("Second", ["Intro"]), song("Third", ["A", "B", "C"])])
    }

    func c(_ s: Int, _ p: Int) -> SetCursor { SetCursor(song: s, part: p) }

    @Test func nextPartCrossesIntoNextSong() { #expect(set.move(c(0, 1), .nextPart) == c(1, 0)) }

    @Test func nextAtEndStays() { #expect(set.move(c(2, 2), .nextPart) == c(2, 2)) }

    @Test func prevPartGoesToPreviousSongLastPart() { #expect(set.move(c(1, 0), .prevPart) == c(0, 1)) }

    @Test func songCommandsGoToFirstPart() {
        #expect(set.move(c(0, 1), .nextSong) == c(1, 0))
        #expect(set.move(c(2, 2), .prevSong) == c(1, 0))
        #expect(set.move(c(0, 1), .prevSong) == c(0, 1))
    }

    @Test func skipsSongWithoutParts() {
        var s = set
        s.songs[1].parts = []
        #expect(s.move(c(0, 1), .nextPart) == c(2, 0))
        #expect(s.move(c(2, 0), .prevPart) == c(0, 1))
    }

    @Test func upcomingShowsNextPartOrSong() {
        #expect(set.upcoming(after: c(0, 0)) == .part("Chorus"))
        #expect(set.upcoming(after: c(0, 1)) == .song("Second"))
        #expect(set.upcoming(after: c(2, 2)) == nil)
    }

    @Test func clampFixesStaleCursor() {
        #expect(set.clamp(c(5, 9)) == c(2, 2))
        #expect(set.clamp(c(0, 7)) == c(0, 1))
        #expect(SetList(name: "e", songs: []).clamp(c(3, 3)) == c(0, 0))
    }

    @Test func debouncerDropsBounce() {
        var d = NavDebouncer()
        let results = [0, 0.1, 0.35].map { d.accept(now: $0) }
        #expect(results == [true, false, true])
    }

    @Test func templateHasOneVersePart() {
        let s = Song.template(title: "새 곡")
        #expect(s.parts.map(\.name) == ["Verse"])
        #expect(s.tempo == 72)
        #expect(s.key == .c)
    }
}
