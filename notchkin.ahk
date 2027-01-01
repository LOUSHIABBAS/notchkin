; Notchkin - an animated notch for Windows that holds a real app window.
; https://www.autohotkey.com (v2) is needed to run this file directly.
; Right-click the notch for every setting. MIT licence.
#Requires AutoHotkey v2.0 64-bit
#SingleInstance Force
#NoTrayIcon
;@Ahk2Exe-SetMainIcon notchkin.ico
;@Ahk2Exe-SetName Notchkin
;@Ahk2Exe-SetDescription Notchkin
;@Ahk2Exe-SetVersion 2.2

global VERSION := "2.2"
global RELEASES := "https://github.com/LOUSHIABBAS/notchkin/releases/latest"
global SETTINGS := (EnvGet("NOTCHKIN_DIR") || A_AppData "\Notchkin") "\settings.ini"
global HOME := EnvGet("NOTCHKIN_HOME") || EnvGet("LOCALAPPDATA") "\Programs\Notchkin"   ; where the exe installs itself
global UNINSTALL_KEY := "HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall\Notchkin"
Setup()
global PALETTE := Map("Periwinkle", 0x7C8CF8, "Coral", 0xE0795A, "Mint", 0x4FC3A1, "Sunflower", 0xF2B84B, "Rose", 0xEC7FA9)

; Options, loaded from settings.ini and saved whenever one changes.
global O := {
    keys: Load("keys", "^+Space"),               ; ^ Ctrl, + Shift, ! Alt, # Win
    askKeys: Load("askKeys", "^!q"),              ; send the selected text to the app
    followMouse: Integer(Load("followMouse", 1)), ; live on whichever monitor the mouse is on
    colour: Integer(Load("colour", 0x7C8CF8)),
    openOnHover: Integer(Load("openOnHover", 0)),
    autoClose: Integer(Load("autoClose", 1)),    ; close when another app is clicked
    hideBehind: Load("hideBehind", "max"),       ; never, full (screen) or max (imized too)
    hoverDelay: Integer(Load("hoverDelay", 35)), ; hundredths of a second
    returnFocus: Integer(Load("returnFocus", 1)),
    place: Integer(Load("place", 0)),            ; -1 left, 0 centre, 1 right
    scale: Integer(Load("scale", 100)),          ; size of the notch itself, in percent
    speed: Integer(Load("speed", 1)),            ; 0 relaxed, 1 normal, 2 snappy
    opacity: Integer(Load("opacity", 100)),      ; of the resting pill, in percent
    showClock: Integer(Load("showClock", 1)),
    matchApp: Integer(Load("matchApp", 1)),      ; blend into the app's background colour
    clock24: Integer(Load("clock24", 0)),
    naps: Integer(Load("naps", 1)),              ; Pip falls asleep when ignored
    quickEntry: Integer(Load("quickEntry", 1)),  ; Claude's own small pop-up opens the notch instead
    autoUpdate: Integer(Load("autoUpdate", 1))   ; look for a new release once a day and install it
}

; The app that lives in the notch.
global CLAUDE_APP := {exe: "claude.exe", name: "Claude", launch: "claude://", cls: "Chrome_WidgetWin_1"}
global App := {
    exe: Load("exe", CLAUDE_APP.exe), name: Load("name", CLAUDE_APP.name),
    launch: Load("launch", CLAUDE_APP.launch), cls: Load("cls", CLAUDE_APP.cls)
}

global EAR := 10, HEADER := 42, FRAME := 8, FOOT := 18      ; layout, before screen scaling
global PANEL := 470, ROW := 37                              ; settings panel
global BASE := A_ScreenDPI / 96                             ; app sizes use the screen's scaling
global DPI := BASE * O.scale / 100                          ; the notch adds its own size setting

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
    , tips: [], previous: 0, paste: "", dragSince: 0.0, monitor: 0, otherSince: 0.0, area: 0, areaAt: 0.0, gentle: false, known: 0
    , sizing: 0, next: "", tab: 1, hits: [], slider: 0, knobs: Map(), aSet: 0.0, fade: 1.0
    , apps: [], recording: "", hook: 0, resetArmed: 0.0, wasDown: false
    , update: 0, manual: false, req: 0, reqAt: 0}
global TABS := ["Look", "Behaviour", "Shortcuts", "App"]
global U := {hits: [], x: 0, y: 0, a: 0, mx: 0, my: 0, live: false}      ; layout of the settings panel being drawn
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
if (!Packaged() && (FileExist(OLD_STARTUP_LINK) || FileExist(STARTUP_LINK))) {
    try FileDelete(OLD_STARTUP_LINK)
    try MakeStartupLink()                                      ; point it at this copy
}

OnMessage(0x201, OnClick)                           ; left button
OnMessage(0x203, OnClick)                           ; fast second click
OnMessage(0x20, OnSetCursor)
OnMessage(0x21, (w, l, m, hwnd) => hwnd = Notch.Hwnd ? 3 : "")   ; clicking the notch must not take focus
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
try FileDelete(A_ScriptFullPath ".old")             ; left behind by the last update
if (Load("updatedTo", "") != "") {
    Say("Updated to Notchkin " Load("updatedTo", ""))
    Save("updatedTo", "")
}
if !Packaged() {                                  ; the Store updates its own copy
    SetTimer(() => DailyCheck(), -20000)          ; soon after starting, then once a day
    SetTimer(DailyCheck, 86400000)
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
        case "settings": Open()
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
            S.cw := Round(Load(App.exe " width", 860) * BASE)
            S.ch := Round(Load(App.exe " height", 680) * BASE)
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
    maxW := M.w - 2 * Px(FRAME + EAR), maxH := M.workH - Px(HEADER + FOOT)
    S.cw := Min(S.cw, maxW), S.ch := Min(S.ch, maxH)
    i := S.inset
    x := AppX(S.cw), y := M.y + Px(HEADER)
    WinMove(x - i[1], y - i[2], S.cw + i[1] + i[3], S.ch + i[2] + i[4], S.id)
    WinGetPos(, , &w, &h, S.id)          ; the app may enforce a minimum size
    w -= i[1] + i[3], h -= i[2] + i[4]
    if (w != S.cw || h != S.ch) {
        S.cw := w, S.ch := h
        WinMove(AppX(w) - i[1], y - i[2], , , S.id)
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
        if (hadFocus && O.returnFocus)           ; separate thread, so a slow window can't stall the animation
            SetTimer(ReturnFocus.Bind(S.previous), -1)
        SaveSize()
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
    apps := Menu(), m := Menu()
    for item in ListApps() {
        apps.Add(item.name, SwitchApp.Bind(item, item.id))
        if (item.exe = App.exe)
            apps.Check(item.name)
    }
    m.Add("Open / close", (*) => Toggle())
    m.Default := "Open / close"
    m.Add("Pin open", (*) => TogglePin())
    if S.pinned
        m.Check("Pin open")
    m.Add()
    m.Add("App in the notch", apps)
    m.Add("Settings", (*) => OpenSettings())
    m.Add("Show tips", (*) => ShowTips())
    if !Packaged()
        m.Add("Check for updates", (*) => CheckForUpdate(true))
    if (A_IsCompiled && !Packaged() && !Installed())
        m.Add("Install on this PC", (*) => (Run('"' A_ScriptFullPath '" /install'), ExitApp()))
    m.Add()
    m.Add("Quit and restore " App.name, (*) => ExitApp())
    m.Show()
}

; Claude, the current app, then every other app with an open window.
ListApps() {
    list := [{exe: CLAUDE_APP.exe, name: CLAUDE_APP.name, launch: CLAUDE_APP.launch, cls: CLAUDE_APP.cls, id: 0}]
    seen := Map(CLAUDE_APP.exe, true)
    if (App.exe != CLAUDE_APP.exe) {
        list.Push({exe: App.exe, name: App.name, launch: App.launch, cls: App.cls, id: S.id})
        seen[StrLower(App.exe)] := true
    }
    for id in WinGetList() {
        try {
            exe := WinGetProcessName(id)
            if (WinGetTitle(id) = "" || seen.Has(StrLower(exe)) || !IsAppWindow(id))
                continue
            seen[StrLower(exe)] := true
            list.Push({exe: exe, name: StrTitle(RegExReplace(exe, "i)\.exe$")), launch: WinGetProcessPath(id), cls: "", id: id})
        }
    }
    return list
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

SaveSize() {
    Save(App.exe " width", Round(S.cw / BASE))
    Save(App.exe " height", Round(S.ch / BASE))
}

SetOption(key, value, *) {
    global DPI
    O.%key% := value
    Save(key, value)
    S.area := 0
    if (key = "scale")
        DPI := BASE * value / 100
}

FlipOption(key, *) {
    O.%key% := !O.%key%
    S.area := 0
    Save(key, O.%key%)
}

; Wait for the next key combination and use it as a shortcut. Escape cancels.
RecordShortcut(which, *) {
    if S.hook
        S.hook.Stop()
    try Hotkey(O.keys, "Off")
    try Hotkey(O.askKeys, "Off")
    S.recording := which
    hook := InputHook("L0 T10")
    hook.KeyOpt("{All}", "ES")
    hook.KeyOpt("{LCtrl}{RCtrl}{LAlt}{RAlt}{LShift}{RShift}{LWin}{RWin}", "-E -S")
    hook.OnEnd := Recorded
    S.hook := hook
    hook.Start()
}

Recorded(hook) {
    which := S.recording
    S.recording := "", S.hook := 0
    mods := ""
    for sign in ["^", "+", "!", "#"]
        if InStr(hook.EndMods, sign)
            mods .= sign
    keys := mods hook.EndKey
    usable := hook.EndReason = "EndKey" && hook.EndKey != "Escape"
        && (StrReplace(mods, "+") || hook.EndKey ~= "^F\d+$")          ; plain letters must keep typing
        && keys != (which = "keys" ? O.askKeys : O.keys)
    if usable {
        try {
            Hotkey(keys, which = "keys" ? OnShortcut : AskAboutSelection, "On")
            O.%which% := keys
            Save(which, keys)
        }
    }
    try Hotkey(O.keys, OnShortcut, "On")
    try Hotkey(O.askKeys, AskAboutSelection, "On")
}

ResetSettings() {
    if (S.t > S.resetArmed) {
        S.resetArmed := S.t + 3
        return
    }
    try IniDelete(SETTINGS, "Notchkin")
    Save("welcomed", 1)
    Reload()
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
        , "Drag my edges to resize", "Drop files on me, too", "Right-click me for settings"]
    if (S.phase = "open")
        Close()
}

; Copy whatever is selected, open the app and paste it in, ready to send.
AskAboutSelection(*) {
    if (S.phase = "open" || S.phase = "opening" || S.phase = "covering" || S.paste)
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
    c := Cursor()
    if (S.phase = "settings") {
        if (hit := HitAt(c)) {
            if hit.slide
                S.slider := hit
            hit.act.Call(c.x + S.w / 2)
        }
        return
    }
    if (S.phase = "opening") {                   ; still unfolding: the header works already, and
        switch HeaderButton(c) {                 ; a click anywhere else must not fold it back up
            case "close": Close()
            case "pin": TogglePin()
            case "settings": OpenSettings()
        }
        return
    }
    if (S.phase != "open") {
        Toggle()
        return
    }
    if (edge := EdgeAt(c)) {
        DllCall("SetCapture", "Ptr", Notch.Hwnd)
        S.sizing := {edge: edge, x: c.x, y: c.y, middle: Middle(S.w), w: S.cw, h: S.ch, heldAt: S.t}
        return
    }
    switch HeaderButton(c) {
        case "close": Close()
        case "pin": TogglePin()
        case "settings": OpenSettings()
        default:
            if (msg = 0x203)
                ToggleTall()
            else
                S.happyUntil := S.t + 1.2, S.spin += 360
    }
}

; Checked live: S.hover can be a moment old when a click arrives.
Over(c) => !S.hidden && Abs(c.x) < S.w / 2 && c.y >= 0 && c.y < S.h

; The settings panel at its full size, with a little room around it. The panel changes
; shape as it opens and between tabs, and a click there is never a click somewhere else.
OverPanel(c) => Abs(c.x) < Max(S.w, PANEL) / 2 + EAR + 6 && c.y >= 0 && c.y < Max(S.h, PanelHeight()) + 8

HeaderButton(c) {
    if !(Over(c) && c.y < HEADER)
        return ""
    for i, name in ["close", "pin", "settings"]
        if (Abs(c.x - (S.w / 2 - 24 - 32 * (i - 1))) < 15)
            return name
    return ""
}

HitAt(c) {
    x := c.x + S.w / 2
    for hit in S.hits
        if (x >= hit.x && x < hit.x + hit.w && c.y >= hit.y && c.y < hit.y + hit.h)
            return hit
    return 0
}

; Which edges the mouse is on: {x: -1, 0 or 1, y: 0 or 1}, or 0 for none.
EdgeAt(c) {
    if (S.phase != "open" || !Over(c) || c.y < HEADER)
        return 0
    bottom := c.y > S.h - FOOT
    reach := bottom ? 40 : FRAME + 1             ; corners are generous
    side := c.x < reach - S.w / 2 ? -1 : c.x > S.w / 2 - reach ? 1 : 0
    if (O.place && side = O.place)               ; that side is fixed to the screen edge
        side := 0
    return side || bottom ? {x: side, y: bottom ? 1 : 0} : 0
}

OnSetCursor(wParam, lParam, msg, hwnd) {
    if (hwnd != Notch.Hwnd)
        return
    c := Cursor(), edge := S.sizing ? S.sizing.edge : EdgeAt(c)
    if edge
        shape := !edge.y ? 32644 : !edge.x ? 32645 : edge.x > 0 ? 32642 : 32643
    else if (S.phase = "settings" ? HitAt(c) : S.phase != "open" || HeaderButton(c))
        shape := 32649
    else
        shape := 32512
    DllCall("SetCursor", "Ptr", DllCall("LoadCursor", "Ptr", 0, "Ptr", shape, "Ptr"))
    return true
}

; Follow the mouse while an edge is held. Centred, so both sides move together.
UpdateSizing(c) {
    z := S.sizing
    if GetKeyState("LButton", "P") {
        z.heldAt := S.t
    } else {
        if (S.t - z.heldAt < 0.1)                ; the click can arrive before the button state does
            return
        S.sizing := 0
        DllCall("ReleaseCapture")
        SaveSize()
        return
    }
    dx := c.x * DPI + Middle(S.w) - (z.x * DPI + z.middle)
    dy := (c.y - z.y) * DPI
    w := Max(Round(z.w + dx * z.edge.x * (O.place ? 1 : 2)), Round(360 * BASE))
    h := Max(Round(z.h + dy * z.edge.y), Round(260 * BASE))
    if (w = S.cw && h = S.ch)
        return
    S.cw := w, S.ch := h
    PlaceApp()
    S.w := S.cw / DPI + 2 * FRAME, S.h := S.ch / DPI + HEADER + FOOT, S.vw := 0.0, S.vh := 0.0
}

; Double-clicking the header stretches the app to full height, and back again.
ToggleTall() {
    full := Area().workH - Px(HEADER + FOOT)
    if (S.ch < full - 2)
        S.shortH := S.ch, S.ch := full
    else
        S.ch := S.HasProp("shortH") ? S.shortH : Round(680 * BASE)
    PlaceApp()
    SaveSize()
    Pace(15)
}

OpenSettings() {
    S.apps := ListApps()
    if (S.phase = "open" || S.phase = "opening") {
        S.next := "settings"
        Close()
    } else {
        SetPhase("settings")
    }
}

CloseSettings() {
    if S.hook
        S.hook.Stop()
    S.slider := 0
    SetPhase("pill")
}

; ==================== Install ====================
; The downloaded exe offers to move in: a copy in the user's apps folder (no administrator
; needed, and the updater can replace it), icons on the desktop and in the Start menu, and an
; entry in Windows' list of installed apps. Then the download can be deleted.
;   Notchkin.exe /install     install without asking
;   Notchkin.exe /portable    run from where it is, without asking
;   Notchkin.exe /uninstall   remove it (add /quiet to skip the question)

Installed() => A_ScriptFullPath = HOME "\Notchkin.exe"

; True for the Microsoft Store copy. Windows installs, updates and removes that one,
; so none of the code below that does those things may run in it.
Packaged() {
    static answer := -1
    if (answer = -1) {
        length := 0                              ; 15700 means "this process is in no package"
        answer := DllCall("GetCurrentPackageFullName", "UInt*", &length, "Ptr", 0, "Int") != 15700
    }
    return answer
}

Setup() {
    if Packaged()
        return
    arg := A_Args.Length ? A_Args[1] : ""
    if (arg = "/uninstall")
        Uninstall(A_Args.Length > 1 && A_Args[2] = "/quiet")
    if (!A_IsCompiled || Installed() || arg = "/portable")
        return
    if (arg != "/install") {
        if Load("portable", 0)
            return
        if (MsgBox("Install Notchkin on this PC?`n`nYes keeps it with your apps and adds a desktop icon, "
            . "so the file you downloaded can be deleted.`nNo runs it from where it is.", "Notchkin", "YesNo Iconi") != "Yes") {
            Save("portable", 1)
            return
        }
    }
    target := HOME "\Notchkin.exe"
    try {
        CloseOlderCopies()                       ; an installed copy may be running
        DirCreate(HOME)
        FileCopy(A_ScriptFullPath, target, true)
        FileCreateShortcut(target, A_Desktop "\Notchkin.lnk", HOME, , "Notchkin")
        FileCreateShortcut(target, A_Programs "\Notchkin.lnk", HOME, , "Notchkin")
        for name, value in Map("DisplayName", "Notchkin", "DisplayVersion", VERSION, "DisplayIcon", target
            , "InstallLocation", HOME, "UninstallString", '"' target '" /uninstall'
            , "QuietUninstallString", '"' target '" /uninstall /quiet', "URLInfoAbout", RegExReplace(RELEASES, "/releases.*"))
            RegWrite(value, "REG_SZ", UNINSTALL_KEY, name)
        RegWrite(1, "REG_DWORD", UNINSTALL_KEY, "NoModify")
        RegWrite(1, "REG_DWORD", UNINSTALL_KEY, "NoRepair")
        Save("portable", 0)
        Run('"' target '"')
        ExitApp()
    } catch as problem {
        MsgBox("Notchkin could not be installed, so it will run from here.`n`n" problem.Message, "Notchkin", "Icon!")
    }
}

Uninstall(quiet) {
    if (!quiet && MsgBox("Remove Notchkin and its settings from this PC?", "Notchkin", "YesNo Icon?") != "Yes")
        ExitApp()
    CloseOlderCopies()                           ; puts the app's window back where it was
    for link in [A_Desktop, A_Programs, A_Startup]
        try FileDelete(link "\Notchkin.lnk")
    try RegDeleteKey(UNINSTALL_KEY)
    try FileDelete(SETTINGS)
    try DirDelete(RegExReplace(SETTINGS, "\\[^\\]+$"))          ; only if nothing else is in it
    ; A running program cannot delete itself, so a hidden command does it a moment later.
    exe := HOME "\Notchkin.exe"
    Run(A_ComSpec ' /c ping -n 3 127.0.0.1 >nul & del /q "' exe '" "' exe '.old" "' exe '.new" & rmdir "' HOME '"', , "Hide")
    ExitApp()
}

; ==================== Updates ====================
; Notchkin asks GitHub which release is newest: one request for a web address, with nothing
; about you in it. A newer one is downloaded from the same place and swapped in while the
; notch is closed. Off in Settings > Behaviour; the menu's "Check for updates" always works.

DailyCheck() {
    if O.autoUpdate
        CheckForUpdate()
}

CheckForUpdate(manual := false) {
    if (S.req || S.update)                       ; already asking, or already installing
        return
    S.manual := manual
    feed := EnvGet("NOTCHKIN_UPDATE_FEED")       ; the tests name a version and a local file here
    if feed {
        lines := FileExist(feed) ? StrSplit(FileRead(feed), "`n", "`r") : [""]
        FoundRelease(lines[1], lines.Length > 1 ? lines[2] : "")
        return
    }
    try {
        S.req := ComObject("WinHttp.WinHttpRequest.5.1")
        S.req.Open("HEAD", RELEASES, true)       ; GitHub answers with the address of the newest release
        S.req.SetRequestHeader("User-Agent", "Notchkin")
        S.req.Send()
        S.reqAt := A_TickCount
        SetTimer(PollUpdate, 300)
    } catch {
        S.req := 0
        FoundRelease("")
    }
}

; The request runs in the background so the notch never freezes on a slow connection.
PollUpdate() {
    newest := "", done := true
    try {
        if S.req.WaitForResponse(0) {
            if RegExMatch(S.req.Option[1], "/tag/v?(\d+(\.\d+)*)$", &m)
                newest := m[1]
        } else {
            done := A_TickCount - S.reqAt > 15000
        }
    }
    if !done
        return
    SetTimer(PollUpdate, 0)
    S.req := 0
    FoundRelease(newest)
}

FoundRelease(newest, source := "") {
    manual := S.manual
    S.manual := false
    if (newest = "" || VerCompare(newest, VERSION) <= 0) {
        if manual
            Say(newest = "" ? "Couldn't check for updates" : "You have the newest Notchkin", 3)
        return
    }
    S.update := {version: newest, source: source || RELEASES "/download/" (A_IsCompiled ? "Notchkin.exe" : "notchkin.ahk")}
    SetTimer(UpdateWhenIdle, 1000)
}

; Never in the middle of something: wait until the notch is closed and the mouse is elsewhere.
UpdateWhenIdle() {
    if (S.phase != "pill" || S.hover || S.tips.Length || S.t < S.messageUntil)
        return
    SetTimer(UpdateWhenIdle, 0)
    Say("Updating to Notchkin " S.update.version "...", 8)
    SetTimer(InstallUpdate, -500)                ; after the message has been drawn
}

; Windows lets a running program be renamed but not overwritten, so the old file steps aside.
InstallUpdate() {
    u := S.update, here := A_ScriptFullPath, fresh := here ".new", aside := here ".old"
    try {
        if FileExist(u.source)
            FileCopy(u.source, fresh, 1)
        else
            Download("*0 " u.source, fresh)
        data := FileRead(fresh, "RAW")
        if (data.Size < 20000 || A_IsCompiled && StrGet(data, 2, "CP0") != "MZ"
            || !A_IsCompiled && !InStr(StrGet(data, "UTF-8"), "#Requires AutoHotkey"))
            throw Error("not a Notchkin file")
        FileMove(here, aside, 1)
        try {
            FileMove(fresh, here)
        } catch as problem {
            FileMove(aside, here)
            throw problem
        }
        Save("updatedTo", u.version)
        Save("lastUpdate", u.version)
        Run(A_IsCompiled ? '"' here '"' : '"' A_AhkPath '" "' here '"')
        ExitApp()
    } catch as problem {
        try FileDelete(fresh)
        Save("updateProblem", problem.Message " (line " problem.Line ")")   ; for bug reports
        S.update := 0                            ; try again at the next check
        Say("Couldn't update. Get it from GitHub", 5)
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
    S.hover := Over(c)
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

    down := DllCall("GetAsyncKeyState", "Int", 1, "Short") != 0      ; also catches clicks between two checks
    if (S.phase = "settings") {
        if S.slider
            GetKeyState("LButton", "P") ? S.slider.act.Call(c.x + S.w / 2) : (S.slider := 0)
        else if (down && !S.wasDown && !OverPanel(c) && S.t - S.since > 0.4)   ; clicked somewhere else
            CloseSettings()
        S.wasDown := down
        return
    }
    S.wasDown := down

    if (S.phase = "open") {
        if S.sizing {
            UpdateSizing(c)
            return
        }
        if (c.y > HEADER && S.hover && EdgeAt(c))   ; keep the edges above the app's own border
            RaiseNotch()
        if !Visible(S.id) {                     ; closed with its own X button
            HideApp()
            S.cover := 1.0
            SetPhase("closing")
            return
        }
        FollowResize()
        SampleApp()
        if (WinActive(Notch.Hwnd) && !down)     ; keep typing in the app after using the header
            try WinActivate(S.id)
        active := ""
        try active := WinGetProcessName("A")
        if (!O.autoClose || S.pinned || active = "" || active = App.exe || WinActive(Notch.Hwnd) || GetKeyState("LButton", "P"))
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
    if (O.openOnHover && S.hover && S.t - S.hoverSince > O.hoverDelay / 100) {
        Open()
        return
    }
    if (S.t < S.slowAt)
        return
    S.slowAt := S.t + 0.15
    if (S.t > S.messageUntil && !S.tips.Length && WinActive(AppWindows())) {                      ; opened from the taskbar: pull it in
        if (O.quickEntry && IsQuickEntry(WinExist("A"))) {
            Send("{Esc}")                        ; its own way of closing
            Open()
            return
        }
        main := FindApp()
        if (main && WinActive(main)) {
            if (main != S.id)
                S.id := main, S.original := 0
            BeginOpening()
            return
        }
    }
    S.full := ShouldHide()
}

; Claude's tray icon opens a small floating box of its own. Tell it apart from the main
; window: it floats above everything or stays off the taskbar, and it is small.
IsQuickEntry(id) {
    try {
        if (!id || id = S.id || App.exe != CLAUDE_APP.exe || !Visible(id) || !(WinGetExStyle(id) & 0x88))
            return false
        M := Area()
        WinGetPos(, , &w, &h, id)
        return h < M.h * 0.45 && w < M.w * 0.7
    }
    return false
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
    x := c.x * DPI + Middle(S.w) - M.x, y := c.y * DPI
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
        if (w != S.cw || h != S.ch || Abs(x + i[1] - AppX(S.cw)) > 1 || y + i[2] != M.y + Px(HEADER)) {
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
    c := DllCall("gdi32\GetPixel", "Ptr", dc, "Int", AppX(S.cw) + S.cw // 2, "Int", M.y + Px(HEADER) + 4, "UInt")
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
        tw := S.cw / DPI + 2 * FRAME, th := S.ch / DPI + HEADER + FOOT
    else if (p = "settings")
        tw := PANEL, th := PanelHeight()
    else if card
        tw := 330, th := 84
    else if busy
        tw := 290, th := 44
    else
        tw := O.showClock ? 148 : 58, th := 34

    k := big ? 210 : 330, c := big ? 25 : 23
    if (O.speed = 0)
        k *= 0.5, c *= 0.78
    else if (O.speed = 2)
        k *= 2.2, c *= 1.6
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
            SetPhase(S.next || "closing")
            S.next := ""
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
    S.aIdle := Ease(S.aIdle, p != "settings" && !big && !card && !busy && settled, 14, dt)
    S.aCard := Ease(S.aCard, (card || busy) && settled && p != "settings", 14, dt)
    S.aSet := Ease(S.aSet, p = "settings" && S.h > th * 0.8, 14, dt)
    S.fade := Ease(S.fade, p = "pill" && !S.hover && !busy ? O.opacity / 100 : 1, 8, dt)
    S.aOpen := Ease(S.aOpen, big && S.h > 120, 12, dt)
    S.glow := Ease(S.glow, p = "launching" ? 0.75 + 0.25 * Sin(S.t * 6) : S.hover && !big && p != "settings" ? 0.45 : 0, 4, dt)

    ; The character: where it sits, where it looks, how it spins.
    S.mx := Ease(S.mx, card ? 44 : p = "pill" && !busy && !O.showClock ? tw / 2 : p = "settings" ? 30 : 22, 13, dt)
    S.my := Ease(S.my, card ? 42 : busy ? 22 : big ? 21 : p = "settings" ? 28 : 17, 13, dt)
    S.mr := Ease(S.mr, card ? 23 : p = "settings" ? 14 : busy || big ? 11 : 9, 13, dt)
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

    if (Abs(cur.x - S.curX) + Abs(cur.y - S.curY) > 1)
        S.movedAt := S.t
    S.curX := cur.x, S.curY := cur.y
    still := S.t - S.movedAt > 0.5

    ; Slow down when nothing is happening, to stay light on the CPU.
    calm := (p = "pill" && !S.hover && !busy || p = "open" && !S.sizing || p = "settings" && !S.slider && still) && Abs(S.vw) + Abs(S.vh) < 1
        && Abs(tw - S.w) < 0.5 && Abs(S.spin - Round(S.spin / 360) * 360) < 1 && S.t > S.happyUntil
        && S.t - S.since > 1 && !tinting && S.t < S.blinkAt
        && Abs(S.tuckY - S.tuck) < 0.01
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
        ; Cut on whole screen pixels, one inside the app's own edge all round. Cut exactly on
        ; the edge, rounding can leave a hairline where the desktop shows through.
        left := Round(Middle(S.w) - pw / 2)
        hole := RoundRect((AppX(S.cw) - left + 1) / DPI, (Px(HEADER) + 1) / DPI, (S.cw - 2) / DPI, (S.ch - 2) / DPI, 10)
        Gp("SetCompositingMode", "Ptr", gfx, "Int", 1)
        FillPath(hole, Alpha(body, S.cover))
        Gp("SetCompositingMode", "Ptr", gfx, "Int", 0)
        Gp("DeletePath", "Ptr", hole)
    }

    ; Contents
    if (S.aIdle > 0.02 && O.showClock)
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
        ; Handle for resizing, with the size shown while dragging
        edge := S.sizing ? S.sizing.edge : EdgeAt(Cursor())
        wide := edge && edge.y ? 34 : 22
        Line(x + S.w / 2 - wide, S.h - FOOT / 2, x + S.w / 2 + wide, S.h - FOOT / 2, 4, Alpha(edge ? O.colour : ink, S.aOpen * (edge ? 1 : 0.28)))
        if S.sizing
            Text(Round(S.cw / BASE) " × " Round(S.ch / BASE), x + S.w / 2 - 80, 0, 160, HEADER, 13, Alpha(ink, 0.9), 1)
        else if (over := HeaderButton(Cursor()))     ; say what the button under the mouse does
            Text(over = "close" ? "Close" : over = "settings" ? "Settings" : S.pinned ? "Let it close" : "Keep open"
                , x + S.w - 260, 0, 150, HEADER, 11, Alpha(ink, S.aOpen * 0.6), 2)
    }
    if (S.aSet > 0.02)
        DrawSettings(x, S.aSet)
    DrawCharacter(x + S.mx, S.my, S.mr)

    pos := Buffer(8), size := Buffer(8), src := Buffer(8, 0)
    NumPut("Int", Round(Middle(S.w) - pw / 2), "Int", M.y, pos)
    NumPut("Int", pw, "Int", ph, size)
    DllCall("UpdateLayeredWindow", "Ptr", Notch.Hwnd, "Ptr", 0, "Ptr", pos, "Ptr", size
        , "Ptr", G.dc, "Ptr", src, "UInt", 0, "UInt*", 0x01000000 | Round(S.fade * 255) << 16, "UInt", 2)
}

; Pip: a round-petalled little creature whose eyes follow the mouse.
DrawCharacter(cx, cy, r) {
    asleep := S.phase = "pill" && !S.hover && O.naps && S.t - S.lastFun > 90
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
    y := HEADER / 2, over := HeaderButton(Cursor())
    overClose := over = "close", overPin := over = "pin"
    if over
        Oval(right - (overClose ? 24 : overPin ? 56 : 88), y, 13, 13, Alpha(rgb, a * 0.16))
    ; Close: a chevron pointing back up into the notch
    ink := Alpha(rgb, a * (overClose ? 1 : 0.65))
    Line(right - 29, y + 2.5, right - 24, y - 2.5, 1.8, ink)
    Line(right - 24, y - 2.5, right - 19, y + 2.5, 1.8, ink)
    ; Pin: coloured when on
    ink := S.pinned ? Alpha(O.colour, a) : Alpha(rgb, a * (overPin ? 1 : 0.65))
    Oval(right - 56, y - 2.5, 4, 4, ink)
    Line(right - 56, y, right - 56, y + 7, 1.8, ink)
    ; Settings: two little sliders
    ink := Alpha(rgb, a * (over = "settings" ? 1 : 0.65))
    Line(right - 94, y - 3.5, right - 82, y - 3.5, 1.6, ink), Oval(right - 85, y - 3.5, 2.6, 2.6, ink)
    Line(right - 94, y + 3.5, right - 82, y + 3.5, 1.6, ink), Oval(right - 91, y + 3.5, 2.6, 2.6, ink)
}

; ==================== Settings panel ====================
; Drawn fresh every frame. Each control adds itself to U.hits. The finished list becomes
; S.hits in one step, because a click can arrive halfway through a frame.

PanelRows() => S.tab = 1 ? 9 : S.tab = 2 ? (Packaged() ? 12 : 13) : S.tab = 3 ? 3 : Min(Max(S.apps.Length, 1), 9)
PanelHeight() => 104 + PanelRows() * ROW + 38

DrawSettings(x, a) {
    U.hits := [], U.x := x, U.a := a, U.y := 104, U.live := a > 0.6 && S.phase = "settings"
    c := Cursor(), U.mx := c.x + S.w / 2, U.my := c.y
    Text("Settings", x + 54, 12, 200, 32, 17, Alpha(0xFFFFFF, a), 0)
    UiButton(PANEL - 78, 15, 58, 26, "Done", true, (*) => CloseSettings())
    UiSegments(18, 56, PANEL - 36, 32, TABS, S.tab, PickTab)

    switch S.tab {
        case 1:
            UiSwatches("Colour")
            UiSlider("Any colour", 0, 359, Integer(Load("hue", 232)), "", PickHue)
            UiChoice("Notch size", ["Small", "Normal", "Large", "Huge"], [85, 100, 120, 145], "scale")
            UiChoice("Position", ["Left", "Centre", "Right"], [-1, 0, 1], "place")
            UiChoice("Animations", ["Relaxed", "Normal", "Snappy"], [0, 1, 2], "speed")
            UiSlider("Opacity when resting", 20, 100, O.opacity, "%", SetOption.Bind("opacity"))
            UiToggle("Blend into the app's colour", "matchApp")
            UiToggle("Show the clock", "showClock")
            UiToggle("24-hour clock", "clock24")
        case 2:
            UiSlider("App width", 360, MaxAppSize().w, AppSize().w, " px", SetAppSize.Bind("w"))
            UiSlider("App height", 260, MaxAppSize().h, AppSize().h, " px", SetAppSize.Bind("h"))
            UiChoice("Hide the notch", ["Never", "Full screen", "Maximized too"], ["never", "full", "max"], "hideBehind", 300)
            UiNote(Map("never", "Always stays on top, even over games and videos."
                , "full", "Hides for games, full-screen videos and F11."
                , "max", "Also hides when a window is maximized (the square button by its X).")[O.hideBehind])
            UiToggle("Open on hover", "openOnHover")
            UiSlider("Hover delay", 10, 150, O.hoverDelay, " ms", SetOption.Bind("hoverDelay"), 10)
            UiToggle("Close when I click away", "autoClose")
            UiToggle("Go back to my last window on close", "returnFocus")
            UiToggle("Follow my mouse between monitors", "followMouse")
            UiToggle("Open here instead of Claude's quick entry", "quickEntry")
            UiToggle("Pip naps when it's quiet", "naps")
            if Packaged() {                      ; Windows owns the switch for a Store app
                y := UiLabel("Start with Windows  ·  v" VERSION)
                UiButton(PANEL - 190, y + 5, 170, 27, "Open Windows settings", false, (*) => Run("ms-settings:startupapps"))
            } else {
                UiToggle("Start with Windows", "startup")
                UiToggle("Update automatically  ·  v" VERSION, "autoUpdate")
            }
        case 3:
            UiRecorder("Open or close", "keys")
            UiRecorder("Ask about selected text", "askKeys")
            UiNote("Click a shortcut, then press the keys you want.")
        case 4:
            for item in S.apps {
                if (A_Index > 9)
                    break
                UiApp(item)
            }
    }
    armed := S.t < S.resetArmed
    foot := PanelHeight() - 34
    Text(armed ? "Click again to reset everything" : "Reset to defaults", x + 22, foot, 220, 24, 11, Alpha(armed ? 0xFF8A80 : 0xFFFFFF, a * (armed ? 1 : 0.45)), 0)
    UiHit(18, foot, 200, 24, (*) => ResetSettings())
    S.hits := U.hits
}

UiHit(x, y, w, h, act, slide := false) {
    if U.live
        U.hits.Push({x: x, y: y, w: w, h: h, act: act, slide: slide})
    return U.live && U.mx >= x && U.mx < x + w && U.my >= y && U.my < y + h
}

UiLabel(label) {
    Text(label, U.x + 22, U.y, 260, ROW, 13, Alpha(0xFFFFFF, U.a * 0.88), 0)
    U.y += ROW
    return U.y - ROW
}

; A dimmer line that explains the control above it.
UiNote(note) {
    Text(note, U.x + 22, U.y - 4, PANEL - 44, ROW - 8, 12, Alpha(0xFFFFFF, U.a * 0.5), 0)
    U.y += ROW
}

Box(x, y, w, h, r, argb) {
    path := RoundRect(U.x + x, y, w, h, r)
    FillPath(path, argb)
    Gp("DeletePath", "Ptr", path)
}

UiButton(x, y, w, h, label, strong, act) {
    over := UiHit(x, y, w, h, act)
    Box(x, y, w, h, h / 2, strong ? Alpha(O.colour, U.a * (over ? 1 : 0.85)) : Alpha(0xFFFFFF, U.a * (over ? 0.2 : 0.12)))
    Text(label, U.x + x, y, w, h, 12, Alpha(strong ? 0x14121F : 0xFFFFFF, U.a), 1)
}

; A row of joined buttons. act receives the index of the one clicked.
UiSegments(x, y, w, h, labels, current, act) {
    Box(x, y, w, h, h / 2, Alpha(0xFFFFFF, U.a * 0.09))
    each := w / labels.Length
    key := x "," y
    S.knobs[key] := S.knobs.Has(key) ? S.knobs[key] + (current - S.knobs[key]) * 0.35 : current
    Box(x + (S.knobs[key] - 1) * each + 2, y + 2, each - 4, h - 4, h / 2 - 2, Alpha(O.colour, U.a * 0.9))
    for i, label in labels {
        over := UiHit(x + (i - 1) * each, y, each, h, ((n, *) => act(n)).Bind(i))
        on := Abs(S.knobs[key] - i) < 0.5
        Text(label, U.x + x + (i - 1) * each, y, each, h, 12, Alpha(on ? 0x14121F : 0xFFFFFF, U.a * (on || over ? 1 : 0.65)), 1)
    }
}

UiChoice(label, labels, values, key, width := 250) {
    y := UiLabel(label), current := 1
    for i, value in values
        if (value = O.%key%)
            current := i
    UiSegments(PANEL - 20 - width, y + 5, width, 27, labels, current, (i) => SetOption(key, values[i]))
}

UiToggle(label, key) {
    y := UiLabel(label)
    on := key = "startup" ? FileExist(STARTUP_LINK) != "" : O.%key%
    S.knobs[key] := S.knobs.Has(key) ? S.knobs[key] + (on - S.knobs[key]) * 0.35 : on
    q := S.knobs[key], x := PANEL - 62
    UiHit(14, y, PANEL - 28, ROW, key = "startup" ? (*) => ToggleStartup() : FlipOption.Bind(key))
    Box(x, y + 7, 42, 23, 11.5, Alpha(0xFFFFFF, U.a * 0.16))
    Box(x, y + 7, 42, 23, 11.5, Alpha(O.colour, U.a * q))
    Oval(U.x + x + 11.5 + 19 * q, y + 18.5, 8.5, 8.5, Alpha(0xFFFFFF, U.a))
}

; act receives the new value. step rounds it, and unit is shown after the number.
UiSlider(label, low, high, value, unit, act, times := 1) {
    y := UiLabel(label), w := 190, x := PANEL - 24 - w, mid := y + ROW / 2
    q := Max(0, Min(1, (value - low) / (high - low)))
    UiHit(x - 8, y, w + 16, ROW, (px) => act(Round(low + Max(0, Min(1, (px - x) / w)) * (high - low))), true)
    if (unit = "") {
        Loop 24                                     ; the colour slider shows its colours
            Line(U.x + x + (A_Index - 1) * w / 24, mid, U.x + x + A_Index * w / 24, mid, 6, Alpha(HueColour((A_Index - 0.5) * 15), U.a))
    } else {
        Line(U.x + x, mid, U.x + x + w, mid, 5, Alpha(0xFFFFFF, U.a * 0.16))
        Line(U.x + x, mid, U.x + x + w * q, mid, 5, Alpha(O.colour, U.a))
        Text(value * times unit, U.x + x - 88, y, 72, ROW, 12, Alpha(0xFFFFFF, U.a * 0.6), 2)
    }
    Oval(U.x + x + w * q, mid, 8.5, 8.5, Alpha(0xFFFFFF, U.a))
}

UiSwatches(label) {
    y := UiLabel(label) + ROW / 2, x := PANEL - 32 - 34 * (PALETTE.Count - 1)
    for name, rgb in PALETTE {
        over := UiHit(x - 15, y - 15, 30, 30, SetOption.Bind("colour", rgb))
        if (rgb = O.colour)
            Oval(U.x + x, y, 13, 13, Alpha(0xFFFFFF, U.a)), Oval(U.x + x, y, 11, 11, Alpha(0, U.a))
        Oval(U.x + x, y, over ? 10 : 9, over ? 10 : 9, Alpha(rgb, U.a))
        x += 34
    }
}

UiRecorder(label, which) {
    y := UiLabel(label), busy := S.recording = which
    UiButton(PANEL - 190, y + 5, 170, 27, busy ? "Press keys (Esc cancels)" : KeyLabel(O.%which%), busy, RecordShortcut.Bind(which))
}

UiApp(item) {
    y := U.y, on := item.exe = App.exe
    over := UiHit(14, y, PANEL - 28, ROW - 3, (*) => PickApp(item))
    if (on || over)
        Box(14, y, PANEL - 28, ROW - 3, 10, Alpha(on ? O.colour : 0xFFFFFF, U.a * (on ? 0.28 : 0.1)))
    Text(item.name, U.x + 28, y, 260, ROW - 3, 13, Alpha(0xFFFFFF, U.a), 0)
    if on
        Text("In the notch", U.x + PANEL - 150, y, 122, ROW - 3, 11, Alpha(0xFFFFFF, U.a * 0.6), 2)
    U.y += ROW
}

PickTab(i) {
    S.tab := i
    if (i = 4)
        S.apps := ListApps()
    if S.hook
        S.hook.Stop()
}

PickApp(item) {
    if (item.exe = App.exe)
        Open()
    else
        SwitchApp(item, item.id)
}

PickHue(hue) {
    Save("hue", hue)
    SetOption("colour", HueColour(hue))
}

HueColour(hue) {
    rgb := 0
    for shift in [0, 8, 4] {
        k := Mod(shift + hue / 30, 12)
        v := 0.69 - 0.27 * Max(-1, Min(k - 3, 9 - k, 1))
        rgb := rgb << 8 | Round(v * 255)
    }
    return rgb
}

AppSize() => {w: S.cw ? Round(S.cw / BASE) : Integer(Load(App.exe " width", 860))
    , h: S.ch ? Round(S.ch / BASE) : Integer(Load(App.exe " height", 680))}

MaxAppSize() {
    M := Area()
    return {w: Round((M.w - 2 * Px(FRAME + EAR)) / BASE), h: Round((M.workH - Px(HEADER + FOOT)) / BASE)}
}

SetAppSize(side, value) {
    size := AppSize()
    size.%side% := value
    S.cw := Round(size.w * BASE), S.ch := Round(size.h * BASE)
    SaveSize()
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
AppX(width) => Round(Middle(width / DPI + 2 * FRAME) - width / 2)

; Horizontal centre, on screen, of a notch this wide.
Middle(width) {
    M := Area()
    if !O.place
        return M.x + M.w / 2
    offset := (width / 2 + EAR + 12) * DPI
    return O.place < 0 ? M.x + offset : M.x + M.w - offset
}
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
    return {x: (NumGet(pt, 0, "Int") - Middle(S.w)) / DPI, y: (NumGet(pt, 4, "Int") - M.y) / DPI}
}

Greeting() {
    hour := Integer(A_Hour)
    return hour < 5 ? "Up late?" : hour < 12 ? "Good morning" : hour < 18 ? "Good afternoon" : "Good evening"
}

; "^+Space" -> "Ctrl Shift Space"
KeyLabel(keys := "") {
    keys := keys || O.keys
    RegExMatch(keys, "^([\^+!#]*)(.+)$", &m)
    label := ""
    for sign in StrSplit(m[1])
        label .= Map("^", "Ctrl ", "!", "Alt ", "#", "Win ", "+", "Shift ")[sign]
    return label (StrLen(m[2]) = 1 ? StrUpper(m[2]) : m[2])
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

; What fills the notch's monitor: "full" (a game, a full-screen video), "max" (a maximized
; window) or "". Looks at the front window there, even when another monitor has the focus.
; Title-bar flags are no use here: many apps draw their own bar, and some full-screen apps keep the flag.
Filling() {
    M := Area()
    for id in WinGetList() {
        try {
            style := WinGetExStyle(id), state := WinGetMinMax(id)
            if (id = Notch.Hwnd || state = -1 || (style & 0x080000A0))   ; tool, click-through and overlay windows
                continue
            if (WinGetClass(id) ~= "^(Progman|WorkerW|Shell_|Windows\.UI\.Core|XamlExplorerHost|MultitaskingView|ForegroundStaging)")
                continue                                                ; desktop, taskbar, Start, search, Alt+Tab
            v := VisibleRect(id), midX := (v.l + v.r) / 2, midY := (v.t + v.b) / 2
            if (midX < M.x || midX >= M.x + M.w || midY < M.y || midY >= M.y + M.h)
                continue
            covers := v.l <= M.x && v.t <= M.y && v.r >= M.x + M.w && v.b >= M.y + M.h
            ; A maximized window stops at the taskbar. With no taskbar in the way (auto-hide,
            ; second monitor) it covers everything too, so trust its maximized state there.
            if (covers && (state != 1 || M.workH < M.h))
                return "full"
            if (state = 1)
                return "max"
            if (style & 8)                       ; a small always-on-top window, such as a pop-out video
                continue
            return ""
        }
    }
    return ""
}

ShouldHide() {
    if (O.hideBehind = "never")
        return false
    state := Filling()
    return state = "full" || state = "max" && O.hideBehind = "max"
}

; Where a window appears to be, without its invisible resize borders.
VisibleRect(id) {
    rc := Buffer(16, 0)
    if !DllCall("dwmapi\DwmGetWindowAttribute", "Ptr", id, "UInt", 9, "Ptr", rc, "UInt", 16, "Int")
        return {l: NumGet(rc, 0, "Int"), t: NumGet(rc, 4, "Int"), r: NumGet(rc, 8, "Int"), b: NumGet(rc, 12, "Int")}
    WinGetPos(&x, &y, &w, &h, id)
    return {l: x, t: y, r: x + w, b: y + h}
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
