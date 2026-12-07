import Foundation

public enum PlaybackEvent: Sendable, Equatable {
    case started(URL?)
    case decodingCompleted(URL?)
    case stateChanged(isPlaying: Bool)
    case failed(String)
}

/// The audio boundary. SFBAudioEngine implements this; tests can substitute a
/// deterministic fake without touching CoreAudio.
@MainActor
public protocol PlaybackEngine: AnyObject {
    var onEvent: (@MainActor (PlaybackEvent) -> Void)? { get set }

    func play(url: URL) throws
    func enqueue(url: URL) throws
    func resume() throws
    func pause()
    func stop()
    func seek(to seconds: TimeInterval)

    var isPlaying: Bool { get }
    var currentTime: TimeInterval? { get }
    var duration: TimeInterval? { get }
    var volume: Float { get set }
}
