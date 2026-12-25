; Layout.ahk - the order of the toolbar's buttons and where its controls sit.
;
; Pure decisions only, so tests\run-tests.ahk can check them.

; The toolbar's order as a list of button ids, with "-" for a gap between
; groups. saved: the order from Settings > Toolbar > Arrange ("" entries are
; ignored; empty: the standard order). items: [id, starts a new group] of the
; built-in buttons. appIds: the app buttons, in their own order. A button the
; saved order doesn't know (new in this version, or just added) goes to its
; usual place: apps after the other apps, the rest at the end.
ToolbarOrder(saved, items, appIds) {
    std := []
    for i, it in items {
        if it[2] && i > 1
            std.Push("-")
        std.Push(it[1])
    }
    std.Push("-")
    for id in appIds
        std.Push(id)
    std.Push("add")
    known := Map()
    for id in std
        known[id] := 1
    out := [], seen := Map(), lastApp := 0
    for id in saved {
        if id = "-" {
            out.Push("-")
        } else if known.Has(id) && !seen.Has(id) {
            seen[id] := 1, out.Push(id)
            if InArray(appIds, id)
                lastApp := out.Length
        }
    }
    if !seen.Count
        return TidyGaps(std)
    for id in std {
        if id = "-" || seen.Has(id)
            continue
        if InArray(appIds, id) && lastApp
            out.InsertAt(++lastApp, id)
        else
            out.Push(id)
    }
    return TidyGaps(out)
}

; No gap at either end, and never two in a row.
TidyGaps(order) {
    out := []
    for id in order
        if id != "-" || (out.Length && out[-1] != "-")
            out.Push(id)
    if out.Length && out[-1] = "-"
        out.Pop()
    return out
}

; The buttons that show, as [id, starts a new group]. shown: id -> true.
VisibleButtons(order, shown) {
    out := [], gap := false
    for id in order {
        if id = "-"
            gap := true
        else if shown.Has(id) && shown[id]
            out.Push([id, out.Length && gap]), gap := false
    }
    return out
}

; order with the app ids in it put in the order of appIds (each stays in one
; of the places apps already had), after Settings > Apps moved one.
ReorderApps(order, appIds) {
    here := []
    for id in appIds
        if InArray(order, id)
            here.Push(id)
    out := [], n := 0
    for id in order
        out.Push(InArray(appIds, id) ? here[++n] : id)
    return out
}

; list with entry i moved one place up (d = -1) or down (d = 1).
MoveEntry(list, i, d) {
    out := list.Clone(), to := i + d
    if i >= 1 && i <= out.Length && to >= 1 && to <= out.Length
        v := out[i], out[i] := out[to], out[to] := v
    return out
}

; The controls block (settings, dock, minimize, move) moved from the end of a
; laid-out bar to its start, mirrored so the move handle stays outermost.
; pos: control -> [x, y, w]; controls: the block's; vertical: along y.
; h: a button's height, m: the bar's margin, grp: the gap between groups.
ControlsFirst(pos, controls, vertical, h, m, grp) {
    lo := "", hi := 0
    for c in controls
        if pos.Has(c) {
            a := vertical ? pos[c][2] : pos[c][1], b := a + (vertical ? h : pos[c][3])
            lo := lo = "" ? a : Min(lo, a), hi := Max(hi, b)
        }
    if lo = ""
        return
    axis := vertical ? 2 : 1
    for c, q in pos
        if !InArray(controls, c)
            q[axis] += hi - lo + grp
    for c in controls
        if pos.Has(c)
            pos[c][axis] := m + hi - pos[c][axis] - (vertical ? h : pos[c][3])
}
