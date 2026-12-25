; TapRules.ahk - what PenBar does when you tap outside its own windows.
;
; Pure decisions only: no Windows calls, no globals. PenBar.ahk gathers the
; facts (where the tap was, is the focused element a text field, is the pad
; showing) and asks these functions what to do, so tests\run-tests.ahk can
; check every case without a pen, a screen or a running PenBar.

; What kind of pointer made the tap. Windows marks most pen / touch clicks
; (extra info 0xFF5157xx), but not every pen does: a click marked "mouse" that
; came right after the pen or touch screen reported anything, or while the
; cursor was hidden, is really a pen / touch tap.
;   kind       "mouse", "pen" or "touch" (from the click's extra info)
;   t          tick count when the pointer went down
;   lastPen    tick count the pen last reported (raw input), 0 if never
;   lastTouch  same for the touch screen
;   hidden     the cursor was hidden when the pointer went down
TapKind(kind, t, lastPen, lastTouch, hidden) {
    if kind != "mouse"
        return kind
    if lastPen && lastPen >= t - 400
        return "pen"
    if (lastTouch && lastTouch >= t - 400) || hidden
        return "touch"
    return "mouse"
}

; "tap" or "drag" (selecting text, scrolling...).
;   dx, dy  how far the pointer moved (physical pixels)
;   scale   A_ScreenDPI / 96
; (Pen swipes as shortcuts were dropped in 1.2: Windows turns quick pen strokes
; into flicks and handwriting before an app sees them.)
TapGesture(dx, dy, scale) => Max(Abs(dx), Abs(dy)) < 12 * scale ? "tap" : "drag"

; May a tap on a text field open the pad by itself?
;   o.autoOpen     "Open the pad when tapping a text field"
;   o.openOnClick  mouse clicks count too
;   o.tabletOnly   only while the keyboard is detached / folded away
;   o.tablet       the device is in tablet posture now
CanAutoOpen(kind, o) {
    return !!(o.autoOpen && (!o.tabletOnly || o.tablet) && (kind != "mouse" || o.openOnClick))
}

; Is it worth asking UI Automation about the focused element? (That call can
; be slow, so a tap that could change nothing skips it.)
NeedsFocusCheck(gesture, kind, padVisible, o) {
    return gesture = "tap" && (padVisible || CanAutoOpen(kind, o))
}

; What to do with a tap, once the focused element is known.
;   edit          the tap landed on a text field that has the focus
;   s.padVisible  the pad is showing
;   s.fieldSeen   the pad has been serving a text field (opened by a tap, or
;                 tapped into while open)
;   s.dismissed   you closed the pad while in this same field
; Returns:
;   "open"   show the pad                "serve"  pad stays, now serving this field
;   "hide"   hide the pad
;   "none"   nothing
TapAction(gesture, kind, edit, s, o) {
    if gesture != "tap"
        return "none"
    if edit {
        if s.padVisible
            return "serve"
        return CanAutoOpen(kind, o) && !s.dismissed ? "open" : "none"
    }
    return s.padVisible && s.fieldSeen ? "hide" : "none"
}

; May this touch down draw on the writing area? A resting palm never does, a
; finger only when writing isn't kept to the pen.
MayWrite(kind, penOnly, palm) => kind = "touch" ? !palm && !penOnly : true
