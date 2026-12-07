import Foundation

/// Errors surfaced to the user. Messages are English-only and never include
/// raw file contents or shell output.
public enum InkcrateError: Error, Equatable, Sendable {
    case invalidPath
    case pathOutsideRoot
    case pathTooLong
    case tooManyPathComponents
    case unreadableFolder
    case unsupportedFormat(String)
    case fileTooLarge
    case artworkTooLarge
    case invalidImage
    case database(String)
    case invalidPlaylist(String)
    case playlistTooLarge
    case folderUnavailable
    case cancelled
    case playback(String)
}

extension InkcrateError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .invalidPath:
            "The file path is not valid."
        case .pathOutsideRoot:
            "The file is outside the selected music folder."
        case .pathTooLong:
            "The file path is too long."
        case .tooManyPathComponents:
            "The folder is nested too deeply."
        case .unreadableFolder:
            "The music folder cannot be read."
        case .unsupportedFormat(let ext):
            "The .\(ext) format is not supported."
        case .fileTooLarge:
            "The audio file is too large to index safely."
        case .artworkTooLarge:
            "The embedded artwork is too large."
        case .invalidImage:
            "The artwork is not a valid image."
        case .database(let detail):
            "The library database reported an error: \(detail)"
        case .invalidPlaylist(let detail):
            "The playlist is not valid: \(detail)"
        case .playlistTooLarge:
            "The playlist contains too many entries."
        case .folderUnavailable:
            "The music folder is not available. Reconnect the drive or choose the folder again."
        case .cancelled:
            "The operation was cancelled."
        case .playback(let detail):
            "Playback failed: \(detail)"
        }
    }
}
