; Theme.ahk - PenBar's colour themes (Settings > Customise), and the outline
; that keeps an app's icon visible on any theme.
;
; Pure data and decisions, so tests\run-tests.ahk can check every theme.
; Colours are RGB hex strings, as AutoHotkey's Gui options take them; GDI
; drawing needs them as BGR numbers (ThemeBGR).
;
;   bg      the bar             btn     a button          hit     a button being pressed
;   pad     the pad             active  a button that is on (and a key that is on)
;   fg      icons and text      grip    the move handle
;   key     a key               keyDark Esc / Tab / Shift... keys
;   popup   the accents strip   hint    the small Shift symbol on a key
;   ink     the default ink colour (the first "Default" ink in Settings)

; [id, name in Settings], in the order Settings lists them
THEME_LIST := [["system", "Match Windows (default)"], ["dark", "Dark"], ["light", "Light"], ["blue", "Blue"],
    ["green", "Green"], ["purple", "Purple"], ["pink", "Pink"], ["orange", "Orange"], ["yellow", "Yellow"],
    ["silver", "Silver"], ["black", "Black"], ["custom", "My own colours"]]

THEMES := Map(
    "dark",   {bg: "2B2B2B", btn: "3C3C3C", hit: "6A6A6A", pad: "202020", active: "0F6CBD", fg: "FFFFFF", grip: "AAAAAA",
               key: "3A3A3A", keyDark: "2C2C2C", popup: "505050", hint: "B0B0B0", ink: "FFFFFF"},
    "light",  {bg: "E6E6E6", btn: "FAFAFA", hit: "C8C8C8", pad: "F7F7F7", active: "9CC8EE", fg: "1A1A1A", grip: "707070",
               key: "FFFFFF", keyDark: "E2E2E2", popup: "D6D6D6", hint: "707070", ink: "1A1A1A"},
    "blue",   {bg: "1B2838", btn: "26374D", hit: "3E5A7A", pad: "141F2C", active: "2F80ED", fg: "FFFFFF", grip: "8FA6C0",
               key: "2A3D55", keyDark: "213146", popup: "3A5270", hint: "9DB3CC", ink: "FFFFFF"},
    "green",  {bg: "1C2A22", btn: "27392E", hit: "3F5C4A", pad: "15201A", active: "2E9D5B", fg: "FFFFFF", grip: "93B09D",
               key: "2B3F33", keyDark: "223228", popup: "3B5444", hint: "A4C0AD", ink: "FFFFFF"},
    "purple", {bg: "2A2038", btn: "3A2D4D", hit: "5A4777", pad: "1F1829", active: "8A5CF6", fg: "FFFFFF", grip: "B3A3CC",
               key: "3D3052", keyDark: "312642", popup: "4F3F69", hint: "BFB0D6", ink: "FFFFFF"},
    "pink",   {bg: "A8325F", btn: "BA4170", hit: "D9779E", pad: "8C2950", active: "651634", fg: "FFFFFF", grip: "FFC7DC",
               key: "C04B79", keyDark: "AD3D69", popup: "D46A94", hint: "FFD3E4", ink: "FFFFFF"},
    "orange", {bg: "A9480F", btn: "BB5719", hit: "D9854E", pad: "8E3C0B", active: "662803", fg: "FFFFFF", grip: "FFCFAE",
               key: "C2602A", keyDark: "AD501C", popup: "D47A45", hint: "FFDAC2", ink: "FFFFFF"},
    "yellow", {bg: "EFCB45", btn: "F8DE7A", hit: "D9B22A", pad: "FFF3C2", active: "C99400", fg: "2A2200", grip: "6E5E1A",
               key: "FFF8D6", keyDark: "F4E19A", popup: "E9CF6C", hint: "6E5E1A", ink: "2A2200"},
    "silver", {bg: "C4C9CF", btn: "DCDFE3", hit: "A9AFB7", pad: "EDEFF1", active: "8DB3DB", fg: "1E2329", grip: "5A626C",
               key: "F7F8F9", keyDark: "DADDE1", popup: "C3C8CE", hint: "5A626C", ink: "1E2329"},
    "black",  {bg: "000000", btn: "1A1A1A", hit: "444444", pad: "000000", active: "0F6CBD", fg: "FFFFFF", grip: "999999",
               key: "1C1C1C", keyDark: "111111", popup: "333333", hint: "A0A0A0", ink: "FFFFFF"})

THEMES["custom"] := CustomTheme("1F3A4D", "E07A1F")      ; until the user picks (PenBar.ahk)

; Names from before 1.2.0's themes were renamed.
THEME_OLD := Map("darkblue", "blue", "darkgreen", "green")

ThemeId(id) {
    id := StrLower(id)
    if THEME_OLD.Has(id)
        id := THEME_OLD[id]
    return id = "system" || THEMES.Has(id) ? id : "system"
}

; The colours of theme id. "system" follows Windows: light when apps use the
; light theme (systemLight), dark otherwise.
ThemeColors(id, systemLight) {
    id := ThemeId(id)
    if id = "system"
        id := systemLight ? "light" : "dark"
    return THEMES[id]
}

; ---- a theme of the user's own ---------------------------------------------------
IsColor(hex) => !!(hex ~= "i)^[0-9a-f]{6}$")
ColorOr(hex, default) => IsColor(hex) ? StrUpper(hex) : default

ColorParts(hex) => (n := Integer("0x" hex), [n >> 16, (n >> 8) & 0xFF, n & 0xFF])

; a with t (0..1) of b mixed in.
MixColors(a, b, t) {
    p := ColorParts(a), q := ColorParts(b), out := ""
    loop 3
        out .= Format("{:02X}", Round(p[A_Index] + (q[A_Index] - p[A_Index]) * t))
    return out
}

; How well text of colour a reads on b, 1 to 21 (WCAG's contrast ratio).
Contrast(a, b) {
    Lum(hex) {
        l := 0
        for i, v in ColorParts(hex)
            v /= 255, l += (v <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4) * [0.2126, 0.7152, 0.0722][i]
        return l
    }
    x := Lum(a), y := Lum(b)
    return (Max(x, y) + 0.05) / (Min(x, y) + 0.05)
}

; Every colour PenBar needs, from the two the user picks: the background and
; the colour of what is on. Text is white or near black, whichever reads
; better, and the buttons move away from it when they would swallow it.
CustomTheme(back, accent) {
    fg := Contrast("FFFFFF", back) >= Contrast("1A1A1A", back) ? "FFFFFF" : "1A1A1A"
    if Contrast(fg, back) < 4.5                      ; a strong mid tone, such as pure red
        fg := "000000"
    far := fg = "FFFFFF" ? "000000" : "FFFFFF"
    Shade(t) => (c := MixColors(back, fg, t), Contrast(fg, c) >= 4.5 ? c : MixColors(back, far, t))
    loop 20                                          ; an accent the text can't be read on is toned down
        if Contrast(fg, accent) < 3
            accent := MixColors(accent, far, 0.1)
    return {bg: back, btn: Shade(0.08), hit: MixColors(back, fg, 0.3), pad: MixColors(back, far, 0.25), active: accent, fg: fg,
        grip: MixColors(back, fg, 0.65), key: Shade(0.1), keyDark: Shade(0.03), popup: Shade(0.2), hint: MixColors(back, fg, 0.75), ink: fg}
}

; "RRGGBB" -> the BGR number GDI wants.
ThemeBGR(hex) {
    rgb := Integer("0x" hex)
    return ((rgb & 0xFF) << 16) | (rgb & 0xFF00) | (rgb >> 16)
}

; ---- app icons ----------------------------------------------------------------
; px: an icon's pixels, sz x sz: px.a its alpha (a byte each), px.c its colour
; (blue, green, red bytes each, not premultiplied).

; Would the icon blend into a button of colour bgHex? True when most of it
; (by opacity) is close in colour to the button, like ChatGPT's white logo
; on the light theme or a black logo on the dark one.
IconBlends(px, sz, bgHex) {
    rgb := Integer("0x" bgHex), bR := rgb >> 16, bG := (rgb >> 8) & 0xFF, bB := rgb & 0xFF
    near := 0, total := 0
    loop sz * sz {
        i := A_Index - 1, al := NumGet(px.a, i, "uchar")
        if al < 64
            continue
        dB := NumGet(px.c, i * 3, "uchar") - bB, dG := NumGet(px.c, i * 3 + 1, "uchar") - bG, dR := NumGet(px.c, i * 3 + 2, "uchar") - bR
        total += al
        if dR * dR + dG * dG + dB * dB < 110 * 110
            near += al
    }
    return total && near > total * 0.5
}

; The icon centred on a w x h button of colour bgHex, as the bytes of a 24-bit
; top-down bitmap (rows padded to 4 bytes). An icon that would blend in gets
; an outline r pixels wide: dark on a light button, light on a dark one.
IconComposite(px, sz, bgHex, w, h, r := 1) {
    rgb := Integer("0x" bgHex), bR := rgb >> 16, bG := (rgb >> 8) & 0xFF, bB := rgb & 0xFF
    stride := (w * 3 + 3) & ~3
    out := Buffer(stride * h, 0)
    loop h {
        row := (A_Index - 1) * stride
        loop w
            NumPut("uchar", bB, "uchar", bG, "uchar", bR, out, row + (A_Index - 1) * 3)
    }
    ox := (w - sz) // 2, oy := (h - sz) // 2
    if IconBlends(px, sz, bgHex) {
        light := bR * 299 + bG * 587 + bB * 114 > 140 * 1000
        oc := light ? 0x20 : 0xF0                     ; the outline's grey
        loop sz + 2 * r {
            iy := A_Index - 1 - r, y := oy + iy
            if y < 0 || y >= h
                continue
            loop sz + 2 * r {
                ix := A_Index - 1 - r, x := ox + ix
                if x < 0 || x >= w
                    continue
                m := 0                                    ; the most opaque icon pixel within r
                loop 2 * r + 1 {
                    yy := iy + A_Index - 1 - r
                    if yy < 0 || yy >= sz
                        continue
                    loop 2 * r + 1 {
                        xx := ix + A_Index - 1 - r
                        if xx >= 0 && xx < sz && (v := NumGet(px.a, yy * sz + xx, "uchar")) > m
                            m := v
                    }
                }
                if m {
                    f := m / 255 * 0.8, p := y * stride + x * 3
                    loop 3
                        NumPut("uchar", Round(NumGet(out, p + A_Index - 1, "uchar") * (1 - f) + oc * f), out, p + A_Index - 1)
                }
            }
        }
    }
    loop sz {                                             ; the icon over it
        iy := A_Index - 1, y := oy + iy
        if y < 0 || y >= h
            continue
        loop sz {
            ix := A_Index - 1, x := ox + ix, i := iy * sz + ix
            if x < 0 || x >= w || !(al := NumGet(px.a, i, "uchar"))
                continue
            f := al / 255, p := y * stride + x * 3
            loop 3
                NumPut("uchar", Round(NumGet(out, p + A_Index - 1, "uchar") * (1 - f) + NumGet(px.c, i * 3 + A_Index - 1, "uchar") * f), out, p + A_Index - 1)
        }
    }
    return out
}
