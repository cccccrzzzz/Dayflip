<p align="center">
  <img src="Docs/Screenshots/icon.png" width="96" height="96" alt="Dayflip app icon">
</p>

<h1 align="center">Dayflip</h1>

<p align="center">
  <a href="README.md" lang="zh-Hans">简体中文</a> · <strong>English</strong>
</p>

<p align="center">
  <strong>A calendar in your menu bar. A flip clock when your Mac is idle.</strong><br>
  macOS 13+ · Apple Silicon · Swift / AppKit · <a href="LICENSE">MIT</a>
</p>

<p align="center">
  <a href="https://github.com/cccccrzzzz/Dayflip/releases/latest">Download the latest release</a> ·
  <a href="#installation">Homebrew</a> ·
  <a href="#thirteen-clock-faces">Thirteen clock faces</a> ·
  <a href="#keyboard-shortcuts">Shortcuts</a>
</p>

<p align="center">
  <a href="Docs/Screenshots/classic.png"><img src="Docs/Screenshots/classic.png" alt="Classic at 09:41, with bold white digits on two dark split-flap panels" width="560"></a><br>
  <strong>Classic</strong> · The cards flip down the middle as each minute turns.
</p>

## Installation

The release build runs on **Apple Silicon Macs with macOS 13 or later**. The app menus are currently in Simplified Chinese. This guide includes the labels you’ll see on screen.

With [Homebrew](https://brew.sh/), run these commands in Terminal.

```sh
brew install --cask cccccrzzzz/tap/dayflip
open -a Dayflip
```

You can also download the ZIP ending in `macOS-arm64.zip` from [GitHub Releases](https://github.com/cccccrzzzz/Dayflip/releases/latest). Unzip it and drag `Dayflip.app` into Applications.

> [!NOTE]
> The release is ad hoc signed and has not been notarized by Apple. If macOS can’t verify the developer, check the download source and SHA-256 checksum before proceeding. If you trust the app, follow [Apple’s instructions](https://support.apple.com/en-us/102445) to select **Open Anyway** in **System Settings → Privacy & Security**.

## First steps

Look for today’s day number on the right side of the menu bar. If you can’t see the icon, open Dayflip again to bring up its menu. Dayflip doesn’t add itself to Login Items, so you’ll need to reopen it after restarting your Mac.

- **Click the day number** and choose **打开全屏时钟** (Open Full-Screen Clock). Use `←` and `→` to browse faces. Hold Space to see the month and day, then release it to return to the time. Move the pointer to dismiss the clock.
- **Hover over the day number** to see this month’s calendar. Point to any date to see its Chinese lunar date in the upper-right corner. Option-click the menu bar icon to copy today’s date in `YYYY-MM-DD` format.
- **Leave your Mac idle for five minutes** and the clock appears on all displays. Move the pointer, click, scroll, or press a key to dismiss it. Use **空闲后显示** (Show When Idle) to change the delay or choose **从不** (Never). For a temporary break, choose **暂停自动显示 1 小时** (Pause for One Hour).

## Thirteen clock faces

[Classic](Docs/Screenshots/classic.png), shown above, is the default. All thirteen previews show **09:41** so you can compare the digits. Click any image to see it at full size. Dayflip remembers your last choice for both manual and idle display.

<table>
  <tr>
    <td width="50%" align="center">
      <a href="Docs/Screenshots/ghost.png"><img src="Docs/Screenshots/ghost.png" alt="Ghost, white digits floating on a black background"></a>
      <br><strong>Ghost</strong><br>Borderless digits fade into one another.
    </td>
    <td width="50%" align="center">
      <a href="Docs/Screenshots/mono.png"><img src="Docs/Screenshots/mono.png" alt="Mono, fine black numerals and a colon on white"></a>
      <br><strong>Mono</strong><br>Digits and separators glide together.
    </td>
  </tr>
  <tr>
    <td align="center">
      <a href="Docs/Screenshots/departures.png"><img src="Docs/Screenshots/departures.png" alt="Departures, four separate cards like an airport departure board"></a>
      <br><strong>Departures</strong><br>Only the digits that change flip over.
    </td>
    <td align="center">
      <a href="Docs/Screenshots/studio.png"><img src="Docs/Screenshots/studio.png" alt="Studio, graphite panels with metal hinges"></a>
      <br><strong>Studio</strong><br>Each card bounces slightly as it lands.
    </td>
  </tr>
  <tr>
    <td align="center">
      <a href="Docs/Screenshots/matrix.png"><img src="Docs/Screenshots/matrix.png" alt="Matrix, a grid of glowing amber dots"></a>
      <br><strong>Matrix</strong><br>A sweep of amber light reveals each digit.
    </td>
    <td align="center">
      <a href="Docs/Screenshots/pixel.png"><img src="Docs/Screenshots/pixel.png" alt="Pixel, mint-green block digits with stepped shadows"></a>
      <br><strong>Pixel</strong><br>Pixels scatter and reassemble into new digits.
    </td>
  </tr>
  <tr>
    <td align="center">
      <a href="Docs/Screenshots/glass.png"><img src="Docs/Screenshots/glass.png" alt="Translucent numerals on blue and violet waves"></a>
      <br><strong>Glass</strong><br>Liquid Glass refracts the background through the digits
    </td>
    <td align="center">
      <a href="Docs/Screenshots/braun.png"><img src="Docs/Screenshots/braun.png" alt="Ivory dial with black hands and a yellow second hand"></a>
      <br><strong>Braun</strong><br>A ticking yellow second hand and a date dial on Space
    </td>
  </tr>
  <tr>
    <td align="center">
      <a href="Docs/Screenshots/terminal.png"><img src="Docs/Screenshots/terminal.png" alt="Green monospaced digits and a block cursor on black"></a>
      <br><strong>Terminal</strong><br>Digits type in beside a blinking cursor
    </td>
    <td align="center">
      <a href="Docs/Screenshots/nixie.png"><img src="Docs/Screenshots/nixie.png" alt="Four orange wire digits in glass tubes"></a>
      <br><strong>Nixie</strong><br>Only the tubes that change light up again
    </td>
  </tr>
  <tr>
    <td align="center">
      <a href="Docs/Screenshots/word.png"><img src="Docs/Screenshots/word.png" alt="Chinese time in black ink with a vermilion seal"></a>
      <br><strong>Word</strong><br>Chinese phrases and a seal for the traditional two-hour period
    </td>
    <td align="center">
      <a href="Docs/Screenshots/metro.png"><img src="Docs/Screenshots/metro.png" alt="Times Square sign with route symbols and a bold arrow"></a>
      <br><strong>NYC Metro</strong><br>A subway sign showing your Mac’s local time
    </td>
  </tr>
</table>

Glass uses native Liquid Glass on macOS 26 and later. Earlier releases use translucent vector numerals. With Reduce Transparency enabled, the digits are nearly opaque. Reduce Motion disables the ticking second hand and blinking cursor.

## Keyboard shortcuts

These shortcuts work when you **open the clock manually**. You can also right-click the clock face for display options. When the clock appears automatically, pressing a key dismisses it.

| Action | Shortcut |
| --- | --- |
| Previous or next face | `←` / `→` |
| Show the month and day briefly | Hold Space in full screen |
| Switch between a single window and full screen on all displays | `F` or double-click the clock |
| Toggle 12- and 24-hour time | `H` |
| Enlarge, shrink, or reset the clock | `=` / `-` / `0` |
| Dismiss the full-screen clock | `Esc` or move the pointer |
| Close the clock and keep the menu bar icon | `⌘W` |
| Quit Dayflip | `⌘Q` |

## Display and privacy

- **Time and size.** Dayflip defaults to 24-hour time. Drag **时钟大小** (Clock Size) to preview 15 sizes across your displays. Night dimming runs from 22:00 to 07:00 by default. It dims the clock face without changing your display’s hardware brightness.
- **Lock and sleep.** Dayflip respects macOS lock and sleep settings. If your display goes dark first, choose an idle delay shorter than the time before your Mac locks or turns off its display. Video playback can delay the clock.
- **Privacy.** Idle detection checks how long it has been since your last input. The calendar calculates dates locally. Neither feature needs your keystrokes or calendar events. Dayflip writes to the clipboard only when you Option-click the day number.

## Build from source

With Xcode and Swift 6 installed, run these commands from the repository root. The build produces `dist/Dayflip.app`.

```sh
swift test
./Scripts/build.sh
```

To regenerate the gallery, run [`./Scripts/screenshots.sh`](Scripts/screenshots.sh). The [development notes](Docs/Development.md) (in Chinese) cover multi-display layout, animations, and timekeeping. To [report a problem](https://github.com/cccccrzzzz/Dayflip/issues), include your macOS version, the clock face, and steps to reproduce it.

## License

Dayflip is available under the [MIT License](LICENSE). Copyright © 2026 RuiziChen.

---

[More Mac apps and Homebrew installation instructions](https://github.com/cccccrzzzz/homebrew-tap)
