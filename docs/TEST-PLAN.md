# Test plan

## Goals

- Prevent data loss or library corruption.
- Keep path handling safe when files, symlinks, and drives misbehave.
- Keep the app responsive on a 100,000-track library.
- Verify every shipping format and gapless transitions.
- Catch UI regressions in the Inkdeck-style shell.

## Current automated coverage

`bash scripts/test.sh` runs the Swift Testing suites below, including parameterized format playback:

| Suite | Covers |
| --- | --- |
| `CoreSafetyTests` | traversal, absolute paths, path round-trip, symlink escape |
| `M3U8Tests` | `#EXTM3U`/`#EXTINF` output, relative paths, newline and traversal rejection |
| `FTSQueryTests` | token quoting, operator neutralising, empty input, token cap |
| `SortAndFormatTests` | article stripping, diacritics, duration/track/year formatting |
| `ASCIIArtTests` | determinism, bounds, initials |
| `PlaybackKeyTests` | physical key codes, text-editing suppression, command shortcuts |
| `InferredTagsTests` | artist/album/track inference from paths |
| `FileWalkerTests` | audio filtering, hidden files, inside/outside symlinks, cycles |
| `ArtworkStoreTests` | hash storage, invalid image rejection, traversal in hash |
| `LibraryDatabaseTests` | upsert, FTS search, reconciliation, playlist ordering |
| `RealAudioTests` | real WAV duration, sample rate, channels, scanner indexing |
| `FolderCoverTests` | sibling `cover.jpg` becomes the album art hash |
| `ScannerTests` | full scan, rescan skip, missing-file reconciliation, 5,000-track E1 gate (shelf < 50 ms, search < 50 ms) |
| `FolderWatcherTests` | FSEvents start, change delivery, idempotent stop |
| `QueueTests` | advance, repeat, shuffle, go-back, play-next, peek |
| `FormatPlaybackTests` | must-format decode and playback, gapless enqueue without a stop |
| `ScenarioTests` | S1 shelf, S3 playlist reorder/export, S4 title search |

## Manual test matrix

Run on macOS 14, 15, and the current release. Use a disposable library with
mixed formats.

### First run

- [ ] Fresh container: launch shows the empty shelf and the choose-folder CTA.
- [ ] Choose a folder: scan starts, progress is visible, UI stays responsive.
- [ ] Cancel mid-scan: no crash, partial library is consistent, rescan completes.
- [ ] Relaunch: folder and library are restored without re-choosing.
- [ ] Choose `/` or a folder outside the home directory: rejected or handled with
      a clear message.

### Scanner

- [ ] Add, modify, rename, and delete files; the watcher updates the library
      within five seconds without a manual rescan.
- [ ] Unplug an external drive: tracks become unavailable, playlists survive.
- [ ] Reconnect the drive: tracks become available again.
- [ ] Symlink to an outside folder: not indexed.
- [ ] Symlink loop: scan terminates.
- [ ] 5,000-track library: scan completes without main-thread stalls.
- [ ] 100,000-track library: search and album open stay under budget.
- [ ] Corrupt file in the folder: scan continues and reports the failure.

### Playback

- [ ] MP3, M4A/AAC, ALAC, FLAC, WAV, AIFF all play.
- [ ] Gapless album transitions without a click or gap.
- [ ] Next/previous at the start and end of the queue.
- [ ] Seek while paused and while playing.
- [ ] Volume and mute.
- [ ] Shuffle keeps the current track and covers all items.
- [ ] Repeat off/all/one.
- [ ] Deleting the current file mid-playback: error is shown, app does not crash.

### Playlists

- [ ] Create, rename, reorder, remove, delete.
- [ ] Add an album and a single track.
- [ ] Missing tracks are skipped on play and shown as unavailable.
- [ ] Export M3U8: paths are relative, UTF-8, opens in another player.
- [ ] Export a playlist named with `/`, `:`, newline-like characters: safe file
      name, no path escape.

### UI and keyboard

- [ ] Paper, Ink, and System themes on both system appearances.
- [ ] Quiet mode removes hover animation.
- [ ] `⌘K` palette: arrows, Return, Escape, click.
- [ ] Shortcuts work with a Russian keyboard layout.
- [ ] Space in a text field types a space instead of toggling playback.
- [ ] Mini player pins above other apps, moves across Spaces, closes and reopens.
- [ ] Menu-bar player reflects play/pause and can reopen the main window.
- [ ] Hardware media keys and Control Center reflect and control playback.

### Accessibility

- [ ] VoiceOver reads album tiles, transport buttons, and the seek bar.
- [ ] Keyboard focus reaches every control.
- [ ] Contrast is acceptable in both themes (target WCAG AA for body text).

## Performance budgets

| Scenario | Budget |
| --- | --- |
| Cold launch | ≤ 2 s |
| Warm launch | ≤ 1 s |
| Index 10,000 files on SSD | ≤ 60 s |
| Search on 100k tracks | ≤ 50 ms |
| Idle RAM on 100k tracks | ≤ 200 MB |
| Main-thread block | ≤ 100 ms |
| App bundle | ≤ 30 MB |

Measure with Instruments (Time Profiler, Allocations) and `os_signpost`. Record
numbers in the release notes.

## Release gates

A tag is blocked if any of these fail:

1. `bash scripts/test.sh` passes.
2. `bash scripts/check-security.sh` passes.
3. `bash scripts/build-app.sh` produces a Universal 2 bundle and
   `codesign --verify --strict` passes.
4. The manual first-run, scan, playback, playlist, and keyboard sections pass.
5. No open P0 issue.

## Known gaps

- No automated UI tests yet; the UI matrix is manual.
- No fuzzing harness for M3U8 or FTS input yet.
