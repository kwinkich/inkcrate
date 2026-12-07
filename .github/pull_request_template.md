## What changed

<!-- One or two sentences. Link the issue if there is one. -->

## Why

<!-- The user-visible problem or the correctness/security reason. -->

## Verification

- [ ] `bash scripts/test.sh`
- [ ] `bash scripts/check-security.sh`
- [ ] `bash scripts/build-app.sh` (if the bundle, signing, or dependencies changed)
- [ ] Manual check of the affected screen or format

## Checklist

- [ ] No networking, telemetry, or update-check code.
- [ ] No `try!`, `as!`, or `fatalError` in shipping code.
- [ ] New logic has a test.
- [ ] Docs, changelog, or third-party inventory updated if needed.
- [ ] Music files are never copied, moved, renamed, or deleted.
