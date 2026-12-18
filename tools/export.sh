#!/usr/bin/env bash
# Usage: tools/export.sh web|android   (GODOT must point at Godot 4.8 with export templates installed)
set -euo pipefail
GODOT="${GODOT:-godot}"
cd "$(dirname "$0")/.."
target="${1:-web}"
"$GODOT" --headless --path game --import >/dev/null 2>&1 || true
case "$target" in
  web)
    mkdir -p build/web
    "$GODOT" --headless --path game --export-release Web ../build/web/index.html
    ;;
  android)
    mkdir -p build/android
    KS="${ANDROID_KEYSTORE_FILE:-build/ci-debug.keystore}"
    ALIAS="${ANDROID_KEY_ALIAS:-dune}"
    PASS="${ANDROID_KEYSTORE_PASSWORD:-dunerunners}"
    if [ -n "${ANDROID_KEYSTORE_B64:-}" ]; then echo "$ANDROID_KEYSTORE_B64" | base64 -d > build/release.keystore; KS=build/release.keystore; fi
    if [ ! -f "$KS" ]; then keytool -genkeypair -v -keystore "$KS" -alias "$ALIAS" -keyalg RSA -keysize 2048 -validity 10000 -storepass "$PASS" -keypass "$PASS" -dname "CN=Dune Runners CI" >/dev/null; fi
    export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$(realpath "$KS")"
    export GODOT_ANDROID_KEYSTORE_RELEASE_USER="$ALIAS"
    export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$PASS"
    "$GODOT" --headless --path game --export-release Android ../build/android/DuneRunners.apk
    ;;
  *) echo "unknown target $target"; exit 2 ;;
esac
