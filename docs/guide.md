# Mira guide

[Back to Mira](../README.md)

## Install

Needs macOS 13 or later and Xcode.

```
./install.sh
```

This builds Mira, puts it in `~/Applications` and starts it. Mira runs in the background when you close the window.
You can hide the icon under Menu Bar. Open Mira again to return to its settings.

## Menu Bar

Choose **Enable Dashboard** in Mira’s menu, or turn on **Open dashboard on click** in the Menu Bar section.
Click Mira for the dashboard and right-click for the usual controls. The gear opens Menu Bar settings.

- CPU, memory, storage and network readings refresh every second while the dashboard or its preview is open.
  The graphs show CPU usage and combined traffic on Wi-Fi and Ethernet. Mira reads local counters and sends no requests.
- With Accessibility permission, search for a running app and press Return or click its icon to open its menu.
  Apps that don’t expose a working menu may open their main window instead.
- On macOS 27 or later, **Group Icons…** asks for Control Center’s Preferences folder. It temporarily switches off
  visible third-party icons that Mira can match to their own menu bar switches. Apple’s icons and switches you already
  turned off are left alone. Opening a grouped menu briefly brings its icon back.
- Choose **Restore Icons**, turn off the dashboard, hide Mira’s icon or quit Mira to restore grouped icons.
  After a crash, reopen Mira and turn off grouping. Mira keeps recovery information in `~/.config/mira/menu-bar.json`.
  If recovery fails, use **Restore Menu Bar Icons…** in Mira or **System Settings → Menu Bar**.

Grouping uses an undocumented macOS preference format that can change with system updates.
If an icon stays visible, open the dashboard and check whether Mira found a switch for that app. Some apps run
a separate menu helper. Mira checks the helper, the switch that lists it and the enclosing app. If there is no
clear match, it leaves the switch alone. Manage system items directly in **System Settings → Menu Bar**.

## Windows

| Shortcut | First press | Press again |
|---|---|---|
| `⌃⌥←` / `⌃⌥→` | Left or right half | Moves to the display on that side |
| `⌃⌥↑` / `⌃⌥↓` | Top or bottom half | Moves to the display above or below |
| `⌃⌥↩` | Fills the screen | Restores the window |
| `⌃⌥L` | Left side of this display | Stays there |

Mira's window has a switch to use `⇧⌘` instead. That takes over text selection with `⇧⌘←` and `⇧⌘→` in every app.

Moving other apps' windows needs permission. On macOS 27.3 and later it is under System Settings → Privacy &
Security → System & App Protection Override. On earlier versions it is under Accessibility.

## Mouse

On any mouse, choose what the two side buttons and the thumb wheel do, and reverse either wheel without changing the
trackpad. Smooth scrolling, with its own speed and glide, is off until you turn it on.

Mira also supports these controls on compatible Logitech mice connected over Bluetooth. The MX Master 2S has been tested.

- battery level
- pointer speed
- click, free spin and automatic switching modes for the main wheel, plus the speed at which it switches
- the thumb button, with a separate action for pressing it and for holding it and moving in each direction
- the button behind the wheel

Buttons can go back and forward, open Mission Control, switch Spaces, move windows, control sound, copy, paste and more.
Quit Logi Options+ first if you have it, because both apps would control the same buttons. Logitech's USB receivers,
Flow and per-app settings are not supported.

This needs the same permission as windows. On macOS 27.3 and later choose **Override System Protections**, because
**Choose Apps** doesn't cover mouse events.

## Files

- **`⌘X` and `⌘V` in Finder** move files. Finder does the moving, so nothing happens until you paste and `⌘Z` undoes it.
- **The shelf** appears when you drag a file, or with `⌃⌥S`. Park files, links and text on it, then drag them out later.
  It only remembers where files are, and it empties when Mira quits.

## Tools

- **Color picker** copies the color as a hex code.
- **Clean keyboard** ignores key presses until you click Unlock, for five minutes at most.

## Dictation

Hold right `⌥`, speak, then let go. The text is typed where the cursor is. With no cursor, it stays on screen with a
Copy button. Turn it on in Mira's window, where you can also choose right `⌘` or `fn`, the speech model and the
language. It needs the microphone and the same permission as windows.

- **Apple** is the speech model built into macOS 26 and later. macOS downloads a language the first time you choose it,
  if it isn't there yet.
- **[TinyASR](https://github.com/dkaraush/tinyasr)** (Apache 2.0) is a small open model, here for English and Tamil. It is
  only included if [Rust](https://rustup.rs) is installed when you run `install.sh`, which downloads about 75 MB for it.
- Both run on this Mac.
- With Apple Intelligence on, "um", repeats and false starts are taken out. If the result does anything but remove words
  and change punctuation, Mira uses what you said instead.
- The clipboard isn't touched, sound isn't saved, and what you said isn't logged. **Copy Last Dictation** in the menu bar
  menu works until Mira quits.
- One recording can be up to five minutes long. Holding the key with any other key cancels it.

## Sound and energy

Switch the sound output, mute the microphone (if it has a mute switch), and keep the Mac awake until you turn it off
or quit Mira. No permission needed.

## Displays

Put the external display on any side of the built-in one, choose the main display, or save the current arrangement
and apply it later. Brightness works for the built-in display and one external display that accepts DDC commands. This
needs no permission.

- Layouts store position, resolution and refresh rate. They only apply when the same displays are connected.
- Placing a display and choosing the main one need the built-in display and exactly one external display.
- Mirrored displays, and identical displays that report the same serial number, are not supported.
- Rotation is checked but not changed.

Layouts are kept in `~/.config/mira/layouts`.

## Something not working?

Mira writes what each shortcut and mouse button did to `~/Library/Logs/Mira.log`. The log stays on your Mac.

## Tests

```
swift test
```

## License

MIT, see [LICENSE](../LICENSE).
