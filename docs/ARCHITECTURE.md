# Architecture

Inkcrate is a single-process native macOS app. It indexes a music folder into
SQLite and plays files in place. There is no server, no background agent, and no
network boundary.

## Modules

```
┌──────────────────────────────────────────────────────────────┐
│ InkcrateApp                                                  │
│   WindowGroup · MenuBarExtra · commands · AppDelegate        │
└───────────────────────────┬──────────────────────────────────┘
                            │
┌───────────────────────────▼──────────────────────────────────┐
│ InkcrateUI                                                   │
│   RootView · Sidebar · Shelf · Albums · Artists · Playlists  │
│   Folders · Settings · CommandPalette · NowPlaying · Mini    │
│   AppModel (MainActor coordinator) · InkcrateTheme           │
└───────────────┬────────────────────────────┬─────────────────┘
                │                            │
┌───────────────▼──────────────┐  ┌──────────▼─────────────────┐
│ InkcrateLibrary              │  │ InkcratePlayback           │
│   LibraryDatabase (GRDB)     │  │   PlaybackQueue            │
│   Schema v1 + FTS5           │  │   PlaybackEngine protocol  │
│   LibraryScanner (actor)     │  │   PlayerModel (MainActor)  │
│   MetadataReader (AVF)       │  │   SFBAudioPlayerEngine     │
│   ArtworkStore (actor)       │  └──────────┬─────────────────┘
│   FileWalker · FolderAccess  │             │
└───────────────┬──────────────┘             │ SFBAudioEngine
                │                            │
┌───────────────▼────────────────────────────▼─────────────────┐
│ InkcrateCore                                                 │
│   PathSafety · M3U8 · FTSQuery · SortKey · Format · ASCIIArt  │
│   PlaybackKeys · AudioFormat · Limits · InkcrateError         │
└──────────────────────────────────────────────────────────────┘
```

Dependency direction is strictly downward. `InkcrateCore` imports nothing but
Foundation. `InkcrateLibrary` and `InkcratePlayback` do not import SwiftUI.
`InkcrateUI` never talks to GRDB or SFBAudioEngine directly.

## Source of truth

SQLite is authoritative. The UI loads summaries and track lists page by page; it
never keeps the whole library as one in-memory document. This is the main
correctness lesson from Inkdeck, where every mutation rewrote a JSON file.

Tables (schema v1):

- `folders` — one row: id, path, security-scoped bookmark, last scan time.
- `artists` — deduplicated names, album-artist names, sort keys.
- `albums` — title, artist, album artist, year, artwork hash, track/disc counts,
  total duration, sort keys. Rebuilt from tracks after a scan.
- `tracks` — one row per file: relative path, tags, format, technical fields,
  mtime, size, artwork hash, availability, play count, last played.
- `playlists`, `playlist_items` — ordered items; cascade with tracks.
- `scan_runs` — history and reports.
- `settings` — small key/value blob for preferences and migration state.
- `track_search` — FTS5 virtual table with insert/update/delete triggers.

Relative paths are the file identity. The absolute root is stored separately, so
moving the library or reconnecting an external drive does not require rewriting
every track row.

## Scan flow

1. `AppModel` resolves the folder bookmark and calls `LibraryScanner.scan`.
2. `FileWalker` enumerates the root with a depth cap. It follows symlinks only
   when the resolved target stays inside the root, and detects directory cycles
   by canonical path.
3. For each audio file, `MetadataReader` reads tags, duration, bitrate, sample
   rate, and embedded artwork through AVFoundation. Missing tags are inferred
   from `Artist/Album/01 - Title.ext` path conventions.
4. Artwork is normalised to a bounded thumbnail, hashed, and written to the
   artwork store. Track rows keep only the hash.
5. Tracks are upserted in batches. `refreshAlbumStats` rebuilds album counts,
   disc counts, and total duration onto the album row, so opening the shelf does
   not sum every track.
6. `reconcile` marks rows not seen in this scan as unavailable rather than
   deleting them. Playlist references survive unplugged drives.
7. A `ScanReport` returns added, updated, skipped, missing, failed, duration, and
   sample error messages.

The scanner is a Swift `actor`. It checks `Task.isCancelled` between files and
batches, so cancel is responsive and never leaves a half-written transaction.

`FolderWatcher` wraps one FSEvents stream rooted at the selected folder. The
stream uses a one-second latency, so a burst of file copies becomes one change
event. `AppModel` starts a scan when the watcher fires; changes that arrive
during a scan set a single pending flag and produce one follow-up scan. The
watcher is stopped before the app shuts down the player and folder bookmark.

## Playback flow

`PlaybackQueue` is a pure value type. It owns the item array, current index,
shuffle order, and repeat mode, and exposes `advance`, `goBack`, `peek`, and
`insertNext`. Every rule is unit-tested without audio.

`PlayerModel` is the UI-facing `@MainActor` object. It owns the queue, publishes
position/duration/isPlaying, and schedules the next track by calling
`PlaybackEngine.enqueue` for gapless transitions.

`PlaybackEngine` is the audio boundary:

```swift
@MainActor protocol PlaybackEngine: AnyObject {
    var onEvent: (@MainActor (PlaybackEvent) -> Void)? { get set }
    func play(url: URL) throws
    func enqueue(url: URL) throws
    func resume() throws
    func pause()
    func stop()
    func seek(to seconds: TimeInterval)
    var isPlaying: Bool { get }
    var currentTime: TimeInterval? { get }
    var duration: TimeInterval? { get }
    var volume: Float { get set }
}
```

`SFBAudioPlayerEngine` adapts `AudioPlayer`, translating delegate callbacks
(`nowPlayingChanged`, `decodingComplete`, `playbackStateChanged`, errors) back
onto the main actor. A future bit-perfect or alternative engine can replace the
adapter without touching the queue or UI.

## Threading rules

- `AppModel`, views, and `PlayerModel` are `@MainActor`.
- `LibraryDatabase` exposes async `read`/`write` helpers that hop to GRDB queues.
- `LibraryScanner` and `ArtworkStore` are actors.
- File-system enumeration and metadata reads never run on the main actor.
- No detached tasks outlive their owner: scans and searches are cancellable
  `Task` handles stored by `AppModel` and cancelled on shutdown or replacement.

## Security invariants

These are enforced in code, not by App Sandbox:

1. A track path is always a relative path. Absolute paths and `..` components are
   rejected by `PathSafety.validate`.
2. Resolution canonicalises the candidate and verifies it is still inside the
   canonical root. Symlinks outside the root are invisible to the scanner.
3. Scan depth, file size, artwork input size, artwork pixel dimensions, FTS token
   count, and result count are capped.
4. Artwork hashes must be lowercase/uppercase hex of the expected length before
   they are used as filenames.
5. FTS input is split into tokens, each quoted and prefix-marked. Operators and
   special characters cannot escape the quoted token.
6. The library directory is created `0700`, the database and artwork files
   `0600`.
7. No networking APIs are linked or called. CI greps for them.

See [SECURITY.md](SECURITY.md) for the full threat model.

## UI composition

- `RootView` owns the sidebar/content/now-playing split, keyboard monitor, modal
  palette overlay, settings sheet, and the mini-player controller.
- `AppModel` is the only object views mutate. Views send intentions
  (`play(album:)`, `openPalette()`, `chooseFolder()`); they do not run queries.
- Themes are resolved once per body into an `InkcrateTheme` value and injected
  through the environment. Views never hard-code a colour.
- `CommandPaletteView` reuses an `NSTextField` wrapper so arrow keys, Return, and
  Escape behave like a native field.
- `MiniPlayerPanelController` owns an `NSPanel` at `.floating` level. It is
  independent of the main window and works across Spaces.
- `MenuBarExtra` hosts a compact player and can reopen the main window.
- `MediaSession` mirrors the current track into `MPNowPlayingInfoCenter` and
  routes hardware media keys through `MPRemoteCommandCenter` to `PlayerModel`.

## Error handling

Typed `InkcrateError` cases cover invalid paths, unreadable folders, invalid
images, and database failures. The scanner records per-file failures and keeps
going; one corrupt file never aborts a scan. UI errors surface through a single
alert bound to `AppModel.errorMessage`. There are no force unwraps, forced
casts, or `fatalError` calls in shipping code.

## Non-goals enforced by architecture

- No import pipeline that copies files.
- No tag editor or file rewriter.
- No server, remote library, or sync.
- No analytics, crash reporting, or update checker.
- No plugin system or scripting bridge in v1.
