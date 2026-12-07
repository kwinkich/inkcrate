import AVFoundation
import CoreMedia
import Foundation
import InkcrateCore

/// Reads tags through AVFoundation. This covers every v1 container without a
/// third-party parser on the hot path; SFBAudioEngine remains the playback
/// engine. Failures are non-fatal: the scanner falls back to file and folder
/// names so a track is never lost because a tag is malformed.
public protocol MetadataReading: Sendable {
    func read(url: URL) async throws -> TrackMetadata
}

public struct AVMetadataReader: MetadataReading, Sendable {
    public init() {}

    public func read(url: URL) async throws -> TrackMetadata {
        try Task.checkCancellation()
        let asset = AVURLAsset(
            url: url,
            options: [AVURLAssetPreferPreciseDurationAndTimingKey: true]
        )

        var metadata = TrackMetadata()
        metadata.durationMs = try? await duration(of: asset)

        do {
            let common = try await asset.load(.commonMetadata)
            let all = try await asset.load(.metadata)
            var items = common
            items.append(contentsOf: all)
            for format in try await asset.load(.availableMetadataFormats) {
                if let extra = try? await asset.loadMetadata(for: format) {
                    items.append(contentsOf: extra)
                }
            }
            try await extract(items, into: &metadata)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            // A file with unreadable tags is still a playable track.
        }

        if let track = try? await audioTrack(of: asset) {
            let descriptions = (try? await track.load(.formatDescriptions)) ?? []
            if let description = descriptions.first,
               let basic = CMAudioFormatDescriptionGetStreamBasicDescription(description)?.pointee {
                metadata.sampleRate = Int(basic.mSampleRate.rounded())
                metadata.channels = Int(basic.mChannelsPerFrame)
            }
            if let rate = try? await track.load(.estimatedDataRate), rate > 0 {
                metadata.bitrate = Int(rate.rounded())
            }
        }

        try Task.checkCancellation()
        return metadata
    }

    private func duration(of asset: AVURLAsset) async throws -> Int64? {
        let duration = try await asset.load(.duration)
        let seconds = duration.seconds
        guard seconds.isFinite, seconds > 0 else { return nil }
        return Int64((seconds * 1_000).rounded())
    }

    private func audioTrack(of asset: AVURLAsset) async throws -> AVAssetTrack? {
        try await asset.loadTracks(withMediaType: .audio).first
    }

    private func extract(_ items: [AVMetadataItem], into metadata: inout TrackMetadata) async throws {
        for item in items {
            try Task.checkCancellation()
            let common = item.commonKey
            let identifier = item.identifier

            if metadata.title == nil,
               common == .commonKeyTitle || Self.titleIdentifiers.contains(identifier) {
                metadata.title = try await item.load(.stringValue)
                continue
            }
            if metadata.artist == nil,
               common == .commonKeyArtist || Self.artistIdentifiers.contains(identifier) {
                metadata.artist = try await item.load(.stringValue)
                continue
            }
            if metadata.albumArtist == nil, Self.matches(identifier, Self.albumArtistKeys) {
                metadata.albumArtist = try await item.load(.stringValue)
                continue
            }
            if metadata.album == nil,
               common == .commonKeyAlbumName || Self.albumIdentifiers.contains(identifier) {
                metadata.album = try await item.load(.stringValue)
                continue
            }
            if metadata.genre == nil,
               common == .commonKeyType || Self.matches(identifier, Self.genreKeys) {
                metadata.genre = try await item.load(.stringValue)
                continue
            }
            if metadata.trackNo == nil, Self.matches(identifier, Self.trackKeys) {
                metadata.trackNo = try await Self.number(from: item)
                continue
            }
            if metadata.discNo == nil, Self.matches(identifier, Self.discKeys) {
                metadata.discNo = try await Self.number(from: item)
                continue
            }
            if metadata.sortArtist == nil, Self.matches(identifier, Self.sortArtistKeys) {
                metadata.sortArtist = try await item.load(.stringValue)
                continue
            }
            if metadata.sortAlbumArtist == nil, Self.matches(identifier, Self.sortAlbumArtistKeys) {
                metadata.sortAlbumArtist = try await item.load(.stringValue)
                continue
            }
            if metadata.sortAlbum == nil, Self.matches(identifier, Self.sortAlbumKeys) {
                metadata.sortAlbum = try await item.load(.stringValue)
                continue
            }
            if metadata.sortTitle == nil, Self.matches(identifier, Self.sortTitleKeys) {
                metadata.sortTitle = try await item.load(.stringValue)
                continue
            }
            if metadata.year == nil,
               common == .commonKeyCreationDate || Self.matches(identifier, Self.dateKeys) {
                metadata.year = Self.year(from: try await item.load(.stringValue))
                continue
            }
            if metadata.artworkData == nil,
               common == .commonKeyArtwork || Self.artworkIdentifiers.contains(identifier) {
                if let data = try? await item.load(.dataValue),
                   !data.isEmpty,
                   data.count <= Limits.maxArtworkBytes {
                    metadata.artworkData = data
                }
                continue
            }
        }
    }

    private static func number(from raw: String?) -> Int? {
        guard let raw else { return nil }
        let digits = raw.drop(while: { !$0.isNumber }).prefix(while: \.isNumber)
        guard let value = Int(digits), value > 0 else { return nil }
        return value
    }

    /// Track and disc numbers arrive as text in ID3 and Vorbis comments, but as
    /// `trkn`/`disk` binary atoms in MP4. Binary atoms store two big-endian
    /// 16-bit numbers starting at byte 2: the index and the total.
    private static func number(from item: AVMetadataItem) async throws -> Int? {
        if let text = try? await item.load(.stringValue), let value = number(from: text) {
            return value
        }
        if let data = try? await item.load(.dataValue) {
            return index(fromBinaryAtom: data)
        }
        return nil
    }

    /// MP4 `trkn` and `disk` payloads are 8 bytes: two reserved bytes, the
    /// index, the total, then two more reserved bytes.
    static func index(fromBinaryAtom data: Data) -> Int? {
        let bytes = [UInt8](data)
        guard bytes.count >= 4 else { return nil }
        let value = Int(bytes[2]) << 8 | Int(bytes[3])
        return value > 0 ? value : nil
    }

    private static func year(from raw: String?) -> Int? {
        guard let raw else { return nil }
        let scalars = Array(raw.unicodeScalars)
        guard scalars.count >= 4 else { return nil }
        for index in 0...(scalars.count - 4) {
            let slice = String(String.UnicodeScalarView(scalars[index..<(index + 4)]))
            if let value = Int(slice), (1_000...9_999).contains(value) {
                return value
            }
        }
        return nil
    }

    private static let titleIdentifiers: Set<AVMetadataIdentifier?> = [
        .id3MetadataTitleDescription,
        .iTunesMetadataSongName,
        .quickTimeMetadataTitle,
    ]

    private static let artistIdentifiers: Set<AVMetadataIdentifier?> = [
        .id3MetadataOriginalArtist,
        .id3MetadataLeadPerformer,
        .iTunesMetadataArtist,
        .quickTimeMetadataArtist,
    ]

    /// ID3 sort frames plus the iTunes atoms (`soar`, `soaa`, `soal`, `sonm`).
    /// This SDK does not expose the iTunes sort atoms as typed identifiers.
    private static let sortArtistKeys: Set<String> = [
        AVMetadataIdentifier.id3MetadataPerformerSortOrder.rawValue, "soar", "ARTISTSORT",
    ]
    private static let sortAlbumArtistKeys: Set<String> = ["soaa", "ALBUMARTISTSORT"]
    private static let sortAlbumKeys: Set<String> = [
        AVMetadataIdentifier.id3MetadataAlbumSortOrder.rawValue, "soal", "ALBUMSORT",
    ]
    private static let sortTitleKeys: Set<String> = [
        AVMetadataIdentifier.id3MetadataTitleSortOrder.rawValue, "sonm", "TITLESORT",
    ]

    private static func matches(_ identifier: AVMetadataIdentifier?, _ keys: Set<String>) -> Bool {
        guard let raw = identifier?.rawValue else { return false }
        let lowered = raw.lowercased()
        if keys.contains(where: { $0.lowercased() == lowered }) { return true }
        guard let leaf = lowered.split(separator: "/").last else { return false }
        return keys.contains(where: { $0.lowercased() == leaf })
    }

    private static let albumArtistKeys: Set<String> = [
        AVMetadataIdentifier.id3MetadataBand.rawValue,
        AVMetadataIdentifier.iTunesMetadataAlbumArtist.rawValue,
        "ALBUMARTIST", "albumartist", "ALBUM ARTIST", "aART",
    ]

    private static let albumIdentifiers: Set<AVMetadataIdentifier?> = [
        .id3MetadataAlbumTitle,
        .iTunesMetadataAlbum,
        .quickTimeMetadataAlbum,
    ]

    private static let genreKeys: Set<String> = [
        AVMetadataIdentifier.id3MetadataContentType.rawValue,
        AVMetadataIdentifier.iTunesMetadataUserGenre.rawValue,
        AVMetadataIdentifier.quickTimeMetadataGenre.rawValue,
        "GENRE",
    ]

    /// Vorbis comments (FLAC, OGG) surface as `vorb/TRACKNUMBER` and friends;
    /// MP4 exposes `itsk/trkn` and `itsk/disk`; ID3 uses typed identifiers.
    private static let trackKeys: Set<String> = [
        AVMetadataIdentifier.id3MetadataTrackNumber.rawValue,
        AVMetadataIdentifier.iTunesMetadataTrackNumber.rawValue,
        "TRACKNUMBER", "trkn",
    ]

    private static let discKeys: Set<String> = [
        AVMetadataIdentifier.id3MetadataPartOfASet.rawValue,
        AVMetadataIdentifier.iTunesMetadataDiscNumber.rawValue,
        "DISCNUMBER", "disk",
    ]

    private static let dateKeys: Set<String> = [
        AVMetadataIdentifier.id3MetadataYear.rawValue,
        AVMetadataIdentifier.id3MetadataRecordingTime.rawValue,
        AVMetadataIdentifier.iTunesMetadataReleaseDate.rawValue,
        AVMetadataIdentifier.quickTimeMetadataCreationDate.rawValue,
        "DATE", "YEAR",
    ]

    private static let artworkIdentifiers: Set<AVMetadataIdentifier?> = [
        .id3MetadataAttachedPicture,
        .iTunesMetadataCoverArt,
        .quickTimeMetadataArtwork,
    ]
}
