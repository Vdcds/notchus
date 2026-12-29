// swiftc -parse-as-library Sources/Notchus/Services/Lyrics.swift Tests/LyricsTests.swift -o /tmp/lyrics-tests && /tmp/lyrics-tests
import Foundation

@main
struct LyricsTests {
    static func main() throws {
        let parsed = TimedLyrics("""
        [ar:Test]
        [00:05.50][01:05.500]First light
        [00:15]Second light
        [00:11.100]
        [offset:+250]
        """)!
        precondition(parsed.lines.map(\.time) == [5.25, 10.85, 14.75, 65.25])
        precondition(parsed.lines[1].text.isEmpty)
        precondition(parsed.activeIndex(at: 5.24) == nil)
        precondition(parsed.activeIndex(at: 5.25) == 0)
        precondition(parsed.activeIndex(at: 12) == 1)
        precondition(parsed.activeIndex(at: 80) == 3)
        precondition(parsed.activeIndex(at: 20) == 2)
        precondition(TimedLyrics("[00:00]\n[garbage]") == nil)
        precondition(TimedLyrics("[00:70]Bad timestamp") == nil)
        let q = LyricsQuery(title: "Test Artist – First Light (Official Music Video)", artist: "", duration: 104)
        precondition(q.artist == "Test Artist" && q.title == "First Light")
        precondition(LyricsQuery(title: "Test Artist - First Light [Official Audio]", artist: "TestArtistVEVO", duration: 104, isVideo: true) == q)
        precondition(LyricsQuery(title: "First Light", artist: "Test Artist - Topic", duration: 104, isVideo: true) == q)
        let data = Data("""
        [{"trackName":"First Light","artistName":"Other","duration":104,"instrumental":true},
         {"trackName":"First Light","artistName":"Test Artist","duration":122,"instrumental":true},
         {"trackName":"First Light","artistName":"Test Artist","duration":104,"instrumental":false,"plainLyrics":"Daybreak"},
         {"trackName":"First Light","artistName":"Test Artist","duration":104.5,"instrumental":false,"syncedLyrics":"[00:02]Daybreak"}]
        """.utf8)
        let records = try JSONDecoder().decode([LyricsQuery.Record].self, from: data)
        precondition(q.match(records) == .synced(TimedLyrics("[00:02]Daybreak")!))
        precondition(q.match(Array(records.prefix(3))) == .plain("Daybreak"))
        precondition(q.match(Array(records.prefix(2))) == .missing)
        precondition(LyricsQuery(title: "First Light", artist: "", duration: 0).match(records) == .missing)
        precondition(LyricsQuery(title: "First Light", artist: "Other", duration: 0).match(records) == .instrumental)
        print("Lyric timing and track matching tests passed")
    }
}
