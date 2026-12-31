#!/bin/bash
# Builds Mira, signs it, installs it in ~/Applications and starts it.
# A real signing identity lets macOS remember the permission across rebuilds. Set SIGN_IDENTITY to choose one.
set -euo pipefail
cd "$(dirname "$0")"
# TinyASR is a second speech model for dictation. Without Rust, Mira is built with Apple's only.
if command -v cargo >/dev/null; then
  tools/tinyasr.sh
  export TINYASR_LIB="$PWD/.build/tinyasr/libtinyasr.a"
else
  unset TINYASR_LIB
  echo "Rust isn't installed, so dictation will only have Apple's speech model."
fi
swift build -c release --product Mira
bin="$(swift build -c release --show-bin-path)"

app=".build/Mira.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Resources/Mira.icns "$app/Contents/Resources/Mira.icns"
cp "$bin/Mira" "$app/Contents/MacOS/Mira"
rm -rf "$app/Contents/Resources/TinyASR"
if [ -n "${TINYASR_LIB:-}" ]; then cp -R .build/tinyasr/models "$app/Contents/Resources/TinyASR"; fi
cp Mira-Info.plist "$app/Contents/Info.plist"

identity="${SIGN_IDENTITY:-$(security find-identity -v -p codesigning | awk '/Apple Development/ {print $2; exit}')}"
if [ -z "$identity" ]; then
  identity="-"
  echo "No signing identity found: macOS will ask for the permission again after every rebuild."
fi
codesign --force --options runtime --entitlements Mira.entitlements --sign "$identity" "$app"
codesign --verify --strict "$app"

dest="$HOME/Applications/Mira.app"
mkdir -p "$HOME/Applications"
pkill -x Mira && sleep 1 || true
ditto "$app" "$dest"
open "$dest"
echo "Installed and started: $dest"
