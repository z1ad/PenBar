; Dock.ahk - where the bar and pad go: docked to a screen edge or floating.
;
; Pure decisions only: the work area (wa: {l, t, r, b}, the screen minus the
; taskbar) and window rectangles are passed in, so tests\run-tests.ahk can
; check them.

DOCK_ORDER := ["right", "bottom", "left", "top"]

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

; A window pulled back fully onto the work area, shrunk if it is too big.
FitRect(x, y, w, h, wa) {
    nw := Min(w, wa.r - wa.l), nh := Min(h, wa.b - wa.t)
    return [ClampX(x, nw, wa), ClampY(y, nh, wa), nw, nh]
}
