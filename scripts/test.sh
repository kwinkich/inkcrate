#!/bin/bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

developer="$(xcode-select -p)"

# Newer Command Line Tools SDKs (macOS 27+) omit the SwiftUI macro plugin, so
# `@State` and friends fail with "plugin for module 'SwiftUIMacros' not found".
# Pin the newest SDK that still ships the plugin when running on CLT.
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

# `swift-testing` ships as a framework inside Command Line Tools rather than
# in the SDK, so add it to the compile and runtime search paths explicitly.
extra=()
frameworks="$developer/Library/Developer/Frameworks"
if [[ -d "$frameworks/Testing.framework" ]]; then
    extra=(-Xswiftc -F -Xswiftc "$frameworks" -Xlinker -rpath -Xlinker "$frameworks")
fi

# SwiftPM occasionally fails to load the Testing macro plugin during an
# incremental rebuild. Re-running picks it up.
for attempt in 1 2 3; do
    # macOS ships Bash 3.2, where expanding an empty array under `set -u`
    # aborts. The `+` form expands to nothing when the array is empty.
    if swift test --build-system native ${extra[@]+"${extra[@]}"} "$@"; then
        exit 0
    fi
    if [[ "$attempt" -lt 3 ]]; then
        printf '\nTest run %d failed; retrying after the incremental build...\n' "$attempt" >&2
    fi
done
exit 1
