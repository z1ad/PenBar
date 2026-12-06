; Live check, run by hand with PenBar running (it moves the mouse and opens
; Notepad, so it is not part of the automatic tests):
;   AutoHotkey64.exe /ErrorStdOut tests\live-tap.ahk
; Clicks into Notepad's text area (the pad should open) and then on its title
; bar (the pad should hide). Needs "Mouse clicks on a text field open it too"
; on, since these are mouse clicks. Exit code 0 = both happened.

#Requires AutoHotkey v2.0
#NoTrayIcon
SetTimer(() => ExitApp(2), -40000)                  ; never left hanging
DetectHiddenWindows true
CoordMode("Mouse", "Screen")

PadShown() {
    h := WinExist("PenBar Pad ahk_class AutoHotkeyGUI")
    return h && DllCall("IsWindowVisible", "ptr", h)
}
Say(t) {
    try FileAppend(t "`n", "*")
}

if !WinExist("PenBar ahk_class AutoHotkeyGUI") {
    Say("PenBar isn't running")
    ExitApp(2)
}
Run("notepad.exe")
if !WinWait("ahk_exe notepad.exe", , 8) {
    Say("Notepad didn't open")
    ExitApp(2)
}
np := WinExist("ahk_exe notepad.exe")
WinMove(200, 150, 700, 450, np), WinActivate(np)
Sleep 800
wasShown := PadShown()
Click(450, 380)                                      ; into the text area
Sleep 1200
opened := PadShown()
Click(450, 162)                                      ; the title bar: off the field
Sleep 1200
hidden := !PadShown()
WinClose(np)
Sleep 500
if WinExist("ahk_exe notepad.exe")
    ControlSend("{Tab}{Enter}", , "ahk_exe notepad.exe")   ; "Don't save" if it asks

Say("pad closed at start: " (!wasShown ? "ok" : "no (close it first)"))
Say("opens on tapping the field: " (opened ? "ok" : "FAIL"))
Say("hides on tapping elsewhere: " (hidden ? "ok" : "FAIL"))
ExitApp(opened && hidden ? 0 : 1)
