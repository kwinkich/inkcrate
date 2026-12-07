#!/bin/bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

status=0
report() {
    printf '%s\n' "$1" >&2
    status=1
}

check() {
    local label="$1"
    local pattern="$2"
    local hits
    hits="$(grep -RInE --include='*.swift' "$pattern" Sources 2>/dev/null || true)"
    if [[ -n "$hits" ]]; then
        report "FAIL: $label"
        printf '%s\n' "$hits" | sed 's/^/  /' >&2
    else
        printf 'ok: %s\n' "$label"
    fi
}

printf 'Inkcrate security checks\n\n'

check "no URLSession or Foundation networking" \
    'URLSession|NSURLSession|URLRequest|URLProtocol'
check "no Network.framework" \
    'import[[:space:]]+Network|NWConnection|NWListener|NWBrowser'
check "no WebKit or web views" \
    'import[[:space:]]+WebKit|WKWebView|WKWebPagePreferences'
check "no low-level sockets" \
    'CFNetwork|CocoaAsyncSocket|socket\('
check "no forced try" \
    'try!'
check "no forced casts" \
    'as!'
check "no fatalError or preconditionFailure" \
    'fatalError|preconditionFailure'
check "no shell execution from app code" \
    'Process\(|NSTask|/bin/sh|/usr/bin/env'
check "no environment or credential harvesting" \
    'ProcessInfo\.processInfo\.environment|SecItemCopyMatching|LAContext'

# The app must not request network entitlements or ATS exceptions.
if grep -q 'NSAppTransportSecurity\|com.apple.security.network' scripts/Info.plist 2>/dev/null; then
    report "FAIL: Info.plist requests networking"
else
    printf 'ok: no networking declarations in Info.plist\n'
fi

# The release build must enable hardened runtime.
if grep -q -- '--options runtime' scripts/build-app.sh; then
    printf 'ok: hardened runtime enabled in release build\n'
else
    report "FAIL: release build does not enable hardened runtime"
fi

# Entitlements must stay minimal. Only library validation is allowed to be off,
# because ad-hoc signatures have no Team ID for bundled codec frameworks.
entitlements="scripts/Inkcrate.entitlements"
if [[ -f "$entitlements" ]]; then
    if grep -q 'com.apple.security.cs.disable-library-validation' "$entitlements"; then
        printf 'ok: library validation entitlement is the documented one\n'
    else
        report "FAIL: expected the documented library-validation entitlement"
    fi
    dangerous="$(grep -E 'get-task-allow|allow-unsigned-executable-memory|disable-executable-page-protection|allow-dyld-environment-variables|allow-jit|com.apple.security.network' "$entitlements" || true)"
    if [[ -n "$dangerous" ]]; then
        report "FAIL: dangerous entitlement present"
        printf '%s\n' "$dangerous" | sed 's/^/  /' >&2
    else
        printf 'ok: no dangerous entitlements\n'
    fi
else
    report "FAIL: missing $entitlements"
fi

printf '\n'
if [[ "$status" -ne 0 ]]; then
    printf 'Security checks failed.\n' >&2
    exit 1
fi
printf 'All security checks passed.\n'
