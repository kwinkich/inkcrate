# Security policy

## Supported versions

Inkcrate is pre-1.0. Security fixes are applied to the latest commit on `main`
and to the most recent tagged release. There are no long-term support branches.

## Reporting a vulnerability

Please **do not** open a public issue for a vulnerability.

Use GitHub's private vulnerability reporting:

<https://github.com/kwinkich/inkcrate/security/advisories/new>

Include:

- the Inkcrate version and macOS version,
- a description of the issue and its impact,
- reproduction steps or a proof of concept,
- whether the issue requires a malicious file, a malicious folder layout, or
  local access.

You can expect an acknowledgement within seven days. This is a volunteer
project, so fixes are best-effort, but confirmed issues are prioritised over
feature work.

## Scope

In scope:

- path traversal, symlink escapes, or reads outside the chosen music folder,
- denial of service through crafted audio files, artwork, tags, or folder
  layouts,
- SQL or FTS query injection,
- unintended network access, telemetry, or data exfiltration,
- code execution through parsing of untrusted media,
- permission or symlink mistakes in the library database, artwork cache, or
  exported playlists.

Out of scope:

- the absence of notarization or the ad-hoc signature (a documented
  consequence of the zero-budget distribution model),
- Gatekeeper warnings for downloaded builds,
- vulnerabilities in macOS, SFBAudioEngine, GRDB, or the bundled codec
  libraries that are not reachable through Inkcrate; please report those
  upstream as well,
- physical or local attacker scenarios that already require the user's account.

## Design notes

Inkcrate is unsandboxed by design so it can read any folder the user chooses
without an Apple Developer account. The app never copies, moves, renames, or
deletes audio files. See [docs/SECURITY.md](docs/SECURITY.md) for the full
threat model and the invariants enforced by the scanner and database.
