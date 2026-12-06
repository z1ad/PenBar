; PenBar desktop tests: what only real input can show. Run by hand, on an
; unlocked desktop, with your own PenBar closed (quit it from the tray):
;   AutoHotkey64.exe /ErrorStdOut tests\desktop.ahk
; It opens a small test window, types into it, clicks on it and opens the
; Windows touch keyboard, so leave the mouse and keyboard alone for about
; half a minute. Prints one line per failure and a summary; exit code 0 = all
; passed, 2 = could not run (desktop locked, or PenBar already running).
;
; Covered here: keys reaching another app (keyboard, handwriting results,
; Backspace, undo), going back to the app you were in (TrackActive /
; EnsureTarget), spotting a text field (IsEditableFocus), opening and hiding
; the pad on a click (the tap hook), the Windows touch keyboard button and a
; live update check against GitHub. PenBar runs in the same sandbox as
; tests\e2e.ahk (own settings file, no startup shortcut).
; Not automated: Win+H voice typing (its window varies between Windows
; versions) and pen / touch input (needs the hardware): check those by hand.

#Requires AutoHotkey v2.0
#SingleInstance Off
CoordMode("Mouse", "Screen")
DetectHiddenWindows false

dtPassed := 0, dtFailed := 0, dtOut := ""
DT_DIR := A_Temp "\PenBar-desktop-" A_TickCount

if !(hDesk := DllCall("OpenInputDesktop", "uint", 0, "int", 0, "uint", 0x100, "ptr")) {
    FileAppend("The desktop is locked: unlock it and run this again.`n", "*")
    ExitApp(2)
}
DllCall("CloseDesktop", "ptr", hDesk)
for h in WinGetList("PenBar ahk_class AutoHotkeyGUI")
    if WinGetPID(h) != ProcessExist() {
        FileAppend("PenBar is running: quit it from the tray first (its pad would answer the clicks too).`n", "*")
        ExitApp(2)
    }

DirCreate(DT_DIR)
IniWrite(1, DT_DIR "\PenBar.ini", "Pad", "openOnClick")     ; mouse clicks stand in for pen taps
IniWrite(0, DT_DIR "\PenBar.ini", "Pad", "openInTabletModeOnly")
EnvSet("PENBAR_TEST", "1")
EnvSet("PENBAR_INI", DT_DIR "\PenBar.ini")
OnExit((*) => (DirExist(DT_DIR) && DirDelete(DT_DIR, true)))
SetTimer(DesktopRun, -1500)
SetTimer(() => (FileAppend(dtOut "TIMEOUT: still running after 2 minutes`n", "*"), ExitApp(3)), -120000)

#Include %A_ScriptDir%\..
#Include PenBar.ahk

; ---- framework ---------------------------------------------------------------------
Check(name, got, want) {
    global dtPassed, dtFailed, dtOut
    if got == want
        return dtPassed++
    dtFailed++, dtOut .= "FAIL  " name "`n      got:  " got "`n      want: " want "`n"
}
Ok(name, cond) => Check(name, cond ? 1 : 0, 1)

; ---- the test window: another program with a text box and a button ------------------------
TARGET := "PenBar desktop target"
StartTarget() {
    f := DT_DIR "\target.ahk"
    FileAppend('#NoTrayIcon`ng := Gui("+AlwaysOnTop", "' TARGET '")`ng.SetFont("s12")`n'
        . 'g.AddEdit("w500 h160")`ng.AddButton("w240", "Not a text field")`n'
        . 'g.Show("x80 y80")`nSleep(110000)`nExitApp', f, "UTF-8")
    Run('"' A_AhkPath '" "' f '"')
    return WinWait(TARGET, , 8)
}
TargetText() => ControlGetText("Edit1", TARGET)
ClearTarget() {
    ControlSetText("", "Edit1", TARGET)
    WinActivate(TARGET), WinWaitActive(TARGET, , 2)
    ControlFocus("Edit1", TARGET)
    Sleep(200)
}
CtrlCenter(ctrl) {                                    ; a control's centre, on the screen
    ControlGetPos(&x, &y, &w, &h, ctrl, TARGET)
    WinGetClientPos(&cx, &cy, , , TARGET)
    return [cx + x + w // 2, cy + y + h // 2]
}
KbFind(v) {
    LayoutKeys()
    for k in kbKeys
        if (k.k = "char" && k.v == v) || (k.k != "char" && (k.k = v || (k.k = "send" && k.v = v)))
            return k
    throw Error("no key '" v "' on the " kbLayer " screen")
}
KbTap(v) {
    k := KbFind(v)
    KbOnDown([kbOrigin[1] + (k.l + k.r) // 2, kbOrigin[2] + (k.t + k.b) // 2]), KbOnUp()
    Sleep(60)
}
KbType(str) {
    loop parse str
        KbTap(A_LoopField = " " ? "space" : A_LoopField)
}

; ---- the tests ----------------------------------------------------------------------------
DesktopRun() {
    global dictMode
    tgt := StartTarget()
    if !tgt {
        FileAppend("The test window didn't open.`n", "*")
        ExitApp(2)
    }

    ; going back to the app you were in
    ClearTarget()
    TrackActive()
    Check("the app in front is remembered", lastWin, tgt)
    try WinActivate(bar), Sleep(300)
    EnsureTarget()
    Check("keys go back to that app", WinExist("A"), tgt)

    ; spotting a text field
    ControlFocus("Edit1", TARGET), Sleep(200)
    Ok("a text box is a text field", IsEditableFocus())
    ControlFocus("Button1", TARGET), Sleep(200)
    Ok("a button is not", !IsEditableFocus())

    ; typing on the pad's keyboard into the other app
    ShowPad("keys"), Sleep(500)
    ClearTarget()
    KbType("hello world"), Sleep(300)
    Check("the keyboard types into the app", TargetText(), "hello world")
    KbTap("back"), Sleep(200)
    Check("Backspace", TargetText(), "hello worl")
    KbTap("shift"), KbType("a"), Sleep(200)
    Check("Shift", TargetText(), "hello worlA")

    ; handwriting results and undo
    ClearTarget()
    InsertText("testing"), Sleep(400)
    Ok("a recognized word is typed", InStr(TargetText(), "testing") = 1)
    InsertText("again"), Sleep(400)
    Ok("and the next one", InStr(TargetText(), "testing again") = 1)
    SmartUndo(), Sleep(400)
    Check("undo takes back the last word", RTrim(TargetText()), "testing")
    SmartRedo(), Sleep(400)
    Check("redo puts it back", RTrim(TargetText()), "testing again")
    HidePad(), Sleep(500)

    ; a click on a text field opens the pad, a click elsewhere hides it
    InstallTapHook()
    ClearTarget()
    ControlFocus("Button1", TARGET), Sleep(300)
    p := CtrlCenter("Edit1")
    Click(p[1], p[2]), Sleep(1500)
    Ok("clicking a text field opens the pad", padVisible)
    p := CtrlCenter("Button1")
    Click(p[1], p[2]), Sleep(1500)
    Ok("clicking off it hides the pad", !padVisible)

    ; the Windows touch keyboard
    WinActivate(TARGET), ControlFocus("Edit1", TARGET), Sleep(300)
    DefaultKbButton(), Sleep(1500)
    UpdateKeyboardState()
    Ok("the Default button opens the Windows touch keyboard", winKbOn)
    DefaultKbButton(), Sleep(1500)
    UpdateKeyboardState()
    Ok("and closes it again", !winKbOn)

    ; a live update check
    try IniDelete(iniFile, "General", "lastUpdateCheck")
    CheckForUpdate(true)
    loop 80 {
        if IniRead(iniFile, "General", "lastUpdateCheck", "") != ""
            break
        Sleep(250)
    }
    Ok("GitHub answers the update check", IniRead(iniFile, "General", "lastUpdateCheck", "") != "")

    try WinClose(TARGET)
    FileAppend(dtOut dtPassed " passed, " dtFailed " failed`n", "*")
    ExitApp(dtFailed ? 1 : 0)
}
