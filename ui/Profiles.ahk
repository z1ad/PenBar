; Profiles.ahk - applying the settings for one app when it comes to the front,
; and the windows to make them (Settings > Apps). What a profile is:
; lib\Profiles.ahk.

LoadProfiles() {
    list := []
    for kv in IniPairs(iniFile, "Profiles")
        if kv[1] ~= "i)^p\d+$" && (p := ParseProfile(kv[2])) && !ProfileFor(list, p.exe)
            list.Push(p)
    return list
}

SaveProfiles() {
    try IniDelete(iniFile, "Profiles")
    for i, p in profiles
        IniWrite(ProfileString(p), iniFile, "Profiles", "p" i)
}

; Another app came to the front (TrackActive), or the profiles changed.
; frontExe: the tests say which app it is.
AppChanged(hwnd) {
    global activeExe := !profiles.Length ? "" : frontExe != "" ? frontExe : WindowExe(hwnd)
    UseProfile(ProfileFor(profiles, activeExe))
}

UseProfile(p) {
    global activeProfile
    old := activeProfile, activeProfile := p
    if !SameToolbar(old, p)
        BuildBar()
}

; The program a window belongs to. A Store app's window belongs to a host that
; they all share; the app itself owns the window inside it.
WindowExe(hwnd) {
    exe := ""
    try {
        exe := WinGetProcessName(hwnd)
        if exe = "ApplicationFrameHost.exe"
            for c in WinGetControlsHwnd(hwnd)
                if WinGetClass(c) = "Windows.UI.Core.CoreWindow"
                    exe := WinGetProcessName(c)
    }
    return StrLower(exe)
}

; Programs with a window open now, for the list to pick from.
OpenPrograms() {
    seen := Map(), text := ""
    for h in WinGetList() {
        try {
            if WinGetTitle(h) = "" || WinGetPID(h) = ProcessExist()
                continue
            exe := WindowExe(h)
            if exe != "" && !seen.Has(exe)
                seen[exe] := 1, text .= exe "`n"
        }
    }
    text := Sort(RTrim(text, "`n"))
    return text = "" ? [] : StrSplit(text, "`n")
}

; ---- the windows ---------------------------------------------------------------

ShowProfiles(sel := 0) {
    global profilesGui, profilesList
    CloseProfiles()
    d := Gui("+AlwaysOnTop -MinimizeBox" (settingsGui ? " +Owner" settingsGui.Hwnd : ""), "Settings for one app")
    d.SetFont("s10", "Segoe UI")
    d.MarginX := 14, d.MarginY := 12
    d.AddText("w400", "While one of these apps is in front, the toolbar and pad follow its own settings.")
    profilesList := d.AddListView("w400 h220 -Multi NoSortHdr", ["App", "Settings"])
    for i, p in profiles
        profilesList.Add(i = sel ? "Select Focus Vis" : "", p.exe, ProfileHint(p))
    profilesList.ModifyCol(1, 160), profilesList.ModifyCol(2, 215)
    profilesList.OnEvent("DoubleClick", (lv, row) => row ? EditProfile(row) : 0)
    d.AddButton("w94 h34", "Add...").OnEvent("Click", (*) => EditProfile())
    d.AddButton("x+8 yp w94 h34", "Edit...").OnEvent("Click", (*) => (r := profilesList.GetNext(0)) ? EditProfile(r) : 0)
    d.AddButton("x+8 yp w94 h34", "Remove").OnEvent("Click", (*) => AfterEvent(RemoveProfile.Bind(profilesList.GetNext(0))))
    d.AddButton("x+8 yp w94 h34 Default", "Done").OnEvent("Click", (*) => AfterEvent(CloseProfiles))
    d.OnEvent("Close", (*) => AfterEvent(CloseProfiles)), d.OnEvent("Escape", (*) => AfterEvent(CloseProfiles))
    profilesGui := d
    d.Show()
}

CloseProfiles() {
    global profilesGui
    CloseProfileForm()
    if profilesGui
        profilesGui.Destroy()
    profilesGui := 0
}

RemoveProfile(i) {
    if !i
        return
    profiles.RemoveAt(i)
    SaveProfiles(), UseProfile(ProfileFor(profiles, activeExe))
    ShowProfiles(Min(i, profiles.Length))
}

EditProfile(i := 0) {
    global profileForm
    CloseProfileForm()
    p := i ? profiles[i] : {exe: "", hide: false, pad: "usual", own: false, buttons: []}
    d := Gui("+AlwaysOnTop -MinimizeBox" (profilesGui ? " +Owner" profilesGui.Hwnd : ""), i ? "Settings for " p.exe : "Add an app's settings")
    d.SetFont("s10", "Segoe UI")
    d.MarginX := 14, d.MarginY := 12
    d.AddText("Section w360", "App (pick one that is open, or type its program, like chrome.exe):")
    exe := d.AddComboBox("xs y+4 w360", OpenPrograms())
    exe.Text := p.exe
    st := {pad: p.pad}
    hide := d.AddCheckbox("xs y+14 Checked" (p.hide ? 1 : 0), "Hide the toolbar in this app")
    d.AddText("xs y+14 w236", "A tap on a text field opens the pad:")
    AddChoice(d, "x+4 yp-4 w120", PROFILE_PAD, p.pad, (v) => st.pad := v)
    own := d.AddCheckbox("xs y+14 Checked" (p.own ? 1 : 0), "Show just these buttons in this app:")
    lv := d.AddListView("xs y+6 w360 h250 Checked -Multi -Hdr", ["Button"])
    ids := []
    for it in BAR_ITEMS
        ids.Push([it[1], it[2], !InArray(barHidden, it[1])])
    for a in apps
        ids.Push([a.id, a.name, a.on])
    ids.Push(["add", "+ Add app", appAddBtn])
    for x in ids                                     ; starts as the usual toolbar
        lv.Add(ShownWith(p, x[1], x[3]) ? "Check" : "", x[2])
    lv.ModifyCol(1, 330)
    lv.Enabled := p.own
    own.OnEvent("Click", (c, *) => lv.Enabled := c.Value)
    d.AddButton("xs y+12 w110 h34 Default", "Save").OnEvent("Click", Save)
    d.AddButton("x+8 yp w110 h34", "Cancel").OnEvent("Click", (*) => AfterEvent(CloseProfileForm))
    d.OnEvent("Close", (*) => AfterEvent(CloseProfileForm)), d.OnEvent("Escape", (*) => AfterEvent(CloseProfileForm))
    profileForm := d
    d.Show()

    Save(*) {
        name := ExeName(exe.Text)
        same := ProfileFor(profiles, name)
        problem := name = "" ? "Pick an app, or type its program name." : same && (!i || same != profiles[i]) ? name " already has settings. Edit those." : ""
        if problem != "" {
            d.Opt("+OwnDialogs")
            return MsgBox(problem, "PenBar", "Iconi")
        }
        shown := [], row := 0
        if own.Value
            while row := lv.GetNext(row, "Checked")
                shown.Push(ids[row][1])
        q := {exe: name, hide: !!hide.Value, pad: st.pad, own: !!own.Value, buttons: shown}
        AfterEvent(CloseProfileForm, KeepProfile.Bind(i, q))
    }
}

; Save profile q in place i (0: a new one) and show the list again.
KeepProfile(i, q) {
    i ? profiles[i] := q : profiles.Push(q)
    SaveProfiles(), UseProfile(ProfileFor(profiles, activeExe))
    ShowProfiles(i ? i : profiles.Length)
}

CloseProfileForm() {
    global profileForm
    if profileForm
        profileForm.Destroy()
    profileForm := 0
}
