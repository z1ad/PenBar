; PenBar unit tests. Run from the repo folder:
;   AutoHotkey64.exe /ErrorStdOut tests\run-tests.ahk
; Prints one line per failure and a summary; exit code 0 = all passed.
; Covers PenBar's decisions, kept in lib\ so they can be checked without
; windows: when a tap opens, keeps or hides the pad (TapRules), settings and
; app buttons (Settings), word suggestions and swipe typing (Words), word-by-
; word undo (History), docking (Dock), the keyboard (Keyboard), and lists,
; pad sizes and the update check (Util). tests\e2e.ahk runs the app itself.

#Requires AutoHotkey v2.0
#NoTrayIcon
#Include ..\lib\TapRules.ahk
#Include ..\lib\Settings.ahk
#Include ..\lib\Util.ahk
#Include ..\lib\Words.ahk
#Include ..\lib\History.ahk
#Include ..\lib\Dock.ahk
#Include ..\lib\Keyboard.ahk
#Include ..\lib\Theme.ahk
#Include ..\lib\Layout.ahk
#Include ..\lib\Actions.ahk
#Include ..\lib\Profiles.ahk
#Include ..\lib\Snip.ahk

passed := 0, failed := 0, out := ""
; a script error must fail the run, not hang it on an error dialog
OnError((e, *) => (FileAppend("ERROR " e.Message " (" e.What ", line " e.Line ")`n", "*"), ExitApp(2)))

Check(name, got, want) {
    global passed, failed, out
    if got == want
        passed++
    else
        failed++, out .= "FAIL  " name "`n      got:  " Show(got) "`n      want: " Show(want) "`n"
}
Show(v) => IsObject(v) ? "(object)" : v = "" ? '""' : v

; options / state helpers: defaults are PenBar's own defaults
Opts(over := {}) {
    o := {autoOpen: 1, openOnClick: 0, tabletOnly: 0, tablet: 0}
    for k, v in over.OwnProps()
        o.%k% := v
    return o
}
State(padVisible, fieldSeen := false, dismissed := false) => {padVisible: padVisible, fieldSeen: fieldSeen, dismissed: dismissed}

; ---- opening the pad -----------------------------------------------------------
; The regression: a pen tap on a text field never opened the pad while the
; keyboard was attached, though leaving the field still closed it.
for kind in ["pen", "touch"] {
    Check(kind " tap on a field opens the pad (laptop posture)",
        TapAction("tap", kind, true, State(false), Opts({tablet: 0})), "open")
    Check(kind " tap on a field opens the pad (tablet posture)",
        TapAction("tap", kind, true, State(false), Opts({tablet: 1})), "open")
    Check(kind " tap needs the focus check when the pad is closed",
        NeedsFocusCheck("tap", kind, false, Opts()), true)
}
Check("tablet-only setting: no opening with the keyboard attached",
    TapAction("tap", "pen", true, State(false), Opts({tabletOnly: 1, tablet: 0})), "none")
Check("tablet-only setting: opens in tablet posture",
    TapAction("tap", "pen", true, State(false), Opts({tabletOnly: 1, tablet: 1})), "open")
Check("auto-open off: a tap never opens it",
    TapAction("tap", "pen", true, State(false), Opts({autoOpen: 0})), "none")
Check("auto-open off and pad closed: no focus check needed",
    NeedsFocusCheck("tap", "pen", false, Opts({autoOpen: 0})), false)
Check("mouse click does not open by default",
    TapAction("tap", "mouse", true, State(false), Opts()), "none")
Check("mouse click opens with 'mouse clicks open it too'",
    TapAction("tap", "mouse", true, State(false), Opts({openOnClick: 1})), "open")
Check("closed by hand in this field: a tap there doesn't reopen it",
    TapAction("tap", "pen", true, State(false, false, true), Opts()), "none")
Check("tap off a field with the pad closed: nothing",
    TapAction("tap", "pen", false, State(false), Opts()), "none")

; ---- keeping / hiding ----------------------------------------------------------------
Check("tap on a field with the pad open: keep it, serving this field",
    TapAction("tap", "pen", true, State(true), Opts()), "serve")
Check("tap off the field the pad was serving: hide",
    TapAction("tap", "pen", false, State(true, true), Opts()), "hide")
Check("mouse click off the field also hides",
    TapAction("tap", "mouse", false, State(true, true), Opts()), "hide")
Check("pad opened from the bar (no field yet): a tap elsewhere keeps it",
    TapAction("tap", "pen", false, State(true, false), Opts()), "none")
Check("pad open: always worth the focus check, even with auto-open off",
    NeedsFocusCheck("tap", "mouse", true, Opts({autoOpen: 0})), true)

; Open and close must be symmetric: whatever posture / pointer can close the
; pad by leaving a field must be able to open it by tapping one (default options).
for kind in ["pen", "touch"]
    for tablet in [0, 1] {
        o := Opts({tablet: tablet})
        closes := TapAction("tap", kind, false, State(true, true), o) = "hide"
        opens := TapAction("tap", kind, true, State(false), o) = "open"
        Check("symmetric open/close: " kind ", tablet=" tablet, opens, closes)
    }

; ---- gestures --------------------------------------------------------------------
Check("small movement is a tap", TapGesture(5, -4, 1), "tap")
Check("tap threshold scales with DPI", TapGesture(15, 0, 1.5), "tap")
Check("a quick straight pen stroke is just a drag (no pen swipes)", TapGesture(120, 10, 1), "drag")
Check("pen, finger, palm write", MayWrite("pen", false, false) MayWrite("touch", false, false) MayWrite("touch", false, true), "110")
Check("with pen only", MayWrite("pen", true, false) MayWrite("touch", true, false) MayWrite("touch", true, true), "100")
Check("a drag on a text field does nothing", TapAction("drag", "pen", true, State(false), Opts()), "none")
Check("a drag never asks UI Automation", NeedsFocusCheck("drag", "pen", true, Opts()), false)
Check("a drag never hides the pad", TapAction("drag", "pen", false, State(true, true), Opts()), "none")

; ---- pointer kind ----------------------------------------------------------------
Check("marked pen stays pen", TapKind("pen", 1000, 0, 0, false), "pen")
Check("unmarked click right after pen input is pen", TapKind("mouse", 5000, 4800, 0, false), "pen")
Check("unmarked click right after touch input is touch", TapKind("mouse", 5000, 0, 4900, false), "touch")
Check("hidden cursor means touch", TapKind("mouse", 5000, 0, 0, true), "touch")
Check("old pen input doesn't count", TapKind("mouse", 5000, 3000, 0, false), "mouse")
Check("a real mouse click is mouse", TapKind("mouse", 5000, 0, 0, false), "mouse")

; ---- keyboard layouts (lib\Settings.ahk) ---------------------------------------------
for l in KB_LAYOUT_LIST {
    letters := ""
    loop 3 {
        row := KbLetterRow(l[1], A_Index)
        Check(l[1] " row " A_Index " has 4 to 13 keys", row.Length >= 4 && row.Length <= 13, true)
        for ch in row
            if ch ~= "^[a-z]$"
                letters .= ch
    }
    sorted := ""
    for ch in StrSplit(Sort(RegExReplace(letters, "(.)", "$1`n"), "U"), "`n")
        sorted .= ch
    Check(l[1] " has every letter once", sorted, "abcdefghijklmnopqrstuvwxyz")
}
Check("default layout is QWERTY", KbLetterRow("qwerty", 1)[1] KbLetterRow("qwerty", 3)[1], "qz")
Check("unknown layout falls back to QWERTY", KbLayoutId("nonsense"), "qwerty")
Check("layout names ignore case", KbLayoutId("AZERTY"), "azerty")

; ---- shared settings ------------------------------------------------------------------
Check("a preference is shared", IsSharedSetting("Keyboard", "layout"), true)
Check("bar position stays on the device", IsSharedSetting("Bar", "x"), false)
Check("pad size stays on the device", IsSharedSetting("Pad", "w"), false)
Check("update check time stays on the device", IsSharedSetting("General", "lastUpdateCheck"), false)
Check("unknown section is ignored", IsSharedSetting("Evil", "x"), false)
Check("odd key names are ignored", IsSharedSetting("Bar", "a b"), false)
pairs := ParseIniSection("layout=dvorak`r`nkeyHints=0`nnot a pair`n=x")
Check("ini section parses two pairs", pairs.Length, 2)
Check("ini pair key and value", pairs[1][1] "|" pairs[1][2], "layout|dvorak")
Check("number from ini", IntOr(" 500 ", 1), 500)
Check("bad number falls back", IntOr("abc", 1), 1)
Check("empty number falls back", IntOr("", 7), 7)

; ---- full-screen apps ---------------------------------------------------------------
mon := {l: 0, t: 0, r: 1920, b: 1080}
Check("borderless full-screen window", IsFullscreenWindow({l: 0, t: 0, r: 1920, b: 1080}, mon, false, false), true)
Check("maximized window with a hidden taskbar is not full screen",
    IsFullscreenWindow({l: -8, t: -8, r: 1928, b: 1088}, mon, true, true), false)
Check("maximized window above the taskbar", IsFullscreenWindow({l: -8, t: -8, r: 1928, b: 1040}, mon, true, true), false)
Check("small window", IsFullscreenWindow({l: 100, t: 100, r: 800, b: 600}, mon, false, true), false)
Check("the desktop (Show Desktop) is never full screen", IsFullscreenWindow({l: 0, t: 0, r: 1920, b: 1080}, mon, false, false, true), false)
Check("full screen on the other monitor", IsFullscreenWindow({l: 0, t: 0, r: 1920, b: 1080}, {l: 1920, t: 0, r: 3840, b: 1080}, false, false), false)

; ---- app buttons --------------------------------------------------------------------
ids := Map()
for p in APP_PRESETS
    ids[p.id] := (ids.Has(p.id) ? ids[p.id] : 0) + 1
dupes := ""
for id, n in ids
    if n > 1
        dupes .= id " "
Check("app presets have unique ids", dupes, "")
Check("Claude, ChatGPT, Antigravity and Paint are presets", !!(PresetById("claude") && PresetById("chatgpt") && PresetById("antigravity") && PresetById("paint")), true)
Check("Codex is no longer a preset", PresetById("codex"), 0)
inst := [{name: "Paint 3D", path: "Microsoft.MSPaint_8wekyb3d8bbwe!Microsoft.MSPaint"},
         {name: "Paint", path: "Microsoft.Paint_8wekyb3d8bbwe!App"},
         {name: "ChatGPT", path: "OpenAI.Codex_2p2nqsd0c76g0!App"},
         {name: "Antigravity", path: "electron.app.Antigravity"},
         {name: "Claude", path: "Claude_pzs8sxrjxfjjc!Claude"}]
chatgpt := PresetById("chatgpt"), agy := PresetById("antigravity")
Check("Paint means Paint, not Paint 3D", MatchInstalledApp(inst, ["Paint"]).path, "Microsoft.Paint_8wekyb3d8bbwe!App")
Check("ChatGPT (the old Codex app) found", MatchInstalledApp(inst, chatgpt.names, chatgpt.ids).path, "OpenAI.Codex_2p2nqsd0c76g0!App")
Check("ChatGPT found by its app ID too", MatchInstalledApp([{name: "Codex", path: "OpenAI.Codex_x!App"}], ["nothing"], chatgpt.ids).name, "Codex")
Check("Antigravity found", MatchInstalledApp(inst, agy.names, agy.ids).path, "electron.app.Antigravity")
Check("a saved Codex button becomes ChatGPT", JoinList(RenameAppIds(["paint", "codex", "claude"])), "paint,chatgpt,claude")
Check("and only once when both were on", JoinList(RenameAppIds(["chatgpt", "codex"])), "chatgpt")
Check("names match ignoring case", MatchInstalledApp(inst, ["claude"]).path, "Claude_pzs8sxrjxfjjc!Claude")
Check("missing app", MatchInstalledApp(inst, ["Krita"], ["krita"]), 0)
Check("preset without ids", PresetList(PresetById("chrome"), "ids").Length, 0)
e := ParseAppEntry("Krita|C:\Program Files\Krita\krita.exe|--nosplash")
Check("app entry parses", e.name "/" e.target "/" e.args, "Krita/C:\Program Files\Krita\krita.exe/--nosplash")
Check("app entry without arguments", ParseAppEntry("Notes|shell:AppsFolder\x!App").args, "")
Check("app entry without a target is ignored", ParseAppEntry("Broken|"), 0)
Check("app entry round trip", ParseAppEntry(AppEntryString("A|B", "x.exe")).name, "A/B")
o := AppOrder(["paint", "gone", "custom2", "paint", "claude"], ["claude", "paint", "codex"], ["custom1", "custom2"])
s := ""
for id in o
    s .= id ","
Check("app order: saved, then new presets, then own apps", s, "paint,custom2,claude,codex,custom1,")
Check("apps are a shared setting", IsSharedSetting("Apps", "enabled"), true)
Check("where apps live stays on the device", IsSharedSetting("AppCache", "claude"), false)

; ---- themes --------------------------------------------------------------------
bad := ""
for t in THEME_LIST {
    if t[1] = "system"
        continue
    c := THEMES[t[1]]
    for k in ["bg", "btn", "hit", "pad", "active", "fg", "grip", "key", "keyDark", "popup", "hint", "ink"]
        if !c.HasProp(k) || !(c.%k% ~= "^[0-9A-F]{6}$")
            bad .= t[1] "." k " "
}
Check("every theme has every colour", bad, "")
Check("every listed theme exists", THEME_LIST.Length, THEMES.Count + 1)
Check("Match Windows is first (the default)", THEME_LIST[1][1], "system")
Check("Match Windows: light when Windows is light", ThemeColors("system", true).bg, THEMES["light"].bg)
Check("Match Windows: dark when Windows is dark", ThemeColors("system", false).bg, THEMES["dark"].bg)
Check("a chosen theme ignores Windows", ThemeColors("blue", true).bg, THEMES["blue"].bg)
Check("old names still load: darkblue", ThemeId("DarkBlue"), "blue")
Check("old names still load: darkgreen", ThemeId("darkgreen"), "green")
names := ""
for t in THEME_LIST
    names .= t[2] ","
Check("theme names", names, "Match Windows (default),Dark,Light,Blue,Green,Purple,Pink,Orange,Yellow,Silver,Black,My own colours,")
bad := ""
for id, c in THEMES {                          ; icons and text stand out on every theme
    if Abs(Lum(c.fg) - Lum(c.btn)) < 90 || Abs(Lum(c.fg) - Lum(c.key)) < 90 || Abs(Lum(c.ink) - Lum(c.pad)) < 90
        bad .= id " "
}
Check("every theme: text, icons and ink stand out", bad, "")

Ok(name, cond) => Check(name, !!cond, true)
Lum(hex) => (v := Integer("0x" hex), ((v >> 16) * 299 + ((v >> 8) & 0xFF) * 587 + (v & 0xFF) * 114) / 1000)

; ---- app icons: an outline when they would blend in --------------------------
; a 10x10 disc of colour rgb (radius 3, centre 5,5), with a soft edge
Disc(rgb) {
    px := {a: Buffer(100, 0), c: Buffer(300, 0)}
    loop 10 {
        y := A_Index - 1
        loop 10 {
            x := A_Index - 1, d := Sqrt((x - 5) ** 2 + (y - 5) ** 2)
            if d <= 3.5 {
                NumPut("uchar", d > 3 ? 128 : 255, px.a, y * 10 + x)
                NumPut("uchar", rgb & 0xFF, "uchar", (rgb >> 8) & 0xFF, "uchar", rgb >> 16, px.c, (y * 10 + x) * 3)
            }
        }
    }
    return px
}
Px(buf, w, x, y) => Format("{:02X}{:02X}{:02X}", NumGet(buf, y * ((w * 3 + 3) & ~3) + x * 3 + 2, "uchar"),
    NumGet(buf, y * ((w * 3 + 3) & ~3) + x * 3 + 1, "uchar"), NumGet(buf, y * ((w * 3 + 3) & ~3) + x * 3, "uchar"))
white := Disc(0xFFFFFF), black := Disc(0x000000), purple := Disc(0x7719AA)
Ok("a white logo blends into the light theme", IconBlends(white, 10, "FAFAFA"))
Ok("but not into the dark one", !IconBlends(white, 10, "3C3C3C"))
Ok("a black logo blends into the dark theme", IconBlends(black, 10, "3C3C3C"))
Ok("a coloured icon blends into neither", !IconBlends(purple, 10, "3C3C3C") && !IconBlends(purple, 10, "FAFAFA"))
Ok("an empty icon: nothing to outline", !IconBlends({a: Buffer(100, 0), c: Buffer(300, 0)}, 10, "FAFAFA"))
img := IconComposite(white, 10, "FAFAFA", 14, 14)       ; icon at 2,2; disc centre at 7,7
Check("white on light: the icon is drawn", Px(img, 14, 7, 7), "FFFFFF")
Ok("with a dark outline just outside it", Integer("0x" SubStr(Px(img, 14, 7, 11), 1, 2)) < 0x80)
Check("and the button's colour further out", Px(img, 14, 0, 0), "FAFAFA")
img := IconComposite(black, 10, "3C3C3C", 14, 14)
Ok("black on dark: a light outline", Integer("0x" SubStr(Px(img, 14, 7, 11), 1, 2)) > 0xA0)
img := IconComposite(white, 10, "3C3C3C", 14, 14)
Check("white on dark: no outline", Px(img, 14, 7, 11) Px(img, 14, 7, 7), "3C3C3CFFFFFF")
img := IconComposite(purple, 10, "FAFAFA", 15, 14)       ; an odd width: rows padded to 4 bytes
Check("rows are padded: the last pixel of a row", Px(img, 15, 14, 13), "FAFAFA")
Check("the soft edge is half-blended", Px(img, 15, 10, 8) != "7719AA" && Px(img, 15, 10, 8) != "FAFAFA", true)
Check("an unknown theme falls back to Match Windows", ThemeId("tartan"), "system")
Check("light theme: dark ink and text", THEMES["light"].ink THEMES["light"].fg, "1A1A1A1A1A1A")
Check("RGB to GDI's BGR", Format("{:06X}", ThemeBGR("0F6CBD")), "BD6C0F")

st(layer := "abc", shift := 0, caps := 0, fn := 0, clear := 0) => {layer: layer, shift: shift, caps: caps, fn: fn, clear: clear, turkish: false}
J(arr) {                                           ; a list as "a,b,c" (for comparing)
    s := ""
    for v in arr
        s .= (A_Index > 1 ? "," : "") (IsObject(v) ? "[" J(v) "]" : v)
    return s
}

; ---- lists (lib\Util.ahk) -----------------------------------------------------------
Check("InArray finds a value", InArray(["a", "b"], "b"), true)
Check("InArray is case-sensitive", InArray(["a"], "A"), false)
Check("IndexOf finds a value", IndexOf(["small", "normal", "large"], "large"), 3)
Check("IndexOf of a missing value is the first choice", IndexOf(["a"], "z"), 1)
Check("ListSet adds once", J(ListSet(["mic", "undo"], "mic", true)), "undo,mic")
Check("ListSet removes and drops empties", J(ListSet(["", "mic", "undo"], "mic", false)), "undo")
Check("JoinList", JoinList(["a", "b", "c"]), "a,b,c")
Check("JoinList of nothing", JoinList([]), "")
names := []
for a in SortedByName([{name: "paint"}, {name: "Claude"}, {name: "notepad"}])
    names.Push(a.name)
Check("apps sorted by name, ignoring case", J(names), "Claude,notepad,paint")
Check("sorting nothing", SortedByName([]).Length, 0)

; ---- pad sizes -------------------------------------------------------------------------
Check("smallest combined pad at 96 dpi", J(PadMinSize("both", 48, 340, 40, 96)), "342," (48 + 60 + Min(Round(340 * 0.36), 230) + 2))
Check("top row: 3 buttons, Clear and Close fit", PadRowMinW(3, 40), 4 + 3 * 43 + 6 + 40 + 3 + 43 + 4)
Check("smallest keyboard pad", PadMinSize("keys", 48, 340, 40, 96)[2], 48 + 170 + 2)
Check("smallest writing pad: top row, some ink, the bottom button row", PadMinSize("write", 48, 340, 40, 96)[2], 48 + 60 + 48 + 2)
Check("the writing pad goes lower than the keyboard pad", PadMinSize("write", 48, 340, 40, 96)[2] < PadMinSize("keys", 48, 340, 40, 96)[2], true)
Check("pad sizes scale with DPI", PadMinSize("keys", 72, 340, 40, 144)[1], Round(340 * 1.5) + 2)
Check("keyboard height follows the pad's width", PadKbHeight(500, 1000, false, 96), Round(500 * 0.36))
Check("keyboard height is capped", PadKbHeight(2000, 1000, false, 96), 230)
Check("writing area keeps its minimum", PadKbHeight(500, 200, false, 96), 140)
Check("keyboard is never squashed flat", PadKbHeight(500, 100, false, 96), 90)
Check("square keys: taller keyboard", PadKbHeight(1400, 2000, true, 96), SquareKbHeight(1400, 96))
gap := KbGap(96), keyW := (1400 - gap) / 14 - gap
Check("square keys are as tall as wide", SquareKbHeight(1400, 96), Round(5 * keyW + 6 * gap))
Check("key gap scales with DPI", KbGap(192), 8)
Check("key gap is at least 3", KbGap(48), 3)

; ---- update check ----------------------------------------------------------------------
r := ReleaseCheck(200, '{"tag_name": "v1.2.0", "name": "x"}', "1.1.0")
Check("newer release found", r.newer, "1.2.0")
Check("newer release message", r.msg, "PenBar 1.2.0 is available (you have 1.1.0).")
Check("same version: up to date", ReleaseCheck(200, '{"tag_name":"1.1.0"}', "1.1.0").newer, "")
Check("older release is not an update", ReleaseCheck(200, '{"tag_name":"v1.0.9"}', "1.1.0").newer, "")
Check("10 is newer than 9", ReleaseCheck(200, '{"tag_name":"v1.10.0"}', "1.9.0").newer, "1.10.0")
Check("HTTP error", ReleaseCheck(404, "", "1.1.0").msg, "Couldn't read the latest release (HTTP 404).")
Check("unreadable answer", ReleaseCheck(200, "<html>", "1.1.0").newer, "")

; ---- word suggestions (lib\Words.ahk) ---------------------------------------------------
words := ParseWordList("the`r`nThe`nhello`n  help `n`nhelp`nhelmet`nhe`ndont`ni`nmonday`n")
Check("word list: lower case, each once, in order", J(words), "the,hello,help,helmet,he,dont,i,monday")
Check("completions: most common first", J(Completions(words, "hel", 3)), "hello,help,helmet")
Check("completions stop at n", Completions(words, "hel", 2).Length, 2)
Check("completions are longer than what was typed", J(Completions(words, "he", 9)), "hello,help,helmet")
Check("completions keep a capital", J(Completions(words, "Hel", 1)), "Hello")
Check("completion puts the apostrophe back", J(Completions(words, "do", 3)), "don't")
Check("typing an apostrophe still completes", J(Completions(words, "don'", 3)), "don't")
Check("nothing typed: no completions", Completions(words, "", 3).Length, 0)
Check("no word matches", Completions(words, "xyz", 3).Length, 0)
; other languages
fr := ["été", "école", "c'est", "élève", "Été"], frk := []
for w in fr
    frk.Push(WordKey(w))
Check("word keys", J(frk) " " WordKey("Straße") WordKey("ŁÓDŹ"), "ete,ecole,cest,eleve,ete strasselodz")
Check("accents may be left out", J(Completions(fr, "ec", 3, frk, "fr")) " " J(Completions(fr, "ete", 1, frk, "fr")), "école été")
Check("or typed", J(Completions(fr, "él", 3, frk, "fr")) " " J(Completions(fr, "èl", 3, frk, "fr")), "élève ")
Check("a capital with an accent", J(Completions(fr, "Éc", 3, frk, "fr")), "École")
Check("apostrophes put in", J(Completions(fr, "ces", 3, frk, "fr")), "c'est")
Check("English spellings stay English", DisplayWord("id", false, "sv") DisplayWord("ilk", true, "tr"), "idİlk")
Check("the language of Windows", LanguageFor("auto", 0x80C) LanguageFor("auto", 0x814) LanguageFor("auto", 0x411) LanguageFor("de", 0x409) LanguageFor("xx", 0x416), "frnbendept")
; words of the user's own
cnt := Map()
Check("learned the third time", CountWord(cnt, "Zoltar") CountWord(cnt, "Zoltar") "|" CountWord(cnt, "Zoltar"), "|Zoltar")
Check("seen without a capital: that's how it is written", CountWord(cnt, "Floof") CountWord(cnt, "floof") CountWord(cnt, "Floof"), "floof")
Check("not short ones", CountWord(cnt, "zq") CountWord(cnt, "zq") CountWord(cnt, "zq") cnt.Count, "0")
; sentences
Yes(l) {
    out := ""
    for t in l
        out .= NewSentence(t) ? 1 : 0
    return out
}
Check("a new sentence", Yes(["Done. ", "What? ", "Oh! ", "Wait... ", "He said `"no.`" ", "In 2020. "]), "111111")
Check("not a new sentence", Yes(["Done.", "a, ", "e.g. ", "etc. ", "J. ", "Dr. ", "hello ", ""]), "00000000")
Check("text left by the steps", HistText([{s: "hello ", removed: ""}, {s: ". ", removed: " "}]), "hello. ")
Check("two spaces after a word", DoubleSpace("word ") "|" DoubleSpace("word  ") "|" DoubleSpace("done. ") "|" DoubleSpace("a - ") "|" DoubleSpace(" "), " |  |||")

Check("I is a capital", DisplayWord("i"), "I")
Check("days are capitals", DisplayWord("monday"), "Monday")
Check("capital first letter", DisplayWord("hello", true), "Hello")
Check("capital with an apostrophe", DisplayWord("dont", true), "Don't")

; ---- swipe typing ----------------------------------------------------------------------
Check("distance", Dist([0, 0], [3, 4]), 5)
Check("path length", PathLength([[0, 0], [3, 4], [3, 10]]), 11)
rs := Resample([[0, 0], [10, 0]], 6)
Check("resample: n points", rs.Length, 6)
Check("resample: evenly spaced", Round(rs[2][1]) "," Round(rs[6][1]), "2,10")
Check("resample a single point", J(Resample([[5, 5]], 3)), "[5,5],[5,5],[5,5]")
; a QWERTY keyboard with 100-pixel keys, built the way PenBar builds it
qk := KbKeyRects(KbAbcRows("qwerty"), 1400, 500, 4, 100)
cen := KbLetterCenters(qk.keys)
Check("every letter has a centre", cen.Count, 26)
Check("word path through its letters", Round(WordPath("to", cen)[1][1]) "," Round(WordPath("to", cen)[24][1]), Round(cen["t"][1]) "," Round(cen["o"][1]))
Check("double letters count once", Round(WordPath("too", cen)[24][1]), Round(cen["o"][1]))
Check("word with a key not on the keyboard", WordPath("r2d2", cen), 0)
Check("an accent without a key of its own: the plain letter", Round(WordPath("Café", cen)[24][1]), Round(cen["e"][1]))
SwipeAlong(w) {                                     ; a swipe through the centres of a word's letters
    pts := []
    loop parse w {
        c := cen[A_LoopField]
        if pts.Length {
            p := pts[-1]
            loop 8
                pts.Push([p[1] + (c[1] - p[1]) * A_Index / 8, p[2] + (c[2] - p[2]) * A_Index / 8])
        } else
            pts.Push(c)
    }
    return pts
}
ku := qk.keys[16].r - qk.keys[16].l                 ; a letter key's width
swipeWords := ["the", "to", "tho", "this", "they", "there", "hello", "help", "world", "word", "quick", "ok"]
cache := Map()
Check("swipe 'the'", SwipeRank(SwipeAlong("the"), swipeWords, cen, ku, cache)[1], "the")
Check("swipe 'hello'", SwipeRank(SwipeAlong("helo"), swipeWords, cen, ku, cache)[1], "hello")
Check("swipe 'world'", SwipeRank(SwipeAlong("world"), swipeWords, cen, ku, cache)[1], "world")
Check("swipe 'quick'", SwipeRank(SwipeAlong("quick"), swipeWords, cen, ku, cache)[1], "quick")
Check("swipe gives up to 4 guesses", SwipeRank(SwipeAlong("the"), swipeWords, cen, ku, cache).Length <= 4, true)
Check("ideal swipes are kept for next time", cache.Has("the"), true)
Check("a swipe must start near the word's first letter", InArray(SwipeRank(SwipeAlong("ok"), swipeWords, cen, ku, cache), "the"), false)
Check("a dot is not a swipe", SwipeRank([[100, 100]], swipeWords, cen, ku, cache).Length, 0)
Check("no keyboard: no guesses", SwipeRank(SwipeAlong("the"), swipeWords, Map(), ku, cache).Length, 0)

Check("dictation: no microphone", InStr(DictationProblem("microphone`r`n"), "No microphone") = 1, true)
Check("dictation: any other reason", InStr(DictationProblem(""), "Offline dictation stopped") = 1, true)

; ---- word-by-word undo (lib\History.ahk) ------------------------------------------------
h := []
for c in StrSplit("hi yo")
    HistAddTyped(h, c)
Check("typed letters join their word, the space ends it", h.Length "|" h[1].s "|" h[2].s, "2|hi |yo")
HistAddTyped(h, "`n")
HistAddTyped(h, "x")
Check("Enter ends a word too", h.Length "|" h[2].s, "3|yo`n")
HistTrimTyped(h, 1)
Check("deleted characters leave their step", h.Length, 2)
HistTrimTyped(h, 2)
Check("trimmed part of a word", h[2].s, "y")
HistTrimTyped(h, 0)
Check("trimming nothing", h[2].s, "y")
HistBackspace(h)
Check("backspace removes the emptied step", h.Length "|" h[1].s, "1|hi ")
HistBackspace(h)
Check("backspace removes one character", h[1].s, "hi")
HistBackspace([])                                   ; nothing to do
ws := HistWords("hello world ", "", 7)
Check("one undo step per word", ws.Length "|" ws[1].s "|" ws[2].s "|" ws[2].g, "2|hello |world |7")
ws := HistWords(". ", " ", 8)
Check("the removed space goes with the first word", ws[1].removed, " ")
Check("punctuation joins the word before", PunctAttaches(".", [{s: "hello "}], true), true)
Check("not without auto space", PunctAttaches(".", [{s: "hello "}], false), false)
Check("words don't join", PunctAttaches("yes", [{s: "hello "}], true), false)
Check("nothing before: nothing to join", PunctAttaches("!", [], true), false)
Check("auto space adds a space", InsertedText("hi", true), "hi ")
Check("no auto space", InsertedText("hi", false), "hi")
h := [{s: "a ", removed: "", typed: true}, {s: "two ", removed: "x", g: 3}, {s: "words ", removed: "", g: 3}]
b := HistPopBatch(h)
Check("a suggestion replaces the whole batch", b.n "|" b.removed "|" h.Length, "10|x|1")
b := HistPopBatch([{s: "abc", removed: ""}])
Check("a typed word is its own batch", b.n, 3)
Check("undo outside the pad: Ctrl+Z", FallbackUndoKeys(false), "^z")
Check("undo outside the pad: delete a word", FallbackUndoKeys(true), "^{Backspace}")
Check("redo: Ctrl+Y", RedoKeysFor("notepad.exe"), "^y")
Check("redo in Krita: Ctrl+Shift+Z", RedoKeysFor("Krita.EXE"), "^+z")

; ---- docking (lib\Dock.ahk) ----------------------------------------------------------------
wa := {l: 0, t: 0, r: 1920, b: 1040}
Check("docked right, centred", J(DockPosition("right", 50, 400, wa)), "1870,320")
Check("docked right, remembered height", J(DockPosition("right", 50, 400, wa, "", 100)), "1870,100")
Check("docked left keeps on screen", J(DockPosition("left", 50, 400, wa, "", 900)), "0,640")
Check("docked top", J(DockPosition("top", 600, 50, wa, 300)), "300,0")
Check("docked bottom, centred, above the taskbar", J(DockPosition("bottom", 600, 50, wa)), "660,990")
Check("docked bottom past the right edge", J(DockPosition("bottom", 600, 50, wa, 1800)), "1320,990")
Check("floating, first time", J(DockPosition("float", 600, 50, wa)), "660,40")
Check("floating where it was left", J(DockPosition("float", 600, 50, wa, "", "", 10, 20)), "10,20")
Check("floating kept on screen", J(DockPosition("float", 600, 50, wa, "", "", -50, 2000)), "0,990")
Check("work area offset (second monitor)", J(DockPosition("right", 50, 400, {l: 1920, t: 0, r: 3840, b: 1080})), "3790,340")
Check("dock order: right, bottom, left, top", NextDock("right", 0, 0, 0, 0, wa) NextDock("bottom", 0, 0, 0, 0, wa)
    NextDock("left", 0, 0, 0, 0, wa) NextDock("top", 0, 0, 0, 0, wa), "bottomlefttopright")
Check("floating near the left docks left", NextDock("float", 10, 500, 50, 50, wa), "left")
Check("floating near the top docks top", NextDock("float", 900, 5, 100, 50, wa), "top")
Check("floating near the bottom docks bottom", NextDock("float", 900, 980, 100, 50, wa), "bottom")
Check("floating near the right docks right", NextDock("float", 1800, 500, 50, 50, wa), "right")
Check("unknown mode docks right", NextDock("nonsense", 0, 0, 0, 0, wa), "right")
Check("vertical when docked left", IsVerticalMode("left", 0), true)
Check("horizontal when docked top", IsVerticalMode("top", 1), false)
Check("floating keeps the last dock's shape", IsVerticalMode("float", 1) IsVerticalMode("float", 0), "10")
Check("snap to the right edge", J(SnapPosition("right", 500, 1200, 50, 400, wa)), "1870,640")
Check("snap to the top edge", J(SnapPosition("top", -40, 300, 600, 50, wa)), "0,0")
Check("snap a floating bar inside", J(SnapPosition("float", 1900, -5, 100, 50, wa)), "1820,0")
Check("dropped at the left edge", DropEdge(5, 500, wa, 40, "float", "right"), "left")
Check("dropped at the bottom edge", DropEdge(900, 1030, wa, 40, "top", "right"), "bottom")
Check("dropped in the middle", DropEdge(900, 500, wa, 40, "float", "right"), "")
Check("dropped at its own edge: stays", DropEdge(1915, 500, wa, 40, "right", "right"), "")
Check("corner: the current dock wins", DropEdge(1915, 5, wa, 40, "top", "right"), "")
Check("corner: the last dock wins", DropEdge(1915, 5, wa, 40, "float", "top"), "top")
Check("corner: else the first edge", DropEdge(5, 5, wa, 40, "float", "right"), "left")
Check("gap from the right edge", EdgeGap("right", 1500, 0, 50, 400, wa), 370)
Check("gap from the left edge", EdgeGap("left", 200, 0, 50, 400, wa), 200)
Check("gap from the top edge", EdgeGap("top", 0, 300, 600, 50, wa), 300)
Check("gap from the bottom edge", EdgeGap("bottom", 0, 500, 600, 50, wa), 490)
Check("no gap when floating", EdgeGap("float", 0, 500, 600, 50, wa), 0)
Check("pad dropped at the bottom: full width", J(PadDropRect(500, 1035, wa, 40, 100, 200, 800, 400)), "0,640,1920,400")
Check("pad dropped at the top: full width", J(PadDropRect(500, 3, wa, 40, 100, 200, 800, 400)), "0,0,1920,400")
Check("pad dropped at the left", J(PadDropRect(2, 500, wa, 40, 100, 200, 800, 400)), "0,200,800,400")
Check("pad dropped at the right", J(PadDropRect(1919, 500, wa, 40, 100, 200, 800, 400)), "1120,200,800,400")
Check("pad dropped in the middle", PadDropRect(900, 500, wa, 40, 100, 200, 800, 400), 0)
Check("pad pulled back on screen", J(FitRect(1500, 900, 800, 400, wa)), "1120,640,800,400")
Check("too-big pad shrinks to the screen", J(FitRect(-10, -10, 3000, 2000, wa)), "0,0,1920,1040")

mons := [{l: 0, t: 0, r: 1920, b: 1080}, {l: 1920, t: 0, r: 3840, b: 1080}, {l: 0, t: -1080, r: 1920, b: 0}]
Check("a point on the second monitor", MonitorIndexAt(mons, 2000, 500), 2)
Check("a point on the monitor above", MonitorIndexAt(mons, 500, -5), 3)
Check("off every monitor: the nearest", MonitorIndexAt(mons, 5000, 500), 2)
tall := {l: 0, t: 0, r: 1080, b: 1880}
Check("screen turned: a full-width pad stays full width, at the bottom", J(RefitPad({x: 0, y: 640, w: 1920, h: 400}, wa, tall)), "0,1480,1080,400")
Check("screen turned: another pad is kept on screen", J(RefitPad({x: 1000, y: 100, w: 800, h: 400}, wa, tall)), "280,100,800,400")
Check("nothing changed: nothing moves", J(RefitPad({x: 100, y: 200, w: 800, h: 400}, wa, wa)), "100,200,800,400")

bb := {l: 500, t: 990, r: 1500, b: 1040}
Check("pad opened along the bottom, above the bar docked there", J(PadEdgeRect("bottom", wa, 9, 9, 800, 400, bb, "bottom")), "0,590,1920,400")
Check("pad opened along the bottom, the bar elsewhere", J(PadEdgeRect("bottom", wa, 9, 9, 800, 400, bb, "top")), "0,640,1920,400")
Check("pad opened at the right", J(PadEdgeRect("right", wa, 9, 900, 800, 400, bb, "float")), "1120,640,800,400")
for side in ["bottomleft", "bottomcenter", "bottomright", "left", "right"] {
    bad := "", taken := [[600 - 34, 300 - 44]]        ; the resize button
    loop 4 {
        p := PadKeyButtonPos(side, A_Index, 4, 600, 300, 30, 40)
        for q in taken
            if Abs(p[1] - q[1]) < 30 && Abs(p[2] - q[2]) < 40
                bad .= " " A_Index
        if p[1] < 0 || p[2] < 48 || p[1] + 30 > 600 || p[2] + 40 > 300
            bad .= " out" A_Index
        taken.Push(p)
    }
    Check("key buttons " side ": on the pad, none covered", bad, "")
}

; ---- the toolbar's order (lib\Layout.ahk) ------------------------------------------------------
its := [["write", 1], ["mic", 0], ["copy", 1], ["paste", 0]]
Check("standard order", J(ToolbarOrder([], its, ["a1", "a2"])), "write,mic,-,copy,paste,-,a1,a2,add")
Check("no apps", J(ToolbarOrder([], its, [])), "write,mic,-,copy,paste,-,add")
Check("an order of your own", J(ToolbarOrder(["paste", "-", "a1", "write", "mic", "copy", "add"], its, ["a1"])), "paste,-,a1,write,mic,copy,add")
Check("a new app goes after the other apps", J(ToolbarOrder(["a1", "write", "mic", "copy", "paste", "add"], its, ["a1", "a2"])), "a1,a2,write,mic,copy,paste,add")
Check("a new button goes at the end", J(ToolbarOrder(["copy", "write", "mic", "add"], its, [])), "copy,write,mic,add,paste")
Check("unknown and repeated buttons are ignored", J(ToolbarOrder(["copy", "gone", "copy", "write", "mic", "paste", "add"], its, [])), "copy,write,mic,paste,add")
Check("gaps are tidied", J(TidyGaps(["-", "a", "-", "-", "b", "-"])), "a,-,b")
vb := VisibleButtons(["a", "-", "b", "-", "c", "d"], Map("a", 1, "b", 0, "c", 1, "d", 1))
Check("a hidden button leaves one gap", vb.Length "|" vb[2][1] vb[2][2] "|" vb[3][1] vb[3][2], "3|c1|d0")
Check("no gap before the first", VisibleButtons(["a", "-", "b"], Map("a", 0, "b", 1))[1][2], false)
Check("apps moved in the Apps tab swap places", J(ReorderApps(["a1", "copy", "a2", "write"], ["a2", "a1"])), "a2,copy,a1,write")
Check("move an entry up", J(MoveEntry(["a", "b", "c"], 2, -1)), "b,a,c")
Check("not past the end", J(MoveEntry(["a", "b", "c"], 3, 1)), "a,b,c")
ps := Map("x", [4, 4, 30], "y", [37, 4, 30], "set", [77, 4, 30], "grip", [110, 4, 30])
ControlsFirst(ps, ["set", "grip"], false, 40, 4, 10)
Check("controls first: move outermost, then the buttons", ps["grip"][1] "," ps["set"][1] "," ps["x"][1] "," ps["y"][1], "4,37,77,110")

; ---- colours and sizes of the user's own -----------------------------------------------------------
bad := ""
for back in ["000000", "FFFFFF", "808080", "FF0000", "00FF00", "0000FF", "FFFF00", "7F3FBF", "1F3A4D", "767676", "E07A1F"]
    for accent in ["000000", "FFFFFF", "E07A1F", "2F80ED"] {
        t := CustomTheme(back, accent)
        for part in ["bg", "btn", "key", "keyDark", "popup"]
            if Contrast(t.fg, t.%part%) < 4.4
                bad .= back " " part " "
        if Contrast(t.fg, t.active) < 3
            bad .= back "/" accent " active "
        for name in THEMES["dark"].OwnProps()
            if !t.HasProp(name) || !IsColor(t.%name%)
                bad .= name " "
    }
Check("any colours picked: text can be read on every part", bad, "")
Check("black on white", Round(Contrast("000000", "FFFFFF")), 21)
Check("mixing colours", MixColors("000000", "FFFFFF", 0.5), "808080")
Check("a colour from a hand-edited file", ColorOr("red", "112233") ColorOr("aabbcc", ""), "112233AABBCC")
z := ScaledSize({w: 30, h: 40, font: 12}, 150)
Check("bigger buttons", z.w "x" z.h " " z.font, "45x60 18")
z := ScaledSize({w: 22, h: 28, font: 9}, 60)
Check("never too small to tap", z.w "x" z.h " " z.font, "18x22 7")
Check("taller keys", PadKbHeight(500, 1000, false, 96, 1.5), 270)
Check("tab of a bar tucked into the right edge", J(TabRect("right", {l: 1870, t: 300, r: 1920, b: 700}, 12, 90)), "1908,455,12,90")
Check("and into the bottom", J(TabRect("bottom", {l: 500, t: 990, r: 1500, b: 1040}, 12, 90)), "955,1028,90,12")

Check("shortcut for every app", HotkeyFor("^!{p}") " " HotkeyFor("{F9}") " " HotkeyFor("+{F2}") " " HotkeyFor("#{Space}"), "$^!p $F9 $+F2 $#Space")
Check("a key alone, or with Shift, stays on the keyboard", HotkeyFor("{p}") HotkeyFor("+{p}") HotkeyFor("{Enter}") HotkeyFor(""), "")

; ---- settings for one app ---------------------------------------------------------------------------
p := ParseProfile("C:\Apps\Chrome.EXE|1|always|write, custom1")
Check("profile read", p.exe "|" p.hide "|" p.pad "|" p.own "|" J(p.buttons), "chrome.exe|1|always|1|write,custom1")
Check("and written", ProfileString(p), "chrome.exe|1|always|write,custom1")
Check("usual buttons", ProfileString(ParseProfile("onenote|0|what|*")), "onenote.exe|0|usual|*")
Check("no buttons at all", ProfileString(ParseProfile("a.exe|0|never|")), "a.exe|0|never|")
Check("not a profile", ParseProfile("a.exe|0") ParseProfile("|0|usual|*") ParseProfile("a?b|0|usual|*"), "000")
Check("own buttons only", ShownWith(p, "write", false) ShownWith(p, "undo", true) ShownWith(0, "undo", true) ShownWith(ParseProfile("a|0|usual|*"), "undo", true), "1011")
o := TapOptionsWith({autoOpen: false, tabletOnly: true, tablet: false, openOnClick: false}, p)
Check("pad always opens: pen yes, mouse as set", CanAutoOpen("pen", o) CanAutoOpen("mouse", o), "10")
o := TapOptionsWith({autoOpen: true, tabletOnly: false, tablet: true, openOnClick: true}, ParseProfile("a|0|never|*"))
Check("pad never opens", CanAutoOpen("pen", o) CanAutoOpen("mouse", o), "00")
Check("same toolbar", SameToolbar(0, ParseProfile("a|0|never|*")) SameToolbar(0, p) SameToolbar(p, ParseProfile("b|1|usual|write,custom1")), "101")

; ---- keys and buttons of the user's own (lib\Actions.ahk) -----------------------------------------
for v in ["plain", " both ends ", "two`nlines", "C:\new\s", "a|b", '"quoted"', "\n"]
    Check("kept in the settings file: " EncodeValue(v), DecodeValue(EncodeValue(v)), v)
Check("one line in the file", InStr(EncodeValue("a`r`nb"), "`n"), 0)
sk := {ctrl: 1, shift: 1, alt: 0, win: 0, key: "S"}
Check("a shortcut", ShortcutKeys(sk), "^+{s}")
Check("its name", ShortcutName("^+{s}"), "Ctrl+Shift+S")
Check("read back", (o := ParseShortcut("#!{F5}"), o.win o.alt o.ctrl o.key), "110F5")
Check("a brace is a key too", ShortcutName(ShortcutKeys({ctrl: 1, shift: 0, alt: 0, win: 0, key: "}"})), "Ctrl+}")
Check("not a key", ShortcutKeys({ctrl: 1, shift: 0, alt: 0, win: 0, key: "hello"}), "")
Check("an unreadable shortcut", ParseShortcut("^s and more").key, "")
Check("website: https added", WebAddress("example.com/a?b=1"), "https://example.com/a?b=1")
Check("website: as typed", WebAddress("http://example.com"), "http://example.com")
Check("website: with a port", WebAddress("localhost:8080"), "https://localhost:8080")
for v in ["", "file:///c:/x.exe", "C:\x.exe", "javascript:alert(1)", 'example.com" /x', "notepad"]
    Check("not a website: " v, WebAddress(v), "")
Check("name from a website", ActionName({kind: "web", value: "https://www.example.com/page"}), "example.com")
Check("name from a long text", ActionName({kind: "text", value: "Best regards, Sam"}), "Best regard…")
ke := ParseKeyEntry(KeyEntryString({kind: "text", label: "a|b", value: "x|y`nz"}))
Check("a key entry read back", ke.label "," ke.value, "a/b,x|y`nz")
Check("a broken key entry is ignored", (ParseKeyEntry("text|a") ? 1 : 0) (ParseKeyEntry("evil|a|b") ? 1 : 0) (ParseKeyEntry("keys|a|") ? 1 : 0), "000")
km := ApplyKeyMap(KbLayers("qwerty")["sym"], Map("1_2", {kind: "text", label: "", value: "É"}, "2_2", {kind: "web", label: "", value: "https://example.com"}, "1_1", {kind: "text", label: "", value: "x"}, "2_1", {kind: "text", label: "", value: "y"}))
Check("a changed key: one character", km[1][2][1] km[1][2][2], "charé")
Check("a changed key: an action", km[2][2][1] km[2][2][4], "actexample.com")
Check("Esc can change, Tab can't", km[1][1][2] km[2][1][1], "xtab")
Check("the letters' keys belong to a layout", KeyMapScreen("abc", "azerty") KeyMapScreen("sym", "azerty"), "abc_azertysym")
Check("a button of your own", (b := ButtonAction("keys:save", "^{s}"), b.kind b.icon b.value), "keyssave^{s}")
Check("an app isn't one", ButtonAction("shell:AppsFolder\x", ""), 0)
Check("your keys are a shared setting", IsSharedSetting("KeyMap", "abc_qwerty_1_2"), true)

; ---- keyboard (lib\Keyboard.ahk) ---------------------------------------------------------------
for layer, rows in KbLayers("qwerty") {
    Check(layer " has 5 rows", rows.Length, 5)
    loop 4 {                                        ; every full row is 14 units wide
        units := 0
        for k in rows[A_Index]
            units += IsObject(k) ? k[3] : 1
        Check(layer " row " A_Index " is 14 units", units, 14)
    }
}
Check("layouts change the letters screen only", J(KbLayers("azerty")["sym"][1]) = J(KbLayers("qwerty")["sym"][1]), true)
Check("AZERTY letters", KbLayers("azerty")["abc"][2][2], "a")
kr := KbKeyRects(KbAbcRows("qwerty"), 1400, 500, 4, 100)
overlap := "", outside := ""
for ki, a in kr.keys {
    if a.l < 0 || a.t < 0 || a.r > 1400 || a.b > 500 || a.r <= a.l || a.b <= a.t
        outside .= a.lab " "
    for kj, c in kr.keys
        if kj > ki && a.l < c.r && c.l < a.r && a.t < c.b && c.t < a.b
            overlap .= a.lab "/" c.lab " "
}
Check("keys stay inside the keyboard", outside, "")
Check("keys never overlap", overlap, "")
Check("the corner cell is free for the resize button", KbKeyAt(kr.keys, [(kr.corner.l + kr.corner.r) // 2, (kr.corner.t + kr.corner.b) // 2]), 0)
Check("corner cell is as wide as asked", kr.corner.r - kr.corner.l, 100)
last := kr.keys[-1]
Check("bottom row ends before the corner", last.r <= kr.corner.l, true)
Check("rows fill the width", kr.keys[14].r, 1400 - 4)
hit := KbKeyAt(kr.keys, cen["q"])
Check("the key under a letter's centre", hit.v, "q")
Check("no key in a gap", KbKeyAt(kr.keys, [1, 1]), 0)

for shape in ["split", "left", "right"] {
    kr2 := KbKeyRects(KbAbcRows("qwerty"), 1400, 500, 4, 100), bad := ""
    ks := KbShapeKeys(kr2.keys, 1400, shape, 4, kr2.corner)
    Check(shape " keyboard: the corner stays free", KbKeyAt(ks, [kr2.corner.l + 1, kr2.corner.t + 5]), 0)
    for ki, a in ks {
        if a.l < 0 || a.r > 1400 || a.r <= a.l
            bad .= a.lab " "
        for kj, c in ks
            if kj > ki && a.l < c.r && c.l < a.r && a.t < c.b && c.t < a.b
                bad .= a.lab "/" c.lab " "
    }
    Check(shape " keyboard: keys inside, none overlapping", bad, "")
    scen := KbLetterCenters(ks)
    Check(shape " keyboard: swiping still works", SwipeRank(Resample([scen["t"], scen["h"], scen["e"]], 40), ["the", "he"], scen, ks[1].r - ks[1].l, Map())[1], "the")
    if shape = "split"
        Check("split: a gap between t and y, bridged by the space bar", scen["y"][1] - scen["t"][1] > 300, true)
}
nr := KbShownRows(KbAbcRows("qwerty"), "abc", false)
Check("no number row: four rows", nr.Length "," nr[1][2], "4,q")
Check("the symbols keep all theirs", KbShownRows(KbLayers("qwerty")["sym"], "sym", false).Length, 5)
nk := KbKeyRects(nr, 1400, 500, 4, 100).keys, KbAddDigits(nk)
Check("the top letters get the digits", nk[2].v nk[2].digit nk[11].v nk[11].digit, "q1p0")
Check("shown in the corner", KbKeyHint(nk[2], st(), 0), "1")
Check("and held for", J(KbAltChars("q", true, "1")), "Q,1")
Check("before the accents", J(KbAltChars("y", false, "6")), "y,6,ý,ÿ")
for id, rows in KB_LETTER_ROWS
    Check("layout " id ": every letter once", ParseLetterRows(rows[1] " " rows[2] " " rows[3]).problem, "")
for l in KB_LAYOUT_LIST
    Check("layout " l[2] " exists", KB_LETTER_ROWS.Has(l[1]) || l[1] = "custom", true)
Check("own letters: two rows", InStr(ParseLetterRows("qwertyuiop asdfghjkl").problem, "all three") > 0, true)
Check("own letters: one missing", ParseLetterRows("qwertyuiop asdfghjkl zxcvbn").problem, "These letters are missing: m ")
Check("own letters: one twice", ParseLetterRows("qwertyuiopq asdfghjkl zxcvbnm").problem, "These keys are there twice: q ")
Check("own letters in capitals are fine", ParseLetterRows("QWERTYUIOP asdfghjkl zxcvbnm").rows[1], "qwertyuiop")
tr := st(, 1), tr.turkish := true
Check("Turkish: Shift + i and ı", KbKeyChar({k: "char", v: "i"}, tr) KbKeyChar({k: "char", v: "ı"}, tr), "İI")

kq := {k: "char", v: "q", lab: "q"}, k2 := {k: "char", v: "2", lab: "2"}, kb := {k: "back", v: "", lab: "⌫"}
Check("lower case", KbKeyLabel(kq, st()), "q")
Check("Shift: capital", KbKeyLabel(kq, st(, 1)), "Q")
Check("Caps Lock: capital", KbKeyLabel(kq, st(, 0, 1)), "Q")
Check("Shift and Caps Lock: lower case", KbKeyLabel(kq, st(, 1, 1)), "q")
Check("Shift on a number shows its symbol", KbKeyLabel(k2, st(, 1)), "@")
Check("Fn on a number shows its F key", KbKeyLabel(k2, st(, , , 1)), "F2")
Check("Shift + Backspace is Backspace", KbKeyLabel(kb, st(, 1)), "⌫")
Check("unless it is set to clear", KbKeyLabel(kb, st(, 1, , , 1)), "Clear")
Check("symbols screen ignores Shift", KbKeyLabel(kq, st("sym", 1)), "q")
Check("hint on a number key", KbKeyHint(k2, st(), 1), "@")
Check("no hint with Shift (the key shows it)", KbKeyHint(k2, st(, 1), 1), "")
Check("hints off", KbKeyHint(k2, st(), 0), "")
Check("no hint on a letter", KbKeyHint(kq, st(), 1), "")
Check("Shift+2 types @", KbKeyChar(k2, st(, 1)), "@")
sc := st(, 1), sc.mods := true
Check("in a shortcut it stays 2", KbKeyLabel(k2, sc) KbKeyChar(k2, sc), "22")
Check("and letters are still capitals", KbKeyLabel(kq, sc), "Q")
Check("Caps types capitals", KbKeyChar(kq, st(, 0, 1)), "Q")
Check("accents for e: the letter first", J(KbAltChars("e", false)), "e,è,é,ê,ë,ē,ė,ę,ě")
missing := ""
for pair in [["Polish", "ąćęłńóśźż"], ["Czech", "áčďéěíňóřšťúůýž"], ["Slovak", "äľĺŕô"], ["Turkish", "çğıöşü"], ["Hungarian", "áéíóöőúüű"],
             ["Romanian", "ăâîșț"], ["Lithuanian", "ąčęėįšųūž"], ["Latvian", "āčēģīķļņšūž"], ["Croatian", "čćđšž"], ["Icelandic", "áðéíóúýþæö"]]
    loop parse pair[2] {
        found := false
        for base in KB_ALTS
            found := found || InStr(KB_ALTS[base], A_LoopField, true)
        if !found
            missing .= pair[1] ":" A_LoopField " "
    }
Check("every accented letter of these languages can be typed", missing, "")
Check("Turkish capital dotted I", InArray(KbAltChars("i", true), "İ"), true)
Check("no accent strip repeats the letter", KbAltChars("i", true).Length, 8)
Check("accents in capitals", KbAltChars("e", true)[3], "É")
Check("symbols are not upper-cased", KbAltChars("4", true)[1], "4")
Check("no accents for q", KbAltChars("q", false).Length, 0)
ke := {l: 300, t: 200, r: 400, b: 300}
pk := KbPopupKeys(ke, ["e", "è", "é"], 1400)
Check("accent strip above the key", pk[1].t "," pk[1].l "," pk[3].r, "97,300,606")
pk := KbPopupKeys({l: 1300, t: 10, r: 1390, b: 100}, ["e", "è", "é"], 1400)
Check("top row: strip below the key", pk[1].t, 103)
Check("strip kept inside the keyboard", pk[3].r <= 1400, true)
pk := KbPopupKeys(ke, ["e", "è", "é"], 1400)
Check("slide to pick an accent", KbPopupPick(pk, [520, 150]), 3)
Check("slide below the strip still picks", KbPopupPick(pk, [320, 250]), 1)
Check("slide away: nothing", KbPopupPick(pk, [520, 700]), 0)
Check("Shift tap: on", J(KbShiftTap(0, false, 0, 5000)), "1,0")
Check("Shift tap again, slowly: off", J(KbShiftTap(1, false, 4000, 5000)), "0,0")
Check("Shift double tap: Caps Lock", J(KbShiftTap(1, false, 4800, 5000)), "0,1")
Check("a quick tap after Shift went off: Shift on", J(KbShiftTap(0, false, 4800, 5000)), "1,0")
Check("Shift while Caps Lock is on", J(KbShiftTap(0, true, 4800, 5000)), "1,1")
Check("sticky modifiers", KbModPrefix(Map("ctrl", 1, "alt", 0, "win", 1)), "^#")
Check("no modifiers", KbModPrefix(Map("ctrl", 0, "alt", 0, "win", 0)), "")
Check("a letter continues the word", KbWordAfter("hel", "l"), "hell")
Check("an accent continues the word", KbWordAfter("caf", "é"), "café")
Check("an apostrophe continues the word", KbWordAfter("don", "'"), "don'")
Check("so do letters beyond Western Europe", KbWordAfter("kup", "ą") KbWordAfter("a", "ș"), "kupąaș")
Check("a multiplication sign does not", KbWordAfter("a", "×"), "")
Check("a digit ends the word", KbWordAfter("abc", "1"), "")


; ---- sliding along Space ---------------------------------------------------------
Check("a tap on Space that slips a little", KbSlideStarts([300, 50], [330, 50], 80), false)
Check("sliding sideways", KbSlideStarts([300, 50], [255, 60], 80), true)
Check("sliding up is no cursor move", KbSlideStarts([300, 50], [345, 0], 80), false)
Check("less than a step: stay", KbSlideSteps(300, 323, 24) KbSlideSteps(300, 277, 24), "00")
Check("a quick slide moves several", KbSlideSteps(300, 375, 24) "," KbSlideSteps(300, 225, 24), "3,-3")

; ---- the screenshot's box --------------------------------------------------------
BoxStr(b) => b.l "," b.t "," b.w "," b.h
Check("a box, drawn down and right", BoxStr(SnipBox(10, 20, 110, 80, 800, 600)), "10,20,100,60")
Check("drawn up and left: the same", BoxStr(SnipBox(110, 80, 10, 20, 800, 600)), "10,20,100,60")
Check("kept inside the screen", BoxStr(SnipBox(700, 500, 900, -50, 800, 600)), "700,0,100,500")
Check("a tap cancels", SnipResult({w: 5, h: 8}, 1), "tap")
Check("a shaky tap on a sharp screen too", SnipResult({w: 20, h: 8}, 2), "tap")
Check("a line is no picture", SnipResult({w: 200, h: 3}, 1), "thin")
Check("a small box is", SnipResult({w: 20, h: 14}, 1), "box")

summary := passed " passed, " failed " failed"
try FileAppend(out summary "`n", "*")
catch
    MsgBox(out summary, "PenBar tests")
ExitApp(failed ? 1 : 0)
