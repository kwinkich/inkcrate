import Foundation

public enum RepeatMode: String, CaseIterable, Sendable, Codable {
    case off
    case all
    case one

    public var title: String {
        switch self {
        case .off: "Repeat off"
        case .all: "Repeat all"
        case .one: "Repeat one"
        }
    }
}

public struct QueueItem: Identifiable, Sendable, Equatable {
    public let queueID: UUID
    public let trackID: Int64
    public let url: URL
    public let title: String
    public let artist: String
    public let album: String
    public let durationMs: Int64
    public let artHash: String?

    public init(
        queueID: UUID = UUID(),
        trackID: Int64,
        url: URL,
        title: String,
        artist: String,
        album: String,
        durationMs: Int64,
        artHash: String? = nil
    ) {
        self.queueID = queueID
        self.trackID = trackID
        self.url = url
        self.title = title
        self.artist = artist
        self.album = album
        self.durationMs = durationMs
        self.artHash = artHash
    }

    public var id: UUID { queueID }
    public var duration: TimeInterval { Double(durationMs) / 1_000 }
}

/// Pure queue logic: indices, repeat, shuffle order, and "play next". No audio,
/// no SwiftUI, no database — so every edge case is unit-testable.
public struct PlaybackQueue: Sendable, Equatable {
    public private(set) var items: [QueueItem] = []
    public private(set) var currentIndex: Int?
    public private(set) var order: [Int] = []
    private var orderPosition: Int = 0

    public var repeatMode: RepeatMode = .off
    public private(set) var isShuffled = false

    public init() {}

    public var current: QueueItem? {
        guard let currentIndex, items.indices.contains(currentIndex) else { return nil }
        return items[currentIndex]
    }

    public var isEmpty: Bool { items.isEmpty }

    public mutating func set(items newItems: [QueueItem], startingAt index: Int) {
        items = newItems
        guard items.indices.contains(index) else {
            currentIndex = nil
            order = []
            orderPosition = 0
            return
        }
        currentIndex = index
        rebuildOrder(keeping: index)
    }

    public mutating func clear() {
        items = []
        currentIndex = nil
        order = []
        orderPosition = 0
    }

    public mutating func setRepeatMode(_ mode: RepeatMode) {
        repeatMode = mode
    }

    public mutating func setShuffled(_ value: Bool) {
        guard isShuffled != value else { return }
        isShuffled = value
        if let currentIndex {
            rebuildOrder(keeping: currentIndex)
        }
    }

    /// Advances and returns the new current item. Automatic advance honours
    /// repeat-one; manual next always moves to a different track when possible.
    @discardableResult
    public mutating func advance(manual: Bool = true) -> QueueItem? {
        guard !items.isEmpty else { return nil }
        if !manual, repeatMode == .one, let current {
            return current
        }
        guard let currentIndex, let position = order.firstIndex(of: currentIndex) else { return nil }
        let nextPosition = position + 1
        if order.indices.contains(nextPosition) {
            self.currentIndex = order[nextPosition]
            orderPosition = nextPosition
            return current
        }
        if repeatMode == .all, let first = order.first {
            self.currentIndex = first
            orderPosition = 0
            return current
        }
        return nil
    }

    @discardableResult
    public mutating func goBack() -> QueueItem? {
        guard !items.isEmpty,
              let currentIndex,
              let position = order.firstIndex(of: currentIndex) else { return nil }
        if position > 0 {
            let previous = order[position - 1]
            self.currentIndex = previous
            orderPosition = position - 1
            return current
        }
        if repeatMode == .all, let last = order.last {
            self.currentIndex = last
            orderPosition = order.count - 1
            return current
        }
        return nil
    }

    /// Inserts immediately after the current track. In shuffle mode it becomes
    /// the next item without disturbing the rest of the order.
    public mutating func insertNext(_ item: QueueItem) {
        items.append(item)
        let newIndex = items.count - 1
        if let currentIndex, let position = order.firstIndex(of: currentIndex) {
            order.insert(newIndex, at: position + 1)
        } else {
            currentIndex = newIndex
            order.append(newIndex)
            orderPosition = order.count - 1
        }
    }

    public mutating func append(_ item: QueueItem) {
        items.append(item)
        order.append(items.count - 1)
    }

    public mutating func select(index: Int) {
        guard items.indices.contains(index) else { return }
        currentIndex = index
        if let position = order.firstIndex(of: index) {
            orderPosition = position
        }
    }

    /// Looks ahead without changing state. `automatic` applies repeat-one, which
    /// only matters when the player advances by itself.
    public func peek(after queueID: UUID? = nil, automatic: Bool = true) -> QueueItem? {
        let baseID = queueID ?? current?.queueID
        guard let baseID,
              let baseIndex = items.firstIndex(where: { $0.queueID == baseID }),
              let position = order.firstIndex(of: baseIndex) else { return nil }
        if automatic, repeatMode == .one {
            return items[baseIndex]
        }
        if order.indices.contains(position + 1) {
            return items[order[position + 1]]
        }
        if repeatMode == .all, let first = order.first {
            return items[first]
        }
        return nil
    }

    /// The next few items in play order, excluding the current one.
    public func upNext(limit: Int = 20) -> [QueueItem] {
        guard !items.isEmpty else { return [] }
        let start = min(orderPosition + 1, order.count)
        return order[start...].prefix(limit).compactMap { index in
            items.indices.contains(index) ? items[index] : nil
        }
    }

    private mutating func rebuildOrder(keeping index: Int) {
        if isShuffled {
            var rest = Array(items.indices).filter { $0 != index }
            rest.shuffle()
            order = [index] + rest
            orderPosition = 0
        } else {
            order = Array(items.indices)
            orderPosition = index
        }
    }
}
