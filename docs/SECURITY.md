# Threat model

Inkcrate is a local desktop app that reads untrusted files from a folder the user
selects. It has no server, no account, and no network code. Because it is
distributed without an Apple Developer account, it is **not sandboxed and not
notarized**; the security boundary is enforced by the code below rather than by
macOS entitlements.

## Assets

- The user's music files and any other files reachable from the chosen folder.
- The library database, artwork cache, and preferences in Application Support.
- The user's trust that the app does not exfiltrate data or modify files.
- The integrity of the app bundle and its codec frameworks.

## Trust boundaries

| Boundary | Trusted | Untrusted |
| --- | --- | --- |
| Music folder | the root path chosen in `NSOpenPanel` | names, symlinks, tags, embedded artwork, audio payloads, playlist export targets |
| SQLite | schema and SQL written by Inkcrate | tag text stored in rows, FTS query text |
| Filesystem | Application Support directory owned by the user | everything outside the chosen root |
| Network | nothing | no network code exists |

## Threats and mitigations

### T1 — Path traversal

An attacker controls a file name or tag containing `../`, an absolute path, or a
Unicode lookalike, hoping Inkcrate reads or writes outside the music root.

Mitigations:

- Track paths are stored as relative paths only.
- `PathSafety.validate` rejects absolute paths, empty components, `.` and `..`,
  backslashes, NUL, and line breaks.
- `PathSafety.resolve` canonicalises the candidate and verifies containment in
  the canonical root before any read.
- Playlist export re-validates every relative path and rejects traversal.
- Artwork filenames are hashes, never user text.

Residual risk: a TOCTOU race if a directory is replaced between validation and
open. The app is single-user and read-only toward the library, so the impact is
limited to reading a different file the user can already read.

### T2 — Symlink escape and cycles

A symlink points outside the root, or a directory symlink creates a loop that
hangs the scanner.

Mitigations:

- Directory symlinks are followed only when the resolved target is contained in
  the root.
- Canonical paths are tracked in a visited set, so cycles terminate.
- Scan depth is capped.
- The scanner is an actor with cancellation checks, so a pathological tree can
  be cancelled from the UI.
- The FSEvents watcher is created with exactly one path, the validated root. It
  reports that a change happened; it does not receive or act on file contents.

### T3 — Malicious media

A crafted MP3/FLAC/M4A exploits a decoder, tag parser, or artwork parser.

Mitigations:

- Decoders are mature libraries (AVFoundation, libFLAC, libogg/vorbis/opus,
  libsndfile, mpg123, etc.) kept current through SwiftPM.
- File size, artwork byte size, and artwork pixel dimensions are capped before
  decoding or storing.
- Metadata reads happen off the main thread; a crash in a decoder takes down the
  app but does not corrupt the library because writes are transactional.
- The app never executes or evaluates file content.

Residual risk: memory-safety bugs in third-party decoders. This is the largest
residual risk in any local player. The app runs with the user's privileges, not
root, and is ad-hoc signed with hardened runtime.

Ad-hoc signatures have no Team ID, so hardened-runtime library validation would
reject our own bundled codec frameworks. The release build therefore signs the
app with `com.apple.security.cs.disable-library-validation`. This does not grant
file or network access; it only lets the app load the frameworks inside its own
bundle. The bundle signature covers those frameworks, and Inkcrate still loads
no code from outside the app bundle.

### T4 — SQL and FTS injection

Tag text or search input is crafted to alter a query.

Mitigations:

- All SQL uses bound parameters.
- FTS input is tokenised; each token is quoted and prefix-marked. Operators,
  quotes, and wildcards inside a token cannot escape the quotes.
- FTS token count and result count are capped.
- The database has no user-defined functions or extensions.

### T5 — Resource exhaustion

Huge files, deeply nested folders, enormous artwork, or a giant search string
exhaust CPU, memory, or disk.

Mitigations:

- Depth, file size, artwork input/output, and result caps in `Limits`.
- Artwork thumbnails are bounded and deduplicated by hash.
- Scans batch database writes and report progress.
- The UI never loads the whole library into memory.

### T6 — Data at rest

Another local account or process reads the library database or artwork cache.

Mitigations:

- Application Support directory created `0700`.
- Database, WAL/SHM, and artwork files created `0600`.
- No secrets, credentials, or network tokens are stored. The database contains
  only paths and tags the user already has on disk.

Residual risk: any process running as the same user can read the files. This is
normal for unsandboxed desktop apps and is documented.

### T7 — Network exfiltration

The app quietly phones home.

Mitigations:

- No `URLSession`, `Network`, `WebKit`, `CFNetwork`, or socket imports.
- No analytics, crash reporting, update checker, remote fonts, or remote images.
- `scripts/check-security.sh` greps `Sources/` in CI and fails on networking
  APIs.
- The README and About panel state the no-network policy.

### T8 — Supply chain

A dependency or build script is compromised.

Mitigations:

- Two direct dependencies: GRDB and SFBAudioEngine, both widely used and pinned
  by `Package.resolved`.
- Transitive packages are pinned by the same resolved file and updated through
  Dependabot pull requests.
- CI actions are pinned to commit SHAs.
- Build and release scripts are small, reviewable, and do not download or
  execute remote code.
- The app bundle copies only frameworks produced by the build; no prebuilt
  binary is fetched at runtime.

### T9 — Playlist export

A playlist name or track title injects newlines or absolute paths into an M3U8
file, which another player might interpret maliciously.

Mitigations:

- `M3U8` rejects line breaks and validates relative paths.
- Export file names strip path separators and control characters.
- Export writes atomically to a user-chosen location.

### T10 — Malicious local user

A local attacker with the user's account can replace the app, edit the database,
or read files directly.

Out of scope. Inkcrate cannot defend against an attacker who already has the
user's session. Code signing with an ad-hoc signature does not provide identity
against a local attacker.

## Hardening checklist

- [x] Relative-path validation and root containment.
- [x] Symlink containment and cycle detection.
- [x] Depth, size, artwork, FTS, and result caps.
- [x] Parameterised SQL and quoted FTS tokens.
- [x] `0700` library directory, `0600` database and artwork.
- [x] Atomic writes for database, artwork, settings, and playlist export.
- [x] No `try!`, `as!`, or `fatalError` in `Sources/`.
- [x] No networking APIs in `Sources/`.
- [x] Ad-hoc codesign with hardened runtime in the release build.
- [x] Only `disable-library-validation` entitlement; no get-task-allow, unsigned
      executable memory, or dyld environment entitlements.
- [x] Dependency and licence inventory.
- [ ] Independent review of the SFBAudioEngine adapter and decoder surface.
- [ ] Fuzzing of the M3U8 and FTS sanitisers with a corpus.
- [ ] Signed release with a Developer ID (blocked on budget).

## Reporting

Report vulnerabilities privately through
<https://github.com/kwinkich/inkcrate/security/advisories/new>. See the root
[SECURITY.md](../SECURITY.md) for the policy and response expectations.
