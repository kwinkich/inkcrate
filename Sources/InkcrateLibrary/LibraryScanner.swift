import Foundation
import InkcrateCore

/// The scanner is an actor: it owns the only mutable scan state and never runs
/// on the main thread. Metadata reads are bounded, database writes are batched,
/// and cancellation is checked between directories and files.
public actor LibraryScanner {
    private let database: LibraryDatabase
    private let artwork: ArtworkStore
    private let reader: any MetadataReading
    private var folderArtCache: [String: String] = [:]

    public init(
        database: LibraryDatabase,
        artwork: ArtworkStore,
        reader: any MetadataReading = AVMetadataReader()
    ) {
        self.database = database
        self.artwork = artwork
        self.reader = reader
    }

    public func scan(
        root: URL,
        folderID: String,
        onProgress: @Sendable @escaping (ScanProgress) -> Void = { _ in }
    ) async throws -> ScanReport {
        let started = Date()
        folderArtCache.removeAll()
        var report = ScanReport()

        onProgress(ScanProgress(phase: .walking, filesSeen: 0, filesIndexed: 0, filesSkipped: 0, filesFailed: 0))

        let walk: WalkResult
        do {
            walk = try FileWalker.walk(root: root)
        } catch is CancellationError {
            report.cancelled = true
            report.duration = Date().timeIntervalSince(started)
            return report
        }
        report.failed = walk.failedDirectories
        report.skipped = walk.skipped

        let existing: [String: TrackFingerprint]
        do {
            existing = try await database.trackFingerprints(folderID: folderID)
        } catch {
            throw error
        }

        var changed: [AudioFileCandidate] = []
        var unchanged: [String] = []
        changed.reserveCapacity(walk.files.count)
        unchanged.reserveCapacity(walk.files.count)

        for file in walk.files {
            if let previous = existing[file.relativePath],
               previous.size == file.size,
               abs(previous.mtime - file.mtime) < 0.5 {
                unchanged.append(file.relativePath)
            } else {
                changed.append(file)
            }
        }

        let newPaths = Set(changed.map(\.relativePath).filter { existing[$0] == nil })
        report.skipped += unchanged.count

        var lastProgress = Date.distantPast
        var seen: [String] = unchanged
        seen.reserveCapacity(walk.files.count)

        var index = 0
        let chunkSize = Limits.scanBatchSize
        while index < changed.count {
            if Task.isCancelled {
                report.cancelled = true
                break
            }
            let end = min(index + chunkSize, changed.count)
            let chunk = Array(changed[index..<end])
            let metadata = await readMetadata(for: chunk, root: root)

            report.failed += metadata.failed
            report.samples.append(contentsOf: metadata.samples.prefix(max(0, 5 - report.samples.count)))
            if !metadata.tracks.isEmpty {
                do {
                    try await database.upsertTracks(
                        metadata.tracks,
                        folderID: folderID,
                        newPaths: newPaths
                    )
                } catch {
                    throw InkcrateError.database(error.localizedDescription)
                }
                report.added += metadata.tracks.filter { newPaths.contains($0.relativePath) }.count
                report.updated += metadata.tracks.filter { !newPaths.contains($0.relativePath) }.count
                seen.append(contentsOf: metadata.tracks.map(\.relativePath))
            }
            index = end

            let now = Date()
            if now.timeIntervalSince(lastProgress) >= Limits.progressInterval || index == changed.count {
                lastProgress = now
                onProgress(
                    ScanProgress(
                        phase: .reading,
                        filesSeen: walk.files.count,
                        filesIndexed: report.indexed,
                        filesSkipped: report.skipped,
                        filesFailed: report.failed,
                        currentPath: chunk.last?.relativePath
                    )
                )
            }
        }

        if !report.cancelled {
            do {
                onProgress(
                    ScanProgress(
                        phase: .reconciling,
                        filesSeen: walk.files.count,
                        filesIndexed: report.indexed,
                        filesSkipped: report.skipped,
                        filesFailed: report.failed
                    )
                )
                report.missing = try await database.reconcile(folderID: folderID, seenPaths: seen)
                try await database.markDuplicates(folderID: folderID)
                try await database.refreshAlbumStats(folderID: folderID)
            } catch {
                throw InkcrateError.database(error.localizedDescription)
            }
        }

        report.duration = Date().timeIntervalSince(started)
        onProgress(
            ScanProgress(
                phase: .writing,
                filesSeen: walk.files.count,
                filesIndexed: report.indexed,
                filesSkipped: report.skipped,
                filesFailed: report.failed
            )
        )
        return report
    }

    private struct BatchResult: Sendable {
        var tracks: [ScannedTrack]
        var failed: Int
        var samples: [String]
    }

    private func readMetadata(for chunk: [AudioFileCandidate], root: URL) async -> BatchResult {
        var result = BatchResult(tracks: [], failed: 0, samples: [])
        result.tracks.reserveCapacity(chunk.count)

        await withTaskGroup(of: ScannedTrack?.self) { group in
            var iterator = chunk.makeIterator()
            var inFlight = 0
            let limit = Limits.metadataConcurrency

            while inFlight < limit, let file = iterator.next() {
                let reader = self.reader
                let artwork = self.artwork
                let rootName = root.lastPathComponent
                group.addTask {
                    await Self.makeTrack(file, rootName: rootName, reader: reader, artwork: artwork)
                }
                inFlight += 1
            }

            while let track = await group.next() {
                inFlight -= 1
                if var track {
                    if track.artHash == nil,
                       let source = chunk.first(where: { $0.relativePath == track.relativePath }) {
                        track.artHash = await folderArtwork(beside: source.url)
                    }
                    result.tracks.append(track)
                } else {
                    result.failed += 1
                }
                if Task.isCancelled {
                    group.cancelAll()
                    break
                }
                if let file = iterator.next() {
                    let reader = self.reader
                    let artwork = self.artwork
                    let rootName = root.lastPathComponent
                    group.addTask {
                        await Self.makeTrack(file, rootName: rootName, reader: reader, artwork: artwork)
                    }
                    inFlight += 1
                }
            }
        }
        return result
    }

    /// Looks for `cover.jpg` / `folder.jpg` (and png/jpeg variants) next to the
    /// audio file. The result is cached per directory so a 12-track album reads
    /// the image once. Only files inside the already-validated scan root are
    /// candidates, because the walker never yields a file outside it.
    private func folderArtwork(beside file: URL) async -> String? {
        let directory = file.deletingLastPathComponent()
        let key = directory.path
        if let cached = folderArtCache[key] {
            return cached.isEmpty ? nil : cached
        }
        let names = [
            "cover.jpg", "cover.jpeg", "cover.png",
            "folder.jpg", "folder.jpeg", "folder.png",
            "Cover.jpg", "Folder.jpg", "front.jpg",
        ]
        for name in names {
            let url = directory.appendingPathComponent(name)
            guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                  values.isRegularFile == true,
                  let size = values.fileSize,
                  size > 0,
                  size <= Limits.maxArtworkBytes,
                  let data = try? Data(contentsOf: url, options: [.mappedIfSafe]),
                  let hash = try? await artwork.store(data) else { continue }
            folderArtCache[key] = hash
            return hash
        }
        folderArtCache[key] = ""
        return nil
    }

    private static func makeTrack(
        _ file: AudioFileCandidate,
        rootName: String,
        reader: any MetadataReading,
        artwork: ArtworkStore
    ) async -> ScannedTrack? {
        guard !Task.isCancelled else { return nil }
        guard let format = AudioFormat(url: file.url) else { return nil }

        let metadata = (try? await reader.read(url: file.url)) ?? TrackMetadata()
        let inferred = InferredTags.from(relativePath: file.relativePath, rootName: rootName)

        var artHash: String?
        if let data = metadata.artworkData {
            artHash = try? await artwork.store(data)
        }

        let title = clean(metadata.title, fallback: inferred.title)
        let artist = clean(metadata.artist, fallback: inferred.artist)
        let albumArtist = clean(metadata.albumArtist ?? metadata.artist, fallback: inferred.albumArtist)
        let album = clean(metadata.album, fallback: inferred.album)

        return ScannedTrack(
            relativePath: file.relativePath,
            title: title,
            artist: artist,
            albumArtist: albumArtist,
            album: album,
            trackNo: metadata.trackNo,
            discNo: metadata.discNo,
            year: metadata.year,
            genre: cleanOptional(metadata.genre),
            sortTitle: cleanOptional(metadata.sortTitle),
            sortArtist: cleanOptional(metadata.sortArtist),
            sortAlbumArtist: cleanOptional(metadata.sortAlbumArtist),
            sortAlbum: cleanOptional(metadata.sortAlbum),
            durationMs: metadata.durationMs,
            format: format.rawValue,
            bitrate: metadata.bitrate,
            sampleRate: metadata.sampleRate,
            channels: metadata.channels,
            size: file.size,
            mtime: file.mtime,
            artHash: artHash
        )
    }

    private static func clean(_ raw: String?, fallback: String) -> String {
        cleanOptional(raw) ?? fallback
    }

    private static func cleanOptional(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let value = raw
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\u{0000}", with: "")
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return nil }
        if value.utf8.count <= 1_024 { return value }
        return String(value.prefix(1_024))
    }
}
