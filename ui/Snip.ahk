; Snip.ahk - the Screenshot button: draw a box with the pen, a finger or the
; mouse, and that piece of the screen is on the clipboard, ready to paste.
;
; The screen is copied first, without PenBar's own windows, and shown dimmed
; over everything. That window never takes the focus, so the text cursor is
; still where it was and Paste goes there.

ScreenshotButton(*) {
    if snipMode = "windows"
        KeysFn("{PrintScreen}")()
    else
        SetTimer(SnipStart, -1)                      ; it hides the button that was tapped
}

SetSnipMode(v) {
    global snipMode := v
    IniWrite(v, iniFile, "Bar", "screenshotButton")
}

SNIP_MESSAGES := [[0xF, SnipPaint], [0x14, SnipErase], [0x20, SnipCursor], [0x21, SnipNoActivate], [0x24B, SnipNoActivate],
    [0x245, SnipPointer], [0x246, SnipPointer], [0x247, SnipPointer], [0x24C, SnipPointerLost],
    [0x200, SnipMouse], [0x201, SnipMouse], [0x202, SnipMouse], [0x203, SnipMouse], [0x204, SnipMouse],
    [0x7E, SnipScreenChanged]]

; snip: {hwnd, gui, x, y, w, h: the whole desktop; shot, dim, back: its
; pictures (SnipPicture); from: the first corner, box, id: the pointer drawing}.
SnipStart() {
    global snip
    if snip
        return
    snip := {hwnd: 0, gui: 0, pics: [], from: 0, box: 0, id: 0, touch: false, penTick: 0,
        x: SysGet(76), y: SysGet(77), w: SysGet(78), h: SysGet(79)}
    TipHide()
    for g in [bar, pad, barTab]
        if g
            DllCall("ShowWindow", "ptr", g.Hwnd, "int", 0)
    Sleep(80)                                        ; what was under them is drawn again
    try DllCall("dwmapi\DwmFlush")
    try {
        SnipCapture()
        g := Gui("+AlwaysOnTop -Caption +ToolWindow -DPIScale +E0x08000000", "PenBar screenshot")
        g.BackColor := "000000"
        snip.gui := g, snip.hwnd := g.Hwnd
        for m in SNIP_MESSAGES
            OnMessage(m[1], m[2])
        g.Show("NA x" snip.x " y" snip.y " w" snip.w " h" snip.h)
        SnipDraw({l: 0, t: 0, w: snip.w, h: snip.h})
        Hotkey("Escape", SnipCancel, "On")
    } catch {
        SnipEnd()
        TrayTip("Couldn't take a screenshot.", "PenBar")
    }
}

SnipCancel(*) => SetTimer(SnipEnd, -1)               ; not from inside its window's own message

; Back to normal: PenBar's windows return as they should be now.
SnipEnd() {
    global snip
    if !snip
        return
    s := snip, snip := 0
    try Hotkey("Escape", "Off")
    for m in SNIP_MESSAGES
        OnMessage(m[1], m[2], 0)
    if s.gui
        s.gui.Destroy()
    for p in s.pics
        DllCall("SelectObject", "ptr", p.dc, "ptr", p.old), DllCall("DeleteObject", "ptr", p.bmp), DllCall("DeleteDC", "ptr", p.dc)
    if pad && padVisible
        DllCall("ShowWindow", "ptr", pad.Hwnd, "int", 8)          ; SW_SHOWNA
    if barTucked
        DllCall("ShowWindow", "ptr", barTab.Hwnd, "int", 8)
    else
        ShowBar()
    BarAwake(), RaiseOnTop()
}

; ---- the pictures ------------------------------------------------------------------

; A w x h picture to draw in: {dc, bmp, old}. SnipEnd frees it.
SnipPicture(screen, w, h) {
    dc := DllCall("CreateCompatibleDC", "ptr", screen, "ptr")
    bmp := DllCall("CreateCompatibleBitmap", "ptr", screen, "int", w, "int", h, "ptr")
    p := {dc: dc, bmp: bmp, old: DllCall("SelectObject", "ptr", dc, "ptr", bmp, "ptr")}
    snip.pics.Push(p)
    if !bmp
        throw Error("No memory for the picture")
    return p
}

SnipBlt(to, x, y, w, h, from, fx, fy) => DllCall("BitBlt", "ptr", to, "int", x, "int", y, "int", w, "int", h,
    "ptr", from, "int", fx, "int", fy, "uint", 0xCC0020)

; The desktop as it is (shot), and dimmed with the hint on it (dim).
SnipCapture() {
    s := snip, screen := DllCall("GetDC", "ptr", 0, "ptr")
    try {
        s.shot := SnipPicture(screen, s.w, s.h), s.dim := SnipPicture(screen, s.w, s.h), s.back := SnipPicture(screen, s.w, s.h)
        black := SnipPicture(screen, 1, 1)
        if !SnipBlt(s.shot.dc, 0, 0, s.w, s.h, screen, s.x, s.y)
            throw Error("The screen can't be read")
    } finally {
        DllCall("ReleaseDC", "ptr", 0, "ptr", screen)
    }
    SnipBlt(s.dim.dc, 0, 0, s.w, s.h, s.shot.dc, 0, 0)
    DllCall("PatBlt", "ptr", black.dc, "int", 0, "int", 0, "int", 1, "int", 1, "uint", 0x42)
    DllCall("msimg32\AlphaBlend", "ptr", s.dim.dc, "int", 0, "int", 0, "int", s.w, "int", s.h,
        "ptr", black.dc, "int", 0, "int", 0, "int", 1, "int", 1, "uint", 115 << 16)
    k := A_ScreenDPI / 96, wa := WorkArea(), dc := s.dim.dc
    font := DllCall("CreateFontW", "int", -Round(20 * k), "int", 0, "int", 0, "int", 0, "int", 600, "uint", 0, "uint", 0, "uint", 0,
        "uint", 1, "uint", 0, "uint", 0, "uint", 5, "uint", 0, "str", "Segoe UI", "ptr")
    old := DllCall("SelectObject", "ptr", dc, "ptr", font, "ptr")
    DllCall("SetBkMode", "ptr", dc, "int", 2), DllCall("SetBkColor", "ptr", dc, "uint", 0x202020), DllCall("SetTextColor", "ptr", dc, "uint", 0xFFFFFF)
    rc := Buffer(16), NumPut("int", wa.l - s.x, "int", wa.t - s.y + Round(24 * k), "int", wa.r - s.x, "int", wa.t - s.y + Round(64 * k), rc)
    DllCall("DrawTextW", "ptr", dc, "str", "  Draw a box around what you want to copy. Tap to cancel.  ", "int", -1, "ptr", rc, "uint", 0x25)   ; centred, one line
    DllCall("SelectObject", "ptr", dc, "ptr", old), DllCall("DeleteObject", "ptr", font)
}

; Show one part of the window: dimmed, but clear inside the box.
SnipDraw(part, dc := 0) {
    s := snip, back := s.back.dc
    SnipBlt(back, part.l, part.t, part.w, part.h, s.dim.dc, part.l, part.t)
    if b := s.box {
        e := SnipEdge(), rc := Buffer(16), brush := DllCall("CreateSolidBrush", "uint", ThemeBGR(ACTIVE), "ptr")
        NumPut("int", b.l - e, "int", b.t - e, "int", b.l + b.w + e, "int", b.t + b.h + e, rc)
        DllCall("FillRect", "ptr", back, "ptr", rc, "ptr", brush), DllCall("DeleteObject", "ptr", brush)
        SnipBlt(back, b.l, b.t, b.w, b.h, s.shot.dc, b.l, b.t)
    }
    own := dc ? 0 : DllCall("GetDC", "ptr", s.hwnd, "ptr")
    SnipBlt(dc ? dc : own, part.l, part.t, part.w, part.h, back, part.l, part.t)
    if own
        DllCall("ReleaseDC", "ptr", s.hwnd, "ptr", own)
}
SnipEdge() => Max(2, Round(2 * A_ScreenDPI / 96))

; Put box on the clipboard as a picture. 24 bits a pixel: with 32, some apps
; take the unused byte for transparency and paste nothing.
SnipCopy(b) {
    crop := SnipPicture(snip.shot.dc, b.w, b.h)
    SnipBlt(crop.dc, 0, 0, b.w, b.h, snip.shot.dc, b.l, b.t)
    DllCall("SelectObject", "ptr", crop.dc, "ptr", crop.old)      ; GetDIBits wants it free
    size := ((b.w * 3 + 3) & ~3) * b.h
    mem := DllCall("GlobalAlloc", "uint", 0x42, "uptr", 40 + size, "ptr")
    if !mem
        return false
    p := DllCall("GlobalLock", "ptr", mem, "ptr")
    NumPut("uint", 40, "int", b.w, "int", b.h, "ushort", 1, "ushort", 24, "uint", 0, "uint", size, p)
    ok := DllCall("GetDIBits", "ptr", crop.dc, "ptr", crop.bmp, "uint", 0, "uint", b.h, "ptr", p + 40, "ptr", p, "uint", 0)
    DllCall("GlobalUnlock", "ptr", mem)
    if ok {
        ok := false
        loop 20                                      ; another app may have the clipboard open
            if ok := DllCall("OpenClipboard", "ptr", A_ScriptHwnd)
                break
            else
                Sleep(25)
        if ok {
            DllCall("EmptyClipboard")
            ok := DllCall("SetClipboardData", "uint", 8, "ptr", mem, "ptr")       ; CF_DIB: Windows owns mem now
            DllCall("CloseClipboard")
        }
    }
    if !ok
        DllCall("GlobalFree", "ptr", mem)
    return !!ok
}

; ---- drawing the box ---------------------------------------------------------------
; Points are in the picture: (0, 0) is the desktop's top left corner.

SnipDown(x, y) {
    snip.from := [x, y]
    SnipShowBox(0)
}

SnipMove(x, y) {
    if snip.from
        SnipShowBox(SnipBox(snip.from[1], snip.from[2], x, y, snip.w, snip.h))
}

SnipUp(x, y) {
    if !snip.from
        return
    SnipMove(x, y)
    snip.from := 0
    switch SnipResult(snip.box, A_ScreenDPI / 96) {
        case "tap":  SnipCancel()
        case "thin": SnipShowBox(0)
        case "box":  SetTimer(SnipTake, -1)
    }
}

SnipTake() {
    if !snip || !snip.box
        return
    b := snip.box, x := snip.x + b.l, y := snip.y + b.t + b.h
    ok := false
    try ok := SnipCopy(b)
    SnipEnd()
    if !ok
        return TrayTip("Couldn't copy the screenshot. Try again.", "PenBar")
    ToolTip("Copied. Tap Paste.", x, y + 8, 2)
    SetTimer(() => ToolTip(, , , 2), -1500)
}

; Draw again only what the old and the new box cover.
SnipShowBox(new) {
    old := snip.box, snip.box := new, e := SnipEdge()
    if !old && !new
        return
    a := old ? old : new, b := new ? new : old
    l := Max(0, Min(a.l, b.l) - e), t := Max(0, Min(a.t, b.t) - e)
    r := Min(snip.w, Max(a.l + a.w, b.l + b.w) + e), bottom := Min(snip.h, Max(a.t + a.h, b.t + b.h) + e)
    SnipDraw({l: l, t: t, w: r - l, h: bottom - t})
}

; ---- its window's messages -----------------------------------------------------------

SnipOwn(hwnd) => snip && snip.hwnd = hwnd

SnipPaint(wParam, lParam, msg, hwnd) {
    if !SnipOwn(hwnd)
        return
    ps := Buffer(72, 0), dc := DllCall("BeginPaint", "ptr", hwnd, "ptr", ps, "ptr"), o := A_PtrSize + 4
    l := NumGet(ps, o, "int"), t := NumGet(ps, o + 4, "int")
    SnipDraw({l: l, t: t, w: NumGet(ps, o + 8, "int") - l, h: NumGet(ps, o + 12, "int") - t}, dc)
    DllCall("EndPaint", "ptr", hwnd, "ptr", ps)
    return 0
}

SnipErase(wParam, lParam, msg, hwnd) {
    if SnipOwn(hwnd)
        return 1
}

SnipCursor(wParam, lParam, msg, hwnd) {
    if !SnipOwn(hwnd)
        return
    DllCall("SetCursor", "ptr", DllCall("LoadCursor", "ptr", 0, "ptr", 32515, "ptr"))    ; IDC_CROSS
    return 1
}

SnipNoActivate(wParam, lParam, msg, hwnd) {
    if SnipOwn(hwnd)
        return 3                                     ; PA_NOACTIVATE, MA_NOACTIVATE
}

SnipScreenChanged(*) {
    SnipCancel()                                     ; the picture no longer fits the screen
}

; The pen or a finger. The pen wins, and a hand resting on the screen draws nothing.
SnipPointer(wParam, lParam, msg, hwnd) {
    if !SnipOwn(hwnd)
        return
    id := wParam & 0xFFFF, type := PointerType(id)
    if type != 2 && type != 3
        return
    if type = 3
        snip.penTick := A_TickCount
    x := (lParam << 48 >> 48) - snip.x, y := (lParam << 32 >> 48) - snip.y
    if msg = 0x246 {
        if type = 2 && (IsPalm(id) || A_TickCount - snip.penTick < 700) || snip.id && !(type = 3 && snip.touch)
            return 0
        snip.id := id, snip.touch := type = 2
        SnipDown(x, y)
    } else if id = snip.id {
        if msg = 0x245 {
            SnipMove(x, y)
        } else {
            snip.id := 0
            SnipUp(x, y)
        }
    }
    return 0
}

SnipPointerLost(wParam, lParam, msg, hwnd) {
    if SnipOwn(hwnd) && snip.id && snip.id = (wParam & 0xFFFF)
        snip.id := 0, snip.from := 0, SnipShowBox(0)
}

SnipMouse(wParam, lParam, msg, hwnd) {
    if !SnipOwn(hwnd) || (DllCall("GetMessageExtraInfo", "ptr") & 0xFFFFFF00) = 0xFF515700     ; made from pen / touch
        return
    x := lParam << 48 >> 48, y := lParam << 32 >> 48
    if msg = 0x201 || msg = 0x203 {
        DllCall("SetCapture", "ptr", hwnd)
        SnipDown(x, y)
    } else if msg = 0x200 {
        if !snip.id
            SnipMove(x, y)
    } else if msg = 0x202 {
        DllCall("ReleaseCapture")
        SnipUp(x, y)
    } else {
        SnipCancel()                                 ; the right button
    }
    return 0
}
