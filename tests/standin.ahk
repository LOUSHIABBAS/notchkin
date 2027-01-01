; A plain window that pretends to be an app, so the tests need nothing installed.
; Usage: standin.ahk <window class> <title> <x> <colour as BGR> [quick]
; "quick" makes a small window that floats on top and hides on Escape, like Claude's quick entry.
#Requires AutoHotkey v2.0
#SingleInstance Off
#NoTrayIcon
Persistent
name := A_Args[1], title := A_Args[2]
module := DllCall("GetModuleHandle", "Ptr", 0, "Ptr")
proc := DllCall("GetProcAddress", "Ptr", DllCall("GetModuleHandle", "Str", "user32", "Ptr"), "AStr", "DefWindowProcW", "Ptr")
wc := Buffer(80, 0)
NumPut("UInt", 80, wc, 0), NumPut("Ptr", proc, wc, 8), NumPut("Ptr", module, wc, 24)
NumPut("Ptr", DllCall("CreateSolidBrush", "UInt", Integer(A_Args[4]), "Ptr"), wc, 48), NumPut("Ptr", StrPtr(name), wc, 64)
DllCall("RegisterClassExW", "Ptr", wc)
quick := A_Args.Length > 4
DllCall("CreateWindowExW", "UInt", quick ? 0x88 : 0, "Str", name, "Str", title, "UInt", 0x90000000
    , "Int", Integer(A_Args[3]), "Int", 200, "Int", quick ? 420 : 600, "Int", quick ? 70 : 400, "Ptr", 0, "Ptr", 0, "Ptr", module, "Ptr", 0, "Ptr")

; Record a paste so the tests can see what arrived.
OnMessage(0x100, (key, *) => key = 0x56 && GetKeyState("Ctrl") ? FileAppend(A_Clipboard, A_ScriptDir "\pasted.txt") : "")
OnMessage(0x100, (key, l, m, hwnd) => quick && key = 0x1B ? (FileAppend("x", A_ScriptDir "\esc.txt"), DllCall("ShowWindow", "Ptr", hwnd, "Int", 0)) : "")
