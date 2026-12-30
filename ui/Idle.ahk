; Idle.ahk - what the bar does while it isn't used: fade, or tuck itself into
; the edge it is docked to and leave a small tab there (Settings > Customise).

IDLE_MS := 3000

; Watch the bar only while one of the two settings is on.
StartIdle() {
    BarAwake()
    SetTimer(IdleCheck, barOpacity < 100 || barAutoHide ? 300 : 0)
}

IdleCheck() {
    if snip || BarInUse()
        return BarAwake()
    if A_TickCount - barIdleTick < IDLE_MS || BarOff()
        return
    if barAutoHide && mode != "float"
        TuckBar()
    else if barOpacity < 100
        FadeBar()
}

; The pad or one of PenBar's windows is open, or the pointer moves over the bar
; or its tab. (A pen or finger leaves the pointer parked where it last tapped,
; so a pointer that stays still doesn't count.)
BarInUse() {
    static lx := "", ly := ""
    CoordMode("Mouse", "Screen"), MouseGetPos(&mx, &my, &win)
    moved := mx != lx || my != ly, lx := mx, ly := my
    return padVisible || settingsGui || addAppGui || arrangeGui || tinyDrag || DictationOn()
        || (moved && (win = bar.Hwnd || (barTab && win = barTab.Hwnd)))
}

; Used, rebuilt or moved: fully there again.
BarAwake() {
    global barIdleTick := A_TickCount, barFaded, barTucked
    if barFaded {
        barFaded := false
        try WinSetTransparent("Off", bar)
    }
    if barTucked {
        barTucked := false
        barTab.Hide(), ShowBar()
        RaiseOnTop()
    }
}

FadeBar() {
    global barFaded
    if barFaded
        return
    barFaded := true
    WinSetTransparent(Round(255 * barOpacity / 100), bar)
}

TuckBar() {
    global barTucked, barTab
    if barTucked
        return
    if barTab
        barTab.Destroy()
    barTab := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08000000", "PenBar tab")
    barTab.BackColor := ACTIVE
    WinGetPos(&x, &y, &w, &h, bar)
    k := A_ScreenDPI / 96
    r := TabRect(mode, {l: x, t: y, r: x + w, b: y + h}, Round(12 * k), Round(90 * k))      ; lib\Dock.ahk
    hit := barTab.AddText("x0 y0 w" Ceil(r[3] / k) " h" Ceil(r[4] / k))
    hit.OnEvent("Click", (*) => BarAwake())
    barTucked := true
    bar.Hide()
    barTab.Show("NA x" r[1] " y" r[2] " w" Ceil(r[3] / k) " h" Ceil(r[4] / k))
    WinMove(r[1], r[2], r[3], r[4], barTab)
}

SetBarOpacity(pct) {
    global barOpacity := pct
    IniWrite(pct, iniFile, "Bar", "idleOpacity")
    StartIdle()
}

SetBarAutoHide(on) {
    global barAutoHide := !!on
    IniWrite(barAutoHide, iniFile, "Bar", "autoHide")
    StartIdle()
}

StartIdle()                                          ; last: everything it looks at exists by now
