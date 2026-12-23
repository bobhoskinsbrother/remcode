#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/flutter/bin:$PATH"

certificate=40740e77196eb8cee6fb6f35c4a97d17249df5df9e401f61aef8d94e862b8fd1
tools=$(ls -d "$HOME"/Android/Sdk/build-tools/* | sort -V | tail -1)
version=$(sed -n 's/^version: *//p' pubspec.yaml)
name="${version%+*}"
code="${version#*+}"
apk="remcode-$name.apk"

flutter build apk --release
mkdir -p build/release
cp build/app/outputs/flutter-apk/app-release.apk "build/release/$apk"
cd build/release

signer=$("$tools/apksigner" verify --print-certs "$apk" 2>/dev/null | sed -n 's/.*certificate SHA-256 digest: //p' | sort -u)
if [[ "$signer" != "$certificate" ]]; then
    echo "$apk is signed by $signer, not by remcode's release key" >&2
    exit 1
fi
badging=$("$tools/aapt2" dump badging "$apk")
if ! grep -F "name='dev.remcode.remcode' versionCode='$code' versionName='$name'" <<<"$badging" >/dev/null; then
    echo "$apk is not version $version" >&2
    exit 1
fi
if grep -F application-debuggable <<<"$badging" >/dev/null; then
    echo "$apk is debuggable" >&2
    exit 1
fi
sha256sum "$apk" >"$apk.sha256"
echo "build/release/$apk is ready:"
cat "$apk.sha256"
