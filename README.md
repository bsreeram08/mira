# Mira

One small Mac app for the everyday things I want from my Mac: moving windows and arranging displays.
It runs in the background, starts at login, and has no Dock or menu bar icon. Open the app to see its window.

## Install

Needs macOS 13 or later and Xcode.

```
./install.sh
```

This builds Mira, puts it in `~/Applications` and starts it.

## Windows

| Shortcut | First press | Press again |
|---|---|---|
| `⌃⌥←` / `⌃⌥→` | Left or right half | Moves to the display on that side |
| `⌃⌥↑` / `⌃⌥↓` | Top or bottom half | Moves to the display above or below |
| `⌃⌥↩` | Fills the screen | Restores the window |
| `⌃⌥L` | Left side of this display | Stays there |

Mira's window has a switch to use `⇧⌘` instead. That takes over text selection with `⇧⌘←` and `⇧⌘→` in every app.

Moving other apps' windows needs permission. On macOS 27.3 and later it is under System Settings → Privacy &
Security → System & App Protection Override; on earlier versions it is under Accessibility.

## Displays

Put the external display on any side of the built-in one, choose the main display, or save the current arrangement
and apply it later. This needs no permission.

- Layouts store position, resolution and refresh rate. They only apply when the same displays are connected.
- Placing a display and choosing the main one need the built-in display and exactly one external display.
- Mirrored displays, and identical displays that report the same serial number, are not supported.
- Rotation is checked but not changed.

Layouts are kept in `~/.config/display-layouts/layouts`.

## Something not working?

Mira writes what each shortcut did to `~/Library/Logs/Mira.log`.

## Tests

```
swift test
```
