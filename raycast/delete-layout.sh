#!/bin/bash
# @raycast.schemaVersion 1
# @raycast.title Delete Display Layout
# @raycast.mode silent
# @raycast.packageName Display Layouts
# @raycast.icon 🖥️
# @raycast.argument1 { "type": "text", "placeholder": "Layout name" }
exec "$HOME/.local/bin/display-layouts" delete "$1" 2>&1
