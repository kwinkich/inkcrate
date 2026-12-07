import CoreServices
import Foundation

/// Watches one music folder (recursively) with FSEvents and reports coalesced
/// changes. Events are debounced by the stream latency, so a copy of fifty
/// files produces one callback instead of fifty scans.
///
/// The watcher only observes the folder the user selected; it cannot widen its
/// own scope. `start()` and `stop()` are safe to call repeatedly.
public final class FolderWatcher: @unchecked Sendable {
    private let root: URL
    private let latency: TimeInterval
    private let onChange: @Sendable () -> Void
    private let queue: DispatchQueue
    private let lock = NSLock()
    private var stream: FSEventStreamRef?

    public init(
        root: URL,
        latency: TimeInterval = 1.0,
        onChange: @escaping @Sendable () -> Void
    ) {
        self.root = root
        self.latency = max(0.1, latency)
        self.onChange = onChange
        self.queue = DispatchQueue(label: "local.inkcrate.folder-watcher", qos: .utility)
    }

    public var isRunning: Bool {
        lock.lock()
        defer { lock.unlock() }
        return stream != nil
    }

    public func start() {
        lock.lock()
        defer { lock.unlock() }
        guard stream == nil else { return }

        var context = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passUnretained(self).toOpaque(),
            retain: nil,
            release: nil,
            copyDescription: nil
        )

        let flags = UInt32(
            kFSEventStreamCreateFlagUseCFTypes
                | kFSEventStreamCreateFlagFileEvents
                | kFSEventStreamCreateFlagWatchRoot
        )

        guard let created = FSEventStreamCreate(
            kCFAllocatorDefault,
            folderWatcherCallback,
            &context,
            [root.path] as CFArray,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            latency,
            flags
        ) else { return }

        FSEventStreamSetDispatchQueue(created, queue)
        guard FSEventStreamStart(created) else {
            FSEventStreamInvalidate(created)
            FSEventStreamRelease(created)
            return
        }
        stream = created
    }

    public func stop() {
        lock.lock()
        guard let stream else {
            lock.unlock()
            return
        }
        self.stream = nil
        lock.unlock()

        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
    }

    deinit {
        stop()
    }

    fileprivate func notify() {
        onChange()
    }
}

private func folderWatcherCallback(
    _ stream: ConstFSEventStreamRef,
    _ info: UnsafeMutableRawPointer?,
    _ numEvents: Int,
    _ eventPaths: UnsafeMutableRawPointer,
    _ eventFlags: UnsafePointer<FSEventStreamEventFlags>,
    _ eventIDs: UnsafePointer<FSEventStreamEventId>
) {
    guard let info else { return }
    let watcher = Unmanaged<FolderWatcher>.fromOpaque(info).takeUnretainedValue()
    watcher.notify()
}
