# Notchkin

**An animated notch for Windows that holds a real app.**

![Opening the notch, resizing it by a corner and changing its colour in settings](docs/demo.gif)

Notchkin sits at the top of your screen as a small pill with a character called Pip. Click it and your
actual app window unfolds out of it. It starts with Claude Desktop, and you can pick any other
open app instead. It moves the real window, so you keep your account, history and settings.

> The demo uses a blank stand-in window instead of a real app.

## Install

1. Download `Notchkin.exe` from [Releases](../../releases/latest) and run it.
2. Windows may say "Windows protected your PC", because the file isn't code-signed. If you're happy to
   continue, choose **More info > Run anyway**. Some antivirus tools also flag AutoHotkey programs.

3. Say **Yes** when it offers to install. Notchkin then lives with your apps, with an icon on the desktop
   and in the Start menu, and the file you downloaded can be deleted. It needs no administrator rights.
   Say **No** to run it from where it is; right-click the notch > **Install on this PC** if you change your mind.

To remove it, use **Settings > Apps > Installed apps** in Windows, like any other app.

To avoid the exe, install [AutoHotkey v2](https://www.autohotkey.com) and double-click `notchkin.ahk`.
It's the same program, and you can read all of it first.

## Use

| Do this | To |
|---|---|
| Click the notch, or **Ctrl+Shift+Space** | Open or close the app |
| Select text anywhere, then **Ctrl+Alt+Q** | Open the app with that text pasted in, not sent |
| Drag a file onto the notch and hold | Open the app so you can drop the file in |
| Click another app | Close it (use the pin to keep it open) |
| Rest the mouse at the top centre of the screen | Bring the notch back when it's hidden |
| Drag the bottom, a side or a corner | Resize the app, with the size shown as you drag |
| Double-click the header | Stretch to full height, or go back |
| Click the sliders icon, or right-click > **Settings** | Change everything below |

The notch slides away behind full-screen and maximized windows, takes on the app's background colour,
keeps the app off the taskbar while it's inside, and returns you to your previous window when it closes.
Quitting puts the app's window back where it was.

## Settings

- **Look:** any colour, notch size, left / centre / right position, animation speed, resting opacity,
  blending into the app's colour, and the clock.
- **Behaviour:** exact app size, when the notch hides (never, full screen, or maximized too), open on hover and its delay, closing when you click
  away, returning to your last window, following the mouse between monitors, opening the notch in place of
  Claude's own quick-entry box, naps, starting with Windows, and automatic updates.
- **Shortcuts:** click one and press the keys you want.
- **App:** choose which open app lives in the notch. Each app remembers its own size.

## Good to know

- **Games:** some anti-cheat systems object to AutoHotkey programs. Quit Notchkin before you play.
- **Admin apps:** Windows doesn't let a normal program move a window that runs as administrator.
- **Microsoft Store apps** that share the `ApplicationFrameHost` process can't be picked yet.
- **Several monitors:** the notch follows your mouse. This is new, so please report problems.

## Privacy

Notchkin sends nothing about you anywhere. Once a day it asks GitHub for the address of its newest
release, and when there is one it downloads it from this repository and restarts itself. Turn that off
with **Update automatically** in Settings and it makes no network requests at all. It reads the clipboard only when you press Ctrl+Alt+Q, then restores
it. Settings are stored in `%APPDATA%\Notchkin\settings.ini`. The full text is in [PRIVACY.md](PRIVACY.md).

## Develop

Everything is in `notchkin.ahk`. The tests drive a real copy with the mouse and keyboard, so leave the
computer alone while they run:

```powershell
tests\run.ps1 "C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe"
```

Bug reports and pull requests are welcome.

## Similar projects

- [WTQ](https://github.com/flyingpie/windows-terminal-quake): Quake-style drop-down for almost any app
- [Coucou](https://github.com/Louis-CFM/coucou): a notch companion that follows AI coding agents

## Licence

[MIT](LICENSE). Notchkin is an independent project and is not affiliated with or endorsed by Anthropic.
Claude is a trademark of Anthropic, PBC.
