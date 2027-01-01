; Drives a running Notchkin with real mouse and keyboard input and checks the result.
; Writes results.txt next to this file; the last line is PASS or FAIL.
#Requires AutoHotkey v2.0
#NoTrayIcon
CoordMode("Mouse", "Screen")
DetectHiddenWindows(true)
global failed := 0
OnError((e, *) => (Log("ERROR " e.Message " (line " e.Line ")"), Log("FAIL"), ExitApp(1)))

STANDIN := "Claude ahk_class Chrome_WidgetWin_1"
NOTES := "Notes ahk_class NotesStandin"
NOTCH := "Notchkin ahk_class AutoHotkeyGUI"
mid := A_ScreenWidth // 2

Log(s) => FileAppend(s "`n", A_ScriptDir "\results.txt")
Shown(win) => DllCall("IsWindowVisible", "Ptr", WinExist(win)) != 0
Check(name, ok) {
    global failed
    failed += !ok
    if !ok {
        WinGetPos(&x, &y, &w, &h, STANDIN), WinGetPos(&a, &b, &c, &d, NOTCH)
        name .= "  [app " Shown(STANDIN) " " x "," y " " w "x" h " | notch " Shown(NOTCH) " " a "," b " " c "x" d "]"
    }
    Log((ok ? "ok    " : "FAILED ") name)
}
AppAt(w, h) {
    WinGetPos(&x, , &aw, &ah, STANDIN)
    return Shown(STANDIN) && Abs(aw - w) < 2 && Abs(ah - h) < 2 && Abs(x + aw / 2 - mid) < 2
}
NotchWidth() {
    WinGetPos(, , &w, , NOTCH)
    return w
}

; Click an item in whichever pop-up menu contains it.
ClickItem(label) {
    for win in WinGetList("ahk_class #32768") {
        if !DllCall("IsWindowVisible", "Ptr", win)
            continue
        handle := SendMessage(0x1E1, 0, 0, , win)
        Loop DllCall("GetMenuItemCount", "Ptr", handle) {
            text := Buffer(400, 0), rc := Buffer(16, 0)
            DllCall("GetMenuString", "Ptr", handle, "UInt", A_Index - 1, "Ptr", text, "Int", 199, "UInt", 0x400)
            if (StrGet(text) != label)
                continue
            DllCall("GetMenuItemRect", "Ptr", 0, "Ptr", handle, "UInt", A_Index - 1, "Ptr", rc)
            Click((NumGet(rc, 0, "Int") + NumGet(rc, 8, "Int")) // 2, (NumGet(rc, 4, "Int") + NumGet(rc, 12, "Int")) // 2)
            Sleep(700)
            return true
        }
    }
    Log("       menu item not found: " label)
    return false
}

MouseMove(100, A_ScreenHeight - 60)
other := Gui(, "Other"), other.Show("x20 y" A_ScreenHeight - 200 " w200 h60")
WinActivate(other.Hwnd)
Sleep(2500)
if Shown(STANDIN) && NotchWidth() > 400              ; the stand-in had focus at launch
    WinActivate(other.Hwnd), Sleep(1500)
Check("starts as a small pill", Shown(NOTCH) && NotchWidth() < 250)

MouseMove(mid, 15), Sleep(1000)
Check("hover shows the card", NotchWidth() > 300)
Click(), Sleep(2000)
Check("click opens the app", AppAt(700, 500))
MouseMove(100, A_ScreenHeight - 60)
WinMove(, , 620, 440, STANDIN), Sleep(1500)
Check("notch refits after a resize", AppAt(620, 440))
WinActivate(other.Hwnd), Sleep(1800)
Check("clicking away closes it", !Shown(STANDIN) && NotchWidth() < 250)
Send("^+{Space}"), Sleep(1800)
Check("shortcut opens it at the remembered size", AppAt(620, 440))

; Resize by the bottom edge and by a corner. The width changes on both sides at once.
Drag(x, y, dx, dy) {
    MouseMove(x, y), Sleep(400), Click("Down"), Sleep(250)
    MouseMove(x + dx, y + dy, 20), Sleep(400), Click("Up"), Sleep(700)
}
Drag(mid, 491, 0, 60)
Check("dragging the bottom edge makes it taller", AppAt(620, 500))
Drag(mid + 312, 551, 40, -60)
Check("dragging a corner changes both, centred", AppAt(700, 440))
Drag(mid + 354, 300, -40, 0)
Check("dragging the side changes the width", AppAt(620, 440))
MouseMove(mid, 21), Sleep(300), Click(2), Sleep(900)
WinGetPos(, , , &tall, STANDIN)
Click(2), Sleep(900)
Check("double-clicking the header stretches and restores it", tall > 600 && AppAt(620, 440))

Setting(key) => IniRead((EnvGet("NOTCHKIN_DIR") || A_ScriptDir) "\settings.ini", "Notchkin", key, "")
MouseMove(mid + 230, 21), Sleep(300), Click(), Sleep(1800)
Check("the settings button swaps the app for the panel", !Shown(STANDIN) && Abs(NotchWidth() - 470) < 40)
MouseMove(mid + 193, 381), Sleep(200), Click(), Sleep(400)
Check("a switch in the panel is saved", Setting("showClock") = "0")
Click(), Sleep(400)
MouseMove(mid + 186, 28), Sleep(200), Click(), Sleep(1500)
Check("Done closes the panel", NotchWidth() < 400)
MouseMove(100, A_ScreenHeight - 60), Sleep(500)
WinActivate(other.Hwnd), Sleep(500), Send("^+{Space}"), Sleep(1800)

Send("^+{Space}"), Sleep(1500)
Check("shortcut closes it", !Shown(STANDIN))
Check("focus goes back to the previous app", WinActive(other.Hwnd))

; The settings button works while the notch is still unfolding, instead of folding it back up.
MouseMove(mid, 15), Sleep(1000), Click(), Sleep(450)
MouseMove(mid + 230, 21, 0), Click(), Sleep(1800)
Check("settings can be clicked straight after opening", !Shown(STANDIN) && Abs(NotchWidth() - 470) < 40)
MouseMove(mid + 186, 28), Sleep(200), Click(), Sleep(1500)
MouseMove(100, A_ScreenHeight - 60), Sleep(500)

; Claude's small quick-entry box (its tray icon opens it) is swapped for the notch.
QUICK := "Quick ahk_class Chrome_WidgetWin_1"
Run('"' A_ScriptDir '\claude.exe" "' A_ScriptDir '\standin.ahk" Chrome_WidgetWin_1 Quick 300 0x202020 quick', , , &quickPid)
WinWait(QUICK, , 5), Sleep(600)
if Shown(QUICK)
    WinActivate(QUICK)
Sleep(2200)
Check("Claude's quick entry opens the notch instead", AppAt(620, 440) && !Shown(QUICK) && FileExist(A_ScriptDir "\esc.txt"))
ProcessClose(quickPid)
WinActivate(other.Hwnd), Sleep(1800)
Check("and the notch closes again afterwards", !Shown(STANDIN) && NotchWidth() < 250)

field := other.Add("Edit", "x5 y5 w180", "hello from the test")
WinActivate(other.Hwnd), field.Focus(), Sleep(200)
A_Clipboard := "keep me"
Send("^a"), Sleep(100), Send("^!q"), Sleep(3200)
Check("ask shortcut opens the app", Shown(STANDIN))
Check("selected text is pasted", FileExist(A_ScriptDir "\pasted.txt") && FileRead(A_ScriptDir "\pasted.txt") = "hello from the test")
Check("clipboard is left as it was", A_Clipboard = "keep me")
WinActivate(other.Hwnd), Sleep(1800)

; Drag something onto the notch and hold it there.
MouseMove(mid - 300, 400), Click("Down"), Sleep(200)
MouseMove(mid, 12, 10), Sleep(2600)
Check("holding a drag over the notch opens the app", Shown(STANDIN))
Click("Up"), Sleep(300), MouseMove(100, A_ScreenHeight - 60)
WinActivate(other.Hwnd), Sleep(1800)

; Put a different app in the notch through the menu. Wine cannot read the menu of
; another process, so this part only runs on Windows.
if DllCall("GetProcAddress", "Ptr", DllCall("GetModuleHandle", "Str", "ntdll", "Ptr"), "AStr", "wine_get_version", "Ptr") {
    Log("skip  app switching (running under Wine)")
} else {
    MouseMove(mid, 12), Sleep(700), Click("Right"), Sleep(900)
    ClickItem("App in the notch"), ClickItem("Notes"), MouseMove(100, A_ScreenHeight - 60), Sleep(2200)
    Check("switching apps opens the new one", Shown(NOTES) && NotchWidth() > 400)
    WinGetPos(&x, &y, &w, &h, STANDIN)
    Check("and gives the old window back", Shown(STANDIN) && x = 60 && y = 200 && w = 600 && h = 400)
    MouseMove(mid, 12), Sleep(400), Click("Right"), Sleep(900)
    ClickItem("App in the notch"), ClickItem("Claude"), MouseMove(100, A_ScreenHeight - 60), Sleep(2200)
    Check("switching back works", AppAt(620, 440) && Shown(NOTES))
}

; Choose when to hide in the panel: 2 is full screen only, 3 is maximized windows as well.
PickHiding(n) {
    Send("^+{Space}"), Sleep(1800)
    WinGetPos(, , &w, , STANDIN)
    MouseMove(mid + (w + 16) // 2 - 88, 21), Sleep(300), Click(), Sleep(1800)
    MouseMove(mid - 54, 72), Sleep(200), Click(), Sleep(900)
    MouseMove(mid - 85 + (2 * n - 1) * 50, 196), Sleep(200), Click(), Sleep(400)
    MouseMove(mid + 186, 28), Sleep(200), Click(), Sleep(1000)
    MouseMove(100, A_ScreenHeight - 60), Sleep(600)
}
; A maximized window without the usual title bar, as Discord, Spotify and others have.
OwnTitleBar() {
    window := Gui("+Resize", "Own title bar"), window.Show("Maximize"), Sleep(300)
    WinSetStyle("-0xC00000", window.Hwnd)
    MonitorGetWorkArea(, , , , &bottom)
    if (bottom = A_ScreenHeight)             ; no taskbar in the way: maximized windows spill over every edge
        WinMove(-8, -8, A_ScreenWidth + 16, A_ScreenHeight + 16, window.Hwnd)
    if (WinGetMinMax(window.Hwnd) != 1)
        Log("       test window is not maximized")
    return window
}

WinActivate(other.Hwnd), Sleep(1800)                  ; the notch is still open after switching apps
PickHiding(2)
Check("hiding only for full screen is saved", Setting("hideBehind") = "full")
big := OwnTitleBar()
WinActivate(big.Hwnd), Sleep(1300)
Check("then a maximized window leaves the notch alone", Shown(NOTCH))
big.Destroy()
video := Gui(, "Full screen, title bar flag kept"), video.Show("x0 y0 w400 h300")
WinMove(-10, -40, A_ScreenWidth + 20, A_ScreenHeight + 60, video.Hwnd)
WinActivate(video.Hwnd), Sleep(1300)
Check("and a full-screen app with a title bar flag hides it", !Shown(NOTCH))
video.Destroy(), WinActivate(other.Hwnd), Sleep(1000)
PickHiding(3)
big := OwnTitleBar()
WinActivate(big.Hwnd), Sleep(1300)
Check("maximized too: a maximized window hides it", !Shown(NOTCH))
big.Destroy(), WinActivate(other.Hwnd), Sleep(1000)

WinActivate(other.Hwnd)
full := Gui("-Caption", "Full"), full.Show("x0 y0 w" A_ScreenWidth " h" A_ScreenHeight)
WinActivate(full.Hwnd), Sleep(1300)
Check("hides behind a full-screen app", !Shown(NOTCH))
MouseMove(mid, 0), Sleep(1000)
Check("mouse at the top centre brings it back", Shown(NOTCH))
MouseMove(mid, A_ScreenHeight - 60), Sleep(1600)
Check("and it hides again", !Shown(NOTCH))
full.Destroy(), WinActivate(other.Hwnd), Sleep(1000)
Check("returns after full screen", Shown(NOTCH))

; A newer release is fetched and swapped in. The feed names a version and a local file,
; so nothing goes online. It needs the menu, which Wine cannot read.
if !DllCall("GetProcAddress", "Ptr", DllCall("GetModuleHandle", "Str", "ntdll", "Ptr"), "AStr", "wine_get_version", "Ptr") {
    FileCopy(A_ScriptDir "\notchkin.ahk", A_ScriptDir "\fresh.ahk", true)
    FileAppend("99.0`n" A_ScriptDir "\fresh.ahk", A_ScriptDir "\feed.txt")
    MouseMove(mid, 12), Sleep(700), Click("Right"), Sleep(900)
    clicked := ClickItem("Check for updates"), MouseMove(100, A_ScreenHeight - 60), Sleep(8000)
    FileDelete(A_ScriptDir "\feed.txt")
    if (Setting("lastUpdate") != "99.0")
        Log("       update: feed " EnvGet("NOTCHKIN_UPDATE_FEED") " | last [" Setting("lastUpdate") "] | problem [" Setting("updateProblem") "] clicked [" clicked "] stage [" Setting("updateStage") "]")
    try Log(FileRead(A_ScriptDir "\trace.txt"))
    Check("an update is installed and Notchkin restarts", Setting("lastUpdate") = "99.0" && Shown(NOTCH)
        && !FileExist(A_ScriptDir "\notchkin.ahk.new"))
    Sleep(5000)                                       ; let its "Updated" message pass
}

; Starting another copy under a different name must replace the first one.
Copies() {
    found := []
    for id in WinGetList("ahk_class AutoHotkey")
        if (WinGetTitle(id) ~= "i)\\(claude-notch|notchkin)[^\\]*\.ahk")
            found.Push(id)
    return found
}
FileCopy(A_ScriptDir "\notchkin.ahk", A_ScriptDir "\claude-notch (1).ahk", true)
Run('"' A_AhkPath '" "' A_ScriptDir '\claude-notch (1).ahk"'), Sleep(3500)
Check("a second copy replaces the first", Copies().Length = 1 && InStr(WinGetTitle(Copies()[1]), "(1)"))

for id in Copies()
    PostMessage(0x111, 65405, 0, , id)
Sleep(1200)
WinGetPos(&x, &y, &w, &h, STANDIN)
Check("quitting restores the window", Shown(STANDIN) && x = 60 && y = 200 && w = 600 && h = 400 && !(WinGetExStyle(STANDIN) & 8))
Log(failed ? "FAIL" : "PASS")
ExitApp(failed ? 1 : 0)
