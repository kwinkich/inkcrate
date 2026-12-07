import Foundation

/// Audio containers that Inkcrate promises to play in v1.
///
/// The list is intentionally closed. Anything outside it is reported during a
/// scan instead of being silently ignored.
public enum AudioFormat: String, CaseIterable, Codable, Sendable {
    case mp3
    case m4a
    case aac
    case alac
    case flac
    case wav
    case aiff
    case aif

    public static let mustPlay: [AudioFormat] = [.mp3, .m4a, .aac, .alac, .flac, .wav, .aiff, .aif]

    /// Extensions accepted by the scanner. Files are recognised by extension,
    /// never by executable content.
    public static let fileExtensions: Set<String> = Set(allCases.map(\.rawValue))

    public init?(fileExtension: String) {
        self.init(rawValue: fileExtension.lowercased())
    }

    public init?(url: URL) {
        self.init(fileExtension: url.pathExtension)
    }

    public var displayName: String {
        switch self {
        case .mp3: "MP3"
        case .m4a: "M4A"
        case .aac: "AAC"
        case .alac: "ALAC"
        case .flac: "FLAC"
        case .wav: "WAV"
        case .aiff, .aif: "AIFF"
        }
    }

    /// A stable, human-readable label used in the UI.
    public var isLossless: Bool {
        switch self {
        case .alac, .flac, .wav, .aiff, .aif: true
        case .mp3, .m4a, .aac: false
        }
    }
}
