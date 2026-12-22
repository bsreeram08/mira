# display-layouts

Arrange Mac displays from Raycast or the terminal. Uses Apple's CoreGraphics API and has no other dependencies.

## Install

Needs macOS 13 or later and Xcode.

```
./install.sh
```

This puts the tool in `~/.local/bin` and its Raycast scripts in `~/.config/display-layouts/raycast`.
Then, once, add that folder as a script directory in Raycast: Settings → Extensions → **+** →
**Add Script Directory** (press `⌘⇧G` in the file picker to type the path).

## Commands

| Command | What it does |
|---|---|
| `display-layouts show` | Show the current arrangement |
| `display-layouts place left\|right\|above\|below` | Put the external display on that side of the built-in one |
| `display-layouts main builtin\|external` | Choose the main display |
| `display-layouts save <name>` | Save the current arrangement, replacing one with the same name |
| `display-layouts apply <name>` | Restore a saved arrangement |
| `display-layouts list` | List saved arrangements |
| `display-layouts delete <name>` | Delete one |

Each saved layout gets its own Raycast command, `Layout: <name>`, so it can have its own hotkey.

## Good to know

- Layouts store position, resolution and refresh rate. Screens are matched by vendor, model and serial number.
- A layout only applies when the same set of displays is connected.
- `place` and `main` need the built-in display and exactly one external display. `save` and `apply` work with more.
- Mirrored displays, and identical displays that report the same serial number, are not supported.
- Rotation is checked but not changed.

## Window Mover

A small background service that moves the window you're using. It is separate from Raycast, starts at login and shows
no icon. Install and start it with:

```
./install-window-mover.sh
```

| Shortcut | What it does |
|---|---|
| `⌃⌥←` / `⌃⌥→` | Left or right half. Press again to carry on to the display on that side |
| `⌃⌥↑` / `⌃⌥↓` | Top or bottom half. Press again to carry on to the display above or below |
| `⌃⌥↩` | Fill the screen. Press again to restore the window |
| `⌃⌥L` | Left side of the current screen, never moving to another display |

To change settings, open Window Mover from `~/Applications` while it is running. Its menu bar icon appears, with a
switch to use `⇧⌘` instead, which takes over text selection with `⇧⌘←` and `⇧⌘→` in every app,
one for opening at login, and an item to hide the icon again.

Moving other apps' windows needs permission. On macOS 27.3 and later this is under System Settings → Privacy &
Security → System & App Protection Override; on earlier versions it is under Accessibility.

## Tests

```
swift test
```
