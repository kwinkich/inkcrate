# Release checklist

Inkcrate is released without a paid Apple Developer account. Builds are ad-hoc
signed and not notarized; the DMG includes Gatekeeper instructions.

## Before tagging

1. `bash scripts/test.sh` — all tests pass.
2. `bash scripts/check-security.sh` — no forbidden APIs or forced operations.
3. `bash scripts/build-app.sh` — Universal 2 app, signature verifies.
4. Run the manual matrix in [TEST-PLAN.md](TEST-PLAN.md) on macOS 14 and the
   current macOS.
5. Test a clean install on a second account or VM.
6. Update `CHANGELOG.md` with the version and date.
7. Update `CFBundleShortVersionString` in `scripts/Info.plist`.
8. Confirm no new dependency or licence change without updating
   [THIRD-PARTY.md](THIRD-PARTY.md).
9. Confirm the app bundle contains `Contents/Resources/Licences/`.

## Build artefacts

```sh
bash scripts/build-app.sh
bash scripts/make-dmg.sh
shasum -a 256 dist/Inkcrate-*-universal.dmg | tee dist/Inkcrate-*-universal.dmg.sha256
```

## Tag and publish

```sh
git tag -a v0.1.0 -m "Inkcrate 0.1.0"
git push origin main --tags
gh release create v0.1.0 \
  dist/Inkcrate-0.1.0-universal.dmg \
  dist/Inkcrate-0.1.0-universal.dmg.sha256 \
  --title "Inkcrate 0.1.0" \
  --notes-file CHANGELOG.md
```

Mark the release as a pre-release until the manual matrix has passed on the
published binary.

## Homebrew cask

After the first release:

1. Compute the DMG checksum.
2. Submit a cask to `Homebrew/homebrew-cask` with `sha256`, `url`, `name`,
   `desc`, `homepage`, and `app "Inkcrate.app"`.
3. Add a `zap` stanza for `~/Library/Application Support/Inkcrate` and the
   preferences domain.
4. Verify with `brew audit --cask --new inkcrate` and `brew install --cask`.

A cask cannot be merged until the release URL and checksum exist. The template
is `packaging/inkcrate.rb`; replace `REPLACE_AFTER_THE_TAGGED_RELEASE` with the
DMG checksum before submitting it.

## Post-release

- Watch GitHub Issues for P0 crashes for two weeks (the release gate in the
  specification).
- Do not add telemetry to measure adoption. Use GitHub release download counts
  and Homebrew analytics only.
- Publish a short post with the design rationale and a link to the source.

## Signing note

Ad-hoc signing (`codesign --force --sign -`) provides integrity for the local
build but no identity. Hardened runtime is enabled, but Gatekeeper still requires
the user to approve a downloaded build. Do not describe the build as "signed" or
"notarized" in release notes; say "ad-hoc signed, not notarized".
