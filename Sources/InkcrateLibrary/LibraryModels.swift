import Foundation
import InkcrateCore

public struct FolderRef: Identifiable, Sendable, Equatable {
    public let id: String
    public let path: String
    public let bookmark: Data?

    public init(id: String, path: String, bookmark: Data? = nil) {
        self.id = id
        self.path = path
        self.bookmark = bookmark
    }
}

public struct AlbumSummary: Identifiable, Sendable, Equatable {
    public let id: Int64
    public let title: String
    public let artist: String
    public let year: Int?
    public let artHash: String?
    public let trackCount: Int
    public let discCount: Int
    public let durationMs: Int64

    public init(
        id: Int64,
        title: String,
        artist: String,
        year: Int?,
        artHash: String?,
        trackCount: Int,
        discCount: Int,
        durationMs: Int64
    ) {
        self.id = id
        self.title = title
        self.artist = artist
        self.year = year
        self.artHash = artHash
        self.trackCount = trackCount
        self.discCount = discCount
        self.durationMs = durationMs
    }

    public var duration: TimeInterval { Double(durationMs) / 1_000 }
}

public struct TrackSummary: Identifiable, Sendable, Equatable {
    public let id: Int64
    public let albumID: Int64
    public let title: String
    public let artist: String
    public let album: String
    public let trackNo: Int?
    public let discNo: Int?
    public let durationMs: Int64
    public let format: String
    public let relativePath: String
    public let unavailable: Bool
    public let isDuplicate: Bool
    public let artHash: String?

    public init(
        id: Int64,
        albumID: Int64,
        title: String,
        artist: String,
        album: String,
        trackNo: Int?,
        discNo: Int?,
        durationMs: Int64,
        format: String,
        relativePath: String,
        unavailable: Bool,
        isDuplicate: Bool = false,
        artHash: String? = nil
    ) {
        self.id = id
        self.albumID = albumID
        self.title = title
        self.artist = artist
        self.album = album
        self.trackNo = trackNo
        self.discNo = discNo
        self.durationMs = durationMs
        self.format = format
        self.relativePath = relativePath
        self.unavailable = unavailable
        self.isDuplicate = isDuplicate
        self.artHash = artHash
    }

    public var duration: TimeInterval { Double(durationMs) / 1_000 }
}

public struct SearchHit: Identifiable, Sendable, Equatable {
    public let id: Int64
    public let title: String
    public let artist: String
    public let album: String
    public let albumID: Int64
    public let durationMs: Int64
    public let artHash: String?

    public init(
        id: Int64,
        title: String,
        artist: String,
        album: String,
        albumID: Int64,
        durationMs: Int64,
        artHash: String? = nil
    ) {
        self.id = id
        self.title = title
        self.artist = artist
        self.album = album
        self.albumID = albumID
        self.durationMs = durationMs
        self.artHash = artHash
    }
}

public struct PlaylistSummary: Identifiable, Sendable, Equatable {
    public let id: Int64
    public let name: String
    public let trackCount: Int

    public init(id: Int64, name: String, trackCount: Int) {
        self.id = id
        self.name = name
        self.trackCount = trackCount
    }
}

public struct ScanProgress: Sendable, Equatable {
    public enum Phase: String, Sendable {
        case walking
        case reading
        case writing
        case reconciling
    }

    public var phase: Phase
    public var filesSeen: Int
    public var filesIndexed: Int
    public var filesSkipped: Int
    public var filesFailed: Int
    public var currentPath: String?

    public init(
        phase: Phase,
        filesSeen: Int,
        filesIndexed: Int,
        filesSkipped: Int,
        filesFailed: Int,
        currentPath: String? = nil
    ) {
        self.phase = phase
        self.filesSeen = filesSeen
        self.filesIndexed = filesIndexed
        self.filesSkipped = filesSkipped
        self.filesFailed = filesFailed
        self.currentPath = currentPath
    }
}

public struct ScanReport: Sendable, Equatable {
    public var added: Int
    public var updated: Int
    public var skipped: Int
    public var missing: Int
    public var failed: Int
    public var cancelled: Bool
    public var duration: TimeInterval
    public var samples: [String]

    public init(
        added: Int = 0,
        updated: Int = 0,
        skipped: Int = 0,
        missing: Int = 0,
        failed: Int = 0,
        cancelled: Bool = false,
        duration: TimeInterval = 0,
        samples: [String] = []
    ) {
        self.added = added
        self.updated = updated
        self.skipped = skipped
        self.missing = missing
        self.failed = failed
        self.cancelled = cancelled
        self.duration = duration
        self.samples = samples
    }

    public var indexed: Int { added + updated }
}

public struct TrackMetadata: Sendable, Equatable {
    public var title: String?
    public var artist: String?
    public var albumArtist: String?
    public var album: String?
    public var trackNo: Int?
    public var discNo: Int?
    public var year: Int?
    public var genre: String?
    public var sortTitle: String?
    public var sortArtist: String?
    public var sortAlbumArtist: String?
    public var sortAlbum: String?
    public var durationMs: Int64?
    public var bitrate: Int?
    public var sampleRate: Int?
    public var channels: Int?
    public var artworkData: Data?

    public init(
        title: String? = nil,
        artist: String? = nil,
        albumArtist: String? = nil,
        album: String? = nil,
        trackNo: Int? = nil,
        discNo: Int? = nil,
        year: Int? = nil,
        genre: String? = nil,
        sortTitle: String? = nil,
        sortArtist: String? = nil,
        sortAlbumArtist: String? = nil,
        sortAlbum: String? = nil,
        durationMs: Int64? = nil,
        bitrate: Int? = nil,
        sampleRate: Int? = nil,
        channels: Int? = nil,
        artworkData: Data? = nil
    ) {
        self.title = title
        self.artist = artist
        self.albumArtist = albumArtist
        self.album = album
        self.trackNo = trackNo
        self.discNo = discNo
        self.year = year
        self.genre = genre
        self.sortTitle = sortTitle
        self.sortArtist = sortArtist
        self.sortAlbumArtist = sortAlbumArtist
        self.sortAlbum = sortAlbum
        self.durationMs = durationMs
        self.bitrate = bitrate
        self.sampleRate = sampleRate
        self.channels = channels
        self.artworkData = artworkData
    }
}

public struct TrackFingerprint: Sendable, Equatable {
    public var size: Int64
    public var mtime: Double
    public var unavailable: Bool

    public init(size: Int64, mtime: Double, unavailable: Bool) {
        self.size = size
        self.mtime = mtime
        self.unavailable = unavailable
    }
}

/// A track ready for a batched database write. The scanner fills every field
/// before the value crosses into the database actor.
public struct ScannedTrack: Sendable, Equatable {
    public var relativePath: String
    public var title: String
    public var artist: String
    public var albumArtist: String
    public var album: String
    public var trackNo: Int?
    public var discNo: Int?
    public var year: Int?
    public var genre: String?
    public var sortTitle: String?
    public var sortArtist: String?
    public var sortAlbumArtist: String?
    public var sortAlbum: String?
    public var durationMs: Int64?
    public var format: String
    public var bitrate: Int?
    public var sampleRate: Int?
    public var channels: Int?
    public var size: Int64
    public var mtime: Double
    public var artHash: String?

    public init(
        relativePath: String,
        title: String,
        artist: String,
        albumArtist: String,
        album: String,
        trackNo: Int?,
        discNo: Int?,
        year: Int?,
        genre: String?,
        sortTitle: String? = nil,
        sortArtist: String? = nil,
        sortAlbumArtist: String? = nil,
        sortAlbum: String? = nil,
        durationMs: Int64?,
        format: String,
        bitrate: Int?,
        sampleRate: Int?,
        channels: Int?,
        size: Int64,
        mtime: Double,
        artHash: String?
    ) {
        self.relativePath = relativePath
        self.title = title
        self.artist = artist
        self.albumArtist = albumArtist
        self.album = album
        self.trackNo = trackNo
        self.discNo = discNo
        self.year = year
        self.genre = genre
        self.sortTitle = sortTitle
        self.sortArtist = sortArtist
        self.sortAlbumArtist = sortAlbumArtist
        self.sortAlbum = sortAlbum
        self.durationMs = durationMs
        self.format = format
        self.bitrate = bitrate
        self.sampleRate = sampleRate
        self.channels = channels
        self.size = size
        self.mtime = mtime
        self.artHash = artHash
    }
}

public struct AppSettings: Sendable, Equatable {
    public var theme: String
    public var quietMode: Bool
    public var volume: Double
    public var repeatMode: String
    public var shuffle: Bool

    public init(
        theme: String = "system",
        quietMode: Bool = false,
        volume: Double = 0.8,
        repeatMode: String = "off",
        shuffle: Bool = false
    ) {
        self.theme = theme
        self.quietMode = quietMode
        self.volume = volume
        self.repeatMode = repeatMode
        self.shuffle = shuffle
    }
}
