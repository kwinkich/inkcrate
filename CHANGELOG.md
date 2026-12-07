# Changelog

All notable changes to Inkcrate are recorded here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project uses
[Semantic Versioning](https://semver.org/).

## [Unreleased]

## [1.0.0] — 2026-12-07

### Fixed

- The now-playing bar follows the player immediately. It previously updated
  only when some other screen state changed, so a new track appeared late and
  the progress bar froze.
- Opening a file no longer blocks the window. The track title is shown before
  the decoder returns.
- The progress bar is driven by the audio clock at 30 fps instead of a 250 ms
  timer, and that clock no longer rebuilds the rest of the window.
- Seeking, keyboard seek, and "previous track" use the live playhead. They
  used to act on a position that never moved.
- Shuffle no longer restarts the current track from the beginning.
- A gapless advance picks the enqueued queue item, not the first item that
  shares the same file.
- Search and recently played continue the album instead of playing one track
  and stopping.
- Playlist playback and session restore keep the album cover.
- The volume slider follows the pointer while dragging. It used to stay put
  and jump when the gesture ended, because every tick rebuilt the window.
- Playing a track with cover art no longer crashes. Control Center was asking
  for the image off the main thread, and the artwork callback was isolated to it.

### Added

- Initial SwiftPM workspace with `InkcrateCore`, `InkcrateLibrary`,
  `InkcratePlayback`, `InkcrateUI`, and `InkcrateApp`.
- SQLite library through GRDB, with FTS5 search triggers, album statistics,
  playlist tables, and scan history.
- Cancellable folder scanner with in-place indexing, metadata fallback from
  paths, artwork hashing, missing-file reconciliation, batching, and progress
  reporting.
- FSEvents folder watching with a one-second debounce; new and removed files
  appear without a manual rescan.
- Folder covers (`cover.jpg`, `folder.jpg`, and png/jpeg variants).
- Play count increments only after half the track has played.
- Session restore of the last track, position, repeat, and shuffle.
- Drag a folder onto the window to choose the library.
- Playlist delete confirmation and a Recently played list.
- Command palette matches albums and playlists as well as tracks.
- Duplicate tracks are marked in the album list and never deleted.
- Relaunch restores the last album queue, paused at the previous track.
- Menu-bar player shows playing, paused, or scanning, and can resume.
- Removing a playlist track deletes by track id, not by row id.
- Must-play formats are decoded and played in tests, including raw AAC and `.alac`.
- Gapless enqueue is checked: the next WAV starts without the player stopping.
- Shelf reads stored album duration instead of summing every track on each open.
- Sort-artist and sort-album tags override shelf order; articles are still ignored.
- Multi-disc albums show disc headings.
- Reduce Motion is treated as quiet mode.
- Homebrew cask template in `packaging/inkcrate.rb` (checksum filled at release).
- Playback queue with repeat, shuffle, play-next, and gapless enqueue support.
- SFBAudioEngine adapter behind a `PlaybackEngine` protocol.
- System media keys and Control Center metadata through `MPRemoteCommandCenter`.
- Inkdeck-style UI shell: sidebar, shelf grid, album detail, artists,
  playlists, folders, settings, paper/ink/system themes, quiet mode, command
  palette, now-playing bar, floating mini player, and menu-bar player.
- M3U8 playlist export with relative paths and traversal rejection.
- Path containment, symlink, size, depth, artwork, and FTS hardening.
- Test suite covering core safety, M3U8, FTS, sorting, ASCII art, queue logic,
  scanner reconciliation, a 5,000-track batch scan, artwork storage, library
  queries, folder watching, and real WAV metadata.
- Build, test, security-check, icon, and DMG scripts.
- CI, Dependabot, issue forms, and pull-request template.

### Known limitations

- The release binary is ad-hoc signed and not notarized; macOS asks once
  before opening it.
- OGG/Opus support is planned for 1.1.
- One music folder, no NAS/SMB/DLNA, no library imports.
- No automated UI tests; the UI matrix is manual.

[Unreleased]: https://github.com/kwinkich/inkcrate/compare/v1.0.0...HEAD
[1.0.0]: https://github.com/kwinkich/inkcrate/releases/tag/v1.0.0
