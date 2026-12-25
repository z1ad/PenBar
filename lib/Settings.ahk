; Settings.ahk - keyboard layouts, which settings are shared between devices,
; and the full-screen test used to keep PenBar on top.
;
; Pure decisions only, like TapRules.ahk: no Windows calls, no globals but the
; tables below, so tests\run-tests.ahk can check them.

; ---- keyboard layouts ----------------------------------------------------------
; The three letter rows of the PenBar keyboard (below the number row). Each row
; fills the keyboard's width, however many keys it has; swipe typing reads the
; letters' positions, so it follows the layout. "custom", the user's own, is
; added when there is one.
KB_LETTER_ROWS := Map(
    "qwerty",  ["qwertyuiop", "asdfghjkl;", "zxcvbnm,./"],
    "azerty",  ["azertyuiop", "qsdfghjklm", "wxcvbn,;./"],
    "qwertz",  ["qwertzuiop", "asdfghjkl;", "yxcvbnm,./"],
    "dvorak",  ["',.pyfgcrl", "aoeuidhtns", ";qjkxbmwvz"],
    "colemak", ["qwfpgjluy;", "arstdhneio", "zxcvbkm,./"],
    "german",  ["qwertzuiopü", "asdfghjklöä", "yxcvbnmß,.-"],
    "spanish", ["qwertyuiop", "asdfghjklñ", "zxcvbnm,.-"],
    "swedish", ["qwertyuiopå", "asdfghjklöä", "zxcvbnm,.-"],
    "danish",  ["qwertyuiopå", "asdfghjklæø", "zxcvbnm,.-"],
    "norwegian", ["qwertyuiopå", "asdfghjkløæ", "zxcvbnm,.-"],
    "turkish", ["qwertyuıopğü", "asdfghjklşi", "zxcvbnmöç,."],
    "abc",     ["abcdefghij", "klmnopqrst", "uvwxyz,.-/"])
; [id, name in Settings], in the order Settings lists them
KB_LAYOUT_LIST := [["qwerty", "QWERTY (default)"], ["azerty", "AZERTY (French)"], ["qwertz", "QWERTZ (German)"],
    ["dvorak", "Dvorak"], ["colemak", "Colemak"], ["german", "German with ü ö ä ß"], ["spanish", "Spanish with ñ"],
    ["swedish", "Swedish / Finnish"], ["danish", "Danish"], ["norwegian", "Norwegian"], ["turkish", "Turkish Q"],
    ["abc", "Alphabetical"], ["custom", "My own"]]

KbLayoutId(name) => KB_LETTER_ROWS.Has(StrLower(name)) ? StrLower(name) : "qwerty"

; Row 1..3 of a layout's letters, one key per character.
KbLetterRow(layout, row) => StrSplit(KB_LETTER_ROWS[KbLayoutId(layout)][row])

; The user's own letter rows, "row1 row2 row3": {rows, problem}. problem says
; what is wrong with them ("" when they can be used): every letter from a to z
; must be there once, or some words couldn't be typed.
ParseLetterRows(text) {
    rows := []
    loop parse Trim(RegExReplace(StrLower(text), "\s+", " ")), " "
        rows.Push(A_LoopField)
    if rows.Length != 3 || rows[1] = ""
        return {rows: rows, problem: "Fill in all three rows, without spaces."}
    seen := Map(), twice := "", missing := ""
    for row in rows {
        if StrLen(row) < 4 || StrLen(row) > 13
            return {rows: rows, problem: "Each row needs 4 to 13 keys. Row " A_Index " has " StrLen(row) "."}
        loop parse row
            twice .= seen.Has(A_LoopField) && !InStr(twice, A_LoopField) ? A_LoopField " " : "", seen[A_LoopField] := 1
    }
    loop 26
        missing .= seen.Has(c := Chr(96 + A_Index)) ? "" : c " "
    return {rows: rows, problem: missing != "" ? "These letters are missing: " missing : twice != "" ? "These keys are there twice: " twice : ""}
}

; ---- shared settings -------------------------------------------------------------
; Sections of PenBar.ini that hold settings. Export, import and "Reset to
; defaults" cover these, except the keys below: where the bar and pad sit and
; how big the pad is belong to one screen, not to every device.
SETTINGS_SECTIONS := ["Bar", "Pad", "Keyboard", "KeyMap", "Apps", "Profiles", "Undo", "Dictation", "General"]
DEVICE_KEYS := ["Bar|x", "Bar|y", "Bar|monitor", "Bar|dockX", "Bar|dockY", "Pad|x", "Pad|y", "Pad|w", "Pad|h", "Pad|square",
    "General|lastUpdateCheck", "General|openSettings"]

IsSharedSetting(section, key) {
    known := false
    for s in SETTINGS_SECTIONS
        if s = section
            known := true
    if !known || !(key ~= "^\w+$")
        return false
    for k in DEVICE_KEYS
        if k = section "|" key
            return false
    return true
}

; The key=value lines of one IniRead(file, section), as [key, value] pairs.
ParseIniSection(text) {
    out := []
    loop parse text, "`n", "`r" {
        p := InStr(A_LoopField, "=")
        if p > 1
            out.Push([Trim(SubStr(A_LoopField, 1, p - 1)), SubStr(A_LoopField, p + 1)])
    }
    return out
}

; A number from the ini, or the default when it isn't one (a hand-edited or
; imported file must never stop PenBar from starting).
IntOr(value, default) => IsInteger(Trim(value)) ? Integer(Trim(value)) : default

; ---- staying on top --------------------------------------------------------------
; Is the window with rectangle win ({l, t, r, b}) a full-screen app on the
; monitor mon? It covers the whole monitor, taskbar included, and is not just a
; maximized window (with an auto-hidden taskbar those cover the monitor too).
; desktop: the window is the desktop itself (Show Desktop), never full screen.
IsFullscreenWindow(win, mon, maximized, hasCaption, desktop := false) {
    if desktop
        return false
    if win.l > mon.l || win.t > mon.t || win.r < mon.r || win.b < mon.b
        return false
    return !(maximized && hasCaption)
}

; ---- app buttons -----------------------------------------------------------------
; Apps the toolbar can open. All off until ticked in Settings > Apps. Each is
; found on this PC by its Start menu name (names, exact) or app ID (ids, part
; of it), then by a file (alts, environment variables allowed), a command-line
; tool opened in Terminal (cli), or a link (uri).
APP_PRESETS := [
    {id: "claude",      name: "Claude",         names: ["Claude"],                ids: ["Claude_"],                     alts: ["%LOCALAPPDATA%\AnthropicClaude\claude.exe"]},
    {id: "chatgpt",     name: "ChatGPT",        names: ["ChatGPT", "Codex", "OpenAI Codex"], ids: ["OpenAI.ChatGPT", "OpenAI.Codex"]},
    {id: "antigravity", name: "Antigravity",    names: ["Antigravity"],           ids: ["Antigravity"],                 alts: ["%LOCALAPPDATA%\Programs\antigravity\Antigravity.exe"]},
    {id: "paint",       name: "Paint",          names: ["Paint"],                 ids: ["Microsoft.Paint_"],            alts: ["%WINDIR%\System32\mspaint.exe"]},
    {id: "whiteboard",  name: "Whiteboard",     names: ["Microsoft Whiteboard", "Whiteboard"], ids: ["Microsoft.Whiteboard_"]},
    {id: "onenote",     name: "OneNote",        names: ["OneNote"],               ids: ["ONENOTE.EXE"]},
    {id: "stickynotes", name: "Sticky Notes",   names: ["Sticky Notes", "Sticky Notes (new)"], ids: ["MicrosoftStickyNotes", "OneNote.MemoryPreview"]},
    {id: "notepad",     name: "Notepad",        names: ["Notepad"],               ids: ["Microsoft.WindowsNotepad_"],   alts: ["%WINDIR%\System32\notepad.exe"]},
    {id: "calc",        name: "Calculator",     names: ["Calculator"],            ids: ["Microsoft.WindowsCalculator_"], alts: ["%WINDIR%\System32\calc.exe"]},
    {id: "snip",        name: "Snipping Tool",  names: ["Snipping Tool"],         ids: ["Microsoft.ScreenSketch_"],     alts: ["%WINDIR%\System32\SnippingTool.exe"]},
    {id: "explorer",    name: "File Explorer",  names: ["File Explorer"],         ids: ["Microsoft.Windows.Explorer"],  alts: ["%WINDIR%\explorer.exe"]},
    {id: "terminal",    name: "Terminal",       names: ["Terminal", "Windows Terminal"], ids: ["Microsoft.WindowsTerminal_"]},
    {id: "edge",        name: "Edge",           names: ["Microsoft Edge"],        ids: ["MSEdge"]},
    {id: "chrome",      name: "Chrome",         names: ["Google Chrome"]},
    {id: "settings",    name: "Settings",       names: ["Settings"],              ids: ["windows.immersivecontrolpanel"], uri: "ms-settings:"},
    {id: "taskmgr",     name: "Task Manager",   names: ["Task Manager"],          alts: ["%WINDIR%\System32\Taskmgr.exe"]}]

; Presets that were renamed or merged: old id -> new id. (OpenAI's Codex app
; is now ChatGPT.)
APP_RENAMED := Map("codex", "chatgpt")

; A saved list of app ids with renamed ones replaced (each kept once).
RenameAppIds(ids) {
    out := []
    for id in ids {
        id := APP_RENAMED.Has(id) ? APP_RENAMED[id] : id
        dup := false
        for x in out
            dup := dup || x = id
        if !dup
            out.Push(id)
    }
    return out
}

PresetById(id) {
    for p in APP_PRESETS
        if p.id = id
            return p
    return 0
}

; A preset's list property (names, ids or alts), empty when it has none.
PresetList(p, prop) => p.HasProp(prop) ? p.%prop% : []

; The installed app (from list: {name, path}) a preset means: an exact name
; first, in the preset's order, then part of an app ID. 0 if none.
MatchInstalledApp(list, names, ids := []) {
    for n in names
        for a in list
            if a.name = n
                return a
    for id in ids
        for a in list
            if InStr(a.path, id)
                return a
    return 0
}

; A user's own app in PenBar.ini: "name|target|arguments".
ParseAppEntry(s) {
    parts := StrSplit(s, "|", , 3)
    name := Trim(parts[1]), target := parts.Length > 1 ? Trim(parts[2]) : ""
    if name = "" || target = ""
        return 0
    return {name: name, target: target, args: parts.Length > 2 ? Trim(parts[3]) : ""}
}
AppEntryString(name, target, args := "") => StrReplace(name, "|", "/") "|" target "|" args

; The order apps are listed and shown in: the saved order (ids that still
; exist, once each), then presets new in this version, then the user's own apps.
AppOrder(order, presetIds, customIds) {
    out := [], seen := Map()
    seen.CaseSense := false
    known := Map()
    known.CaseSense := false
    for id in presetIds
        known[id] := 1
    for id in customIds
        known[id] := 1
    for list in [order, presetIds, customIds]
        for id in list
            if id != "" && known.Has(id) && !seen.Has(id)
                seen[id] := 1, out.Push(id)
    return out
}
