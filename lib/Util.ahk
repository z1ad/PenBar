; Util.ahk - small list helpers, the pad's size rules and the update check's
; reading of GitHub's answer. Pure, so tests\run-tests.ahk can check them.

InArray(arr, val) {
    for v in arr
        if v == val
            return true
    return false
}

; Position of v in arr (1 when it isn't there: the first choice).
IndexOf(arr, v) {
    for i, x in arr
        if x = v
            return i
    return 1
}

; Is v the value of one of choices ([value, name] each)?
IsListed(choices, v) {
    for c in choices
        if c[1] = v
            return true
    return false
}

; arr with v in it (on) or not (off), as a new array; empty entries dropped.
ListSet(arr, v, on) {
    out := []
    for x in arr
        if x != "" && x != v
            out.Push(x)
    if on
        out.Push(v)
    return out
}

JoinList(arr) {
    s := ""
    for x in arr
        s .= (s = "" ? "" : ",") x
    return s
}

JoinChars(arr) {
    s := ""
    for x in arr
        s .= x
    return s
}

; list (objects with a name) sorted by name, ignoring case.
SortedByName(list) {
    if !list.Length
        return []
    s := ""
    for i, a in list
        s .= StrReplace(a.name, "`t", " ") "`t" i "`n"
    out := []
    for line in StrSplit(Sort(RTrim(s, "`n")), "`n")
        out.Push(list[Integer(StrSplit(line, "`t")[2])])
    return out
}

; ---- pad sizes (dpi: screen DPI; sizes in physical pixels unless noted) --------
PAD_MIN_INK := 60, KB_ASPECT := 0.36, KB_MAX_H := 230

; Smallest pad [w, h] for a mode: a usable writing / keyboard area below the
; top row (topH physical), minW and btnH logical. The writing pad has its keys
; (Space, Backspace, Tab, Enter, resize) in one row along the bottom, or in a
; column (column) down one side.
PadMinSize(mode, topH, minW, btnH, dpi, column := false, kbScale := 1) {
    k := dpi / 96
    w := Round(minW * k)
    h := mode = "both" ? topH + Round(PAD_MIN_INK * k) + Round(Min(w * KB_ASPECT, KB_MAX_H * k) * kbScale)
       : mode = "keys" ? topH + Round(170 * k)
       : column ? topH + Round((5 * (btnH + 3) + 4) * k)
       : topH + Round(PAD_MIN_INK * k) + Round((btnH + 8) * k)
    return [w + 2, h + 2]
}

; How wide a pad must be for n buttons at the Move end of its top row, with
; Clear and Close after them (see PadTopRow). Logical pixels, buttons iconW wide.
PadRowMinW(n, iconW) => (n + 1) * (iconW + 3) + iconW + 17

; Where key button i of n goes on a writing pad cw x ch (logical pixels), for
; buttons w x h: [x, y]. The resize button keeps the bottom right corner.
PadKeyButtonPos(side, i, n, cw, ch, w, h) {
    m := 4, step := w + 3, y := ch - m - h
    switch side {
        case "left":  return [m, ch - m - h - (n - i) * (h + 3)]
        case "right": return [cw - m - w, ch - m - h - (n - i + 1) * (h + 3)]
        case "bottomcenter": return [Max(m, (cw - n * step + 3) // 2) + (i - 1) * step, y]
        case "bottomright":  return [cw - m - w - (n - i + 1) * step, y]
    }
    return [m + (i - 1) * step, y]
}

; Button sizes at pct percent (Settings > Customise), never too small to tap.
ScaledSize(size, pct) => {w: Max(18, Round(size.w * pct / 100)), h: Max(22, Round(size.h * pct / 100)), font: Max(7, Round(size.font * pct / 100))}

; A number from the settings file, kept between lo and hi.
ClampInt(n, lo, hi) => Max(lo, Min(hi, n))

; kbScale: taller or shorter keys, from Settings.
; Keyboard height in the combined pad: set by its width cw, so the keys keep
; their shape; whatever is left of avail goes to the writing area.
PadKbHeight(cw, avail, square, dpi, kbScale := 1) {
    k := dpi / 96
    want := square ? SquareKbHeight(cw, dpi) : Round(Min(cw * KB_ASPECT, KB_MAX_H * k) * kbScale)
    return Max(Round(90 * k), Min(want, avail - Round(PAD_MIN_INK * k)))
}

; Keyboard height that makes the keys square at width cw: rows are 14 units
; wide and there are 5 rows.
KbGap(dpi) => Max(3, Round(4 * dpi / 96))
SquareKbHeight(cw, dpi) {
    gap := KbGap(dpi)
    keyW := (cw - gap) / 14 - gap
    return Round(5 * keyW + 6 * gap)
}

; Why offline dictation stopped by itself, for the user (reason: dictate.ps1's).
DictationProblem(reason) {
    switch Trim(reason, " `t`r`n") {
        case "microphone": return "No microphone was found. Plug one in, or allow desktop apps to use it in Windows Settings > Privacy > Microphone."
        case "language":   return "Windows has no offline speech recognition for the chosen language. Add it in Windows Settings > Time & language > Speech."
        case "speech":     return "Windows' offline speech recognition isn't installed on this PC. Use Windows voice typing instead (Settings > Typing)."
    }
    return "Offline dictation stopped unexpectedly. Tap Dictate to try again."
}

; ---- update check ------------------------------------------------------------------
; GitHub's answer about the latest release: {msg, newer} (newer: the newer
; version, or "" when there is none or the answer couldn't be read).
ReleaseCheck(status, body, current) {
    if status != 200 || !RegExMatch(body, '"tag_name"\s*:\s*"v?([^"]+)"', &m)
        return {msg: "Couldn't read the latest release (HTTP " status ").", newer: ""}
    if VerCompare(m[1], current) > 0
        return {msg: "PenBar " m[1] " is available (you have " current ").", newer: m[1]}
    return {msg: "You have the latest version (" current ").", newer: ""}
}
