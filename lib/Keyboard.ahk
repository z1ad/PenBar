; Keyboard.ahk - PenBar's keyboard: its screens, where the keys go, what
; they show, accents and Shift.
;
; Pure decisions only (no drawing, no keys sent), so tests\run-tests.ahk can
; check them. Needs lib\Settings.ahk (the letter rows of each layout).

; Key: [kind, value, width, label, "dark"]; a plain string is a character
; key. Kinds: char, back, tab, caps, enter, shift, page, ctrl, alt, win, fn,
; layer, emoji, space, send. Rows are 14 units wide, laid out like a real
; keyboard: Esc top left, Backspace ending row 2, Enter ending row 3, emoji in
; the corner above the resize button. Every screen has the same keys in the
; same places.
KB_MODROW(layerKey, layerLabel) => [["layer", layerKey, 1.5, layerLabel], ["ctrl", "", 1.25, "Ctrl"], ["win", "", 1.25, ""],
    ["space", " ", 6, ""], ["alt", "", 1.25, "Alt"], ["fn", "", 1.25, "Fn"]]
KB_ESC   := ["send", "{Esc}", 1, "Esc", "dark"]
KB_BACK  := ["back", "", 2.5, "⌫"]
KB_ENTER := ["enter", "", 2.25, "Enter"]
KB_EMOJI := ["emoji", "", 1.75, "☺"]                 ; above the resize button
KB_F(n)  => ["send", "{F" n "}", 1, "F" n]
; Fn + a number-row key = F1..F12 (Fn stays on for the next key, like Ctrl).
KB_FN_KEYS := Map("1", 1, "2", 2, "3", 3, "4", 4, "5", 5, "6", 6, "7", 7, "8", 8, "9", 9, "0", 10, "-", 11, "+", 12)

; The letters screen follows the layout chosen in Settings.
KbAbcRows(layout) => [
    [KB_ESC, "``","1","2","3","4","5","6","7","8","9","0","-","+"],
    KbRow(["tab", "", 1.5, "Tab"], KbLetterRow(layout, 1), KB_BACK),
    KbRow(["caps", "", 1.75, "Caps"], KbLetterRow(layout, 2), KB_ENTER),
    KbRow(["shift", "", 2.25, "Shift"], KbLetterRow(layout, 3), KB_EMOJI),
    KB_MODROW("sym", "&123")]
KbRow(first, letters, last) {
    row := [first]
    row.Push(letters*)
    row.Push(last)
    return row
}
; Symbols sit roughly where they are on a real keyboard.
KbLayers(layout) => Map(
    "abc", KbAbcRows(layout),
    "sym", [
        [KB_ESC, "~","!","@","#","$","%","^","&","*","(",")","_","="],
        [["tab", "", 1.5, "Tab"], "€","£","¥","°","[","]","{","}","\","|", KB_BACK],
        [["caps", "", 1.75, "Caps"], "§","©","®","™","…",":","'",'"',"¢","•", KB_ENTER],
        [["page", "", 2.25, "1/2"], "×","÷","±","<",">","?","¡","¿","«","»", KB_EMOJI],
        KB_MODROW("abc", "abc")],
    "sym2", [
        [KB_ESC, KB_F(1), KB_F(2), KB_F(3), KB_F(4), KB_F(5), KB_F(6), KB_F(7), KB_F(8), KB_F(9),
            KB_F(10), KB_F(11), KB_F(12), ["send", "{Del}", 1, "Del", "dark"]],
        [["tab", "", 1.5, "Tab"], ["send", "{Home}", 2, "Home"], ["send", "{PgUp}", 2, "PgUp"], ["send", "{Ins}", 1, "Ins"],
            "∞","≠","≤", ["send", "{Up}", 1, "↑"], "≥", KB_BACK],
        [["caps", "", 1.75, "Caps"], ["send", "{End}", 1, "End"], ["send", "{PrintScreen}", 1, "PrtSc"], ["send", "{PgDn}", 2, "PgDn"],
            "≈","π","√", ["send", "{Left}", 1, "←"], ["send", "{Down}", 1, "↓"], ["send", "{Right}", 1, "→"], KB_ENTER],
        [["page", "", 1, "2/2"], ["shift", "", 1.25, "Shift"], "“","”","‘","’","†","‡","¶","µ","¬","¦", KB_EMOJI],
        KB_MODROW("abc", "abc")])

; Small hint in the corner of a key: its Shift symbol, as on a US keyboard.
KB_HINT := Map("``", "~", "1", "!", "2", "@", "3", "#", "4", "$", "5", "%", "6", "^", "7", "&", "8", "*", "9", "(", "0", ")",
    "-", "_", "+", "=", ",", "<", ".", ">", "/", "?", ";", ":", "\", "|")
; Hold a key for these alternatives (the Shift symbol first, then international
; letters and extra punctuation).
KB_ALTS := Map("``", "~", "1", "!¹½", "2", "@²", "3", "#³", "4", "$€£", "5", "%", "6", "^", "7", "&", "8", "*", "9", "(", "0", ")°",
    "+", "=±", ",", "<'", ".", ">…", "/", "?", "\", "|", ";", ":'", "a", "àáâäãåāæąă", "c", "çćčċ", "e", "èéêëēėęě", "i", "ìíîïīįı", "n", "ñńňņ", "o", "òóôöõøōœő",
    "s", "ßśšşș", "u", "ùúûüūůűų", "y", "ýÿ", "z", "žźż", "l", "łľĺļ", "g", "ğģġ", "d", "ðďđ", "r", "řŕ", "t", "ťțţþ", "k", "ķ", "h", "ħ",
    "-", "_–—", "?", "¿", "!", "¡", "$", "€£¥¢", "'", "‘’", '"', "“”«»")

; Key rectangles for a screen of rows, in a kbW x kbH keyboard (pixels).
; Every row fills the width; the bottom row stops short of the corner cell
; (cornerW wide), where the pad's resize button sits. Returns {keys, corner}.
KbKeyRects(rows, kbW, kbH, gap, cornerW) {
    rowH := (kbH - gap * (rows.Length + 1)) / rows.Length
    parsed := []
    for row in rows {
        keys := []
        for k in row
            keys.Push(IsObject(k) ? {k: k[1], v: k[2], w: k[3], lab: k[4], dark: k.Length >= 5} : {k: "char", v: k, w: 1, lab: k, dark: false})
        parsed.Push(keys)
    }
    RowY(r) => gap + (r - 1) * (rowH + gap)
    n := parsed.Length
    for r, keys in parsed {
        if r = n
            continue
        total := 0
        for kk in keys
            total += kk.w
        unit := (kbW - 2 * gap + gap) / total            ; a unit includes its share of the gap
        x := gap
        for kk in keys
            kk.l := Round(x), kk.t := Round(RowY(r)), kk.r := Round(x + kk.w * unit - gap), kk.b := Round(RowY(r) + rowH), x += kk.w * unit
    }
    corner := {l: kbW - gap - cornerW, t: Round(RowY(n)), r: kbW - gap, b: Round(RowY(n) + rowH)}
    unit := (kbW - gap) / 14, fixedW := 0, bottom := parsed[n]
    for kk in bottom
        if kk.k != "space"
            fixedW += kk.w * unit
    span := corner.l - gap                               ; keys run from gap up to the corner, gaps included
    x := gap
    for kk in bottom {
        kw := kk.k = "space" ? Max(unit, span - fixedW) : kk.w * unit
        kk.l := Round(x), kk.t := Round(RowY(n)), kk.r := Round(x + kw - gap), kk.b := Round(RowY(n) + rowH)
        x += kw
    }
    out := []
    for keys in parsed
        for kk in keys
            out.Push(kk)
    return {keys: out, corner: corner}
}

; The rows of a screen that show: the letters may do without the number row.
KbShownRows(rows, layer, numberRow) {
    if numberRow || layer != "abc"
        return rows
    out := rows.Clone(), out.RemoveAt(1)
    return out
}

; Without the number row, the first ten letters of the top row get a digit:
; shown in their corner, typed by holding the key.
KbAddDigits(keys) {
    n := 0
    for kk in keys
        if kk.k = "char" && n < 10
            n++, kk.digit := String(Mod(n, 10))
}

; The keys squeezed into another shape: "split" leaves a gap in the middle for
; holding a tablet with both hands, "left" and "right" bring every key within
; reach of one. The space bar of a split keyboard bridges the gap. corner (the
; resize button's cell) moves along.
KbShapeKeys(keys, kbW, shape, gap, corner := 0) {
    if shape = "full"
        return keys
    f := shape = "split" ? 0.8 : 0.7
    FromLeft(x) => Round(x * f)
    FromRight(x) => Round(kbW - (kbW - x) * f)
    for kk in keys {
        mid := (kk.l + kk.r) / 2 < kbW / 2
        l := shape = "left" || (shape = "split" && mid), r := l
        if shape = "split" && kk.k = "space"
            l := true, r := false
        kk.l := l ? FromLeft(kk.l) : FromRight(kk.l), kk.r := r ? FromLeft(kk.r) : FromRight(kk.r)
    }
    if corner && shape != "left"
        corner.l := FromRight(corner.l), corner.r := FromRight(corner.r)
    return keys
}

; Centres of the letter keys (for swipe typing): letter -> [x, y].
KbLetterCenters(keys) {
    c := Map()
    for kk in keys
        if kk.k = "char" && StrLen(kk.v) = 1 && (kk.v ~= "^[a-zß]$" || !(StrUpper(kk.v) == StrLower(kk.v)))
            c[kk.v] := [(kk.l + kk.r) / 2, (kk.t + kk.b) / 2]
    return c
}

; The key at a keyboard point, or 0.
KbKeyAt(keys, p) {
    for key in keys
        if p[1] >= key.l && p[1] < key.r && p[2] >= key.t && p[2] < key.b
            return key
    return 0
}

; st: {layer, shift (0 off, 1 next key, more = held), caps, fn, clear (Shift +
; Backspace clears the text box)}.
; Letters are capitals when exactly one of Shift / Caps Lock is on.
; auto: PenBar put Shift on for the first letter of a sentence (letters only).
KbIsUpper(st) => st.layer = "abc" && (st.caps != (st.shift > 0) || (st.HasProp("auto") && st.auto && !st.caps))
; c as a capital. In Turkish, i and ı each have their own.
KbCapital(c, turkish := false) => c = "ı" ? (turkish ? "I" : "İ") : turkish && c == "i" ? "İ" : StrUpper(c)
; Shift also brings up the symbols on the number / punctuation keys (Shift+2 = @).
; The numbers stay in a shortcut (mods: Ctrl, Alt or Win is on): Ctrl+Shift+2.
KbIsShifted(key, st) => !(st.HasProp("mods") && st.mods && key.v ~= "^[0-9]$") && st.layer = "abc" && st.shift > 0 && key.k = "char" && KB_HINT.Has(key.v)
KbIsFnKey(key, st) => st.fn && st.layer = "abc" && key.k = "char" && KB_FN_KEYS.Has(key.v)

; What a key shows.
KbKeyLabel(key, st) => KbIsFnKey(key, st) ? "F" KB_FN_KEYS[key.v]
    : key.k = "back" && st.clear && st.layer = "abc" && st.shift > 0 ? "Clear"
    : KbIsShifted(key, st) ? KB_HINT[key.v]
    : key.k = "char" && KbIsUpper(st) ? KbCapital(key.lab, st.turkish) : key.lab

; The small Shift symbol in its corner ("" for none, or hints off).
KbKeyHint(key, st, hints) => key.HasProp("digit") && st.layer = "abc" ? key.digit : !hints || KbIsShifted(key, st) ? "" : st.layer = "abc" && key.k = "char" && KB_HINT.Has(key.v) ? KB_HINT[key.v] : ""

; The character a character key types.
KbKeyChar(key, st) {
    c := KbIsShifted(key, st) ? KB_HINT[key.v] : key.v
    return KbIsUpper(st) ? KbCapital(c, st.turkish) : c
}

; ---- sliding along Space -----------------------------------------------------------
KB_SLIDE_STEP := 0.3                                 ; key widths for each character the cursor moves

; Has a press on Space become a slide? Sideways, and further than a hasty tap slips.
KbSlideStarts(from, p, unit) => Abs(p[1] - from[1]) > unit * 0.5 && Abs(p[1] - from[1]) > Abs(p[2] - from[2])

; Whole characters from the last one to x: negative to the left, 0 until a full
; step, so a finger that trembles doesn't move the cursor to and fro.
KbSlideSteps(from, x, step) => Integer((x - from) / step)

KbHasAlts(key) => key.HasProp("digit") || KB_ALTS.Has(StrLower(key.v))

; Hold a key: the plain character first (so a hold that changes nothing still
; types it), then its digit if it has one, then its alternatives. upper:
; letters in capitals.
KbAltChars(v, upper, digit := "", turkish := false) {
    if digit = "" && !KB_ALTS.Has(StrLower(v))
        return []
    up := upper && StrUpper(v) !== StrLower(v)
    chars := [up ? KbCapital(v, turkish) : v]
    if digit != ""
        chars.Push(digit)
    loop parse KB_ALTS.Has(StrLower(v)) ? KB_ALTS[StrLower(v)] : ""
        chars.Push(up ? KbCapital(A_LoopField, turkish) : A_LoopField)
    return chars
}

; The strip of alternatives above a held key (below it on the top row),
; kept inside the keyboard. One rectangle {l, t, r, b, ch} per character.
KbPopupKeys(key, chars, kbW, gap := 3) {
    w := key.r - key.l, h := key.b - key.t
    total := chars.Length * (w + gap) - gap
    x := Max(0, Min(key.l, kbW - total))
    y := key.t - h - gap
    if y < 0
        y := key.b + gap
    keys := []
    for i, c in chars
        keys.Push({l: Round(x + (i - 1) * (w + gap)), t: Round(y), r: Round(x + (i - 1) * (w + gap) + w), b: Round(y + h), ch: c})
    return keys
}

; Which alternative a point over the strip picks (0: none, slid away).
KbPopupPick(pkeys, p) {
    sel := 0, h := pkeys[1].b - pkeys[1].t
    for i, pk in pkeys
        if p[1] >= pk.l && p[1] < pk.r && p[2] >= pk.t - h && p[2] < pk.b + 1.5 * h
            sel := i
    return sel
}

; Shift tapped: [shift, caps]. A tap turns Shift on for the next key (or off
; again); a second tap within 400 ms of the first turns Caps Lock on instead.
KbShiftTap(shift, caps, lastTap, now) {
    if shift = 1 && now - lastTap < 400 && !caps
        return [0, true]
    return [shift ? 0 : 1, caps]
}

; Ctrl / Alt / Win are sticky: the prefix for the next key.
KbModPrefix(mods) => (mods["ctrl"] ? "^" : "") (mods["alt"] ? "!" : "") (mods["win"] ? "#" : "")

; A character typed on the keyboard continues the word being typed, or ends it.
KbWordAfter(word, c) => c ~= "^[A-Za-zÀ-ÖØ-öø-žȘșȚț'’]$" ? word c : ""
