import Foundation
import Testing
@testable import InkcratePlayback

struct QueueTests {
    private func item(_ id: Int64) -> QueueItem {
        QueueItem(
            trackID: id,
            url: URL(fileURLWithPath: "/tmp/\(id).flac"),
            title: "Track \(id)",
            artist: "Artist",
            album: "Album",
            durationMs: 180_000
        )
    }

    @Test func advancesInOrderAndStops() {
        var queue = PlaybackQueue()
        queue.set(items: [item(1), item(2), item(3)], startingAt: 0)
        #expect(queue.current?.trackID == 1)
        #expect(queue.advance()?.trackID == 2)
        #expect(queue.current?.trackID == 2)
        #expect(queue.advance()?.trackID == 3)
        #expect(queue.current?.trackID == 3)
        #expect(queue.advance() == nil)
    }

    @Test func repeatAllWraps() {
        var queue = PlaybackQueue()
        queue.set(items: [item(1), item(2)], startingAt: 1)
        queue.setRepeatMode(.all)
        #expect(queue.advance()?.trackID == 1)
        #expect(queue.current?.trackID == 1)
    }

    @Test func repeatOneRepeatsOnlyAutomatically() {
        var queue = PlaybackQueue()
        queue.set(items: [item(1), item(2)], startingAt: 0)
        queue.setRepeatMode(.one)
        #expect(queue.advance(manual: false)?.trackID == 1)
        #expect(queue.current?.trackID == 1)
        #expect(queue.advance(manual: true)?.trackID == 2)
    }

    @Test func goBackStopsAtStartWithoutRepeat() {
        var queue = PlaybackQueue()
        queue.set(items: [item(1), item(2)], startingAt: 1)
        #expect(queue.goBack()?.trackID == 1)
        #expect(queue.goBack() == nil)
        #expect(queue.current?.trackID == 1)
    }

    @Test func shuffleKeepsCurrentAndAllItems() {
        var queue = PlaybackQueue()
        queue.set(items: [item(1), item(2), item(3), item(4)], startingAt: 2)
        queue.setShuffled(true)
        #expect(queue.current?.trackID == 3)
        #expect(Set(queue.order) == Set(0..<4))
        #expect(queue.order.first == 2)
    }

    @Test func insertNextBecomesTheNextItem() {
        var queue = PlaybackQueue()
        queue.set(items: [item(1), item(2)], startingAt: 0)
        queue.insertNext(item(9))
        #expect(queue.peek(after: queue.current?.queueID)?.trackID == 9)
        #expect(queue.upNext().map(\.trackID) == [9, 2])
    }

    @Test func peekHonoursRepeatAll() {
        var queue = PlaybackQueue()
        queue.set(items: [item(1), item(2)], startingAt: 1)
        #expect(queue.peek(after: queue.current?.queueID) == nil)
        queue.setRepeatMode(.all)
        #expect(queue.peek(after: queue.current?.queueID)?.trackID == 1)
    }
}
