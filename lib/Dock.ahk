; Dock.ahk - where the bar and pad go: docked to a screen edge or floating.
;
; Pure decisions only: the work area (wa: {l, t, r, b}, the screen minus the
; taskbar) and window rectangles are passed in, so tests\run-tests.ahk can
; check them.

DOCK_ORDER := ["right", "bottom", "left", "top"]

; Which of mons (each {l, t, r, b}) the point is on, or else the nearest one.
MonitorIndexAt(mons, x, y) {
    best := 1, bestD := -1
    for i, m in mons {
        dx := Max(m.l - x, 0, x - (m.r - 1)), dy := Max(m.t - y, 0, y - (m.b - 1))
        d := dx * dx + dy * dy
        if bestD < 0 || d < bestD
            best := i, bestD := d
    }
    return best
}

; The pad after the screen turned or changed size: want is where it was put
; ({x, y, w, h}) on a work area that was old and is now wa. A pad as wide as
; the screen stays so, and one at the bottom stays there.
RefitPad(want, old, wa) {
    x := want.x, y := want.y, w := want.w, h := want.h
    if x <= old.l && x + w >= old.r
        x := wa.l, w := wa.r - wa.l
    if y + h >= old.b
        y := wa.b - h
    return FitRect(x, y, w, h, wa)
}

; A position kept fully inside the work area.
ClampX(x, w, wa) => Max(wa.l, Min(x, wa.r - w))
ClampY(y, h, wa) => Max(wa.t, Min(y, wa.b - h))

; Where the bar (w x h) belongs for mode. Docked: against that edge, at the
; remembered dockX / dockY along it (centred when there is none). Floating:
; at barX / barY (centred, 40 below the top, when there is none). "" = none.
DockPosition(mode, w, h, wa, dockX := "", dockY := "", barX := "", barY := "") {
    if mode = "right" || mode = "left" {
        x := mode = "right" ? wa.r - w : wa.l
        y := dockY = "" ? wa.t + (wa.b - wa.t - h) // 2 : ClampY(Integer(dockY), h, wa)
    } else if mode = "top" || mode = "bottom" {
        x := dockX = "" ? wa.l + (wa.r - wa.l - w) // 2 : ClampX(Integer(dockX), w, wa)
        y := mode = "top" ? wa.t : wa.b - h
    } else {
        x := barX = "" ? wa.l + (wa.r - wa.l - w) // 2 : ClampX(Integer(barX), w, wa)
        y := barY = "" ? wa.t + 40 : ClampY(Integer(barY), h, wa)
    }
    return [x, y]
}

; Dock button: a floating bar docks to the nearest edge; a docked bar moves
; on to the next edge (right, bottom, left, top), so all four are one tap away.
NextDock(mode, x, y, w, h, wa) {
    if mode = "float" {
        cx := x + w / 2, cy := y + h / 2
        d := Map("left", cx - wa.l, "right", wa.r - cx, "top", cy - wa.t, "bottom", wa.b - cy)
        edge := "right"
        for e, v in d
            if v < d[edge]
                edge := e
        return edge
    }
    for i, e in DOCK_ORDER
        if e = mode
            return DOCK_ORDER[Mod(i, 4) + 1]
    return "right"
}

IsVerticalMode(mode, floatVertical) => mode = "right" || mode = "left" || (mode = "float" && floatVertical)

; A docked bar moved along its edge: back against the edge, inside the screen.
SnapPosition(mode, x, y, w, h, wa) {
    if mode = "right" || mode = "left"
        return [mode = "right" ? wa.r - w : wa.l, ClampY(y, h, wa)]
    if mode = "top" || mode = "bottom"
        return [ClampX(x, w, wa), mode = "top" ? wa.t : wa.b - h]
    return [ClampX(x, w, wa), ClampY(y, h, wa)]
}

; The bar was dropped with the pointer at (mx, my): the edge to dock to, or ""
; to stay as it is. Within thr of an edge counts; in a corner the current dock
; (or else the last one) wins over flipping to the other edge.
DropEdge(mx, my, wa, thr, mode, lastDock) {
    near := []
    if mx <= wa.l + thr
        near.Push("left")
    if mx >= wa.r - 1 - thr
        near.Push("right")
    if my <= wa.t + thr
        near.Push("top")
    if my >= wa.b - 1 - thr
        near.Push("bottom")
    if !near.Length
        return ""
    for e in near
        if e = mode
            return ""
    for e in near
        if e = lastDock
            return lastDock
    return near[1]
}

; How far a docked bar was dragged away from its edge (0 for a floating bar).
EdgeGap(mode, x, y, w, h, wa) {
    switch mode {
        case "right":  return wa.r - (x + w)
        case "left":   return x - wa.l
        case "top":    return y - wa.t
        case "bottom": return wa.b - (y + h)
    }
    return 0
}

; The pad (x, y, w, h) was dropped with the pointer at (mx, my): its new
; [x, y, w, h] docked to that edge, or 0. Top / bottom: the full width along
; that edge. Left / right: flush against it.
PadDropRect(mx, my, wa, thr, x, y, w, h) {
    if my >= wa.b - 1 - thr
        return [wa.l, wa.b - h, wa.r - wa.l, h]
    if my <= wa.t + thr
        return [wa.l, wa.t, wa.r - wa.l, h]
    if mx <= wa.l + thr
        return [wa.l, y, w, h]
    if mx >= wa.r - 1 - thr
        return [wa.r - w, y, w, h]
    return 0
}

; The pad put at an edge by name, its [x, y, w, h]: the full width along the
; top or bottom, flush against a side. bar: the bar's rectangle, docked at
; barMode; at the same edge the pad goes beside it, not over it.
PadEdgeRect(edge, wa, x, y, w, h, bar, barMode) {
    d := barMode = edge ? (edge = "left" || edge = "right" ? bar.r - bar.l : bar.b - bar.t) : 0
    switch edge {
        case "top":    return [wa.l, wa.t + d, wa.r - wa.l, h]
        case "bottom": return [wa.l, wa.b - d - h, wa.r - wa.l, h]
        case "left":   return [wa.l + d, ClampY(y, h, wa), w, h]
        case "right":  return [wa.r - d - w, ClampY(y, h, wa), w, h]
    }
    return [x, y, w, h]
}

; The tab a docked bar leaves behind when it tucks itself away: [x, y, w, h],
; against the same edge, in the middle of where the bar was.
TabRect(mode, bar, thick, long) {
    cx := (bar.l + bar.r) // 2, cy := (bar.t + bar.b) // 2
    switch mode {
        case "left":  return [bar.l, cy - long // 2, thick, long]
        case "right": return [bar.r - thick, cy - long // 2, thick, long]
        case "top":   return [cx - long // 2, bar.t, long, thick]
    }
    return [cx - long // 2, bar.b - thick, long, thick]
}

; A window pulled back fully onto the work area, shrunk if it is too big.
FitRect(x, y, w, h, wa) {
    nw := Min(w, wa.r - wa.l), nh := Min(h, wa.b - wa.t)
    return [ClampX(x, nw, wa), ClampY(y, nh, wa), nw, nh]
}
