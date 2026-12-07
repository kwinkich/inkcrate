import Combine
import Foundation
import Testing
@testable import InkcratePlayback

/// Opening a file blocks the calling thread. The player must publish the new
/// track before that happens, or the now-playing bar stays on the previous
/// track until the decoder returns.
@MainActor
private final class RecordingEngine: PlaybackEngine {
    var onEvent: (@MainActor (PlaybackEvent) -> Void)?
    var playCount = 0
    var volume: Float = 1

    func play(url: URL) throws { playCount += 1 }
    func enqueue(url: URL) throws {}
    func resume() throws {}
    func pause() {}
    func stop() {}
    func seek(to seconds: TimeInterval) {}

    var isPlaying: Bool { false }
    var currentTime: TimeInterval? { 4 }
    var duration: TimeInterval? { 30 }
}

@MainActor
struct PlaybackStartTests {
    @Test func playPublishesTheTrackBeforeTheEngineOpensIt() async throws {
        let engine = RecordingEngine()
        let player = PlayerModel(engine: engine)
        let item = QueueItem(
            trackID: 7,
            url: URL(fileURLWithPath: "/tmp/inkcrate-not-a-file.flac"),
            title: "Silt",
            artist: "Harbour Static",
            album: "Low Tide Signals",
            durationMs: 30_000
        )

        player.play(items: [item])

        #expect(player.current?.title == "Silt")
        #expect(player.isPlaying)
        #expect(engine.playCount == 0)

        try await Task.sleep(for: .milliseconds(50))
        #expect(engine.playCount == 1)
        #expect(player.current?.title == "Silt")
    }

    @Test func previewVolumeMovesTheEngineWithoutPublishing() {
        let engine = RecordingEngine()
        let player = PlayerModel(engine: engine)
        var publications = 0
        let subscription = player.objectWillChange.sink { publications += 1 }
        _ = subscription

        player.previewVolume(0.25)

        #expect(abs(engine.volume - 0.25) < 0.001)
        #expect(abs(player.volume - 0.8) < 0.001)
        #expect(publications == 0)
    }

    @Test func pauseKeepsTheEngineClockInsteadOfZero() {
        let engine = RecordingEngine()
        let player = PlayerModel(engine: engine)
        let item = QueueItem(
            trackID: 1,
            url: URL(fileURLWithPath: "/tmp/inkcrate-not-a-file.flac"),
            title: "One",
            artist: "A",
            album: "B",
            durationMs: 30_000
        )
        player.play(items: [item])
        player.seek(to: 12)
        player.togglePlayPause()
        #expect(player.isPlaying == false)
        #expect(player.position == 12)
    }
}
