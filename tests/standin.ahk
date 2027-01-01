; A plain window that pretends to be an app, so the tests need nothing installed.
; Usage: standin.ahk <window class> <title> <x> <colour as BGR>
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
DllCall("CreateWindowExW", "UInt", 0, "Str", name, "Str", title, "UInt", 0x90000000
    , "Int", Integer(A_Args[3]), "Int", 200, "Int", 600, "Int", 400, "Ptr", 0, "Ptr", 0, "Ptr", module, "Ptr", 0, "Ptr")

; Record a paste so the tests can see what arrived.
OnMessage(0x100, (key, *) => key = 0x56 && GetKeyState("Ctrl") ? FileAppend(A_Clipboard, A_ScriptDir "\pasted.txt") : "")
; Count presses of F9, which Notchkin sends to Terminal Lounge.
OnMessage(0x100, (key, *) => key = 0x78 ? FileAppend("x", A_ScriptDir "\f9.txt") : "")
