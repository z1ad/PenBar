; Snip.ahk - the box drawn over the screen to copy a piece of it: which
; pixels it holds, and what lifting the pen means.
;
; Pure decisions only, so tests\run-tests.ahk can check them. The screen
; itself is in ui\Snip.ahk.

; What the Screenshot button does.
SNIP_MODES := [["crop", "Draw a box, copied at once"], ["windows", "Windows' own (Print Screen)"]]

; The box between two corners, in any order, kept inside a w x h picture.
SnipBox(x1, y1, x2, y2, w, h) {
    l := Max(0, Min(x1, x2)), t := Max(0, Min(y1, y2))
    r := Min(w, Max(x1, x2)), b := Min(h, Max(y1, y2))
    return {l: l, t: t, w: Max(0, r - l), h: Max(0, b - t)}
}

; Lifted: "tap" (cancel), "box" (copy it), or "thin", a line that can't be
; meant as a picture (draw again). scale: screen DPI / 96.
SnipResult(box, scale) => Max(box.w, box.h) < 12 * scale ? "tap" : Min(box.w, box.h) < 6 * scale ? "thin" : "box"
