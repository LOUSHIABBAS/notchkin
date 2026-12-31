; Notchkin - an animated notch for Windows that holds a real app window.
; https://www.autohotkey.com (v2) is needed to run this file directly.
; Right-click the notch for every setting. MIT licence.
#Requires AutoHotkey v2.0 64-bit
#SingleInstance Force
#NoTrayIcon

global SETTINGS := (EnvGet("NOTCHKIN_DIR") || A_AppData "\Notchkin") "\settings.ini"
global PALETTE := Map("Periwinkle", 0x7C8CF8, "Coral", 0xE0795A, "Mint", 0x4FC3A1, "Sunflower", 0xF2B84B, "Rose", 0xEC7FA9)

; Options, loaded from settings.ini and saved whenever one changes.
global O := {
    keys: Load("keys", "^+Space"),               ; ^ Ctrl, + Shift, ! Alt, # Win
    askKeys: Load("askKeys", "^!q"),              ; send the selected text to the app
    followMouse: Integer(Load("followMouse", 1)), ; live on whichever monitor the mouse is on
    colour: Integer(Load("colour", 0x7C8CF8)),
    openOnHover: Integer(Load("openOnHover", 0)),
    autoClose: Integer(Load("autoClose", 1)),    ; close when another app is clicked
    hideOnMaximized: Integer(Load("hideOnMaximized", 1)),
    matchApp: Integer(Load("matchApp", 1)),      ; blend into the app's background colour
    clock24: Integer(Load("clock24", 0)),
    sleepAfter: Integer(Load("sleepAfter", 90))  ; seconds until the character naps
}

; The app that lives in the notch.
global CLAUDE_APP := {exe: "claude.exe", name: "Claude", launch: "claude://", cls: "Chrome_WidgetWin_1"}
global App := {
    exe: Load("exe", CLAUDE_APP.exe), name: Load("name", CLAUDE_APP.name),
    launch: Load("launch", CLAUDE_APP.launch), cls: Load("cls", CLAUDE_APP.cls)
}

global EAR := 10, HEADER := 42, FRAME := 8      ; layout, before screen scaling
global DPI := A_ScreenDPI / 96

; Everything that changes while running lives here.
global S := {phase: "pill", since: 0, last: 0, t: 0.0
    , w: 60.0, vw: 0.0, h: 0.0, vh: 0.0          ; animated notch size and speed
    , mx: 22.0, my: 17.0, mr: 9.0                ; character position and radius
    , aIdle: 0.0, aCard: 0.0, aOpen: 0.0, cover: 1.0, glow: 0.0
    , lookX: 0.0, lookY: 0.0, spin: 0.0, blinkAt: 2.0, happyUntil: 0.0, lastFun: 0.0
    , hover: false, hoverSince: 0, wasHover: false, message: "", messageUntil: 0
    , id: 0, original: 0, cw: 0, ch: 0, inset: [0, 0, 0, 0], shown: false
    , pinned: false, awaySince: 0, hidden: false, slowAt: 0, timer: 0
    , tint: [0.0, 0.0, 0.0], tintTo: [0, 0, 0], sampleAt: 0
    , curX: 0.0, curY: 0.0, movedAt: 0.0, rest: false
    , full: false, tuck: false, tuckY: 0.0, topSince: 0.0, peekUntil: 0.0
    , tips: [], previous: 0, paste: "", dragSince: 0.0, monitor: 0, otherSince: 0.0, area: 0, areaAt: 0.0, gentle: false, known: 0}
global G := {bmp: 0, gfx: 0, dc: 0, dib: 0, fonts: Map()}

SetWinDelay(-1)
OnError(Crash)
OnExit(Cleanup)

CloseOlderCopies()
StartGdip()
global Notch := Gui("+AlwaysOnTop -Caption +ToolWindow -DPIScale +E0x08080000", "Notchkin")
Notch.Show("NoActivate x0 y0 w1 h1")
MakeCanvas()

global STARTUP_LINK := A_Startup "\Notchkin.lnk"
global OLD_STARTUP_LINK := A_Startup "\Claude Notch.lnk"       ; from before the rename
if (FileExist(OLD_STARTUP_LINK) || FileExist(STARTUP_LINK)) {
    try FileDelete(OLD_STARTUP_LINK)
    try MakeStartupLink()                                      ; point it at this copy
}

OnMessage(0x201, OnClick)                           ; left button
OnMessage(0x205, (w, l, m, hwnd) => hwnd = Notch.Hwnd ? ShowMenu() : "")
OnMessage(0x7E, (*) => SetTimer(MakeCanvas, -500))  ; screen resolution changed
try {
    Hotkey(O.keys, OnShortcut)
} catch {
    O.keys := "^+Space"
    Hotkey(O.keys, OnShortcut)
}
try Hotkey(O.askKeys, AskAboutSelection)
S.last := Now()
if !Load("welcomed", 0) {
    Save("welcomed", 1)
    ShowTips()
}
Pace(15)

; Two notches would fight over the same window and shortcut, so ask any other copy
; to quit first, whatever its file is called. Quitting restores its window.
CloseOlderCopies() {
    before := A_DetectHiddenWindows
    DetectHiddenWindows(true)
    for id in WinGetList("ahk_class AutoHotkey") {
        try {
            if (id = A_ScriptHwnd || !(WinGetTitle(id) ~= "i)\\(claude-notch|notchkin)[^\\]*\.(ahk|exe)"))
                continue
            pid := WinGetPID(id)
            PostMessage(0x111, 65405, 0, , id)              ; the script's own Exit command
            if ProcessWaitClose(pid, 3)
                ProcessClose(pid)
        }
    }
    DetectHiddenWindows(before)
}

; ==================== Opening and closing ====================

Toggle() {
    switch S.phase {
        case "pill", "closing": Open()
        case "open", "opening": Close()
    }
}

SetPhase(name) {
    S.phase := name
    S.since := S.t
    S.lastFun := S.t
    Pace(15)
}

Open() {
    if !Exists(S.id) {
        S.id := FindApp()
        S.original := 0
    }
    if S.id {
        BeginOpening()
        return
    }
    try {
        Run(App.launch)
        SetPhase("launching")
    } catch {
        Say("Open " App.name " first")
    }
}

BeginOpening() {
    id := S.id
    S.tips := []
    active := WinExist("A")
    if (active != id)
        S.previous := active
    ; Respect "Animation effects: off" in Windows accessibility settings.
    DllCall("SystemParametersInfo", "UInt", 0x1042, "UInt", 0, "Int*", &effects := 1, "UInt", 0)
    S.gentle := !effects
    try {
        if (Visible(id) && WinGetMinMax(id) != 0)
            WinRestore(id)
        if !S.original {
            WinGetPos(&x, &y, &w, &h, id)
            S.original := {x: x, y: y, w: w, h: h}
        }
        DllCall("ShowWindow", "Ptr", id, "Int", 0)
        if !S.cw {
            S.cw := Round(Load(App.exe " width", 860) * DPI)
            S.ch := Round(Load(App.exe " height", 680) * DPI)
        }
        PlaceApp()
    } catch {
        S.id := 0
        Say("Windows won't let me move " App.name)
        return
    }
    S.shown := false
    S.cover := 1.0
    S.awaySince := 0
    S.glow := 1.0
    S.happyUntil := S.t + 1.4
    SetPhase("opening")
}

; Put the app window centred under the header. cw/ch are its visible size;
; inset is the invisible border Windows adds around it.
PlaceApp() {
    M := Area()
    maxW := M.w - 2 * Px(FRAME + EAR), maxH := M.workH - Px(HEADER + FRAME)
    S.cw := Min(S.cw, maxW), S.ch := Min(S.ch, maxH)
    i := S.inset
    x := M.x + (M.w - S.cw) // 2, y := M.y + Px(HEADER)
    WinMove(x - i[1], y - i[2], S.cw + i[1] + i[3], S.ch + i[2] + i[4], S.id)
    WinGetPos(, , &w, &h, S.id)          ; the app may enforce a minimum size
    w -= i[1] + i[3], h -= i[2] + i[4]
    if (w != S.cw || h != S.ch) {
        S.cw := w, S.ch := h
        WinMove(M.x + (M.w - w) // 2 - i[1], y - i[2], , , S.id)
    }
}

; Show the app underneath the solid black panel, ready to be revealed.
ShowApp() {
    DllCall("ShowWindow", "Ptr", S.id, "Int", 5)
    TaskbarButton(false)
    WinSetAlwaysOnTop(1, S.id)
    MeasureInset()
    PlaceApp()
    WinActivate(S.id)
    TaskbarButton(false)
    RaiseNotch()
    S.shown := true
    S.since := S.t
}

MeasureInset() {
    rc := Buffer(16, 0)
    if DllCall("dwmapi\DwmGetWindowAttribute", "Ptr", S.id, "UInt", 9, "Ptr", rc, "UInt", 16, "Int")
        return
    WinGetPos(&x, &y, &w, &h, S.id)
    l := NumGet(rc, 0, "Int"), t := NumGet(rc, 4, "Int"), r := NumGet(rc, 8, "Int"), b := NumGet(rc, 12, "Int")
    found := [l - x, t - y, x + w - r, y + h - b]
    for v in found
        if (v < 0 || v > 40)
            return
    S.inset := found
}

Close() {
    RaiseNotch()
    SetPhase("covering")
}

HideApp() {
    if Exists(S.id) {
        hadFocus := WinActive(S.id)
        DllCall("ShowWindow", "Ptr", S.id, "Int", 0)
        if hadFocus                              ; separate thread, so a slow window can't stall the animation
            SetTimer(ReturnFocus.Bind(S.previous), -1)
        Save(App.exe " width", Round(S.cw / DPI))
        Save(App.exe " height", Round(S.ch / DPI))
    } else {
        S.id := 0
    }
    S.shown := false
}

; Give focus back to whatever you were doing before the notch opened.
ReturnFocus(id) {
    if (Visible(id) && S.phase != "opening")
        try WinActivate(id)
}

TogglePin() {
    S.pinned := !S.pinned
}

; ==================== Menu and settings ====================

Load(key, fallback) => IniRead(SETTINGS, "Notchkin", key, fallback)

Save(key, value) {
    try {
        DirCreate(RegExReplace(SETTINGS, "\\[^\\]+$"))
        IniWrite(value, SETTINGS, "Notchkin", key)
    }
}

OnShortcut(*) => Toggle()

ShowMenu() {
    apps := Menu(), colours := Menu(), sizes := Menu(), m := Menu()
    for size in [["Compact", 620, 520], ["Regular", 860, 680], ["Tall", 760, 900], ["Wide", 1200, 760]]
        sizes.Add(size[1], PickSize.Bind(size[2], size[3]))
    seen := Map(CLAUDE_APP.exe, true)
    apps.Add("Claude", (*) => SwitchApp(CLAUDE_APP, 0))
    for id in WinGetList() {
        try {
            exe := WinGetProcessName(id), title := WinGetTitle(id)
            if (title = "" || seen.Has(StrLower(exe)) || exe = App.exe || !IsAppWindow(id))
                continue
            seen[StrLower(exe)] := true
            name := StrTitle(RegExReplace(exe, "i)\.exe$"))
            found := {exe: exe, name: name, launch: WinGetProcessPath(id), cls: ""}
            apps.Add(name, SwitchApp.Bind(found, id))
        }
    }
    if (App.exe != CLAUDE_APP.exe)
        apps.Add(App.name, (*) => 0)
    apps.Check(App.name)
    for name, rgb in PALETTE {
        colours.Add(name, PickColour.Bind(rgb))
        if (rgb = O.colour)
            colours.Check(name)
    }

    m.Add("Open / close", (*) => Toggle())
    m.Add("Pin open", (*) => TogglePin())
    if S.pinned
        m.Check("Pin open")
    m.Default := "Open / close"
    m.Add()
    m.Add("App in the notch", apps)
    m.Add("Size", sizes)
    m.Add("Colour", colours)
    m.Add("Change shortcut (" KeyLabel() ")", (*) => ChangeShortcut())
    m.Add()
    for item in [["Open on hover", "openOnHover"], ["Close when I click away", "autoClose"]
        , ["Hide behind maximized windows", "hideOnMaximized"], ["Blend into the app's colour", "matchApp"]
        , ["24-hour clock", "clock24"], ["Follow my mouse between monitors", "followMouse"]] {
        m.Add(item[1], FlipOption.Bind(item[2]))
        if O.%item[2]%
            m.Check(item[1])
    }
    m.Add("Start with Windows", (*) => ToggleStartup())
    if FileExist(STARTUP_LINK)
        m.Check("Start with Windows")
    m.Add("Show tips", (*) => ShowTips())
    m.Add()
    m.Add("Quit and restore " App.name, (*) => ExitApp())
    m.Show()
}

; Normal app windows only: no tool windows, pop-ups owned by others, or parts of Windows.
IsAppWindow(id) {
    if (id = Notch.Hwnd || (WinGetExStyle(id) & 0x80) || DllCall("GetWindow", "Ptr", id, "UInt", 4, "Ptr"))
        return false
    return !(WinGetProcessName(id) ~= "i)^(explorer|ApplicationFrameHost|TextInputHost|SearchHost|StartMenuExperienceHost|ShellExperienceHost)\.exe$")
}

SwitchApp(target, id, *) {
    if (target.exe = App.exe)
        return
    RestoreWindow()
    for key in ["exe", "name", "launch", "cls"]
        App.%key% := target.%key%, Save(key, target.%key%)
    S.id := id, S.original := 0, S.cw := 0, S.ch := 0
    S.inset := [0, 0, 0, 0], S.shown := false, S.cover := 1.0, S.known := 0
    Open()
}

PickSize(w, h, *) {
    S.cw := Round(w * DPI), S.ch := Round(h * DPI)
    Save(App.exe " width", w), Save(App.exe " height", h)
    if (S.phase = "open")
        PlaceApp()
}

PickColour(rgb, *) {
    O.colour := rgb
    Save("colour", rgb)
}

FlipOption(key, *) {
    O.%key% := !O.%key%
    S.area := 0
    Save(key, O.%key%)
}

ChangeShortcut() {
    box := InputBox("Type a shortcut, for example Ctrl+Shift+Space or Alt+C.", "Notchkin", "w340 h130", StrReplace(KeyLabel(), " ", "+"))
    if (box.Result != "OK")
        return
    keys := ParseShortcut(box.Value)
    try {
        if !keys
            throw ValueError("No modifier key")
        Hotkey(keys, OnShortcut, "On")
        if (keys != O.keys)
            Hotkey(O.keys, "Off")
        O.keys := keys
        Save("keys", keys)
        Say("Shortcut is now " KeyLabel())
    } catch {
        Say("That shortcut won't work")
    }
}

; "Ctrl+Shift+Space" -> "^+Space". Needs at least one modifier and exactly one key.
ParseShortcut(text) {
    signs := Map("ctrl", "^", "control", "^", "shift", "+", "alt", "!", "win", "#")
    mods := "", key := ""
    for part in StrSplit(text, "+", " ") {
        if signs.Has(StrLower(part))
            mods .= signs[StrLower(part)]
        else if key
            return ""
        else
            key := part
    }
    return mods && key ? mods key : ""
}

ToggleStartup() {
    if FileExist(STARTUP_LINK)
        FileDelete(STARTUP_LINK)
    else
        MakeStartupLink()
}

MakeStartupLink() {
    if A_IsCompiled
        FileCreateShortcut(A_ScriptFullPath, STARTUP_LINK, A_ScriptDir)
    else
        FileCreateShortcut(A_AhkPath, STARTUP_LINK, A_ScriptDir, '"' A_ScriptFullPath '"')
}

; Take the app's button off the taskbar while it lives in the notch, or put it back.
TaskbarButton(show) {
    static list := 0
    try {
        if !list {
            list := ComObject("{56FDF344-FD6D-11d0-958A-006097C9A090}", "{56FDF342-FD6D-11d0-958A-006097C9A090}")
            ComCall(3, list)
        }
        ComCall(show ? 4 : 5, list, "Ptr", S.id)
    }
}

Say(text, seconds := 4) {
    S.message := text
    S.messageUntil := S.t + seconds
    if (S.phase = "open")
        Close()
    else
        SetPhase("pill")
}

ShowTips() {
    S.tips := ["Hi, I'm Pip!", "Click me to open " App.name, "Or press " KeyLabel()
        , "Drag a file onto me to drop it in", "Right-click me for settings"]
    if (S.phase = "open")
        Close()
}

; Copy whatever is selected, open the app and paste it in, ready to send.
AskAboutSelection(*) {
    if (S.phase != "pill" && S.phase != "closing" || S.paste)
        return
    saved := ClipboardAll()
    A_Clipboard := ""
    KeyWait("Ctrl", "T1"), KeyWait("Alt", "T1"), KeyWait("Shift", "T1")
    Send("^c")
    got := ClipWait(0.7) ? A_Clipboard : ""
    A_Clipboard := saved
    if (Trim(got, " `t`r`n") = "") {
        Say("Select some text first", 2.5)
        return
    }
    S.paste := got
    Open()
}

PasteSelection() {
    text := S.paste, S.paste := ""
    if !WinActive(S.id)
        return
    saved := ClipboardAll()
    A_Clipboard := text
    Send("^v")
    Sleep(400)                               ; let the app read it before restoring
    A_Clipboard := saved
}

OnClick(wParam, lParam, msg, hwnd) {
    if (hwnd != Notch.Hwnd)
        return
    if (S.phase = "open") {
        x := Cursor().x
        if (Abs(x - (S.w / 2 - 24)) < 15)
            Close()
        else if (Abs(x - (S.w / 2 - 56)) < 15)
            TogglePin()
        else
            S.happyUntil := S.t + 1.2, S.spin += 360
    } else {
        Toggle()
    }
}

; ==================== Main loop ====================

Tick() {
    static running := false
    if running
        return
    running := true
    try {
        time := Now()
        gap := Min(time - S.last, 0.25)          ; real time, for clocks and blinking
        dt := Min(gap, 0.04)                    ; capped, so springs stay stable
        S.last := time
        S.t += gap
        Watch()
        if S.hidden {
            Pace(60)
        } else {
            Animate(dt)
            if !S.rest
                Draw()
        }
    } finally {
        running := false
    }
}

Watch() {
    c := Cursor()
    S.hover := !S.hidden && Abs(c.x) < S.w / 2 && c.y >= 0 && c.y < S.h
    if (S.hover && !S.wasHover && S.phase = "pill")
        S.vw += 260, S.lastFun := S.t, S.hoverSince := S.t
    S.wasHover := S.hover
    UpdateTuck(c)

    if (S.phase = "launching") {
        if (S.id := FindApp())
            BeginOpening()
        else if (S.t - S.since > 20)
            Say(App.name " didn't open")
        return
    }

    if (S.phase = "open") {
        if !Visible(S.id) {                     ; closed with its own X button
            HideApp()
            S.cover := 1.0
            SetPhase("closing")
            return
        }
        FollowResize()
        SampleApp()
        active := ""
        try active := WinGetProcessName("A")
        if (!O.autoClose || S.pinned || active = "" || active = App.exe || GetKeyState("LButton", "P"))
            S.awaySince := 0
        else if !S.awaySince
            S.awaySince := S.t
        else if (S.t - S.awaySince > 0.3)
            Close()
        return
    }

    if (S.phase != "pill")
        return
    if (S.tips.Length && S.t > S.messageUntil)
        Say(S.tips.RemoveAt(1), 2.6)
    if WatchDrag()
        return
    FollowMouse(c)
    if (O.openOnHover && S.hover && S.t - S.hoverSince > 0.35) {
        Open()
        return
    }
    if (S.t < S.slowAt)
        return
    S.slowAt := S.t + 0.15
    if (S.t > S.messageUntil && !S.tips.Length && WinActive(AppWindows())) {                      ; opened from the taskbar: pull it in
        main := FindApp()
        if (main && WinActive(main)) {
            if (main != S.id)
                S.id := main, S.original := 0
            BeginOpening()
            return
        }
    }
    S.full := IsFullScreen()
}

; Hold a dragged file over the notch and the app opens so you can drop it in.
WatchDrag() {
    if !(S.hover && GetKeyState("LButton", "P") && !MovingWindow()) {
        S.dragSince := 0.0
        return false
    }
    if !S.dragSince
        S.dragSince := S.t
    if (S.t - S.dragSince < 0.45)
        return false
    S.dragSince := 0.0
    Open()
    return true
}

; True while a window is being dragged by its title bar, which is not a file drag.
MovingWindow() {
    info := Buffer(72, 0)
    NumPut("UInt", 72, info)
    return DllCall("GetGUIThreadInfo", "UInt", 0, "Ptr", info) && (NumGet(info, 4, "UInt") & 2)
}

FollowMouse(c) {
    M := Area()
    x := c.x * DPI + M.w / 2, y := c.y * DPI
    if (!O.followMouse || (x >= 0 && x < M.w && y >= 0 && y < M.h)) {
        S.otherSince := 0.0
        return
    }
    if !S.otherSince
        S.otherSince := S.t
    if (S.t - S.otherSince < 0.35)
        return
    S.otherSince := 0.0
    Loop MonitorGetCount() {
        MonitorGet(A_Index, &l, &t, &r, &b)
        if (x + M.x >= l && x + M.x < r && y + M.y >= t && y + M.y < b) {
            S.monitor := A_Index, S.area := 0
            S.w := 60.0, S.h := 1.0, S.slowAt := 0          ; pop out of the new screen edge
            break
        }
    }
}

; Behind a full-screen app the notch slides away completely. Resting the mouse
; at the top centre of the screen brings it back until the mouse leaves.
UpdateTuck(c) {
    if (c.y <= 1 && Abs(c.x) < 200) {
        if !S.topSince
            S.topSince := S.t
        if (S.t - S.topSince > 0.2)
            S.peekUntil := S.t + 0.5
    } else {
        S.topSince := 0.0
        if (S.hover && S.t < S.peekUntil)
            S.peekUntil := S.t + 0.5
    }
    S.tuck := S.phase = "pill" && S.full && S.t > S.peekUntil && S.t > S.messageUntil
    if (S.hidden && !S.tuck) {
        S.hidden := false
        DllCall("ShowWindow", "Ptr", Notch.Hwnd, "Int", 8)
        RaiseNotch()
    } else if (!S.hidden && S.tuck && S.tuckY > 0.98) {
        S.hidden := true
        DllCall("ShowWindow", "Ptr", Notch.Hwnd, "Int", 0)
    }
}

; If you resize or drag the app, the notch refits around it.
FollowResize() {
    if GetKeyState("LButton", "P")
        return
    try {
        if WinGetMinMax(S.id) {
            WinRestore(S.id)
            PlaceApp()
            return
        }
        i := S.inset, M := Area()
        WinGetPos(&x, &y, &w, &h, S.id)
        w -= i[1] + i[3], h -= i[2] + i[4]
        if (w != S.cw || h != S.ch || Abs(x + i[1] - (M.x + (M.w - S.cw) // 2)) > 1 || y + i[2] != M.y + Px(HEADER)) {
            S.cw := w, S.ch := h
            PlaceApp()
            Pace(15)
        }
    }
}

; Read the app's background colour (it changes with light and dark themes).
SampleApp() {
    if (!O.matchApp || S.t < S.sampleAt || S.t - S.since < 0.1)
        return
    S.sampleAt := S.t + 1
    M := Area()
    dc := DllCall("GetDC", "Ptr", 0, "Ptr")
    c := DllCall("gdi32\GetPixel", "Ptr", dc, "Int", M.x + M.w // 2, "Int", M.y + Px(HEADER) + 4, "UInt")
    DllCall("ReleaseDC", "Ptr", 0, "Ptr", dc)
    if (c != 0xFFFFFFFF)
        S.tintTo := S.known := [c & 255, (c >> 8) & 255, (c >> 16) & 255]
}

Animate(dt) {
    p := S.phase
    busy := p = "launching" || S.t < S.messageUntil
    card := p = "pill" && S.hover && !busy
    big := p = "opening" || p = "open" || p = "covering"

    ; Where everything should be heading.
    if big
        tw := S.cw / DPI + 2 * FRAME, th := S.ch / DPI + HEADER + FRAME
    else if card
        tw := 330, th := 84
    else if busy
        tw := 290, th := 44
    else
        tw := 148, th := 34

    k := big ? 210 : 330, c := big ? 25 : 23
    if S.gentle
        k := 900, c := 60                       ; quick, with no bounce
    Loop 3 {
        step := dt / 3
        S.vw += (k * (tw - S.w) - c * S.vw) * step, S.w += S.vw * step
        S.vh += (k * (th - S.h) - c * S.vh) * step, S.h += S.vh * step
    }
    S.w := Max(S.w, 40), S.h := Max(S.h, 1)
    if S.shown                                  ; never let the frame dip inside the app
        S.w := Max(S.w, tw), S.h := Max(S.h, th)

    if (p = "opening") {
        if (!S.shown && S.w > tw - 2 && S.h > th - 2) {
            try {
                ShowApp()
            } catch {
                HideApp()
                Say("Couldn't show " App.name)
            }
        } else if (S.shown && S.t - S.since > 0.09) {   ; give the app a moment to paint
            S.cover -= dt / 0.18
            if (S.cover <= 0) {
                S.cover := 0.0
                SetPhase("open")
                if S.paste
                    SetTimer(PasteSelection, -250)
            }
        }
    } else if (p = "covering") {
        S.cover += dt / 0.11
        if (S.cover >= 1) {
            S.cover := 1.0
            HideApp()
            SetPhase("closing")
        }
    } else if (p = "closing" && S.w < 200 && S.h < 60) {
        SetPhase("pill")
    }

    if (p != "open")                             ; unfold in the colour the app had last time
        S.tintTo := p = "opening" && O.matchApp && S.known ? S.known : [0, 0, 0]
    tinting := false
    for i, v in S.tintTo {
        S.tint[i] := Ease(S.tint[i], v, p = "open" ? 7 : 16, dt)
        tinting := tinting || Abs(S.tint[i] - v) > 0.6
    }

    S.tuckY := Ease(S.tuckY, S.tuck, S.tuck ? 11 : 16, dt)

    ; Text layers fade in and out as the shape changes.
    settled := S.h > th - 14 && S.h < th + 14
    S.aIdle := Ease(S.aIdle, !big && !card && !busy && settled, 14, dt)
    S.aCard := Ease(S.aCard, (card || busy) && settled, 14, dt)
    S.aOpen := Ease(S.aOpen, big && S.h > 120, 12, dt)
    S.glow := Ease(S.glow, p = "launching" ? 0.75 + 0.25 * Sin(S.t * 6) : S.hover && !big ? 0.45 : 0, 4, dt)

    ; The character: where it sits, where it looks, how it spins.
    S.mx := Ease(S.mx, card ? 44 : 22, 13, dt)
    S.my := Ease(S.my, card ? 42 : busy ? 22 : big ? 21 : 17, 13, dt)
    S.mr := Ease(S.mr, card ? 23 : busy || big ? 11 : 9, 13, dt)
    cur := Cursor()
    dx := cur.x - (S.mx - S.w / 2), dy := cur.y - S.my
    far := Max(Sqrt(dx * dx + dy * dy), 1)
    pull := Min(far / 60, 1)
    S.lookX := Ease(S.lookX, dx / far * pull, 12, dt)
    S.lookY := Ease(S.lookY, dy / far * pull, 12, dt)
    if (p = "launching")
        S.spin += 260 * dt
    else if (p = "opening" || p = "closing")
        S.spin += 420 * dt
    else
        S.spin += (Round(S.spin / 360) * 360 - S.spin) * Min(5 * dt, 1)
    if (S.t > S.blinkAt + 0.2)
        S.blinkAt := S.t + Random(1.8, 5.5)

    ; Slow down when nothing is happening, to stay light on the CPU.
    calm := (p = "pill" && !S.hover && !busy || p = "open") && Abs(S.vw) + Abs(S.vh) < 1
        && Abs(tw - S.w) < 0.5 && Abs(S.spin - Round(S.spin / 360) * 360) < 1 && S.t > S.happyUntil
        && S.t - S.since > 1 && !tinting && S.t < S.blinkAt
        && Abs(S.tuckY - S.tuck) < 0.01
    if (Abs(cur.x - S.curX) + Abs(cur.y - S.curY) > 1)
        S.movedAt := S.t
    S.curX := cur.x, S.curY := cur.y
    still := S.t - S.movedAt > 0.5
    Pace(!calm ? 15 : !still ? 50 : 120)
    S.rest := calm && still && p = "open"      ; nothing moving: stop redrawing
}

; ==================== Drawing ====================

Draw() {
    M := Area()
    fullW := S.w + 2 * EAR + 2, fullH := S.h + 2
    pw := Min(Ceil(fullW * DPI), G.w), ph := Min(Ceil(fullH * DPI), G.h)
    gfx := G.gfx
    Gp("ResetWorldTransform", "Ptr", gfx)
    Gp("SetClipRectI", "Ptr", gfx, "Int", 0, "Int", 0, "Int", pw, "Int", ph, "Int", 0)
    Gp("GraphicsClear", "Ptr", gfx, "UInt", 0)
    Gp("ScaleWorldTransform", "Ptr", gfx, "Float", DPI, "Float", DPI, "Int", 0)
    Gp("TranslateWorldTransform", "Ptr", gfx, "Float", 0, "Float", -S.tuckY * (S.h + 6), "Int", 0)

    x := pw / DPI / 2 - S.w / 2                 ; left side of the notch body
    r := Min(8 + S.h * 0.14, 20, S.h / 2)
    e := Min(EAR, S.h / 2)

    ; Body
    path := NotchPath(x, S.w, S.h, r, e)
    body := Round(S.tint[1]) << 16 | Round(S.tint[2]) << 8 | Round(S.tint[3])
    light := S.tint[1] * 0.3 + S.tint[2] * 0.59 + S.tint[3] * 0.11 > 140
    ink := light ? 0x1D1B2E : 0xFFFFFF           ; text stays readable on either theme
    FillPath(path, 0xFF000000 | body)
    if (S.glow > 0.02)
        StrokePath(path, Alpha(O.colour, S.glow * 0.8), 1.6)
    else
        StrokePath(path, Alpha(ink, 0.15), 1)
    Gp("DeletePath", "Ptr", path)

    ; Window for the app, uncovered as cover goes from 1 to 0
    if (S.shown && S.cover < 1) {
        hw := S.cw / DPI, hh := S.ch / DPI
        hole := RoundRect(x + (S.w - hw) / 2, HEADER, hw, hh, 10)
        Gp("SetCompositingMode", "Ptr", gfx, "Int", 1)
        FillPath(hole, Alpha(body, S.cover))
        Gp("SetCompositingMode", "Ptr", gfx, "Int", 0)
        Gp("DeletePath", "Ptr", hole)
    }

    ; Contents
    if (S.aIdle > 0.02)
        Text(FormatTime(, O.clock24 ? "HH:mm" : "h:mm tt"), x + 40, 0, S.w - 54, S.h, 12, Alpha(0xFFFFFF, S.aIdle * 0.85), 2)
    if (S.aCard > 0.02) {
        if (S.phase = "launching")
            Text("Waking " App.name " up" SubStr("...", 1, Mod(Floor(S.t * 3), 4)), x + 44, 0, S.w - 54, S.h, 13, Alpha(0xFFFFFF, S.aCard), 0)
        else if (S.t < S.messageUntil)
            Text(S.message, x + 44, 0, S.w - 54, S.h, 13, Alpha(0xFFFFFF, S.aCard), 0)
        else {
            Text(Greeting(), x + 82, 17, S.w - 92, 26, 16, Alpha(0xFFFFFF, S.aCard), 0)
            Text(S.dragSince ? "Keep holding to drop into " App.name : "Click to open " App.name "  ·  " KeyLabel(), x + 82, 42, S.w - 92, 22, 11, Alpha(0xFFFFFF, S.aCard * 0.55), 0)
        }
    }
    if (S.aOpen > 0.02) {
        Text(App.name, x + 42, 0, 200, HEADER, 13, Alpha(ink, S.aOpen * 0.9), 0)
        DrawButtons(x + S.w, S.aOpen, ink)
    }
    DrawCharacter(x + S.mx, S.my, S.mr)

    pos := Buffer(8), size := Buffer(8), src := Buffer(8, 0)
    NumPut("Int", M.x + (M.w - pw) // 2, "Int", M.y, pos)
    NumPut("Int", pw, "Int", ph, size)
    DllCall("UpdateLayeredWindow", "Ptr", Notch.Hwnd, "Ptr", 0, "Ptr", pos, "Ptr", size
        , "Ptr", G.dc, "Ptr", src, "UInt", 0, "UInt*", 0x01FF0000, "UInt", 2)
}

; Pip: a round-petalled little creature whose eyes follow the mouse.
DrawCharacter(cx, cy, r) {
    asleep := S.phase = "pill" && !S.hover && S.t - S.lastFun > O.sleepAfter
    happy := S.t < S.happyUntil
    hop := happy ? -Abs(Sin(S.t * 9)) * r * 0.18 : 0
    breath := Sin(S.t * (asleep ? 1.4 : 2.4)) * 0.035
    cy += hop
    colour := Alpha(O.colour, asleep ? 0.7 : 1)

    Loop 6 {
        a := (A_Index * 60 + 30 + S.spin) * 0.0174533
        len := r * (0.62 + breath + 0.05 * Sin(S.t * 3.1 + A_Index * 2.1))
        Line(cx, cy, cx + Cos(a) * len, cy + Sin(a) * len, r * 0.66, colour)
    }
    Oval(cx, cy, r * 0.66, r * 0.66, colour)

    ex := r * 0.29, lx := cx + S.lookX * r * 0.17, ly := cy + S.lookY * r * 0.14 - r * 0.02
    ink := 0xFF1D1B2E
    for side in [-1, 1] {
        px := lx + side * ex
        if asleep
            Line(px - r * 0.12, cy + r * 0.08, px + r * 0.12, cy + r * 0.08, Max(r * 0.09, 1), ink)
        else if happy {
            Line(px - r * 0.13, ly + r * 0.07, px, ly - r * 0.09, Max(r * 0.11, 1.1), ink)
            Line(px, ly - r * 0.09, px + r * 0.13, ly + r * 0.07, Max(r * 0.11, 1.1), ink)
        } else {
            b := S.t - S.blinkAt
            open := b > 0 && b < 0.16 ? Max(Abs(b - 0.08) / 0.08, 0.12) : 1
            Oval(px, ly, r * 0.16, r * 0.24 * open, ink)
            if (r > 14 && open > 0.6)
                Oval(px + r * 0.05, ly - r * 0.09, r * 0.06, r * 0.06, 0xE6FFFFFF)
        }
    }
    if asleep
        Loop 2 {
            q := Mod(S.t * 0.45 + A_Index * 0.5, 1)
            Text("z", cx + r * 0.6 + q * 7, cy - r * 0.5 - q * 9 - 7, 12, 14, 8, Alpha(0xFFFFFF, Sin(q * 3.1416) * 0.7), 0)
        }
}

DrawButtons(right, a, rgb) {
    c := Cursor(), y := HEADER / 2
    overClose := S.hover && c.y < HEADER && Abs(c.x - (S.w / 2 - 24)) < 15
    overPin := S.hover && c.y < HEADER && Abs(c.x - (S.w / 2 - 56)) < 15
    if overClose
        Oval(right - 24, y, 13, 13, Alpha(rgb, a * 0.16))
    if overPin
        Oval(right - 56, y, 13, 13, Alpha(rgb, a * 0.16))
    ; Close: a chevron pointing back up into the notch
    ink := Alpha(rgb, a * (overClose ? 1 : 0.65))
    Line(right - 29, y + 2.5, right - 24, y - 2.5, 1.8, ink)
    Line(right - 24, y - 2.5, right - 19, y + 2.5, 1.8, ink)
    ; Pin: coloured when on
    ink := S.pinned ? Alpha(O.colour, a) : Alpha(rgb, a * (overPin ? 1 : 0.65))
    Oval(right - 56, y - 2.5, 4, 4, ink)
    Line(right - 56, y, right - 56, y + 7, 1.8, ink)
}

NotchPath(x, w, h, r, e) {
    path := NewPath()
    k := 0.5523
    Curve(path, x - e, 0, x - e + e * k, 0, x, e - e * k, x, e)                       ; left ear
    Curve(path, x, h - r, x, h - r + r * k, x + r - r * k, h, x + r, h)               ; bottom left
    Curve(path, x + w - r, h, x + w - r + r * k, h, x + w, h - r + r * k, x + w, h - r)
    Curve(path, x + w, e, x + w, e - e * k, x + w + e - e * k, 0, x + w + e, 0)       ; right ear; left open so no line is drawn along the screen edge
    return path
}

RoundRect(x, y, w, h, r) {
    path := NewPath()
    d := 2 * r
    for a in [[x, y, 180], [x + w - d, y, 270], [x + w - d, y + h - d, 0], [x, y + h - d, 90]]
        Gp("AddPathArc", "Ptr", path, "Float", a[1], "Float", a[2], "Float", d, "Float", d, "Float", a[3], "Float", 90)
    Gp("ClosePathFigure", "Ptr", path)
    return path
}

NewPath() {
    Gp("CreatePath", "Int", 0, "Ptr*", &path := 0)
    return path
}

Curve(path, x1, y1, x2, y2, x3, y3, x4, y4) {
    Gp("AddPathBezier", "Ptr", path, "Float", x1, "Float", y1, "Float", x2, "Float", y2
        , "Float", x3, "Float", y3, "Float", x4, "Float", y4)
}

FillPath(path, argb) {
    Gp("CreateSolidFill", "UInt", argb, "Ptr*", &brush := 0)
    Gp("FillPath", "Ptr", G.gfx, "Ptr", brush, "Ptr", path)
    Gp("DeleteBrush", "Ptr", brush)
}

StrokePath(path, argb, width) {
    Gp("CreatePen1", "UInt", argb, "Float", width, "Int", 0, "Ptr*", &pen := 0)
    Gp("DrawPath", "Ptr", G.gfx, "Ptr", pen, "Ptr", path)
    Gp("DeletePen", "Ptr", pen)
}

Line(x1, y1, x2, y2, width, argb) {
    Gp("CreatePen1", "UInt", argb, "Float", width, "Int", 0, "Ptr*", &pen := 0)
    Gp("SetPenLineCap197819", "Ptr", pen, "Int", 2, "Int", 2, "Int", 0)
    Gp("DrawLine", "Ptr", G.gfx, "Ptr", pen, "Float", x1, "Float", y1, "Float", x2, "Float", y2)
    Gp("DeletePen", "Ptr", pen)
}

Oval(cx, cy, rx, ry, argb) {
    Gp("CreateSolidFill", "UInt", argb, "Ptr*", &brush := 0)
    Gp("FillEllipse", "Ptr", G.gfx, "Ptr", brush, "Float", cx - rx, "Float", cy - ry, "Float", rx * 2, "Float", ry * 2)
    Gp("DeleteBrush", "Ptr", brush)
}

; align: 0 left, 1 centre, 2 right. Always centred vertically.
Text(str, x, y, w, h, size, argb, align) {
    if (w < 4)
        return
    if !G.fonts.Has(size) {
        Gp("CreateFont", "Ptr", G.family, "Float", size, "Int", G.bold, "Int", 2, "Ptr*", &font := 0)
        G.fonts[size] := font
    }
    rc := Buffer(16)
    NumPut("Float", x, "Float", y, "Float", w, "Float", h, rc)
    Gp("SetStringFormatAlign", "Ptr", G.format, "Int", align)
    Gp("CreateSolidFill", "UInt", argb, "Ptr*", &brush := 0)
    Gp("DrawString", "Ptr", G.gfx, "WStr", str, "Int", -1, "Ptr", G.fonts[size], "Ptr", rc, "Ptr", G.format, "Ptr", brush)
    Gp("DeleteBrush", "Ptr", brush)
}

; ==================== Graphics setup ====================

Gp(name, args*) => DllCall("gdiplus\Gdip" name, args*)

StartGdip() {
    DllCall("LoadLibrary", "Str", "gdiplus")
    si := Buffer(24, 0)
    NumPut("UInt", 1, si)
    DllCall("gdiplus\GdiplusStartup", "Ptr*", &token := 0, "Ptr", si, "Ptr", 0)
    G.family := 0, G.bold := 0
    if Gp("CreateFontFamilyFromName", "WStr", "Segoe UI Semibold", "Ptr", 0, "Ptr*", &family := 0) {
        Gp("GetGenericFontFamilySansSerif", "Ptr*", &family)
        G.bold := 1
    }
    G.family := family
    Gp("CreateStringFormat", "Int", 0x1000, "Int", 0, "Ptr*", &fmt := 0)     ; no wrapping
    Gp("SetStringFormatLineAlign", "Ptr", fmt, "Int", 1)
    G.format := fmt
}

MakeCanvas() {
    if G.gfx {
        Gp("DeleteGraphics", "Ptr", G.gfx)
        Gp("DisposeImage", "Ptr", G.bmp)
        DllCall("DeleteDC", "Ptr", G.dc)
        DllCall("DeleteObject", "Ptr", G.dib)
    }
    S.area := 0
    G.w := 0, G.h := 0                          ; big enough for the largest monitor
    Loop MonitorGetCount() {
        MonitorGet(A_Index, &l, &t, &r, &b)
        G.w := Max(G.w, r - l), G.h := Max(G.h, b - t)
    }
    bi := Buffer(40, 0)
    NumPut("UInt", 40, "Int", G.w, "Int", -G.h, "UShort", 1, "UShort", 32, bi)
    G.dc := DllCall("CreateCompatibleDC", "Ptr", 0, "Ptr")
    G.dib := DllCall("CreateDIBSection", "Ptr", G.dc, "Ptr", bi, "UInt", 0, "Ptr*", &bits := 0, "Ptr", 0, "UInt", 0, "Ptr")
    DllCall("SelectObject", "Ptr", G.dc, "Ptr", G.dib)
    Gp("CreateBitmapFromScan0", "Int", G.w, "Int", G.h, "Int", G.w * 4, "Int", 0xE200B, "Ptr", bits, "Ptr*", &bmp := 0)
    Gp("GetImageGraphicsContext", "Ptr", bmp, "Ptr*", &gfx := 0)
    Gp("SetSmoothingMode", "Ptr", gfx, "Int", 4)
    Gp("SetPixelOffsetMode", "Ptr", gfx, "Int", 4)
    Gp("SetTextRenderingHint", "Ptr", gfx, "Int", 4)
    G.bmp := bmp, G.gfx := gfx
}

; ==================== Helpers ====================

Pace(ms) {
    if (S.timer != ms) {
        S.timer := ms
        SetTimer(Tick, ms)
    }
}


Now() {
    static freq := 0
    if !freq
        DllCall("QueryPerformanceFrequency", "Int64*", &freq)
    DllCall("QueryPerformanceCounter", "Int64*", &c := 0)
    return c / freq
}

Px(n) => Round(n * DPI)
Ease(value, target, speed, dt) => value + (target - value) * (1 - Exp(-speed * dt))
Alpha(rgb, a) => (Round(Max(0, Min(1, a)) * 255) << 24) | rgb
AppWindows() => "ahk_exe " App.exe (App.cls ? " ahk_class " App.cls : "")
Exists(id) => id && DllCall("IsWindow", "Ptr", id)
Visible(id) => id && DllCall("IsWindowVisible", "Ptr", id)
RaiseNotch() => DllCall("SetWindowPos", "Ptr", Notch.Hwnd, "Ptr", -1, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x13)

; The monitor the notch is on. Cached briefly because it is asked for on every frame.
Area() {
    if (S.area && S.t - S.areaAt < 1)
        return S.area
    n := S.monitor && S.monitor <= MonitorGetCount() ? S.monitor : MonitorGetPrimary()
    if !O.followMouse
        n := MonitorGetPrimary()
    MonitorGet(n, &l, &t, &r, &b)
    MonitorGetWorkArea(n, , &wt, , &wb)
    S.areaAt := S.t
    return S.area := {x: l, y: t, w: r - l, h: b - t, workH: wb - t}
}

; Mouse position measured from the top centre of the screen, before scaling.
Cursor() {
    pt := Buffer(8, 0)
    DllCall("GetCursorPos", "Ptr", pt)
    M := Area()
    return {x: (NumGet(pt, 0, "Int") - M.x - M.w / 2) / DPI, y: (NumGet(pt, 4, "Int") - M.y) / DPI}
}

Greeting() {
    hour := Integer(A_Hour)
    return hour < 5 ? "Up late?" : hour < 12 ? "Good morning" : hour < 18 ? "Good afternoon" : "Good evening"
}

KeyLabel() {
    label := O.keys
    for sign, name in Map("^", "Ctrl ", "!", "Alt ", "#", "Win ", "+", "Shift ")
        label := StrReplace(label, sign, name)
    return label
}

; The main window is the largest visible titled one; this skips small pop-ups.
FindApp() {
    best := 0, bestArea := 0
    for id in WinGetList(AppWindows()) {
        try {
            if (WinGetTitle(id) = "" || !IsAppWindow(id))
                continue
            WinGetPos(, , &w, &h, id)
            size := WinGetMinMax(id) = -1 ? 1 : w * h
            if (size > bestArea)
                best := id, bestArea := size
        }
    }
    return best
}

IsFullScreen() {
    try {
        id := WinGetID("A")
        if (id = DllCall("GetDesktopWindow", "Ptr"))
            return false
        ; The desktop, Start menu, search and Alt+Tab also cover the screen.
        if (WinGetProcessName(id) ~= "i)^(explorer|SearchHost|StartMenuExperienceHost|ShellExperienceHost)\.exe$")
            return false
        M := Area()
        WinGetPos(&x, &y, &w, &h, id)
        if (O.hideOnMaximized && WinGetMinMax(id) = 1)
            return x + w / 2 > M.x && x + w / 2 < M.x + M.w && y + h / 2 > M.y && y + h / 2 < M.y + M.h
        if (WinGetStyle(id) & 0xC00000) = 0xC00000
            return false
        return x <= M.x && y <= M.y && x + w >= M.x + M.w && y + h >= M.y + M.h
    }
    return false
}

; Always hand the app window back in its normal state.
RestoreWindow() {
    if (!Exists(S.id) || !S.original)
        return
    try {
        WinSetAlwaysOnTop(0, S.id)
        WinMove(S.original.x, S.original.y, S.original.w, S.original.h, S.id)
        DllCall("ShowWindow", "Ptr", S.id, "Int", 8)
        TaskbarButton(true)
    }
}

Cleanup(*) {
    SetTimer(Tick, 0)
    try Notch.Hide()
    RestoreWindow()
}

Crash(err, mode) {
    Cleanup()
    MsgBox("Notchkin stopped, and your window was put back.`n`n" err.Message "`nLine " err.Line, "Notchkin")
    ExitApp()
}
