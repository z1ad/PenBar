; Actions.ahk - what the user's own keys and toolbar buttons do.
;
; An action is {kind, value}: kind "text" types the value, "keys" presses it
; as a shortcut (written the way AutoHotkey's Send wants it), "web" opens it
; in the browser. Pure decisions only, so tests\run-tests.ahk can check them.

ACTION_KINDS := [["text", "Type text"], ["keys", "Press a shortcut"], ["web", "Open a website"]]

; Icons a button of the user's own can have; "letters" shows the first two
; letters of its name.
ACTION_ICONS := [["letters", "First letters"], ["save", "Save"], ["cut", "Cut"], ["selectall", "Select all"], ["bold", "Bold"],
    ["italic", "Italic"], ["underline", "Underline"], ["find", "Find"], ["print", "Print"], ["delete", "Delete"], ["star", "Star"],
    ["globe", "Website"], ["mail", "Mail"], ["textkey", "Text"], ["keyboard", "Keyboard"], ["home", "Home"], ["folder", "Folder"],
    ["calendar", "Calendar"], ["play", "Play"], ["volume", "Volume"], ["zoomin", "Zoom in"], ["zoomout", "Zoom out"], ["lock", "Lock"]]

; ---- keeping a value in PenBar.ini --------------------------------------------
; An ini value is one line, and spaces at its ends are lost.
EncodeValue(s) {
    s := StrReplace(StrReplace(StrReplace(s, "\", "\\"), "`r", ""), "`n", "\n")
    if SubStr(s, 1, 1) = " "
        s := "\s" SubStr(s, 2)
    if SubStr(s, -1) = " "
        s := SubStr(s, 1, -1) "\s"
    return s
}
DecodeValue(s) {
    out := "", i := 1
    while i <= StrLen(s) {
        c := SubStr(s, i, 1)
        if c = "\" && i < StrLen(s) {
            n := SubStr(s, ++i, 1)
            c := n == "n" ? "`n" : n == "s" ? " " : n
        }
        out .= c, i++
    }
    return out
}

; ---- shortcuts -------------------------------------------------------------------
SHORTCUT_KEYS := ["Enter", "Tab", "Esc", "Space", "Backspace", "Delete", "Insert", "Home", "End", "PgUp", "PgDn", "Up", "Down", "Left", "Right",
    "F1", "F2", "F3", "F4", "F5", "F6", "F7", "F8", "F9", "F10", "F11", "F12", "PrintScreen",
    "Volume_Up", "Volume_Down", "Volume_Mute", "Media_Play_Pause", "Media_Next", "Media_Prev"]

; "^+{s}" for {ctrl, shift, alt, win, key}, or "" when key isn't one key.
ShortcutKeys(o) {
    key := Trim(o.key)
    if StrLen(key) = 1 {
        key := StrLower(key)
    } else {
        found := ""
        for k in SHORTCUT_KEYS
            if k = key
                found := k
        if !(key := found)
            return ""
    }
    return (o.ctrl ? "^" : "") (o.shift ? "+" : "") (o.alt ? "!" : "") (o.win ? "#" : "") "{" key "}"
}

; The other way round. Anything it can't read has key "".
ParseShortcut(s) {
    o := {ctrl: false, shift: false, alt: false, win: false, key: ""}
    if !RegExMatch(s, "^([\^+!#]*)\{(.|\w+)\}$", &m)
        return o
    o.ctrl := InStr(m[1], "^") > 0, o.shift := InStr(m[1], "+") > 0, o.alt := InStr(m[1], "!") > 0, o.win := InStr(m[1], "#") > 0
    o.key := m[2]
    return o
}

; "Ctrl+Shift+S"
ShortcutName(s) {
    o := ParseShortcut(s)
    if o.key = ""
        return s
    return (o.ctrl ? "Ctrl+" : "") (o.shift ? "Shift+" : "") (o.alt ? "Alt+" : "") (o.win ? "Win+" : "")
        . (StrLen(o.key) = 1 ? StrUpper(o.key) : StrReplace(o.key, "_", " "))
}

; The name AutoHotkey's Hotkey() wants for a shortcut that works in every app,
; or "" when it can't be one: a bare letter or Enter would be taken away from
; the keyboard, so it needs Ctrl, Alt or Win unless it is an F key.
HotkeyFor(s) {
    o := ParseShortcut(s)
    if o.key = "" || !(o.ctrl || o.alt || o.win || o.key ~= "i)^F\d+$")
        return ""
    return "$" (o.ctrl ? "^" : "") (o.shift ? "+" : "") (o.alt ? "!" : "") (o.win ? "#" : "") o.key
}

; The button at the end of a Bluetooth pen: Windows turns it into these keys.
PEN_BUTTONS := [["off", "Not used"], ["#F20", "One click"], ["#F19", "Double click"], ["#F18", "Press and hold"]]

; ---- actions -----------------------------------------------------------------------
; A website as typed: https:// added, and nothing that isn't a web address.
WebAddress(s) {
    s := Trim(s)
    if s = "" || s ~= "[\s`"]"
        return ""
    if s ~= "i)^https?://[^/]+"
        return s
    return s ~= "^[\w-]+:" && !(s ~= "^[\w.-]+:\d") ? "" : InStr(s, ".") || s ~= "i)^localhost" ? "https://" s : ""
}

; Is something wrong with the action? A sentence for the user, or "".
ActionProblem(a) {
    switch a.kind {
        case "text": return a.value = "" ? "Type the text it should write." : ""
        case "keys": return ParseShortcut(a.value).key = "" ? "Pick a key for the shortcut: one character, or one from the list." : ""
        case "web":  return WebAddress(a.value) = "" ? "Type a web address, like example.com." : ""
    }
    return "Pick what it should do."
}

; What to show for an action that has no name.
ActionName(a) {
    switch a.kind {
        case "keys": return ShortcutName(a.value)
        case "web":  return RegExReplace(RegExReplace(a.value, "i)^https?://(www\.)?"), "[/?#:].*$")
    }
    s := RegExReplace(RegExReplace(a.value, "i)^https?://(www\.)?"), "\s+", " ")
    return StrLen(s) > 12 ? SubStr(s, 1, 11) "…" : s
}

ActionHint(a) => a.kind = "text" ? "Type: " ActionName(a) : a.kind = "keys" ? "Press " ShortcutName(a.value) : "Open " ActionName(a)

; ---- keys of the user's own ----------------------------------------------------------
; PenBar.ini [KeyMap]: screen_row_column=kind|label|value. The letters have one
; set per layout (screen "abc_qwerty"), so changing layout never moves them.
KeyMapScreen(layer, layout) => layer = "abc" ? "abc_" layout : layer

ParseKeyEntry(s) {
    p := StrSplit(s, "|", , 3)
    if p.Length < 3
        return 0
    a := {kind: p[1], value: DecodeValue(p[3]), label: DecodeValue(p[2])}
    return ActionProblem(a) = "" ? a : 0
}
KeyEntryString(a) => a.kind "|" EncodeValue(StrReplace(a.label, "|", "/")) "|" EncodeValue(a.value)

; May the user change this key? Characters and the keys that send one (arrows,
; F keys...); Shift, Enter, the screen switches and so on stay.
KeyIsFree(k) => !IsObject(k) || k[1] = "char" || k[1] = "send"

; rows (lib\Keyboard.ahk) with the user's keys in place. map: "row_column" ->
; action. A single character becomes an ordinary key: Shift, hold and Undo work.
ApplyKeyMap(rows, map) {
    out := []
    for r, row in rows {
        nr := row.Clone()
        for c, k in row {
            if !map.Has(r "_" c) || !KeyIsFree(k)
                continue
            a := map[r "_" c], w := IsObject(k) ? k[3] : 1
            nr[c] := a.kind = "text" && StrLen(a.value) = 1 && a.value != "`n"
                ? ["char", StrLower(a.value), w, StrLower(a.value)]
                : ["act", a, w, a.label != "" ? a.label : ActionName(a)]
        }
        out.Push(nr)
    }
    return out
}

; ---- toolbar buttons of the user's own -------------------------------------------------
; They live among the app buttons, with the target "kind:icon" and the value
; as the arguments. The action of such an entry, or 0 for an app.
ButtonAction(target, args) => RegExMatch(target, "^(text|keys|web):(\w+)$", &m) ? {kind: m[1], icon: m[2], value: DecodeValue(args)} : 0
