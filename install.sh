#!/bin/bash
# Builds the tool, then installs it and its Raycast scripts for the current user.
set -euo pipefail
cd "$(dirname "$0")"
swift build -c release
bin="$(swift build -c release --show-bin-path)"
mkdir -p "$HOME/.local/bin" "$HOME/.config/display-layouts/raycast"
install -m 755 "$bin/display-layouts" "$HOME/.local/bin/display-layouts"
install -m 755 raycast/*.sh "$HOME/.config/display-layouts/raycast/"
echo "Installed. In Raycast, add this script directory once: $HOME/.config/display-layouts/raycast"
