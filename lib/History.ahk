; History.ahk - what PenBar typed, so Undo and Redo work a word at a time.
;
; hist is a list of steps, oldest first: {s: the text typed, removed: text
; deleted just before it (put back on undo)}. Typed characters carry typed:
; true; the words of one recognized batch share g. Pure: no keys are sent
; here, so tests\run-tests.ahk can check it.

; Typed characters join the word they belong to, so Undo removes a whole word.
; A word ends with the space (or Enter) after it; the next letter starts a new one.
HistAddTyped(hist, str) {
    e := hist.Length ? hist[-1] : 0
    if e && e.HasProp("typed") && !(SubStr(e.s, -1) ~= "\s")
        e.s .= str
    else
        hist.Push({s: str, removed: "", typed: true})
}

; Take the last n typed characters out of their step (they were deleted).
HistTrimTyped(hist, n) {
    if n && hist.Length && hist[-1].HasProp("typed") {
        e := hist[-1], e.s := StrLen(e.s) > n ? SubStr(e.s, 1, -n) : ""
        if e.s = ""
            hist.Pop()
    }
}

; Backspace: the last character typed is gone.
HistBackspace(hist) {
    if !hist.Length
        return
    e := hist[-1]
    e.s := SubStr(e.s, 1, -1)
    if e.s = ""
        hist.Pop()
}

; Punctuation sticks to the previous word: "hello ." -> "hello. ". True when
; text is punctuation and the last step ended with the space PenBar added.
PunctAttaches(text, hist, autoSpace) =>
    autoSpace && RegExMatch(text, "^[.,!?;:]+$") && hist.Length && SubStr(hist[-1].s, -1) = " "

; The text InsertText types for a recognized word or phrase.
InsertedText(text, autoSpace) => autoSpace ? text " " : text

; One undo step per word: "hello world " -> "hello ", "world ". removed goes
; with the first word; every word gets group g.
HistWords(s, removed, g) {
    out := [], pos := 1, first := true
    while RegExMatch(s, "\S+\s*|\s+", &m, pos) {
        out.Push({s: m[0], removed: first ? removed : "", g: g})
        pos := m.Pos + m.Len, first := false
    }
    return out
}

; A suggestion replaces the whole last recognized batch: take its steps off
; hist. Returns {n: characters to delete, removed: text to put back first}.
HistPopBatch(hist) {
    g := hist[-1].HasProp("g") ? hist[-1].g : 0, n := 0
    loop {
        old := hist.Pop(), n += StrLen(old.s)
    } until !g || !hist.Length || !hist[-1].HasProp("g") || hist[-1].g != g
    return {n: n, removed: old.removed}
}

; The key PenBar sends to undo outside its own words.
FallbackUndoKeys(undoWord) => undoWord ? "^{Backspace}" : "^z"

; Redo outside PenBar's own words: Ctrl+Y, or Ctrl+Shift+Z in apps that use it.
REDO_SHIFT_Z := Map("krita.exe", 1, "photoshop.exe", 1, "illustrator.exe", 1,
                    "figma.exe", 1, "inkscape.exe", 1, "blender.exe", 1, "gimp-2.10.exe", 1)
RedoKeysFor(process) => REDO_SHIFT_Z.Has(StrLower(process)) ? "^+z" : "^y"
