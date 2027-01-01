# Microsoft Store

`package.ps1` turns the compiled exe into `Notchkin.msix`. CI builds a test copy on every
pull request. The same exe notices it is inside a package and then leaves installing,
updating and removing to Windows.

## Submitting (by a person, not CI)

1. Sign up at https://storedeveloper.microsoft.com as an individual (free; ID and selfie).
   Choose the publisher name with care: the public sees it.
2. Reserve the name **Notchkin**.
3. Copy the three values under **Product management > Product identity** and run
   `store\package.ps1 -Exe Notchkin.exe -Name <Package/Identity/Name> -Publisher <Package/Identity/Publisher> -PublisherName <PublisherDisplayName>`
4. In the submission:
   - Privacy policy URL: https://github.com/LOUSHIABBAS/notchkin/blob/main/PRIVACY.md
   - Why `runFullTrust`: "Notchkin is a Win32 desktop program. It draws an always-on-top notch,
     registers global shortcuts, and moves and resizes the window the user chose to keep in it."
   - Description: say it is independent and not affiliated with Anthropic.
   - Screenshots: at least one real one from Windows.

## Check by hand before submitting

CI only proves the package starts without asking to install itself. On a real PC, check the
shortcuts, opening Claude in the notch, dragging a file on, and that Notchkin appears under
Settings > Apps > Startup.
