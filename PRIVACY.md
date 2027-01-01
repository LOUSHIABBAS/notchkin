# Notchkin privacy policy

Effective January 1, 2027.

Notchkin is a free, open-source program that runs on your own PC. Its developer receives no
information about you: there are no accounts, analytics, advertising or crash reports.

## What it uses on your PC

- **Open windows:** their titles, program names and positions, so it can list apps and move the
  one you chose into the notch. It reads the colour of one pixel of that app to match it.
- **Mouse and keyboard:** the pointer position and mouse button, and your shortcuts. It reads
  other key presses only while you are recording a new shortcut in Settings.
- **Clipboard:** when you press the "ask about selected text" shortcut (Ctrl+Alt+Q by default),
  it copies your selection, pastes it into the app in the notch, and puts your clipboard back.
  Windows clipboard history, if you turned it on, may keep its own copy.

None of this is sent to the developer.

## What it stores

Your settings, including the name and location of the app you put in the notch, in
`settings.ini` in your Windows app-data folder. Uninstalling removes it.

## Network

- **Microsoft Store version:** Notchkin makes no network requests. Microsoft handles downloads
  and updates under its own privacy statement.
- **Version downloaded from GitHub:** once a day it asks GitHub for the newest release and
  downloads it if there is one. GitHub sees the request, including your IP address, under
  [GitHub's privacy statement](https://docs.github.com/en/site-policy/privacy-policies/github-general-privacy-statement).
  Turn off **Update automatically** in Settings to stop it.

The app you keep in the notch (for example Claude) has its own privacy policy, and what you
type or paste into it goes to that app's maker.

## Questions

Open an issue at https://github.com/LOUSHIABBAS/notchkin/issues (issues are public).
