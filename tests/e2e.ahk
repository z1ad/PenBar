; PenBar end-to-end tests: the real PenBar.ahk, run in this process.
;   AutoHotkey64.exe /ErrorStdOut tests\e2e.ahk [section names, a pattern like "pad|docking"]
; Prints one line per failure and a summary; exit code 0 = all passed.
;
; PenBar runs in a sandbox: its own PenBar.ini in a temporary folder, no
; startup shortcut, no update check and no system-wide tap hook (see
; PENBAR_TEST in PenBar.ahk). Taps are sent to its windows as messages and
; the keys it types are caught by a fake text box (outHook), so nothing needs
; a real mouse or keyboard and the desktop may even be locked. What only real
; input can show (typing into another app, tapping its text fields,
; voice typing) is in tests\desktop.ahk.

#Requires AutoHotkey v2.0
E2E_ONLY := A_Args.Length ? A_Args[1] : ""
E2E_DIR := A_Temp "\PenBar-e2e-" A_TickCount
DirCreate(E2E_DIR)
EnvSet("PENBAR_TEST", "1")
EnvSet("PENBAR_INI", E2E_DIR "\PenBar.ini")
e2ePassed := 0, e2eFailed := 0, e2eOut := "", e2eSection := ""
OnError(E2EError)
SetTimer(E2ERun, -1500)                              ; once PenBar has started
SetTimer(() => (E2EPrint(e2eOut "TIMEOUT: still running after 5 minutes (in " e2eSection ")"), ExitApp(3)), -300000)
SetTimer(DialogWatch, 100)                           ; no message box may wait for a click
e2eExpectDialog := ""

#Include %A_ScriptDir%\..
#Include PenBar.ahk

; ---- framework ------------------------------------------------------------------
Check(name, got, want) {
    global e2ePassed, e2eFailed, e2eOut
    if got == want
        e2ePassed++
    else
        e2eFailed++, e2eOut .= "FAIL  [" e2eSection "] " name "`n      got:  " Show(got) "`n      want: " Show(want) "`n"
}
Ok(name, cond) => Check(name, !!cond, true)
Show(v) => IsObject(v) ? "(object)" : v = "" ? '""' : StrReplace(StrReplace(v, "`n", "\n"), "`t", "\t")
E2EPrint(s) {
    try FileAppend(s "`n", "*", "UTF-8")
}
E2EError(e, *) {
    global e2eFailed, e2eOut
    e2eFailed++, e2eOut .= "ERROR [" e2eSection "] " e.Message " (" e.What ", line " e.Line ")`n"
    return 1                                         ; carry on with the next section
}
Section(name, fn) {
    global e2eSection := name
    if E2E_ONLY != "" && !(name ~= "i)" E2E_ONLY)
        return
    E2EPrint("... " name), t := A_TickCount
    try fn()
    catch as e
        E2EError(e)
    Settle()
    E2EPrint("    " Round((A_TickCount - t) / 1000, 1) " s")
}
Settle(ms := 25) => Sleep(ms)
; Wait until fn() is true, at most ms: as long as it takes and no longer.
WaitFor(fn, ms := 3000) {
    t := A_TickCount
    while !(ok := fn()) && A_TickCount - t < ms
        Sleep(15)
    return !!ok
}
DialogSeen() => WaitFor(() => e2eExpectDialog = "seen")

; A message box PenBar shows is closed at once: a failure, unless the test
; expects one (e2eExpectDialog: part of its text).
DialogWatch() {
    global e2eExpectDialog, e2eFailed, e2eOut
    DetectHiddenWindows false
    for h in WinGetList("ahk_class #32770 ahk_pid " ProcessExist()) {
        text := ""
        try text := WinGetText(h)
        if e2eExpectDialog != "" && InStr(text, e2eExpectDialog)
            e2eExpectDialog := "seen"
        else
            e2eFailed++, e2eOut .= "FAIL  [" e2eSection "] unexpected message: " StrReplace(text, "`r`n", " | ") "`n"
        try WinClose(h)
    }
}                        ; let queued GUI events and timers run

; A tap on a control: the click notification its window gets (buttons, text
; and picture controls, checkboxes...).
Tap(ctrl) {
    SendMessage(0x111, DllCall("GetDlgCtrlID", "ptr", ctrl.Hwnd), ctrl.Hwnd, ctrl.Gui.Hwnd)   ; WM_COMMAND, BN/STN_CLICKED
    Settle()
}
TapBtn(b) => Tap(b.icon ? b.icon : b.label)
Toggle(cb) => (cb.Value := !cb.Value, Tap(cb))
Choose(ddl, n) => (ControlChooseIndex(n, ddl), Settle())
CtrlByText(g, text) {
    for c in g
        if c.Text == text
            return c
    throw Error("no control '" text "' in " g.Title)
}
DdlWith(g, item) {
    for c in g
        if c.Type = "DDL" && InArray(ControlGetItems(c), item)
            return c
    seen := ""
    for c in g
        if c.Type ~= "DDL|ComboBox"
            try seen .= " [" c.Type ": " JoinList(ControlGetItems(c)) "]"
            catch as e
                seen .= " [" c.Type ": " e.Message "]"
    throw Error("no list with '" item "' in " g.Title ":" seen)
}
IniGet(sec, key, def := "") => IniRead(iniFile, sec, key, def)

; ---- the fake text box: what PenBar typed -------------------------------------------
ED := {text: "", events: [], all: false}
EdReset() {
    global hist, redoStack, kbWord, curAlts, kbAuto := false
    ED.text := "", ED.events := [], ED.all := false
    hist := [], redoStack := [], kbWord := "", curAlts := []
}
EdOut(kind, s) {
    if kind = "text"
        return EdType(s)
    pos := 1, n := StrLen(s)
    while pos <= n {
        mods := ""
        while pos < n && InStr("^!+#", SubStr(s, pos, 1))
            mods .= SubStr(s, pos, 1), pos++
        if SubStr(s, pos, 1) = "{" {
            close := InStr(s, "}", , pos + 2)
            key := SubStr(s, pos + 1, close - pos - 1), pos := close + 1
        } else {
            key := SubStr(s, pos, 1), pos++
        }
        EdKey(mods, key)
    }
}
EdType(s) {
    if ED.all
        ED.text := "", ED.all := false
    ED.text .= s
}
EdKey(mods, key) {
    cnt := 1
    if RegExMatch(key, "^(\S+) (\d+)$", &m)
        key := m[1], cnt := Integer(m[2])
    if mods = "^" && key = "a"
        return ED.all := true
    if mods = "" {
        switch key, false {
            case "Backspace", "Delete":
                if ED.all
                    ED.text := "", ED.all := false
                else if key = "Backspace"
                    ED.text := SubStr(ED.text, 1, Max(0, StrLen(ED.text) - cnt))
                return
            case "Space": return EdType(" ")
            case "Enter": return EdType("`n")
            case "Tab":   return EdType("`t")
        }
        if StrLen(key) = 1
            return EdType(key)
    }
    if mods = "^" && key = "Backspace"
        return ED.text := RegExReplace(ED.text, "\S*\s*$")
    ED.events.Push(mods key)
}
Sent(ev) => InArray(ED.events, ev)

; ---- keyboard helpers -------------------------------------------------------------------
KbFind(v) {
    LayoutKeys()
    for k in kbKeys
        if (k.k = "char" && k.v == v) || (k.k != "char" && (k.k = v || (k.k = "send" && k.v = v)))
            return k
    throw Error("no key '" v "' on the " kbLayer " screen")
}
KeyPt(k) => [kbOrigin[1] + (k.l + k.r) // 2, kbOrigin[2] + (k.t + k.b) // 2]
KbTap(v) {
    p := KeyPt(KbFind(v))
    KbOnDown(p), KbOnUp()
}
KbType(str) {
    loop parse str
        KbTap(A_LoopField = " " ? "space" : A_LoopField)
}
KbResetState() {                                     ; letters, nothing held (and no recent Shift tap)
    global kbLayer := "abc", kbShift := 0, kbCaps := false, kbDown := 0, kbPopup := 0, kbLastShift := 0
    for m in ["ctrl", "alt", "win", "fn"]
        kbMods[m] := false
    LayoutKeys()
}
; screen point -> pad client point
PadPt(x, y) => ScreenToPadXY(x, y)
WriteStroke(pts) {                                   ; draw with the mouse on the writing area
    lp(p) => (p[2] << 16) | (p[1] & 0xFFFF)
    OnMouse(0, lp(pts[1]), 0x201, pad.Hwnd)
    loop pts.Length - 1
        OnMouse(1, lp(pts[A_Index + 1]), 0x200, pad.Hwnd)
    OnMouse(0, lp(pts[-1]), 0x202, pad.Hwnd)
}

; ---- bar helpers --------------------------------------------------------------------------
BarItem(icon) {
    for i, it in BAR_ITEMS
        if it[1] = icon
            return extra[i]
}
; The full bar's layout: every control inside the bar, none overlapping, and
; exactly the controls of the full bar visible.
BarLayoutProblems() {
    p := ""
    W := barExpSize[1], H := barExpSize[2]
    rects := []
    for c, q in barExpPos {
        r := {c: c, l: q[1], t: q[2], r: q[1] + q[3], b: q[2] + (q.Length > 3 ? q[4] : BTN_H)}
        if r.l < 0 || r.t < 0 || r.r > W || r.b > H
            p .= "outside:" c.Text " "
        rects.Push(r)
    }
    for i, a in rects
        for j, b in rects
            if j > i && a.l < b.r && b.l < a.r && a.t < b.b && b.t < a.b
                p .= "overlap:" a.c.Text "/" b.c.Text " "
    for c in barAll
        if c.Visible != barExpPos.Has(c)
            p .= (c.Visible ? "visible:" : "hidden:") c.Text " "
    return p
}
WinRect(g) {
    WinGetPos(&x, &y, &w, &h, g)
    return {l: x, t: y, r: x + w, b: y + h, w: w, h: h}
}
TabNames(tab) {                                      ; a tab control's tab names (TCM_GETITEMW)
    names := []
    loop SendMessage(0x1304, 0, 0, tab) {            ; TCM_GETITEMCOUNT
        text := Buffer(512, 0), item := Buffer(40, 0)
        NumPut("uint", 1, item, 0), NumPut("ptr", text.Ptr, item, 16), NumPut("int", 256, item, 24)
        SendMessage(0x133C, A_Index - 1, item.Ptr, tab)
        names.Push(StrGet(text))
    }
    return names
}
LvSpace(lv, row) {                                   ; Space on a list row ticks / unticks it, as a user would
    lv.Modify(row, "Select Focus")
    PostMessage(0x100, 0x20, 0, lv), PostMessage(0x101, 0x20, 0xC0000001, lv)
    Settle(200)
}
; Which tab (1..n) shows each control: hwnd -> tab, or -1 when it is on several.
TabsOfControls(g, tab) {
    on := Map()
    loop TabNames(tab).Length {
        n := A_Index, ControlChooseIndex(n, tab), Settle()
        for c in g
            if DllCall("IsWindowVisible", "ptr", c.Hwnd)
                on[c.Hwnd] := on.Has(c.Hwnd) ? -1 : n
    }
    return on
}
; Every visible control on the current tab lies inside the tab control.
TabFits(g, tab) {
    tab.GetPos(&tx, &ty, &tw, &th)
    for c in g {
        if c = tab || !DllCall("IsWindowVisible", "ptr", c.Hwnd) || c.Text ~= "^(Import...|Export...|Reset to defaults|Close)$"
            continue
        c.GetPos(&x, &y, &w, &h)
        if !w || !h                                  ; a spacer
            continue
        if y + h > ty + th - 4 || x + w > tx + tw - 4
            return false
    }
    return true
}
; Nothing on the expanded bar comes after the move handle (right of it on a
; horizontal bar, below it on a vertical one).
GripIsLast(vert) {
    if !barExpPos.Has(barGrip)
        return true
    gq := barExpPos[barGrip]
    for c, q in barExpPos
        if c != barGrip && (vert ? q[2] > gq[2] || (q[2] = gq[2] && q[1] > gq[1]) : q[1] > gq[1])
            return false
    return true
}
GripIsFirst(vert) {
    gq := barExpPos[barGrip]
    for c, q in barExpPos
        if c != barGrip && (vert ? q[2] < gq[2] : q[1] < gq[1])
            return false
    return true
}
HasText(g, text) {
    for c in g
        if c.Text == text
            return true
    return false
}
IsTopmost(g) => !!(WinGetExStyle(g) & 0x8)

; A small program the app-button tests can open: it writes a file and quits.
MarkerApp() {
    f := E2E_DIR "\marker.ahk"
    if !FileExist(f)
        FileAppend('#NoTrayIcon`nFileAppend("opened", A_Args[1])`nExitApp', f, "UTF-8")
    return f
}

MenuItemState(m, name) {                             ; "checked", "unchecked" or "missing"
    h := m.Handle
    loop DllCall("GetMenuItemCount", "ptr", h) {
        buf := Buffer(512)
        DllCall("GetMenuStringW", "ptr", h, "uint", A_Index - 1, "ptr", buf, "int", 256, "uint", 0x400)
        if StrGet(buf) = name
            return DllCall("GetMenuState", "ptr", h, "uint", A_Index - 1, "uint", 0x400) & 0x8 ? "checked" : "unchecked"
    }
    return "missing"
}

; ==========================================================================================
E2ERun() {
    global outHook := EdOut
    Section("start-up", TestStartup)
    Section("bar layouts", TestBarLayouts)
    Section("arrange", TestArrange)
    Section("bar states", TestBarStates)
    Section("docking", TestDocking)
    Section("screens", TestScreens)
    Section("bar buttons", TestBarButtons)
    Section("dragging by any button", TestDragging)
    Section("pad", TestPad)
    Section("pad layout", TestPadLayout)
    Section("pad resizing", TestPadResize)
    Section("keyboard typing", TestKeyboardTyping)
    Section("keyboard keys", TestKeyboardKeys)
    Section("swipe and accents", TestSwipeAccents)
    Section("handwriting", TestHandwriting)
    Section("undo and redo", TestUndoRedo)
    Section("dictation", TestDictation)
    Section("apps", TestApps)
    Section("add an app", TestAddApp)
    Section("settings window", TestSettingsWindow)
    Section("customise", TestCustomise)
    Section("look and idle", TestLook)
    Section("per app", TestProfiles)
    Section("custom keys", TestCustomKeys)
    Section("words and sentences", TestWords)
    Section("shortcut for the pad (settings)", TestPadHotkey)
    Section("export, import, reset", TestExportImport)
    Section("tray menu", TestTray)
    Section("staying on top", TestOnTop)
    Section("updates", TestUpdates)
    Section("tooltips and posture", TestMisc)
    Section("exit and restart", TestExit)
    E2EFinish()
}

E2EFinish() {
    global outHook := 0
    try CloseSettings()
    E2EPrint(e2eOut e2ePassed " passed, " e2eFailed " failed")
    code := e2eFailed ? 1 : 0
    OnExit((*) => (DirDelete(E2E_DIR, true), 0))     ; after PenBar has saved to it
    ExitApp(code)
}

; ---- start-up ---------------------------------------------------------------------------
TestStartup() {
    Ok("sandboxed settings file", iniFile = E2E_DIR "\PenBar.ini")
    Ok("startup shortcut is the sandbox's", InStr(STARTUP_LNK, A_Temp) = 1)
    Ok("startup shortcut made (Start with Windows is on by default)", FileExist(STARTUP_LNK))
    Ok("word list loaded", WORDS.Length > 1000)
    Check("words are lower case and in order", WORDS[1], StrLower(WORDS[1]))
    Ok("the bar exists", bar && WinExist(bar))
    Check("starts as one icon", barState, "tiny")
    Ok("the bar is on top", IsTopmost(bar))
    Check("default dock: floating", mode, "float")
    Check("default: labels on", barLabels, 1)
    Check("default keyboard layout", kbLayoutName, "qwerty")
    Check("all apps off by default", (n := 0, AppsOn()), 0)
    Check("the + button is on by default", appAddBtn, 1)
    Check("the tiny bar shows the pen and Dictate", tinyMinis.Length, 1)
}
AppsOn() {
    n := 0
    for a in apps
        n += a.on
    return n
}

; ---- the bar in every shape -------------------------------------------------------------
TestBarLayouts() {
    global mode, barLabels, barLines, btnSize, ICON_W, ICON_FONT, appAddBtn, floatVertical, barCtlFirst
    custom := []
    loop 3 {                                         ; three app buttons
        AddCustomApp("App " A_Index, A_AhkPath)
        custom.Push(apps[-1].id)
    }
    SetBarState("full", false)
    bad := ""
    ; hidden, as in an app that hides the toolbar: the same layout without the
    ; time Windows takes to draw some 360 toolbars
    global activeProfile := {exe: "", hide: true, pad: "usual", own: false, buttons: []}
    for m in ["float", "top", "bottom", "left", "right", "floatv"] {
        mode := m = "floatv" ? "float" : m, floatVertical := m = "floatv"
        for labels in [1, 0]
            for lines in [1, 2, 3]
                for sz in ["tiny", "small", "normal", "xlarge"]
                    for withApps in [0, 1] {
                        barLabels := labels, barLines := lines, btnSize := sz, ICON_W := SIZES[sz].w, ICON_FONT := SIZES[sz].font
                        for a in apps
                            if InArray(custom, a.id)
                                a.on := withApps
                        appAddBtn := withApps
                        BuildBar()
                        p := BarLayoutProblems()
                        tag := m " labels=" labels " lines=" lines " " sz (withApps ? " +apps" : "")
                        if p != ""
                            bad .= tag ": " p "`n"
                        vert := IsVertical()
                        if !GripIsLast(vert)
                            bad .= tag ": move is not at the end`n"
                        if !labels && lines = 1 {        ; a thin strip: one button deep
                            if (vert ? barExpSize[1] : barExpSize[2]) != (vert ? ICON_W : BTN_H) + 8
                                bad .= tag ": not one button deep`n"
                        }
                        if lines > 1 && !vert && barExpSize[2] < 2 * BTN_H
                            bad .= tag ": not " lines " rows`n"
                        if lines > 1 && !labels && (vert ? Abs(barExpPos[barGrip][1] + ICON_W / 2 - barExpSize[1] / 2) : Abs(barExpPos[barGrip][2] + BTN_H / 2 - barExpSize[2] / 2)) > 1
                            bad .= tag ": move handle not centred`n"
                        WinGetPos(, , &w, &h, bar)
                        if Abs(w - Round(barExpSize[1] * A_ScreenDPI / 96)) > 2 || Abs(h - Round(barExpSize[2] * A_ScreenDPI / 96)) > 2
                            bad .= tag ": window " w "x" h " for " barExpSize[1] "x" barExpSize[2] "`n"
                        if sz = "normal" {
                            size := barExpSize[1] "x" barExpSize[2]
                            barCtlFirst := 1, BuildBar()
                            if (p := BarLayoutProblems()) != ""
                                bad .= tag " controls first: " p "`n"
                            if !GripIsFirst(vert) || size != barExpSize[1] "x" barExpSize[2]
                                bad .= tag ": controls are not at the start`n"
                            barCtlFirst := 0                   ; (the next round builds it again)
                        }
                    }
    }
    activeProfile := 0
    Check("every layout: inside the bar, no overlaps, the right buttons shown", bad, "")
    ; the buttons each layout shows
    mode := "float", floatVertical := 0, barLabels := 1, barLines := 1, btnSize := "normal", ICON_W := 30, ICON_FONT := 12
    for a in apps
        a.on := InArray(custom, a.id)
    appAddBtn := 1
    BuildBar()
    shown := 0
    for c in barAll
        shown += c.Visible
    ; move + 12 buttons + 3 apps + "+" + settings + dock; buttons with labels count twice
    Check("full bar: every button with its label", shown, 1 + 2 * (12 + 3 + 1) + 2)
    SetBarButton("tasks", false)
    Ok("a button turned off is gone", !BarItem("tasks").icon.Visible)
    Check("turned-off buttons are saved", IniGet("Bar", "hiddenButtons"), "tasks")
    SetBarButton("tasks", true)
    Ok("and back", BarItem("tasks").icon.Visible)
    SetAppAddBtn(false)
    Check("the + button can be hidden", IniGet("Apps", "addButton"), "0")
    SetAppAddBtn(true)
    for id in ["dock", "move", "apps"] {
        SetBarButton(id, false)
        c := id = "dock" ? dockBtn.icon : id = "move" ? barGrip : barAppBtns[1].icon
        Ok("the toolbar can hide " id, !barExpPos.Has(c) && !c.Visible && BarLayoutProblems() = "")
        SetBarButton(id, true)
        c := id = "dock" ? dockBtn.icon : id = "move" ? barGrip : barAppBtns[1].icon    ; the bar was rebuilt
        Ok("and show it again: " id, barExpPos.Has(c) && c.Visible)
    }
    SetBarButton("settings", false)
    Ok("Settings always stays on the toolbar", labelsBtn.icon.Visible)
    for id in ["apps", "add", "settings", "dock", "move"]
        SetMinimalButton(id, true)
    SetBarState("tiny", false)
    Ok("the minimal view can show apps, +, settings, dock and move",
        barAppBtns[1].icon.Visible && barAddBtn.icon.Visible && labelsBtn.icon.Visible && dockBtn.icon.Visible && barGrip.Visible)
    Check("the minimal view is one line: pen, Dictate, 3 apps, +, settings, dock, move", barTinyPos.Count, 1 + 1 + 3 + 1 + 3)
    Check("with move at the end", barTinyPos[barGrip][1], m := 4 + 8 * (ICON_W + 3))
    for id in ["apps", "add", "settings", "dock", "move"]
        SetMinimalButton(id, false)
    SetBarState("full", false)
    Ok("no minimize button by default", !barExpPos.Has(compactBtn.icon) && !compactBtn.icon.Visible)
    SetMinimizeBtn(true)
    Ok("minimize button: shown", compactBtn.icon.Visible && BarLayoutProblems() = "")
    q := barExpPos[compactBtn.icon], gq := barExpPos[barGrip]
    Ok("just before move, which stays at the very end", q[1] < gq[1] && gq[1] - q[1] <= ICON_W + 8 && GripIsLast(false))
    TapBtn(compactBtn)
    Check("it shrinks the bar to the minimal view", barState, "tiny")
    SetMinimalButton("minimize", true)
    Ok("the minimal view can have a button for the whole toolbar", collapseBtn.icon.Visible)
    TapBtn(collapseBtn)
    Check("it shows it", barState, "full")
    SetMinimalButton("minimize", false)
    SetBarState("full", false), SetMinimizeBtn(false)
    SetMinimalPen(false)
    SetBarState("tiny", false)
    Ok("minimal view without the pen: Dictate only", !tinyBtn.icon.Visible && tinyMinis[1].icon.Visible && barTinyPos.Count = 1)
    SetMinimalButton("mic", false)
    Ok("but never an empty bar: the pen comes back", tinyBtn.icon.Visible && barTinyPos.Count = 1)
    SetMinimalButton("mic", true), SetMinimalPen(true)
    SetBarButton("write", false)
    SetBarState("full", false)
    Ok("the pen can be hidden on the toolbar", !BarItem("write").icon.Visible && BarLayoutProblems() = "")
    SetBarButton("write", true)
    for id in custom                                 ; leave the apps off for the next tests
        apps[AppIndex(id)].on := false
    SaveApps(), BuildBar()
    SetBarState("tiny", false)
}

; ---- the order of the buttons, and when the whole toolbar shows ------------------------------
TestArrange() {
    PosX(id) => barExpPos[BarItem(id).icon][1]
    SetBarState("full", false)
    Ok("standard order", PosX("write") < PosX("mic") && PosX("mic") < PosX("undo") && PosX("enter") < PosX("switch"))
    ShowSettings(), Tap(CtrlByText(settingsGui, "Change the order..."))
    Ok("Change the order... opens", arrangeGui)
    Pick(id) {
        for i, x in CurrentOrder()
            if x = id
                return arrangeList.Modify(i, "Select Focus")
    }
    n := arrangeList.GetCount()
    Check("a line per button and gap", n, CurrentOrder().Length)
    Pick("paste"), Tap(CtrlByText(arrangeGui, "Move up"))
    Ok("Move up", PosX("paste") < PosX("copy") && BarLayoutProblems() = "")
    Check("the moved button stays picked", arrangeList.GetText(arrangeList.GetNext(0)), "Paste")
    Ok("saved", InStr(IniGet("Bar", "order"), "paste,copy"))
    Pick("write"), Tap(CtrlByText(arrangeGui, "Add a gap"))
    Check("Add a gap", arrangeList.GetCount(), n + 1)
    arrangeList.Modify(2, "Select Focus"), Tap(CtrlByText(arrangeGui, "Remove gap"))
    Check("Remove gap", arrangeList.GetCount(), n)
    AddCustomApp("Mine", A_AhkPath)
    id := apps[-1].id
    Ok("a new app gets a place", InArray(CurrentOrder(), id))
    SetMinimalButton("copy", true), SetMinimalButton("paste", true)
    Ok("the minimal view has the same order", barTinyPos[tinyMinis[3].icon][1] < barTinyPos[tinyMinis[2].icon][1])
    SetMinimalButton("copy", false), SetMinimalButton("paste", false)
    Tap(CtrlByText(arrangeGui, "Reset order"))
    Ok("Reset order", PosX("copy") < PosX("paste") && IniGet("Bar", "order") = "")
    Tap(CtrlByText(arrangeGui, "Done"))
    Ok("Done closes it", !arrangeGui)
    IniDelete(iniFile, "Apps", id), apps.RemoveAt(AppIndex(id)), SaveApps(), BuildBar()
    ; position, from Settings
    g := settingsGui, place := DdlWith(g, "Left edge")
    for i, p in BAR_PLACES {
        Choose(place, i)
        Check("position: " p[3], mode "," (IsVertical() ? 1 : 0), p[1] "," p[2])
    }
    SetMode("left")
    Check("the list follows the bar", place.Text, "Left edge")
    Choose(place, 1)
    Choose(DdlWith(g, "At the start"), 2)
    Ok("controls at the start", GripIsFirst(false) && IniGet("Bar", "controlsFirst") = 1)
    Choose(DdlWith(g, "At the start"), 1)
    ; the whole toolbar, always
    SetBarState("tiny", false)
    Toggle(CtrlByText(g, "Keep the whole toolbar open when the pad is closed"))
    Check("whole toolbar at once", barState, "full")
    ShowPad(), HidePad()
    Check("and after closing the pad", barState, "full")
    Toggle(CtrlByText(g, "Keep the whole toolbar open when the pad is closed"))
    Check("back to the minimal view", barState, "tiny")
    Toggle(CtrlByText(g, "Show the whole toolbar when the pad opens"))
    TinyTap()
    Check("the pad opens, the bar stays minimal", padVisible barState, "1tiny")
    TinyTap()
    Ok("the pen closes the pad again", !padVisible)
    Toggle(CtrlByText(g, "Show the whole toolbar when the pad opens"))
    CloseSettings()
}

; ---- full / tiny / minimized -------------------------------------------------------------
TestBarStates() {
    SetBarState("tiny", false)
    WinGetPos(, , &w, &h, bar)
    Check("tiny bar size", Round(w * 96 / A_ScreenDPI) "x" Round(h * 96 / A_ScreenDPI), barTinySize[1] "x" barTinySize[2])
    Ok("tiny: the one icon shows", tinyBtn.icon.Visible)
    Ok("tiny: the toolbar is hidden", !BarItem("undo").icon.Visible)
    SetBarState("full", false)
    WinGetPos(, , &w, &h, bar)
    Check("full bar size", Round(w * 96 / A_ScreenDPI) "x" Round(h * 96 / A_ScreenDPI), barExpSize[1] "x" barExpSize[2])
    Ok("full: the toolbar shows", BarItem("undo").icon.Visible && !tinyBtn.icon.Visible)
    SetBarState("tiny")
    Check("tiny chosen by hand: remembered", IniGet("Bar", "tiny"), "1")
    SetBarState("full")
    Check("full chosen by hand: remembered", IniGet("Bar", "tiny"), "0")
    ; the bar keeps the edge it opens from: docked right, it grows to the left
    SetMode("bottom")
    SetBarState("tiny", false)
    WinGetPos(&x1, , &w1, , bar)
    SetBarState("full", false)
    WinGetPos(&x2, , &w2, , bar)
    Ok("bottom dock: grows inside the screen", x2 >= WorkArea().l && x2 + w2 <= WorkArea().r)
    SetBarState("tiny", false)
    SetMode("float")
    Ok("the move arrow follows the shape", collapseBtn.icon.Text != "")
    SetBarState("tiny", false)
    ; Settings > Toolbar > Show the whole toolbar when the pad opens
    SetBarFlag("barFullWithPad", "fullWithPad", false)
    ShowPad(), Check("unticked: opening the pad leaves the toolbar minimal", barState, "tiny")
    PostureIs(true), SetBarState("tiny", false), PostureIs(false)
    Check("unticked: so does attaching the keyboard", barState, "tiny")
    HidePad(), Check("and closing the pad", barState, "tiny")
    SetBarFlag("barFullWithPad", "fullWithPad", true)
    ShowPad(), Check("ticked: opening the pad shows the whole toolbar", barState, "full")
    HidePad(), Check("ticked: closing it goes back", barState, "tiny")
}

; ---- docking -------------------------------------------------------------------------------
TestDocking() {
    SetBarState("full", false)
    wa := WorkArea()
    for m in ["right", "left", "top", "bottom"] {
        SetMode(m)
        r := WinRect(bar)
        edge := Map("right", r.r = wa.r, "left", r.l = wa.l, "top", r.t = wa.t, "bottom", r.b = wa.b)[m]
        Ok("docked " m ": against that edge", edge)
        Ok("docked " m ": on screen", r.l >= wa.l && r.t >= wa.t && r.r <= wa.r && r.b <= wa.b)
        Check("docked " m ": shape", IsVertical(), m = "left" || m = "right")
        Check("docked " m ": saved", IniGet("Bar", "mode"), m)
        Check("docked " m ": tray menu ticks it", MenuItemState(A_TrayMenu, "Dock bar on " m " edge"), "checked")
    }
    Check("floating keeps the last dock's shape: from the bottom", (SetMode("float"), IsVertical()), false)
    SetMode("right"), SetMode("float")
    Check("floating keeps the last dock's shape: from the right", IsVertical(), true)
    Check("float remembered", IniGet("Bar", "floatVertical"), "1")
    ; the dock button: right -> bottom -> left -> top -> right
    SetMode("right")
    seq := ""
    loop 4
        TapBtn(dockBtn), seq .= mode " "
    Check("dock button goes round the edges", seq, "bottom left top right ")
    Ok("dock button shows where it goes next", InStr(TIPS[dockBtn.icon.Hwnd], DockTarget()))
    ; dragging the bar: dropped at an edge docks it, far from its edge floats it
    SetMode("float")
    BarDropped(wa.l + 2, (wa.t + wa.b) // 2)
    Check("dropped at the left edge: docks left", mode, "left")
    WinMove(wa.l + 400, , , , bar)
    BarDropped(wa.l + 450, (wa.t + wa.b) // 2)
    Check("dragged away from its edge: floats", mode, "float")
    Check("where it was dropped is saved", IniGet("Bar", "x") != "", true)
    SetMode("top")
    WinMove(wa.l + 100, wa.t + 30, , , bar)
    BarDropped(wa.l + 300, wa.t + 60)
    Check("moved along its edge: stays docked", mode, "top")
    Check("and snaps back to the edge", WinRect(bar).t, wa.t)
    ; a floating bar is kept on screen
    SetMode("float")
    WinMove(wa.r + 500, wa.b + 500, , , bar)
    KeepOnScreen()
    r := WinRect(bar)
    Ok("floating bar pulled back on screen", r.r <= wa.r && r.b <= wa.b)
    SaveAll()
    Check("position saved", IniGet("Bar", "x"), String(r.l))
    ResetPositions()
    Check("reset positions forgets it", IniGet("Bar", "x"), "")
    r := WinRect(bar)
    Check("and centres the bar", Abs((r.l + r.r) // 2 - (wa.l + wa.r) // 2) <= 1, true)
    SetBarState("tiny", false)
}

; ---- monitors and turning the screen ------------------------------------------------------
TestScreens() {
    global monitorList, lastWork
    Mon(name, l, t, r, b, main := false) => {name: name, l: l, t: t, r: r, b: b, wa: {l: l, t: t, r: r, b: b - 40}, primary: main}
    left := Mon("LEFT", 0, 0, 1000, 800, true), right := Mon("RIGHT", 1000, 0, 1900, 800)
    monitorList := [left, right], lastWork := WorkArea()
    SetBarState("full", false), SetMode("float")
    BarDropped(1896, 400)
    r := WinRect(bar)
    Check("dropped at the second monitor's right edge: docks there", mode "," r.r, "right,1900")
    Check("the monitor is remembered", IniGet("Bar", "monitor"), "RIGHT")
    SetBarState("tiny", false), SetBarState("full", false), BuildBar()
    Check("and it stays there when the bar changes", WinRect(bar).r, 1900)
    monitorList := [left], ScreenChanged()
    Check("that monitor unplugged: back to the main one", WinRect(bar).r, 1000)
    monitorList := [left, right], ScreenChanged()
    Check("plugged in again: back on it", WinRect(bar).r, 1900)
    BarDropped(4, 400)
    Check("dragged back to the main monitor", mode "," WinRect(bar).l "," IniGet("Bar", "monitor"), "left,0,")
    ; the screen turns
    monitorList := [Mon("LEFT", 0, 0, 1200, 800, true)], ScreenChanged()
    SetMode("right"), ShowPad(), PadDockAt(600, 759)
    monitorList := [Mon("LEFT", 0, 0, 800, 1200, true)]
    OnDisplayChange(), OnDisplayChange(), Sleep(700)
    b := WinRect(bar), p := WinRect(pad)
    Check("screen turned: the bar is on its edge", b.r, 800)
    Check("the pad still spans the screen's bottom", p.l "," p.r "," p.b, "0,800,1160")
    monitorList := [Mon("LEFT", 0, 0, 1200, 800, true)], ScreenChanged()
    p := WinRect(pad)
    Check("turned back: all as before", WinRect(bar).r "," p.l "," p.r "," p.b, "1200,0,1200,760")
    HidePad()
    monitorList := 0, lastWork := WorkArea()
    SetMode("top"), SetMode("float")                 ; floating and horizontal again, ResetPositions(), SetBarState("tiny", false)
}

; ---- every bar button -----------------------------------------------------------------------
TestBarButtons() {
    SetBarState("full", false)
    EdReset()
    keys := Map("copy", "^c", "paste", "^v", "switch", "!Tab", "tasks", "#Tab", "screenshot", "PrintScreen")
    for icon, ev in keys {
        TapBtn(BarItem(icon))
        Ok(icon " sends " ev, Sent(ev))
    }
    ED.text := "abc"
    TapBtn(BarItem("back"))
    Check("Backspace", ED.text, "ab")
    TapBtn(BarItem("tab")), TapBtn(BarItem("enter"))
    Check("Tab and Enter", ED.text, "ab`t`n")
    EdReset()
    TapBtn(BarItem("undo"))
    Ok("Undo with nothing of PenBar's: Ctrl+Z", Sent("^z"))
    TapBtn(BarItem("redo"))
    Ok("Redo: Ctrl+Y", Sent("^y"))
    TapBtn(BarItem("mic"))
    Ok("Dictate: Windows voice typing (Win+H)", Sent("#h"))
    TapBtn(BarItem("write"))
    Ok("Write opens the pad", padVisible && WinExist("ahk_id " pad.Hwnd) && DllCall("IsWindowVisible", "ptr", pad.Hwnd))
    Ok("Write shows as on", BarItem("write").active)
    TapBtn(BarItem("write"))
    Ok("Write again closes it", !padVisible && !DllCall("IsWindowVisible", "ptr", pad.Hwnd))
    Check("closed from the toolbar: the toolbar stays", barState, "full")
    TapBtn(BarItem("write"))
    TapBtn(closeBtn)
    Ok("the pad's close button closes it", !padVisible)
    Check("opened from the full toolbar, closed from the pad: the toolbar stays", barState, "full")
    SetBarState("tiny", false)
    TinyTap()
    Ok("the tiny icon opens the pad", padVisible)
    Check("and expands the bar", barState, "full")
    TapBtn(closeBtn)
    Check("opened from the minimal view, closed from the pad: back to it", barState, "tiny")
    TinyTap(), HidePad()
    Check("the same when it closes by itself", barState, "tiny")
    EdReset()
    TapBtn(tinyMinis[1])
    Ok("the tiny bar's Dictate", Sent("#h"))
    SetMinimalButton("undo", true)
    Check("minimal view buttons are saved", IniGet("Bar", "minimalButtons"), "mic,undo")
    Check("and shown", tinyMinis.Length, 2)
    SetMinimalButton("undo", false)
    SetBarState("full", false)
    TapBtn(labelsBtn)
    Ok("the gear opens Settings", settingsGui && DllCall("IsWindowVisible", "ptr", settingsGui.Hwnd))
    CloseSettings()
    Ok("closed", !settingsGui)
    TapBtn(addBtnOf())
    Ok("+ opens Add an app", addAppGui)
    CloseAddApp()
    TapBtn(writeBtn)
    Ok("Write opens the pad", padVisible)
    TapBtn(writeBtn)
    Ok("and closes it", !padVisible)
    SetBarState("tiny", false)
}
addBtnOf() {                                         ; the + button (last of the expanded layout)
    for c in barAll
        if c.Text = Chr(IC["add"])
            return {icon: c}
    throw Error("no + button")
}

; ---- moving the bar and the pad by their buttons ---------------------------------------------------
; Real mouse input: press at (x, y), move by (dx, dy), hold, let go. The steps run
; from a timer, so PenBar handles each one as it comes.
MouseDrag(x, y, dx, dy, hold := 0) {
    steps := [() => MouseMove(x, y, 0), () => Click("Down")]
    if dx || dy
        loop 4
            steps.Push(MoveTo(x + dx * A_Index // 4, y + dy * A_Index // 4))
    loop hold // 40
        steps.Push(() => 0)
    steps.Push(() => Click("Up"))
    SetTimer(Step, 40)
    WaitFor(() => !steps.Length, 8000)
    Settle(150)
    MoveTo(mx, my) => () => MouseMove(mx, my, 0)
    Step() {
        CoordMode("Mouse", "Screen")
        if steps.Length
            steps.RemoveAt(1)()
        if !steps.Length
            SetTimer(Step, 0)
    }
}
CtlCentre(c) {
    WinGetPos(&x, &y, &w, &h, c)
    return [x + w // 2, y + h // 2]
}
MovedBy(g, r) => (WinRect(g).l - r.l) "," (WinRect(g).t - r.t)
TestDragging() {
    global lastInkTick, padDrag, penId
    CheckPosture()                                   ; the real posture now, not from its timer halfway through a drag
    HidePad(false), SetMode("float"), SetBarState("full", false)
    wa := WorkArea()
    Place() => (WinMove(wa.l + 60, wa.t + 200, , , bar), Settle(), EdReset(), WinRect(bar))
    ; the bar: an ordinary button, a label or icon, the gap at its corner, the minimal view
    r := Place(), p := CtlCentre(BarItem("copy").icon)
    MouseDrag(p[1], p[2], 0, 0)
    Check("a tap still presses the button, once", ED.events.Length " " (Sent("^c") ? "^c" : "") " " MovedBy(bar, r), "1 ^c 0,0")
    r := Place()
    MouseDrag(p[1], p[2], 4, 3)
    Check("so does a slightly shaky tap", ED.events.Length " " MovedBy(bar, r), "1 0,0")
    r := Place()
    MouseDrag(p[1], p[2], 0, 60)                     ; (down only: this wide, it may not fit further right)
    Check("dragged by Copy: the bar moves, nothing is copied", ED.events.Length " " WinRect(bar).t - r.t, "0 60")
    r := Place()
    MouseDrag(r.l + 1, r.t + 1, 0, 60)
    Check("dragged by the space around the buttons", WinRect(bar).t - r.t, 60)
    SetBarState("tiny", false)
    r := Place(), p := CtlCentre(tinyMinis[1].icon)
    MouseDrag(p[1], p[2], 40, 60)
    Check("minimal view, dragged by Dictate", ED.events.Length " " MovedBy(bar, r), "0 40,60")
    r := Place(), p := CtlCentre(tinyBtn.icon)
    MouseDrag(p[1], p[2], 40, 60)
    Check("and by the pen", padVisible " " MovedBy(bar, r), "0 40,60")
    r := Place(), p := CtlCentre(tinyBtn.icon)
    MouseDrag(p[1], p[2], wa.l + 5 - p[1], 100)
    Check("dropped at the left edge: docked there", mode, "left")
    SetMode("float"), SetBarState("tiny", false), Place(), p := CtlCentre(tinyBtn.icon)
    MouseDrag(p[1], p[2], 0, 0)
    Ok("a tap on the pen opens the pad", padVisible)
    ; the pad, with the mouse
    SetPadMode("write")
    PlacePad() => (WinMove(wa.l + 100, wa.t + 120, 700, 460, pad), PadLayout(), Settle(), EdReset(), WinRect(pad))
    r := PlacePad(), p := CtlCentre(enterBtn.icon)
    MouseDrag(p[1], p[2], 0, 0)
    Check("a tap on the pad's Enter", ED.text " " MovedBy(pad, r), "`n 0,0")
    r := PlacePad()
    MouseDrag(p[1], p[2], 40, -60)
    Check("the pad, dragged by Enter", ED.text " " MovedBy(pad, r), " 40,-60")
    ; holding Backspace on the keyboard repeats, wherever the pointer drifts on the key
    SetPadMode("both")
    r := PlacePad(), KbResetState(), ED.text := "abcdefghijklmnopqrstuvwxyz"
    k := KbFind("back"), DllCall("ClientToScreen", "ptr", pad.Hwnd, "ptr", pt := Buffer(8, 0))
    MouseDrag(NumGet(pt, 0, "int") + kbOrigin[1] + (k.l + k.r) // 2 - 4, NumGet(pt, 4, "int") + kbOrigin[2] + (k.t + k.b) // 2, 8, 0, 1000)
    Ok("holding Backspace deletes several letters", StrLen(ED.text) < 24)
    Check("and leaves the pad where it is", MovedBy(pad, r), "0,0")
    ; the pad, with the pen or a finger (pointer messages: 0x246 down, 0x245 move, 0x247 up)
    lp(x, y) => (y << 16) | (x & 0xFFFF)
    SetPadMode("write")
    h := enterBtn.icon.Hwnd, lastInkTick := 0, penId := 0
    r := PlacePad(), p := CtlCentre(enterBtn.icon)
    ButtonPointer(77, 0x246, h, p[1], p[2])
    OnPointer(77, lp(p[1] + 3, p[2]), 0x245, h), OnPointer(77, lp(p[1] + 3, p[2]), 0x247, h), Settle(60)
    Check("a finger tap on Enter", ED.text " " MovedBy(pad, r), "`n 0,0")
    r := PlacePad()
    ButtonPointer(77, 0x246, h, p[1], p[2])
    OnPointer(77, lp(p[1] + 30, p[2] - 30), 0x245, h), OnPointer(77, lp(p[1] + 40, p[2] - 60), 0x245, h)
    OnPointer(77, lp(p[1] + 40, p[2] - 60), 0x247, h), Settle(60)
    Check("a finger drags the pad by Enter", ED.text " " MovedBy(pad, r) " " IsObject(padDrag), " 40,-60 0")
    r := PlacePad(), lastInkTick := A_TickCount
    ButtonPointer(77, 0x246, h, p[1], p[2])
    OnPointer(77, lp(p[1] + 30, p[2] - 30), 0x245, h), OnPointer(77, lp(p[1] + 40, p[2] - 60), 0x245, h), Settle(60)
    Check("a hand resting there while you write doesn't", ED.text " " MovedBy(pad, r), " 0,0")
    lastInkTick := 0
    SetPadMode("both"), HidePad(), EdReset(), SetBarState("tiny", false)
}

; ---- the pad ----------------------------------------------------------------------------------
TestPad() {
    global padStyle
    ShowPad()
    Ok("pad shows", padVisible && DllCall("IsWindowVisible", "ptr", pad.Hwnd))
    Check("combined pad: handwriting over the keyboard", padMode, "both")
    Ok("pad is on top", IsTopmost(pad))
    Ok("pad never takes focus", WinGetExStyle(pad) & 0x08000000)
    PadChecks("combined")
    ; separate panels
    SetPadStyle("separate")
    Check("separate: one at a time", padMode = "write" || padMode = "keys", true)
    SetPadMode("write")
    PadChecks("handwriting")
    mw := MinPadSize(), WinMove(, , mw[1], mw[2], pad), PadLayout()
    PadChecks("smallest handwriting pad")
    Ok("handwriting pad goes lower than before (the old column needed 266)", mw[2] * 96 / A_ScreenDPI < 200)
    WinMove(, , 800, 400, pad), PadLayout()
    Ok("handwriting: Space, Backspace, Tab, Enter beside it", spaceBtn.icon.Visible && backBtn.icon.Visible && tabBtn.icon.Visible && enterBtn.icon.Visible)
    Ok("handwriting: no keyboard", !kbPic.Visible)
    TapBtn(swapBtn)
    Check("swap button: keyboard", padMode, "keys")
    PadChecks("keyboard")
    Ok("keyboard: no writing-pad keys", !spaceBtn.icon.Visible)
    TapBtn(swapBtn)
    Check("swap again: handwriting", padMode, "write")
    SetPadStyle("combined")
    Check("back to combined", padMode, "both")
    Check("pad style saved", IniGet("Pad", "style"), "combined")
    ; the pad's own buttons
    EdReset()
    SetPadStyle("separate"), SetPadMode("write")
    TapBtn(spaceBtn), TapBtn(tabBtn), TapBtn(enterBtn)
    Check("pad Space, Tab, Enter", ED.text, " `t`n")
    TapBtn(backBtn)
    Check("pad Backspace", ED.text, " `t")
    SetPadStyle("combined")
    TapBtn(closeBtn)
    Ok("close button hides the pad", !padVisible)
    ; moving the pad
    ShowPad()
    wa := WorkArea()
    WinMove(wa.r + 300, wa.b + 300, , , pad)
    KeepPadOnScreen()
    r := WinRect(pad)
    Ok("the pad can't get lost off screen", r.r <= wa.r && r.b <= wa.b)
    PadDockAt((wa.l + wa.r) // 2, wa.b - 2)
    r := WinRect(pad)
    Check("dropped at the bottom: full width along it", r.l "," r.r "," r.b, wa.l "," wa.r "," wa.b)
    Check("its place is saved", IniGet("Pad", "y"), String(r.t))
    WinMove(wa.l + 200, wa.t + 200, 700, 400, pad), PadLayout()
    PadDockAt(wa.r - 2, wa.t + 300)
    Check("dropped at the right: flush against it", WinRect(pad).r, wa.r)
    Check("dropped in the middle: stays", PadDockAt((wa.l + wa.r) // 2, (wa.t + wa.b) // 2), false)
    global padDrag := {id: 1, x: 0, y: 0, wx: 0, wy: 0}
    WinMove(wa.l + 150, wa.t + 160, , , pad)
    PadDragEnd()
    Check("dragged with the pen: place saved", IniGet("Pad", "x") "," IniGet("Pad", "y"), (wa.l + 150) "," (wa.t + 160))
    HidePad()
}

; ---- the pad's layout, from Settings ----------------------------------------------------------
TestPadLayout() {
    Pos(c) => (c.GetPos(&x, &y, &w, &h), {x: x, y: y, r: x + w, b: y + h})
    ShowSettings(), g := settingsGui, ShowPad()
    wa := WorkArea()
    WinMove(wa.l + 100, wa.t + 100, 800, 520, pad), PadLayout()
    above := CtrlByText(g, "Combined: put the keyboard above the handwriting")
    Toggle(above)
    Ok("keyboard on top, handwriting below", kbRect.b <= writeRect.t && kbRect.t >= padTopH && writeRect.b - writeRect.t > 100)
    KbResetState(), EdReset(), KbType("ok")
    Check("its keys type", ED.text, "ok")
    Check("its last row fills the corner", kbKeys[-1].r >= kbW - 2 * KbGap(A_ScreenDPI), true)
    Ok("the resize button is at the pad's corner", Pos(resizeBtn.icon).b >= padChL - 6)
    Toggle(above)
    Ok("and back", kbRect.t >= writeRect.b)
    Choose(DdlWith(g, "Down the left side"), 1)
    SetPadStyle("separate"), SetPadMode("write")
    for i, side in PAD_KEY_SIDES {
        Choose(DdlWith(g, "Down the left side"), i)
        bad := "", all := [spaceBtn, backBtn, tabBtn, enterBtn, resizeBtn, closeBtn]
        for a, p in all
            for b, q in all
                if b > a && Pos(p.icon).x < Pos(q.icon).r && Pos(q.icon).x < Pos(p.icon).r && Pos(p.icon).y < Pos(q.icon).b && Pos(q.icon).y < Pos(p.icon).b
                    bad .= a "/" b " "
        mw := MinPadSize(), r := WinRect(pad)
        Check("key buttons: " side[2], bad IniGet("Pad", "keyButtons") (r.h >= mw[2]), side[1] "1")
        WinMove(, , mw[1], mw[2], pad), PadLayout()
        Ok(side[2] ": below the top row on the smallest pad", Pos(spaceBtn.icon).y >= PAD_BTN_H + 4)
    }
    Choose(DdlWith(g, "Down the left side"), 1)
    SetPadStyle("combined")
    WinMove(, , 800, 420, pad), PadLayout()
    closeDdl := 0
    for c in g
        if c.Type = "DDL" && JoinList(ControlGetItems(c)) = "Right,Left"
            closeDdl := c
    for name in ["Dictate", "Undo", "Redo", "Copy", "Paste"]
        Toggle(CtrlByText(g, name " button"))
    Ok("Dictate, Undo, Redo, Copy and Paste on the pad", padMicBtn.icon.Visible && padUndoBtn.icon.Visible && padRedoBtn.icon.Visible && padCopyBtn.icon.Visible && padPasteBtn.icon.Visible)
    Check("remembered", IniGet("Pad", "extraButtons"), "mic,undo,redo,copy,paste")
    SetButtonSize("xlarge")
    mw := MinPadSize(), WinMove(, , mw[1], mw[2], pad), PadLayout(), KbType("h")
    Ok("all of them fit on the smallest pad", clearBtn.icon.Visible && Pos(padPasteBtn.icon).r <= Pos(clearBtn.icon).x && Pos(clearBtn.icon).r <= Pos(closeBtn.icon).x)
    ClearPad(), SetButtonSize("normal")
    WinMove(, , 1200, 420, pad), PadLayout()
    Choose(closeDdl, 2)
    Ok("Close at the left, Move at the right", Pos(closeBtn.icon).x < 10 && Pos(padGrip).r > padCwL - 10)
    KbType("hel")
    Ok("suggestions stay clear of the buttons", altBtns[1].label.Visible && Pos(altBtns[1].label).x >= Pos(closeBtn.icon).r && Pos(clearBtn.icon).r <= Pos(padPasteBtn.icon).x)
    Choose(closeDdl, 1)
    for name in ["Dictate", "Undo", "Redo", "Copy", "Paste"]
        Toggle(CtrlByText(g, name " button"))
    Ok("off again", !padMicBtn.icon.Visible && !padUndoBtn.icon.Visible && !padCopyBtn.icon.Visible && !padPasteBtn.icon.Visible && Pos(closeBtn.icon).r > padCwL - 10)
    HidePad()
    for i, p in PAD_PLACES {
        Choose(DdlWith(g, "Along the bottom"), i)
        ShowPad(), r := WinRect(pad)
        if p[1] != "last"
            Check("pad opens: " p[2], Map("top", r.t = wa.t, "bottom", r.b = wa.b, "left", r.l = wa.l, "right", r.r = wa.r)[p[1]], true)
        HidePad()
    }
    SetMode("bottom")
    SetPadOption("padOpensAt", "opensAt", "bottom"), ShowPad()
    Check("it opens above a bar docked there", WinRect(pad).b, WinRect(bar).t)
    HidePad(), SetPadOption("padOpensAt", "opensAt", "last"), SetMode("float"), ResetPositions()
    CloseSettings()
}
PadChecks(tag) {
    rc := Buffer(16), DllCall("GetClientRect", "ptr", pad.Hwnd, "ptr", rc)
    cw := NumGet(rc, 8, "int"), ch := NumGet(rc, 12, "int")
    mw := MinPadSize(), r := WinRect(pad)
    Ok(tag ": at least the smallest size", r.w >= mw[1] - 1 && r.h >= mw[2] - 1)
    if padMode != "keys"
        Ok(tag ": writing area inside the pad, below the top row",
            writeRect.l >= 0 && writeRect.t >= padTopH && writeRect.r <= cw && writeRect.b <= ch && writeRect.b > writeRect.t + 20)
    if padMode != "write" {
        Ok(tag ": keyboard inside the pad", kbRect.t >= padTopH && kbRect.b <= ch && kbW > 100 && kbH > 50)
        Ok(tag ": keys laid out", kbKeys.Length > 50)
    }
    resizeBtn.icon.GetPos(&x, &y, &w, &h)
    s := A_ScreenDPI / 96
    if padMode = "write" {                           ; Space, Backspace, Tab, Enter: bottom row, from the left
        row := "", prevR := 0
        for b in [spaceBtn, backBtn, tabBtn, enterBtn] {
            b.icon.GetPos(&bx, &by, &bw, &bh)
            if by != y || bx < prevR || bx + bw > x
                row .= " " A_Index
            prevR := bx + bw
        }
        Check(tag ": keys on the resize button's line, left of it", row, "")
        spaceBtn.icon.GetPos(&bx)
        Ok(tag ": starting at the left edge", bx <= 8)
        closeBtn.icon.GetPos(&bx, &by)
        Ok(tag ": close stays top right", by <= 8 && bx > x - 10)
        Ok(tag ": writing area reaches the bottom, around the buttons", writeRect.b >= ch - 1 && writeRect.r >= cw - 1)
        spaceBtn.icon.GetPos(&bx, &by, &bw, &bh)
        Ok(tag ": a pen stroke can start beside the bottom buttons", InWriteArea([Round((bx + bw + 20) * s), Round((by + 4) * s)]))
    }
    Ok(tag ": resize button inside the pad", resizeBtn.icon.Visible && x >= 0 && y >= 0 && (x + w) * s <= cw + 2 && (y + h) * s <= ch + 2)
    Ok(tag ": close button shows", closeBtn.icon.Visible)
}

TestPadResize() {
    ShowPad()
    wa := WorkArea()
    WinMove(wa.l + 100, wa.t + 100, 800, 500, pad), PadLayout()
    r := WinRect(pad)
    ResizeBegin(r.r, r.b)
    ResizeMove(r.r + 120, r.b + 60)
    ResizeEnd(r.r + 120, r.b + 60)
    n := WinRect(pad)
    Check("dragging the corner resizes", (n.w - r.w) "," (n.h - r.h), "120,60")
    Check("new size saved", IniGet("Pad", "w"), String(n.w))
    ResizeBegin(n.r, n.b)
    ResizeEnd(n.r, n.b)
    mw := MinPadSize(), t := WinRect(pad)
    Check("tapping the corner: the smallest size", t.w "x" t.h, mw[1] "x" mw[2])
    Check("keeping the bottom-right corner", t.r "," t.b, n.r "," n.b)
    ResizeBegin(t.r, t.b)
    WaitFor(() => !resizing)                         ; held still
    h := WinRect(pad)
    Check("holding the corner: the screen's whole width", h.l "," h.r, wa.l "," wa.r)
    Check("and square keys", padSquare, true)
    Ok("never over half the screen", h.h <= (wa.b - wa.t) // 2 + 1)
    ResizeBegin(h.r - 10, h.b - 10)
    ResizeMove(h.r - 300, h.b - 50)
    ResizeEnd(h.r - 300, h.b - 50)
    Check("resized by hand: square keys off", padSquare, false)
    ResizeBegin(h.r, h.b)
    ResizeMove(h.l - 5000, h.t - 5000)
    ResizeEnd(h.l - 5000, h.t - 5000)
    mw := MinPadSize(), s := WinRect(pad)
    Ok("never smaller than the smallest size", s.w >= mw[1] && s.h >= mw[2])
    HidePad()
}

; ---- the keyboard ---------------------------------------------------------------------------
TestKeyboardTyping() {
    ShowPad(), KbResetState(), EdReset()
    KbType("hello")
    Check("typing letters", ED.text, "hello")
    Check("the word being typed", kbWord, "hello")
    KbType(" ")
    Check("space", ED.text, "hello ")
    Check("a space ends the word", kbWord, "")
    EdReset()
    KbType("hel")
    Ok("suggestions while typing", curAlts.Length >= 1 && InStr(curAlts[1], "hel") = 1 && StrLen(curAlts[1]) > 3)
    Check("suggestions are completions", altMode, "complete")
    Ok("suggestions show on the pad", altBtns[1].label.Visible && altBtns[1].label.Text = curAlts[1])
    w := curAlts[1]
    AltPick(1)
    Check("tapping a suggestion finishes the word", ED.text, w " ")
    Check("and the suggestions go", curAlts.Length, 0)
    EdReset(), KbResetState()
    KbTap("shift"), KbType("hi")
    Check("Shift: the next letter only", ED.text, "Hi")
    EdReset(), KbResetState()
    KbTap("shift"), KbTap("shift")
    Ok("Shift twice: Caps Lock", kbCaps)
    KbType("ok")
    Check("Caps Lock", ED.text, "OK")
    KbTap("caps")
    Ok("Caps key turns it off", !kbCaps)
    KbTap("caps"), KbType("a"), KbTap("caps"), KbType("a")
    Check("Caps key", ED.text, "OKAa")
    EdReset(), KbResetState()
    KbTap("shift"), KbTap("2")
    Check("Shift + 2 is @", ED.text, "@")
    EdReset()
    KbType("abc")
    KbTap("back")
    Check("Backspace key", ED.text, "ab")
    Check("Backspace shortens the word", kbWord, "ab")
    KbResetState(), KbTap("shift"), KbTap("back")
    Check("Shift + Backspace deletes one character", ED.text, "a")
    KbType("bcd")
    SetShiftClear(true)
    KbResetState(), KbTap("shift"), KbTap("back")
    Check("or clears everything, when turned on", ED.text, "")
    SetShiftClear(false)
    EdReset()
    KbType("ab"), KbTap("enter"), KbTap("tab")
    Check("Enter and Tab keys", ED.text, "ab`n`t")
    EdReset()
    KbType("xyz")
    ClearPad()
    Check("Clear deletes the word being typed", ED.text, "")
    HidePad()
}

TestKeyboardKeys() {
    ShowPad(), KbResetState(), EdReset()
    KbTap("ctrl")
    Ok("Ctrl stays on", kbMods["ctrl"])
    KbTap("s")
    Ok("Ctrl + S", Sent("^s"))
    Ok("then Ctrl turns off", !kbMods["ctrl"])
    KbTap("alt"), KbTap("ctrl"), KbTap("space")
    Ok("Ctrl + Alt + Space", Sent("^!space"))
    ED.text := "two words"
    KbTap("ctrl"), KbTap("back")
    Check("Ctrl + Backspace deletes a word", ED.text, "two ")
    KbTap("win"), KbTap("d")
    Ok("Win + D", Sent("#d"))
    KbTap("win"), KbTap("win")
    Ok("Win twice opens Start", Sent("LWin"))
    KbTap("fn"), KbTap("1")
    Ok("Fn + 1 is F1", Sent("F1"))
    KbTap("fn"), KbTap("+")
    Ok("Fn + the last key is F12", Sent("F12"))
    KbTap("shift"), KbTap("enter")
    Ok("Shift + Enter", Sent("+enter") && ED.text = "two ")
    Ok("then Shift turns off", !kbShift)
    KbTap("shift"), KbTap("tab")
    Ok("Shift + Tab", Sent("+tab"))
    KbTap("ctrl"), KbTap("shift"), KbTap("{Esc}")
    Ok("Ctrl + Shift + Esc", Sent("^+Esc"))
    KbTap("ctrl"), KbTap("shift"), KbTap("c")
    Ok("Ctrl + Shift + C", Sent("^C"))
    KbTap("ctrl"), KbTap("shift")
    Check("Ctrl + Shift: the keys still show numbers", KbLabel(KbFind("2")), "2")
    KbTap("2")
    Ok("Ctrl + Shift + 2 is the number key", Sent("^+vk32"))
    KbTap("win"), KbTap("1")
    Ok("Win + 1", Sent("#vk31"))
    KbTap("shift"), KbTap("2")
    Check("Shift + 2 alone still types @", ED.text, "two @")
    ED.text := "two "
    KbTap("c")
    Check("and the next letter is a small one", ED.text, "two c")
    KbTap("fn"), KbTap("shift"), KbTap("3")
    Ok("Shift + F3", Sent("+F3"))
    KbTap("emoji")
    Ok("emoji key opens the emoji panel", Sent("#."))
    EdReset(), KbTap("``")
    Check("the `` key types", ED.text, "``")
    ; the symbol screens
    KbTap("layer")
    Check("&123: symbols", kbLayer, "sym")
    EdReset()
    KbTap("€"), KbTap("{")
    Check("symbol keys type their symbol", ED.text, "€{")
    KbTap("page")
    Check("1/2: F keys and arrows", kbLayer, "sym2")
    for k in ["{F5}", "{Up}", "{Left}", "{Home}", "{End}", "{PgUp}", "{PgDn}", "{Del}", "{Ins}", "{PrintScreen}", "{Esc}"] {
        KbTap(k)
        Ok("key " k, Sent(Trim(k, "{}")))
    }
    KbTap("ctrl"), KbTap("{Home}")
    Ok("Ctrl + Home", Sent("^Home"))
    KbTap("shift"), KbTap("{Left}"), KbTap("{Left}")
    n := 0
    for ev in ED.events
        n += ev = "+Left"
    Check("Shift + arrows select, and Shift stays on for more", n "|" kbShift, "2|1")
    KbTap("shift"), KbTap("{Right}")
    Ok("until it is tapped again", Sent("Right") && !kbShift)
    KbTap("page")
    Check("2/2: back to symbols", kbLayer, "sym")
    KbTap("layer")
    Check("abc: back to letters", kbLayer, "abc")
    KbResetState()
    ; what keys show
    k := KbFind("q")
    Check("q shows q", KbLabel(k), "q")
    KbResetState(), KbTap("shift")
    Check("with Shift it shows Q", KbLabel(k), "Q")
    Check("and Backspace stays Backspace", KbLabel(KbFind("back")), "⌫")
    KbResetState()
    Check("number keys hint their symbol", KbHint(KbFind("2")), "@")
    Ok("the keyboard is drawn", kbBmp && kbCache.Count >= 1)
    KbPrerender()
    Ok("every screen drawn ahead of time", kbCache.Count >= 5)
    HidePad()
}

TestSwipeAccents() {
    ShowPad(), KbResetState(), EdReset()
    ; swipe "the": through the centres of t, h, e
    pts := []
    for ch in ["t", "h", "e"] {
        c := KeyPt(KbFind(ch))
        if pts.Length {
            p := pts[-1]
            loop 10
                pts.Push([p[1] + (c[1] - p[1]) * A_Index // 10, p[2] + (c[2] - p[2]) * A_Index // 10])
        } else
            pts.Push(c)
    }
    KbOnDown(pts[1])
    loop pts.Length - 1
        KbOnMove(pts[A_Index + 1])
    Ok("sliding over the letters is a swipe", kbSwiping)
    KbOnUp()
    Check("swiping 'the' types it", ED.text, "the ")
    Check("swipe alternatives offered", altMode, "swipe")
    if curAlts.Length {
        alt := curAlts[1]
        AltPick(1)
        Check("picking another word replaces it", ED.text, alt " ")
    }
    KbTap(".")
    Check("punctuation sticks to a swiped word", SubStr(ED.text, -2), ". ")
    Ok("without the space before it", !InStr(ED.text, " ."))
    EdReset(), KbType("hi ."), KbResetState()
    Check("but a space you typed stays", ED.text, "hi .")
    EdReset(), KbResetState()
    KbTap("shift")
    KbOnDown(pts[1])
    loop pts.Length - 1
        KbOnMove(pts[A_Index + 1])
    KbOnUp()
    Check("swipe after Shift: a capital", ED.text, "The ")
    ; hold a key for accents
    EdReset()
    e := KbFind("e")
    KbOnDown(KeyPt(e))
    Sleep(kbHoldMs + 250)
    Ok("holding e shows its accents", kbPopup && kbPopup.keys.Length = 9)
    p3 := kbPopup.keys[3]
    KbOnMove([kbOrigin[1] + (p3.l + p3.r) // 2, kbOrigin[2] + (p3.t + p3.b) // 2])
    Check("sliding picks one", kbPopup.sel, 3)
    KbOnUp()
    Check("and lifting types it", ED.text, "é")
    KbOnDown(KeyPt(e))
    Sleep(kbHoldMs + 250)
    KbOnUp()
    Check("a hold that doesn't move types the letter", ED.text, "ée")
    KbOnDown(KeyPt(e))
    Sleep(kbHoldMs + 250)
    KbOnMove([kbOrigin[1] + 5, kbOrigin[2] + kbH - 5])
    KbOnUp()
    Check("sliding away cancels", ED.text, "ée")
    SetHoldDelay(800)
    KbOnDown(KeyPt(e))
    Sleep(400)
    Ok("a longer hold delay waits longer", !kbPopup)
    KbOnUp()
    SetHoldDelay(300)
    ; the mouse works the keyboard too
    EdReset()
    q := KeyPt(KbFind("q"))
    OnMouse(0, (q[2] << 16) | q[1], 0x201, pad.Hwnd), OnMouse(0, (q[2] << 16) | q[1], 0x202, pad.Hwnd)
    Sleep(100)
    Check("a mouse click on a key", ED.text, "q")
    HidePad()
}

; ---- handwriting ------------------------------------------------------------------------------
TestHandwriting() {
    global delayMs
    ShowPad(), EdReset()
    try ComObject("msinkaut.InkObject")
    catch {
        E2EPrint("note: no handwriting recognizer on this PC; handwriting recognition not tested")
        return
    }
    old := delayMs, delayMs := 300
    MonitorGetWorkArea(MonitorGetPrimary(), &wl, &wt)   ; a known size: earlier tests and small screens leave it short
    WinMove(wl, wt, 760, 440, pad), PadLayout()
    ; "lo" in the writing area, with the mouse
    x0 := writeRect.l + 40, y0 := writeRect.t + 20, hgt := Min(90, writeRect.b - writeRect.t - 40)
    Ok("writing area is big enough to write in (" writeRect.r - writeRect.l "x" writeRect.b - writeRect.t ")", hgt >= 40)
    WriteStroke([[x0, y0], [x0, y0 + hgt // 2], [x0, y0 + hgt]])
    Ok("ink drawn", strokes.Length = 1)
    Ok("Clear shows while there is ink", clearBtn.icon.Visible)
    cx := x0 + 50, cy := y0 + hgt * 3 // 4, rr := hgt // 4
    circ := []
    loop 25
        circ.Push([cx + Round(rr * Cos(A_Index * 0.27 - 1.6)), cy + Round(rr * Sin(A_Index * 0.27 - 1.6))])
    WriteStroke(circ)
    WaitFor(() => ED.text != "" && !strokes.Length, delayMs + 3000)
    Ok("handwriting is typed after a pause", RegExMatch(ED.text, "^\S.* $"))
    Check("the ink goes once typed", strokes.Length, 0)
    Ok("undo steps for it", hist.Length >= 1)
    if curAlts.Length {
        Check("its alternatives offered", altMode, "ink")
        alt := curAlts[1]
        AltPick(1)
        Check("picking an alternative replaces it", ED.text, alt " ")
    }
    EdReset(), InsertText("word")
    TapBtn(clearBtn)
    Check("Clear with no ink deletes the last word", ED.text, "")
    WriteStroke([[x0, y0], [x0 + 30, y0 + 30]])
    ClearPad()
    Sleep(delayMs + 300)
    Check("Clear drops ink before it is typed", ED.text "|" strokes.Length, "|0")
    ; punctuation joins the word before it
    EdReset()
    InsertText("hello"), InsertText(".")
    Check("punctuation sticks to the word", ED.text, "hello. ")
    ToggleAutoSpace()
    EdReset()
    InsertText("a"), InsertText("b")
    Check("without auto space", ED.text, "ab")
    ToggleAutoSpace()
    delayMs := old
    SetDelay(600)
    Check("pause before typing saved", IniGet("Pad", "delay"), "600")
    SetDelay(1000)
    HidePad()
}

; ---- undo / redo ---------------------------------------------------------------------------------
TestUndoRedo() {
    global undoWord
    ShowPad(), KbResetState(), EdReset()
    InsertText("hello world")
    Check("two words written", ED.text, "hello world ")
    SmartUndo()
    Check("Undo removes one word", ED.text, "hello ")
    SmartUndo()
    Check("and the next", ED.text, "")
    SmartRedo()
    Check("Redo brings a word back", ED.text, "hello ")
    SmartRedo()
    Check("and the next", ED.text, "hello world ")
    EdReset()
    KbType("one two")
    SmartUndo()
    Check("Undo of typed words: one word at a time", ED.text, "one ")
    SmartRedo()
    Check("Redo of typed words", ED.text, "one two")
    KbType("x")
    Check("typing after undo", ED.text, "one twox")
    SmartRedo()
    Ok("typing clears Redo: Ctrl+Y goes to the app", Sent("^y"))
    EdReset()
    SmartUndo()
    Ok("nothing of PenBar's: the app's own Undo", Sent("^z"))
    undoWord := 1
    ED.text := "some words"
    SmartUndo()
    Check("Undo outside the pad can delete the last word", ED.text, "some ")
    undoWord := 0
    ; a tap in the app moves its cursor: nothing PenBar typed may be deleted there
    EdReset(), KbResetState()
    KbType("hel")
    TappedElsewhere()
    Check("a tap elsewhere: the suggestions go", curAlts.Length "|" kbWord, "0|")
    KbType("hel")
    w := curAlts.Length
    global histWin := 0                              ; the cursor moved without a tap PenBar could see
    CompletionPick(1)
    Check("a stale suggestion changes nothing", (w > 0) "|" ED.text, "1|helhel")
    KbType("hel")
    histWin := 0
    ClearPad()
    Check("nor does Clear", ED.text, "helhelhel")
    InsertText("word")
    TappedElsewhere(), SmartUndo()
    Check("Undo after a tap elsewhere is the app's own", ED.text "|" Sent("^z"), "helhelhelword |1")
    TapBtn(padUndoBtn)
    TapBtn(padRedoBtn)
    Ok("pad Undo / Redo buttons work", Sent("^z") && Sent("^y"))
    TapBtn(padCopyBtn), TapBtn(padPasteBtn)
    Ok("pad Copy / Paste buttons work", Sent("^c") && Sent("^v"))
    HidePad()
}

; ---- dictation -----------------------------------------------------------------------------------
TestDictation() {
    EdReset()
    SetDictMode("windows")
    DictateButton()
    Ok("Windows voice typing: Win+H", Sent("#h"))
    Check("dictation mode saved", IniGet("Dictation", "mode"), "windows")
    SetDictMode("offline")
    Check("offline mode saved", IniGet("Dictation", "mode"), "offline")
    Check("tray menu ticks it", MenuItemState(dictMenu, "Instant, offline (types straight into your app)"), "checked")
    SetBarState("full", false)
    DictateButton()
    Ok("offline dictation starts listening", DictationOn() && FileExist(DICT_FLAG))
    Ok("its helper is running", dictPid && ProcessExist(dictPid))
    Ok("Dictate shows as on", BarItem("mic").active)
    DictateButton()
    Ok("tap again to stop", !DictationOn())
    Ok("Dictate shows as off", !BarItem("mic").active)
    pid := dictPid
    StopDictation(true)
    Sleep(300)
    Ok("the helper is closed with PenBar", !ProcessExist(pid))
    InsertText("before")
    StartDictation()
    ED.text .= "spoken "                             ; typed by the helper, not by PenBar
    SmartUndo()
    Check("Undo while dictating never deletes by itself", ED.text "|" Sent("^z"), "before spoken |1")
    ProcessClose(dictPid), ProcessWaitClose(dictPid, 3)
    WatchDictation()
    Ok("the helper stopped by itself: Dictate is off", !DictationOn() && !BarItem("mic").active)
    SetDictMode("windows")
    SetBarState("tiny", false)
}

; ---- app buttons --------------------------------------------------------------------------------------
TestApps() {
    marker := E2E_DIR "\opened.txt"
    AddCustomApp("Marker", A_AhkPath)
    a := apps[-1]
    Ok("your own app is added, ticked", a.on && !a.preset)
    Check("and saved", IniGet("Apps", a.id), "Marker|" A_AhkPath "|")
    a.args := '"' MarkerApp() '" "' marker '"'
    LaunchApp(a)
    loop 50
        if FileExist(marker)
            break
        else
            Sleep(100)
    Ok("tapping an app button opens the app", FileExist(marker))
    a.on := false, SaveApps(), BuildBar()
    gone := {id: "custom99", name: "Gone", target: E2E_DIR "\nothing.exe", args: "", preset: 0, on: true}
    Check("an app that isn't there", AppAvailable(AppLaunchInfo(gone)), "")
    LaunchApp(gone)                                  ; says so, never crashes
    ; built-in apps are found on this PC
    np := PresetById("notepad")
    r := PresetResolve(np, true)
    Ok("Notepad found", r && AppAvailable(r))
    Ok("found once, remembered on this device", IniGet("AppCache", "notepad") != "")
    Ok("its icon", AppIcon(r[1]))
    st := PresetResolve({id: "nothing", names: ["No Such App 123"], ids: ["NoSuch.App_"], alts: ["%WINDIR%\nosuch123.exe"]}, true)
    Check("a missing built-in app", st, 0)
    Ok("settings link apps", PresetResolve(PresetById("settings"))[1] != "")
    Check("environment variables in paths", ExpandEnv("%WINDIR%\x"), A_WinDir "\x")
    Ok("finding a program on PATH", FindOnPath("cmd") != "" && FindOnPath("no-such-program-123") = "")
    Ok("the Start menu's apps are listed", InstalledApps().Length > 10)
    ; the toolbar shows ticked apps that are on this PC
    i := AppIndex("notepad")
    apps[i].on := true, SaveApps(), BuildBar(), SetBarState("full", false)
    found := false
    for c in barAll
        if c.Visible && TIPS.Has(c.Hwnd) && TIPS[c.Hwnd] = "Open Notepad"
            found := true
    Ok("a ticked built-in app is on the toolbar", found)
    Check("ticked apps are saved", InStr(IniGet("Apps", "enabled"), "notepad") > 0, true)
    global apps := LoadApps()
    Ok("and read back", apps[AppIndex("notepad")].on)
    apps[AppIndex("notepad")].on := false, SaveApps(), BuildBar()
    SetBarState("tiny", false)
}

TestAddApp() {
    SetBarState("full", false)
    TapBtn(addBtnOf())
    d := addAppGui
    Ok("Add an app opens", d)
    edits := [], lv := 0
    for c in d {
        if c.Type = "Edit"
            edits.Push(c)
        if c.Type = "ListView"
            lv := c
    }
    total := lv.GetCount()
    Ok("it lists the apps on this PC", total > 10)
    ControlSetText("Notepad", edits[1])
    Settle(200)
    Ok("searching narrows the list", lv.GetCount() >= 1 && lv.GetCount() < total)
    Ok("to matching apps", InStr(lv.GetText(1), "Notepad"))
    PostMessage(0x100, 0x24, 0, lv)                  ; Home in the list: picks the first app, as a user would
    Settle(200)
    Ok("picking one fills in its name", InStr(edits[2].Value, "Notepad"))
    edits[2].Value := "My Notes"
    n := apps.Length
    Tap(CtrlByText(d, "Add"))
    Settle(300)
    Ok("Add closes the window", !addAppGui)
    Check("the app is added", apps.Length, n + 1)
    Check("with its name", apps[-1].name, "My Notes")
    Ok("opened through the Start menu", InStr(apps[-1].target, "shell:AppsFolder\") = 1)
    found := false
    for c in barAll
        if c.Visible && TIPS.Has(c.Hwnd) && TIPS[c.Hwnd] = "Open My Notes"
            found := true
    Ok("and on the toolbar at once", found)
    ShowAddApp(), Tap(CtrlByText(addAppGui, "Cancel"))
    Ok("Cancel closes it", !addAppGui)
    ShowAddApp()
    global e2eExpectDialog := "Pick an app"
    Tap(CtrlByText(addAppGui, "Add")), DialogSeen()
    Check("Add with nothing picked asks to pick one", e2eExpectDialog, "seen")
    e2eExpectDialog := ""
    Ok("and keeps the window open", addAppGui)
    CloseAddApp()
    SetBarState("tiny", false)
}

; ---- the Settings window, every control --------------------------------------------------------------
TestSettingsWindow() {
    ShowSettings()
    g := settingsGui
    Ok("Settings opens", g && DllCall("IsWindowVisible", "ptr", g.Hwnd))
    tab := 0
    for c in g
        if c.Type ~= "^Tab"
            tab := c
    Check("seven tabs", TabNames(tab).Length, 7)
    Check("tab names, General first", JoinList(TabNames(tab)), "General,Toolbar,Apps,Pad,Keyboard,Typing,Customise")
    where := "", tabOf := TabsOfControls(g, tab)
    for t in [["Start PenBar with Windows", 1], ["Let full-screen apps (videos, games) cover PenBar", 1], ["Check now", 1], ["Exit PenBar", 1],
              ["Show labels next to the icons", 2], ["Minimize the bar when the keyboard is attached", 2],
              ["Task View", 2], ["Move", 2], ["Minimize", 2], ["Large", 2, "ddl"], ["Add app...", 3], ["Move up", 3],
              ["Combined: handwriting above the keyboard (default)", 4], ["Open the pad when tapping a text field", 4],
              ["Mouse clicks on a text field open it too", 4],
              ["Add a space after each word", 6], ["Slow (1.5 s)", 6, "ddl"], ["Windows voice typing (Win+H)", 6, "ddl"],
              ["Blue", 7, "ddl"], ["Orange", 7, "ddl"], ["Silver", 7, "ddl"], ["QWERTY (default)", 5, "ddl"], ["Show the Shift symbol in the corner of a key", 5], ["Thick", 7, "ddl"]] {
        c := t.Length > 2 ? DdlWith(g, t[1]) : CtrlByText(g, t[1])
        on := tabOf.Get(c.Hwnd, 0)
        if on != t[2]
            where .= " [" t[1] ": tab " on "]"
    }
    Check("every setting on its tab", where, "")
    Ok("no Reset bar and pad positions button", !HasText(g, "Reset bar and pad positions"))
    gone := true
    for c in g
        if InStr(c.Text, "Export saves your settings")
            gone := false
    Ok("no text about export", gone)
    ControlChooseIndex(1, tab), Settle()
    for n in [1, 2, 3, 4, 5, 6, 7] {
        ControlChooseIndex(n, tab), Settle()
        Ok("tab " n ": everything fits", TabFits(g, tab))
    }
    ControlChooseIndex(1, tab), Settle()
    ; Toolbar
    Toggle(CtrlByText(g, "Show labels next to the icons"))
    Check("labels off", IniGet("Bar", "labels") barLabels, "00")
    Toggle(CtrlByText(g, "Show labels next to the icons"))
    Check("labels on", barLabels, 1)
    Choose(DdlWith(g, "Large"), 1)
    Check("tiny buttons", IniGet("Bar", "buttonSize") "/" ICON_W "/" BTN_H, "tiny/22/28")
    Choose(DdlWith(g, "Large"), 4)
    Check("button size", IniGet("Bar", "buttonSize") "/" ICON_W, "large/38")
    ShowPad()
    Check("the pad's buttons follow the size", PAD_BTN_H, BarBtnH())
    closeBtn.icon.GetPos(, , &cw2, &ch2), BarItem("undo").icon.GetPos(, , &bw2, &bh2)
    Check("the same size as the bar's buttons", cw2 "x" ch2, bw2 "x" bh2)
    HidePad()
    Choose(DdlWith(g, "Large"), 3)
    Check("button size back", btnSize, "normal")
    Choose(DdlWith(g, "3"), 2)
    Check("rows", IniGet("Bar", "lines") barLines, "22")
    Choose(DdlWith(g, "3"), 1)
    Toggle(CtrlByText(g, "Minimize the bar when the keyboard is attached"))
    Check("auto-minimize off", IniGet("Bar", "autoMinimize"), "0")
    Toggle(CtrlByText(g, "Minimize the bar when the keyboard is attached"))
    cbs := []                                        ; the two button grids: 12 + 11 checkboxes
    for c in g
        if c.Type = "Checkbox"
            for it in BAR_ITEMS
                if c.Text == it[2]
                    cbs.Push([c, it[1]])
    Check("no checkbox named after a button (one table instead)", cbs.Length, 0)
    rows := ""
    for id, pair in settingsItemBoxes
        rows .= id ","
    Check("a row per button: the pen, the others, app buttons, +, settings, dock, move and minimize",
        rows, "add,apps,back,copy,dock,enter,mic,minimize,move,paste,redo,screenshot,settings,switch,tab,tasks,undo,write,")
    Ok("the pen: on for both by default", settingsItemBoxes["write"][1].Value && settingsItemBoxes["write"][2].Value)
    Ok("minimize: off by default", !settingsItemBoxes["minimize"][1].Value && !settingsItemBoxes["minimize"][2].Value)
    Ok("Settings stays on the toolbar", settingsItemBoxes["settings"][1].Value && !settingsItemBoxes["settings"][1].Enabled)
    for id, pair in settingsItemBoxes {
        if id != "settings" {
            was := BarItemOn(id)
            Toggle(pair[1])
            Ok("toolbar box for " id ": changes", BarItemOn(id) != was)
            Toggle(pair[1])
        }
        was := MinimalItemOn(id)
        Toggle(pair[2])
        Ok("minimal box for " id ": changes", MinimalItemOn(id) != was)
        Toggle(pair[2])
    }
    Check("minimal view keeps the pen", minimalPen, true)
    Check("no minimize button again", barMinBtn, false)
    Check("all back on the toolbar", JoinList(barHidden), "")
    Check("minimal view back to Dictate", JoinList(tinyItems), "mic")
    Ok("no 'the pen icon, plus' text", !HasText(g, "Minimal view (pad closed): the pen icon, plus:"))
    ; Apps
    AddCustomApp("Mine", A_AhkPath)
    lv := settingsApps
    Check("one row per app", lv.GetCount(), apps.Length)
    LvSpace(lv, AppIndex("notepad"))
    Ok("ticking an app turns it on", apps[AppIndex("notepad")].on)
    LvSpace(lv, AppIndex("notepad"))
    Ok("unticking turns it off", !apps[AppIndex("notepad")].on)
    first := apps[1].id, second := apps[2].id
    lv.Modify(2, "Select Focus"), Tap(CtrlByText(g, "Move up"))
    Check("Move up", apps[1].id "," apps[2].id, second "," first)
    lv.Modify(1, "Select Focus"), Tap(CtrlByText(g, "Move down"))
    Check("Move down", apps[1].id "," apps[2].id, first "," second)
    Check("order saved", StrSplit(IniGet("Apps", "order"), ",")[1], first)
    n := apps.Length, id := apps[-1].id
    lv.Modify(n, "Select Focus"), Tap(CtrlByText(g, "Remove"))
    Check("Remove your own app", apps.Length "," IniGet("Apps", id), (n - 1) ",")
    Tap(CtrlByText(g, "Add app..."))
    Ok("Add app... opens the picker", addAppGui)
    CloseAddApp()
    Toggle(settingsItemBoxes["add"][1])
    Check("+ button off", appAddBtn, false)
    Toggle(settingsItemBoxes["add"][1])
    Ok("ChatGPT and Antigravity are listed, Codex is not", AppIndex("chatgpt") && AppIndex("antigravity") && !AppIndex("codex"))
    ; Pad
    Tap((r := CtrlByText(g, "Separate: switch between handwriting and keyboard"), r.Value := 1, r))
    Check("separate panels", padStyle, "separate")
    Tap((r := CtrlByText(g, "Combined: handwriting above the keyboard (default)"), r.Value := 1, r))
    Check("combined pad", padStyle, "combined")
    for pair in [["Open the pad when tapping a text field", "Pad", "openOnTap"],
                 ["Only in tablet mode (not with the keyboard attached)", "Pad", "openInTabletModeOnly"],
                 ["Mouse clicks on a text field open it too", "Pad", "openOnClick"],
                 ["Add a space after each word", "Pad", "autoSpace"],
                 ["Undo outside the pad deletes the last word (not Ctrl+Z)", "Undo", "fallbackDeleteWord"],
                 ["Shift + Backspace clears the whole text box", "Keyboard", "shiftClear"],
                 ["Check for updates automatically (once a day)", "General", "checkForUpdates"]] {
        cb := CtrlByText(g, pair[1]), was := cb.Value
        Toggle(cb)
        Check(pair[1], IniGet(pair[2], pair[3]), String(was ? 0 : 1))
        Toggle(cb)
        Check(pair[1] " (back)", IniGet(pair[2], pair[3]), String(was))
    }
    SetBarState("full", false)
    WinMove(10, 10, , , bar)
    ResetPositions()                                 ; (the tray menu's)
    Ok("reset positions", IniGet("Bar", "x") = "")
    ; Customise: theme
    Ok("no help text under the table", !HasText(g, "Minimal view: the bar while the pad is closed."))
    Ok("no 'Dark ...' theme names but Dark itself", !HasText(g, "Dark blue") && !HasText(g, "Dark green"))
    Choose(DdlWith(g, "Blue"), 4)
    Check("theme: blue", themeName "|" IniGet("General", "theme") "|" BG, "blue|blue|" THEMES["blue"].bg)
    Check("the bar takes it", bar.BackColor, THEMES["blue"].bg)
    ShowPad()
    Check("the pad too", pad.BackColor, THEMES["blue"].pad)
    Check("and the keyboard redraws", kbCache.Count <= 2 && kbKeys.Length > 50, true)
    SetTheme("light")
    Check("light: dark icons", FG, THEMES["light"].fg)
    HidePad()
    Choose(DdlWith(g, "Blue"), 1)
    Check("Match Windows", BG, SystemUsesLight() ? THEMES["light"].bg : THEMES["dark"].bg)
    Ok("the Settings window is still the same one", settingsGui && settingsGui.Hwnd = g.Hwnd)
    g := settingsGui
    ; Typing
    Choose(DdlWith(g, "Slow (1.5 s)"), 3)
    Check("pause before typing", delayMs, 1500)
    Choose(DdlWith(g, "Slow (1.5 s)"), 2)
    Choose(DdlWith(g, "Windows voice typing (Win+H)"), 1)
    Check("dictation mode", dictMode, "offline")
    Choose(DdlWith(g, "Windows voice typing (Win+H)"), 2)
    ; General
    cb := CtrlByText(g, "Start PenBar with Windows")
    Toggle(cb)
    Ok("Start with Windows off: shortcut removed", !startup && !FileExist(STARTUP_LNK))
    Toggle(cb)
    Ok("on: shortcut made", startup && FileExist(STARTUP_LNK))
    Ok("version shown", CtrlByText(g, "PenBar " PENBAR_VERSION))
    for t in ["Import...", "Export...", "Reset to defaults", "Close", "Check now"]
        Ok("has " t, CtrlByText(g, t))
    Tap(CtrlByText(g, "Close"))
    Ok("Close", !settingsGui)
    ShowSettings(), WinClose(settingsGui), Settle(200)
    Ok("closing the window", !settingsGui)
    SetBarState("tiny", false)
}

TestCustomise() {
    ShowSettings()
    g := settingsGui
    ShowPad(), KbResetState()
    Choose(DdlWith(g, "AZERTY (French)"), 2)
    Check("layout saved", IniGet("Keyboard", "layout"), "azerty")
    LayoutKeys()
    Check("AZERTY: a where q was", Round(kbCenters["a"][2]) "," (kbCenters["a"][1] < kbCenters["z"][1]), Round(kbCenters["z"][2]) ",1")
    EdReset(), KbType("azerty")
    Check("typing on AZERTY", ED.text, "azerty")
    for i, l in KB_LAYOUT_LIST {
        if l[1] = "custom"                           ; asks for its letters (below)
            continue
        Choose(DdlWith(g, "AZERTY (French)"), i)
        LayoutKeys()
        n := 0
        loop 26
            n += kbCenters.Has(Chr(96 + A_Index))
        Check(l[1] ": 26 letters", n, 26)
    }
    Choose(DdlWith(g, "AZERTY (French)"), 1)
    Check("back to QWERTY", kbLayoutName, "qwerty")
    ; your own letters
    Choose(DdlWith(g, "AZERTY (French)"), KB_LAYOUT_LIST.Length)
    Ok("My own asks for the letters", lettersGui)
    edits := []
    for c in lettersGui
        if c.Type = "Edit"
            edits.Push(c)
    Check("starting from the current ones", edits[1].Value, "qwertyuiop")
    edits[1].Value := "poiuytrew"
    global e2eExpectDialog := "missing: q"
    Tap(CtrlByText(lettersGui, "Use it")), DialogSeen()
    Check("a missing letter is pointed out", e2eExpectDialog, "seen")
    e2eExpectDialog := ""
    edits[1].Value := "poiuytrewqé"
    Tap(CtrlByText(lettersGui, "Use it"))
    Check("your own letters are used", kbLayoutName "|" IniGet("Keyboard", "customRows"), "custom|poiuytrewqé asdfghjkl; zxcvbnm,./")
    EdReset(), KbResetState(), KbType("poé")
    Check("and type", ED.text, "poé")
    Ok("p comes first", kbCenters["p"][1] < kbCenters["q"][1])
    Choose(DdlWith(g, "AZERTY (French)"), 1)
    ; shapes and the number row
    for i, sh in KB_SHAPES {
        Choose(DdlWith(g, "Full width"), i)
        EdReset(), KbResetState(), KbType("a quick test")
        Check("keyboard shape: " sh[2], kbShape ED.text, sh[1] "a quick test")
    }
    Choose(DdlWith(g, "Full width"), 1)
    Toggle(CtrlByText(g, "Show the number row (without it, hold a top letter for its digit)"))
    KbResetState(), EdReset()
    Check("no number row", KbKeyAt(kbKeys, [kbCenters["q"][1], 10]).v, "q")
    KbOnDown(KeyPt(KbFind("w"))), Sleep(kbHoldMs + 250)
    p2 := kbPopup.keys[2]
    KbOnMove([kbOrigin[1] + (p2.l + p2.r) // 2, kbOrigin[2] + (p2.t + p2.b) // 2]), KbOnUp()
    Check("hold w for 2", ED.text, "2")
    Toggle(CtrlByText(g, "Show the number row (without it, hold a top letter for its digit)"))
    Toggle(CtrlByText(g, "Show the Shift symbol in the corner of a key"))
    Check("key hints off", KbHint(KbFind("2")) "|" IniGet("Keyboard", "keyHints"), "|0")
    Toggle(CtrlByText(g, "Show the Shift symbol in the corner of a key"))
    Choose(DdlWith(g, "Long (0.8 s)"), 3)
    Check("hold delay", kbHoldMs "|" IniGet("Keyboard", "holdDelay"), "800|800")
    Choose(DdlWith(g, "Long (0.8 s)"), 1)
    pen := inkPen
    Choose(DdlWith(g, "Light blue"), 3)
    Check("ink colour", inkColorName, "blue")
    Ok("a new ink pen", inkPen && inkPen != pen)
    Choose(DdlWith(g, "Thick"), 3)
    Check("ink thickness", IniGet("Pad", "inkWidth"), "thick")
    Choose(DdlWith(g, "Light blue"), 1), Choose(DdlWith(g, "Thick"), 1)
    Toggle(CtrlByText(g, "Let full-screen apps (videos, games) cover PenBar"))
    Check("full-screen apps setting", fsYield "|" IniGet("Bar", "hideBehindFullscreen"), "0|0")
    Toggle(CtrlByText(g, "Let full-screen apps (videos, games) cover PenBar"))
    CloseSettings(), HidePad()
}

; ---- colours, sizes, fading and tucking away --------------------------------------------------------------
SliderAt(g, label) {                                 ; the slider after a label
    found := false
    for c in g {
        if c.Text == label
            found := true
        else if found && c.Type = "Slider"
            return c
    }
    throw Error("no slider " label)
}
Slide(c, v) {                                        ; moved and let go, as WM_HSCROLL tells its window
    c.Value := v
    SendMessage(0x114, 4 | (v << 16), c.Hwnd, DllCall("GetParent", "ptr", c.Hwnd, "ptr"))   ; TB_THUMBPOSITION
    Settle()
}
TestLook() {
    global IDLE_MS, barIdleTick
    ShowSettings(), g := settingsGui, ShowPad()
    SetCustomColor("customBack", "")
    Check("colour picker cancelled: nothing changes", themeName, "system")
    SetCustomColor("customBack", "FFE8D0")
    Check("my own background", BG "|" themeName "|" IniGet("General", "customBack"), "FFE8D0|custom|FFE8D0")
    Check("dark text on it", FG, "1A1A1A")
    Check("the list shows it", settingsTheme.Text, "My own colours")
    SetCustomColor("customAccent", "FFAA55")
    Check("my own highlight", ACTIVE, "FFAA55")
    Check("the pad takes the colours", pad.BackColor, THEMES["custom"].pad)
    pen := inkPen, SetCustomInk("FF0000")
    Check("my own ink", inkColorName "|" INK_COLORS[-1][3] "|" (inkPen != pen), "custom|" 0x0000FF "|1")
    SetInk("inkColor", "white"), SetTheme("system")
    ; sizes
    SetMode("float"), SetBarState("full", false)
    Slide(SliderAt(g, "Toolbar size:"), 150)
    Check("bigger buttons", IniGet("Bar", "sizePercent") "|" ICON_W "|" BTN_H, "150|45|60")
    Check("nothing overlaps", BarLayoutProblems(), "")
    Check("the pad's buttons follow", PAD_BTN_H, BTN_H)
    Slide(SliderAt(g, "Toolbar size:"), 100)
    Slide(SliderAt(g, "Label text size:"), 16)
    Check("bigger labels", IniGet("Bar", "textSize") "|" BarLayoutProblems(), "16|")
    Slide(SliderAt(g, "Label text size:"), 10)
    k := A_ScreenDPI / 96, WinMove(, , Round(800 * k), Round(520 * k), pad), PadLayout()
    h := kbH
    Slide(SliderAt(g, "Key height:"), 140)
    Ok("taller keys", kbH > h * 1.3 && writeRect.b > writeRect.t + 50)
    Slide(SliderAt(g, "Key height:"), 100)
    Slide(SliderAt(g, "Key text size:"), 130)
    Check("bigger key text", kbTextPct "|" IniGet("Keyboard", "keyText"), "130|130")
    Slide(SliderAt(g, "Key text size:"), 100)
    HidePad()
    ; fading
    Trans() => WinGetTransparent(bar)
    MouseMove(5, 900, 0), old := IDLE_MS
    Slide(SliderAt(g, "Toolbar when not used:"), 40)
    CloseSettings()
    IDLE_MS := 200, WaitFor(() => Trans() = 102)
    Check("not used: the bar fades", Trans(), 102)
    ShowPad()
    Check("the pad opens: solid again", Trans(), "")
    HidePad(), WaitFor(() => Trans() = 102)
    Check("fades again", Trans(), 102)
    BuildBar()
    Ok("rebuilt: solid", Trans() = "")
    SetBarOpacity(100)
    ; tucking into the edge
    Shown(w) => !!DllCall("IsWindowVisible", "ptr", w.Hwnd)
    Tucked() => barTab && Shown(barTab) && !Shown(bar)
    SetMode("right"), SetBarAutoHide(1), WaitFor(Tucked)
    Ok("docked and not used: tucked away", !Shown(bar) && Shown(barTab))
    Check("its tab is at the edge", WinRect(barTab).r, WorkArea().r)
    for c in barTab
        Tap(c)
    Ok("a tap on the tab brings it back", Shown(bar) && !Shown(barTab))
    WaitFor(Tucked)
    MouseMove(WinRect(barTab).l + 4, WinRect(barTab).t + 20, 0)
    loop 40                                          ; (with this short wait it soon tucks away again)
        if seen := Shown(bar)
            break
        else
            Sleep(25)
    Ok("so does the pointer over it", seen)
    MouseMove(5, 900, 0), WaitFor(Tucked)
    ShowPad()
    Ok("and opening the pad", Shown(bar))
    HidePad(), SetMode("float"), Sleep(1200)
    Ok("a floating bar stays", Shown(bar))
    SetBarAutoHide(0), IDLE_MS := old
    SetMode("top"), SetMode("float"), ResetPositions(), SetBarState("tiny", false)
}

; ---- keys and buttons of the user's own ----------------------------------------------------------------
FormFields(g) {                                      ; the form's edits, drop-downs, checkboxes in order
    f := {edits: [], ddls: [], boxes: [], combo: 0}
    for c in g
        switch c.Type {
            case "Edit": f.edits.Push(c)
            case "DDL": f.ddls.Push(c)
            case "CheckBox": f.boxes.Push(c)
            case "ComboBox": f.combo := c
        }
    return f
}
TestProfiles() {
    global e2eExpectDialog, frontExe
    InFront(exe) => (frontExe := exe, AppChanged(0))
    Shown() => DllCall("IsWindowVisible", "ptr", bar.Hwnd)
    InFront("other.exe")                             ; this test says which app is in front
    HidePad(), SetBarState("full", false), ShowSettings()
    ShowProfiles(), Tap(CtrlByText(profilesGui, "Add..."))
    e2eExpectDialog := "Pick an app"
    Tap(CtrlByText(profileForm, "Save"))
    Check("no app picked", e2eExpectDialog, "seen")
    e2eExpectDialog := ""
    f := FormFields(profileForm), f.combo.Text := "OneNote"
    Toggle(CtrlByText(profileForm, "Show just these buttons in this app:"))
    for c in profileForm
        if c.Type = "ListView"
            lv := c
    loop lv.GetCount()
        lv.Modify(A_Index, A_Index = 1 || A_Index = 3 ? "Check" : "-Check")
    Tap(CtrlByText(profileForm, "Save"))
    Check("saved", IniGet("Profiles", "p1"), "onenote.exe|0|usual|write,undo")
    Tap(CtrlByText(profilesGui, "Add..."))
    f := FormFields(profileForm), f.combo.Text := "C:\x\video.exe"
    Tap(CtrlByText(profileForm, "Hide the toolbar in this app")), CtrlByText(profileForm, "Hide the toolbar in this app").Value := 1
    Choose(DdlWith(profileForm, "Never"), 3)
    Tap(CtrlByText(profileForm, "Save"))
    Check("and another", IniGet("Profiles", "p2"), "video.exe|1|never|*")
    CloseSettings()
    Check("read back", LoadProfiles().Length, 2)
    InFront("onenote.exe")
    Ok("own buttons: Write and Undo", extra[1].icon.Visible && extra[3].icon.Visible && !extra[2].icon.Visible && !extra[5].icon.Visible)
    Check("nothing overlaps", BarLayoutProblems(), "")
    InFront("video.exe")
    Ok("toolbar hidden", !Shown())
    ShowPad(), HidePad(), SetBarState("tiny", false), SetBarState("full", false)
    Ok("and it stays hidden", !Shown())
    Ok("no pad on tap", !TapOptions().autoOpen)
    InFront("other.exe")
    Ok("another app: all back", Shown() && extra[5].icon.Visible && TapOptions().autoOpen = autoOpen)
    SetTimer(BuildBar, 1)                            ; asked to rebuild while it is rebuilding
    loop 15
        BuildBar(), Sleep(1)
    SetTimer(BuildBar, 0)
    Ok("rebuilding twice at once is safe", Shown() && extra[5].icon.Visible)
    ShowProfiles(1), RemoveProfile(1), RemoveProfile(1)
    Check("removed", profiles.Length "|" IniGet("Profiles", "p1"), "0|")
    CloseProfiles(), SetBarState("tiny", false), frontExe := ""
}

TestWords() {
    global secretField
    HidePad(), ShowPad(), KbResetState(), EdReset()
    Type(s) {
        loop parse s
            A_LoopField = " " ? (Sleep(520), KbTap("space")) : KbTap(A_LoopField)
    }
    Type("ok. so")
    Check("a capital after a full stop", ED.text, "ok. So")
    KbTap("space"), KbTap("space")
    Check("space twice: a full stop", ED.text, "ok. So. ")
    Ok("the keys show capitals", KbLabel(KbFind("q")) == "Q")
    KbTap("shift"), Type("no")
    Check("Shift: no capital here", ED.text, "ok. So. no")
    KbTap("space"), KbTap("space"), SmartUndo()
    Check("undo takes the full stop back", ED.text, "ok. So. no ")
    SetAutoCaps(false), SetDoubleSpace(false), EdReset()
    Type("ok. so"), KbTap("space"), KbTap("space")
    Check("both turned off", ED.text, "ok. so  ")
    SetAutoCaps(true), SetDoubleSpace(true)
    ; learning
    SetLearnWords(true), secretField := false, EdReset()
    Type("zoltar zoltar ")
    Check("twice: not yet", LearnedWords().Length, 0)
    secretField := true, Type("zoltar ")
    Check("not from a password box", LearnedWords().Length, 0)
    secretField := false, Type("zoltar ")
    Check("the third time: learned", JoinList(LearnedWords()), "zoltar")
    Type("zol")
    Check("and suggested", JoinList(curAlts), "zoltar")
    UseLanguage()
    Check("still there after a restart", WORDS[1], "zoltar")
    ForgetWords()
    Ok("forgotten", WORDS[1] != "zoltar" && !FileExist(LearnedFile()))
    SetLearnWords(false), EdReset()
    ; every language
    for l in LANGUAGES {
        SetLanguage(l[1])
        Ok("word list: " l[2], WORDS.Length > 5000 && WORD_KEYS.Length = WORDS.Length)
    }
    SetLanguage("fr"), Type("eco")
    Ok("French: accents put in", InArray(curAlts, "école"))
    EdReset(), InsertText(DisplayWord(SwipeGuesses(Resample([kbCenters["m"], kbCenters["e"], kbCenters["r"], kbCenters["e"]], 30))[1]))
    Ok("swiped in French", RegExMatch(ED.text, "^m[eè]re "))
    SetLanguage("auto"), EdReset(), HidePad()
}

TestPadHotkey() {
    global e2eExpectDialog
    ShowSettings(), HidePad()
    Tap(settingsHotkey)
    f := FormFields(actionGui)
    f.combo.Text := "p"
    e2eExpectDialog := "Add Ctrl, Alt or Win"
    Tap(CtrlByText(actionGui, "Save"))
    Check("a key alone is refused", e2eExpectDialog, "seen")
    e2eExpectDialog := "", f.boxes[1].Value := 1, f.boxes[3].Value := 1
    Tap(CtrlByText(actionGui, "Save"))
    Check("shortcut saved", IniGet("General", "hotkey") "|" settingsHotkey.Text "|" JoinList(hotkeysOn), "^!{p}|Ctrl+Alt+P|$^!p")
    Choose(DdlWith(settingsGui, "Double click"), 3)
    Check("and the pen's button", IniGet("General", "penButton") "|" JoinList(hotkeysOn), "#F19|$^!p,$#F19")
    HotkeyPad()
    Ok("it opens the pad", padVisible)
    HotkeyPad()
    Ok("and closes it", !padVisible)
    Tap(settingsHotkey), Tap(CtrlByText(actionGui, "No shortcut"))
    SetPenButton("off")
    Check("both off", padHotkey "|" hotkeysOn.Length "|" settingsHotkey.Text, "|0|None")
    CloseSettings()
}

TestCustomKeys() {
    ShowPad(), KbResetState(), EdReset()
    ShowSettings(), Tap(CtrlByText(settingsGui, "Change what keys do..."))
    Ok("My keys opens", keysGui)
    Choose(DdlWith(keysGui, "Letters"), 2), Settle(150)
    Tap(CtrlByText(keysGui, "€"))
    Ok("tapping a key opens the form", actionGui)
    f := FormFields(actionGui)
    Check("with what it does now", f.edits[1].Value, "€")
    f.edits[1].Value := "https://example.com/", f.edits[2].Value := "Site"
    Tap(CtrlByText(actionGui, "Save"))
    Ok("the grid shows it", !actionGui && CtrlByText(keysGui, "Site"))
    Check("saved", IniGet("KeyMap", "sym_2_2"), "text|Site|https://example.com/")
    KbTap("layer"), KbTap("act")
    Check("the key types the address", ED.text, "https://example.com/")
    Check("not one of PenBar's words to undo", hist.Length, 0)
    Tap(CtrlByText(keysGui, "£"))
    f := FormFields(actionGui), f.edits[1].Value := "ø"
    Tap(CtrlByText(actionGui, "Save"))
    EdReset(), KbTap("ø")
    Check("another symbol", ED.text, "ø")
    Tap(CtrlByText(keysGui, "¥"))
    f := FormFields(actionGui)
    Choose(f.ddls[1], 2)
    Ok("a shortcut has its own fields", f.combo.Visible && !f.edits[1].Visible)
    global e2eExpectDialog := "Pick a key"
    Tap(CtrlByText(actionGui, "Save")), DialogSeen()
    Check("a shortcut needs a key", e2eExpectDialog, "seen")
    e2eExpectDialog := ""
    f.boxes[1].Value := 1, f.combo.Text := "s"
    Tap(CtrlByText(actionGui, "Save"))
    Ok("named after its keys", CtrlByText(keysGui, "Ctrl+S"))
    for k in kbKeys
        if k.k = "act" && k.lab = "Ctrl+S"
            KbPress(k)
    Ok("the key presses the shortcut", Sent("^s"))
    global kbKeyMap := LoadKeyMap()
    Check("read back", kbKeyMap["sym"].Count, 3)
    file := E2E_DIR "\keys.ini", ExportSettingsTo(file)
    Check("exported", IniRead(file, "KeyMap", "sym_2_3", ""), "text||ø")
    Tap(CtrlByText(keysGui, "Site"))
    Tap(CtrlByText(actionGui, "Standard key"))
    Ok("one key back to standard", CtrlByText(keysGui, "€") && IniGet("KeyMap", "sym_2_2") = "")
    Tap(CtrlByText(keysGui, "Reset this screen"))
    Ok("all back", CtrlByText(keysGui, "£") && CtrlByText(keysGui, "¥") && IniGet("KeyMap", "sym_2_3") = "")
    Ok("Tab and Enter can't be changed", !CtrlByText(keysGui, "Tab").Enabled && !CtrlByText(keysGui, "Enter").Enabled)
    Tap(CtrlByText(keysGui, "Done"))
    KbResetState(), HidePad()
    ; a window destroyed inside its own handler crashes PenBar: see AfterEvent
    bad := ""
    for f in ["PenBar.ahk", "ui\Actions.ahk", "ui\Profiles.ahk"]
        loop read PENBAR_DIR "\" f
            if A_LoopReadLine ~= "OnEvent\(.*Close(Settings|AddApp|Arrange|LetterRows|MyKeys|ActionForm|Profiles|ProfileForm)\("
                bad .= f ":" A_Index " "
    Check("no window closes itself inside its own handler", bad, "")
    ; buttons
    Tap(CtrlByText(settingsGui, "Add button..."))
    f := FormFields(actionGui)
    f.edits[1].Value := "Best regards,`nSam", f.edits[2].Value := "Sign off"
    Tap(CtrlByText(actionGui, "Save"))
    b := apps[-1]
    Check("the button is added", b.name "|" b.on "|" IniGet("Apps", b.id), "Sign off|1|Sign off|text:letters|Best regards,\nSam")
    SetBarState("full", false), EdReset()
    TapBtn(barAppBtns[-1])
    Check("it types its text", ED.text, "Best regards,`nSam")
    Ok("on the toolbar without problems", BarLayoutProblems() = "")
    settingsApps.Modify(AppIndex(b.id), "Select Focus"), Tap(CtrlByText(settingsGui, "Edit..."))
    f := FormFields(actionGui)
    Check("Edit shows it", f.edits[2].Value, "Sign off")
    Choose(f.ddls[1], 2), Choose(f.ddls[2], 3)
    f.boxes[1].Value := 1, f.boxes[2].Value := 1, f.combo.Text := "Esc", f.edits[2].Value := ""
    Tap(CtrlByText(actionGui, "Save"))
    Check("changed, and named after its keys", apps[AppIndex(b.id)].name "|" apps[AppIndex(b.id)].target, "Ctrl+Shift+Esc|keys:cut")
    TapBtn(barAppBtns[-1])
    Ok("it presses its keys", Sent("^+Esc"))
    global apps := LoadApps()
    Ok("read back", ButtonAction(apps[AppIndex(b.id)].target, apps[AppIndex(b.id)].args).value = "^+{Esc}")
    settingsApps.Modify(AppIndex(b.id), "Select Focus"), Tap(CtrlByText(settingsGui, "Remove"))
    Ok("removed", !AppIndex(b.id))
    CloseSettings(), SetBarState("tiny", false)
}

; ---- export / import / reset -------------------------------------------------------------------------
TestExportImport() {
    SetKbLayout("dvorak"), SetBarLines(2), SetInk("inkColor", "pink")
    SetBarState("full", false), SaveAll()
    file := E2E_DIR "\export.ini"
    n := ExportSettingsTo(file)
    Ok("settings exported", n >= 3)
    Check("the layout is in the file", IniRead(file, "Keyboard", "layout", ""), "dvorak")
    Check("positions are not", IniRead(file, "Bar", "x", "none") IniRead(file, "Pad", "w", "none"), "nonenone")
    Check("where apps live is not", IniRead(file, "AppCache", "notepad", "none"), "none")
    x := IniGet("Bar", "x")
    ClearSharedSettings()
    Check("reset: the settings are gone", IniGet("Keyboard", "layout") IniGet("Bar", "lines"), "")
    Check("reset keeps positions", IniGet("Bar", "x"), x)
    found := ReadSettingsFile(file)
    Check("the file's settings", found.Length, n)
    ApplySettings(found)
    Check("imported", IniGet("Keyboard", "layout") IniGet("Bar", "lines") IniGet("Pad", "inkColor"), "dvorak2pink")
    Check("import keeps positions", IniGet("Bar", "x"), x)
    junk := E2E_DIR "\junk.ini"
    FileAppend("[Evil]`nx=1`n[Bar]`na b=2`nx=5`n", junk)
    Check("a file without settings", ReadSettingsFile(junk).Length, 0)
    ClearSharedSettings()
    ExportSettingsTo(file)
    Check("all defaults: still a file Import recognises", ReadSettingsFile(file).Length >= 1, true)
    IniWrite(1, iniFile, "General", "openSettings")
    Ok("restart flag (Reset / Import reopen Settings)", IniGet("General", "openSettings") = 1 && !IsSharedSetting("General", "openSettings"))
    IniDelete(iniFile, "General", "openSettings")
    SetKbLayout("qwerty"), SetBarLines(1), SetInk("inkColor", "white")
    SetBarState("tiny", false)
}

; ---- tray menu ------------------------------------------------------------------------------------------
TestTray() {
    for name in ["Settings...", "Handwriting pad", "Floating bar", "Dictation", "Start with Windows", "Type text after a pause of",
            "Reset bar and pad positions", "Check for updates", "About PenBar " PENBAR_VERSION " (GitHub)"]
        Ok("tray menu has " name, MenuItemState(A_TrayMenu, name) != "missing")
    toggles := [["Add a space after each word", ToggleAutoSpace, "Pad", "autoSpace"],
                ["Undo outside the pad deletes last word (not Ctrl+Z)", ToggleUndoWord, "Undo", "fallbackDeleteWord"],
                ["Minimize bar when the keyboard is attached", ToggleAutoMin, "Bar", "autoMinimize"],
                ["Open pad when tapping a text field (tablet mode)", ToggleAutoOpen, "Pad", "openOnTap"],
                ["Mouse clicks on a text field open it too", ToggleOpenOnClick, "Pad", "openOnClick"],
                ["Start with Windows", ToggleStartup, "General", "startWithWindows"]]
    for t in toggles {
        before := MenuItemState(A_TrayMenu, t[1])
        t[2]()
        after := MenuItemState(A_TrayMenu, t[1])
        Ok(t[1] ": tick changes", before != after && after != "missing")
        Check(t[1] ": saved", IniGet(t[3], t[4]), after = "checked" ? "1" : "0")
        t[2]()
    }
    SetDelay(2000)
    Check("pause menu ticks the choice", MenuItemState(delayMenu, "Very slow (2 s)"), "checked")
    Check("and only it", MenuItemState(delayMenu, "Normal (1 s)"), "unchecked")
    SetDelay(1000)
    SetMode("left")
    Check("dock choice ticked", MenuItemState(A_TrayMenu, "Dock bar on left edge"), "checked")
    SetMode("float")
    Check("floating ticked", MenuItemState(A_TrayMenu, "Floating bar"), "checked")
    TogglePad()
    Ok("Handwriting pad opens it", padVisible)
    TogglePad()
    Ok("and closes it", !padVisible)
}

; ---- staying on top ------------------------------------------------------------------------------------
TestOnTop() {
    global fsYield, onTopYielded
    keepYield := fsYield, fsYield := false, onTopYielded := false   ; whatever is in front now (even a lock screen)
    SetBarState("full", false)
    SetTimer(CheckOnTop, 0), SetTimer(RaiseOnTop, 0), SetTimer(RaiseOnTopLate, 0)      ; not before the test asks
    DllCall("SetWindowPos", "ptr", bar.Hwnd, "ptr", -2, "int", 0, "int", 0, "int", 0, "int", 0, "uint", 0x213)
    Ok("(test) the bar lost its on-top", !IsTopmost(bar))
    CheckOnTop()
    Ok("it is put back on top", IsTopmost(bar))
    SetTimer(CheckOnTop, 1000)
    DllCall("SetWindowPos", "ptr", bar.Hwnd, "ptr", -2, "int", 0, "int", 0, "int", 0, "int", 0, "uint", 0x213)
    OnTopEvent(0, 3, 0, 0, 0, 0, 0)                  ; another window came to the front
    WaitFor(() => IsTopmost(bar))
    Ok("after another window comes to the front, back on top", IsTopmost(bar))
    fsYield := keepYield
    ; a full-screen window from another program
    f := E2E_DIR "\fullscreen.ahk"
    FileAppend('#NoTrayIcon`ng := Gui("-Caption +ToolWindow", "PenBar e2e full screen")`nMonitorGet(MonitorGetPrimary(), &l, &t, &r, &b)`n'
        . 'g.Show("NA x" l " y" t " w" (r - l) " h" (b - t))`nSleep(30000)`nExitApp', f, "UTF-8")
    Run('"' A_AhkPath '" "' f '"', , , &pid)
    fs := WinWait("PenBar e2e full screen ahk_pid " pid, , 10)
    Ok("(test) a full-screen window", fs)
    WinMove(MonitorBox().l + 100, MonitorBox().t + 100, , , bar)
    Check("a full-screen app covers PenBar", CoveredByFullscreen(bar.Hwnd, fs), true)
    fsYield := 0
    Check("not when that setting is off", CoveredByFullscreen(bar.Hwnd, fs), false)
    fsYield := 1
    WinMove(100, 100, 400, 300, fs)
    Check("a window that isn't full screen doesn't", CoveredByFullscreen(bar.Hwnd, fs), false)
    Check("PenBar's own windows never do", CoveredByFullscreen(bar.Hwnd, bar.Hwnd), false)
    Check("nothing in front", CoveredByFullscreen(bar.Hwnd, 0), false)
    ProcessClose(pid)
    ShowPad()
    Ok("opening the pad puts both on top", IsTopmost(pad) && IsTopmost(bar) && !onTopYielded)
    HidePad()
    SetBarState("tiny", false)
}
MonitorBox() {
    MonitorGet(MonitorGetPrimary(), &l, &t, &r, &b)
    return {l: l, t: t, r: r, b: b}
}

; ---- updates ------------------------------------------------------------------------------------------------
TestUpdates() {
    ShowSettings()
    UpdateResult(false, "You have the latest version (1.1.0).")
    Check("the result shows in Settings", settingsStatus.Text, "You have the latest version (1.1.0).")
    Ok("no download button", !settingsDl.Visible)
    UpdateResult(false, "PenBar 9.9.9 is available (you have 1.1.0).", "9.9.9")
    Ok("a newer version: download button", settingsDl.Visible)
    Check("remembered", updLatest, "9.9.9")
    Ok("and in the tray menu", MenuItemState(A_TrayMenu, "Download PenBar 9.9.9") != "missing")
    CloseSettings()
    ShowSettings()
    Check("shown again when Settings reopens", settingsStatus.Text, "PenBar 9.9.9 is available.")
    CloseSettings()
    SettingsStatusText("no window")                  ; Settings closed: nothing to update
    Ok("no update check at start in the sandbox", IniGet("General", "lastUpdateCheck") = "")
}

; ---- tooltips, posture, keyboard state, saving --------------------------------------------------------------
TestMisc() {
    global autoMin
    SetBarState("full", false)
    missing := ""
    for c in barAll
        if c.Visible && !TIPS.Has(c.Hwnd)
            missing .= c.Text " "
    Check("every button on the bar has a tooltip", missing, "")
    TipHover(BarItem("undo").icon.Hwnd)
    Check("hovering a button", tipHwnd, BarItem("undo").icon.Hwnd)
    TipHide()
    Check("tooltip hidden", tipHwnd, 0)
    ; tablet / laptop posture: the bar follows the pad
    autoMin := 1
    PostureIs(false), PostureIs(true)
    Check("folded into a tablet: the whole toolbar", barState, "full")
    PostureIs(false)
    Check("keyboard attached, pad closed: one icon", barState, "tiny")
    PostureIs(true), ShowPad()
    PostureIs(false)
    Check("keyboard attached, pad open: the whole toolbar", barState, "full")
    HidePad()
    autoMin := 0
    SetBarState("full", false)
    PostureIs(true)
    Check("auto-minimize off: no change", barState, "full")
    autoMin := 1
    SetBarState("tiny", false)
    SaveAll()
    Ok("positions saved", IniGet("Bar", "x") != "" || IniGet("Bar", "dockX") != "" || IniGet("Bar", "dockY") != "")
    TapLog("e2e")                                    ; off unless [Debug] taps=1
    Check("tap options", TapOptions().autoOpen, autoOpen)
    CheckPosture()                                   ; back to the real posture
}

; ---- closing PenBar --------------------------------------------------------------------------
; Another PenBar, with the real tap hook on, is closed or restarted in every way
; there is. (An exit handler that returns something other than 0 cancels the
; exit: the hook's did, so PenBar only closed the second time it was asked.)
TestExit() {
    kids := Map()
    try CloseEveryWay(kids)
    finally CloseKids(kids)
}
CloseEveryWay(kids) {
    for how in ["button", "tray", "reset", "import", "again", "shutdown"]
        kids[how] := StartKid(how)
    Began(how, n) => Integer(IniRead(kids[how].ini, "Test", "starts", 0)) >= n
    Reopened(how) => IniRead(kids[how].ini, "Test", "settings", 0) = 1
    First(how) => Integer(IniRead(kids[how].ini, "Test", "pid1", 0))
    Gone(how) => First(how) && !ProcessExist(First(how))
    Main(pid) {                                      ; its hidden main window
        DetectHiddenWindows true
        h := WinExist("ahk_class AutoHotkey ahk_pid " pid)
        DetectHiddenWindows false
        return h
    }
    for how in kids
        Ok("(test) started: " how, WaitFor(Began.Bind(how, 1), 15000))
    PostMessage(0x111, 65307, 0, , Main(First("tray")))                      ; the tray menu's Exit
    again := kids["again"].run, again()
    ending := 0
    try ending := SendMessage(0x11, 0, 0, , Main(First("shutdown")), , , , 4000)   ; WM_QUERYENDSESSION, WM_ENDSESSION
    try SendMessage(0x16, 1, 0, , Main(First("shutdown")), , , , 4000)
    Ok("Exit PenBar in Settings closes it", WaitFor(Gone.Bind("button"), 6000))
    Ok("so does Exit in the tray menu", WaitFor(Gone.Bind("tray"), 6000))
    Ok("it closes when Windows shuts down", WaitFor(Gone.Bind("shutdown"), 6000))
    Check("and doesn't hold Windows up", ending, 1)
    for how, what in Map("reset", "Reset to defaults", "import", "Import", "again", "starting PenBar again") {
        Ok(what ": the old one closes", WaitFor(Gone.Bind(how), 8000))
        Ok(what ": a new one runs", WaitFor(Began.Bind(how, 2), 8000))
    }
    for how in ["reset", "import"]
        Ok(how ": Settings opens again", WaitFor(Reopened.Bind(how), 5000))
    Check("reset: the settings are the defaults", IniRead(kids["reset"].ini, "Bar", "buttonSize", "none"), "none")
    Check("import: the settings are the file's", IniRead(kids["import"].ini, "Bar", "buttonSize", "none"), "small")
}
CloseKids(kids) {                                    ; whatever still runs
    for how, k in kids
        loop 2
            if (pid := Integer(IniRead(k.ini, "Test", "pid" A_Index, 0))) && ProcessExist(pid)
                ProcessClose(pid)
    for h in WinGetList("ahk_class #32770")          ; "Could not close the previous instance"
        if InStr(WinGetTitle(h), "kid-")
            try ProcessClose(WinGetPID(h))
}

StartKid(how) {
    f := E2E_DIR "\kid-" how ".ahk", ini := E2E_DIR "\kid-" how ".ini"
    IniWrite("large", ini, "Bar", "buttonSize")
    IniWrite("small", E2E_DIR "\kid-file.ini", "Bar", "buttonSize")
    FileAppend('HOW := "' how '"`n#Include ' PENBAR_DIR "`n#Include PenBar.ahk`n" KID, f, "UTF-8")
    Start() {
        EnvSet("PENBAR_INI", ini)
        Run('"' A_AhkPath '" /ErrorStdOut "' f '"')
        EnvSet("PENBAR_INI", iniFile)
    }
    Start()
    return {ini: ini, run: Start}
}

KID := "
(
SetTimer(KidGo, -1000)
KidGo() {
    n := Integer(IniRead(iniFile, "Test", "starts", 0)) + 1
    InstallTapHook()
    IniWrite(ProcessExist(), iniFile, "Test", "pid" n)
    IniWrite(n, iniFile, "Test", "starts")
    if n = 2 {
        if settingsGui
            IniWrite(1, iniFile, "Test", "settings")
        else                                         ; still being made
            SetTimer(KidSettings, 100)
        return
    }
    if HOW = "button" {
        ShowSettings()
        for c in settingsGui
            if c.Text = "Exit PenBar"
                PostMessage(0xF5, 0, 0, c.Hwnd)
    } else if HOW = "reset" {
        ShowSettings()
        SetTimer(KidOk, 50)
        ResetSettings()
    } else if HOW = "import" {
        ApplySettings(ReadSettingsFile(RegExReplace(iniFile, "[^\\]+$", "kid-file.ini")))
        RestartToSettings()
    }
}
KidSettings() {
    if settingsGui
        SetTimer(KidSettings, 0), IniWrite(1, iniFile, "Test", "settings")
}
KidOk() {
    if h := WinExist("Reset PenBar settings ahk_class #32770")
        SetTimer(KidOk, 0), PostMessage(0x111, 1, 0, , h)
}
)"
