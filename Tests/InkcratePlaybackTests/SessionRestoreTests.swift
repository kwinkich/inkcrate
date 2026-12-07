import Foundation
import Testing
@testable import InkcratePlayback

/// Session restore loads the last album queue without starting playback. The
/// engine emits `playing` and then `paused` for the load; those events must not
/// arrive out of order or the restored player would look like it is playing.
@MainActor
struct SessionRestoreTests {
    @Test func restoreLeavesPlayerPaused() async throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/tone.wav")
        let engine = SFBAudioPlayerEngine()
        let player = PlayerModel(engine: engine)
        let items = [
            QueueItem(trackID: 1, url: url, title: "One", artist: "A", album: "B", durationMs: 30_000),
            QueueItem(trackID: 2, url: url, title: "Two", artist: "A", album: "B", durationMs: 30_000),
        ]

        player.restorePaused(items, startingAt: 1, at: 12)

        try await Task.sleep(for: .milliseconds(400))
        #expect(player.isPlaying == false)
        #expect(player.current?.trackID == 2)
        #expect(abs(player.position - 12) < 0.01)
    }
}
