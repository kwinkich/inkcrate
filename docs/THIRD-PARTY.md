# Third-party software

Inkcrate is MIT licensed. It links the following dependencies through SwiftPM.
Versions are the ones pinned in `Package.resolved` at the 1.0.0 development
snapshot.

## Direct dependencies

| Package | Version | Licence | Use |
| --- | --- | --- | --- |
| [GRDB.swift](https://github.com/groue/GRDB.swift) | 7.12.1 | MIT | SQLite access, migrations, FTS5 |
| [SFBAudioEngine](https://github.com/sbooth/SFBAudioEngine) | 0.15.0 | MIT | playback, decoding, gapless enqueue |

## Transitive Swift packages

| Package | Version | Licence |
| --- | --- | --- |
| AVFAudioExtensions | 0.5.2 | MIT |
| CXXAudioRingBuffer | 0.2.0 | MIT |
| CXXMessageQueue | 0.2.3 | MIT |
| CXXQueue | 0.1.1 | MIT |
| CDUMB | 2.0.3 | BSD-2-Clause |
| CXXMonkeysAudio | 12.13.0 | BSD-3-Clause |
| CXXTagLib | 2.3.2 | MPL-1.1 (wrapper), TagLib upstream LGPL-2.1/MPL-1.1 |
| CSpeex | 1.2.1 | BSD-3-Clause (Xiph) |
| wavpack | 0.2.0 | BSD-3-Clause |
| ogg | 0.1.3 | BSD-3-Clause |
| FLAC | 0.2.0 | BSD-3-Clause |
| opus | 0.3.0 | BSD-3-Clause |
| vorbis | 0.1.2 | BSD-3-Clause |
| lame | 0.1.2 | LGPL-2.0 |
| mpc | 0.1.2 | LGPL-2.1 |
| mpg123 | 0.3.1 | LGPL-2.1 |
| sndfile | 0.1.2 | LGPL-2.1 |
| tta-cpp | 0.1.2 | LGPL-3.0 |

The authoritative licence text for each package is shipped in the corresponding
checkout under `.build/checkouts/<package>/`, and the release build copies the
relevant notices into `Inkcrate.app/Contents/Resources/Licences/`.

## LGPL compliance

`lame`, `mpc`, `mpg123`, `sndfile`, and `tta-cpp` are LGPL. Inkcrate satisfies
the LGPL by:

1. **Dynamic linking.** Each is built by SFBAudioEngine as a separate
   `.framework` and copied into `Contents/Frameworks/`. They are not statically
   linked into the Inkcrate executable.
2. **No modification.** The frameworks are redistributed unmodified.
3. **Replaceability.** A user can replace any framework in
   `Inkcrate.app/Contents/Frameworks/` with a compatible build. The app is
   ad-hoc signed, not locked to a Developer ID, so re-signing after replacement
   is possible with `codesign --force --sign -`.
4. **Notices and source.** Licence texts are included in the app bundle and in
   this repository. Upstream source is available at the project URLs above and
   in the SwiftPM checkouts.

The Inkcrate source itself remains MIT. The LGPL applies only to those separate
framework binaries.

## Apple frameworks

Inkcrate uses only system frameworks: SwiftUI, AppKit, AVFoundation, AVFAudio,
CoreAudio, CoreMedia, CoreGraphics, ImageIO, UniformTypeIdentifiers, CryptoKit,
Foundation, and MediaPlayer. These are part of macOS and are not redistributed.

## Build tools

- Swift 6 toolchain and SwiftPM (Apache-2.0 with Runtime Library Exception).
- `swift-testing` (Apache-2.0) for tests.
- `codesign`, `iconutil`, `sips`, `hdiutil`, `lipo`, and `install_name_tool`
  from macOS.
- GitHub Actions runners for CI.

## Updating dependencies

Dependabot opens pull requests for Swift and GitHub Actions updates. A
dependency update must:

1. Keep the build green on macOS 14+.
2. Re-check the licence inventory above.
3. Re-run `scripts/check-security.sh`.
4. Be noted in `CHANGELOG.md` if it changes behaviour or bundle size.
