# Contributing to Inkcrate

Thanks for helping. Inkcrate is a small, local-first project; the best
contributions are focused and easy to review.

## Before you start

- Read [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) and
  [docs/SECURITY.md](docs/SECURITY.md).
- For a behaviour change or a new format, open an issue first. The v1 scope is
  frozen in [docs/BACKLOG.md](docs/BACKLOG.md).
- Security issues go through [SECURITY.md](SECURITY.md), never a public issue.

## Development setup

Requirements: macOS 14+, Xcode 16+ or Command Line Tools with Swift 6.

```sh
git clone https://github.com/kwinkich/inkcrate.git
cd inkcrate
bash scripts/test.sh
```

`scripts/test.sh` pins the newest macOS 26 SDK when running under Command Line
Tools, because newer SDKs omit the SwiftUI macro plugin and `swift-testing`
lives in a separate framework there.

## Rules of the codebase

- **No network.** Do not add `URLSession`, `Network`, `WebKit`, socket APIs,
  telemetry, crash reporting, or update checks. CI rejects these.
- **No forced operations.** No `try!`, `as!`, or `fatalError` in shipping code.
  Use `do/catch`, optional binding, and typed errors.
- **No file mutation.** The scanner reads music in place. Import features that
  copy or rewrite user files are out of scope.
- **Threading.** Database and scanning work stays off the main thread. UI and
  `AppModel` are `@MainActor`.
- **Tests.** New logic in `InkcrateCore`, `InkcrateLibrary`, or
  `InkcratePlayback` needs a unit test. UI changes should keep the app building
  without warnings.
- **Style.** Match the surrounding code: monospaced labels, thin rules,
  bracketed buttons, no hard-coded colours in views (use `InkcrateTheme`).
- **Localization.** The UI is English-only for now. Keyboard handling must stay
  physical-key-code based so it works on any layout.

## Pull requests

1. Keep the change scoped to one concern.
2. Run `bash scripts/test.sh` and `bash scripts/check-security.sh`.
3. Include a short description, the user-visible effect, and test evidence.
4. Update docs when behaviour, scope, or dependencies change.

By contributing you agree that your contribution is licensed under the MIT
Licence.
