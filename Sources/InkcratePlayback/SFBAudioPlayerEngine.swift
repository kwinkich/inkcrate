import Foundation
import SFBAudioEngine

/// Thin adapter around SFBAudioEngine's `AudioPlayer`. All player mutations
/// happen on the main actor; delegate callbacks hop back to it explicitly.
@MainActor
public final class SFBAudioPlayerEngine: NSObject, PlaybackEngine {
    private let player = AudioPlayer()
    public var onEvent: (@MainActor (PlaybackEvent) -> Void)?

    public override init() {
        super.init()
        player.delegate = self
    }

    public func play(url: URL) throws {
        if let decoder = try hintedDecoder(for: url) {
            try player.play(decoder)
        } else {
            try player.play(url)
        }
    }

    public func enqueue(url: URL) throws {
        if let decoder = try hintedDecoder(for: url) {
            try player.enqueue(decoder)
        } else {
            try player.enqueue(url)
        }
    }

    /// Core Audio refuses some raw AAC and `.alac` files when the extension is
    /// not one it sniffs automatically. Those extensions are still must-play.
    private func hintedDecoder(for url: URL) throws -> AudioDecoder? {
        switch url.pathExtension.lowercased() {
        case "aac", "alac":
            return try AudioDecoder(url: url, decoderName: .coreAudio)
        default:
            return nil
        }
    }

    public func resume() throws {
        try player.play()
    }

    public func pause() {
        player.pause()
    }

    public func stop() {
        player.stop()
    }

    public func seek(to seconds: TimeInterval) {
        _ = player.seek(time: max(0, seconds))
    }

    public var isPlaying: Bool { player.isPlaying }
    public var currentTime: TimeInterval? { player.currentTime }
    public var duration: TimeInterval? { player.totalTime }

    public var volume: Float {
        get { player.volume }
        set { try? player.setVolume(min(max(newValue, 0), 1)) }
    }
    /// Delivers engine events on the main actor in the same order the audio
    /// engine produced them. `Task { @MainActor }` does not guarantee that
    /// ordering, so a fast play→pause sequence (session restore) could report
    /// "playing" last and leave the UI showing a pause button for a silent
    /// player.
    nonisolated private func deliver(_ event: PlaybackEvent) {
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                self?.onEvent?(event)
            }
        }
    }
}

extension SFBAudioPlayerEngine: AudioPlayer.Delegate {
    nonisolated public func audioPlayer(_ audioPlayer: AudioPlayer, decodingComplete decoder: any PCMDecoding) {
        deliver(.decodingCompleted(decoder.inputSource.url))
    }

    nonisolated public func audioPlayer(_ audioPlayer: AudioPlayer, nowPlayingChanged nowPlaying: (any PCMDecoding)?) {
        deliver(.started(nowPlaying?.inputSource.url))
    }

    nonisolated public func audioPlayer(
        _ audioPlayer: AudioPlayer,
        playbackStateChanged playbackState: AudioPlayer.PlaybackState
    ) {
        let playing: Bool
        switch playbackState {
        case .playing: playing = true
        case .paused, .stopped: playing = false
        @unknown default: playing = false
        }
        deliver(.stateChanged(isPlaying: playing))
    }

    nonisolated public func audioPlayer(_ audioPlayer: AudioPlayer, encounteredError error: any Error) {
        deliver(.failed(error.localizedDescription))
    }

    nonisolated public func audioPlayer(
        _ audioPlayer: AudioPlayer,
        decodingAborted decoder: any PCMDecoding,
        error: any Error,
        framesRendered: AVAudioFramePosition
    ) {
        deliver(.failed(error.localizedDescription))
    }
}
