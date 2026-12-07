import Foundation
import GRDB
import InkcrateCore

/// SQLite is the single source of truth for the library. All reads and writes
/// go through this type; the UI never sees a `Database` handle.
public struct LibraryDatabase: Sendable {
    private let queue: DatabaseQueue

    public static func defaultURL(fileManager: FileManager = .default) throws -> URL {
        let support = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let directory = support.appendingPathComponent("Inkcrate", isDirectory: true)
        try fileManager.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        // `attributes` only applies on creation; tighten an existing directory.
        try? fileManager.setAttributes(
            [.posixPermissions: 0o700],
            ofItemAtPath: directory.path
        )
        return directory.appendingPathComponent("library.sqlite", isDirectory: false)
    }

    public init(path: URL) throws {
        let directory = path.deletingLastPathComponent()
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        try? FileManager.default.setAttributes(
            [.posixPermissions: 0o700],
            ofItemAtPath: directory.path
        )

        var configuration = Configuration()
        configuration.foreignKeysEnabled = true
        configuration.busyMode = .timeout(5)
        configuration.journalMode = .wal
        configuration.prepareDatabase { db in
            try db.execute(sql: "PRAGMA synchronous = NORMAL")
            try db.execute(sql: "PRAGMA temp_store = MEMORY")
        }

        let queue = try DatabaseQueue(path: path.path, configuration: configuration)
        try Self.migrator.migrate(queue)
        self.queue = queue

        try? FileManager.default.setAttributes(
            [.posixPermissions: 0o600],
            ofItemAtPath: path.path
        )
    }

    private static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("v1") { db in
            try db.execute(sql: Schema.v1)
        }
        migrator.registerMigration("v2") { db in
            try db.execute(sql: Schema.v2)
        }
        return migrator
    }

    // MARK: - Async plumbing

    public func read<T: Sendable>(_ body: @escaping @Sendable (Database) throws -> T) async throws -> T {
        try await queue.read(body)
    }

    @discardableResult
    public func write<T: Sendable>(_ body: @escaping @Sendable (Database) throws -> T) async throws -> T {
        try await queue.write(body)
    }

    // MARK: - Folders

    public func folders() async throws -> [FolderRef] {
        try await read { db in
            try Row.fetchAll(db, sql: "SELECT id, path, bookmark FROM folders ORDER BY added_at")
                .map { row in
                    FolderRef(
                        id: row["id"],
                        path: row["path"],
                        bookmark: row["bookmark"]
                    )
                }
        }
    }

    public func saveFolder(_ folder: FolderRef) async throws {
        try await write { db in
            try db.execute(
                sql: """
                INSERT INTO folders(id, path, bookmark, added_at)
                VALUES (?, ?, ?, ?)
                ON CONFLICT(id) DO UPDATE SET path = excluded.path, bookmark = excluded.bookmark
                """,
                arguments: [folder.id, folder.path, folder.bookmark, Date().timeIntervalSince1970]
            )
        }
    }

    public func touchFolder(id: String, at date: Date) async throws {
        try await write { db in
            try db.execute(
                sql: "UPDATE folders SET last_scan_at = ? WHERE id = ?",
                arguments: [date.timeIntervalSince1970, id]
            )
        }
    }

    /// Removes every track for a folder and prunes artists and albums that no
    /// longer own a track. Playlist items cascade with their tracks.
    public func clearFolder(id: String) async throws {
        try await write { db in
            try db.execute(sql: "DELETE FROM tracks WHERE folder_id = ?", arguments: [id])
            try db.execute(
                sql: "DELETE FROM albums WHERE id NOT IN (SELECT DISTINCT album_id FROM tracks)"
            )
            try db.execute(
                sql: """
                DELETE FROM artists WHERE id NOT IN (
                    SELECT artist_id FROM tracks
                    UNION SELECT album_artist_id FROM albums
                )
                """
            )
        }
    }

    // MARK: - Albums and tracks

    public func albums() async throws -> [AlbumSummary] {
        try await read { db in
            try Row.fetchAll(
                db,
                sql: """
                SELECT al.id, al.title, ar.name AS artist, al.year, al.art_hash,
                       al.track_count, al.disc_count, al.duration_ms
                FROM albums al
                JOIN artists ar ON ar.id = al.album_artist_id
                ORDER BY al.sort_title, ar.sort_name
                """
            ).map { row in
                AlbumSummary(
                    id: row["id"],
                    title: row["title"],
                    artist: row["artist"],
                    year: row["year"],
                    artHash: row["art_hash"],
                    trackCount: row["track_count"],
                    discCount: row["disc_count"],
                    durationMs: row["duration_ms"]
                )
            }
        }
    }

    public func albumTracks(albumID: Int64) async throws -> [TrackSummary] {
        try await read { db in
            try Row.fetchAll(
                db,
                sql: """
                SELECT t.id, t.album_id, t.title, ar.name AS artist, al.title AS album,
                       t.track_no, t.disc_no, COALESCE(t.duration_ms, 0) AS duration_ms,
                       t.format, t.path, t.unavailable, t.duplicate_of, al.art_hash AS art_hash
                FROM tracks t
                JOIN artists ar ON ar.id = t.artist_id
                JOIN albums al ON al.id = t.album_id
                WHERE t.album_id = ?
                ORDER BY t.disc_no, t.track_no, t.sort_title
                """,
                arguments: [albumID]
            ).map(Self.trackSummary)
        }
    }

    public func track(id: Int64) async throws -> TrackSummary? {
        try await read { db in
            try Row.fetchOne(
                db,
                sql: """
                SELECT t.id, t.album_id, t.title, ar.name AS artist, al.title AS album,
                       t.track_no, t.disc_no, COALESCE(t.duration_ms, 0) AS duration_ms,
                       t.format, t.path, t.unavailable, t.duplicate_of, al.art_hash AS art_hash
                FROM tracks t
                JOIN artists ar ON ar.id = t.artist_id
                JOIN albums al ON al.id = t.album_id
                WHERE t.id = ?
                """,
                arguments: [id]
            ).map(Self.trackSummary)
        }
    }

    public func searchTracks(_ raw: String) async throws -> [SearchHit] {
        guard let match = FTSQuery.sanitize(raw) else { return [] }
        return try await read { db in
            try Row.fetchAll(
                db,
                sql: """
                SELECT t.id, t.title, ar.name AS artist, al.title AS album,
                       t.album_id, COALESCE(t.duration_ms, 0) AS duration_ms,
                       al.art_hash AS art_hash
                FROM track_search
                JOIN tracks t ON t.id = track_search.rowid
                JOIN artists ar ON ar.id = t.artist_id
                JOIN albums al ON al.id = t.album_id
                WHERE track_search MATCH ? AND t.unavailable = 0
                ORDER BY bm25(track_search)
                LIMIT ?
                """,
                arguments: [match, Limits.maxSearchResults]
            ).map { row in
                SearchHit(
                    id: row["id"],
                    title: row["title"],
                    artist: row["artist"],
                    album: row["album"],
                    albumID: row["album_id"],
                    durationMs: row["duration_ms"],
                    artHash: row["art_hash"]
                )
            }
        }
    }

    public func recentTracks(limit: Int = 50) async throws -> [SearchHit] {
        try await read { db in
            try Row.fetchAll(
                db,
                sql: """
                SELECT t.id, t.title, ar.name AS artist, al.title AS album,
                       t.album_id, COALESCE(t.duration_ms, 0) AS duration_ms,
                       al.art_hash AS art_hash
                FROM tracks t
                JOIN artists ar ON ar.id = t.artist_id
                JOIN albums al ON al.id = t.album_id
                WHERE t.last_played_at IS NOT NULL AND t.unavailable = 0
                ORDER BY t.last_played_at DESC
                LIMIT ?
                """,
                arguments: [limit]
            ).map { row in
                SearchHit(
                    id: row["id"],
                    title: row["title"],
                    artist: row["artist"],
                    album: row["album"],
                    albumID: row["album_id"],
                    durationMs: row["duration_ms"],
                    artHash: row["art_hash"]
                )
            }
        }
    }

    public func recordPlay(trackID: Int64, at date: Date = Date()) async throws {
        try await write { db in
            try db.execute(
                sql: "UPDATE tracks SET play_count = play_count + 1, last_played_at = ? WHERE id = ?",
                arguments: [date.timeIntervalSince1970, trackID]
            )
        }
    }

    // MARK: - Scanner writes

    /// Upserts a batch in one transaction. The caller passes `newPaths` so the
    /// report can distinguish additions from updates without an extra query.
    public func upsertTracks(
        _ tracks: [ScannedTrack],
        folderID: String,
        newPaths: Set<String>,
        now: Date = Date()
    ) async throws {
        guard !tracks.isEmpty else { return }
        try await write { db in
            for track in tracks {
                let artistID = try Self.artistID(db, name: track.artist, sortName: track.sortArtist)
                let albumArtistID = try Self.artistID(db, name: track.albumArtist, sortName: track.sortAlbumArtist)
                let albumID = try Self.albumID(
                    db,
                    title: track.album,
                    sortTitle: track.sortAlbum,
                    albumArtistID: albumArtistID,
                    year: track.year,
                    genre: track.genre,
                    artHash: track.artHash
                )
                try db.execute(
                    sql: """
                    INSERT INTO tracks(
                        folder_id, path, title, sort_title, artist_id, album_id,
                        track_no, disc_no, duration_ms, format, bitrate, sample_rate,
                        channels, size, mtime, art_hash, unavailable, added_at
                    )
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 0, ?)
                    ON CONFLICT(folder_id, path) DO UPDATE SET
                        title = excluded.title,
                        sort_title = excluded.sort_title,
                        artist_id = excluded.artist_id,
                        album_id = excluded.album_id,
                        track_no = excluded.track_no,
                        disc_no = excluded.disc_no,
                        duration_ms = excluded.duration_ms,
                        format = excluded.format,
                        bitrate = excluded.bitrate,
                        sample_rate = excluded.sample_rate,
                        channels = excluded.channels,
                        size = excluded.size,
                        mtime = excluded.mtime,
                        art_hash = excluded.art_hash,
                        unavailable = 0
                    """,
                    arguments: [
                        folderID, track.relativePath, track.title, SortKey.make(track.sortTitle ?? track.title),
                        artistID, albumID, track.trackNo, track.discNo, track.durationMs,
                        track.format, track.bitrate, track.sampleRate, track.channels,
                        track.size, track.mtime, track.artHash,
                        now.timeIntervalSince1970,
                    ]
                )
            }
        }
    }

    /// Marks every track in a folder as unavailable before a fresh pass marks
    /// the survivors. This is the reconciliation half of FR-LIB-05.
    public func markAllUnavailable(folderID: String) async throws {
        try await write { db in
            try db.execute(
                sql: "UPDATE tracks SET unavailable = 1 WHERE folder_id = ?",
                arguments: [folderID]
            )
        }
    }

    public func markAvailable(folderID: String, paths: [String], batchSize: Int = 500) async throws {
        guard !paths.isEmpty else { return }
        try await write { db in
            try Self.markAvailable(db, folderID: folderID, paths: paths, batchSize: batchSize)
        }
    }

    /// One transaction for the whole reconciliation: everything is unavailable,
    /// then the paths seen in this pass are available again. A crash can never
    /// leave the library in a half-reconciled state.
    @discardableResult
    public func reconcile(folderID: String, seenPaths: [String]) async throws -> Int {
        try await write { db in
            try db.execute(
                sql: "UPDATE tracks SET unavailable = 1 WHERE folder_id = ?",
                arguments: [folderID]
            )
            try Self.markAvailable(db, folderID: folderID, paths: seenPaths)
            return try Int.fetchOne(
                db,
                sql: "SELECT COUNT(*) FROM tracks WHERE folder_id = ? AND unavailable = 1",
                arguments: [folderID]
            ) ?? 0
        }
    }

    public func trackFingerprints(folderID: String) async throws -> [String: TrackFingerprint] {
        try await read { db in
            var result: [String: TrackFingerprint] = [:]
            let rows = try Row.fetchAll(
                db,
                sql: "SELECT path, size, mtime, unavailable FROM tracks WHERE folder_id = ?",
                arguments: [folderID]
            )
            result.reserveCapacity(rows.count)
            for row in rows {
                let path: String = row["path"]
                result[path] = TrackFingerprint(
                    size: row["size"],
                    mtime: row["mtime"],
                    unavailable: row["unavailable"]
                )
            }
            return result
        }
    }

    public func trackCount(folderID: String) async throws -> Int {
        try await read { db in
            try Int.fetchOne(
                db,
                sql: "SELECT COUNT(*) FROM tracks WHERE folder_id = ?",
                arguments: [folderID]
            ) ?? 0
        }
    }

    /// Marks duplicates by exact size, duration and title within a folder. No
    /// file is ever removed automatically.
    public func markDuplicates(folderID: String) async throws {
        try await write { db in
            try db.execute(
                sql: """
                UPDATE tracks AS t SET duplicate_of = (
                    SELECT MIN(t2.id) FROM tracks t2
                    WHERE t2.folder_id = t.folder_id
                      AND t2.id < t.id
                      AND t2.size = t.size
                      AND t2.duration_ms = t.duration_ms
                      AND lower(t2.title) = lower(t.title)
                )
                WHERE t.folder_id = ? AND t.duplicate_of IS NULL
                """,
                arguments: [folderID]
            )
        }
    }

    public func refreshAlbumStats(folderID: String) async throws {
        try await write { db in
            try db.execute(
                sql: """
                UPDATE albums SET
                    track_count = (
                        SELECT COUNT(*) FROM tracks
                        WHERE album_id = albums.id AND unavailable = 0
                    ),
                    disc_count = (
                        SELECT COALESCE(MAX(disc_no), 1) FROM tracks
                        WHERE album_id = albums.id AND unavailable = 0
                    ),
                    duration_ms = (
                        SELECT COALESCE(SUM(duration_ms), 0) FROM tracks
                        WHERE album_id = albums.id AND unavailable = 0
                    )
                WHERE id IN (SELECT DISTINCT album_id FROM tracks WHERE folder_id = ?)
                """,
                arguments: [folderID]
            )
        }
    }

    public func unavailableCount(folderID: String) async throws -> Int {
        try await read { db in
            try Int.fetchOne(
                db,
                sql: "SELECT COUNT(*) FROM tracks WHERE folder_id = ? AND unavailable = 1",
                arguments: [folderID]
            ) ?? 0
        }
    }

    // MARK: - Playlists

    public func playlists() async throws -> [PlaylistSummary] {
        try await read { db in
            try Row.fetchAll(
                db,
                sql: """
                SELECT p.id, p.name, COUNT(i.id) AS track_count
                FROM playlists p
                LEFT JOIN playlist_items i ON i.playlist_id = p.id
                GROUP BY p.id
                ORDER BY p.name COLLATE NOCASE
                """
            ).map { row in
                PlaylistSummary(id: row["id"], name: row["name"], trackCount: row["track_count"])
            }
        }
    }

    @discardableResult
    public func createPlaylist(name rawName: String) async throws -> Int64 {
        let name = try Self.validatedName(rawName)
        return try await write { db in
            try db.execute(
                sql: "INSERT INTO playlists(name, created_at, updated_at) VALUES (?, ?, ?)",
                arguments: [name, Date().timeIntervalSince1970, Date().timeIntervalSince1970]
            )
            return db.lastInsertedRowID
        }
    }

    public func renamePlaylist(id: Int64, name rawName: String) async throws {
        let name = try Self.validatedName(rawName)
        try await write { db in
            try db.execute(
                sql: "UPDATE playlists SET name = ?, updated_at = ? WHERE id = ?",
                arguments: [name, Date().timeIntervalSince1970, id]
            )
        }
    }

    public func deletePlaylist(id: Int64) async throws {
        try await write { db in
            try db.execute(sql: "DELETE FROM playlists WHERE id = ?", arguments: [id])
        }
    }

    public func playlistTracks(playlistID: Int64) async throws -> [TrackSummary] {
        try await read { db in
            try Row.fetchAll(
                db,
                sql: """
                SELECT t.id, t.album_id, t.title, ar.name AS artist, al.title AS album,
                       t.track_no, t.disc_no, COALESCE(t.duration_ms, 0) AS duration_ms,
                       t.format, t.path, t.unavailable, t.duplicate_of, al.art_hash AS art_hash
                FROM playlist_items i
                JOIN tracks t ON t.id = i.track_id
                JOIN artists ar ON ar.id = t.artist_id
                JOIN albums al ON al.id = t.album_id
                WHERE i.playlist_id = ?
                ORDER BY i.position
                """,
                arguments: [playlistID]
            ).map(Self.trackSummary)
        }
    }

    public func addTracks(_ ids: [Int64], to playlistID: Int64) async throws {
        guard !ids.isEmpty else { return }
        try await write { db in
            let next = try Int.fetchOne(
                db,
                sql: "SELECT COALESCE(MAX(position), -1) + 1 FROM playlist_items WHERE playlist_id = ?",
                arguments: [playlistID]
            ) ?? 0
            for (offset, trackID) in ids.enumerated() {
                try db.execute(
                    sql: "INSERT INTO playlist_items(playlist_id, track_id, position) VALUES (?, ?, ?)",
                    arguments: [playlistID, trackID, next + offset]
                )
            }
            try db.execute(
                sql: "UPDATE playlists SET updated_at = ? WHERE id = ?",
                arguments: [Date().timeIntervalSince1970, playlistID]
            )
        }
    }

    public func removePlaylistItems(ids: [Int64], playlistID: Int64) async throws {
        guard !ids.isEmpty else { return }
        try await write { db in
            for id in ids {
                try db.execute(
                    sql: "DELETE FROM playlist_items WHERE track_id = ? AND playlist_id = ?",
                    arguments: [id, playlistID]
                )
            }
            try Self.normalizePositions(db, playlistID: playlistID)
        }
    }

    /// Moves a row by rewriting positions in one transaction. Positions are not
    /// unique-constrained, so no temporary offsets are required.
    public func movePlaylistItem(playlistID: Int64, from: Int, to: Int) async throws {
        try await write { db in
            let rows = try Row.fetchAll(
                db,
                sql: "SELECT id FROM playlist_items WHERE playlist_id = ? ORDER BY position",
                arguments: [playlistID]
            )
            guard rows.indices.contains(from), rows.indices.contains(to), from != to else { return }
            var ids = rows.map { $0["id"] as Int64 }
            let moved = ids.remove(at: from)
            ids.insert(moved, at: to)
            for (position, id) in ids.enumerated() {
                try db.execute(
                    sql: "UPDATE playlist_items SET position = ? WHERE id = ?",
                    arguments: [position, id]
                )
            }
            try db.execute(
                sql: "UPDATE playlists SET updated_at = ? WHERE id = ?",
                arguments: [Date().timeIntervalSince1970, playlistID]
            )
        }
    }

    // MARK: - Settings

    public func setting(for key: String) async throws -> Data? {
        try await read { db in
            try Data.fetchOne(
                db,
                sql: "SELECT value FROM settings WHERE key = ?",
                arguments: [key]
            )
        }
    }

    public func setSetting(_ value: Data?, for key: String) async throws {
        try await write { db in
            if let value {
                try db.execute(
                    sql: """
                    INSERT INTO settings(key, value, updated_at) VALUES (?, ?, ?)
                    ON CONFLICT(key) DO UPDATE SET value = excluded.value, updated_at = excluded.updated_at
                    """,
                    arguments: [key, value, Date().timeIntervalSince1970]
                )
            } else {
                try db.execute(sql: "DELETE FROM settings WHERE key = ?", arguments: [key])
            }
        }
    }

    // MARK: - Scan runs

    @discardableResult
    public func beginScan(folderID: String) async throws -> Int64 {
        try await write { db in
            try db.execute(
                sql: "INSERT INTO scan_runs(folder_id, started_at) VALUES (?, ?)",
                arguments: [folderID, Date().timeIntervalSince1970]
            )
            return db.lastInsertedRowID
        }
    }

    public func finishScan(id: Int64, report: ScanReport) async throws {
        try await write { db in
            try db.execute(
                sql: """
                UPDATE scan_runs SET finished_at = ?, added = ?, updated = ?, missing = ?,
                    failed = ?, cancelled = ?
                WHERE id = ?
                """,
                arguments: [
                    Date().timeIntervalSince1970, report.added, report.updated, report.missing,
                    report.failed, report.cancelled, id,
                ]
            )
        }
    }

    // MARK: - Helpers

    private static func trackSummary(_ row: Row) -> TrackSummary {
        TrackSummary(
            id: row["id"],
            albumID: row["album_id"],
            title: row["title"],
            artist: row["artist"],
            album: row["album"],
            trackNo: row["track_no"],
            discNo: row["disc_no"],
            durationMs: row["duration_ms"],
            format: row["format"],
            relativePath: row["path"],
            unavailable: row["unavailable"],
            isDuplicate: row["duplicate_of"] != nil,
            artHash: row["art_hash"]
        )
    }

    private static func validatedName(_ raw: String) throws -> String {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.utf8.count <= Limits.maxNameBytes else {
            throw InkcrateError.invalidPlaylist("the name is empty or too long")
        }
        return name
    }

    static func artistID(_ db: Database, name rawName: String, sortName: String? = nil) throws -> Int64 {
        let name = SortKey.display(rawName).isEmpty ? "Unknown Artist" : SortKey.display(rawName)
        let sort = SortKey.make(sortName ?? name)
        if let id = try Int64.fetchOne(
            db,
            sql: "SELECT id FROM artists WHERE name = ?",
            arguments: [name]
        ) {
            if sortName != nil {
                try db.execute(
                    sql: "UPDATE artists SET sort_name = ? WHERE id = ?",
                    arguments: [sort, id]
                )
            }
            return id
        }
        try db.execute(
            sql: "INSERT INTO artists(name, sort_name) VALUES (?, ?)",
            arguments: [name, sort]
        )
        return db.lastInsertedRowID
    }

    static func albumID(
        _ db: Database,
        title rawTitle: String,
        sortTitle: String? = nil,
        albumArtistID: Int64,
        year: Int?,
        genre: String?,
        artHash: String?
    ) throws -> Int64 {
        let title = SortKey.display(rawTitle).isEmpty ? "Unknown Album" : SortKey.display(rawTitle)
        let sort = SortKey.make(sortTitle ?? title)
        if let id = try Int64.fetchOne(
            db,
            sql: "SELECT id FROM albums WHERE title = ? AND album_artist_id = ?",
            arguments: [title, albumArtistID]
        ) {
            try db.execute(
                sql: """
                UPDATE albums SET year = COALESCE(?, year), genre = COALESCE(?, genre),
                    art_hash = COALESCE(?, art_hash),
                    sort_title = CASE WHEN ? IS NULL THEN sort_title ELSE ? END
                WHERE id = ?
                """,
                arguments: [year, genre, artHash, sortTitle, sort, id]
            )
            return id
        }
        try db.execute(
            sql: """
            INSERT INTO albums(title, sort_title, album_artist_id, year, genre, art_hash)
            VALUES (?, ?, ?, ?, ?, ?)
            """,
            arguments: [title, sort, albumArtistID, year, genre, artHash]
        )
        return db.lastInsertedRowID
    }

    private static func markAvailable(
        _ db: Database,
        folderID: String,
        paths: [String],
        batchSize: Int = 500
    ) throws {
        guard !paths.isEmpty else { return }
        var start = 0
        while start < paths.count {
            let end = min(start + batchSize, paths.count)
            let chunk = Array(paths[start..<end])
            let placeholders = Array(repeating: "?", count: chunk.count).joined(separator: ",")
            var arguments: [any DatabaseValueConvertible] = [folderID]
            arguments.append(contentsOf: chunk)
            try db.execute(
                sql: "UPDATE tracks SET unavailable = 0 WHERE folder_id = ? AND path IN (\(placeholders))",
                arguments: StatementArguments(arguments)
            )
            start = end
        }
    }

    private static func normalizePositions(_ db: Database, playlistID: Int64) throws {        let rows = try Row.fetchAll(
            db,
            sql: "SELECT id FROM playlist_items WHERE playlist_id = ? ORDER BY position",
            arguments: [playlistID]
        )
        for (position, row) in rows.enumerated() {
            try db.execute(
                sql: "UPDATE playlist_items SET position = ? WHERE id = ?",
                arguments: [position, row["id"] as Int64]
            )
        }
    }
}
