import Foundation

/// One entry in an exported playlist. Paths are relative to the library root
/// and are re-validated here, even when they came from the database.
public struct M3U8Track: Sendable, Equatable {
    public let relativePath: String
    public let duration: TimeInterval?
    public let title: String?

    public init(relativePath: String, duration: TimeInterval? = nil, title: String? = nil) {
        self.relativePath = relativePath
        self.duration = duration
        self.title = title
    }
}

/// M3U8 writer. UTF-8, LF line endings, no BOM, relative paths.
///
/// Newlines and NULs are illegal in an M3U line, so they are rejected rather
/// than stripped: silently changing a path would point at another file.
public enum M3U8 {
    public static func render(_ tracks: [M3U8Track]) throws -> String {
        guard tracks.count <= Limits.maxPlaylistEntries else {
            throw InkcrateError.playlistTooLarge
        }
        var lines = ["#EXTM3U"]
        lines.reserveCapacity(tracks.count * 2 + 1)
        for track in tracks {
            try PathSafety.validate(relativePath: track.relativePath)
            guard !track.relativePath.contains("\n"),
                  !track.relativePath.contains("\r") else {
                throw InkcrateError.invalidPlaylist("a file name contains a line break")
            }
            let seconds = track.duration.map { max(0, Int($0.rounded())) } ?? -1
            let title = sanitize(track.title ?? "")
            lines.append("#EXTINF:\(seconds),\(title)")
            lines.append(track.relativePath)
        }
        return lines.joined(separator: "\n") + "\n"
    }

    public static func write(_ tracks: [M3U8Track], to url: URL) throws {
        let text = try render(tracks)
        guard let data = text.data(using: .utf8) else {
            throw InkcrateError.invalidPlaylist("the playlist cannot be encoded as UTF-8")
        }
        try data.write(to: url, options: [.atomic])
    }

    private static func sanitize(_ raw: String) -> String {
        let cleaned = raw
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\u{0000}", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.utf8.count <= 512 { return cleaned }
        return String(cleaned.prefix(512))
    }
}
