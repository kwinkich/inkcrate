#!/bin/bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

developer="$(xcode-select -p)"

# Newer Command Line Tools SDKs omit the SwiftUI macro plugin. Pin the newest
# macOS 26 SDK when building with CLT; full Xcode needs no pin.
if [[ -z "${SDKROOT:-}" && "$developer" == /Library/Developer/CommandLineTools ]]; then
    best=""
    for sdk in "$developer"/SDKs/MacOSX26*.sdk; do
        [[ -d "$sdk" ]] || continue
        if [[ -z "$best" || "$sdk" > "$best" ]]; then
            best="$sdk"
        fi
    done
    if [[ -n "$best" ]]; then
        export SDKROOT="$best"
    fi
fi

minimum_os="$(plutil -extract LSMinimumSystemVersion raw "$root/scripts/Info.plist")"
version="$(plutil -extract CFBundleShortVersionString raw "$root/scripts/Info.plist")"

extra=()
if [[ -d "$developer/Library/Developer/Frameworks/Testing.framework" ]]; then
    extra=(-Xswiftc -F -Xswiftc "$developer/Library/Developer/Frameworks" \
           -Xlinker -rpath -Xlinker "$developer/Library/Developer/Frameworks")
fi

build_architecture() {
    local architecture="$1"
    swift build --build-system native -c release --arch "$architecture" \
        -Xswiftc -target -Xswiftc "${architecture}-apple-macosx${minimum_os}" \
        ${extra[@]+"${extra[@]}"} >&2
    swift build --build-system native -c release --arch "$architecture" \
        -Xswiftc -target -Xswiftc "${architecture}-apple-macosx${minimum_os}" \
        ${extra[@]+"${extra[@]}"} --show-bin-path
}

printf 'Building arm64…\n' >&2
arm64_bin="$(build_architecture arm64)"
printf 'Building x86_64…\n' >&2
x86_64_bin="$(build_architecture x86_64)"

if [[ ! -x "$arm64_bin/Inkcrate" || ! -x "$x86_64_bin/Inkcrate" ]]; then
    printf 'Missing architecture-specific Inkcrate binaries.\n' >&2
    exit 1
fi

mkdir -p "$root/dist"
work="$(mktemp -d "$root/dist/.inkcrate.XXXXXXXX")"
trap 'rm -rf -- "$work"' EXIT

app="$work/Inkcrate.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$app/Contents/Frameworks"

executable="$app/Contents/MacOS/Inkcrate"
lipo -create "$arm64_bin/Inkcrate" "$x86_64_bin/Inkcrate" -output "$executable"
chmod 755 "$executable"

case "$(lipo -archs "$executable")" in
    "x86_64 arm64"|"arm64 x86_64") ;;
    *) printf 'Expected a Universal 2 executable (arm64 and x86_64).\n' >&2; exit 1 ;;
esac

if ! otool -l "$executable" | grep -q '@executable_path/../Frameworks'; then
    install_name_tool -add_rpath "@executable_path/../Frameworks" "$executable"
fi

copy_framework() {
    local name="$1"
    local dest="$app/Contents/Frameworks/$name.framework"
    rm -rf "$dest"
    cp -R "$arm64_bin/$name.framework" "$dest"

    local inner="Versions/A/$name"
    if [[ ! -f "$arm64_bin/$name.framework/$inner" ]]; then
        inner="$name"
    fi
    local rel="$name.framework/$inner"
    if [[ ! -f "$arm64_bin/$rel" || ! -f "$x86_64_bin/$rel" ]]; then
        printf 'Framework %s is missing an architecture slice.\n' "$name" >&2
        exit 1
    fi

    # Framework binaries may already ship universal from an xcframework, so
    # extract a thin slice from each build before merging.
    local thin_arm="$work/$name.arm64"
    local thin_x86="$work/$name.x86_64"
    lipo "$arm64_bin/$rel" -thin arm64 -output "$thin_arm"
    lipo "$x86_64_bin/$rel" -thin x86_64 -output "$thin_x86"
    lipo -create "$thin_arm" "$thin_x86" -output "$dest/$inner"
    chmod 755 "$dest/$inner"
    install_name_tool -id "@rpath/$name.framework/$inner" "$dest/$inner" 2>/dev/null || true
    if ! otool -l "$dest/$inner" | grep -q '@executable_path/../Frameworks'; then
        install_name_tool -add_rpath "@executable_path/../Frameworks" "$dest/$inner"
    fi
}

frameworks=()
for fw in "$arm64_bin"/*.framework; do
    [[ -d "$fw" ]] || continue
    name="$(basename "$fw" .framework)"
    case "$name" in
        Inkcrate|InkcrateUI|InkcrateCore|InkcrateLibrary|InkcratePlayback|SFBAudioEngine) continue ;;
    esac
    frameworks+=("$name")
done

if [[ ${#frameworks[@]} -eq 0 ]]; then
    printf 'No codec frameworks found next to the build products.\n' >&2
    exit 1
fi

printf 'Bundling frameworks: %s\n' "${frameworks[*]}" >&2
for name in "${frameworks[@]}"; do
    copy_framework "$name"
done

/usr/bin/install -m 644 "$root/scripts/Info.plist" "$app/Contents/Info.plist"

# Icon
swift "$root/scripts/make-icon.swift" "$work/icon.png" >&2
mkdir -p "$work/Inkcrate.iconset"
for icon_size in 16 32 128 256 512; do
    double=$((icon_size * 2))
    sips -z "$icon_size" "$icon_size" "$work/icon.png" \
        --out "$work/Inkcrate.iconset/icon_${icon_size}x${icon_size}.png" >/dev/null
    sips -z "$double" "$double" "$work/icon.png" \
        --out "$work/Inkcrate.iconset/icon_${icon_size}x${icon_size}@2x.png" >/dev/null
done
iconutil -c icns "$work/Inkcrate.iconset" -o "$app/Contents/Resources/Inkcrate.icns"

# Licence notices: every dependency checkout plus the project licence.
licences="$app/Contents/Resources/Licences"
mkdir -p "$licences"
/usr/bin/install -m 644 "$root/LICENSE" "$licences/Inkcrate-MIT.txt"
/usr/bin/install -m 644 "$root/docs/THIRD-PARTY.md" "$licences/THIRD-PARTY.md"
for checkout in "$root"/.build/checkouts/*/; do
    [[ -d "$checkout" ]] || continue
    package="$(basename "$checkout")"
    mkdir -p "$licences/$package"
    find "$checkout" -maxdepth 2 \( -iname 'LICENSE*' -o -iname 'COPYING*' \) -type f \
        -exec cp {} "$licences/$package/" \; 2>/dev/null || true
    if [[ -d "$checkout/LICENSES" ]]; then
        cp -R "$checkout/LICENSES" "$licences/$package/" 2>/dev/null || true
    fi
done

# Ad-hoc sign: frameworks first, then the app bundle.
printf 'Signing (ad-hoc, hardened runtime)…\n' >&2
for name in "${frameworks[@]}"; do
    codesign --force --sign - --options runtime --timestamp=none \
        "$app/Contents/Frameworks/$name.framework" >/dev/null
done
codesign --force --sign - --options runtime --timestamp=none \
    --entitlements "$root/scripts/Inkcrate.entitlements" "$app" >/dev/null
codesign --verify --strict "$app"

# Publish atomically.
rm -rf "$root/dist/Inkcrate.app"
mv "$app" "$root/dist/Inkcrate.app"

printf '\nBuilt %s\n' "$root/dist/Inkcrate.app"
printf 'Version %s · Universal 2 · ad-hoc signed, not notarized\n' "$version"
