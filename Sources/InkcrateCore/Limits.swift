import Foundation

/// Hard limits that protect the process from hostile or broken files.
///
/// Every limit is enforced before data is decoded, allocated, or written. They
/// are deliberately generous for real music libraries and hostile to
/// decompression bombs.
public enum Limits {
    /// Maximum directory nesting followed during a scan.
    public static let maxScanDepth = 64

    /// Maximum length of a relative path in UTF-8 bytes.
    public static let maxRelativePathBytes = 4_096

    /// Maximum number of components in a relative path.
    public static let maxPathComponents = 128

    /// Maximum size of a single audio file accepted for indexing.
    public static let maxAudioFileBytes: Int64 = 8 * 1_024 * 1_024 * 1_024

    /// Maximum size of an embedded artwork blob accepted from a file.
    public static let maxArtworkBytes = 32 * 1_024 * 1_024

    /// Maximum pixel dimension of a generated artwork thumbnail.
    public static let maxArtworkDimension = 1_024

    /// Maximum number of tracks written in one database transaction.
    public static let scanBatchSize = 256

    /// Maximum number of metadata reads in flight.
    public static let metadataConcurrency = 4

    /// Maximum number of playlist entries exported at once.
    public static let maxPlaylistEntries = 100_000

    /// Maximum number of rows returned by a search.
    public static let maxSearchResults = 50

    /// Maximum length of a user-supplied search string.
    public static let maxSearchBytes = 512

    /// Maximum length of a playlist or folder name.
    public static let maxNameBytes = 256

    /// How often the scanner is allowed to publish progress.
    public static let progressInterval: TimeInterval = 0.15
}
