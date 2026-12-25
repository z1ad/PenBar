; Hotkeys.ahk - opening the pad with a key combination or the button at the
; end of the pen (Settings > General).

hotkeysOn := []                                      ; the names registered now

; (Re)register both. Returns false when Windows refused one: another program
; may own it.
SetHotkeys() {
    global hotkeysOn
    for name in hotkeysOn
        try Hotkey(name, "Off")
    hotkeysOn := [], ok := true
    for name in [HotkeyFor(padHotkey), penButton = "off" ? "" : "$" penButton] {      ; lib\Actions.ahk
        if name = "" || InArray(hotkeysOn, name)
            continue
        try Hotkey(name, HotkeyPad, "On"), hotkeysOn.Push(name)
        catch
            ok := false
    }
    return ok
}

HotkeyPad(*) => TogglePad()

EditPadHotkey() {
    ShowActionForm({title: "Shortcut that opens the pad", name: "", label: "", kinds: [["keys", "Press a shortcut"]],
        action: {kind: "keys", value: padHotkey}, save: (a, *) => SetPadHotkey(a.value),
        check: (a) => HotkeyFor(a.value) = "" ? "Add Ctrl, Alt or Win, or use an F key: the key alone would stop working everywhere else." : "",
        reset: padHotkey != "" ? () => SetPadHotkey("") : 0, resetText: "No shortcut"})
}

SetPadHotkey(keys) {
    global padHotkey := keys
    IniWrite(keys, iniFile, "General", "hotkey")
    if settingsHotkey
        settingsHotkey.Text := keys = "" ? "None" : ShortcutName(keys)
    if !SetHotkeys()
        TrayTip("Windows didn't accept that shortcut. Try another one.", "PenBar")
}

SetPenButton(v) {
    global penButton := v
    IniWrite(v, iniFile, "General", "penButton")
    if !SetHotkeys()
        TrayTip("Windows didn't accept the pen button.", "PenBar")
}

SetHotkeys()
