import AppKit
import Combine
import Foundation
import InkcrateCore
import InkcrateLibrary
import InkcratePlayback
import SwiftUI
import UniformTypeIdentifiers

public enum PaletteItem: Identifiable, Equatable, Sendable {
    case track(SearchHit)
    case album(AlbumSummary)
    case playlist(PlaylistSummary)

    public var id: String {
        switch self {
        case .track(let hit): "track-\(hit.id)"
        case .album(let album): "album-\(album.id)"
        case .playlist(let playlist): "playlist-\(playlist.id)"
        }
    }
}

public struct ArtistGroup: Identifiable, Sendable {
    public let id: String
    public let artist: String
    public let albums: [AlbumSummary]

    public init(artist: String, albums: [AlbumSummary]) {
        self.id = artist
        self.artist = artist
        self.albums = albums
    }
}

/// Application coordinator. It owns the database, the scanner, folder access
/// and the player; views only read observable state and send intentions.
@MainActor
public final class AppModel: ObservableObject {
    public enum Section: String, CaseIterable, Identifiable {
        case shelf
        case artists
        case albums
        case playlists
        case folders

        public var id: String { rawValue }

        public var title: String {
            switch self {
            case .shelf: "Shelf"
            case .artists: "Artists"
            case .albums: "Albums"
            case .playlists: "Playlists"
            case .folders: "Folders"
            }
        }

        public var marker: String {
            switch self {
            case .shelf: "▦"
            case .artists: "◍"
            case .albums: "▤"
            case .playlists: "≡"
            case .folders: "▱"
            }
        }
    }

    public static let folderID = "root"

    @Published public private(set) var albums: [AlbumSummary] = []
    @Published public private(set) var albumTracks: [TrackSummary] = []
    @Published public private(set) var playlists: [PlaylistSummary] = []
    @Published public private(set) var playlistTracks: [TrackSummary] = []
    @Published public var section: Section = .shelf
    @Published public var selectedAlbum: AlbumSummary?
    @Published public var selectedPlaylist: PlaylistSummary?
    @Published public private(set) var rootPath: String?
    @Published public private(set) var isBootstrapped = false
    @Published public private(set) var isScanning = false
    @Published public private(set) var progress: ScanProgress?
    @Published public private(set) var status: String?
    @Published public var errorMessage: String?
    @Published public var showPalette = false
    @Published public var showSettings = false
    @Published public var showNowPlaying = false
    @Published public var paletteQuery = "" {
        didSet { scheduleSearch() }
    }
    @Published public private(set) var paletteHits: [SearchHit] = []
    @Published public private(set) var paletteItems: [PaletteItem] = []
    @Published public private(set) var recentTracks: [SearchHit] = []
    @Published public var paletteIndex = 0
    @Published public var themeName: ThemeName = .system {
        didSet { UserDefaults.standard.set(themeName.rawValue, forKey: ThemeName.storageKey) }
    }
    @Published public var quietMode: Bool = false {
        didSet { UserDefaults.standard.set(quietMode, forKey: "appearance.quiet") }
    }

    public let player = PlayerModel()

    private var database: LibraryDatabase?
    private var artworkStore: ArtworkStore?
    private var scanner: LibraryScanner?
    private var folder: FolderRef?
    private var rootURL: URL?
    private var securedURL: URL?
    private var canAccessSecurityScope = false
    private var scanTask: Task<Void, Never>?
    private var searchTask: Task<Void, Never>?
    private var mediaSession: MediaSession?
    private var folderWatcher: FolderWatcher?
    private var pendingWatchScan = false
    private var scanRequested = false
    private var isShutDown = false
    private var countedPlays: Set<Int64> = []
    private var didRestoreSession = false
    private var playbackCancellables: Set<AnyCancellable> = []

    public init() {
        let defaults = UserDefaults.standard
        if let raw = defaults.string(forKey: ThemeName.storageKey),
           let theme = ThemeName(rawValue: raw) {
            themeName = theme
        }
        quietMode = defaults.bool(forKey: "appearance.quiet")
        if defaults.object(forKey: "playback.volume") != nil {
            player.volume = defaults.double(forKey: "playback.volume")
        }
        player.volume = min(max(player.volume, 0), 1)
        mediaSession = MediaSession(player: player) { [weak self] hash in
            guard let self else { return nil }
            return await self.artworkData(hash)
        }
        if let raw = defaults.string(forKey: "playback.repeat"),
           let mode = RepeatMode(rawValue: raw) {
            player.setRepeatMode(mode)
        }
        player.setShuffled(defaults.bool(forKey: "playback.shuffle"))
        // Playback views observe the player directly for the moving playhead.
        // Everything else (menu-bar icon, current-track title) only needs the
        // infrequent transport changes, so those are forwarded here. Forwarding
        // a per-frame position would rebuild the shelf continuously.
        player.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &playbackCancellables)
        Task { await bootstrap() }
        Task { await watchPlayback() }
    }

    // MARK: - Bootstrapping

    private func bootstrap() async {
        do {
            let db = try await Task.detached(priority: .userInitiated) {
                try LibraryDatabase(path: LibraryDatabase.defaultURL())
            }.value
            let art = try await Task.detached(priority: .userInitiated) {
                try ArtworkStore(directory: ArtworkStore.defaultDirectory())
            }.value
            database = db
            artworkStore = art
            scanner = LibraryScanner(database: db, artwork: art)
            isBootstrapped = true

            if let existing = try await db.folders().first {
                await adopt(folder: existing, rescanIfEmpty: true)
            }
            await restoreSessionIfNeeded()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Folder

    public func chooseFolder() {
        guard isBootstrapped else { return }
        let panel = NSOpenPanel()
        panel.title = "Choose your music folder"
        panel.message = "Inkcrate reads this folder in place. Nothing is copied or uploaded."
        panel.prompt = "Choose"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        panel.resolvesAliases = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task { await adoptNew(url) }
    }

    private func adoptNew(_ rawURL: URL) async {
        let url = PathSafety.canonical(rawURL)
        guard url.path != "/" else {
            errorMessage = "Choose a folder inside your home directory or on an external drive, not the whole disk."
            return
        }
        do {
            guard FileManager.default.isReadableFile(atPath: url.path),
                  (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else {
                throw InkcrateError.unreadableFolder
            }
            _ = try FileManager.default.contentsOfDirectory(atPath: url.path)
            let bookmark = try? FolderAccess.makeBookmark(for: url)
            if let old = securedURL { stopAccess(old) }
            let ref = FolderRef(id: Self.folderID, path: url.path, bookmark: bookmark)
            if folder?.path != url.path, let database {
                try? await database.clearFolder(id: Self.folderID)
            }
            if let database {
                try await database.saveFolder(ref)
            }
            folder = ref
            rootURL = url
            rootPath = url.path
            securedURL = url
            canAccessSecurityScope = FolderAccess.startAccessing(url)
            startWatching(url)
            await refresh()
            await performScan()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func adopt(folder: FolderRef, rescanIfEmpty: Bool) async {
        var url: URL?
        var stale = false
        if let data = folder.bookmark, let resolved = try? FolderAccess.resolve(data) {
            url = resolved.url
            stale = resolved.stale
        }
        if url == nil { url = URL(fileURLWithPath: folder.path) }
        guard let url else { return }

        let canonical = PathSafety.canonical(url)
        guard FileManager.default.isReadableFile(atPath: canonical.path),
              (try? canonical.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else {
            rootPath = folder.path
            status = "Folder unavailable — reconnect the drive or choose it again."
            return
        }

        rootURL = canonical
        rootPath = canonical.path
        self.folder = folder
        securedURL = canonical
        canAccessSecurityScope = FolderAccess.startAccessing(canonical)
        startWatching(canonical)

        if stale, let bookmark = try? FolderAccess.makeBookmark(for: canonical) {
            let updated = FolderRef(id: folder.id, path: canonical.path, bookmark: bookmark)
            if let database {
                try? await database.saveFolder(updated)
            }
            self.folder = updated
        }

        await refresh()
        if rescanIfEmpty, albums.isEmpty, !isScanning {
            await performScan()
        }
    }

    private func stopAccess(_ url: URL) {
        if canAccessSecurityScope {
            FolderAccess.stopAccessing(url)
        }
        canAccessSecurityScope = false
    }

    // MARK: - Scanning

    /// Starts FSEvents observation for the selected root. One watcher exists at
    /// a time; choosing another folder replaces it.
    private func startWatching(_ root: URL) {
        folderWatcher?.stop()
        let watcher = FolderWatcher(root: root) { [weak self] in
            Task { @MainActor in
                self?.folderDidChange()
            }
        }
        watcher.start()
        folderWatcher = watcher
    }

    private func folderDidChange() {
        guard !isShutDown, rootURL != nil else { return }
        if isScanning {
            // Coalesce changes that arrive while a scan is running into one
            // follow-up scan instead of racing the scanner.
            pendingWatchScan = true
        } else {
            startScan()
        }
    }

    public func startScan() {
        guard !isShutDown, !isScanning, !scanRequested else { return }
        scanRequested = true
        scanTask = Task { [weak self] in
            await self?.performScan()
        }
    }

    public func cancelScan() {
        scanTask?.cancel()
    }

    private func performScan() async {
        guard let scanner, let folder, let rootURL else {
            scanRequested = false
            errorMessage = "Choose a music folder first."
            return
        }
        isScanning = true
        progress = nil
        status = nil
        defer {
            scanRequested = false
            isScanning = false
            if pendingWatchScan {
                pendingWatchScan = false
                startScan()
            }
        }

        var runID: Int64?
        if let database {
            runID = try? await database.beginScan(folderID: folder.id)
        }

        do {
            let report = try await scanner.scan(root: rootURL, folderID: folder.id) { [weak self] update in
                Task { @MainActor in
                    self?.progress = update
                }
            }
            if let database, let runID {
                try? await database.finishScan(id: runID, report: report)
                try? await database.touchFolder(id: folder.id, at: Date())
            }
            await refresh()

            if report.cancelled {
                status = "Scan cancelled · \(report.indexed) tracks indexed"
            } else if albums.isEmpty {
                status = "No supported audio files found in this folder."
            } else {
                var parts = ["\(report.indexed) indexed"]
                if report.skipped > 0 { parts.append("\(report.skipped) unchanged or skipped") }
                if report.missing > 0 { parts.append("\(report.missing) missing") }
                if report.failed > 0 { parts.append("\(report.failed) unreadable") }
                parts.append(String(format: "%.1f s", report.duration))
                status = parts.joined(separator: " · ")
            }
            if let first = report.samples.first, report.failed > 0 {
                status = (status ?? "") + " · first problem: \(first)"
            }
        } catch {
            errorMessage = error.localizedDescription
            await refresh()
        }
    }

    private func refresh() async {
        guard let database else { return }
        do {
            albums = try await database.albums()
            playlists = try await database.playlists()
            recentTracks = (try? await database.recentTracks(limit: 20)) ?? []
            if let selectedAlbum, let updated = albums.first(where: { $0.id == selectedAlbum.id }) {
                self.selectedAlbum = updated
                albumTracks = try await database.albumTracks(albumID: updated.id)
            } else if selectedAlbum != nil {
                self.selectedAlbum = nil
                albumTracks = []
            }
            if let selectedPlaylist, let updated = playlists.first(where: { $0.id == selectedPlaylist.id }) {
                self.selectedPlaylist = updated
                playlistTracks = try await database.playlistTracks(playlistID: updated.id)
            } else if selectedPlaylist != nil {
                self.selectedPlaylist = nil
                playlistTracks = []
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Navigation

    public func select(_ section: Section) {
        self.section = section
        selectedAlbum = nil
        selectedPlaylist = nil
    }

    public func open(_ album: AlbumSummary) {
        selectedAlbum = album
        section = .albums
        Task {
            guard let database else { return }
            albumTracks = (try? await database.albumTracks(albumID: album.id)) ?? []
        }
    }

    public func closeAlbum() {
        selectedAlbum = nil
        albumTracks = []
    }

    public func open(_ playlist: PlaylistSummary) {
        selectedPlaylist = playlist
        Task {
            guard let database else { return }
            playlistTracks = (try? await database.playlistTracks(playlistID: playlist.id)) ?? []
        }
    }

    public var artistGroups: [ArtistGroup] {
        Dictionary(grouping: albums, by: \.artist)
            .map { artist, records in
                ArtistGroup(
                    artist: artist,
                    albums: records.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
                )
            }
            .sorted { $0.artist.localizedStandardCompare($1.artist) == .orderedAscending }
    }

    // MARK: - Playback

    public func play(album: AlbumSummary, startingAt index: Int = 0) {
        if selectedAlbum?.id == album.id, !albumTracks.isEmpty {
            play(tracks: albumTracks, artHash: album.artHash, startingAt: index)
            return
        }
        Task {
            guard let database else { return }
            let tracks = (try? await database.albumTracks(albumID: album.id)) ?? []
            play(tracks: tracks, artHash: album.artHash, startingAt: index)
        }
    }

    public func play(playlist: PlaylistSummary, startingAt index: Int = 0) {
        if selectedPlaylist?.id == playlist.id, !playlistTracks.isEmpty {
            play(tracks: playlistTracks, artHash: nil, startingAt: index)
            return
        }
        Task {
            guard let database else { return }
            let tracks = (try? await database.playlistTracks(playlistID: playlist.id)) ?? []
            play(tracks: tracks, artHash: nil, startingAt: index)
        }
    }

    public func play(hit: SearchHit) {
        Task {
            guard let database else { return }
            if let tracks = try? await database.albumTracks(albumID: hit.albumID),
               tracks.contains(where: { $0.id == hit.id }) {
                let index = tracks.firstIndex { $0.id == hit.id } ?? 0
                play(tracks: tracks, artHash: hit.artHash, startingAt: index)
                return
            }
            guard let rootURL, let track = try? await database.track(id: hit.id) else { return }
            guard let url = try? PathSafety.resolve(relativePath: track.relativePath, in: rootURL) else {
                errorMessage = "This file is outside the selected music folder."
                return
            }
            let item = QueueItem(
                trackID: track.id,
                url: url,
                title: track.title,
                artist: track.artist,
                album: track.album,
                durationMs: track.durationMs,
                artHash: track.artHash ?? hit.artHash
            )
            player.play(items: [item], startingAt: 0)
        }
    }

    private func play(tracks: [TrackSummary], artHash: String?, startingAt index: Int) {
        guard let rootURL else {
            errorMessage = "Choose a music folder first."
            return
        }
        let startOffset = tracks.indices.contains(index) ? index : 0
        guard let first = Self.queueItem(from: tracks[startOffset], artHash: artHash, root: rootURL) else {
            errorMessage = "None of these tracks are available on disk."
            return
        }
        // Show this track immediately. Checking every sibling path first made
        // the bar lag behind the click, especially on a long album.
        player.play(items: [first])
        let playedID = first.queueID
        let snapshot = tracks
        let hash = artHash
        let root = rootURL
        Task { @MainActor in
            let items = await Task.detached(priority: .userInitiated) {
                var built: [QueueItem] = []
                for (offset, track) in snapshot.enumerated() {
                    if offset == startOffset {
                        built.append(first)
                        continue
                    }
                    if let item = AppModel.queueItem(from: track, artHash: hash, root: root) {
                        built.append(item)
                    }
                }
                return built
            }.value
            player.replaceQueue(items: items, keeping: playedID)
        }
    }

    nonisolated private static func queueItem(from track: TrackSummary, artHash: String?, root: URL) -> QueueItem? {
        guard !track.unavailable,
              let url = try? PathSafety.resolve(relativePath: track.relativePath, in: root),
              FileManager.default.fileExists(atPath: url.path) else { return nil }
        return QueueItem(
            trackID: track.id,
            url: url,
            title: track.title,
            artist: track.artist,
            album: track.album,
            durationMs: track.durationMs,
            artHash: track.artHash ?? artHash
        )
    }

    // MARK: - Playlists

    public func createPlaylist(name: String) {
        guard let database else { return }
        Task {
            do {
                _ = try await database.createPlaylist(name: name)
                await refresh()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    public func deletePlaylist(_ playlist: PlaylistSummary) {
        guard let database else { return }
        Task {
            try? await database.deletePlaylist(id: playlist.id)
            if selectedPlaylist?.id == playlist.id {
                selectedPlaylist = nil
                playlistTracks = []
            }
            await refresh()
        }
    }

    public func addAlbum(_ album: AlbumSummary, to playlist: PlaylistSummary) {
        guard let database else { return }
        Task {
            guard let tracks = try? await database.albumTracks(albumID: album.id) else { return }
            try? await database.addTracks(tracks.filter { !$0.unavailable }.map(\.id), to: playlist.id)
            await refresh()
        }
    }

    public func addTrack(_ track: TrackSummary, to playlist: PlaylistSummary) {
        guard let database else { return }
        Task {
            try? await database.addTracks([track.id], to: playlist.id)
            await refresh()
        }
    }

    public func renamePlaylist(_ playlist: PlaylistSummary, to name: String) {
        guard let database else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        Task {
            do {
                try await database.renamePlaylist(id: playlist.id, name: trimmed)
                await refresh()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    public func removeTrack(_ track: TrackSummary, from playlist: PlaylistSummary) {
        guard let database else { return }
        Task {
            try? await database.removePlaylistItems(ids: [track.id], playlistID: playlist.id)
            await refresh()
        }
    }

    public func movePlaylistTrack(_ playlist: PlaylistSummary, from: Int, to: Int) {
        guard let database else { return }
        Task {
            try? await database.movePlaylistItem(playlistID: playlist.id, from: from, to: to)
            await refresh()
        }
    }

    /// Writes a UTF-8 M3U8 playlist next to wherever the user chooses. Paths are
    /// relative to the music root so the file stays portable and never leaks an
    /// absolute home directory path.
    public func exportPlaylist(_ playlist: PlaylistSummary) {
        guard rootURL != nil else {
            errorMessage = "Choose a music folder before exporting a playlist."
            return
        }
        Task {
            do {
                guard let database else { return }
                let tracks = try await database.playlistTracks(playlistID: playlist.id)
                let entries = tracks
                    .filter { !$0.unavailable }
                    .map { track in
                        M3U8Track(
                            relativePath: track.relativePath,
                            duration: track.duration,
                            title: track.title
                        )
                    }
                guard !entries.isEmpty else {
                    errorMessage = "This playlist has no available tracks to export."
                    return
                }
                let text = try M3U8.render(entries)

                let panel = NSSavePanel()
                panel.title = "Export playlist"
                panel.nameFieldStringValue = Self.safeFileName(playlist.name) + ".m3u8"
                panel.canCreateDirectories = true
                if let type = UTType(filenameExtension: "m3u8") {
                    panel.allowedContentTypes = [type]
                }
                guard panel.runModal() == .OK, let url = panel.url else { return }
                try Data(text.utf8).write(to: url, options: .atomic)
                status = "Exported \(entries.count) tracks to \(url.lastPathComponent)"
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private static func safeFileName(_ name: String) -> String {
        let invalid = CharacterSet(charactersIn: "/\\:*?\"<>|\u{0}")
        let cleaned = name
            .components(separatedBy: invalid)
            .joined(separator: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "Playlist" : String(cleaned.prefix(80))
    }

    // MARK: - Palette

    public func openPalette() {
        showPalette = true
        paletteQuery = ""
        paletteIndex = 0
        scheduleSearch(immediate: true)
    }

    public func closePalette() {
        showPalette = false
        paletteQuery = ""
        paletteHits = []
        paletteItems = []
        paletteIndex = 0
    }

    public func movePalette(by delta: Int) {
        guard !paletteItems.isEmpty else { return }
        paletteIndex = min(max(paletteIndex + delta, 0), paletteItems.count - 1)
    }

    public func submitPalette() {
        guard paletteItems.indices.contains(paletteIndex) else { return }
        let item = paletteItems[paletteIndex]
        closePalette()
        switch item {
        case .track(let hit):
            play(hit: hit)
        case .album(let album):
            open(album)
        case .playlist(let playlist):
            section = .playlists
            open(playlist)
        }
    }

    private func scheduleSearch(immediate: Bool = false) {
        searchTask?.cancel()
        let query = paletteQuery
        searchTask = Task { [weak self] in
            if !immediate {
                try? await Task.sleep(for: .milliseconds(180))
            }
            guard !Task.isCancelled, let self else { return }
            await self.runSearch(query)
        }
    }

    private func runSearch(_ query: String) async {
        guard let database else { return }
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            let recent = (try? await database.recentTracks(limit: 20)) ?? []
            paletteHits = recent
            paletteItems = recent.map(PaletteItem.track)
        } else {
            let tracks = (try? await database.searchTracks(trimmed)) ?? []
            paletteHits = tracks
            let needle = trimmed.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
            func matches(_ value: String) -> Bool {
                value.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
                    .contains(needle)
            }
            var items: [PaletteItem] = albums.filter { matches($0.title) || matches($0.artist) }
                .prefix(12)
                .map(PaletteItem.album)
            items.append(contentsOf: playlists.filter { matches($0.name) }.prefix(8).map(PaletteItem.playlist))
            items.append(contentsOf: tracks.map(PaletteItem.track))
            paletteItems = Array(items.prefix(Limits.maxSearchResults))
        }
        paletteIndex = 0
    }

    // MARK: - Artwork and keyboard

    public func artworkData(_ hash: String?) async -> Data? {
        guard let hash, let artworkStore else { return nil }
        return await artworkStore.data(for: hash)
    }

    public func apply(_ action: PlaybackAction) {
        switch action {
        case .playPause: player.togglePlayPause()
        case .nextTrack: player.next()
        case .previousTrack: player.previous()
        case .seekBackward(let seconds): player.seek(to: player.livePosition - Double(seconds))
        case .seekForward(let seconds): player.seek(to: player.livePosition + Double(seconds))
        case .volumeUp: player.volume = min(1, player.volume + 0.05)
        case .volumeDown: player.volume = max(0, player.volume - 0.05)
        case .toggleMute: player.volume = player.volume > 0 ? 0 : 0.8
        case .openPalette, .openSearch: openPalette()
        case .goLibrary:
            select(.shelf)
        case .goPlaylists:
            select(.playlists)
        case .toggleNowPlaying:
            showNowPlaying.toggle()
        case .toggleQuietMode:
            quietMode.toggle()
        case .openSettings:
            showSettings = true
        }
    }

    public func theme(for scheme: ColorScheme) -> InkcrateTheme {
        .tokens(for: themeName, scheme: scheme)
    }

    public func adoptDropped(_ rawURL: URL) {
        var url = rawURL
        var isDirectory: ObjCBool = false
        if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), !isDirectory.boolValue {
            url = url.deletingLastPathComponent()
        }
        Task { await adoptNew(url) }
    }

    private func watchPlayback() async {
        while !isShutDown {
            try? await Task.sleep(for: .seconds(1))
            guard !isShutDown else { return }
            notePlayProgress()
            persistSession()
        }
    }

    private func notePlayProgress() {
        guard let item = player.current, let database else { return }
        guard !countedPlays.contains(item.trackID) else { return }
        guard Format.countsAsPlay(position: player.livePosition, duration: item.duration) else { return }
        countedPlays.insert(item.trackID)
        Task { try? await database.recordPlay(trackID: item.trackID) }
    }

    private func persistSession() {
        let defaults = UserDefaults.standard
        defaults.set(player.repeatMode.rawValue, forKey: "playback.repeat")
        defaults.set(player.isShuffled, forKey: "playback.shuffle")
        defaults.set(player.volume, forKey: "playback.volume")
        if let current = player.current {
            defaults.set(current.trackID, forKey: "playback.trackID")
            defaults.set(player.livePosition, forKey: "playback.position")
        }
    }

    private func restoreSessionIfNeeded() async {
        guard !didRestoreSession, let database, let rootURL else { return }
        didRestoreSession = true
        let defaults = UserDefaults.standard
        let trackID = defaults.object(forKey: "playback.trackID") as? Int64
            ?? Int64(defaults.integer(forKey: "playback.trackID"))
        guard trackID > 0,
              let track = try? await database.track(id: trackID),
              !track.unavailable,
              let url = try? PathSafety.resolve(relativePath: track.relativePath, in: rootURL),
              FileManager.default.fileExists(atPath: url.path) else { return }
        let siblings = (try? await database.albumTracks(albumID: track.albumID)) ?? [track]
        let items = queueItems(from: siblings.isEmpty ? [track] : siblings, artHash: nil)
        let start = items.firstIndex { $0.trackID == track.id } ?? 0
        guard !items.isEmpty else { return }
        player.restorePaused(items, startingAt: start, at: defaults.double(forKey: "playback.position"))
    }

    private func queueItems(from tracks: [TrackSummary], artHash: String?) -> [QueueItem] {
        guard let rootURL else { return [] }
        return tracks.compactMap { Self.queueItem(from: $0, artHash: artHash, root: rootURL) }
    }

    public func shutdown() {
        isShutDown = true
        scanTask?.cancel()
        searchTask?.cancel()
        folderWatcher?.stop()
        player.shutdown()
        if let securedURL { stopAccess(securedURL) }
    }
}
