import Foundation
import Testing
@testable import InkcrateCore

struct CoreSafetyTests {
    @Test func rejectsTraversalAndAbsolutePaths() {
        #expect(throws: InkcrateError.self) {
            try PathSafety.validate(relativePath: "../secret.mp3")
        }
        #expect(throws: InkcrateError.self) {
            try PathSafety.validate(relativePath: "/etc/passwd")
        }
        #expect(throws: InkcrateError.self) {
            try PathSafety.validate(relativePath: "Artist/../../x.flac")
        }
        #expect(throws: InkcrateError.self) {
            try PathSafety.validate(relativePath: "Artist//Track.flac")
        }
    }

    @Test func acceptsOrdinaryRelativePaths() throws {
        try PathSafety.validate(relativePath: "Artist/Album/01 - Track.flac")
        try PathSafety.validate(relativePath: "Track.mp3")
    }

    @Test func relativePathAndResolveRoundTrip() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("inkcrate-core-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("Album/track.flac")
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data([1, 2, 3]).write(to: file)

        let relative = try PathSafety.relativePath(of: file, in: root)
        #expect(relative == "Album/track.flac")
        let resolved = try PathSafety.resolve(relativePath: relative, in: root)
        #expect(PathSafety.canonical(resolved) == PathSafety.canonical(file))
    }

    @Test func symlinkOutsideRootIsNotContained() throws {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("inkcrate-symlink-\(UUID().uuidString)", isDirectory: true)
        let root = base.appendingPathComponent("root", isDirectory: true)
        let outside = base.appendingPathComponent("outside", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: base) }

        let link = root.appendingPathComponent("escape")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: outside)
        #expect(PathSafety.isContained(link, in: root) == false)
    }
}

struct M3U8Tests {
    @Test func rendersExtm3uAndRelativePaths() throws {
        let text = try M3U8.render([
            M3U8Track(relativePath: "A/01.flac", duration: 125.4, title: "One"),
            M3U8Track(relativePath: "B/02.mp3", duration: nil, title: "Two"),
        ])
        #expect(text == "#EXTM3U\n#EXTINF:125,One\nA/01.flac\n#EXTINF:-1,Two\nB/02.mp3\n")
    }

    @Test func rejectsLineBreaksInPaths() {
        #expect(throws: InkcrateError.self) {
            try M3U8.render([M3U8Track(relativePath: "A/\n01.flac")])
        }
    }

    @Test func rejectsTraversal() {
        #expect(throws: InkcrateError.self) {
            try M3U8.render([M3U8Track(relativePath: "../outside.flac")])
        }
    }
}

struct FTSQueryTests {
    @Test func quotesOperatorsAndPrefixesTokens() {
        #expect(FTSQuery.sanitize("beatles") == "\"beatles\"*")
        #expect(FTSQuery.sanitize("  Hey   Jude ") == "\"Hey\"* \"Jude\"*")
        #expect(FTSQuery.sanitize("foo OR bar") == "\"foo\"* \"OR\"* \"bar\"*")
        #expect(FTSQuery.sanitize("a\"b") == "\"a\"* \"b\"*")
    }

    @Test func rejectsEmptyInput() {
        #expect(FTSQuery.sanitize("   ") == nil)
        #expect(FTSQuery.sanitize("!!!") == nil)
    }

    @Test func capsTokenCount() {
        let query = FTSQuery.sanitize("one two three four five six seven eight nine ten")
        #expect(query?.components(separatedBy: " ").count == 8)
    }
}

struct SortAndFormatTests {
    @Test func ignoresLeadingArticlesAndDiacritics() {
        #expect(SortKey.make("The Beatles") == "beatles")
        #expect(SortKey.make("A Tribe Called Quest") == "tribe called quest")
        #expect(SortKey.make("Björk") == "bjork")
        #expect(SortKey.make("  Ágætis   byrjun ") == "agaetis byrjun")
    }

    @Test func formatsDurations() {
        #expect(Format.duration(nil) == "—")
        #expect(Format.duration(65) == "1:05")
        #expect(Format.duration(3_725) == "1:02:05")
        #expect(!Format.countsAsPlay(position: 29, duration: 60))
        #expect(Format.countsAsPlay(position: 30, duration: 60))
        #expect(!Format.countsAsPlay(position: 10, duration: 0))
        #expect(Format.trackNumber(disc: 2, track: 3) == "2.03")
        #expect(Format.trackNumber(disc: 1, track: 3) == "03")
    }
}

struct ASCIIArtTests {
    @Test func plateIsDeterministicAndBounded() {
        let first = ASCIIArt.plate(seed: "album-1", columns: 24, rows: 14)
        let second = ASCIIArt.plate(seed: "album-1", columns: 24, rows: 14)
        #expect(first == second)
        #expect(first.count == 14)
        #expect(first.allSatisfy { $0.count == 24 })
        #expect(ASCIIArt.plate(seed: "album-2", columns: 24, rows: 14) != first)
    }

    @Test func initialsAreSafe() {
        #expect(ASCIIArt.initials("Kind of Blue") == "KO")
        #expect(ASCIIArt.initials("") == "?")
        #expect(ASCIIArt.initials("!!!") == "!")
    }
}

struct PlaybackKeyTests {
    @Test func bareSpaceTogglesPlayback() {
        #expect(PlaybackKeys.action(keyCode: PlaybackKeys.KeyCode.space, modifiers: [], isTextEditing: false) == .playPause)
        #expect(PlaybackKeys.action(keyCode: PlaybackKeys.KeyCode.space, modifiers: [], isTextEditing: true) == nil)
    }

    @Test func commandShortcutsSurviveTextEditing() {
        #expect(
            PlaybackKeys.action(
                keyCode: PlaybackKeys.KeyCode.k,
                modifiers: [.command],
                isTextEditing: true
            ) == .openPalette
        )
        #expect(
            PlaybackKeys.action(
                keyCode: PlaybackKeys.KeyCode.rightArrow,
                modifiers: [.command],
                isTextEditing: false
            ) == .nextTrack
        )
    }

    @Test func arrowsSeekWithoutModifiers() {
        #expect(
            PlaybackKeys.action(
                keyCode: PlaybackKeys.KeyCode.leftArrow,
                modifiers: [],
                isTextEditing: false
            ) == .seekBackward(seconds: 5)
        )
        #expect(
            PlaybackKeys.action(
                keyCode: PlaybackKeys.KeyCode.upArrow,
                modifiers: [],
                isTextEditing: false
            ) == .volumeUp
        )
    }
}
