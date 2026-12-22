<img src="Resources/icon.png" width="128" alt="">

# Mira

One small Mac app for the everyday things I want from my Mac: moving windows, mouse buttons, displays and sound.
It runs in the background and starts at login. Its menu bar icon has the everyday controls and opens the window with
everything else. You can hide the icon under General; open the app again to see the window.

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

## Mouse

Any mouse: choose what the two side buttons and the thumb wheel do, and reverse either wheel without changing the
trackpad.

Logitech mice connected by Bluetooth, without Logitech's software (tried with an MX Master 2S):

- battery level
- pointer speed
- main wheel: clicks, spins freely, or switches by itself, and how fast it must turn to switch
- the thumb button, with a separate action for pressing it and for holding it and moving in each direction
- the button behind the wheel

Buttons can go back and forward, open Mission Control, switch Spaces, move windows, control sound, copy, paste and more.
Quit Logi Options+ first if you have it, because both apps would control the same buttons. Logitech's USB receivers,
Flow and per-app settings are not supported.

This needs the same permission as windows; on macOS 27.3 and later choose **Override System Protections**, because
**Choose Apps** doesn't cover mouse events.

## Sound and energy

Switch the sound output, mute the microphone (if it has a mute switch), and keep the Mac awake until you turn it off
or quit Mira. No permission needed.

## Displays

Put the external display on any side of the built-in one, choose the main display, or save the current arrangement
and apply it later. This needs no permission.

- Layouts store position, resolution and refresh rate. They only apply when the same displays are connected.
- Placing a display and choosing the main one need the built-in display and exactly one external display.
- Mirrored displays, and identical displays that report the same serial number, are not supported.
- Rotation is checked but not changed.

Layouts are kept in `~/.config/display-layouts/layouts`.

## Something not working?

Mira writes what each shortcut and mouse button did to `~/Library/Logs/Mira.log`. The log stays on your Mac: Mira has no
networking code.

## Tests

```
swift test
```

## License

MIT, see [LICENSE](LICENSE).
