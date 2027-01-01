; Run after starting the packaged Notchkin. Exit 0: the notch is up and nothing asked
; to install it. 1: a message box appeared. 2: no notch at all.
#Requires AutoHotkey v2.0
Loop 60 {
    if WinExist("ahk_class #32770 ahk_exe Notchkin.exe")
        ExitApp(1)
    if WinExist("Notchkin ahk_class AutoHotkeyGUI ahk_exe Notchkin.exe") {
        Sleep(3000)
        ExitApp(WinExist("ahk_class #32770 ahk_exe Notchkin.exe") ? 1 : 0)
    }
    Sleep(500)
}
ExitApp(2)
