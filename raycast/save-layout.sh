#!/bin/bash
# @raycast.schemaVersion 1
# @raycast.title Save Display Layout
# @raycast.mode silent
# @raycast.packageName Display Layouts
# @raycast.icon 🖥️
# @raycast.argument1 { "type": "text", "placeholder": "Layout name" }
exec "$HOME/.local/bin/display-layouts" save "$1" 2>&1
