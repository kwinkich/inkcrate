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

    /// Updates the engine while a slider is moving, without publishing. A
    /// publish on every tick rebuilds the slider and the knob freezes until
    /// the drag ends.
    public func previewVolume(_ value: Double) {
        engine.volume = Float(min(max(value, 0), 1))
    }

    public let engine: any PlaybackEngine
    private var lastEnqueuedID: UUID?
    private var scheduled: Set<UUID> = []
    /// Queue ids handed to the engine, in the order it will start them. A
    /// gapless advance is matched against this, not against the first item that
    /// happens to share the file URL.
    private var upcoming: [UUID] = []
    /// Bumped whenever a new play, stop, or pause should win over an in-flight
    /// `engine.play`. Opening a file can take hundreds of milliseconds; that
    /// work must not apply to a track the listener has already skipped.
    private var playGeneration = 0
    /// True once `engine.play` has returned for the current generation. Until
    /// then the engine clock still belongs to the previous file.
    private var engineReady = false

    public init(engine: any PlaybackEngine = SFBAudioPlayerEngine()) {
        self.engine = engine
        engine.volume = Float(volume)
        engine.onEvent = { [weak self] event in
            self?.handle(event)
        }
    }

    /// Position to display and to persist. While audio is actually running this
    /// reads the engine, so the bar does not depend on a timer publishing into
    /// SwiftUI. `position` itself changes only on seek, pause, and track changes.
    public var livePosition: TimeInterval {
        if isPlaying, engineReady, let time = engine.currentTime, time.isFinite, time >= 0 {
            return time
        }
        return position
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
            playGeneration += 1
            freezePosition()
            engine.pause()
            isPlaying = false
        } else if engineReady {
            do {
                try engine.resume()
                isPlaying = true
            } catch {
                startCurrent()
            }
        } else {
            startCurrent()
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
        if livePosition > 3 {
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
        let at = livePosition
        let wasPlaying = isPlaying
        queue.setShuffled(value)
        invalidateEngineQueue()
        guard queue.current != nil, wasPlaying || engineReady else { return }
        playGeneration += 1
        engine.stop()
        engineReady = false
        position = at
        if wasPlaying {
            startCurrent(resumeAt: at)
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
            engineReady = true
            lastError = nil
            invalidateEngineQueue()
        } catch {
            isPlaying = false
            lastError = error.localizedDescription
        }
    }

    public func enqueueNext(_ item: QueueItem) {
        queue.insertNext(item)
    }

    /// Replaces the queue with the full album or playlist without reopening the
    /// file that is already playing. Used so the now-playing bar can appear
    /// before every sibling path has been checked on disk.
    public func replaceQueue(items: [QueueItem], keeping queueID: UUID) {
        guard queue.current?.queueID == queueID,
              let index = items.firstIndex(where: { $0.queueID == queueID }) else { return }
        let at = position
        queue.set(items: items, startingAt: index)
        position = at
        invalidateEngineQueue()
        if isPlaying, engineReady {
            scheduleNext()
        }
    }

    public func shutdown() {
        playGeneration += 1
        engine.stop()
    }

    private func startCurrent(resumeAt: TimeInterval? = nil) {
        guard let item = queue.current else { return }
        playGeneration += 1
        let generation = playGeneration
        let url = item.url
        position = resumeAt ?? 0
        duration = item.duration
        isPlaying = true
        engineReady = false
        lastError = nil
        invalidateEngineQueue()
        // Return before opening the file. `AudioPlayer.play` blocks the main
        // thread while it sniffs and decodes headers, and SwiftUI cannot draw
        // the new track until that call returns.
        Task { @MainActor in
            do {
                try engine.play(url: url)
                guard playGeneration == generation else {
                    engine.pause()
                    return
                }
                if let resumeAt, resumeAt > 0 {
                    engine.seek(to: resumeAt)
                    position = resumeAt
                }
                engineReady = true
                if let total = engine.duration, total.isFinite, total > 0 {
                    duration = total
                }
                scheduleNext()
            } catch {
                guard playGeneration == generation else { return }
                isPlaying = false
                engineReady = false
                lastError = error.localizedDescription
            }
        }
    }

    private func invalidateEngineQueue() {
        scheduled.removeAll()
        lastEnqueuedID = nil
        upcoming.removeAll()
    }

    private func freezePosition() {
        if isPlaying, engineReady, let time = engine.currentTime, time.isFinite, time >= 0 {
            position = time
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
            upcoming.append(next.queueID)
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
            if let url, queue.current?.url != url {
                let index = matchingStartIndex(for: url)
                if let index {
                    queue.select(index: index)
                    duration = queue.items[index].duration
                    position = 0
                    engineReady = true
                }
            }
            scheduleNext()
        case .decodingCompleted:
            scheduleNext()
        case .stateChanged(let playing):
            // The ticker and explicit seeks own `position`. Reading the engine
            // here would clobber a restored seek, because a paused engine
            // reports zero until rendering resumes.
            // A paused engine reports zero until rendering resumes. Taking that
            // zero would wipe a restored or just-captured position. Only trust
            // a positive clock, and only while we still believe we are playing.
            if !playing, isPlaying, engineReady,
               let time = engine.currentTime, time.isFinite, time > 0.25 {
                position = time
            }
            isPlaying = playing
        case .failed(let message):
            lastError = message
            isPlaying = false
            engineReady = false
        }
    }

    /// Prefers the item we actually enqueued. Falling back to the first URL
    /// match is only for a start we did not schedule ourselves.
    private func matchingStartIndex(for url: URL) -> Int? {
        if let nextID = upcoming.first,
           let index = queue.items.firstIndex(where: { $0.queueID == nextID }),
           queue.items[index].url == url {
            upcoming.removeFirst()
            return index
        }
        return queue.items.firstIndex(where: { $0.url == url })
    }
}
