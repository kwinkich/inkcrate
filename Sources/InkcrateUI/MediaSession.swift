import AppKit
import Combine
import InkcratePlayback
import MediaPlayer

/// Bridges the player to macOS media keys, Control Center, and the Now Playing
/// widget. It is purely local: nothing is fetched or uploaded.
@MainActor
final class MediaSession {
    private let player: PlayerModel
    private let artworkLoader: (String?) async -> Data?
    private var cancellables: Set<AnyCancellable> = []
    private var artworkTask: Task<Void, Never>?
    private var lastArtHash: String?

    init(player: PlayerModel, artwork: @escaping (String?) async -> Data?) {
        self.player = player
        self.artworkLoader = artwork
        configureCommands()
        observe()
        update()
    }

    private func observe() {
        player.$queue
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.update() }
            .store(in: &cancellables)
        player.$isPlaying
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.update() }
            .store(in: &cancellables)
        player.$duration
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.update() }
            .store(in: &cancellables)
        player.$position
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.update() }
            .store(in: &cancellables)
    }

    private func configureCommands() {
        let center = MPRemoteCommandCenter.shared()

        center.playCommand.isEnabled = true
        center.playCommand.addTarget { [weak self] _ in
            guard let self else { return .commandFailed }
            Task { @MainActor in
                if !self.player.isPlaying { self.player.togglePlayPause() }
            }
            return .success
        }

        center.pauseCommand.isEnabled = true
        center.pauseCommand.addTarget { [weak self] _ in
            guard let self else { return .commandFailed }
            Task { @MainActor in
                if self.player.isPlaying { self.player.togglePlayPause() }
            }
            return .success
        }

        center.togglePlayPauseCommand.isEnabled = true
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            guard let self else { return .commandFailed }
            Task { @MainActor in self.player.togglePlayPause() }
            return .success
        }

        center.nextTrackCommand.isEnabled = true
        center.nextTrackCommand.addTarget { [weak self] _ in
            guard let self else { return .commandFailed }
            Task { @MainActor in self.player.next() }
            return .success
        }

        center.previousTrackCommand.isEnabled = true
        center.previousTrackCommand.addTarget { [weak self] _ in
            guard let self else { return .commandFailed }
            Task { @MainActor in self.player.previous() }
            return .success
        }

        center.changePlaybackPositionCommand.isEnabled = true
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let self,
                  let event = event as? MPChangePlaybackPositionCommandEvent else {
                return .commandFailed
            }
            Task { @MainActor in self.player.seek(to: event.positionTime) }
            return .success
        }
    }

    private func update() {
        let center = MPNowPlayingInfoCenter.default()
        guard let item = player.current else {
            center.nowPlayingInfo = nil
            center.playbackState = .stopped
            lastArtHash = nil
            artworkTask?.cancel()
            return
        }

        var info: [String: Any] = [
            MPMediaItemPropertyTitle: item.title,
            MPMediaItemPropertyArtist: item.artist,
            MPMediaItemPropertyAlbumTitle: item.album,
            MPMediaItemPropertyPlaybackDuration: player.duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: player.livePosition,
            MPNowPlayingInfoPropertyPlaybackRate: player.isPlaying ? 1.0 : 0.0,
        ]
        if let existing = center.nowPlayingInfo?[MPMediaItemPropertyArtwork] {
            info[MPMediaItemPropertyArtwork] = existing
        }
        center.nowPlayingInfo = info
        center.playbackState = player.isPlaying ? .playing : .paused

        if item.artHash != lastArtHash {
            loadArtwork(item.artHash)
        }
    }

    private func loadArtwork(_ hash: String?) {
        lastArtHash = hash
        artworkTask?.cancel()
        guard let hash else { return }
        artworkTask = Task { [weak self] in
            guard let self else { return }
            let data = await self.artworkLoader(hash)
            guard !Task.isCancelled,
                  let data,
                  let image = NSImage(data: data) else { return }
            guard self.player.current?.artHash == hash else { return }
            // MediaPlayer calls the artwork handler on its own queue. A closure
            // formed here would be main-actor isolated and that call traps.
            let artwork = Self.nowPlayingArtwork(image, pointSize: image.size)
            var info = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? [:]
            info[MPMediaItemPropertyArtwork] = artwork
            MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        }
    }

    /// Builds artwork whose request handler is not main-actor isolated.
    /// `MPNowPlayingInfoCenter` invokes it on `accessQueue` to encode a JPEG.
    nonisolated private static func nowPlayingArtwork(_ image: NSImage, pointSize: CGSize) -> MPMediaItemArtwork {
        nonisolated(unsafe) let image = image
        return MPMediaItemArtwork(boundsSize: pointSize) { _ in image }
    }
}
