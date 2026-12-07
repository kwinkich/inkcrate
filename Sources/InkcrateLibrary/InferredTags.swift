import Foundation
import InkcrateCore

/// Last-resort tags from the file and folder names. A missing tag must never
/// hide a track, and a malformed tag must never crash a scan.
public struct InferredTags: Sendable, Equatable {
    public var title: String
    public var artist: String
    public var albumArtist: String
    public var album: String

    public init(title: String, artist: String, albumArtist: String, album: String) {
        self.title = title
        self.artist = artist
        self.albumArtist = albumArtist
        self.album = album
    }

    public static func from(relativePath: String, rootName: String) -> InferredTags {
        let components = relativePath.split(separator: "/").map(String.init)
        let file = components.last ?? "Unknown Track"
        var directories = components.dropLast().map { $0 }

        if let last = directories.last, isDiscFolder(last), directories.count > 1 {
            directories.removeLast()
        }

        let album: String = {
            if let last = directories.last, !last.isEmpty { return last }
            return rootName.isEmpty ? "Unknown Album" : rootName
        }()
        let directoryArtist: String? = {
            guard directories.count >= 2 else { return nil }
            return directories[directories.count - 2]
        }()

        var stem = (file as NSString).deletingPathExtension
        stem = strippingTrackNumber(stem)
        var fileArtist: String?
        if let range = stem.range(of: " - ") {
            let left = String(stem[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
            let right = String(stem[range.upperBound...]).trimmingCharacters(in: .whitespaces)
            if !left.isEmpty, !right.isEmpty {
                fileArtist = left
                stem = right
            }
        }
        let title = stem.isEmpty ? "Unknown Track" : stem
        let artist = directoryArtist ?? fileArtist ?? "Unknown Artist"
        return InferredTags(
            title: title,
            artist: artist,
            albumArtist: artist,
            album: album
        )
    }

    private static func strippingTrackNumber(_ raw: String) -> String {
        let digits = raw.prefix(while: \.isNumber)
        guard (1...3).contains(digits.count) else { return raw }
        let rest = raw.dropFirst(digits.count)
        let trimmed = rest.drop(while: { $0 == " " || $0 == "." || $0 == "-" || $0 == "_" })
        let value = String(trimmed).trimmingCharacters(in: .whitespaces)
        return value.isEmpty ? raw : value
    }

    private static func isDiscFolder(_ raw: String) -> Bool {
        let value = raw.lowercased()
        return value.hasPrefix("disc")
            || value.hasPrefix("disk")
            || value.hasPrefix("cd")
            || value.hasPrefix("vol")
    }
}
