#!/bin/bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

if [[ ! -d dist/Inkcrate.app ]]; then
    printf 'No dist/Inkcrate.app found. Running build-app.sh first…\n' >&2
    bash scripts/build-app.sh
fi

version="$(plutil -extract CFBundleShortVersionString raw dist/Inkcrate.app/Contents/Info.plist)"
output="dist/Inkcrate-${version}-universal.dmg"

work="$(mktemp -d "$root/dist/.inkcrate-dmg.XXXXXXXX")"
trap 'rm -rf -- "$work"' EXIT

staging="$work/Inkcrate"
mkdir -p "$staging"
ditto dist/Inkcrate.app "$staging/Inkcrate.app"
ln -s /Applications "$staging/Applications"

cat > "$staging/README.txt" <<'EOF'
Inkcrate
========

Inkcrate is ad-hoc signed but not notarized. macOS Gatekeeper will warn the
first time you open a downloaded copy.

To install:
  1. Drag Inkcrate.app to the Applications folder.
  2. Eject this disk image.
  3. In Finder, right-click Inkcrate in Applications and choose Open.
  4. Click Open in the confirmation dialog.

If macOS says the app is damaged, remove the quarantine flag:

  xattr -dr com.apple.quarantine /Applications/Inkcrate.app

Only do this for a build you trust. Source: https://github.com/kwinkich/inkcrate
EOF

rm -f "$output"
hdiutil create \
    -volname "Inkcrate ${version}" \
    -srcfolder "$staging" \
    -ov -format UDZO \
    "$output" >/dev/null

shasum -a 256 "$output" | tee "${output}.sha256"

printf '\nCreated %s\n' "$output"
