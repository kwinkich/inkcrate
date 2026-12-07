import Combine
import Foundation

/// The UI-facing player. It owns queue state and translates engine events into
/// observable properties; no SwiftUI view talks to the audio engine directly.
@MainActor
public final class PlayerModel: ObservableObject {
    @Published public private(set) var queue = PlaybackQueue()
    @Published public private(set) var isPlaying = false
    @Published public private(set) var position: TimeInterval = 0
    @Published public private(set) var duration: TimeInterval = 0
    @Published public private(set) var lastError: String?

    @Published public var volume: Double = 0.8 {
        didSet {
            let clamped = min(max(volume, 0), 1)
            if clamped != volume {
                volume = clamped
                return
            }
            engine.volume = Float(clamped)
        }
    }

    public let engine: any PlaybackEngine
    private var ticker: Task<Void, Never>?
    private var lastEnqueuedID: UUID?
    private var scheduled: Set<UUID> = []

    public init(engine: any PlaybackEngine = SFBAudioPlayerEngine()) {
        self.engine = engine
        engine.volume = Float(volume)
        engine.onEvent = { [weak self] event in
            self?.handle(event)
        }
        startTicker()
    }

    public var current: QueueItem? { queue.current }
    public var upNext: [QueueItem] { queue.upNext() }
    public var repeatMode: RepeatMode { queue.repeatMode }
    public var isShuffled: Bool { queue.isShuffled }

    /// Cycles off → all → one, the order most players use.
    public func cycleRepeatMode() {
        switch queue.repeatMode {
        case .off: setRepeatMode(.all)
        case .all: setRepeatMode(.one)
        case .one: setRepeatMode(.off)
        }
    }

    public func play(items: [QueueItem], startingAt index: Int = 0) {
        guard items.indices.contains(index) else { return }
        queue.set(items: items, startingAt: index)
        startCurrent()
    }

    public func togglePlayPause() {
        guard queue.current != nil else { return }
        if isPlaying {
            engine.pause()
            isPlaying = false
        } else {
            do {
                try engine.resume()
                isPlaying = true
            } catch {
                startCurrent()
            }
        }
    }

    public func next() {
        engine.stop()
        scheduled.removeAll()
        lastEnqueuedID = nil
        if let item = queue.advance(manual: true) {
            _ = item
            startCurrent()
        } else {
            isPlaying = false
            position = 0
        }
    }

    public func previous() {
        if position > 3 {
            seek(to: 0)
            return
        }
        engine.stop()
        scheduled.removeAll()
        lastEnqueuedID = nil
        if queue.goBack() != nil {
            startCurrent()
        } else {
            seek(to: 0)
        }
    }

    public func seek(to seconds: TimeInterval) {
        let target = min(max(seconds, 0), duration > 0 ? duration : seconds)
        engine.seek(to: target)
        position = target
    }

    public func setRepeatMode(_ mode: RepeatMode) {
        queue.setRepeatMode(mode)
    }

    public func setShuffled(_ value: Bool) {
        queue.setShuffled(value)
        scheduled.removeAll()
        lastEnqueuedID = nil
        if queue.current != nil {
            engine.stop()
            startCurrent()
        }
    }

    public func playSingle(_ item: QueueItem) {
        play(items: [item], startingAt: 0)
    }

    /// Reloads the last track without starting playback. Used on launch so a
    /// restored session does not surprise the listener with sound.
    public func restorePaused(_ items: [QueueItem], startingAt index: Int, at seconds: TimeInterval) {
        guard items.indices.contains(index) else { return }
        queue.set(items: items, startingAt: index)
        let item = items[index]
        do {
            try engine.play(url: item.url)
            engine.pause()
            let target = max(0, seconds)
            engine.seek(to: target)
            position = target
            duration = item.duration
            isPlaying = false
            lastError = nil
            scheduled.removeAll()
            lastEnqueuedID = nil
        } catch {
            isPlaying = false
            lastError = error.localizedDescription
        }
    }

    public func enqueueNext(_ item: QueueItem) {
        queue.insertNext(item)
    }

    public func shutdown() {
        ticker?.cancel()
        ticker = nil
        engine.stop()
    }

    private func startCurrent() {
        guard let item = queue.current else { return }
        do {
            try engine.play(url: item.url)
            position = 0
            duration = item.duration
            lastEnqueuedID = nil
            scheduled.removeAll()
            isPlaying = true
            lastError = nil
            scheduleNext()
        } catch {
            isPlaying = false
            lastError = error.localizedDescription
        }
    }

    private func scheduleNext() {
        guard let base = lastEnqueuedID ?? queue.current?.queueID else { return }
        guard let next = queue.peek(after: base, automatic: true) else { return }
        // Avoid enqueueing the same item twice; repeat-one still gets one
        // look-ahead copy, but decoding callbacks cannot grow the queue.
        if scheduled.contains(next.queueID) { return }
        do {
            try engine.enqueue(url: next.url)
            lastEnqueuedID = next.queueID
            scheduled.insert(next.queueID)
        } catch {
            lastError = error.localizedDescription
        }
    }

    private func handle(_ event: PlaybackEvent) {
        switch event {
        case .started(let url):
            // A restored queue has already selected its track and seeked to
            // the saved position. Only a start for a different item moves the
            // queue and resets time; otherwise a late start event would undo
            // the restore. Playback state comes from `stateChanged`.
            if let url, queue.current?.url != url,
               let index = queue.items.firstIndex(where: { $0.url == url }) {
                queue.select(index: index)
                duration = queue.items[index].duration
                position = 0
            }
            scheduleNext()
        case .decodingCompleted:
            scheduleNext()
        case .stateChanged(let playing):
            // The ticker and explicit seeks own `position`. Reading the engine
            // here would clobber a restored seek, because a paused engine
            // reports zero until rendering resumes.
            isPlaying = playing
        case .failed(let message):
            lastError = message
            isPlaying = false
        }
    }

    private func startTicker() {
        ticker?.cancel()
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(250))
                guard let self else { return }
                if self.isPlaying {
                    self.position = self.engine.currentTime ?? self.position
                    self.duration = self.engine.duration ?? self.duration
                }
            }
        }
    }
}
