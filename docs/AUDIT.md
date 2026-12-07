# Inkcrate audit — 2026-12-07

Executive summary: the playback bugs are real and were in the UI binding, not in
the audio engine. The now-playing bar did not subscribe to `PlayerModel`, so the
playhead froze and a new track appeared only when some unrelated screen state
changed. Opening a file also blocked the main thread, so SwiftUI could not draw
until the decoder returned. Both are fixed in the working tree and in
`/Applications/Inkcrate.app`. The published GitHub release `v1.0.0` does not
include the fix.

No critical security defect turned up. The app still matches its own threat
model: no network client, parameterized SQL, sanitized FTS, path containment,
and owner-only library files. The accepted risks (unsandboxed, not notarized,
`disable-library-validation`) are unchanged.

Swift-specific guidance was not in the security-best-practices references.
Findings below are from the Inkcrate threat model and a read of the playback,
library, and UI code, plus a live check of the running app.

## Critical

None.

## High — playback, fixed in this working tree

### P1. The window did not observe the player

Impact: the progress bar froze while audio played, and the bottom bar kept the
previous track until something else republished `AppModel`.

`AppModel` owns `player`, but views read `model.player.position` through
`@EnvironmentObject` of `AppModel` only. SwiftUI does not subscribe to a nested
`ObservableObject`. Confirmed live: Pause was showing and the clock stayed at
`0:06` for more than six seconds.

Fixed by subscribing playback views to `PlayerModel` directly, and by forwarding
only transport changes (play, pause, seek, track change) to `AppModel` for the
menu-bar icon. The playhead is no longer published on a timer, so the shelf is
not rebuilt to move the bar.

### P2. Starting a track blocked the main thread

Impact: the click returned only after `AudioPlayer.play` had opened the file,
so the title and the bar appeared late even after P1.

`PlayerModel.startCurrent` now publishes the track and returns, then opens the
file on the next turn. A generation counter drops the result if the listener
has already skipped. `AppModel.play` shows the clicked track before it resolves
the rest of the album off the main actor.

### P3. The bar stepped, and seeks used a stale clock

The old ticker wrote `position` every 250 ms, and several controls read that
stored value instead of the engine. Keyboard seek and Previous could act on
`0:00` while audio was minutes in. Control Center was not told about seeks.

The bar and elapsed time now read `livePosition` from a 30 fps `TimelineView`.
Seek, Previous, play-count, and session restore use the same clock.
`MediaSession` updates elapsed time when a seek is published.

## Medium — playback, fixed in this working tree

### P4. Shuffle restarted the current track at 0:00

`setShuffled` stopped the engine and called `startCurrent()`, which always
sought to zero. It now keeps the playhead and does not start audio if the
player was paused.

### P5. Gapless advance could select the wrong copy of a file

`nowPlayingChanged` picked `firstIndex` of the URL. A playlist that contains
the same file twice would jump to the first copy. The player now consumes the
queue id it actually enqueued.

### P6. Search and Recently played stopped after one track

`play(hit:)` queued a single item. It now starts that album at the chosen track.

### P7. Playlist playback and session restore dropped the cover

Queue items were built with `artHash: nil`. Track queries now include
`albums.art_hash`, and the player uses it.

## Low — still open

### L1. Rapid skip while a file is opening can blip the skipped file

`engine.play` cannot be cancelled once it has entered the audio engine. The
generation check pauses it when it returns, then starts the track the listener
actually wanted. A short wrong sound is possible; the UI does not stay on the
wrong track.

### L2. The album list does not mark the playing row

The bar is correct. The track list does not highlight the current row. Not a
playback failure.

### L3. A symlink is indexed at its target, not under the link name

`FileWalker` refuses a link that leaves the folder. A link whose target is
already inside the folder is not added a second time under the link's name.
Fail-closed. No path escape found.

### L4. No UI test drives the progress bar

`PlaybackStartTests` locks the "publish before the engine opens the file"
rule. The moving bar was checked live: after a single click, the clock went
`0:01 → 0:04` and the Pause button stayed visible. A double click now pauses,
because play state updates immediately; the old build often ignored the second
click.

### L5. `v1.0.0` on GitHub is the broken build

The fix is local. It is not tagged. `/Applications/Inkcrate.app` was replaced
with the fixed binary so the running app matches the source.

## Security

### S1. Unsandboxed and not notarized — accepted, not a new defect

Impact: the app runs with the user's privileges and macOS warns once on a
downloaded build.

This is the project constraint (no Apple Developer account). Path checks are
the boundary. Do not "fix" this by adding a sandbox entitlement the binary
cannot satisfy.

### S2. `disable-library-validation` — accepted residual

`scripts/Inkcrate.entitlements` disables library validation so ad-hoc signing
can load the codec frameworks. An attacker who can already write into the app
bundle can load a library. That attacker can also replace the executable.
Documented in `docs/SECURITY.md`.

### S3. Symlink TOCTOU — accepted residual

A link can be retargeted between the containment check and the open. The app
is read-only toward the library and single-user. Documented. No write primitive
was found that would turn this into file modification outside the folder.

### S4. No network client in the app

No `URLSession`, `Process`, or shell execution in `Sources/`. SQL is
parameterized. FTS tokens are quoted. Relative paths reject `..`, absolute
paths, NUL, and backslashes. The database and artwork cache are created `0700`
/`0600`. Artwork is size-capped before decode.

Settings contains two `Link` buttons (`Sources/InkcrateUI/SettingsView.swift`
around the About group). They open the system browser only when clicked. They
are not telemetry and do not run at launch. The on-screen line "Network: none"
is still accurate for the app itself.

## What was not re-tested

- macOS 14 / 15 and Intel. This machine is the current macOS, arm64.
- A clean install from the DMG. The DMG on GitHub is still `1.0.0` without
  these fixes.
- Gapless across a real album boundary in the UI. The queue-id matching is
  unit-level; the engine enqueue path was not re-recorded.
