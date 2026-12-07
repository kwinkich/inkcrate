# Inkcrate

[![CI](https://github.com/kwinkich/inkcrate/actions/workflows/ci.yml/badge.svg)](https://github.com/kwinkich/inkcrate/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-black.svg)](LICENSE)

A local-first music player for macOS. Your files stay where they are; the
library is an index, not a copy. No account, no cloud, no telemetry, no
network access compiled into the app.

Inkcrate is built in the visual language of [Inkdeck](https://github.com/kwinkich/inkdeck):
monospaced labels, thin rules, bracketed controls, paper and ink themes, and
ASCII album plates when a release has no cover art.

> **Status: 1.0.0.** The first signed release. Ad-hoc signed and not notarized,
> so macOS asks once before opening it. See [Installing](#installing).

## Principles

- **Local only.** Audio is read in place from one folder you choose. Nothing is
  uploaded, copied, moved, renamed or deleted.
- **Free forever.** MIT licensed. No paid tier, no trial, no account.
- **Quiet by default.** No analytics, crash reporting, update checks, or remote
  fonts. The app has no networking entitlements or networking code.
- **Yours to inspect.** A small Swift codebase, a documented threat model, and a
  security check that runs in CI on every push.

## Features

- Native SwiftUI + AppKit app for macOS 14 or later, Universal 2 (Apple silicon
  and Intel).
- Indexes MP3, M4A/AAC, ALAC, FLAC, WAV, and AIFF; OGG/Opus is planned for 1.1.
- Gapless playback through [SFBAudioEngine](https://github.com/sbooth/SFBAudioEngine).
- System media keys and Control Center now-playing metadata.
- FSEvents folder watching: new and removed files appear without a manual rescan.
- Shelf, Albums, Artists, Playlists, and Folders sections.
- Search palette on `⌘K`.
- Playlists with create, rename, reorder, delete, and M3U8 export.
- Floating always-on-top mini player (360 × 480) and a menu-bar player.
- Paper, Ink, and System themes, plus a quiet mode that removes decorative
  motion.
- Deterministic ASCII album plates for releases without artwork.
- Missing-file reconciliation: deleted files are marked unavailable instead of
  disappearing from playlists.

## Requirements

- macOS 14 Sonoma or later.
- To build: Xcode 16 or newer, or Command Line Tools with Swift 6.

## Install

### Download

Download the Universal 2 disk image from the
[latest release](https://github.com/kwinkich/inkcrate/releases/latest), open it,
and drag Inkcrate to Applications. The build is ad-hoc signed and not
notarized, so macOS warns once:

1. Right-click the app and choose **Open**, then **Open** again.
2. Or clear the quarantine attribute:
   `xattr -dr com.apple.quarantine /Applications/Inkcrate.app`

### Homebrew

```sh
brew install --cask inkcrate
```

The cask is submitted to Homebrew after each tagged release. Until it is
merged, install the disk image above or build from source.

### Build from source

```sh
git clone https://github.com/kwinkich/inkcrate.git
cd inkcrate
bash scripts/build-app.sh
open dist/Inkcrate.app
```

The build script produces a Universal 2 app with ad-hoc signing and hardened
runtime. It is not notarized because Inkcrate has no paid Apple Developer
account, so the first-launch warning above applies to downloaded builds.

## Screenshots

![Shelf](docs/screenshots/shelf.png)

![Album](docs/screenshots/album.png)

![Search palette](docs/screenshots/palette.png)

![Playlist](docs/screenshots/playlist.png)

![Mini player](docs/screenshots/mini.png)

![Ink theme](docs/screenshots/ink.png)

A 30-second walkthrough is in `docs/screenshots/demo.mov`.

## Usage

1. Launch Inkcrate and choose the folder that contains your music.
2. Inkcrate indexes it in place. A large library is scanned in the background;
   you can keep using the app.
3. Click an album to open it, or press `⌘K` to search.
4. Pin the mini player from the now-playing bar if you want it above other
   windows.

### Keyboard

| Shortcut | Action |
| --- | --- |
| `Space` | Play / pause |
| `←` / `→` | Seek 5 seconds |
| `↑` / `↓` | Volume |
| `⌘K` | Search palette |
| `⌘←` / `⌘→` | Previous / next track |
| `⌘⇧N` | Toggle mini player |
| `⌘,` | Settings |
| `F` | Toggle quiet mode |

Shortcuts use physical key codes, so they work with non-English keyboard
layouts.

## Security

Inkcrate is intentionally unsandboxed because it is distributed without an
Apple Developer account and must read arbitrary music folders. The security
boundary is enforced in code instead:

- Every path read by the scanner is resolved inside the chosen root. `..`,
  absolute paths, and symlinks that escape the root are rejected.
- Scan depth, file size, artwork size, search terms, and result counts are
  capped.
- The SQLite database and artwork cache are created with owner-only permissions.
- FTS5 queries are built from quoted tokens; operators such as `NEAR`, `*`, and
  `OR` cannot be injected.
- No `URLSession`, `Network`, `WebKit`, or socket APIs are used.
- CI fails on `try!`, forced casts, `fatalError`, or networking imports in
  `Sources/`.

Read the full threat model in [docs/SECURITY.md](docs/SECURITY.md). To report a
vulnerability, follow [SECURITY.md](SECURITY.md).

## Architecture

```
InkcrateApp  →  InkcrateUI  →  InkcrateLibrary  →  InkcrateCore
                       ↘       InkcratePlayback  ↗
```

- **InkcrateCore** — pure, testable primitives: path containment, M3U8, FTS
  query sanitisation, sort keys, formatting, keyboard map, ASCII art.
- **InkcrateLibrary** — GRDB/SQLite schema, scanner actor, AVFoundation tag
  reader, artwork store, folder bookmarks.
- **InkcratePlayback** — queue logic and the `PlaybackEngine` boundary;
  SFBAudioEngine is one adapter behind it.
- **InkcrateUI** — SwiftUI views, `AppModel`, themes, search palette, mini
  player, menu-bar player.
- **InkcrateApp** — scene composition and the app delegate.

SQLite is the single source of truth. The UI never holds the library in memory
as one giant JSON document.

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for module boundaries and
[docs/THIRD-PARTY.md](docs/THIRD-PARTY.md) for dependency licences.

## Development

```sh
bash scripts/test.sh          # build and run the test suite
bash scripts/check-security.sh
bash scripts/build-app.sh     # release app bundle in dist/
```

Tests use Swift Testing. They create temporary fixtures at runtime; no
copyrighted audio is committed.

## Project docs

- [Specification and decisions](docs/TZ.md)
- [Backlog and scope](docs/BACKLOG.md)
- [Architecture](docs/ARCHITECTURE.md)
- [Threat model](docs/SECURITY.md)
- [Test plan](docs/TEST-PLAN.md)
- [Install and distribution](docs/INSTALL.md)
- [Third-party licences](docs/THIRD-PARTY.md)
- [Inkdeck audit](docs/INKDECK-AUDIT.md)

## Licence

MIT. See [LICENSE](LICENSE).

Inkcrate bundles dynamically linked audio codec frameworks from SFBAudioEngine,
some of which are LGPL. They are distributed unmodified and replaceable; see
[docs/THIRD-PARTY.md](docs/THIRD-PARTY.md).
