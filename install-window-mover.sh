#!/bin/bash
# Builds Window Mover, signs it, installs it in ~/Applications and starts it.
# A real signing identity lets macOS remember the permission across rebuilds. Set SIGN_IDENTITY to choose one.
set -euo pipefail
cd "$(dirname "$0")"
swift build -c release --product WindowMover
bin="$(swift build -c release --show-bin-path)"

app=".build/Window Mover.app"
mkdir -p "$app/Contents/MacOS"
cp "$bin/WindowMover" "$app/Contents/MacOS/WindowMover"
cp WindowMover-Info.plist "$app/Contents/Info.plist"

identity="${SIGN_IDENTITY:-$(security find-identity -v -p codesigning | awk '/Apple Development/ {print $2; exit}')}"
if [ -z "$identity" ]; then
  identity="-"
  echo "No signing identity found: macOS will ask for the permission again after every rebuild."
fi
codesign --force --options runtime --sign "$identity" "$app"
codesign --verify --strict "$app"

dest="$HOME/Applications/Window Mover.app"
mkdir -p "$HOME/Applications"
pkill -x WindowMover && sleep 1 || true
ditto "$app" "$dest"
open "$dest"
echo "Installed and started: $dest"
