import AVFoundation
import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
import InkcrateCore
@testable import InkcrateLibrary

private func temporaryDirectory() throws -> URL {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("inkcrate-tests-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

private func write(_ path: String, in root: URL, bytes: Int = 16) throws {
    let url = root.appendingPathComponent(path)
    try FileManager.default.createDirectory(
        at: url.deletingLastPathComponent(),
        withIntermediateDirectories: true
    )
    try Data(repeating: 0x41, count: bytes).write(to: url)
}

struct InferredTagsTests {
    @Test func infersArtistAlbumAndTrack() {
        let tags = InferredTags.from(
            relativePath: "Artist/Album/01 - Song.flac",
            rootName: "Music"
        )
        #expect(tags.title == "Song")
        #expect(tags.artist == "Artist")
        #expect(tags.albumArtist == "Artist")
        #expect(tags.album == "Album")
    }

    @Test func infersTitleFromFileNameWithDash() {
        let tags = InferredTags.from(
            relativePath: "Artist - Song.flac",
            rootName: "Music"
        )
        #expect(tags.title == "Song")
        #expect(tags.artist == "Artist")
        #expect(tags.album == "Music")
    }

    @Test func ignoresDiscFolderForAlbum() {
        let tags = InferredTags.from(
            relativePath: "Artist/Album/Disc 1/03 - Song.flac",
            rootName: "Music"
        )
        #expect(tags.title == "Song")
        #expect(tags.artist == "Artist")
        #expect(tags.album == "Album")
    }

    @Test func fallsBackToUnknownArtist() {
        let tags = InferredTags.from(relativePath: "Album/02 Song.mp3", rootName: "Music")
        #expect(tags.title == "Song")
        #expect(tags.artist == "Unknown Artist")
        #expect(tags.album == "Album")
    }
}

struct FileWalkerTests {
    @Test func walksAudioAndIgnoresHiddenAndText() throws {
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        try write("Artist/Album/01 - One.flac", in: root)
        try write(".hidden.flac", in: root)
        try write("Artist/notes.txt", in: root)

        let result = try FileWalker.walk(root: root)
        #expect(result.files.map(\.relativePath) == ["Artist/Album/01 - One.flac"])
    }

    @Test func followsInsideSymlinkAndSkipsOutsideSymlinkAndCycles() throws {
        let base = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: base) }
        let root = base.appendingPathComponent("root", isDirectory: true)
        let outside = base.appendingPathComponent("outside", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        try write("Album/track.flac", in: root)
        try write("secret.flac", in: outside)

        try FileManager.default.createSymbolicLink(
            at: root.appendingPathComponent("loop"),
            withDestinationURL: root
        )
        try FileManager.default.createSymbolicLink(
            at: root.appendingPathComponent("escape"),
            withDestinationURL: outside
        )

        let result = try FileWalker.walk(root: root)
        #expect(result.files.map(\.relativePath) == ["Album/track.flac"])
    }
}

struct ArtworkStoreTests {
    private func pngData() throws -> Data {
        let width = 32
        let height = 32
        let space = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { throw InkcrateError.invalidImage }
        context.setFillColor(red: 0.8, green: 0.2, blue: 0.1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        guard let image = context.makeImage() else { throw InkcrateError.invalidImage }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            data,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else { throw InkcrateError.invalidImage }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw InkcrateError.invalidImage }
        return data as Data
    }

    @Test func storesAndLoadsThumbnail() async throws {
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try ArtworkStore(directory: root.appendingPathComponent("art"))
        let hash = try await store.store(pngData())
        #expect(hash?.count == 64)
        #expect(await store.data(for: hash!) != nil)
        #expect(await store.data(for: "../../etc/passwd") == nil)
    }

    @Test func rejectsInvalidImage() async throws {
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try ArtworkStore(directory: root.appendingPathComponent("art"))
        await #expect(throws: InkcrateError.self) {
            try await store.store(Data("not an image".utf8))
        }
    }
}

struct LibraryDatabaseTests {
    private func sampleTrack(_ name: String, track: Int, duration: Int64 = 60_000) -> ScannedTrack {
        ScannedTrack(
            relativePath: "Artist/Album/\(name).flac",
            title: name,
            artist: "Artist",
            albumArtist: "Artist",
            album: "Album",
            trackNo: track,
            discNo: 1,
            year: 1999,
            genre: "Rock",
            durationMs: duration,
            format: "flac",
            bitrate: 900_000,
            sampleRate: 44_100,
            channels: 2,
            size: 1_024,
            mtime: 1_000,
            artHash: nil
        )
    }

    @Test func upsertsTracksAndSearches() async throws {
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let db = try LibraryDatabase(path: root.appendingPathComponent("library.sqlite"))
        try await db.saveFolder(FolderRef(id: "root", path: "/music"))

        let tracks = [sampleTrack("One", track: 1), sampleTrack("Two", track: 2, duration: 90_000)]
        try await db.upsertTracks(
            tracks,
            folderID: "root",
            newPaths: Set(tracks.map(\.relativePath))
        )
        try await db.refreshAlbumStats(folderID: "root")

        let albums = try await db.albums()
        #expect(albums.count == 1)
        #expect(albums[0].title == "Album")
        #expect(albums[0].trackCount == 2)
        #expect(albums[0].durationMs == 150_000)

        let hits = try await db.searchTracks("one")
        #expect(hits.count == 1)
        #expect(hits[0].title == "One")

        let artistHits = try await db.searchTracks("Artist")
        #expect(artistHits.count == 2)
    }

    @Test func reconciliationMarksMissingTracksUnavailable() async throws {
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let db = try LibraryDatabase(path: root.appendingPathComponent("library.sqlite"))
        try await db.saveFolder(FolderRef(id: "root", path: "/music"))
        let one = sampleTrack("One", track: 1)
        let two = sampleTrack("Two", track: 2)
        try await db.upsertTracks([one, two], folderID: "root", newPaths: [one.relativePath, two.relativePath])

        let missing = try await db.reconcile(folderID: "root", seenPaths: [one.relativePath])
        #expect(missing == 1)
        try await db.refreshAlbumStats(folderID: "root")
        let album = try await db.albums()[0]
        #expect(album.trackCount == 1)
        let tracks = try await db.albumTracks(albumID: album.id)
        #expect(tracks.count == 2)
        #expect(tracks.filter(\.unavailable).count == 1)
    }

    @Test func playlistCRUDKeepsOrder() async throws {
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let db = try LibraryDatabase(path: root.appendingPathComponent("library.sqlite"))
        try await db.saveFolder(FolderRef(id: "root", path: "/music"))
        let one = sampleTrack("One", track: 1)
        let two = sampleTrack("Two", track: 2)
        try await db.upsertTracks([one, two], folderID: "root", newPaths: [one.relativePath, two.relativePath])
        let albumID = try await db.albums()[0].id
        let trackIDs = try await db.albumTracks(albumID: albumID).map(\.id)

        let playlistID = try await db.createPlaylist(name: "Road")
        try await db.addTracks(trackIDs, to: playlistID)
        #expect(try await db.playlists()[0].trackCount == 2)
        try await db.movePlaylistItem(playlistID: playlistID, from: 0, to: 1)
        let reordered = try await db.playlistTracks(playlistID: playlistID).map(\.title)
        #expect(reordered == ["Two", "One"])
        try await db.deletePlaylist(id: playlistID)
        #expect(try await db.playlists().isEmpty)
    }
}

private struct FakeMetadataReader: MetadataReading {
    func read(url: URL) async throws -> TrackMetadata {
        let name = url.deletingPathExtension().lastPathComponent
        let track = name.hasPrefix("01") ? 1 : 2
        return TrackMetadata(
            title: name.replacingOccurrences(of: "01 - ", with: "").replacingOccurrences(of: "02 - ", with: ""),
            artist: "Artist",
            albumArtist: "Artist",
            album: "Album",
            trackNo: track,
            discNo: 1,
            year: 2001,
            durationMs: Int64(track) * 60_000,
            bitrate: 900_000,
            sampleRate: 44_100,
            channels: 2
        )
    }
}

/// Returns no tags so every field is inferred from the path.
private struct PathOnlyMetadataReader: MetadataReading {
    func read(url: URL) async throws -> TrackMetadata {
        TrackMetadata(durationMs: 60_000)
    }
}

/// Writes a real PCM WAV so the AVFoundation metadata path and the scanner's
/// default reader are exercised, not just the fake reader.
private func writeToneWav(to url: URL, seconds: Double = 1.0) throws {
    try FileManager.default.createDirectory(
        at: url.deletingLastPathComponent(),
        withIntermediateDirectories: true
    )
    guard let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1) else {
        throw InkcrateError.invalidImage
    }
    let frames = AVAudioFrameCount(44_100 * seconds)
    guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else {
        throw InkcrateError.invalidImage
    }
    buffer.frameLength = frames
    if let channel = buffer.floatChannelData?[0] {
        for index in 0..<Int(frames) {
            channel[index] = 0
        }
    }
    do {
        let file = try AVAudioFile(forWriting: url, settings: format.settings)
        try file.write(from: buffer)
    }
}

struct RealAudioTests {
    @Test func readsDurationAndTechnicalFields() async throws {
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("tone.wav")
        try writeToneWav(to: url, seconds: 1.5)

        let metadata = try await AVMetadataReader().read(url: url)
        #expect((metadata.durationMs ?? 0) >= 1_300)
        #expect((metadata.sampleRate ?? 0) == 44_100)
        #expect((metadata.channels ?? 0) == 1)
    }

    @Test func scannerIndexesGeneratedWav() async throws {
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let music = root.appendingPathComponent("Music", isDirectory: true)
        let file = music.appendingPathComponent("Band/Album/01 - Tone.wav")
        try writeToneWav(to: file, seconds: 1.0)

        let db = try LibraryDatabase(path: root.appendingPathComponent("library.sqlite"))
        try await db.saveFolder(FolderRef(id: "root", path: music.path))
        let artwork = try ArtworkStore(directory: root.appendingPathComponent("art"))
        let scanner = LibraryScanner(database: db, artwork: artwork)

        let report = try await scanner.scan(root: music, folderID: "root")
        #expect(report.added == 1)
        #expect(report.failed == 0)

        let albums = try await db.albums()
        #expect(albums.count == 1)
        #expect(albums[0].title == "Album")
        #expect(albums[0].artist == "Band")
        #expect(albums[0].durationMs >= 800)
        let tracks = try await db.albumTracks(albumID: albums[0].id)
        #expect(tracks.count == 1)
        #expect(tracks[0].format == "wav")
        #expect(tracks[0].title == "Tone")
        #expect(tracks[0].durationMs >= 800)
    }
}

struct FolderCoverTests {
    @Test func usesSiblingCoverImage() async throws {
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let music = root.appendingPathComponent("Music", isDirectory: true)
        try write("Band/Album/01 - One.flac", in: music)
        let cover = music.appendingPathComponent("Band/Album/cover.jpg")
        try pngData().write(to: cover)

        let db = try LibraryDatabase(path: root.appendingPathComponent("library.sqlite"))
        try await db.saveFolder(FolderRef(id: "root", path: music.path))
        let artwork = try ArtworkStore(directory: root.appendingPathComponent("art"))
        let scanner = LibraryScanner(database: db, artwork: artwork, reader: PathOnlyMetadataReader())
        let report = try await scanner.scan(root: music, folderID: "root")
        #expect(report.added == 1)
        let albums = try await db.albums()
        #expect(albums.count == 1)
        #expect(albums[0].artHash?.count == 64)
    }

    private func pngData() throws -> Data {
        let space = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 32,
            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let image = context.makeImage() else { throw InkcrateError.invalidImage }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
            throw InkcrateError.invalidImage
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw InkcrateError.invalidImage }
        return data as Data
    }
}

struct ScannerTests {
    @Test func scansRescansAndReconciles() async throws {
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let music = root.appendingPathComponent("Music", isDirectory: true)
        try write("Artist/Album/01 - One.flac", in: music)
        try write("Artist/Album/02 - Two.flac", in: music)

        let db = try LibraryDatabase(path: root.appendingPathComponent("library.sqlite"))
        try await db.saveFolder(FolderRef(id: "root", path: music.path))
        let artwork = try ArtworkStore(directory: root.appendingPathComponent("art"))
        let scanner = LibraryScanner(
            database: db,
            artwork: artwork,
            reader: FakeMetadataReader()
        )

        let first = try await scanner.scan(root: music, folderID: "root")
        #expect(first.added == 2)
        #expect(first.failed == 0)
        #expect(first.missing == 0)

        let albums = try await db.albums()
        #expect(albums.count == 1)
        #expect(albums[0].trackCount == 2)
        #expect(albums[0].durationMs == 180_000)
        let tracks = try await db.albumTracks(albumID: albums[0].id)
        #expect(tracks.map(\.title) == ["One", "Two"])

        let second = try await scanner.scan(root: music, folderID: "root")
        #expect(second.added == 0)
        #expect(second.skipped == 2)
        #expect(second.missing == 0)

        try FileManager.default.removeItem(at: music.appendingPathComponent("Artist/Album/02 - Two.flac"))
        let third = try await scanner.scan(root: music, folderID: "root")
        #expect(third.missing == 1)

        let refreshed = try await db.albums()[0]
        #expect(refreshed.trackCount == 1)
        let after = try await db.albumTracks(albumID: refreshed.id)
        #expect(after.filter(\.unavailable).count == 1)
    }

    /// Exercises the batching, inferred-tag, and album-stat paths at the
    /// documented v1 library size. Uses empty files and a fake reader, so it
    /// measures the scanner and database rather than decoders.
    @Test func scansFiveThousandTracks() async throws {
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let music = root.appendingPathComponent("Music", isDirectory: true)
        for index in 0..<5_000 {
            let album = index / 10
            let path = String(
                format: "Artist %03d/Album %03d/%02d - Track %04d.flac",
                album / 10,
                album,
                index % 10 + 1,
                index
            )
            try write(path, in: music)
        }

        let db = try LibraryDatabase(path: root.appendingPathComponent("library.sqlite"))
        try await db.saveFolder(FolderRef(id: "root", path: music.path))
        let artwork = try ArtworkStore(directory: root.appendingPathComponent("art"))
        let scanner = LibraryScanner(
            database: db,
            artwork: artwork,
            reader: PathOnlyMetadataReader()
        )

        let first = try await scanner.scan(root: music, folderID: "root")
        #expect(first.added == 5_000)
        #expect(first.failed == 0)
        #expect(first.missing == 0)

        let albums = try await db.albums()
        #expect(albums.count == 500)
        #expect(albums.reduce(0) { $0 + $1.trackCount } == 5_000)

        let second = try await scanner.scan(root: music, folderID: "root")
        #expect(second.added == 0)
        #expect(second.skipped == 5_000)
        #expect(second.failed == 0)

        _ = try await db.searchTracks("Track")
        _ = try await db.albums()

        var searchWorst: Duration = .zero
        for query in ["Track 2500", "Album 010", "Artist 003", "flac", "2500"] {
            let started = ContinuousClock.now
            let hits = try await db.searchTracks(query)
            searchWorst = max(searchWorst, ContinuousClock.now - started)
            #expect(!hits.isEmpty || query == "flac")
        }
        let shelfStarted = ContinuousClock.now
        let shelf = try await db.albums()
        let shelfElapsed = ContinuousClock.now - shelfStarted
        #expect(shelf.count == 500)
        #expect(shelf.reduce(0) { $0 + $1.trackCount } == 5_000)

        fputs(
            "E1 gate: shelf \(format(shelfElapsed)) search-worst \(format(searchWorst))\n",
            stderr
        )
        #expect(shelfElapsed < .milliseconds(50))
        #expect(searchWorst < .milliseconds(50))
    }

    private func format(_ duration: Duration) -> String {
        let ms = Double(duration.components.seconds) * 1_000
            + Double(duration.components.attoseconds) / 1_000_000_000_000_000
        return String(format: "%.2f ms", ms)
    }

    @Test func sortTagsOverrideDisplayOrder() async throws {
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let db = try LibraryDatabase(path: root.appendingPathComponent("library.sqlite"))
        try await db.saveFolder(FolderRef(id: "root", path: root.path))
        func track(_ title: String, artist: String, sortArtist: String, album: String) -> ScannedTrack {
            ScannedTrack(
                relativePath: "\(artist)/\(album)/\(title).flac",
                title: title,
                artist: artist,
                albumArtist: artist,
                album: album,
                trackNo: 1,
                discNo: 1,
                year: 2001,
                genre: nil,
                sortArtist: sortArtist,
                durationMs: 1_000,
                format: "flac",
                bitrate: nil,
                sampleRate: nil,
                channels: nil,
                size: 16,
                mtime: 1,
                artHash: nil
            )
        }
        try await db.upsertTracks(
            [
                track("A", artist: "The Zulus", sortArtist: "aaa", album: "Work"),
                track("B", artist: "Aardvark", sortArtist: "zzz", album: "Work"),
            ],
            folderID: "root",
            newPaths: []
        )
        let albums = try await db.albums()
        #expect(albums.map(\.artist) == ["The Zulus", "Aardvark"])
    }
}

/// Walks the data half of scenarios S1, S3, and S4: a folder becomes a shelf,
/// a playlist can be built, reordered, and exported, and ⌘K search finds a title.
struct ScenarioTests {
    @Test func firstRunPlaylistAndSearch() async throws {
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let music = root.appendingPathComponent("Music", isDirectory: true)
        try write("Band/Debut/01 - Opening.flac", in: music)
        try write("Band/Debut/02 - Second.flac", in: music)

        let db = try LibraryDatabase(path: root.appendingPathComponent("library.sqlite"))
        try await db.saveFolder(FolderRef(id: "root", path: music.path))
        let artwork = try ArtworkStore(directory: root.appendingPathComponent("art"))
        let scanner = LibraryScanner(database: db, artwork: artwork, reader: FakeMetadataReader())
        let report = try await scanner.scan(root: music, folderID: "root")
        #expect(report.added == 2)

        let albums = try await db.albums()
        #expect(albums.count == 1)
        let tracks = try await db.albumTracks(albumID: albums[0].id)
        #expect(tracks.count == 2)
        let playable = try PathSafety.resolve(relativePath: tracks[0].relativePath, in: music)
        #expect(FileManager.default.fileExists(atPath: playable.path))

        let playlistID = try await db.createPlaylist(name: "Evening")
        try await db.addTracks(tracks.map(\.id), to: playlistID)
        try await db.movePlaylistItem(playlistID: playlistID, from: 0, to: 1)
        let ordered = try await db.playlistTracks(playlistID: playlistID)
        #expect(ordered.map(\.title) == ["Second", "Opening"])

        try await db.removePlaylistItems(ids: [ordered[0].id], playlistID: playlistID)
        let remaining = try await db.playlistTracks(playlistID: playlistID)
        #expect(remaining.map(\.title) == ["Opening"])

        let exported = try M3U8.render(remaining.map {
            M3U8Track(relativePath: $0.relativePath, duration: $0.duration, title: $0.title)
        })
        #expect(exported.contains("Opening"))
        #expect(!exported.contains("/Users/"))

        let hits = try await db.searchTracks("Opening")
        #expect(hits.contains { $0.title == "Opening" })
    }
}

private final class ChangeFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var fired = false

    func set() {
        lock.lock()
        fired = true
        lock.unlock()
    }

    var value: Bool {
        lock.lock()
        defer { lock.unlock() }
        return fired
    }
}

struct FolderWatcherTests {
    @Test func reportsFileChangesAndStopsCleanly() async throws {
        let root = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }

        let flag = ChangeFlag()
        let watcher = FolderWatcher(root: root, latency: 0.1) {
            flag.set()
        }
        watcher.start()
        #expect(watcher.isRunning)

        let file = root.appendingPathComponent("appeared.txt")
        try Data("new".utf8).write(to: file)

        let deadline = Date().addingTimeInterval(5)
        while Date() < deadline, !flag.value {
            try await Task.sleep(for: .milliseconds(50))
        }
        #expect(flag.value)

        watcher.stop()
        watcher.stop()
        #expect(!watcher.isRunning)
    }
}

/// MP4 stores track and disc numbers as `trkn`/`disk` binary atoms instead of
/// text, so the reader needs a binary path as well as the ID3/Vorbis one.
struct MetadataAtomTests {
    @Test func readsIndexFromBinaryAtom() {
        #expect(AVMetadataReader.index(fromBinaryAtom: Data([0, 0, 0, 7, 0, 12, 0, 0])) == 7)
        #expect(AVMetadataReader.index(fromBinaryAtom: Data([0, 0, 0, 0, 0, 12, 0, 0])) == nil)
        #expect(AVMetadataReader.index(fromBinaryAtom: Data([0, 0])) == nil)
    }
}
