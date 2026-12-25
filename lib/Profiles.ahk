; Profiles.ahk - settings that apply in one app only (Settings > Apps > Settings
; for one app). Pure decisions, so tests\run-tests.ahk can check them.
;
; A profile is {exe, hide, pad, own, buttons}: the program it is for; is the
; toolbar hidden there; does a tap on a text field open the pad ("usual",
; "always", "never"); own: the toolbar shows just these buttons (their ids).
; PenBar.ini [Profiles]: pN=exe|hide|pad|buttons, buttons "*" for the usual ones.

PROFILE_PAD := [["usual", "As usual"], ["always", "Always"], ["never", "Never"]]

ParseProfile(s) {
    p := StrSplit(s, "|", " ")
    if p.Length < 4 || (exe := ExeName(p[1])) = ""
        return 0
    own := p[4] != "*", buttons := []
    if own
        for id in StrSplit(p[4], ",", " ")
            if id != ""
                buttons.Push(id)
    return {exe: exe, hide: p[2] = "1", pad: p[3] = "always" || p[3] = "never" ? p[3] : "usual", own: own, buttons: buttons}
}

ProfileString(p) {
    return p.exe "|" (p.hide ? 1 : 0) "|" p.pad "|" (p.own ? JoinList(p.buttons) : "*")
}

; "C:\Apps\Chrome.exe", "chrome" -> "chrome.exe"; "" when it can't be a program.
ExeName(s) {
    s := StrLower(Trim(RegExReplace(Trim(s), "^.*[\\/]"), ' "'))
    if s = "" || s ~= '[|<>:"*?=]'
        return ""
    return s ~= "\.\w+$" ? s : s ".exe"
}

ProfileFor(profiles, exe) {
    for p in profiles
        if p.exe = exe
            return p
    return 0
}

; Is a button on the toolbar with this profile (0: none)? usual: is it without one.
ShownWith(profile, id, usual) {
    if !profile || !profile.own
        return usual
    for x in profile.buttons
        if x = id
            return true
    return false
}

; The tap options (lib\TapRules.ahk) with the profile's say about the pad.
; "Always" still leaves mouse clicks to their own setting.
TapOptionsWith(o, profile) {
    if profile && profile.pad = "never"
        o.autoOpen := false
    else if profile && profile.pad = "always"
        o.autoOpen := true, o.tabletOnly := false
    return o
}

; What a profile does, for the list in Settings.
ProfileHint(p) {
    out := p.hide ? "toolbar hidden" : p.own ? "own buttons" : ""
    if p.pad != "usual"
        out .= (out = "" ? "" : ", ") (p.pad = "always" ? "pad always opens" : "pad never opens")
    return out = "" ? "as usual" : out
}

; Does going from profile a to b change the toolbar?
SameToolbar(a, b) {
    Look(p) => !p ? "0|*" : (p.hide ? 1 : 0) "|" (p.own ? JoinList(p.buttons) : "*")
    return Look(a) = Look(b)
}
