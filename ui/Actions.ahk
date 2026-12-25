; Actions.ahk - running the user's own keys and buttons, and the windows to
; make them: one form for both, and the grid of keyboard keys to pick from.
; What an action is: lib\Actions.ahk.

actionGui := 0, keysGui := 0, keysScreen := 1
KEY_SCREENS := [["abc", "Letters"], ["sym", "Symbols (1/2)"], ["sym2", "F keys and arrows (2/2)"]]

RunAction(a) {
    if a.kind = "web" {
        try Run(WebAddress(a.value))
        catch
            TrayTip("Couldn't open " a.value ".", "PenBar")
        return
    }
    EnsureTarget(), ForgetHist()                     ; not PenBar's own words: Undo is the app's
    if a.kind = "keys"
        Out(a.value)
    else
        OutText(a.value)
}

; ---- the keys ------------------------------------------------------------------

; The user's keys: screen -> "row_column" -> action.
LoadKeyMap() {
    all := Map()
    for kv in IniPairs(iniFile, "KeyMap")
        if RegExMatch(kv[1], "^(\w+)_(\d+_\d+)$", &m) && (a := ParseKeyEntry(kv[2])) {
            if !all.Has(m[1])
                all[m[1]] := Map()
            all[m[1]][m[2]] := a
        }
    return all
}

; Every screen's rows, the user's keys in place.
MyKbLayers() {
    layers := KbLayers(kbLayoutName)
    for layer, rows in layers.Clone() {
        screen := KeyMapScreen(layer, kbLayoutName)
        if kbKeyMap.Has(screen)
            layers[layer] := ApplyKeyMap(rows, kbKeyMap[screen])
    }
    return layers
}

; Change one key (action 0: back to the standard one).
SetMyKey(layer, row, col, action) {
    screen := KeyMapScreen(layer, kbLayoutName), at := row "_" col
    if action {
        if !kbKeyMap.Has(screen)
            kbKeyMap[screen] := Map()
        kbKeyMap[screen][at] := action
        IniWrite(KeyEntryString(action), iniFile, "KeyMap", screen "_" at)
    } else {
        if kbKeyMap.Has(screen) && kbKeyMap[screen].Has(at)
            kbKeyMap[screen].Delete(at)
        try IniDelete(iniFile, "KeyMap", screen "_" at)
    }
    ReloadKeys()
}

ResetMyKeys(layer) {
    screen := KeyMapScreen(layer, kbLayoutName)
    if kbKeyMap.Has(screen)
        for at in kbKeyMap.Delete(screen)
            try IniDelete(iniFile, "KeyMap", screen "_" at)
    ReloadKeys()
}

ReloadKeys() {
    global KB_LAYOUTS := MyKbLayers()
    RedrawKeyboard()
}

; The keyboard as a grid of buttons: tap the key to change. Rebuilt after each
; change, so it always shows the keys as they are.
ShowMyKeys() {
    global keysGui
    pos := ""
    if keysGui {
        keysGui.GetPos(&x, &y), pos := "x" x " y" y
        keysGui.Destroy()
    }
    layer := KEY_SCREENS[keysScreen][1]
    d := Gui("+AlwaysOnTop -MinimizeBox" (settingsGui ? " +Owner" settingsGui.Hwnd : ""), "My keys")
    d.SetFont("s10", "Segoe UI")
    d.MarginX := 14, d.MarginY := 12
    d.AddText("Section", "Screen:")
    names := []
    for s in KEY_SCREENS
        names.Push(s[2])
    d.AddDropDownList("x+8 yp-4 w210 Choose" keysScreen, names).OnEvent("Change", PickScreen)
    d.AddText("xs y+10 w600", "Tap the key you want to change. It can type any text (a symbol, an address, a website...), "
        . "press a shortcut or open a website.")
    unit := 43, d.AddText("xs y+8 w1 h1").GetPos(, &top)
    for r, row in KB_LAYOUTS[layer] {
        if r = 5                                     ; Ctrl, Win, space...: always the same
            break
        total := 0, x := 0
        for k in row
            total += IsObject(k) ? k[3] : 1
        for c, k in row {
            w := (IsObject(k) ? k[3] : 1) * unit * 14 / total
            b := d.AddButton("x" Round(14 + x) " y" (top + (r - 1) * 40) " w" Round(w - 3) " h37", StrReplace(IsObject(k) ? k[4] : k, "&", "&&"))
            if KeyIsFree(KbLayers(kbLayoutName)[layer][r][c])
                b.OnEvent("Click", EditKeyFn(layer, r, c))
            else
                b.Enabled := false
            x += w
        }
    }
    d.AddButton("xs y" (top + 172) " w180 h34", "Reset this screen").OnEvent("Click", (*) => AfterEvent(ResetScreen.Bind(layer)))
    d.AddButton("x496 yp w120 h34 Default", "Done").OnEvent("Click", (*) => AfterEvent(CloseMyKeys))
    d.OnEvent("Close", (*) => AfterEvent(CloseMyKeys)), d.OnEvent("Escape", (*) => AfterEvent(CloseMyKeys))
    keysGui := d
    d.Show(pos)
    PickScreen(c, *) {
        global keysScreen := c.Value
        SetTimer(ShowMyKeys, -1)                     ; not from inside this window's own event
    }
}

ResetScreen(layer) => (ResetMyKeys(layer), ShowMyKeys())

CloseMyKeys() {
    global keysGui
    CloseActionForm()
    if keysGui
        keysGui.Destroy()
    keysGui := 0
}

EditKeyFn(layer, r, c) => (*) => EditKey(layer, r, c)

EditKey(layer, r, c) {
    screen := KeyMapScreen(layer, kbLayoutName), at := r "_" c
    mine := kbKeyMap.Has(screen) && kbKeyMap[screen].Has(at) ? kbKeyMap[screen][at] : 0
    k := KbLayers(kbLayoutName)[layer][r][c]
    std := IsObject(k) ? (k[1] = "send" ? {kind: "keys", value: k[2], label: k[4]} : {kind: "text", value: k[2], label: ""}) : {kind: "text", value: k, label: ""}
    ShowActionForm({title: "Change a key", name: "Shown on the key:", action: mine ? mine : std, label: (mine ? mine : std).label,
        save: (a, label, icon) => (a.label := label, SetMyKey(layer, r, c, a), ShowMyKeys()),
        reset: mine ? () => (SetMyKey(layer, r, c, 0), ShowMyKeys()) : 0})
}

; ---- the toolbar's buttons -----------------------------------------------------------

; Add a button of your own, or change one (its place in apps).
EditButton(i := 0) {
    a := i ? ButtonAction(apps[i].target, apps[i].args) : 0
    ShowActionForm({title: i ? "Change a button" : "Add a button", name: "Name:", label: i ? apps[i].name : "",
        action: a ? a : {kind: "text", value: ""}, icon: a ? a.icon : "letters", save: (act, label, icon) => SaveButton(i, act, label, icon), reset: 0})
}

SaveButton(i, a, label, icon) {
    name := label != "" ? label : ActionName(a), target := a.kind ":" icon
    if !i
        return AddCustomApp(name, target, EncodeValue(a.value))
    apps[i].name := name, apps[i].target := target, apps[i].args := EncodeValue(a.value)
    IniWrite(AppEntryString(name, target, apps[i].args), iniFile, "Apps", apps[i].id)
    BuildBar(), AppsFill(i)
}

; ---- the form for both -----------------------------------------------------------------
; o: {title, name (what the name field is called), label, action, save(action,
; label, icon), reset() or 0, icon (only for a button), and for a shortcut on
; its own: kinds (what it may be), check(action) (its problem or ""), resetText;
; name "" leaves the name out}
ShowActionForm(o) {
    global actionGui
    CloseActionForm()
    owner := keysGui ? keysGui : settingsGui
    d := Gui("+AlwaysOnTop -MinimizeBox" (owner ? " +Owner" owner.Hwnd : ""), o.title)
    d.SetFont("s10", "Segoe UI")
    d.MarginX := 14, d.MarginY := 12
    kinds := o.HasProp("kinds") ? o.kinds : ACTION_KINDS
    d.AddText("Section w130", "What it does:")
    kind := AddChoice(d, "x+6 yp-4 w230", kinds, o.action.kind, (v) => ShowFor(v))
    lbl := d.AddText("xs y+12 w366", "")
    val := d.AddEdit("xs y+4 w366 r3", o.action.kind = "keys" ? "" : o.action.value)
    val.GetPos(, &y)
    sc := ParseShortcut(o.action.kind = "keys" ? o.action.value : ""), mods := []
    for m in [["ctrl", "Ctrl"], ["shift", "Shift"], ["alt", "Alt"], ["win", "Win"]]
        mods.Push(d.AddCheckbox((A_Index = 1 ? "xs y" (y + 4) : "x+12 yp") " Checked" sc.%m[1]%, m[2]))
    key := d.AddComboBox("x+12 yp-4 w130", SHORTCUT_KEYS)
    key.Text := sc.key
    nm := 0
    if o.name != "" {
        d.AddText("xs y" (y + 74) " w130", o.name)
        nm := d.AddEdit("x+6 yp-3 w230", o.label)
    }
    icon := 0
    if o.HasProp("icon") {
        d.AddText("xs y+12 w130", "Icon:")
        icon := {v: o.icon}
        AddChoice(d, "x+6 yp-4 w230", ACTION_ICONS, o.icon, (v) => icon.v := v)
    }
    if nm
        d.AddText("xs y+6 w366 cGray", "Leave the name empty to use what it does.")
    d.AddButton("xs y+12 w110 h34 Default", "Save").OnEvent("Click", Save)
    d.AddButton("x+8 yp w110 h34", "Cancel").OnEvent("Click", (*) => AfterEvent(CloseActionForm))
    if o.reset
        d.AddButton("x+8 yp w130 h34", o.HasProp("resetText") ? o.resetText : "Standard key").OnEvent("Click", (*) => AfterEvent(CloseActionForm, o.reset))
    d.OnEvent("Close", (*) => AfterEvent(CloseActionForm)), d.OnEvent("Escape", (*) => AfterEvent(CloseActionForm))
    actionGui := d
    ShowFor(o.action.kind)
    d.Show()

    ShowFor(k) {
        lbl.Text := k = "text" ? "Text to type (Enter starts a new line):" : k = "keys" ? "Keys, and one character or a key from the list:" : "Web address:"
        val.Visible := k != "keys", key.Visible := k = "keys"
        for c in mods
            c.Visible := k = "keys"
    }
    Save(*) {
        k := kinds[kind.Value][1]
        v := k = "keys" ? ShortcutKeys({ctrl: mods[1].Value, shift: mods[2].Value, alt: mods[3].Value, win: mods[4].Value, key: key.Text})
           : k = "web" ? Trim(val.Value, " `t`r`n") : val.Value
        a := {kind: k, value: v}
        p := ActionProblem(a)
        if p = "" && o.HasProp("check")
            p := o.check.Call(a)
        if p != "" {
            d.Opt("+OwnDialogs")
            return MsgBox(p, o.title, "Iconi")
        }
        if k = "web"
            a.value := WebAddress(v)
        label := nm ? Trim(nm.Value) : "", ic := icon ? icon.v : ""
        AfterEvent(CloseActionForm, o.save.Bind(a, label, ic))
    }
}

CloseActionForm() {
    global actionGui
    if actionGui
        actionGui.Destroy()
    actionGui := 0
}
