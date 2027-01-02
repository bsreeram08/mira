<p align="center">
  <img src="Resources/icon.png" width="96" alt="">
</p>

<h1 align="center">Mira</h1>

<p align="center">
  A Mac menu bar app for managing windows, displays, files, mouse controls and dictation.
</p>

<p align="center">
  <a href="docs/guide.md#install">Install</a> ·
  <a href="docs/guide.md#windows">Keyboard shortcuts</a> ·
  <a href="docs/guide.md">User guide</a>
</p>

## Clear space in your menu bar

<img align="right" src="docs/images/dashboard.png" width="330" alt="Mira dashboard with five sample apps, CPU and network graphs, memory use and storage">

**Find an app by name.** When the menu bar fills up, group supported third-party icons under Mira. Type a few letters and press Return to open the menu you need.

**Check what your Mac is doing.** See CPU load, memory use, disk space and upload and download speeds while you wait for a build, a file transfer or a backup.

**Keep everyday controls close.** Right-click Mira to switch audio output, mute a supported microphone, keep the Mac awake or open the file shelf.

Grouping is optional on macOS 27 and later. Choose **Restore Icons** or quit Mira to bring the icons back.

<br clear="right">

## Arrange your workspace

Press **⌃⌥←** to put the current window on the left half of the screen. Press it again to move the window to the display on the left. Use **⌃⌥↩** to fill the screen and press it again to restore the previous size.

<p align="center">
  <img src="docs/images/windows.png" width="680" alt="Mira window shortcuts showing what happens on the first and second press">
</p>

| Feature | When it helps |
| --- | --- |
| **Display layouts** | Save the position, resolution and refresh rate of your displays. Reapply the layout when you reconnect at your desk. |
| **Mouse controls** | Map side buttons to Back and Forward, adjust scrolling and reverse a mouse wheel while keeping trackpad behavior unchanged. |
| **Logitech controls** | Check battery level and adjust pointer speed, wheel modes and thumb gestures on supported Bluetooth mice. |
| **File shelf** | Press **⌃⌥S** to park files, links or text while you find the destination. Drag them out when you’re ready. |
| **Finder cut and paste** | Move files with **⌘X** and **⌘V**. Finder handles the move, so **⌘Z** can undo it. |
| **On-device dictation** | Hold **right ⌥** to speak and release to type. If there’s no text field, copy the transcript from Mira. |
| **Color picker** | Sample a color anywhere on screen and paste its hex value into a design or stylesheet. |
| **Keyboard cleaning** | Temporarily block key presses while wiping the keyboard. It unlocks automatically after five minutes. |

## Choose what opens on click

Keep the standard controls or open the dashboard by default. Preview live readings under **Menu Bar** before changing anything.

<p align="center">
  <img src="docs/images/menuBar.png" width="680" alt="Menu Bar settings with separate switches for the Mira icon, dashboard and app grouping">
</p>

<sub>Dashboard screenshots use sample apps and readings.</sub>

## Install

With Xcode on macOS 13 or later, run the following from the project folder.

```sh
./install.sh
```

Mira installs in `~/Applications` and opens automatically. See the [user guide](docs/guide.md) for permissions, supported devices and speech models.

[MIT license](LICENSE)
