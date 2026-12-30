; PenBar - a floating pen toolbar, handwriting pad and touch keyboard for
; Windows tablets and 2-in-1s.
; Needs AutoHotkey v2 (free, open source): https://www.autohotkey.com
;
; The bar and pad never take focus, so everything goes to the app you are in.
;   Write      opens the pad: a handwriting area over PenBar's keyboard.
;              Write, pause, and the words are typed into your app. Tap a
;              suggestion at the top to fix a misread word. The keyboard has
;              swipe typing, word suggestions, and hold a key for accents,
;              symbols and F keys.
;   Dictate    starts Windows voice typing (or offline dictation, in the tray menu).
;   Undo       removes the last word written on the pad (not the whole text).
;              For other text it sends the app's normal Ctrl+Z.
;   Dock       dock the bar on any screen edge or float it. The arrow minimizes it.
;   Tap a text field with the pen or a finger to open the pad or keyboard (the
;   one used last); tap elsewhere to close it.
;   Drag the move handle, or any button, to move the bar or pad. Positions are remembered.
;   More options: right-click the green "H" tray icon.

#Requires AutoHotkey v2.0
#SingleInstance Force
#Include lib\TapRules.ahk
#Include lib\Settings.ahk
#Include lib\Util.ahk
#Include lib\Words.ahk
#Include lib\History.ahk
#Include lib\Dock.ahk
#Include lib\Keyboard.ahk
#Include lib\Theme.ahk
#Include lib\Layout.ahk
#Include lib\Actions.ahk
#Include lib\Profiles.ahk

;@Ahk2Exe-SetName PenBar
;@Ahk2Exe-SetProductName PenBar
;@Ahk2Exe-SetDescription PenBar - pen toolbar with handwriting pad and keyboard
;@Ahk2Exe-SetVersion 1.3.1
;@Ahk2Exe-SetCopyright Copyright (c) 2026 z1ad - MIT License
;@Ahk2Exe-SetMainIcon PenBar.ico

PENBAR_VERSION := "1.3.1"
PENBAR_URL     := "https://github.com/z1ad/PenBar"
; The folder PenBar.ahk is in (tests run it from another script).
PENBAR_DIR     := A_IsCompiled ? A_ScriptDir : RegExReplace(A_LineFile, "\\[^\\]*$")
; tests\e2e.ahk runs PenBar in a sandbox: its own PenBar.ini (PENBAR_INI),
; and no startup shortcut, update check or system-wide tap hook.
PENBAR_TEST    := EnvGet("PENBAR_TEST") != ""
A_IconTip := "PenBar " PENBAR_VERSION
if !A_IsCompiled && FileExist(PENBAR_DIR "\PenBar.ico")
    TraySetIcon(PENBAR_DIR "\PenBar.ico")
InstallKeybdHook()
CoordMode("Caret", "Screen")
CoordMode("ToolTip", "Screen")
SetWinDelay(-1)            ; no built-in 100 ms pause after moving / resizing windows
SetControlDelay(-1)

; ---- settings -------------------------------------------------------------
; Script: settings next to PenBar.ahk. Compiled .exe (e.g. installed by
; winget into a read-only or versioned folder): settings in %APPDATA%\PenBar.
if EnvGet("PENBAR_INI") != "" {
    iniFile := EnvGet("PENBAR_INI")
} else if A_IsCompiled {
    DirCreate(A_AppData "\PenBar")
    iniFile := A_AppData "\PenBar\PenBar.ini"
} else {
    iniFile := PENBAR_DIR "\PenBar.ini"
}
mode      := IniRead(iniFile, "Bar", "mode", "float")      ; "float", "left", "right", "top" or "bottom"
barX      := IniRead(iniFile, "Bar", "x", "")
barY      := IniRead(iniFile, "Bar", "y", "")
dockY     := IniRead(iniFile, "Bar", "dockY", "")
dockX     := IniRead(iniFile, "Bar", "dockX", "")
barMonitor := IniRead(iniFile, "Bar", "monitor", "")      ; the monitor the bar is on ("": the main one)
monitorList := 0
padX      := IniRead(iniFile, "Pad", "x", "")
padY      := IniRead(iniFile, "Pad", "y", "")
autoSpace := IniInt("Pad", "autoSpace", 1)
delayMs   := IniInt("Pad", "delay", 1000)
undoWord  := IniInt("Undo", "fallbackDeleteWord", 0)
DELAYS := Map(600, "Fast (0.6 s)", 1000, "Normal (1 s)", 1500, "Slow (1.5 s)", 2000, "Very slow (2 s)")

PAD_H := 230                    ; writing area height (logical pixels)
; Button sizes (Settings): icon column width, height of a horizontal bar's and
; the pad's buttons, icon font size. A vertical bar uses square buttons.
SIZES := Map("tiny", {w: 22, h: 28, font: 9}, "small", {w: 26, h: 34, font: 11}, "normal", {w: 30, h: 40, font: 12}, "large", {w: 38, h: 48, font: 14}, "xlarge", {w: 48, h: 60, font: 18})
btnSize := IniRead(iniFile, "Bar", "buttonSize", "normal")
if !SIZES.Has(btnSize)
    btnSize := "normal"
barScale  := ClampInt(IniInt("Bar", "sizePercent", 100), 60, 200)       ; Settings > Customise: fine tuning
LABEL_FONT := ClampInt(IniInt("Bar", "textSize", 10), 7, 18)
BarSize() => ScaledSize(SIZES[btnSize], barScale)                         ; lib\Util.ahk
BTN_H := BarSize().h, ICON_W := BarSize().w, ICON_FONT := BarSize().font
THEMES["custom"] := CustomTheme(ColorOr(IniRead(iniFile, "General", "customBack", ""), THEMES["custom"].bg),
    ColorOr(IniRead(iniFile, "General", "customAccent", ""), THEMES["custom"].active))
themeName := ThemeId(IniRead(iniFile, "General", "theme", "system"))   ; Settings > Customise
SetThemeColors()

; Segoe Fluent Icons glyphs
IC := Map("move", 0xE7C2, "up", 0xE70E, "down", 0xE70D, "left", 0xE76B, "right", 0xE76C, "write", 0xE76D,
          "undo", 0xE7A7, "redo", 0xE7A6, "tab", 0xE7FD, "copy", 0xE8C8,
          "paste", 0xE77F, "back", 0xE750, "enter", 0xE751, "switch", 0xE8AB,
          "tasks", 0xE7C4, "keyboard", 0xE765, "dock", 0xE90D, "space", 0xE75D,
          "clear", 0xE74D, "close", 0xE894, "screenshot", 0xE722, "palm", 0xEDA4, "winkbd", 0xE8A9, "mic", 0xE720, "labels", 0xE8D2, "resize", 0xE740,
          "settings", 0xE713, "apps", 0xE71D, "add", 0xE710, "minimize", 0xE921,
          ; for buttons of the user's own (lib\Actions.ahk)
          "save", 0xE74E, "cut", 0xE8C6, "selectall", 0xE8B3, "bold", 0xE8DD, "italic", 0xE8DB, "underline", 0xE8DC, "find", 0xE721,
          "print", 0xE749, "delete", 0xE74D, "star", 0xE734, "globe", 0xE774, "mail", 0xE715, "textkey", 0xE8D2, "home", 0xE80F,
          "folder", 0xE8B7, "calendar", 0xE787, "play", 0xE768, "volume", 0xE767, "zoomin", 0xE8A3, "zoomout", 0xE71F, "lock", 0xE72E)

dictMode   := IniRead(iniFile, "Dictation", "mode", "windows")   ; "windows" (Win+H) or "offline" (instant, no overlay)
DICT_FLAG  := A_Temp (PENBAR_TEST ? "\PenBar-test.listening" : "\PenBar.listening")
try FileDelete(DICT_FLAG)                ; left behind if PenBar was ended abruptly
barLabels  := IniInt("Bar", "labels", 1)
barHidden  := StrSplit(IniRead(iniFile, "Bar", "hiddenButtons", ""), ",", " ")   ; toolbar buttons turned off
minimalPen := IniInt("Bar", "minimalPen", 1)            ; the pen icon in the minimal view
barOrder   := StrSplit(IniRead(iniFile, "Bar", "order", ""), ",", " ")   ; Settings > Toolbar > Arrange ("-": a gap)
barCtlFirst := IniInt("Bar", "controlsFirst", 0)       ; settings, dock and move at the start of the toolbar
barStayFull := IniInt("Bar", "stayFull", 0)            ; the whole toolbar, not the minimal view, with the pad closed
barFullWithPad := IniInt("Bar", "fullWithPad", 1)      ; opening the pad shows the whole toolbar
barOpacity := ClampInt(IniInt("Bar", "idleOpacity", 100), 20, 100)   ; how solid the bar is while it isn't used, percent
barAutoHide := IniInt("Bar", "autoHide", 0)            ; a docked bar tucks itself into its edge
barMinBtn  := IniInt("Bar", "minimizeButton", 0)        ; a minimize button at the end of the toolbar
tinyItems  := StrSplit(IniRead(iniFile, "Bar", "minimalButtons", "mic"), ",", " ") ; shown next to the one icon
padStyle   := IniRead(iniFile, "Pad", "style", "combined")   ; "combined" (one pad) or "separate" (switch)
padHotkey  := IniRead(iniFile, "General", "hotkey", "")       ; opens and closes the pad from any app (ui\Hotkeys.ahk)
penButton  := IniRead(iniFile, "General", "penButton", "off")
if !IsListed(PEN_BUTTONS, penButton)
    penButton := "off"
updCheck   := IniInt("General", "checkForUpdates", 1)
updLast    := IniRead(iniFile, "General", "lastUpdateCheck", "")
updLatest  := ""                         ; newer version found on GitHub, if any
autoMin    := IniInt("Bar", "autoMinimize", 1)
floatVertical := IniInt("Bar", "floatVertical", 0)   ; float keeps the last dock shape
lastDock   := IniRead(iniFile, "Bar", "lastDock", "right")
startup    := IniInt("General", "startWithWindows", 1)
autoOpen   := IniInt("Pad", "openOnTap", 1)     ; tap a text field: open the pad / keyboard
tabletOnly := IniInt("Pad", "openInTabletModeOnly", 0)  ; keyboard attached: taps don't open it
padSquare  := IniInt("Pad", "square", 0)  ; held resize: keyboard sized for square keys
openOnClick := IniInt("Pad", "openOnClick", 0) ; mouse clicks on a text field open it too
; the pad's layout (Settings > Pad)
padKeysTop  := IniInt("Pad", "keyboardOnTop", 0)       ; combined pad: the keyboard above the writing area
padKeySide  := IniRead(iniFile, "Pad", "keyButtons", "bottomleft")   ; Space, Backspace, Tab, Enter on the writing pad
padCloseLeft := IniInt("Pad", "closeLeft", 0)          ; Close at the left, Move at the right
padExtras   := StrSplit(IniRead(iniFile, "Pad", "extraButtons", ""), ",", " ")   ; "mic", "undo", "redo", "copy", "paste" on the pad too
padPenOnly  := IniInt("Pad", "penOnly", 0)            ; fingers don't write (they still press keys and buttons)
padOpensAt  := IniRead(iniFile, "Pad", "opensAt", "last")
PAD_KEY_SIDES := [["bottomleft", "Bottom left"], ["bottomcenter", "Bottom centre"], ["bottomright", "Bottom right"],
    ["left", "Down the left side"], ["right", "Down the right side"]]
PAD_PLACES := [["last", "Where I left it"], ["bottom", "Along the bottom"], ["top", "Along the top"], ["left", "At the left"],
    ["right", "At the right"]]
if !IsListed(PAD_KEY_SIDES, padKeySide)
    padKeySide := "bottomleft"
if !IsListed(PAD_PLACES, padOpensAt)
    padOpensAt := "last"
; Customise tab
if (kbCustomRows := ParseLetterRows(IniRead(iniFile, "Keyboard", "customRows", ""))).problem = ""
    KB_LETTER_ROWS["custom"] := kbCustomRows.rows      ; your own letters (lib\Settings.ahk)
kbLayoutName := KbLayoutId(IniRead(iniFile, "Keyboard", "layout", "qwerty"))
kbShape    := IniRead(iniFile, "Keyboard", "shape", "full")
KB_SHAPES  := [["full", "Full width"], ["split", "Split, for two thumbs"], ["left", "At the left, for one hand"], ["right", "At the right, for one hand"]]
if !IsListed(KB_SHAPES, kbShape)
    kbShape := "full"
kbNumberRow := IniInt("Keyboard", "numberRow", 1)      ; off: hold the top letters for the digits
kbHints    := IniInt("Keyboard", "keyHints", 1)        ; Shift symbol in the corner of a key
kbHoldMs   := IniInt("Keyboard", "holdDelay", 300)     ; hold a key this long for accents
kbHeightPct := ClampInt(IniInt("Keyboard", "keyHeight", 100), 70, 160)
kbTextPct  := ClampInt(IniInt("Keyboard", "keyText", 100), 60, 150)
kbShiftClear := IniInt("Keyboard", "shiftClear", 0)    ; Shift + Backspace empties the whole text box
langChoice := IniRead(iniFile, "Keyboard", "language", "auto")      ; suggestions, swipe, handwriting and dictation
if !LanguageLocale(langChoice)
    langChoice := "auto"
learnWords := IniInt("Keyboard", "learnWords", 0)      ; suggest words the user types often
autoCaps   := IniInt("Keyboard", "autoCapitals", 1)    ; a capital at the start of a sentence
spaceTwice := IniInt("Keyboard", "doubleSpace", 1)    ; Space twice: ". "
HOLD_DELAYS := Map(300, "Short (0.3 s)", 500, "Medium (0.5 s)", 800, "Long (0.8 s)")
if !HOLD_DELAYS.Has(kbHoldMs)
    kbHoldMs := 300
INK_COLORS := [["white", "Default", 0xFFFFFF], ["yellow", "Yellow", 0x60E0FF], ["blue", "Light blue", 0xFFC87F],
               ["green", "Green", 0x7CE07C], ["pink", "Pink", 0xC88FFF],
               ["custom", "My own", ThemeBGR(ColorOr(IniRead(iniFile, "Pad", "inkCustom", ""), "E07A1F"))]]   ; colours are BGR
INK_WIDTHS := [["thin", "Thin", 2], ["medium", "Medium", 3], ["thick", "Thick", 5]]
inkColorName := IniRead(iniFile, "Pad", "inkColor", "white")
inkWidthName := IniRead(iniFile, "Pad", "inkWidth", "thin")
fsYield    := IniInt("Bar", "hideBehindFullscreen", 1)  ; full-screen apps (videos, games) may cover PenBar
barLines   := Max(1, Min(3, IniInt("Bar", "lines", 1)))  ; rows of a horizontal bar, columns of a vertical one
apps       := LoadApps()                               ; app buttons (Settings > Apps)
appAddBtn  := IniInt("Apps", "addButton", 1)          ; the + button that adds an app from the toolbar
STARTUP_LNK := PENBAR_TEST ? A_Temp "\PenBar-test-startup.lnk" : A_Startup "\PenBar.lnk"

IniInt(section, key, default) => IntOr(IniRead(iniFile, section, key, default), default)

; Every key and character PenBar types goes through Out / OutText, so
; tests\e2e.ahk can catch them (outHook) instead of typing into a real app.
outHook := 0
Out(keys) => outHook ? outHook("keys", keys) : Send(keys)
OutText(s) => outHook ? outHook("text", s) : SendText(s)

; Toolbar buttons (defined before the bar is first built)
; [icon, label, short label, tooltip, starts a new group]
BAR_ITEMS := [  ; an icon starting with @ is drawn by PenBar (no font has it)
    ["write",      "Write",      "Write",  "Handwriting pad and keyboard",       1],
    ["mic",        "Dictate",    "Voice",  "Dictate (tap to start / stop)",      0],
    ["undo",       "Undo",       "Undo",   "Undo",                               1],
    ["redo",       "Redo",       "Redo",   "Redo",                               0],
    ["copy",       "Copy",       "Copy",   "Copy",                               1],
    ["paste",      "Paste",      "Paste",  "Paste",                              0],
    ["back",       "Backspace",  "Back",   "Backspace",                          1],
    ["tab",        "Tab",        "Tab",    "Tab",                                0],
    ["enter",      "Enter",      "Enter",  "Enter",                              0],
    ["switch",     "Last App",   "Last",   "Switch to the last app (Alt+Tab)",   1],
    ["tasks",      "Task View",  "Tasks",  "Task View (all windows)",            0],
    ["screenshot", "Screenshot", "Snip",   "Screenshot (Print Screen)",          0]]


; ---- state ------------------------------------------------------------------
bar := 0, pad := 0, padGrip := 0, padVisible := false
settingsPlace := 0, barState := "full", dragPress := 0, padPress := 0, extra := [], altBtns := [], curAlts := []
lastWin := 0
hist := [], redoStack := []            ; text typed by PenBar, for word-level undo
histWin := 0, histTick := 0, histCaret := ""
; ink
strokes := [], curStroke := 0, penId := 0, mouseInk := false
inkDC := 0, inkPen := 0, writeRect := {l: 0, t: 0, r: 0, b: 0}, kbRect := {l: 0, t: 0, r: 0, b: 0}, recognizing := false

writeBtn := 0, dockBtn := 0, labelsBtn := 0, collapseBtn := 0, compactBtn := 0,
tinyBtn := 0, barTinyPref := IniInt("Bar", "tiny", 0),
lastTool := IniRead(iniFile, "Bar", "lastTool", "write"),       ; "write", "keys" or "mic": the tiny bar's icon
TOOL_ICON := Map("write", "write", "keys", "keyboard", "both", "write", "mic", "mic"),
barAll := [], barExpPos := Map(), barExpSize := [0, 0],
barTinyPos := Map(), barTinySize := [0, 0],
TIPS := Map(), tipHwnd := 0, padCwL := 0, resizeGhost := 0, barGrip := 0, miniMic := 0,
profiles := LoadProfiles(), activeProfile := 0, activeExe := "", frontExe := "", profilesGui := 0, profilesList := 0, profileForm := 0,   ; ui\Profiles.ahk
barIdleTick := 0, barFaded := false, barTucked := false, barTab := 0,       ; ui\Idle.ahk
vAnchorBottom := false, hAnchorRight := false, penIsTouch := false
padUndoBtn := 0, padRedoBtn := 0, padCopyBtn := 0, padPasteBtn := 0, dictPid := 0, kbShownDown := 0, resizeBtn := 0, padChL := 0, padPrevState := "tiny"
; pad (handwriting / PenBar keyboard)
padMode := IniRead(iniFile, "Pad", "mode", "write"), swapBtn := 0, padMicBtn := 0, spaceBtn := 0, backBtn := 0, tabBtn := 0, enterBtn := 0,
clearBtn := 0, closeBtn := 0, PAD_BTN_H := 40, lastSingle := "write", lastInkTick := 0, padDrag := 0, padDragTick := 0, lastPenRaw := 0, lastTouchRaw := 0, dismissedEl := 0, kbCorner := 0, resizePtr := 0, tapHook := 0, padFieldSeen := false,
padResizer := 0, padTopH := 0, padMinW := 0, resizing := false, resizeStart := 0
padW := IniRead(iniFile, "Pad", "w", ""), padH := IniRead(iniFile, "Pad", "h", "")
kbPic := 0, kbBmp := 0, kbDC := 0, kbW := 0, kbH := 0, kbOrigin := [0, 0], kbKeys := [], kbLayoutKey := ""
kbLayer := "abc", kbShift := 0, kbLastShift := 0, kbDown := 0, kbPtr := 0, kbMouse := false
kbPath := [], kbSwiping := false, kbWord := "", kbQueue := [], altMode := "ink"
kbMods := Map("ctrl", false, "alt", false, "win", false, "fn", false), kbPopup := 0, kbCaps := false
kbCache := Map(), kbCacheSize := ""
kbCenters := Map(), kbTemplates := Map()
kbAuto := false, wordCounts := Map(), secretField := ""      ; (set by the tests)
UseLanguage()                                        ; ui\Words.ahk
if !TOOL_ICON.Has(lastTool)
    lastTool := "write"
if padStyle = "separate" {              ; handwriting or keyboard, switched in the pad
    padMode := padMode = "keys" ? "keys" : "write"
    lastSingle := padMode
} else {
    padStyle := "combined"
    padMode := "both"                   ; one pad: handwriting over the keyboard
}
if lastTool != "both"                   ; the tiny bar always opens the pad
    lastTool := "both"

UpdateStartup()
lastWork := WorkArea()
BuildBar()
BuildTrayMenu()
CheckPosture()
if !barStayFull
    SetBarState("tiny", false)          ; one icon until the pad opens
SetTimer(CheckPosture, 15000)          ; Windows says when these change (OnSettingChange, OnTopEvent);
SetTimer(TrackActive, 2000)            ; the timers are only in case it didn't
if updCheck && !PENBAR_TEST && (updLast = "" || DateDiff(A_Now, updLast, "Hours") >= 24)
    SetTimer(() => CheckForUpdate(true), -20000)   ; once a day, a little after start
OnMessage(0x232, OnExitMove)           ; WM_EXITSIZEMOVE: a drag finished
OnMessage(0x245, OnPointer)            ; WM_POINTERUPDATE
OnMessage(0x246, OnPointer)            ; WM_POINTERDOWN
OnMessage(0x247, OnPointer)            ; WM_POINTERUP
OnMessage(0x24C, OnPointerLost)        ; WM_POINTERCAPTURECHANGED
OnMessage(0x24B, OnPointerActivate)    ; WM_POINTERACTIVATE
OnMessage(0x200, OnMouse)              ; WM_MOUSEMOVE   (mouse can write too)
OnMessage(0x201, OnMouse)              ; WM_LBUTTONDOWN
OnMessage(0x202, OnMouse)              ; WM_LBUTTONUP
OnMessage(0x203, OnMouse)              ; WM_LBUTTONDBLCLK (fast second tap)
OnMessage(0x1A, OnSettingChange)       ; WM_SETTINGCHANGE: Windows' light / dark theme, the work area, tablet mode
OnMessage(0x7E, OnDisplayChange)       ; WM_DISPLAYCHANGE: the screen turned or changed size
OnExit(Closing)
if !PENBAR_TEST
    InstallTapHook()
InstallOnTopHook()
if IniInt("General", "openSettings", 0) {   ; restarted by Reset / Import: open Settings again
    IniDelete(iniFile, "General", "openSettings")
    SetTimer(() => ShowSettings(), -300)
}

; Start with Windows: a shortcut in the Startup folder. Rewritten on every
; start so it always points at wherever PenBar.ahk lives now.
UpdateStartup() {
    try {
        if startup && A_IsCompiled
            FileCreateShortcut(A_ScriptFullPath, STARTUP_LNK, A_ScriptDir, , "PenBar pen toolbar")
        else if startup
            FileCreateShortcut(A_AhkPath, STARTUP_LNK, A_ScriptDir, '"' A_ScriptFullPath '"', "PenBar pen toolbar")
        else if FileExist(STARTUP_LNK)
            FileDelete(STARTUP_LNK)
    }
}

ToggleStartup(*) {
    global startup := !startup
    IniWrite(startup, iniFile, "General", "startWithWindows")
    UpdateStartup(), UpdateTrayChecks()
}

ToggleAutoMin(*) {
    global autoMin := !autoMin
    IniWrite(autoMin, iniFile, "Bar", "autoMinimize"), UpdateTrayChecks()
}


; ============================================================================
; Buttons: icon on the left, Title Case label
; ============================================================================

SetIconFont(g, size := ICON_FONT) {
    g.SetFont("s" size " c" FG " norm", "Segoe MDL2 Assets")
    g.SetFont("s" size " c" FG " norm", "Segoe Fluent Icons")
}

; opt places the first control, e.g. "x+4 yp" or "xm y+4".
; labelW = 0 makes an icon-only button; icon = "" makes a label-only button.
; hicon: an app's own icon, drawn in place of a glyph.
MakeButton(g, icon, label, opt, labelW, handler, hicon := 0) {
    b := {ctrls: [], icon: 0, label: 0, active: false, lw: labelW, h: BTN_H}
    if hicon
        b.hicon := hicon, icon := "@app"
    if SubStr(icon, 1, 1) = "@" {                     ; drawn by PenBar
        b.draw := SubStr(icon, 2)
        b.icon := g.AddPicture(opt " w" ICON_W " h" BTN_H " +0xE")
        b.ctrls.Push(b.icon)
        SetDrawn(b, BTN)
        opt := "x+0 yp"
    } else if icon != "" {
        SetIconFont(g)
        b.icon := g.AddText(opt " w" ICON_W " h" BTN_H " Center +0x200 Background" BTN, Chr(IC[icon]))
        b.ctrls.Push(b.icon)
        opt := "x+0 yp"
    }
    if labelW {
        g.SetFont("s" LABEL_FONT " c" FG " norm", "Segoe UI")
        b.label := g.AddText(opt " w" labelW " h" BTN_H " +0x200 Background" BTN (icon = "" ? " Center" : ""), label)
        b.ctrls.Push(b.label)
    }
    fn := (*) => (TipHide(), Flash(b), BarAwake(), handler(b))
    for c in b.ctrls {
        c.OnEvent("Click", fn)
        c.OnEvent("DoubleClick", fn)      ; quick repeated taps count too
    }
    return b
}

ShowButton(b, show) {
    for c in b.ctrls
        c.Visible := show
}

Flash(b) {
    for c in b.ctrls
        try PaintCtrl(b, c, BTN_HIT)
    SetTimer(() => FlashOff(b), -150)
}

FlashOff(b) {
    for c in b.ctrls
        try PaintCtrl(b, c, b.active ? ACTIVE : BTN)     ; the bar may have been rebuilt
}

PaintCtrl(b, c, color) {
    if b.HasProp("draw") && c = b.icon
        SetDrawn(b, color)
    else
        c.Opt("Background" color), c.Redraw()
}

; Icons no font has, drawn by PenBar: "dock to <side>", resize, letters.
DrawnIcon(kind, bgHex, hL := BTN_H, wL := ICON_W) {
    k := A_ScreenDPI / 96
    w := Round(wL * k), h := Round(hL * k)
    sdc := DllCall("GetDC", "ptr", 0, "ptr")
    hbm := DllCall("CreateCompatibleBitmap", "ptr", sdc, "int", w, "int", h, "ptr")
    DllCall("ReleaseDC", "ptr", 0, "ptr", sdc)
    dc := DllCall("CreateCompatibleDC", "ptr", 0, "ptr")
    ob := DllCall("SelectObject", "ptr", dc, "ptr", hbm, "ptr")
    rgb := Integer("0x" bgHex)
    bg := DllCall("CreateSolidBrush", "uint", ((rgb & 0xFF) << 16) | (rgb & 0xFF00) | (rgb >> 16), "ptr")
    wb := DllCall("CreateSolidBrush", "uint", ThemeBGR(FG), "ptr")
    rc := Buffer(16)
    Fill(x1, y1, x2, y2, br) => (NumPut("int", x1, "int", y1, "int", x2, "int", y2, rc), DllCall("FillRect", "ptr", dc, "ptr", rc, "ptr", br))
    Fill(0, 0, w, h, bg)
    cx := w // 2, cy := h // 2
    if InStr(kind, "letters:") = 1 {          ; a button of the user's own without an icon
        hf := DllCall("CreateFont", "int", -Round(Min(wL, hL) * 0.45 * k), "int", 0, "int", 0, "int", 0, "int", 600, "uint", 0, "uint", 0,
            "uint", 0, "uint", 1, "uint", 0, "uint", 0, "uint", 5, "uint", 0, "str", "Segoe UI", "ptr")
        of := DllCall("SelectObject", "ptr", dc, "ptr", hf, "ptr")
        DllCall("SetBkMode", "ptr", dc, "int", 1), DllCall("SetTextColor", "ptr", dc, "uint", ThemeBGR(FG))
        NumPut("int", 0, "int", 0, "int", w, "int", h, rc)
        DllCall("DrawText", "ptr", dc, "str", SubStr(kind, 9), "int", -1, "ptr", rc, "uint", 0x825)     ; centred, no "&" underline
        DllCall("SelectObject", "ptr", dc, "ptr", of), DllCall("DeleteObject", "ptr", hf)
    } else if kind = "resize" {                      ; the resize glyph, mirrored: arrows top-left to bottom-right
        tdc := DllCall("CreateCompatibleDC", "ptr", dc, "ptr")
        tbm := DllCall("CreateCompatibleBitmap", "ptr", dc, "int", w, "int", h, "ptr")
        otb := DllCall("SelectObject", "ptr", tdc, "ptr", tbm, "ptr")
        NumPut("int", 0, "int", 0, "int", w, "int", h, rc), DllCall("FillRect", "ptr", tdc, "ptr", rc, "ptr", bg)
        hf := 0
        for face in ["Segoe Fluent Icons", "Segoe MDL2 Assets"] {
            hf := DllCall("CreateFont", "int", -Round(16 * k), "int", 0, "int", 0, "int", 0, "int", 400, "uint", 0, "uint", 0,
                "uint", 0, "uint", 1, "uint", 0, "uint", 0, "uint", 4, "uint", 0, "str", face, "ptr")
            if hf
                break
        }
        of := DllCall("SelectObject", "ptr", tdc, "ptr", hf, "ptr")
        DllCall("SetBkMode", "ptr", tdc, "int", 1), DllCall("SetTextColor", "ptr", tdc, "uint", ThemeBGR(FG))
        DllCall("DrawText", "ptr", tdc, "str", Chr(IC["resize"]), "int", -1, "ptr", rc, "uint", 0x25)   ; centre, vcentre, single line
        DllCall("StretchBlt", "ptr", dc, "int", w - 1, "int", 0, "int", -w, "int", h,
            "ptr", tdc, "int", 0, "int", 0, "int", w, "int", h, "uint", 0xCC0020)                      ; mirrored left-right
        DllCall("SelectObject", "ptr", tdc, "ptr", of), DllCall("DeleteObject", "ptr", hf)
        DllCall("SelectObject", "ptr", tdc, "ptr", otb), DllCall("DeleteObject", "ptr", tbm), DllCall("DeleteDC", "ptr", tdc)
    } else {                                         ; dock-<side>: a window outline with a solid band on that side
        bw := Round(18 * k), bh := Round(14 * k), t := Max(1, Round(1.3 * k)), band := Round(5 * k)
        x0 := cx - bw // 2, y0 := cy - bh // 2, x1 := x0 + bw, y1 := y0 + bh
        Fill(x0, y0, x1, y0 + t, wb), Fill(x0, y1 - t, x1, y1, wb), Fill(x0, y0, x0 + t, y1, wb), Fill(x1 - t, y0, x1, y1, wb)
        switch kind {
            case "dock-left":   Fill(x0, y0, x0 + band, y1, wb)
            case "dock-right":  Fill(x1 - band, y0, x1, y1, wb)
            case "dock-top":    Fill(x0, y0, x1, y0 + band, wb)
            case "dock-bottom": Fill(x0, y1 - band, x1, y1, wb)
        }
    }
    DllCall("DeleteObject", "ptr", bg), DllCall("DeleteObject", "ptr", wb)
    DllCall("SelectObject", "ptr", dc, "ptr", ob), DllCall("DeleteDC", "ptr", dc)
    return hbm
}

SetDrawn(b, color) {
    w := b.HasProp("w") ? b.w : ICON_W
    hbm := b.HasProp("hicon") ? IconBitmap(b.hicon, color, b.h, w) : DrawnIcon(b.draw, color, b.h, w)
    old := SendMessage(0x172, 0, hbm, b.icon)                                                         ; STM_SETIMAGE
    if old
        DllCall("DeleteObject", "ptr", old)
}

; An app's icon on a button-coloured background, with an outline if it would
; blend in (IconComposite, lib\Theme.ahk).
IconBitmap(hicon, bgHex, hL, wL) {
    static cache := Map()
    k := A_ScreenDPI / 96
    w := Round(wL * k), h := Round(hL * k), sz := Round(Min(wL, hL) * 0.62 * k)
    key := hicon "|" bgHex "|" w "|" h
    if !cache.Has(key)
        cache[key] := IconComposite(IconPixels(hicon, sz), sz, bgHex, w, h, Max(1, Round(k)))
    ; 24-bit: with an alpha channel the picture control would show the bar
    ; through everything around the icon
    bi := Buffer(40, 0)
    NumPut("uint", 40, "int", w, "int", -h, "ushort", 1, "ushort", 24, bi)
    hbm := DllCall("CreateDIBSection", "ptr", 0, "ptr", bi, "uint", 0, "ptr*", &bits := 0, "ptr", 0, "uint", 0, "ptr")
    DllCall("RtlMoveMemory", "ptr", bits, "ptr", cache[key], "uptr", cache[key].Size)
    return hbm
}

; An icon's pixels at sz x sz, for IconComposite: it is drawn on black and on
; white, and the difference gives each pixel's opacity (DrawIconEx keeps soft
; edges this way, whatever kind of icon it is).
IconPixels(hicon, sz) {
    static cache := Map()
    if cache.Has(key := hicon "|" sz)
        return cache[key]
    stride := (sz * 3 + 3) & ~3
    bi := Buffer(40, 0)
    NumPut("uint", 40, "int", sz, "int", -sz, "ushort", 1, "ushort", 24, bi)
    shots := []
    for fill in [0x000000, 0xFFFFFF] {
        hbm := DllCall("CreateDIBSection", "ptr", 0, "ptr", bi, "uint", 0, "ptr*", &bits := 0, "ptr", 0, "uint", 0, "ptr")
        dc := DllCall("CreateCompatibleDC", "ptr", 0, "ptr")
        ob := DllCall("SelectObject", "ptr", dc, "ptr", hbm, "ptr")
        br := DllCall("CreateSolidBrush", "uint", fill, "ptr")
        rc := Buffer(16), NumPut("int", 0, "int", 0, "int", sz, "int", sz, rc)
        DllCall("FillRect", "ptr", dc, "ptr", rc, "ptr", br), DllCall("DeleteObject", "ptr", br)
        DllCall("DrawIconEx", "ptr", dc, "int", 0, "int", 0, "ptr", hicon, "int", sz, "int", sz, "uint", 0, "ptr", 0, "uint", 3)
        DllCall("GdiFlush")
        shot := Buffer(stride * sz)
        DllCall("RtlMoveMemory", "ptr", shot, "ptr", bits, "uptr", shot.Size)
        shots.Push(shot)
        DllCall("SelectObject", "ptr", dc, "ptr", ob), DllCall("DeleteDC", "ptr", dc), DllCall("DeleteObject", "ptr", hbm)
    }
    a := Buffer(sz * sz, 0), c := Buffer(sz * sz * 3, 0)
    loop sz {
        y := A_Index - 1
        loop sz {
            x := A_Index - 1, p := y * stride + x * 3, i := y * sz + x
            d := 0
            loop 3
                d += NumGet(shots[2], p + A_Index - 1, "uchar") - NumGet(shots[1], p + A_Index - 1, "uchar")
            al := Max(0, Min(255, 255 - Round(d / 3)))
            NumPut("uchar", al, a, i)
            if al
                loop 3
                    NumPut("uchar", Min(255, Round(NumGet(shots[1], p + A_Index - 1, "uchar") * 255 / al)), c, i * 3 + A_Index - 1)
        }
    }
    return cache[key] := {a: a, c: c}
}

; Show a toggle button as on (blue) or off.
SetActive(b, on) {
    if !b || b.active = !!on
        return
    b.active := !!on
    FlashOff(b)
}

; Write is on while the pad is showing. Default is on while the Windows touch
; keyboard is open. They are independent.
UpdateBarStates() {
    w := padVisible
    SetActive(writeBtn, w)
    d := DictationOn()
    if tinyBtn {
        SetActive(tinyBtn, lastTool = "mic" ? d : padVisible && padMode = lastTool)
        g := Chr(IC[TOOL_ICON[lastTool]])
        if tinyBtn.icon.Text != g
            tinyBtn.icon.Text := g
    }
    SetActive(extra.Length >= 2 ? extra[2] : 0, d)  ; the bar's Dictate buttons
    SetActive(miniMic, d)
    static lastD := -1
    if d != lastD && lastD != -1 && padVisible    ; the keyboard's Dictate key shows it too
        SetTimer(RenderKeyboard, -1)
    lastD := d
}

; ============================================================================
; Bar
; ============================================================================

MeasureText(text) {
    static g := 0, cache := Map()
    key := LABEL_FONT "|" text
    if cache.Has(key)
        return cache[key]
    if !g
        g := Gui()
    g.SetFont("s" LABEL_FONT " norm", "Segoe UI")
    g.AddText("xm ym", text).GetPos(, , &w)
    return cache[key] := w
}

; The bar is laid out by hand so it can be: horizontal or vertical, with labels
; (full or short words, whatever fits) or as a thin strip of icons.
; Show the bar where it is (opt: a new place or size), unless this app hides it.
ShowBar(opt := "") => bar.Show((BarOff() ? "Hide " : "NA ") opt)
BarOff() => activeProfile && activeProfile.hide
OnToolbar(id, usual) => ShownWith(activeProfile, id, usual)       ; lib\Profiles.ahk: this app may have its own buttons

; Critical: a timer or event that also rebuilds the bar (another app came to the
; front, the screen turned) waits its turn instead of destroying it half-built.
BuildBar() {
    before := Critical("On")
    BuildBarNow()
    Critical(before)
}

BuildBarNow() {
    BarAwake()
    global bar, extra, writeBtn, dockBtn, labelsBtn, collapseBtn, barGrip, miniMic
    global BTN_H, barAll, tinyMinis, barExpPos, barExpSize, compactBtn, tinyBtn, barTinyPos, barTinySize
    oldBar := bar
    extra := [], barAll := [], barExpPos := Map(), barTinyPos := Map()
    vertical := IsVertical()
    BTN_H := BarBtnH()                                     ; vertical: square buttons (labels or not)
    gap := 3, grp := 10, m := 4, step := ICON_W + gap      ; (AutoHotkey names ignore case: no g / G pair)
    handlers := [WriteButton, DictateButton, SmartUndo, SmartRedo,
        KeysFn("^c"), KeysFn("^v"), BackspaceKey, KeysFn("{Tab}"), EnterKey,
        KeysFn("!{Tab}"), KeysFn("#{Tab}"), KeysFn("{PrintScreen}")]

    ; +E0x08000000 = WS_EX_NOACTIVATE: tapping the bar does not steal focus.
    ; Not WS_EX_COMPOSITED (E0x02000000): with another window over the bar, Windows can
    ; repaint it for ever, which freezes PenBar. Windows already moves the bar without a repaint.
    bar := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08000000", "PenBar")
    bar.BackColor := BG
    bar.MarginX := 0, bar.MarginY := 0

    ; Labels: full words. If they don't all fit across the screen, each label
    ; is shortened with "…" so the bar still fits.
    shown := Map(), lw := Map()                          ; by id: is it on the toolbar, how wide is its label
    for it in BAR_ITEMS
        shown[it[1]] := OnToolbar(it[1], !InArray(barHidden, it[1])), lw[it[1]] := barLabels ? MeasureText(it[2]) + 6 : 0
    barApps := []                                        ; app buttons ticked in Settings > Apps, found on this PC
    showApps := !InArray(barHidden, "apps")              ; Settings > Toolbar can hide them as a group
    for app in apps {
        if !OnToolbar(app.id, app.on) || !AppAvailable(r := AppLaunchInfo(app))
            continue
        barApps.Push({app: app, target: r[1]})
        shown[app.id] := OnToolbar(app.id, showApps), lw[app.id] := barLabels ? MeasureText(app.name) + 6 : 0
    }
    shown["add"] := OnToolbar("add", appAddBtn), lw["add"] := barLabels ? MeasureText("Add app") + 6 : 0
    vis := VisibleButtons(CurrentOrder(), shown)         ; [id, starts a new group], in order (lib\Layout.ahk)
    if barLabels && !vertical {
        wa := WorkArea()
        avail := (wa.r - wa.l) * 96 / A_ScreenDPI - 16
        fixed := 2 * m + 4 * step + grp - gap, lsum := 0
        for v in vis
            fixed += ICON_W + gap + (v[2] ? grp - gap : 0), lsum += lw[v[1]]
        if fixed + lsum > avail * barLines {             ; several rows: roughly 1 / rows as wide
            f := Max(0, (avail * barLines - fixed) / lsum)
            for id, w in lw
                lw[id] := Max(28, Floor(w * f))
        }
    }
    VW := ICON_W                                         ; vertical: one column's width
    if vertical && barLabels {
        for v in vis
            VW := Max(VW, ICON_W + lw[v[1]])
    }

    ; controls (positions are set below)
    SetIconFont(bar)
    global dragPress := 0                                ; a press on the old bar ended with it
    barGrip := bar.AddText("x0 y0 w" ICON_W " h" BTN_H " Center +0x200 c" GRIP, Chr(IC["move"]))
    barGrip.OnEvent("Click", (*) => PostMessage(0xA1, 2, 0, , bar))
    labelsBtn := MakeButton(bar, "settings", "", "x0 y0", 0, (*) => ShowSettings())
    dockBtn := MakeButton(bar, "@dock-right", "", "x0 y0", 0, DockCycle)
    collapseBtn := MakeButton(bar, "up", "", "x0 y0", 0, (*) => SetBarState("full"))        ; the minimal view's, when ticked in Settings
    compactBtn := MakeButton(bar, "minimize", "", "x0 y0", 0, (*) => SetBarState("tiny"))   ; shown when ticked in Settings
    for i, it in BAR_ITEMS {
        b := MakeButton(bar, it[1], barLabels ? it[2] : "", "x0 y0", lw[it[1]], handlers[i])
        if b.label
            b.label.Opt("+0x4000")                        ; SS_ENDELLIPSIS: "…" when shortened
        extra.Push(b)
    }
    writeBtn := extra[1]
    ; tiny view: one icon showing the pad's last mode (tap opens the
    ; pad and expands the bar; see TinyTap)
    tinyBtn := MakeButton(bar, TOOL_ICON.Has(lastTool) ? TOOL_ICON[lastTool] : "write", "", "x0 y0", 0, (*) => TinyTap())

    ; tooltips
    Tip(barGrip, "Move (drag)"), Tip(labelsBtn, "Settings"), Tip(compactBtn, "Minimize (the pad's minimal view)")
    Tip(tinyBtn, "Tap: open the last tool and expand, drag: move")
    for i, it in BAR_ITEMS
        Tip(extra[i], it[4])
    appBtns := [], btnById := Map()
    for i, it in BAR_ITEMS
        btnById[it[1]] := extra[i]
    for a in barApps {
        act := ButtonAction(a.app.target, a.app.args)     ; a button of the user's own
        icon := !act ? "apps" : IC.Has(act.icon) ? act.icon : "@letters:" SubStr(a.app.name, 1, 2)
        b := MakeButton(bar, icon, barLabels ? a.app.name : "", "x0 y0", lw[a.app.id], AppFn(a.app), act ? 0 : AppIcon(a.target))
        if b.label
            b.label.Opt("+0x4000")
        Tip(b, act ? a.app.name " (" ActionHint(act) ")" : "Open " a.app.name), appBtns.Push(b), btnById[a.app.id] := b
    }
    addBtn := 0                                          ; +: pick an app without opening Settings
    if shown["add"] || InArray(tinyItems, "add") {
        addBtn := MakeButton(bar, "add", barLabels ? "Add app" : "", "x0 y0", lw["add"], (*) => ShowAddApp())
        if addBtn.label
            addBtn.label.Opt("+0x4000")
        Tip(addBtn, "Add an app to the toolbar")
    }
    ; minimal view: the one icon, then the buttons chosen in Settings
    miniMic := 0, tinyMinis := [], miniById := Map()
    for i, it in BAR_ITEMS {
        if i = 1 || !InArray(tinyItems, it[1])
            continue
        b := MakeButton(bar, it[1], "", "x0 y0", 0, handlers[i])
        Tip(b, it[4]), tinyMinis.Push(b), miniById[it[1]] := b
        if it[1] = "mic"
            miniMic := b
    }

    barAll := [barGrip, labelsBtn.icon, dockBtn.icon, collapseBtn.icon, compactBtn.icon, tinyBtn.icon]
    for b in tinyMinis
        barAll.Push(b.icon)
    for b in extra {
        barAll.Push(b.icon)
        if b.label
            barAll.Push(b.label)
    }
    for b in appBtns {                                   ; every app button: the toolbar or the minimal view may show them
        barAll.Push(b.icon)
        if b.label
            barAll.Push(b.label)
    }
    if addBtn {
        barAll.Push(addBtn.icon)
        if addBtn.label
            barAll.Push(addBtn.label)
    }
    global barAppBtns := appBtns, barAddBtn := addBtn  ; (for the tests)
    if addBtn
        btnById["add"] := addBtn
    ; settings, dock and move come last, move at the very end
    endCtl := [labelsBtn.icon]
    if !InArray(barHidden, "dock")
        endCtl.Push(dockBtn.icon)
    tail := []                                           ; at the very end: minimize, then move
    if barMinBtn
        tail.Push(compactBtn.icon)
    if !InArray(barHidden, "move")
        tail.Push(barGrip)

    ; expanded layout: the shown buttons in order, [button, starts a new group].
    ; Settings can give the bar 2 or 3 lines: rows when horizontal, columns
    ; when vertical. A group always starts a new column / row, so groups stay
    ; together.
    lay := []
    for v in vis
        lay.Push([btnById[v[1]], v[2]])
    n := barLines
    if !vertical {                                   ; columns of n buttons
        x := m
        p := 0, colW := 0, col := [], rowsUsed := n > 1 ? 2 : 1
        for i, e in lay {
            b := e[1]
            if i > 1 && (e[2] || p = n) {            ; next column
                FitColumn(barExpPos, col, colW)
                x += colW + gap + (e[2] ? grp - gap : 0)
                p := 0, colW := 0, col := []
            }
            y := m + p * (BTN_H + gap)
            barExpPos[b.icon] := [x, y, ICON_W]
            if b.label
                barExpPos[b.label] := [x + ICON_W, y, b.lw]
            colW := Max(colW, ICON_W + (b.label ? b.lw : 0)), col.Push(b), p++
            rowsUsed := Max(rowsUsed, p)
        }
        if lay.Length
            FitColumn(barExpPos, col, colW), x += colW + gap
        x += grp - gap
        H := rowsUsed * BTN_H + (rowsUsed - 1) * gap
        if n = 1 {                                   ; [settings][dock][move][minimize]
            for c in endCtl
                barExpPos[c] := [x, m, ICON_W], x += step
            for c in tail
                barExpPos[c] := [x, m, ICON_W], x += step
        } else {                                     ; settings / dock stacked, then move / minimize, centred
            for i, c in endCtl
                barExpPos[c] := [x, m + (i - 1) * (BTN_H + gap), ICON_W]
            x += step
            if tail.Length {
                y0 := m + (H - (tail.Length * BTN_H + (tail.Length - 1) * gap)) // 2
                for i, c in tail
                    barExpPos[c] := [x, y0 + (i - 1) * (BTN_H + gap), ICON_W]
                x += step
            }
        }
        barExpSize := [x - gap + m, H + 2 * m]
    } else {                                         ; rows of n buttons
        totalW := n * VW + (n - 1) * gap
        if barLabels
            totalW := Max(totalW, 5 * ICON_W + 4 * gap)  ; as wide as the minimized row
        cellW := (totalW - (n - 1) * gap) // n
        y := m, p := 0
        for i, e in lay {
            b := e[1]
            if i > 1 && (e[2] || p = n)              ; next row
                y += BTN_H + gap + (e[2] ? grp - gap : 0), p := 0
            x := m + p * (cellW + gap)
            barExpPos[b.icon] := [x, y, ICON_W]
            if b.label
                barExpPos[b.label] := [x + ICON_W, y, cellW - ICON_W]
            p++
        }
        if lay.Length
            y += BTN_H + gap
        y += grp - gap
        if barLabels || n > 1 {                      ; settings / dock side by side
            x := m
            for c in endCtl
                barExpPos[c] := [x, y, ICON_W], x += step
            if barLabels                             ; wide enough: move / minimize at the end of the row
                for c in tail
                    barExpPos[c] := [x, y, ICON_W], x += step
            y += BTN_H + gap
            if !barLabels && tail.Length {           ; 2 or 3 columns: move / minimize below, centred
                x := m + (totalW - (tail.Length * ICON_W + (tail.Length - 1) * gap)) // 2
                for c in tail
                    barExpPos[c] := [x, y, ICON_W], x += step
                y += BTN_H + gap
            }
        } else {                                     ; one column: settings, dock, move, minimize
            for c in endCtl
                barExpPos[c] := [m, y, ICON_W], y += BTN_H + gap
            for c in tail
                barExpPos[c] := [m, y, ICON_W], y += BTN_H + gap
        }
        barExpSize := [totalW + 2 * m, y - gap + m]
    }
    if barCtlFirst {                                 ; settings, dock and move at the start instead
        ctl := endCtl.Clone(), ctl.Push(tail*)
        ControlsFirst(barExpPos, ctl, vertical, BTN_H, m, grp)
    }
    ; tiny layout: [Write] + the buttons chosen for the minimal view, in the
    ; toolbar's order (Write: tap opens the pad, drag moves the bar)
    tinyList := []
    for id in CurrentOrder()
        if miniById.Has(id)
            tinyList.Push(miniById[id].icon)
        else if btnById.Has(id) && InArray(tinyItems, id = "add" ? "add" : AppIndex(id) ? "apps" : "")
            tinyList.Push(btnById[id].icon)
    ctl := []
    for pair in [["settings", labelsBtn.icon], ["dock", dockBtn.icon], ["minimize", collapseBtn.icon], ["move", barGrip]]
        if InArray(tinyItems, pair[1])
            ctl.Push(pair[2])
    if minimalPen || !(tinyList.Length + ctl.Length)   ; the pen, unless turned off (never an empty bar)
        tinyList.InsertAt(1, tinyBtn.icon)
    for c in ctl                                     ; at the end, or mirrored at the start
        barCtlFirst ? tinyList.InsertAt(1, c) : tinyList.Push(c)
    for i, c in tinyList
        barTinyPos[c] := vertical ? [m, m + (i - 1) * (BTN_H + gap), ICON_W, BTN_H] : [m + (i - 1) * step, m, ICON_W, BTN_H]
    n := tinyList.Length
    barTinySize := vertical ? [ICON_W + 2 * m, n * BTN_H + (n - 1) * gap + 2 * m]
                            : [n * ICON_W + (n - 1) * gap + 2 * m, BTN_H + 2 * m]

    ; Lay out (minimized or not) while still hidden, then show once.
    ApplyBarLayout()
    bar.Show("Hide " BarSizeOpt())
    BarTarget(&x, &y)
    ShowBar("x" x " y" y)
    UpdateArrow()
    UpdateBarStates()
    RedrawBar()
    if oldBar
        oldBar.Destroy()
    PadSyncSize()
}

; The toolbar's buttons in order, with "-" for the gaps between groups.
CurrentOrder() {
    items := [], ids := []
    for it in BAR_ITEMS
        items.Push([it[1], it[5]])
    for a in apps
        if OnToolbar(a.id, a.on)
            ids.Push(a.id)
    return ToolbarOrder(barOrder, items, ids)            ; lib\Layout.ahk
}

; Labels in one column of a horizontal bar all end at the widest one.
FitColumn(pos, col, colW) {
    for b in col
        if b.label && pos.Has(b.label)
            pos[b.label][3] := colW - ICON_W
}

BarSizeOpt() {
    sz := barState = "tiny" ? barTinySize : barExpSize
    return "w" sz[1] " h" sz[2]
}

SetBarLabels(on) {
    global barLabels := !!on
    IniWrite(barLabels, iniFile, "Bar", "labels")
    BuildBar()
}

; ---- tooltips (shown when a pen or mouse hovers over a button) ------------------

Tip(ctrlOrBtn, text) {
    if IsObject(ctrlOrBtn) && ctrlOrBtn.HasProp("ctrls") {
        for c in ctrlOrBtn.ctrls
            TIPS[c.Hwnd] := text
    } else {
        TIPS[ctrlOrBtn.Hwnd] := text
    }
}

TipHover(hwnd) {
    global tipHwnd
    if hwnd = tipHwnd
        return
    tipHwnd := hwnd
    ToolTip()
    SetTimer(TipShow, -600)
}

TipShow() {
    MouseGetPos(, , , &c, 2)
    if c && c = tipHwnd && TIPS.Has(c) {
        ToolTip(TIPS[c])
        SetTimer(TipWatch, 200)
        SetTimer(TipHide, -5000)                     ; never left up for long
    }
}

; A button was tapped (or the tip timed out): the tooltip goes. After a pen
; tap the cursor stays parked on the button, so waiting for it to leave
; would leave the tip stuck.
TipHide() {
    global tipHwnd
    SetTimer(TipShow, 0), SetTimer(TipWatch, 0), SetTimer(TipHide, 0)
    ToolTip(), tipHwnd := 0
}

TipWatch() {
    global tipHwnd
    MouseGetPos(, , , &c, 2)
    if c != tipHwnd {
        ToolTip(), tipHwnd := 0
        SetTimer(TipWatch, 0)
    }
}

; Every monitor: {name, l, t, r, b, wa: its work area (without the taskbar)}.
; monitorList: a list the tests put in place of the real monitors.
Monitors() {
    if monitorList
        return monitorList
    list := []
    loop MonitorGetCount() {
        MonitorGet(A_Index, &L, &T, &R, &B)
        m := {name: MonitorGetName(A_Index), l: L, t: T, r: R, b: B, primary: A_Index = MonitorGetPrimary()}
        MonitorGetWorkArea(A_Index, &L, &T, &R, &B)
        m.wa := {l: L, t: T, r: R, b: B}
        list.Push(m)
    }
    return list
}

MonitorAt(x, y) {
    mons := Monitors()
    return mons[MonitorIndexAt(mons, x, y)]                ; lib\Dock.ahk
}

; The work area of the monitor the bar was put on (the main one if that
; monitor is gone), as {l, t, r, b}.
WorkArea() {
    main := 0
    for m in Monitors() {
        if m.name = barMonitor
            return m.wa
        if !main || m.primary
            main := m
    }
    return main.wa
}

; The bar belongs to the monitor at this point from now on.
SetBarMonitor(x, y) {
    global barMonitor
    m := MonitorAt(x, y)
    if m.name = barMonitor || (barMonitor = "" && m.primary)
        return
    barMonitor := m.primary ? "" : m.name
    IniWrite(barMonitor, iniFile, "Bar", "monitor")
}

; The screen turned, changed size or got another monitor, or the taskbar
; moved: put the bar back on its edge and the pad back where it was put. The
; saved places stay as they are, so turning the screen back restores them.
ScreenChanged() {
    global lastWork
    old := lastWork, lastWork := WorkArea()
    BuildBar()                                       ; labels are shortened to fit the screen
    if !pad
        return
    if IsInteger(padX) && IsInteger(padY) && IsInteger(padW) && IsInteger(padH) {
        want := {x: Integer(padX), y: Integer(padY), w: Integer(padW), h: Integer(padH)}
        r := RefitPad(want, old, MonitorAt(want.x + want.w // 2, want.y + want.h // 2).wa)
        WinMove(r[1], r[2], r[3], r[4], pad)
    }
    KeepPadOnScreen()
    PadLayout()
}

OnDisplayChange(*) => SetTimer(ScreenChanged, -400)     ; every PenBar window gets the message: act once

; Where the bar belongs for the current mode and size (lib\Dock.ahk).
BarTarget(&x, &y) {
    WinGetPos(, , &w, &h, bar)
    p := DockPosition(mode, w, h, WorkArea(), dockX, dockY, barX, barY)
    x := p[1], y := p[2]
}

; Dock button: a floating bar docks to the nearest edge; a docked bar moves
; on to the next edge (right, bottom, left, top), so all four are one tap away.
DockTarget() {
    WinGetPos(&x, &y, &w, &h, bar)
    return NextDock(mode, x, y, w, h, WorkArea())
}

DockCycle(*) {
    global dockX, dockY
    WinGetPos(&x, &y, , , bar)
    edge := DockTarget()
    dockY := y, dockX := x
    SetMode(edge)
}

; The dock button shows the edge it will dock to: arrow into that edge.
UpdateDockIcon() {
    if !dockBtn
        return
    e := DockTarget()
    if dockBtn.draw != "dock-" e {
        dockBtn.draw := "dock-" e
        try SetDrawn(dockBtn, dockBtn.active ? ACTIVE : BTN)
    }
    Tip(dockBtn, "Dock to the " e " edge")
}

KeysFn(keys) {
    return (*) => (EnsureTarget(), ForgetHist(), Out(keys))
}

; Vertical bar: docked left/right, or floating after being docked there.
IsVertical() => IsVerticalMode(mode, floatVertical)

; Arrows read from the move handle: expand points away from it, shrink points
; back towards it (down / up on a vertical bar, right / left on a horizontal one).
ArrowAway() => IsVertical() ? "down" : "right"
ArrowBack() => IsVertical() ? "up" : "left"

; Work out which way to open from where the (minimized) bar sits.
UpdateAnchors() {
    global vAnchorBottom, hAnchorRight
    WinGetPos(&x, &y, &w, &h, bar)
    wa := WorkArea()
    if IsVertical()
        vAnchorBottom := (y + h / 2) > (wa.t + wa.b) / 2
    else
        hAnchorRight := (x + w / 2) > (wa.l + wa.r) / 2
}

; Show either the full bar or the minimized row, without resizing the window.
ApplyBarLayout() {
    pos := barState = "tiny" ? barTinyPos : barExpPos
    for c in barAll {
        if pos.Has(c) {
            q := pos[c]
            if q.Length > 3
                c.Move(q[1], q[2], q[3], q[4])
            else
                c.Move(q[1], q[2], q[3])
            c.Visible := true
        } else {
            c.Visible := false
        }
    }
}


; Bar states: "full" or "tiny" (the minimal view: the pen icon and the buttons
; chosen for it). The bar keeps the edge it opened from (bottom or right) in place.
; remember: the user chose it (kept for next start), not the posture check.
SetBarState(state, remember := true) {
    global barState, barTinyPref
    BarAwake()
    if state = barState
        return
    WinGetPos(&ox, &oy, &ow, &oh, bar)
    if barState != "full"
        UpdateAnchors()
    barState := state
    if remember && barTinyPref != (state = "tiny")
        barTinyPref := (state = "tiny"), IniWrite(barTinyPref, iniFile, "Bar", "tiny")
    ApplyBarLayout()
    ShowBar(BarSizeOpt())
    WinGetPos(, , &nw, &nh, bar)
    if IsVertical() && vAnchorBottom
        WinMove(, oy + oh - nh, , , bar)
    else if !IsVertical() && hAnchorRight
        WinMove(ox + ow - nw, , , , bar)
    KeepOnScreen()
    UpdateArrow()
    RedrawBar()
}

; The double-buffered bar doesn't always repaint the area revealed when it
; grows, so repaint everything after any size or position change.
RedrawBar() {
    if bar
        DllCall("RedrawWindow", "ptr", bar.Hwnd, "ptr", 0, "ptr", 0, "uint", 0x85)    ; INVALIDATE|ERASE|ALLCHILDREN (no waiting)
}

; Docked: snap to the edge. Floating: keep fully on screen, above the taskbar.
KeepOnScreen() {
    if mode != "float"
        return SnapToEdge()
    WinGetPos(&x, &y, &w, &h, bar)
    p := SnapPosition(mode, x, y, w, h, WorkArea())
    WinMove(p[1], p[2], , , bar)
}

UpdateArrow() {
    collapseBtn.icon.Text := Chr(IC[ArrowAway()])
    Tip(collapseBtn, "Show the whole toolbar")
    compactBtn.icon.Text := Chr(IC[ArrowBack()])
    UpdateDockIcon()
}

; Minimize when the keyboard is attached (laptop), expand in tablet mode.
; Only reacts when the posture changes, so a manual expand/minimize sticks.
CheckPosture() => PostureIs(DllCall("GetSystemMetrics", "int", 0x2003) = 0)   ; SM_CONVERTIBLESLATEMODE

PostureIs(slate) {
    static last := -1
    if slate = last
        return
    first := last = -1, last := slate
    if autoMin && bar && !first
        SetBarState(slate || (padVisible && barFullWithPad) ? "full" : "tiny", false)
}

SetMode(newMode) {
    global mode, floatVertical, lastDock
    BarAwake()
    SaveAll()
    wasVertical := IsVertical()
    if newMode = "float" && mode != "float" {     ; float keeps the shape of the last dock
        floatVertical := (mode = "left" || mode = "right")
        IniWrite(floatVertical, iniFile, "Bar", "floatVertical")
    }
    if newMode != "float" {
        lastDock := newMode
        IniWrite(lastDock, iniFile, "Bar", "lastDock")
    }
    mode := newMode
    IniWrite(mode, iniFile, "Bar", "mode")
    if settingsPlace
        settingsPlace.Choose(BarPlace())
    if bar && wasVertical = IsVertical() {        ; same shape: just move it (instant)
        BarTarget(&x, &y)
        WinMove(x, y, , , bar)
        UpdateArrow(), RedrawBar()
    } else {
        BuildBar()                                  ; vertical <-> horizontal: rebuild
    }
    UpdateTrayChecks()
}

; Settings > Toolbar > Position: the docks, and floating in either shape.
BAR_PLACES := [["float", 0, "Floating, across"], ["float", 1, "Floating, up and down"], ["left", 1, "Left edge"], ["right", 1, "Right edge"],
    ["top", 0, "Top edge"], ["bottom", 0, "Bottom edge"]]
BarPlace() {
    for i, p in BAR_PLACES
        if p[1] = mode && (mode != "float" || p[2] = !!floatVertical)
            return i
    return 1
}
SetBarPlace(i) {
    global floatVertical
    p := BAR_PLACES[i]
    SetMode(p[1])
    if p[1] = "float" && !!floatVertical != p[2] {
        floatVertical := p[2]
        IniWrite(floatVertical, iniFile, "Bar", "floatVertical")
        BuildBar()
    }
}

SnapToEdge() {
    global dockY, dockX
    WinGetPos(&x, &y, &w, &h, bar)
    p := SnapPosition(mode, x, y, w, h, WorkArea())
    WinMove(p[1], p[2], , , bar)
    if mode = "right" || mode = "left"
        dockY := p[2]
    else if mode = "top" || mode = "bottom"
        dockX := p[1]
}

OnExitMove(wParam, lParam, msg, hwnd) {
    if bar && hwnd = bar.Hwnd {
        CoordMode("Mouse", "Screen"), MouseGetPos(&mx, &my)
        BarDropped(mx, my)
    }
    if pad && hwnd = pad.Hwnd {                 ; the pad was dragged with the mouse
        CoordMode("Mouse", "Screen"), MouseGetPos(&mx, &my)
        if PadDockAt(mx, my)
            return
    }
    if (bar && hwnd = bar.Hwnd) || (pad && hwnd = pad.Hwnd)
        SaveAll()
}

; The bar was dragged and let go with the pointer at (mx, my).
BarDropped(mx, my) {
    global barX, barY, dockX, dockY
    WinGetPos(&x, &y, &w, &h, bar)
    SetBarMonitor(mx, my)
    wa := WorkArea(), L := wa.l, T := wa.t, R := wa.r, B := wa.b
    ; Dropped with the pen/pointer at a screen edge: dock to that edge (in a
    ; corner, the current or last dock wins).
    edge := DropEdge(mx, my, wa, 40 * A_ScreenDPI / 96, mode, lastDock)
    if edge != "" {
        if edge = "left" || edge = "right"
            dockY := Max(T, Min(my - 20, B - 100))
        else
            dockX := Max(L, Min(x, R - w))
        SetMode(edge)
        return
    }
    ; Dragged well away from its edge: undock and float where dropped.
    if mode != "float" && EdgeGap(mode, x, y, w, h, wa) > 150 * A_ScreenDPI / 96 {
        barX := ClampX(x, w, wa), barY := ClampY(y, h, wa)
        IniWrite(barX, iniFile, "Bar", "x"), IniWrite(barY, iniFile, "Bar", "y")
        SetMode("float")
        return
    }
    KeepOnScreen()
    UpdateArrow()
    RedrawBar()
}

; ============================================================================
; Handwriting pad
; ============================================================================

; Tiny bar icon: a tap opens the tool used last (pad, keyboard or dictation)
; and expands to the minimized row. It stays there until you shrink it again.
; Closing that tool shrinks the bar back to the icon, unless the bar was
; expanded by hand or another tool was opened meanwhile (see ForgetTinyReturn).
TinyTap() {
    if padVisible                                    ; the bar stayed minimal when the pad opened
        HidePad(), PadDismissed()
    else
        ShowPad()                                    ; expands the bar too
}

; Remember the last of Write / Keyboard / Dictate used: the tiny bar shows it.
SetLastTool(t) {
    global lastTool
    if lastTool = t
        return
    lastTool := t
    IniWrite(t, iniFile, "Bar", "lastTool")
    UpdateBarStates()
}

; Write button: show the handwriting pad (or hide it if it is showing).
WriteButton(*) {
    if padVisible && padMode != "keys" {        ; showing: hide
        HidePad(false)                          ; from the toolbar: the toolbar stays
        PadDismissed()
    } else
        ShowPad("write")
}
TogglePad() => WriteButton()

; Dictate: Windows voice typing (Win+H) into the app you are using.
; Dictate: offline speech recognition that types straight into your app, with
; no overlay (Windows' own engine). Tap to start, tap again to stop. Or, if
; chosen in the tray menu, Windows voice typing (Win+H).
DictateButton(*) {
    if dictMode = "windows" {
        EnsureTarget(), ForgetHist()      ; what is said next isn't PenBar's to undo
        Out("#h")
        return
    }
    if DictationOn()
        StopDictation()
    else
        StartDictation()
}

DictationOn() => FileExist(DICT_FLAG) != ""

StartDictation() {
    global dictPid
    try FileDelete(DICT_FLAG ".error")
    if !dictPid || !ProcessExist(dictPid) {
        if A_IsCompiled {
            try {                         ; FileInstall starts its line so Ahk2Exe bundles the file
                FileInstall("dictate.ps1", A_AppData "\PenBar\dictate.ps1", 1)
            }
            script := A_AppData "\PenBar\dictate.ps1"
        } else {
            script := PENBAR_DIR "\dictate.ps1"
        }
        Run('powershell -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' script '" "' DICT_FLAG '" ' ProcessExist() (langChoice = "auto" ? "" : " " langChoice), , "Hide", &dictPid)
    }
    try FileAppend("", DICT_FLAG)
    EnsureTarget(), ForgetHist()
    UpdateBarStates()
    SetTimer(WatchDictation, 400)
}

; While dictation is on: has its helper stopped by itself? Then say why
; instead of leaving the button lit with nothing listening.
WatchDictation() {
    if !DictationOn()
        return SetTimer(WatchDictation, 0)
    if ProcessExist(dictPid)
        return
    reason := ""
    try reason := FileRead(DICT_FLAG ".error")
    StopDictation()
    TrayTip(DictationProblem(reason), "PenBar can't dictate")      ; lib\Util.ahk
}

StopDictation(quit := false) {
    global dictPid
    if DictationOn() && !quit
        ForgetHist()                      ; the last text in the app is what was said
    try FileDelete(DICT_FLAG)
    SetTimer(WatchDictation, 0)
    if quit && dictPid {
        try ProcessClose(dictPid)
        dictPid := 0
    }
    if !quit
        UpdateBarStates()
}

SetDictMode(m) {
    global dictMode := m
    IniWrite(m, iniFile, "Dictation", "mode")
    StopDictation()
    UpdateTrayChecks()
}

; The pad always shows handwriting on top and the keyboard below (m is ignored:
; Write and Keyboard both open the same pad).
ShowPad(m := "both") {
    global padVisible, padPrevState
    if !padVisible
        padPrevState := barState                     ; closing the pad goes back to this
    opening := !padVisible
    if !pad
        BuildPad()
    else
        pad.Show("NA")
    padVisible := true
    if padStyle = "separate"                         ; old style: handwriting or keyboard
        SetPadMode(m = "write" || m = "keys" ? m : lastSingle)
    else
        SetPadMode("both")
    if barFullWithPad
        SetBarState("full", false)                   ; pad open: the whole toolbar
    if opening && padOpensAt != "last"
        PadGoTo(padOpensAt)
    KeepPadOnScreen()
    RaiseOnTop(true)                                 ; asked for: in front, even of a full-screen app
    TapLog("ShowPad from: " PadCaller())
}

; Put the pad along the top or bottom edge or at a side of its screen, next to
; the bar if that is docked there too (lib\Dock.ahk).
PadGoTo(edge) {
    WinGetPos(&x, &y, &w, &h, pad)
    PadWorkArea(&L, &T, &R, &B)
    WinGetPos(&bx, &by, &bw, &bh, bar)
    r := PadEdgeRect(edge, {l: L, t: T, r: R, b: B}, x, y, w, h, {l: bx, t: by, r: bx + bw, b: by + bh}, mode)
    WinMove(r[1], r[2], r[3], r[4], pad)
    PadLayout()
}

; Which functions led here (for the tap log).
PadCaller() {
    st := StrSplit(Error().Stack, "`n"), out := ""
    for i, line in st
        if i > 2 && i <= 6 && RegExMatch(line, "\[(\w+)\]", &m)
            out .= m[1] " < "
    return RTrim(out, " <")
}

; Work area of the screen the pad is (mostly) on.
PadWorkArea(&L, &T, &R, &B) {
    WinGetPos(&x, &y, &w, &h, pad)
    wa := MonitorAt(x + w // 2, y + h // 2).wa
    L := wa.l, T := wa.t, R := wa.r, B := wa.b
}

; Resize button: drag to resize (an outline follows, the pad is resized once
; when you let go), tap for the smallest size, hold for the full screen width.
ResizeBegin(mx, my) {
    global resizeStart, resizing, resizeGhost
    WinGetPos(&px, &py, &w, &h, pad)
    resizeStart := [mx, my, w, h, px, py], resizing := true
    if !resizeGhost {
        resizeGhost := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08000020")   ; no focus, click-through
        resizeGhost.BackColor := ACTIVE
        WinSetTransparent(60, resizeGhost)
    }
    resizeGhost.Show("NA x" px " y" py " w" w " h" h)
    SetTimer(ResizeHold, -600)
}

ResizeMove(mx, my) {
    if !resizing
        return
    if Abs(mx - resizeStart[1]) >= 8 || Abs(my - resizeStart[2]) >= 8
        SetTimer(ResizeHold, 0)                       ; moving: a drag, not a hold
    mw := MinPadSize()
    WinMove(resizeStart[5], resizeStart[6], Max(mw[1], resizeStart[3] + mx - resizeStart[1]),
        Max(mw[2], resizeStart[4] + my - resizeStart[2]), resizeGhost)
}

ResizeEnd(mx, my) {
    global resizing
    SetTimer(ResizeHold, 0)
    if !resizing                                      ; a hold already resized it
        return
    resizing := false
    WinGetPos(, , &w, &h, resizeGhost)
    resizeGhost.Hide()
    global padSquare := false                         ; sized by hand: the usual keyboard height
    IniWrite(0, iniFile, "Pad", "square")
    if Abs(mx - resizeStart[1]) < 8 && Abs(my - resizeStart[2]) < 8 {
        ; a tap: shrink to the smallest size, keeping the bottom-right corner in place
        mw := MinPadSize(), w := mw[1], h := mw[2]
        WinMove(resizeStart[5] + resizeStart[3] - w, resizeStart[6] + resizeStart[4] - h, w, h, pad)
    } else {
        WinMove(, , w, h, pad)
    }
    KeepPadOnScreen()
    PadLayout()
    DllCall("RedrawWindow", "ptr", pad.Hwnd, "ptr", 0, "ptr", 0, "uint", 0x185)   ; repaint everything, buttons too
    SavePadRect()
}

; Held still: the pad spans the screen's whole width and is made tall
; enough for square keys (but never more than half the screen), keeping the
; writing area's height and the pad's bottom edge.
ResizeHold() {
    global resizing, padSquare
    if !resizing
        return
    resizing := false
    resizeGhost.Hide()
    ink := writeRect.b - writeRect.t                  ; writing area height now
    WinGetPos(, &y, , &h, pad)
    bottom := y + h
    PadWorkArea(&L, &T, &R, &B)
    WinMove(L, y, R - L, h, pad)
    rc := Buffer(16), DllCall("GetClientRect", "ptr", pad.Hwnd, "ptr", rc)
    cw := NumGet(rc, 8, "int"), frame := h - NumGet(rc, 12, "int")
    padSquare := true
    IniWrite(1, iniFile, "Pad", "square")
    nh := Min((B - T) // 2, frame + padTopH + Max(ink, Round(PAD_MIN_INK * A_ScreenDPI / 96)) + SquareKbHeight(cw, A_ScreenDPI))   ; never over half the screen
    WinMove(L, Max(T, Min(bottom, B) - nh), R - L, nh, pad)
    KeepPadOnScreen()
    PadLayout()
    DllCall("RedrawWindow", "ptr", pad.Hwnd, "ptr", 0, "ptr", 0, "uint", 0x185)   ; repaint everything, buttons too
    SavePadRect()
}

SavePadRect() {
    global padW, padH, padX, padY
    WinGetPos(&x, &y, &w, &h, pad)
    padW := w, padH := h, padX := x, padY := y
    IniWrite(w, iniFile, "Pad", "w"), IniWrite(h, iniFile, "Pad", "h")
    IniWrite(x, iniFile, "Pad", "x"), IniWrite(y, iniFile, "Pad", "y")
}

; Pull the pad back onto the screen it is (mostly) on, so it can never get
; lost past an edge. Too big for the screen: shrink it.
KeepPadOnScreen() {
    if !pad
        return
    WinGetPos(&x, &y, &w, &h, pad)
    PadWorkArea(&L, &T, &R, &B)
    f := FitRect(x, y, w, h, {l: L, t: T, r: R, b: B}), nx := f[1], ny := f[2], nw := f[3], nh := f[4]
    if nx != x || ny != y || nw != w || nh != h {
        WinMove(nx, ny, nw, nh, pad)
        if nw != w || nh != h
            PadLayout()
    }
}

; shrink: back to the minimal view, if the bar was in it when the pad opened.
; Not when the pad was closed from the toolbar (Write / Keyboard): the toolbar
; you just used stays as it is.
HidePad(shrink := true) {
    global padVisible, kbDown, kbPopup
    TapLog("HidePad from: " PadCaller())
    SetTimer(DoRecognize, 0), DiscardInk()
    kbDown := 0, kbPopup := 0
    if pad
        pad.Hide()
    padVisible := false
    global padFieldSeen := false
    UpdateBarStates()
    if shrink && padPrevState = "tiny"
        SetBarState("tiny", false)                   ; pad closed: back to the minimal view
}

SwapPadMode(*) => SetPadMode(padMode = "write" ? "keys" : "write")

; The pad shows the handwriting area, PenBar's keyboard, or both ("both").
SetPadMode(m) {
    global padMode, kbWord, lastSingle
    padMode := m
    if m != "both"
        lastSingle := m
    IniWrite(m, iniFile, "Pad", "mode")
    SetLastTool(m)
    keys := (m = "keys")
    SetTimer(DoRecognize, 0), DiscardInk(), HideAlts()
    kbWord := ""
    swapBtn.icon.Text := Chr(IC[keys ? "write" : "keyboard"])        ; offers the other mode
    Tip(swapBtn, keys ? "Switch to handwriting" : "Switch to keyboard")
    kbPic.Visible := m != "write"
    PadFitMin()
    PadLayout()
    UpdateBarStates()
}

BuildPad() {
    global pad, padGrip, altBtns, inkPen, BTN_H, swapBtn, padMicBtn, spaceBtn, backBtn, tabBtn, enterBtn, padUndoBtn, padRedoBtn, padCopyBtn, padPasteBtn
    global clearBtn, closeBtn, padResizer, padTopH, padMinW
    global PAD_BTN_H := BarBtnH()                   ; the same shape as the bar's buttons
    barH := BTN_H, BTN_H := PAD_BTN_H
    pad := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08000000 +Border", "PenBar Pad")
    pad.BackColor := PAD_BG                         ; same dark theme as the keyboard
    pad.MarginX := 0, pad.MarginY := 0

    ; top row, always: [move][Dictate][write/keyboard] ... [close]
    SetIconFont(pad)
    padGrip := pad.AddText("x4 y4 w" ICON_W " h" BTN_H " Center +0x200 c" FG " Background" BTN, Chr(IC["move"]))
    padGrip.OnEvent("Click", PadGripClick)
    padMicBtn := MakeButton(pad, "mic",      "", "x0 y0", 0, DictateButton)
    swapBtn   := MakeButton(pad, "keyboard", "", "x0 y0", 0, SwapPadMode)
    padUndoBtn := MakeButton(pad, "undo",    "", "x0 y0", 0, SmartUndo)
    padRedoBtn := MakeButton(pad, "redo",    "", "x0 y0", 0, SmartRedo)
    padCopyBtn := MakeButton(pad, "copy",    "", "x0 y0", 0, KeysFn("^c"))
    padPasteBtn := MakeButton(pad, "paste",  "", "x0 y0", 0, KeysFn("^v"))
    closeBtn  := MakeButton(pad, "close",    "", "x0 y0", 0, (*) => (HidePad(), PadDismissed()))
    ; top row, otherwise: suggestions, or [Clear Ink][Palm Rejection]
    clearBtn  := MakeButton(pad, "clear", "", "x0 y0", 0, ClearPad)
    altBtns := []
    loop 3 {
        b := MakeButton(pad, "", "", "x0 y0", AltW(), AltFn(A_Index))
        ShowButton(b, false)
        altBtns.Push(b)
    }
    ; writing pad: keyboard keys in a column on the right, below close
    spaceBtn  := MakeButton(pad, "space", "", "x0 y0", 0, SpaceKey)
    backBtn   := MakeButton(pad, "back",  "", "x0 y0", 0, BackspaceKey)
    tabBtn    := MakeButton(pad, "tab",   "", "x0 y0", 0, KeysFn("{Tab}"))
    enterBtn  := MakeButton(pad, "enter", "", "x0 y0", 0, EnterKey)
    Tip(padGrip, "Move (drag)"), Tip(padMicBtn, "Dictate"), Tip(closeBtn, "Close")
    Tip(clearBtn, "Clear the ink, or delete the last word"), Tip(padUndoBtn, "Undo"), Tip(padRedoBtn, "Redo")
    Tip(padCopyBtn, "Copy"), Tip(padPasteBtn, "Paste")
    Tip(spaceBtn, "Space"), Tip(backBtn, "Backspace"), Tip(tabBtn, "Tab"), Tip(enterBtn, "Enter")
    padMinW := 340
    padTopH := Round((PAD_BTN_H + 8) * A_ScreenDPI / 96)
    pad.Show("Hide w800 h" (PAD_BTN_H + 8 + PAD_H))

    CreateInkPen()

    ; PenBar keyboard: a picture over the writing area (ignores input, so taps
    ; reach the pad), and a resize handle in the bottom-right corner on top.
    CreateKeyboard()
    BTN_H := PAD_BTN_H
    global resizeBtn := MakeButton(pad, "@resize", "", "x0 y0", 0, (*) => 0)   ; dragging it resizes (see OnMouse)
    padResizer := resizeBtn.icon
    Tip(resizeBtn, "Resize (drag), or tap for the smallest size")
    BTN_H := barH

    ; remembered size, never smaller than the minimum
    if padW != "" {
        mw := MinPadSize()
        WinMove(, , Max(Integer(padW), mw[1]), Max(Integer(padH), mw[2]), pad)
    }
    WinGetPos(, , &w, &h, pad)
    wa := padX = "" || padY = "" ? WorkArea() : MonitorAt(Integer(padX) + w // 2, Integer(padY) + h // 2).wa
    L := wa.l, T := wa.t, R := wa.r, B := wa.b
    x := (padX = "") ? L + (R - L - w) // 2 : Max(L, Min(Integer(padX), R - w))
    y := (padY = "") ? B - h - 12 : Max(T, Min(Integer(padY), B - h))
    PadLayout()
    pad.Show("NA x" x " y" y)
}

; Smallest pad: a usable writing / keyboard area below the top row.
MinPadSize() => PadMinSize(padMode, padTopH, Max(padMinW, PadRowMinW(1 + (padStyle = "separate") + padExtras.Length, ICON_W)), PAD_BTN_H, A_ScreenDPI, padKeySide = "left" || padKeySide = "right", kbHeightPct / 100)   ; lib\Util.ahk


; Grow the pad to the minimum size if needed, keeping it on screen.
PadFitMin() {
    WinGetPos(&x, &y, &w, &h, pad)
    mw := MinPadSize()
    if w >= mw[1] && h >= mw[2]
        return
    w := Max(w, mw[1]), h := Max(h, mw[2])
    PadWorkArea(&L, &T, &R, &B)
    WinMove(Max(L, Min(x, R - w)), Max(T, Min(y, B - h)), w, h, pad)
}

; The pad's buttons are the bar's buttons: the size chosen in Settings, square
; when the bar is vertical. Called after the bar is rebuilt.
BarBtnH() => Max(IsVertical() ? ICON_W : BarSize().h, barLabels ? LABEL_FONT * 2 : 0)     ; room for big labels
AltW() => Round(11 * LABEL_FONT)                  ; a suggestion's width
PadSyncSize() {
    global PAD_BTN_H, padTopH, kbLayoutKey, kbCacheSize
    static lastW := 0, lastFont := 0
    h := BarBtnH()
    if !pad || (PAD_BTN_H = h && lastW = ICON_W && lastFont = LABEL_FONT)
        return
    lastW := ICON_W, lastFont := LABEL_FONT, PAD_BTN_H := h
    padTopH := Round((PAD_BTN_H + 8) * A_ScreenDPI / 96)
    btns := [padMicBtn, swapBtn, padUndoBtn, padRedoBtn, padCopyBtn, padPasteBtn, closeBtn, clearBtn,
             spaceBtn, backBtn, tabBtn, enterBtn]
    for b in altBtns
        btns.Push(b)
    for b in btns {
        b.h := PAD_BTN_H
        if b.icon && !b.HasProp("draw")
            b.icon.SetFont("s" ICON_FONT)
        if b.label
            b.label.SetFont("s" LABEL_FONT)
        for c in b.ctrls
            (c = b.icon) ? c.Move(, , ICON_W, PAD_BTN_H) : c.Move(, , , PAD_BTN_H)
        if b.HasProp("draw")
            SetDrawn(b, b.active ? ACTIVE : BTN)
    }
    padGrip.SetFont("s" ICON_FONT), padGrip.Move(, , ICON_W, PAD_BTN_H)
    kbLayoutKey := "", kbCacheSize := ""             ; the keyboard's corner key is as wide as an icon
    PadFitMin()
    PadLayout()
}

; Top row: [move], then suggestions (+ Clear) or [Clear] ... [close]. Or the
; other way round, with Close at the left (Settings > Pad).
PadTopRow() {
    if !pad || !padCwL
        return
    step := ICON_W + 3
    ; Dictate, Undo, Redo, Copy and Paste are on the toolbar; Settings can put
    ; them here too. Separate panels: [switch].
    for b in [swapBtn, padMicBtn, padUndoBtn, padRedoBtn, padCopyBtn, padPasteBtn]
        b.icon.Visible := false
    row := [padGrip]
    if padStyle = "separate"
        row.Push(swapBtn.icon)
    for pair in [["mic", padMicBtn], ["undo", padUndoBtn], ["redo", padRedoBtn], ["copy", padCopyBtn], ["paste", padPasteBtn]]
        if InArray(padExtras, pair[1])
            row.Push(pair[2].icon)
    PlaceAt(c, i, fromLeft) => (c.Move(fromLeft ? 4 + (i - 1) * step : padCwL - 4 - ICON_W - (i - 1) * step, 4, ICON_W, PAD_BTN_H), c.Visible := true)
    for i, c in row
        PlaceAt(c, i, !padCloseLeft)
    PlaceAt(closeBtn.icon, 1, padCloseLeft)
    ; suggestions and Clear between them
    x := 4 + (padCloseLeft ? 1 : row.Length) * step + 6
    limit := padCwL - 4 - (padCloseLeft ? row.Length : 1) * step - 3
    hasAlts := curAlts.Length > 0
    for i, b in altBtns {
        if hasAlts && i <= curAlts.Length && x + AltW() <= limit - (ICON_W + clearBtn.lw + 3) {
            b.label.Move(x, 4, AltW()), b.label.Visible := true
            x += AltW() + 3
        } else {
            b.label.Visible := false
        }
    }
    showClear := hasAlts || kbWord != "" || hist.Length || (padMode != "keys" && (strokes.Length || curStroke))
    if showClear
        clearBtn.icon.Move(x, 4)
    ShowButton(clearBtn, showClear)
}

; Writing pad: Space, Backspace, Tab, Enter in a row along the bottom, on the
; same line as the resize button (bottom right), or down one side.
PadBottomRow() {
    row := [spaceBtn, backBtn, tabBtn, enterBtn]
    show := padMode = "write"
    for i, b in row {
        if show {
            p := PadKeyButtonPos(padKeySide, i, row.Length, padCwL, padChL, ICON_W, PAD_BTN_H)   ; lib\Util.ahk
            b.icon.Move(p[1], p[2], ICON_W, PAD_BTN_H)
        }
        ShowButton(b, show)
    }
}

; Resize button: fills the keyboard's bottom-right cell (the last row stops
; short of it), so it is always the size of a key and fits in place.
PlacePadResizer() {
    if !resizeBtn || (!kbCorner && padMode != "write")
        return
    s := 96 / A_ScreenDPI, c := kbCorner
    if padMode = "write" || KbOnTop() {               ; no keyboard there: bottom right, on the button row
        w := ICON_W, h := PAD_BTN_H, x := padCwL - 4 - w, y := padChL - 4 - h
    } else {
        x := Round((kbOrigin[1] + c.l) * s), y := Round((kbOrigin[2] + c.t) * s)
        w := Max(8, Round((c.r - c.l) * s)), h := Max(8, Round((c.b - c.t) * s))
    }
    if resizeBtn.h != h || !resizeBtn.HasProp("w") || resizeBtn.w != w
        resizeBtn.h := h, resizeBtn.w := w, SetDrawn(resizeBtn, resizeBtn.active ? ACTIVE : BTN)
    resizeBtn.icon.GetPos(&ox, &oy, &ow, &oh)
    if resizeBtn.icon.Visible && ox = x && oy = y && ow = w && oh = h
        return
    resizeBtn.icon.Move(x, y, w, h)
    resizeBtn.icon.Visible := true
    ; above the keyboard picture, so the keyboard (WS_CLIPSIBLINGS) never paints over it
    DllCall("SetWindowPos", "ptr", resizeBtn.icon.Hwnd, "ptr", 0, "int", 0, "int", 0, "int", 0, "int", 0, "uint", 0x13)
}

; Combined pad with the keyboard above the writing area?
KbOnTop() => padMode = "both" && padKeysTop

; Fit the rows, writing area / keyboard and resize handle to the pad's size.
PadLayout() {
    global writeRect, kbW, kbH, kbOrigin, kbBmp, padCwL
    rc := Buffer(16), pt := Buffer(8, 0)
    DllCall("GetClientRect", "ptr", pad.Hwnd, "ptr", rc)
    cw := NumGet(rc, 8, "int"), ch := NumGet(rc, 12, "int")
    s := 96 / A_ScreenDPI
    padCwL := Round(cw * s), chL := Round(ch * s)
    global padChL := chL
    ; "both": the keyboard height follows the width; the writing area gets the rest
    kbh := padMode = "both" ? PadKbHeight(cw, ch - padTopH, padSquare, A_ScreenDPI, kbHeightPct / 100) : ch - padTopH
    kbTop := KbOnTop() ? padTopH : ch - kbh, kbEnd := kbTop + kbh
    writeRect := {l: 0, t: KbOnTop() ? kbEnd : padTopH, r: cw, b: padMode != "both" || KbOnTop() ? ch : kbTop}   ; ink goes around the bottom buttons too
    global kbRect := {l: 0, t: kbTop, r: cw, b: kbEnd}
    PadTopRow(), PadBottomRow()
    kbPic.Move(0, Round(kbTop * s), padCwL, Round(kbEnd * s) - Round(kbTop * s))
    DllCall("GetClientRect", "ptr", kbPic.Hwnd, "ptr", rc)
    nw := NumGet(rc, 8, "int"), nh := NumGet(rc, 12, "int")
    DllCall("ClientToScreen", "ptr", kbPic.Hwnd, "ptr", pt)
    DllCall("ScreenToClient", "ptr", pad.Hwnd, "ptr", pt)
    kbOrigin := [NumGet(pt, 0, "int"), NumGet(pt, 4, "int")]
    if nw != kbW || nh != kbH || !kbBmp {
        kbW := nw, kbH := nh
        sdc := DllCall("GetDC", "ptr", 0, "ptr")
        newBmp := DllCall("CreateCompatibleBitmap", "ptr", sdc, "int", kbW, "int", kbH, "ptr")
        DllCall("ReleaseDC", "ptr", 0, "ptr", sdc)
        SendMessage(0x172, 0, newBmp, kbPic)             ; STM_SETIMAGE: the picture shows our bitmap
        if kbBmp
            DllCall("DeleteObject", "ptr", kbBmp)
        kbBmp := newBmp
        SetTimer(KbPrerender, -60)                       ; draw every keyboard screen ahead of time
    }
    if padMode != "keys"
        DiscardInk()
    RenderKeyboard()
    PlacePadResizer()
    DllCall("RedrawWindow", "ptr", pad.Hwnd, "ptr", 0, "ptr", 0, "uint", 0x181)   ; repaint, no extra erase
}

; ---- pen input -------------------------------------------------------------

PointerType(id) {
    t := 0
    DllCall("GetPointerType", "uint", id, "uint*", &t)
    return t                    ; 2 = touch, 3 = pen, 4 = mouse
}

OnPointer(wParam, lParam, msg, hwnd) {
    global penId, padDrag, lastInkTick, resizePtr
    if !pad
        return
    id := wParam & 0xFFFF
    ; Pen / finger on the top row (between buttons) or the move handle drags the
    ; pad. Done by hand: the system move loop doesn't follow a pen.
    if padDrag && id = padDrag.id {
        x := lParam << 48 >> 48, y := lParam << 32 >> 48
        if msg = 0x245 {
            WinMove(padDrag.wx + x - padDrag.x, padDrag.wy + y - padDrag.y, , , pad)
            KeepPadOnScreen()
            padDrag.lx := x, padDrag.ly := y
        } else if msg = 0x247 {
            PadDragEnd()
        }
        return 0
    }
    if msg = 0x246 && (hwnd = padGrip.Hwnd || (hwnd = pad.Hwnd && ScreenToPad(lParam)[2] < padTopH)) {
        t := PointerType(id)
        if t = 2 || t = 3 {
            WinGetPos(&wx, &wy, , , pad)
            padDrag := {id: id, x: lParam << 48 >> 48, y: lParam << 32 >> 48, wx: wx, wy: wy}
            return 0
        }
    }
    ; Pen / finger on the resize button. Handled here: a pen held still sends
    ; no mouse press until it is lifted, so a hold could not be seen otherwise.
    if padResizer && (hwnd = padResizer.Hwnd || (resizePtr && id = resizePtr)) {
        x := lParam << 48 >> 48, y := lParam << 32 >> 48
        if msg = 0x246 {
            t := PointerType(id)
            if t != 2 && t != 3
                return
            resizePtr := id
            ResizeBegin(x, y)
        } else if id = resizePtr {
            if msg = 0x245 {
                ResizeMove(x, y)
            } else if msg = 0x247 {
                resizePtr := 0
                ResizeEnd(x, y)
            }
        }
        return 0
    }
    if hwnd != pad.Hwnd {
        if padPress && id = padPress.id || msg = 0x246 && DragWindow(hwnd) = pad && (PointerType(id) = 2 || PointerType(id) = 3)
            return ButtonPointer(id, msg, hwnd, lParam << 48 >> 48, lParam << 32 >> 48)
        return
    }
    t := PointerType(id)
    if padMode = "keys"
        return KbPointer(id, t, msg, lParam)
    if padMode = "both" {       ; the keyboard part gets its own pointers
        if id = kbPtr
            return KbPointer(id, t, msg, lParam)
        if msg = 0x246 && InKbArea(ScreenToPad(lParam)) {
            ; a hand resting on the keys while writing is not typing
            if t = 2 && (penId || IsPalm(id) || A_TickCount - lastInkTick < 700)
                return 0
            return KbPointer(id, t, msg, lParam)
        }
    }
    if t != 3 && t != 2
        return
    if t = 3
        lastInkTick := A_TickCount  ; pen over (or on) the writing area
    ; Pen or finger both write. A resting palm (big contact) is ignored, and
    ; touches outside the writing area never reach it.
    if msg = 0x246 {            ; down
        p := ScreenToPad(lParam)
        if !InWriteArea(p)
            return              ; let the system handle it
        if !MayWrite(t = 2 ? "touch" : "pen", padPenOnly, t = 2 && IsPalm(id))   ; lib\TapRules.ahk
            return 0
        if penId {
            if t = 3 && penIsTouch
                CancelStroke()  ; the pen wins over a finger / palm stroke in progress
            else
                return 0
        }
        global penIsTouch := (t = 2)
        penId := id
        BeginStroke(p)
        return 0
    }
    if id != penId
        return 0
    if msg = 0x245 {            ; pen moved
        for p in PenHistory(id)
            AddPoint(p)
    } else {                    ; pen up
        for p in PenHistory(id)
            AddPoint(p)
        penId := 0
        EndStroke()
    }
    return 0
}

; A touch whose contact area is wider than about 1.8 cm is a palm, not a finger.
IsPalm(id) {
    buf := Buffer(160, 0)
    if !DllCall("GetPointerTouchInfo", "uint", id, "ptr", buf)
        return false
    if !(NumGet(buf, 100, "uint") & 0x1)            ; TOUCH_MASK_CONTACTAREA
        return false
    w := NumGet(buf, 112, "int") - NumGet(buf, 104, "int"), h := NumGet(buf, 116, "int") - NumGet(buf, 108, "int")
    return Max(w, h) > A_ScreenDPI / 2.54 * 1.8
}

; Drop the stroke being drawn (a palm or finger got there before the pen).
CancelStroke() {
    global curStroke, inkDC, penId
    curStroke := 0, penId := 0
    if inkDC
        DllCall("ReleaseDC", "ptr", pad.Hwnd, "ptr", inkDC), inkDC := 0
    DllCall("InvalidateRect", "ptr", pad.Hwnd, "ptr", 0, "int", 1)
    DllCall("UpdateWindow", "ptr", pad.Hwnd)
    RedrawInk()
}

RedrawInk() {
    dc := GetInkDC()
    DllCall("SelectObject", "ptr", dc, "ptr", inkPen)
    for st in strokes {
        DllCall("MoveToEx", "ptr", dc, "int", st[1][1], "int", st[1][2], "ptr", 0)
        for q in st
            DllCall("LineTo", "ptr", dc, "int", q[1], "int", q[2])
    }
    DllCall("ReleaseDC", "ptr", pad.Hwnd, "ptr", dc)
}

; Mouse on the move handle: the system moves the pad. Not after a pen / finger
; drag (that click comes from the same touch): two moves at once made the pad
; fly off the screen.
PadGripClick(*) {
    if padDrag || A_TickCount - padDragTick < 800
        return
    PostMessage(0xA1, 2, 0, , pad)
}

; The pad was dragged with the pen / a finger: remember where it is.
PadDragEnd() {
    global padDrag, padX, padY, padDragTick
    d := padDrag, padDrag := 0, padDragTick := A_TickCount
    if d && d.HasProp("lx") && PadDockAt(d.lx, d.ly)
        return
    KeepPadOnScreen()
    WinGetPos(&x, &y, , , pad)
    padX := x, padY := y
    IniWrite(x, iniFile, "Pad", "x"), IniWrite(y, iniFile, "Pad", "y")
}

; Dropped with the pointer at (or past) a screen edge: dock the pad there,
; like the toolbar. Top / bottom: the full width along that edge. Left /
; right: flush against it.
PadDockAt(mx, my) {
    PadWorkArea(&L, &T, &R, &B)
    WinGetPos(&x, &y, &w, &h, pad)
    r := PadDropRect(mx, my, {l: L, t: T, r: R, b: B}, 40 * A_ScreenDPI / 96, x, y, w, h)
    if !r
        return false
    WinMove(r[1], r[2], r[3], r[4], pad)
    KeepPadOnScreen()
    PadLayout()
    DllCall("RedrawWindow", "ptr", pad.Hwnd, "ptr", 0, "ptr", 0, "uint", 0x185)
    SavePadRect()
    return true
}

OnPointerLost(wParam, lParam, msg, hwnd) {
    global penId, resizePtr, padPress
    if padPress && (wParam & 0xFFFF) = padPress.id
        padPress := 0
    if resizePtr && (wParam & 0xFFFF) = resizePtr {   ; pen lost mid-resize: finish where it is
        resizePtr := 0
        CoordMode("Mouse", "Screen"), MouseGetPos(&mx, &my)
        ResizeEnd(mx, my)
    }
    if padDrag && (wParam & 0xFFFF) = padDrag.id
        PadDragEnd()
    if pad && hwnd = pad.Hwnd && penId && (wParam & 0xFFFF) = penId {
        penId := 0
        EndStroke()
    }
}

OnPointerActivate(wParam, lParam, msg, hwnd) {
    if (pad && hwnd = pad.Hwnd) || (bar && hwnd = bar.Hwnd)
        return 3                ; PA_NOACTIVATE
}

; All points since the last message, oldest first (keeps fast strokes smooth).
PenHistory(id) {
    pts := []
    info := Buffer(96, 0)
    if !DllCall("GetPointerInfo", "uint", id, "ptr", info)
        return pts
    n := Max(1, NumGet(info, 68, "uint"))
    buf := Buffer(96 * n, 0), cnt := n
    if !DllCall("GetPointerInfoHistory", "uint", id, "uint*", &cnt, "ptr", buf)
        buf := info, cnt := 1
    loop cnt {
        i := cnt - A_Index
        pts.Push(ScreenToPadXY(NumGet(buf, i * 96 + 32, "int"), NumGet(buf, i * 96 + 36, "int")))
    }
    return pts
}

OnMouse(wParam, lParam, msg, hwnd) {
    global mouseInk, resizing, resizeStart, padW, padH, resizeGhost
    if msg = 0x200 && TIPS.Has(hwnd)                 ; tooltips for the mouse only, not pen / touch hover
        && (DllCall("GetMessageExtraInfo", "ptr") & 0xFFFFFF00) != 0xFF515700
        TipHover(hwnd)
    ; Drag the corner to resize the pad: an outline follows the pointer, and the
    ; pad is resized once when you let go (no flicker while dragging).
    if padResizer && hwnd = padResizer.Hwnd {
        CoordMode("Mouse", "Screen"), MouseGetPos(&mx, &my)
        if msg = 0x201 || msg = 0x203 {
            DllCall("SetCapture", "ptr", hwnd)
            ResizeBegin(mx, my)
        } else if msg = 0x200 {
            ResizeMove(mx, my)
        } else if msg = 0x202 {
            DllCall("ReleaseCapture")
            ResizeEnd(mx, my)
        }
        return 0
    }
    if win := DragWindow(hwnd)
        return ButtonMouse(win, wParam, msg, hwnd)
    if !pad || hwnd != pad.Hwnd
        return
    x := lParam << 48 >> 48, y := lParam << 32 >> 48
    p := [x, y]
    if (DllCall("GetMessageExtraInfo", "ptr") & 0xFFFFFF00) = 0xFF515700
        return 0                ; generated by pen/touch: already handled
    ; press anywhere on the top row (between buttons) to drag the pad
    if (msg = 0x201 || msg = 0x203) && y < padTopH {
        PostMessage(0xA1, 2, 0, , pad)
        return 0
    }
    if padMode = "keys" || (padMode = "both" && !mouseInk && (kbMouse || ((msg = 0x201 || msg = 0x203) && InKbArea(p))))
        return KbOnMouse(msg, p)
    if (msg = 0x201 || msg = 0x203) && InWriteArea(p) {
        mouseInk := true
        DllCall("SetCapture", "ptr", pad.Hwnd)
        BeginStroke(p)
        return 0
    }
    if !mouseInk
        return
    if msg = 0x200 {
        AddPoint(p)
    } else if msg = 0x202 {
        AddPoint(p)
        mouseInk := false
        DllCall("ReleaseCapture")
        EndStroke()
    }
    return 0
}

; Any button moves the bar or pad it is on: a press that moves is a drag, one that
; doesn't is a tap, so buttons act when you let go. Not the keyboard's keys: they
; are one picture, where a slide types a word and holding Backspace repeats.
; DragWindow: the window that a press at hwnd can move, or 0. (The move handles
; and the resize button have their own ways.)
DragWindow(hwnd) {
    if bar && hwnd = bar.Hwnd                         ; between the buttons
        return bar
    c := GuiCtrlFromHwnd(hwnd)
    if !c || (bar && hwnd = barGrip.Hwnd) || (pad && hwnd = padGrip.Hwnd)
        return 0
    return (bar && c.Gui = bar) || (pad && c.Gui = pad) ? c.Gui : 0
}

; Tap a button: the same notification that Windows sends for a click.
ClickButton(win, hwnd) {
    if hwnd != win.Hwnd
        PostMessage(0x111, DllCall("GetDlgCtrlID", "ptr", hwnd), hwnd, , win)   ; WM_COMMAND, STN_CLICKED
}

ButtonMouse(win, wParam, msg, hwnd) {
    global dragPress
    if win = pad && (DllCall("GetMessageExtraInfo", "ptr") & 0xFFFFFF00) = 0xFF515700
        return 0                                      ; pen / finger on the pad: see ButtonPointer
    CoordMode("Mouse", "Screen"), MouseGetPos(&mx, &my)
    if msg = 0x201 || msg = 0x203 {
        WinGetPos(&wx, &wy, , , win)
        dragPress := {x: mx, y: my, wx: wx, wy: wy, moving: false}
        DllCall("SetCapture", "ptr", hwnd)
        return 0
    }
    if !(d := dragPress)
        return 0
    if msg = 0x200 && (wParam & 1) {
        if !d.moving && TapGesture(mx - d.x, my - d.y, A_ScreenDPI / 96) = "drag"
            d.moving := true, TipHide()
        if d.moving                                   ; by hand: the system move loop doesn't follow a pen
            DllCall("SetWindowPos", "ptr", win.Hwnd, "ptr", 0, "int", d.wx + mx - d.x, "int", d.wy + my - d.y,
                "int", 0, "int", 0, "uint", 0x15)     ; same size, order and focus
        return 0
    }
    dragPress := 0                                    ; let go (or that happened where we didn't see it)
    DllCall("ReleaseCapture")
    if d.moving
        OnExitMove(0, 0, 0x232, win.Hwnd)             ; dock, float or save the new place
    else if msg = 0x202
        ClickButton(win, hwnd)
    return 0
}

; Pen / finger on one of the pad's buttons, at (x, y) on the screen. Once it is
; a drag, OnPointer moves the pad as it does for the move handle.
ButtonPointer(id, msg, hwnd, x, y) {
    global padPress, padDrag
    if msg = 0x246 {
        WinGetPos(&wx, &wy, , , pad)
        padPress := {id: id, x: x, y: y, wx: wx, wy: wy}
    } else if msg = 0x245 {
        if TapGesture(x - padPress.x, y - padPress.y, A_ScreenDPI / 96) = "drag" {
            ; a hand resting on the buttons while writing moves nothing
            if PointerType(id) = 3 || !(penId || IsPalm(id) || A_TickCount - lastInkTick < 700)
                padDrag := padPress
            padPress := 0
        }
    } else {
        padPress := 0
        ClickButton(pad, hwnd)
    }
    return 0
}

ScreenToPad(lParam) => ScreenToPadXY(lParam << 48 >> 48, lParam << 32 >> 48)

ScreenToPadXY(x, y) {
    pt := Buffer(8)
    NumPut("int", x, "int", y, pt)
    DllCall("ScreenToClient", "ptr", pad.Hwnd, "ptr", pt)
    return [NumGet(pt, 0, "int"), NumGet(pt, 4, "int")]
}

InWriteArea(p) => p[1] >= writeRect.l && p[1] < writeRect.r && p[2] >= writeRect.t && p[2] < writeRect.b
InKbArea(p) => p[1] >= kbRect.l && p[1] < kbRect.r && p[2] >= kbRect.t && p[2] < kbRect.b

; ---- PenBar keyboard -----------------------------------------------------------

KB_ICONS := Map("dictate", "mic")                     ; a "dictate" key would get the bar's icon
kbKeyMap := LoadKeyMap()                              ; the user's own keys (ui\Actions.ahk)
KB_LAYOUTS := MyKbLayers()                            ; the keys of each screen (lib\Keyboard.ahk)

; Key: [kind, value, width, label, "dark"]. Kinds: char, back, tab, caps,
; enter, shift, page, ctrl, alt, win, fn, layer, emoji, space, send.
; Rows are 14 units wide, laid out like a real QWERTY keyboard: Esc top left,
; Backspace ending row 2, Enter ending row 3, emoji in the corner above the
; resize button, z half a key in from a. Letters / symbols are light, the
; rest dark. (Dictate, Undo and Redo are on the pad's top bar.)


CreateKeyboard() {
    global kbPic, kbDC
    ; +0xE = SS_BITMAP, +0x04000000 = WS_CLIPSIBLINGS (don't paint over the resize handle)
    kbPic := pad.AddPicture("x0 y0 w10 h10 Hidden +0xE +0x04000000")
    sdc := DllCall("GetDC", "ptr", 0, "ptr")
    kbDC := DllCall("CreateCompatibleDC", "ptr", sdc, "ptr")
    DllCall("ReleaseDC", "ptr", 0, "ptr", sdc)
}

; Work out key rectangles for the current layer and size (keyboard-local pixels).
LayoutKeys() {
    global kbKeys, kbLayoutKey, kbCenters, kbTemplates
    key := kbLayer "|" kbW "|" kbH "|" KbOnTop()
    if kbLayoutKey = key && kbKeys.Length               ; keep the same key objects between redraws
        return
    kbLayoutKey := key
    kbKeys := []
    lay := KbKeyRects(KbShownRows(KB_LAYOUTS[kbLayer], kbLayer, kbNumberRow), kbW, kbH, KbGap(A_ScreenDPI), KbOnTop() ? 0 : Round(ICON_W * A_ScreenDPI / 96))
    kbKeys := KbShapeKeys(lay.keys, kbW, kbShape, KbGap(A_ScreenDPI), lay.corner)
    if kbLayer = "abc" && !kbNumberRow
        KbAddDigits(kbKeys)
    ; the resize button sits in the bottom row's corner cell, as wide as the move button
    global kbCorner := lay.corner
    if kbLayer = "abc"                                   ; letter centres for swipe typing
        kbCenters := KbLetterCenters(kbKeys), kbTemplates := Map()
}

KbKeyOn(key) {
    switch key.k {
        case "shift": return kbShift
        case "caps":  return kbCaps
        case "ctrl", "alt", "win", "fn": return kbMods[key.k]
        case "dictate": return DictationOn()
    }
    return false
}

; Letters are capitals when exactly one of Shift / Caps Lock is on.
KbSt() => {layer: kbLayer, shift: kbShift, caps: kbCaps, fn: kbMods["fn"], clear: kbShiftClear, turkish: kbLayoutName = "turkish", auto: kbAuto, mods: KbModsActive()}
KbUpper() => KbIsUpper(KbSt())

; Shift also brings up the symbols on the number / punctuation keys (Shift+2 = @).

KbFnKey(key) => KbIsFnKey(key, KbSt())

KbLabel(key) => KbKeyLabel(key, KbSt())

DrawKey(dc, l, t, r, b, color, label, rc, rad, winLogo := false, hint := "") {
    static smallFont := 0, smallFor := 0
    br := DllCall("CreateSolidBrush", "uint", color, "ptr")
    ob := DllCall("SelectObject", "ptr", dc, "ptr", br, "ptr")
    DllCall("RoundRect", "ptr", dc, "int", l, "int", t, "int", r + 1, "int", b + 1, "int", rad, "int", rad)
    DllCall("SelectObject", "ptr", dc, "ptr", ob), DllCall("DeleteObject", "ptr", br)
    if winLogo {                                     ; the Windows logo: four squares
        sz := Round(Min(r - l, b - t) * 0.36), half := sz // 2      ; four squares, 1 px apart
        x0 := (l + r) // 2 - half, y0 := (t + b) // 2 - half
        wb := DllCall("CreateSolidBrush", "uint", ThemeBGR(FG), "ptr")
        for q in [[0, 0], [1, 0], [0, 1], [1, 1]] {
            qx := x0 + q[1] * (half + 1), qy := y0 + q[2] * (half + 1)
            NumPut("int", qx, "int", qy, "int", qx + half, "int", qy + half, rc)
            DllCall("FillRect", "ptr", dc, "ptr", rc, "ptr", wb)
        }
        DllCall("DeleteObject", "ptr", wb)
        return
    }
    kh := b - t, kw := r - l
    if hint = "" {
        NumPut("int", l, "int", t, "int", r, "int", b, rc)
        small := 0, sz := Buffer(8, 0)
        DllCall("GetTextExtentPoint32W", "ptr", dc, "str", label, "int", StrLen(label), "ptr", sz)
        tw := NumGet(sz, 0, "int"), room := kw - Max(4, kw // 8)
        if StrLen(label) > 1 && tw > room {          ; too wide for the key ("Home"): a smaller copy of the font
            lf := Buffer(92, 0)
            DllCall("GetObjectW", "ptr", DllCall("GetCurrentObject", "ptr", dc, "uint", 6, "ptr"), "int", 92, "ptr", lf)
            NumPut("int", Round(NumGet(lf, 0, "int") * room / tw), lf, 0)                    ; LOGFONT.lfHeight
            small := DllCall("CreateFontIndirectW", "ptr", lf, "ptr")
            of := DllCall("SelectObject", "ptr", dc, "ptr", small, "ptr")
        }
        DllCall("DrawTextW", "ptr", dc, "str", label, "int", -1, "ptr", rc, "uint", 0x825)   ; centred, no "&" underline
        if small
            DllCall("SelectObject", "ptr", dc, "ptr", of), DllCall("DeleteObject", "ptr", small)
        return
    }
    ; key with a symbol hint: main label nudged down-left, hint top-right
    NumPut("int", l, "int", t + Round(kh * 0.14), "int", r - Round(kw * 0.12), "int", b, rc)
    DllCall("DrawTextW", "ptr", dc, "str", label, "int", -1, "ptr", rc, "uint", 0x825)
    if smallFor != kh {
        if smallFont
            DllCall("DeleteObject", "ptr", smallFont)
        smallFont := DllCall("CreateFontW", "int", -Round(kh * 0.34), "int", 0, "int", 0, "int", 0, "int", 400,
            "uint", 0, "uint", 0, "uint", 0, "uint", 1, "uint", 0, "uint", 0, "uint", 5, "uint", 0, "str", "Segoe UI", "ptr")
        smallFor := kh
    }
    of := DllCall("SelectObject", "ptr", dc, "ptr", smallFont, "ptr")
    DllCall("SetTextColor", "ptr", dc, "uint", ThemeBGR(KEY_HINT))
    NumPut("int", l, "int", t + 1, "int", r - Round(kw * 0.1), "int", b, rc)
    DllCall("DrawTextW", "ptr", dc, "str", hint, "int", -1, "ptr", rc, "uint", 0x802)        ; top-right
    DllCall("SetTextColor", "ptr", dc, "uint", ThemeBGR(FG))
    DllCall("SelectObject", "ptr", dc, "ptr", of)
}

KbHint(k) => KbKeyHint(k, KbSt(), kbHints)

KbStateKey() => kbLayer "|" KbUpper() "|" kbShift "|" kbCaps "|" kbMods["ctrl"] kbMods["alt"] kbMods["win"] kbMods["fn"] "|" DictationOn()

KbFont(dc) {
    keyH := kbKeys[1].b - kbKeys[1].t
    font := DllCall("CreateFontW", "int", -Round(Min(keyH * 0.45, (kbKeys[1].r - kbKeys[1].l) * 0.5) * kbTextPct / 100), "int", 0, "int", 0,
        "int", 0, "int", 400, "uint", 0, "uint", 0, "uint", 0, "uint", 1, "uint", 0, "uint", 0, "uint", 5, "uint", 0,
        "str", "Segoe UI Symbol", "ptr")
    DllCall("SetBkMode", "ptr", dc, "int", 1)
    DllCall("SetTextColor", "ptr", dc, "uint", ThemeBGR(FG))
    DllCall("SelectObject", "ptr", dc, "ptr", DllCall("GetStockObject", "int", 8, "ptr"))   ; NULL_PEN
    return font
}

; The keyboard without a pressed key, for the current screen / Shift / Ctrl...
; Drawn once and kept, so switching screens and typing are instant.
KbBase() {
    global kbCache, kbCacheSize
    size := kbW "x" kbH "x" KbOnTop()
    if kbCacheSize != size {
        for k, hbm in kbCache
            DllCall("DeleteObject", "ptr", hbm)
        kbCache := Map(), kbCacheSize := size
    }
    key := KbStateKey()
    if kbCache.Has(key)
        return kbCache[key]
    sdc := DllCall("GetDC", "ptr", 0, "ptr")
    hbm := DllCall("CreateCompatibleBitmap", "ptr", sdc, "int", kbW, "int", kbH, "ptr")
    DllCall("ReleaseDC", "ptr", 0, "ptr", sdc)
    dc := DllCall("CreateCompatibleDC", "ptr", 0, "ptr")
    ob := DllCall("SelectObject", "ptr", dc, "ptr", hbm, "ptr")
    rc := Buffer(16)
    NumPut("int", 0, "int", 0, "int", kbW, "int", kbH, rc)
    bg := DllCall("CreateSolidBrush", "uint", ThemeBGR(PAD_BG), "ptr")
    DllCall("FillRect", "ptr", dc, "ptr", rc, "ptr", bg), DllCall("DeleteObject", "ptr", bg)
    font := KbFont(dc)
    of := DllCall("SelectObject", "ptr", dc, "ptr", font, "ptr")
    rad := Round(8 * A_ScreenDPI / 96)
    for k in kbKeys
        DrawKbKey(dc, k, KbKeyOn(k) ? ThemeBGR(ACTIVE) : ThemeBGR((k.k = "char" || k.k = "send" || k.k = "act") && !k.dark ? KEY_BG : KEY_DARK), rc, rad)
    DllCall("SelectObject", "ptr", dc, "ptr", of), DllCall("DeleteObject", "ptr", font)
    DllCall("SelectObject", "ptr", dc, "ptr", ob), DllCall("DeleteDC", "ptr", dc)
    return kbCache[key] := hbm
}

; Draw every main keyboard screen ahead of time.
KbPrerender() {
    global kbLayer, kbShift, kbCaps
    if !kbBmp
        return
    saved := [kbLayer, kbShift, kbCaps]
    for st in [["abc", 0, 0], ["abc", 1, 0], ["abc", 0, 1], ["sym", 0, 0], ["sym2", 0, 0]] {
        kbLayer := st[1], kbShift := st[2], kbCaps := st[3]
        LayoutKeys(), KbBase()
    }
    kbLayer := saved[1], kbShift := saved[2], kbCaps := saved[3]
    LayoutKeys()
}

RenderKeyboard() {
    if !kbPic || !kbBmp || padMode = "write"
        return
    LayoutKeys()
    PlacePadResizer()                                    ; its cell can differ between screens
    base := KbBase()
    src := DllCall("CreateCompatibleDC", "ptr", 0, "ptr")
    os := DllCall("SelectObject", "ptr", src, "ptr", base, "ptr")
    ob := DllCall("SelectObject", "ptr", kbDC, "ptr", kbBmp, "ptr")
    DllCall("BitBlt", "ptr", kbDC, "int", 0, "int", 0, "int", kbW, "int", kbH, "ptr", src, "int", 0, "int", 0, "uint", 0xCC0020)
    DllCall("SelectObject", "ptr", src, "ptr", os), DllCall("DeleteDC", "ptr", src)
    if (kbDown && !kbPopup) || kbPopup {                 ; pressed key / accents on top
        rc := Buffer(16), rad := Round(8 * A_ScreenDPI / 96)
        font := KbFont(kbDC)
        of := DllCall("SelectObject", "ptr", kbDC, "ptr", font, "ptr")
        if kbDown && !kbPopup
            DrawKbKey(kbDC, kbDown, ThemeBGR(BTN_HIT), rc, rad)
        if kbPopup
            for i, pk in kbPopup.keys
                DrawKey(kbDC, pk.l, pk.t, pk.r, pk.b, i = kbPopup.sel ? ThemeBGR(ACTIVE) : ThemeBGR(KEY_POPUP), pk.ch, rc, rad)
        DllCall("SelectObject", "ptr", kbDC, "ptr", of), DllCall("DeleteObject", "ptr", font)
    }
    global kbShownDown := kbPopup ? 0 : kbDown
    ; straight to the screen: no invalidate / erase, so no flicker
    dc := DllCall("GetDC", "ptr", kbPic.Hwnd, "ptr")
    DllCall("BitBlt", "ptr", dc, "int", 0, "int", 0, "int", kbW, "int", kbH, "ptr", kbDC, "int", 0, "int", 0, "uint", 0xCC0020)
    DllCall("ReleaseDC", "ptr", kbPic.Hwnd, "ptr", dc)
    DllCall("SelectObject", "ptr", kbDC, "ptr", ob)
}

; Show a key press by redrawing only the key(s) that changed (fast).
KbShowPressed() {
    global kbShownDown
    if kbShownDown = kbDown || !kbBmp || padMode = "write"
        return
    keys := []
    if kbShownDown
        keys.Push(kbShownDown)
    if kbDown
        keys.Push(kbDown)
    kbShownDown := kbDown
    base := KbBase()
    src := DllCall("CreateCompatibleDC", "ptr", 0, "ptr")
    os := DllCall("SelectObject", "ptr", src, "ptr", base, "ptr")
    ob := DllCall("SelectObject", "ptr", kbDC, "ptr", kbBmp, "ptr")
    font := KbFont(kbDC)
    of := DllCall("SelectObject", "ptr", kbDC, "ptr", font, "ptr")
    rc := Buffer(16), rad := Round(8 * A_ScreenDPI / 96)
    for k in keys {
        DllCall("BitBlt", "ptr", kbDC, "int", k.l - 1, "int", k.t - 1, "int", k.r - k.l + 3, "int", k.b - k.t + 3,
            "ptr", src, "int", k.l - 1, "int", k.t - 1, "uint", 0xCC0020)
        if k = kbDown
            DrawKbKey(kbDC, k, ThemeBGR(BTN_HIT), rc, rad)
    }
    DllCall("SelectObject", "ptr", kbDC, "ptr", of), DllCall("DeleteObject", "ptr", font)
    DllCall("SelectObject", "ptr", src, "ptr", os), DllCall("DeleteDC", "ptr", src)
    dc := DllCall("GetDC", "ptr", kbPic.Hwnd, "ptr")
    for k in keys
        DllCall("BitBlt", "ptr", dc, "int", k.l - 1, "int", k.t - 1, "int", k.r - k.l + 3, "int", k.b - k.t + 3,
            "ptr", kbDC, "int", k.l - 1, "int", k.t - 1, "uint", 0xCC0020)
    DllCall("ReleaseDC", "ptr", kbPic.Hwnd, "ptr", dc)
    DllCall("SelectObject", "ptr", kbDC, "ptr", ob)
}

KbLocal(p) => [p[1] - kbOrigin[1], p[2] - kbOrigin[2]]

KbHit(p) => KbKeyAt(kbKeys, KbLocal(p))

; Draw a keyboard key (Dictate / Undo / Redo get the bar's icons).
DrawKbKey(dc, k, color, rc, rad) {
    if KB_ICONS.Has(k.k) {                       ; Dictate / Undo / Redo: the bar's icons
        static iconFont := 0, iconFor := 0
        sz := Round(Min(k.b - k.t, k.r - k.l) * 0.42)
        if iconFor != sz {
            if iconFont
                DllCall("DeleteObject", "ptr", iconFont)
            for face in ["Segoe Fluent Icons", "Segoe MDL2 Assets"]
                if iconFont := DllCall("CreateFontW", "int", -sz, "int", 0, "int", 0, "int", 0, "int", 400, "uint", 0,
                        "uint", 0, "uint", 0, "uint", 1, "uint", 0, "uint", 0, "uint", 5, "uint", 0, "str", face, "ptr")
                    break
            iconFor := sz
        }
        of := DllCall("SelectObject", "ptr", dc, "ptr", iconFont, "ptr")
        DrawKey(dc, k.l, k.t, k.r, k.b, color, Chr(IC[KB_ICONS[k.k]]), rc, rad)
        DllCall("SelectObject", "ptr", dc, "ptr", of)
        return
    }
    DrawKey(dc, k.l, k.t, k.r, k.b, color, KbLabel(k), rc, rad, k.k = "win", KbHint(k))
}

OverResizer(p) {
    padResizer.GetPos(&x, &y, &w, &h)
    k := A_ScreenDPI / 96
    return padResizer.Visible && p[1] >= x * k && p[1] < (x + w) * k && p[2] >= y * k && p[2] < (y + h) * k
}

; Pointer / mouse handlers only queue the event and return at once, so quick
; taps (double letters) are never dropped while a key is being typed.
KbPointer(id, t, msg, lParam) {
    global kbPtr
    if t != 2 && t != 3
        return
    if msg = 0x246 {                                  ; finger / pen down
        if kbPtr
            return 0                                  ; one key at a time
        p := ScreenToPad(lParam)
        if !InKbArea(p) || OverResizer(p)
            return
        kbPtr := id
        KbEnqueue("down", [p])
        return 0
    }
    if id != kbPtr
        return 0
    if msg = 0x245 {
        KbEnqueue("move", PenHistory(id))
    } else {
        kbPtr := 0
        KbEnqueue("move", PenHistory(id))
        KbEnqueue("up", [])
    }
    return 0
}

KbOnMouse(msg, p) {
    global kbMouse
    if (msg = 0x201 || msg = 0x203) && InKbArea(p) && !OverResizer(p) {
        kbMouse := true
        DllCall("SetCapture", "ptr", pad.Hwnd)
        KbEnqueue("down", [p])
        return 0
    }
    if !kbMouse
        return
    if msg = 0x200 {
        KbEnqueue("move", [p])
    } else if msg = 0x202 {
        kbMouse := false
        DllCall("ReleaseCapture")
        KbEnqueue("up", [])
    }
    return 0
}

KbEnqueue(kind, pts) {
    kbQueue.Push([kind, pts])
    SetTimer(KbProcess, -1)
}

KbProcess() {
    while kbQueue.Length {
        e := kbQueue.RemoveAt(1)
        if e[1] = "down" {
            KbOnDown(e[2][1])
        } else if e[1] = "move" {
            for p in e[2]
                KbOnMove(p)
        } else {
            KbOnUp()
        }
    }
}

KbOnDown(p) {
    global kbDown, kbPath, kbSwiping, kbPopup, kbShift, kbWord
    kbPath := [KbLocal(p)], kbSwiping := false, kbPopup := 0
    if padMode = "both" && strokes.Length && !curStroke {
        SetTimer(DoRecognize, 0)                      ; type the handwriting first, so text stays in order
        DoRecognize()
    }
    kbDown := KbHit(p)
    KbShowPressed()
    if kbDown && kbDown.k = "back" && kbShiftClear && kbLayer = "abc" && kbShift > 0 {   ; Shift + Backspace: clear everything
        kbShift := 0, kbWord := ""
        EnsureTarget(), ForgetHist()
        Out("^a{Delete}")
        HideAlts(), RenderKeyboard()
    } else if kbDown && kbDown.k = "back" {           ; backspace acts on press and repeats
        KbBackspace()
        SetTimer(KbRepeat, -450)
    } else if kbDown && kbDown.k = "char" && KbHasAlts(kbDown) {
        SetTimer(KbLongPress, -kbHoldMs)              ; hold for accents
    }
}

KbOnMove(p) {
    global kbDown, kbSwiping, kbPopup
    lp := KbLocal(p)
    prev := kbPath[-1]
    kbPath.Push(lp)
    if kbPopup {                                      ; choosing an accent
        ; slide along the strip to pick; slide well away from it to cancel
        sel := KbPopupPick(kbPopup.keys, lp)
        if sel != kbPopup.sel
            kbPopup.sel := sel, RenderKeyboard()
        return
    }
    if kbSwiping {
        DrawTrail(prev, lp)
        return
    }
    if Dist(kbPath[1], lp) > KeyUnit() * 0.25
        SetTimer(KbLongPress, 0)                      ; moving: not a hold
    ; Starting on a letter and sliding about a key's width: swipe typing.
    if kbLayer = "abc" && kbDown && kbDown.k = "char" && kbDown.v ~= "^[a-z]$" && PathLength(kbPath) > KeyUnit() * 0.6 {
        kbSwiping := true, kbDown := 0
        SetTimer(KbRepeat, 0)
        RenderKeyboard()
        loop kbPath.Length - 1
            DrawTrail(kbPath[A_Index], kbPath[A_Index + 1])
        return
    }
    k := KbHit(p)
    if k != kbDown {
        kbDown := k
        SetTimer(KbRepeat, 0)
        KbShowPressed()
    }
}

KbOnUp() {
    global kbDown, kbSwiping, kbPopup
    SetTimer(KbRepeat, 0), SetTimer(KbLongPress, 0)
    if kbPopup {
        c := kbPopup.sel ? kbPopup.keys[kbPopup.sel].ch : ""
        kbPopup := 0, kbDown := 0
        if c != ""
            KbTypeChar(c)
        RenderKeyboard()
        return
    }
    key := kbDown, kbDown := 0
    if kbSwiping {
        kbSwiping := false
        RenderKeyboard()
        SwipeType(kbPath)
        return
    }
    before := KbStateKey()
    if key && key.k != "back"
        KbPress(key)
    if KbStateKey() != before
        RenderKeyboard()        ; screen / Shift / Caps / Ctrl changed: whole keyboard
    else
        KbShowPressed()         ; otherwise just un-press the key
}

; Held a key: show its alternatives above it; slide to one and lift to type it.
KbLongPress() {
    global kbPopup
    if !kbDown || kbSwiping || kbDown.k != "char" || !KbHasAlts(kbDown)
        return
    ; the plain letter comes first, right above your finger, so a hold that
    ; changes nothing still types the normal letter
    chars := KbAltChars(kbDown.v, KbUpper(), kbDown.HasProp("digit") ? kbDown.digit : "", kbLayoutName = "turkish")
    kbPopup := {keys: KbPopupKeys(kbDown, chars, kbW), sel: 1}
    RenderKeyboard()
}

KbRepeat() {
    if kbDown && kbDown.k = "back" {
        KbBackspace()
        SetTimer(KbRepeat, -70)
    }
}

KbBackspace() {
    global kbWord
    if KbModsActive()
        return SendWithMods("{Backspace}")
    BackspaceKey()
    if kbWord != "" {
        kbWord := SubStr(kbWord, 1, -1)
        ShowCompletions()
    }
}

KbModsActive() => kbMods["ctrl"] || kbMods["alt"] || kbMods["win"]

; Ctrl / Alt / Win are sticky: tap one, then the next key is sent with it.
; shift: Shift goes with it too (not for a character, which is already the
; shifted one; a number is sent as its key, see KbTypeChar).
SendWithMods(keyStr, shift := false) {
    pre := KbModPrefix(kbMods) (shift ? "+" : "")
    EnsureTarget(), ForgetHist()
    Out(pre keyStr)
    kbMods["ctrl"] := false, kbMods["alt"] := false, kbMods["win"] := false
    KbShiftUsed()
}

; Shift was for one key. On the F keys and arrows screen it stays on until it
; is tapped again, so Shift + arrows can select more than one character.
KbShiftUsed() {
    global kbShift
    if kbShift = 1 && kbLayer != "sym2"
        kbShift := 0
}

KbTypeChar(c) {
    global kbWord, kbShift
    if KbModsActive() {
        ; A number in a shortcut is the number key itself, whatever Shift types
        ; there in this Windows keyboard layout: Ctrl+Shift+2 is not Ctrl+@.
        if c ~= "^[0-9]$"
            return SendWithMods("{vk3" c "}", kbShift > 0)
        return SendWithMods("{" c "}")
    }
    if HistValid() && PunctAttaches(c, hist, autoSpace) && !hist[-1].HasProp("typed") {
        InsertText(c)                                 ; after a swiped, picked or handwritten word: "hello. "
        kbWord := ""
        KbShiftUsed(), HideAlts()
        return
    }
    TypeChar(c)
    done := kbWord, kbWord := KbWordAfter(kbWord, c)
    if kbWord = ""
        LearnWord(done)
    KbShiftUsed()
    ShowCompletions()
}

KbPress(key) {
    global kbShift, kbLastShift, kbLayer, kbWord, kbCaps, kbAuto
    if kbAuto && !HistValid()                         ; the cursor has moved since that sentence ended
        kbAuto := false
    mods := KbModsActive(), shifted := kbShift > 0
    switch key.k {
        case "char":
            if KbFnKey(key) {                         ; Fn + number row: F1..F12
                kbMods["fn"] := false
                SendWithMods("{F" KB_FN_KEYS[key.v] "}", shifted)
                kbWord := ""
                HideAlts()
                return
            }
            KbTypeChar(KbKeyChar(key, KbSt()))
        case "act":                                   ; a key of the user's own
            RunAction(key.v)
            KbShiftUsed()
        case "send":                                  ; F keys, arrows, Home / End...
            SendWithMods(key.v, shifted)
            HideAlts()
        case "shift":
            ; tap = next letter flips case, double-tap = Caps Lock on
            if kbAuto && kbLayer = "abc" {            ; no capital here after all
                kbAuto := false
                return
            }
            r := kbLayer = "abc" ? KbShiftTap(kbShift, kbCaps, kbLastShift, A_TickCount) : [!kbShift, kbCaps]
            kbShift := r[1], kbCaps := r[2], kbLastShift := A_TickCount
        case "caps":
            kbCaps := !kbCaps, kbShift := 0
        case "page":
            kbLayer := (kbLayer = "sym") ? "sym2" : "sym", kbShift := 0
        case "dictate":
            DictateButton()
        case "undo":
            SmartUndo()
            kbWord := ""
        case "redo":
            SmartRedo()
        case "space", "enter", "tab":
            LearnWord(kbWord)
            if mods || (shifted && key.k != "space") {   ; Shift+Enter: a new line in a chat; Shift+Tab: back
                SendWithMods("{" key.k "}", shifted)
            } else if key.k = "space" {
                SpaceKey()
            } else if key.k = "enter" {
                EnterKey()
            } else {
                EnsureTarget(), ForgetHist()
                Out("{Tab}")
            }
            kbWord := ""
            HideAlts()
        case "layer":
            kbLayer := key.v, kbShift := 0
        case "emoji":
            EnsureTarget()
            Out("#.")                                ; Windows emoji panel
        case "ctrl", "alt", "fn":
            kbMods[key.k] := !kbMods[key.k]
        case "win":
            if kbMods["win"] && !kbMods["ctrl"] && !kbMods["alt"] {
                kbMods["win"] := false                ; Win tapped twice: open Start
                EnsureTarget()
                Out("{LWin}")
            } else {
                kbMods["win"] := !kbMods["win"]
            }
    }
}

; Type one character from the keyboard (tracked so Undo can remove it).
TypeChar(c) {
    global hist, kbWord, redoStack
    EnsureTarget()
    if !HistValid()
        hist := [], kbWord := ""
    OutText(c)
    HistAddTyped(hist, c), redoStack := []        ; joins the word it belongs to (lib\History.ahk)
    MarkHist()
}

; ---- word list, suggestions and swipe typing (lib\Words.ahk) -----------------

; While typing a word on the keyboard, offer up to 3 completions.
ShowCompletions() {
    global curAlts, altMode
    if StrReplace(kbWord, "'") = "" {
        HideAlts()
        return
    }
    curAlts := Completions(WORDS, kbWord, altBtns.Length, WORD_KEYS, wordLang), altMode := "complete"
    ShowAlts()
}

; Clear button: drop the ink not yet typed. With no ink, delete the word
; being typed on the keyboard, or else the last word typed (handwritten,
; swiped or typed) - Redo brings it back.
ClearPad(*) {
    global kbWord
    hadInk := strokes.Length || curStroke
    SetTimer(DoRecognize, 0), DiscardInk()
    if !hadInk {
        EnsureTarget()
        if !HistValid()                             ; the cursor has moved: never delete what is there now
            kbWord := ""
        if kbWord != "" {
            n := StrLen(kbWord), kbWord := ""
            Out("{Backspace " n "}")
            HistTrimTyped(hist, n)
        } else if hist.Length && HistValid() {
            SmartUndo()
        }
    }
    HideAlts()
}

; Replace the half-typed word with the tapped completion (plus a space).
CompletionPick(i) {
    global kbWord, hist
    w := curAlts[i]
    EnsureTarget()
    if !HistValid()                                 ; the cursor has moved: the word isn't there any more
        return ForgetHist()
    n := StrLen(kbWord)
    if n
        Out("{Backspace " n "}")
    HistTrimTyped(hist, n)
    kbWord := ""
    InsertText(w)
    HideAlts()
}


; Turn a swipe into a word: compare it with the ideal swipe of every word that
; starts and ends near the right keys, favouring common words. Instant: no delay.
SwipeType(path) {
    global curAlts, altMode, kbShift, kbWord
    best := SwipeGuesses(path)
    if !best.Length
        return
    cap := kbShift > 0 || kbAuto
    if kbShift = 1
        kbShift := 0
    kbWord := ""
    InsertText(kbCaps ? StrUpper(best[1]) : DisplayWord(best[1], cap, wordLang))
    curAlts := []
    loop best.Length - 1
        curAlts.Push(DisplayWord(best[A_Index + 1], cap, wordLang))
    altMode := "swipe"
    ShowAlts()
    RenderKeyboard()
}

; Width of a letter key (keyboard pixels).
KeyUnit() {
    for k in kbKeys
        if k.k = "char"
            return k.r - k.l
    return 50
}

; Best four words for a swipe path (keyboard-local points), best first.
SwipeGuesses(path) => SwipeRank(path, WORDS, kbCenters, KeyUnit(), kbTemplates)

DrawTrail(a, b) {
    dc := DllCall("GetDC", "ptr", kbPic.Hwnd, "ptr")
    pen := DllCall("CreatePen", "int", 0, "int", Max(4, Round(7 * A_ScreenDPI / 96)), "uint", 0xF0B060, "ptr")
    op := DllCall("SelectObject", "ptr", dc, "ptr", pen, "ptr")
    DllCall("MoveToEx", "ptr", dc, "int", Round(a[1]), "int", Round(a[2]), "ptr", 0)
    DllCall("LineTo", "ptr", dc, "int", Round(b[1]), "int", Round(b[2]))
    DllCall("SelectObject", "ptr", dc, "ptr", op), DllCall("DeleteObject", "ptr", pen)
    DllCall("ReleaseDC", "ptr", kbPic.Hwnd, "ptr", dc)
}

; ---- strokes ---------------------------------------------------------------

; Where ink is drawn: the writing area plus the top bar above it, around
; (never over) the top bar's buttons. Strokes start only in the writing area.
GetInkDC() {
    dc := DllCall("GetDCEx", "ptr", pad.Hwnd, "ptr", 0, "uint", 0x2 | 0x8, "ptr")   ; DCX_CACHE | DCX_CLIPCHILDREN
    DllCall("IntersectClipRect", "ptr", dc, "int", writeRect.l, "int", 0, "int", writeRect.r, "int", writeRect.b)
    return dc
}

BeginStroke(p) {
    global curStroke, inkDC
    SetTimer(DoRecognize, 0)          ; still writing: don't recognize yet
    curStroke := [p]
    if !clearBtn.icon.Visible
        PadTopRow()                   ; something drawn: show Clear
    inkDC := GetInkDC()
    DllCall("SelectObject", "ptr", inkDC, "ptr", inkPen)
    DllCall("MoveToEx", "ptr", inkDC, "int", p[1], "int", p[2], "ptr", 0)
    DllCall("LineTo", "ptr", inkDC, "int", p[1], "int", p[2])
}

AddPoint(p) {
    if !curStroke
        return
    last := curStroke[-1]
    if p[1] = last[1] && p[2] = last[2]
        return
    curStroke.Push(p)
    if inkDC
        DllCall("LineTo", "ptr", inkDC, "int", p[1], "int", p[2])
}

EndStroke() {
    global curStroke, inkDC
    if !curStroke
        return
    strokes.Push(curStroke)
    curStroke := 0
    if inkDC
        DllCall("ReleaseDC", "ptr", pad.Hwnd, "ptr", inkDC), inkDC := 0
    SetTimer(DoRecognize, -delayMs)   ; recognize after a pause
}

DiscardInk() {
    global strokes
    strokes := []
    if pad {
        DllCall("InvalidateRect", "ptr", pad.Hwnd, "ptr", 0, "int", 1)
        PadTopRow()                                 ; nothing drawn: hide Clear
    }
}

; Each batch of strokes is taken off the pad before recognizing, so it can
; never be recognized (and typed) twice.
DoRecognize() {
    global strokes, curStroke, recognizing, curAlts, altMode, kbWord
    if recognizing || curStroke || penId || mouseInk || !strokes.Length
        return
    recognizing := true
    batch := strokes, strokes := []
    DllCall("InvalidateRect", "ptr", pad.Hwnd, "ptr", 0, "int", 1)
    text := "", alts := []
    try {
        ink := ComObject("msinkaut.InkObject")
        k := 2540 / A_ScreenDPI                      ; pixels -> HIMETRIC
        for s in batch {
            if s.Length = 1
                s.Push([s[1][1] + 1, s[1][2] + 1])
            arr := ComObjArray(3, s.Length * 2)
            for i, p in s
                arr[(i - 1) * 2] := Round(p[1] * k), arr[(i - 1) * 2 + 1] := Round(p[2] * k)
            ink.CreateStroke(arr, ComValue(0, 0))
        }
        ctx := InkContext()                          ; ui\Words.ahk
        ctx.Strokes := ink.Strokes
        st := Buffer(4, 0)
        res := ctx.Recognize(ComValue(0x4003, st.Ptr))
        text := Trim(res.TopString)
        try {
            a := res.AlternatesFromSelection(0, -1, 6)
            loop a.Count {
                s := Trim(a.Item(A_Index - 1).String)
                if s != "" && s != text && !InArray(alts, s) && alts.Length < altBtns.Length
                    alts.Push(s)
            }
        }
    }
    if text != "" {
        InsertText(text)
        LearnText(text)
        kbWord := ""                                 ; a word half-typed on the keyboard has ended
        curAlts := alts, altMode := "ink"
        ShowAlts()
    }
    recognizing := false
    if strokes.Length && !curStroke        ; more was written meanwhile
        SetTimer(DoRecognize, -delayMs)
}

ShowAlts() {
    for i, b in altBtns
        if i <= curAlts.Length
            b.label.Text := curAlts[i]
    PadTopRow()
}

AltFn(i) {
    return (*) => AltPick(i)
}

; Replace the last word written with the suggestion that was tapped.
AltPick(i) {
    global hist, curAlts
    if i > curAlts.Length
        return
    if altMode = "complete"                         ; keyboard word completion
        return CompletionPick(i)
    EnsureTarget()
    if !(hist.Length && HistValid())
        return
    ; take out every word of the last recognized batch (each is its own undo step)
    b := HistPopBatch(hist)
    Out("{Backspace " b.n "}")
    if b.removed != ""
        OutText(b.removed)
    newText := curAlts[i]
    InsertText(newText)
    HideAlts()                                      ; picked: the suggestions go away
}

; ============================================================================
; Typing + word-level undo/redo
; Each history entry is {s: text typed, removed: text deleted just before it}.
; ============================================================================

InsertText(text) {
    global hist, redoStack
    EnsureTarget()
    if !HistValid()
        hist := []
    removed := ""
    ; Punctuation sticks to the previous word: "hello ." -> "hello. "
    if PunctAttaches(text, hist, autoSpace) {
        Out("{Backspace}")
        removed := " "
    }
    s := InsertedText(text, autoSpace)
    OutText(s)
    ; One undo step per word: "hello world " -> "hello ", "world ". The words of
    ; one batch share g, so a suggestion can still replace the whole batch.
    static group := 0
    for e in HistWords(s, removed, ++group)
        hist.Push(e)
    redoStack := []
    MarkHist()
}

SmartUndo(*) {
    global hist, redoStack, kbWord
    EnsureTarget()
    kbWord := ""
    if hist.Length && HistValid() {
        e := hist.Pop()
        Out("{Backspace " StrLen(e.s) "}")
        if e.removed != ""
            OutText(e.removed)
        redoStack.Push(e)
        MarkHist()
        HideAlts()
    } else {
        ForgetHist()
        Out(FallbackUndoKeys(undoWord))
    }
}

SmartRedo(*) {
    global hist, redoStack
    EnsureTarget()
    if redoStack.Length && HistValid() {
        e := redoStack.Pop()
        if e.removed != ""
            Out("{Backspace " StrLen(e.removed) "}")
        OutText(e.s)
        hist.Push(e)
        MarkHist()
    } else {
        ForgetHist()
        Out(RedoKeys())
    }
}

BackspaceKey(*) {
    global hist, redoStack
    EnsureTarget()
    valid := hist.Length && HistValid()
    Out("{Backspace}")
    if valid {
        HistBackspace(hist)
        redoStack := []
        MarkHist()
    } else {
        ForgetHist()
    }
}

EnterKey(*) => TypeTracked("`n", "{Enter}")

TypeTracked(str, keys) {
    global hist, redoStack
    EnsureTarget()
    if !HistValid()
        hist := []
    Out(keys)
    HistAddTyped(hist, str), redoStack := []   ; Space / Enter end the word they follow (one undo step)
    MarkHist()
}

HideAlts() {
    global curAlts
    curAlts := []
    PadTopRow()
}

MarkHist() {
    global histWin, histTick
    histWin := outHook ? -1 : WinExist("A"), histTick := A_TickCount
    if !outHook
        SetTimer(RecordCaret, -150)
    UpdateAutoCap()
}

ForgetHist() {
    global hist, redoStack, histWin, kbWord
    hist := [], redoStack := [], histWin := 0, kbWord := ""
    HideAlts(), UpdateAutoCap()
}

RecordCaret() {
    global histCaret
    histCaret := CaretGetPos(&cx, &cy) ? cx "," cy : ""
}

; PenBar only undoes its own words while you are still in the same spot:
; same window, no physical typing since, no tap in the app (TapHookProc; many
; apps don't say where their cursor is) and the text cursor has not moved.
HistValid() {
    if DictationOn()                            ; what is said lands after what PenBar typed
        return false
    if outHook                                  ; under test: the test's text box never moves
        return histWin != 0
    if !histWin || WinExist("A") != histWin
        return false
    if A_TimeIdleKeyboard < A_TickCount - histTick - 100
        return false
    if histCaret != "" && A_TickCount - histTick > 300 {
        if CaretGetPos(&cx, &cy) && (cx "," cy) != histCaret
            return false
    }
    return true
}

RedoKeys() {
    try return RedoKeysFor(WinGetProcessName("A"))
    return "^y"
}

; ============================================================================
; Focus helpers
; ============================================================================

TrackActive() {
    global lastWin
    try {
        h := WinExist("A")
        if !h || h = bar.Hwnd || (pad && h = pad.Hwnd) || WinGetClass(h) = "Shell_TrayWnd" || h = lastWin
            return
        lastWin := h
        AppChanged(h)                                ; ui\Profiles.ahk
    }
}

EnsureTarget() {
    if outHook                                  ; under test: keys go to the test, not a window
        return
    a := WinExist("A")
    if ((bar && a = bar.Hwnd) || (pad && a = pad.Hwnd)) && lastWin && WinExist(lastWin) {
        WinActivate(lastWin)
        WinWaitActive(lastWin, , 0.5)
    }
}

; ============================================================================
; Taps on other apps' text fields
; ============================================================================
; A low-level mouse hook sees every click, including the ones Windows makes
; from pen and touch (marked in dwExtraInfo). It only records down/up points;
; the work runs afterwards on a timer so the hook always returns at once.
;   pen/touch tap on a text field   opens the pad or keyboard (last used)
;   any tap/click off a text field  closes them

InstallTapHook() {
    HookTaps()
    SetTimer(HookTaps, 30000)
    ; Not every pen marks its clicks as pen. Also watch the pen and touch screen
    ; themselves (raw input, even while PenBar is in the background).
    rid := Buffer(2 * (8 + A_PtrSize), 0)
    for i, usage in [0x02, 0x04] {                   ; digitizer page: pen, touch screen
        o := (i - 1) * (8 + A_PtrSize)
        NumPut("ushort", 0x0D, "ushort", usage, "uint", 0x100, "ptr", A_ScriptHwnd, rid, o)   ; RIDEV_INPUTSINK
    }
    DllCall("RegisterRawInputDevices", "ptr", rid, "uint", 2, "uint", 8 + A_PtrSize)
    OnMessage(0xFF, OnRawInput)                      ; WM_INPUT
}

; (Re)install the mouse hook. Windows silently removes a low-level hook that
; was too slow to answer once too often (e.g. while an app was slow to say
; where its focus is), so it is put back every 30 seconds: new one first, then
; the old one goes, so no tap is missed.
HookTaps() {
    global tapHook
    static cb := CallbackCreate(TapHookProc, "F", 3)
    old := tapHook
    tapHook := DllCall("SetWindowsHookEx", "int", 14, "ptr", cb      ; WH_MOUSE_LL
        , "ptr", DllCall("GetModuleHandle", "ptr", 0, "ptr"), "uint", 0, "ptr")
    if old
        DllCall("UnhookWindowsHookEx", "ptr", old)
}

; Remember when the pen / touch screen last reported anything (hovering counts).
OnRawInput(wParam, lParam, msg, hwnd) {
    static kinds := Map()
    global lastPenRaw, lastTouchRaw
    hdr := Buffer(8 + 2 * A_PtrSize, 0), size := hdr.Size
    if DllCall("GetRawInputData", "ptr", lParam, "uint", 0x10000005, "ptr", hdr, "uint*", &size, "uint", 8 + 2 * A_PtrSize) = -1
        return
    dev := NumGet(hdr, 8, "ptr")
    if !kinds.Has(dev) {
        info := Buffer(32, 0), NumPut("uint", 32, info), sz := 32
        DllCall("GetRawInputDeviceInfo", "ptr", dev, "uint", 0x2000000B, "ptr", info, "uint*", &sz)   ; RIDI_DEVICEINFO
        kinds[dev] := NumGet(info, 22, "ushort") = 0x02 ? "pen" : "touch"
    }
    if kinds[dev] = "pen"
        lastPenRaw := A_TickCount
    else
        lastTouchRaw := A_TickCount
}

; Taps are logged to %TEMP%\PenBar-taps.log when PenBar.ini has [Debug] taps=1.
TapLog(text) {
    static on := IniInt("Debug", "taps", 0)
    if on
        try FileAppend(FormatTime(, "HH:mm:ss") " " text "`n", A_Temp "\PenBar-taps.log", "UTF-8")
}

TapHookProc(nCode, wParam, lParam) {
    static down := 0
    if nCode >= 0 && (wParam = 0x201 || wParam = 0x202) {      ; WM_LBUTTONDOWN / UP
        extra := NumGet(lParam, A_PtrSize = 8 ? 24 : 20, "uptr")
        kind := (extra & 0xFFFFFF00) != 0xFF515700 ? "mouse" : (extra & 0x80) ? "touch" : "pen"
        x := NumGet(lParam, 0, "int"), y := NumGet(lParam, 4, "int")
        if wParam = 0x201 {
            ci := Buffer(16 + A_PtrSize, 0), NumPut("uint", ci.Size, ci)
            DllCall("GetCursorInfo", "ptr", ci)          ; flag 2: cursor hidden for pen / touch input
            down := {x: x, y: y, t: A_TickCount, kind: kind, extra: extra, hidden: NumGet(ci, 4, "uint") & 2,
                own: OwnWindowAt(x, y)}
            if !down.own
                SetTimer(TappedElsewhere, -1)        ; not in here: the hook must answer at once
        } else if down {
            d := down, down := 0
            d.dx := x - d.x, d.dy := y - d.y, d.ms := A_TickCount - d.t
            if !d.own                                ; taps on the bar / pad are PenBar's own business
                SetTimer(() => OnTapUp(d), -120)     ; let the app move focus first
        }
    }
    return DllCall("CallNextHookEx", "ptr", 0, "int", nCode, "ptr", wParam, "ptr", lParam, "ptr")
}

; A tap in another app may have moved its text cursor: what PenBar typed is
; no longer just before it, so Undo, Clear and suggestions must not delete there.
TappedElsewhere() {
    if histWin || kbWord != "" || curAlts.Length
        ForgetHist()
}

; Is the window under the point one of PenBar's (bar, pad, popups)? Checked
; the moment the pointer goes down: by the time the tap is handled, a tap on
; the bar may have rebuilt it (docking it elsewhere), and the point would then
; seem to be on the app behind it.
OwnWindowAt(x, y) {
    h := DllCall("WindowFromPoint", "int64", (y << 32) | (x & 0xFFFFFFFF), "ptr")
    if !h
        return false
    DllCall("GetWindowThreadProcessId", "ptr", h, "uint*", &pid := 0)
    return pid = DllCall("GetCurrentProcessId")
}

; Tablet posture: the keyboard is detached or folded away (SM_CONVERTIBLESLATEMODE = 0).
TabletMode() => DllCall("GetSystemMetrics", "int", 0x2003) = 0

; The decisions themselves are in lib\TapRules.ahk (covered by tests\run-tests.ahk).
TapOptions() => TapOptionsWith({autoOpen: autoOpen, openOnClick: openOnClick, tabletOnly: tabletOnly, tablet: TabletMode()}, activeProfile)

OnTapUp(d) {
    global dismissedEl, padFieldSeen
    d.kind := TapKind(d.kind, d.t, lastPenRaw, lastTouchRaw, d.hidden)
    gesture := TapGesture(d.dx, d.dy, A_ScreenDPI / 96)
    o := TapOptions()
    if !NeedsFocusCheck(gesture, d.kind, padVisible, o)
        return                                   ; nothing to do: skip the UI Automation call
    try {
        if DllCall("IsHungAppWindow", "ptr", WinExist("A"))
            return
    }
    edit := IsEditableFocus(&el)
    ; Some apps (the Claude app, other Electron apps) keep the focus in their
    ; text box wherever you tap, so a tap counts as "in the field" only when
    ; it lands on the focused field itself.
    if edit && !ElementHas(el, d.x, d.y)
        edit := false
    if !edit
        dismissedEl := 0                         ; left the field: next tap on one opens the pad
    else if dismissedEl && !SameElement(dismissedEl, el)
        dismissedEl := 0                         ; another field
    action := TapAction(gesture, d.kind, edit, {padVisible: padVisible, fieldSeen: padFieldSeen, dismissed: !!dismissedEl}, o)
    app := ""
    try app := WinGetProcessName("A")           ; there may be no active window
    TapLog(d.kind " extra=" Format("{:X}", d.extra) " hidden=" d.hidden " move=" d.dx "," d.dy " " d.ms "ms"
        " gesture=" gesture " edit=" edit " pad=" padVisible " tablet=" o.tablet " -> " action " app=" app)
    switch action {
        case "open":
            ShowPad(padMode)
            padFieldSeen := true                 ; the pad is serving this field
        case "serve":
            padFieldSeen := true
        case "hide":
            HidePad()                            ; left the field the pad was serving
    }
}

Uia() {
    static uia := 0
    if !uia
        uia := ComObject("{ff48dba4-60ef-4201-aa87-54103eef594e}", "{30cbe57d-d9d0-452a-ab13-7ac5ac4825ee}")
    return uia
}

; The element with keyboard focus in any app (released when the last reference goes).
FocusedElement() {
    ComCall(8, Uia(), "ptr*", &p := 0)                    ; IUIAutomation::GetFocusedElement
    return p ? ComValue(13, p) : 0
}

; Is the screen point inside the element (with a little slack)? Unknown: yes.
ElementHas(el, x, y) {
    try {
        rc := Buffer(16, 0)
        ComCall(43, el, "ptr", rc)                            ; CurrentBoundingRectangle
        l := NumGet(rc, 0, "int"), t := NumGet(rc, 4, "int"), r := NumGet(rc, 8, "int"), b := NumGet(rc, 12, "int")
        if r <= l || b <= t
            return true
        s := Round(6 * A_ScreenDPI / 96)
        return x >= l - s && x < r + s && y >= t - s && y < b + s
    }
    return true
}

SameElement(a, b) {
    try {
        ComCall(3, Uia(), "ptr", a, "ptr", b, "int*", &same := 0)   ; IUIAutomation::CompareElements
        return same
    }
    return false
}

; You closed the pad: it stays closed for the field you're in. Tapping away
; from it (or into another field) makes taps open the pad again.
PadDismissed() {
    global dismissedEl
    dismissedEl := 0
    try dismissedEl := FocusedElement()
}

; Is the focused element (in any app) somewhere you can type?
IsEditableFocus(&el := 0) {
    el := 0
    try {
        el := FocusedElement()
        if !el
            return false
        ComCall(21, el, "int*", &ct := 0)                 ; CurrentControlType
        hasValue := UiaBool(el, 30043), readOnly := UiaBool(el, 30046)
        if ct = 50004                                     ; Edit
            return !(hasValue && readOnly)
        if hasValue && !readOnly                          ; e.g. a web page's contenteditable
            return true
        if ct = 50030 && UiaBool(el, 30040)               ; Document with text (Word...): editable if it has a caret
            return !!CaretGetPos()
    }
    return false
}

UiaBool(el, id) {
    v := Buffer(24, 0)
    ComCall(10, el, "int", id, "ptr", v)                  ; GetCurrentPropertyValue
    return NumGet(v, 0, "ushort") = 11 && NumGet(v, 8, "short") != 0     ; VT_BOOL
}

ToggleOpenOnClick(*) {
    global openOnClick := !openOnClick
    IniWrite(openOnClick, iniFile, "Pad", "openOnClick"), UpdateTrayChecks()
}

ToggleAutoOpen(*) {
    global autoOpen := !autoOpen
    IniWrite(autoOpen, iniFile, "Pad", "openOnTap"), UpdateTrayChecks()
}


; ============================================================================
; App buttons
; ============================================================================
; Buttons that open an app: built-in ones for common apps (all off until ticked
; in Settings > Apps) and the user's own. PenBar.ini [Apps] keeps the order,
; which are on, and the user's apps (customN=name|target|arguments). Where a
; built-in app lives on this PC is remembered in [AppCache], which stays with
; the device (not exported).

LoadApps() {
    order := RenameAppIds(StrSplit(IniRead(iniFile, "Apps", "order", ""), ",", " "))     ; lib\Settings.ahk
    on := RenameAppIds(StrSplit(IniRead(iniFile, "Apps", "enabled", ""), ",", " "))
    customs := Map(), cids := []
    for kv in IniPairs(iniFile, "Apps")
        if kv[1] ~= "i)^custom\d+$" && (e := ParseAppEntry(kv[2]))
            customs[kv[1]] := e, cids.Push(kv[1])
    pids := []
    for p in APP_PRESETS
        pids.Push(p.id)
    list := []
    for id in AppOrder(order, pids, cids) {
        if customs.Has(id) {
            e := customs[id]
            list.Push({id: id, name: e.name, target: e.target, args: e.args, preset: 0, on: InArray(on, id)})
        } else {
            p := PresetById(id)
            list.Push({id: p.id, name: p.name, target: "", args: "", preset: p, on: InArray(on, p.id)})
        }
    }
    return list
}

SaveApps() {
    order := [], on := []
    for a in apps {
        order.Push(a.id)
        if a.on
            on.Push(a.id)
    }
    IniWrite(JoinList(order), iniFile, "Apps", "order")
    IniWrite(JoinList(on), iniFile, "Apps", "enabled")
}

; Every app in the Start menu (Store apps too), as {name, path}: open one with
; "shell:AppsFolder\" path. Read once, or again with refresh.
InstalledApps(refresh := false) {
    static list := 0
    if list && !refresh
        return list
    list := []
    try for item in ComObject("Shell.Application").NameSpace("shell:AppsFolder").Items()
        list.Push({name: item.Name, path: item.Path})
    return list
}

; [target, arguments] to open the app with, or 0 when it isn't on this PC.
AppLaunchInfo(app) => app.preset ? PresetResolve(app.preset) : [ExpandEnv(app.target), app.args]

AppAvailable(r) => r && (r[1] ~= "i)^shell:" || !InStr(r[1], "\") || FileExist(r[1]))

PresetResolve(p, refresh := false) {
    static missing := Map()
    if !refresh {
        c := IniRead(iniFile, "AppCache", p.id, "")
        if c != "" {
            parts := StrSplit(c, "|", , 2)
            r := [parts[1], parts.Length > 1 ? parts[2] : ""]
            if AppAvailable(r)
                return r
        } else if missing.Has(p.id) {
            return 0
        }
    }
    r := 0
    a := MatchInstalledApp(InstalledApps(refresh), PresetList(p, "names"), PresetList(p, "ids"))
    if a
        r := ["shell:AppsFolder\" a.path, ""]
    if !r
        for alt in PresetList(p, "alts")
            if FileExist(f := ExpandEnv(alt)) {
                r := [f, ""]
                break
            }
    if !r && p.HasProp("cli") && FindOnPath(p.cli) != ""     ; a command-line tool: open it in Terminal
        r := FindOnPath("wt.exe") != "" ? ["wt.exe", p.cli] : [A_ComSpec, "/k " p.cli]
    if !r && p.HasProp("uri")
        r := [p.uri, ""]
    if r {
        IniWrite(r[1] "|" r[2], iniFile, "AppCache", p.id)
        if missing.Has(p.id)
            missing.Delete(p.id)
    } else {
        missing[p.id] := 1
        try IniDelete(iniFile, "AppCache", p.id)
    }
    return r
}

AppFn(app) => (*) => LaunchApp(app)

LaunchApp(app) {
    if !app.preset && (act := ButtonAction(app.target, app.args))
        return RunAction(act)
    r := AppLaunchInfo(app)
    ok := r && RunApp(r)
    if !ok && app.preset {                           ; moved or reinstalled: look for it again
        r := PresetResolve(app.preset, true)
        ok := r && RunApp(r)
    }
    if !ok
        TrayTip("Couldn't open " app.name ". " (app.preset ? "Is it installed?" : "Check it in Settings > Apps."), "PenBar")
}

RunApp(r) {
    dir := ""
    if InStr(r[1], "\") && !(r[1] ~= "i)^shell:")
        SplitPath(r[1], , &dir)
    try {
        Run('"' r[1] '"' (r[2] != "" ? " " r[2] : ""), dir)
        return true
    }
    return false
}

; The app's own icon (shell:AppsFolder items, programs, shortcuts, files), or 0.
AppIcon(target) {
    static cache := Map()
    if cache.Has(target)
        return cache[target]
    hicon := 0, pidl := 0
    if DllCall("shell32\SHParseDisplayName", "wstr", target, "ptr", 0, "ptr*", &pidl, "uint", 0, "ptr", 0) = 0 && pidl {
        sfi := Buffer(A_PtrSize + 8 + 680, 0)       ; SHFILEINFOW
        if DllCall("shell32\SHGetFileInfoW", "ptr", pidl, "uint", 0, "ptr", sfi, "uint", sfi.Size, "uint", 0x108)   ; SHGFI_ICON | SHGFI_PIDL
            hicon := NumGet(sfi, 0, "ptr")
        DllCall("ole32\CoTaskMemFree", "ptr", pidl)
    }
    return cache[target] := hicon
}

ExpandEnv(s) {
    if !InStr(s, "%")
        return s
    buf := Buffer(4096)
    DllCall("ExpandEnvironmentStringsW", "str", s, "ptr", buf, "uint", 2048)
    return StrGet(buf)
}

; Full path of a program on PATH (name, or name + .exe / .cmd / .bat), or "".
FindOnPath(name) {
    buf := Buffer(1040)
    for ext in ["", ".exe", ".cmd", ".bat"]
        if DllCall("SearchPathW", "ptr", 0, "str", name ext, "ptr", 0, "uint", 520, "ptr", buf, "ptr", 0)
            return StrGet(buf)
    return ""
}

; ============================================================================
; Staying on top
; ============================================================================
; The bar and pad are topmost windows, but Show Desktop, Alt+Tab and other apps
; can still leave them behind. Each time another window comes to the front,
; PenBar puts them back on top - unless that window is a full-screen app (a
; video, a game) on the same screen and "Let full-screen apps cover PenBar" is
; on: then they wait behind it until another window comes to the front.

onTopYielded := false

InstallOnTopHook() {
    static cb := CallbackCreate(OnTopEvent, , 7)
    ; EVENT_SYSTEM_FOREGROUND (3), EVENT_SYSTEM_MINIMIZEEND (0x17); WINEVENT_OUTOFCONTEXT
    for ev in [0x3, 0x17]
        DllCall("SetWinEventHook", "uint", ev, "uint", ev, "ptr", 0, "ptr", cb, "uint", 0, "uint", 0, "uint", 0, "ptr")
    SetTimer(CheckOnTop, 1000)
}

OnTopEvent(hook, event, hwnd, idObject, idChild, thread, time) {
    if idObject != 0                                 ; OBJID_WINDOW only
        return
    SetTimer(TrackActive, -10)
    SetTimer(RaiseOnTop, -100)                       ; once the new window is in front
    SetTimer(RaiseOnTopLate, -700)                   ; and again, for apps that raise themselves late
}
RaiseOnTopLate() => RaiseOnTop()

; force: the user asked for PenBar (opened the pad), so in front even of a
; full-screen app.
RaiseOnTop(force := false) {
    global onTopYielded
    fg := DllCall("GetForegroundWindow", "ptr")
    yielded := false
    for g in [bar, padVisible ? pad : 0, barTucked ? barTab : 0] {
        if !g
            continue
        try {
            h := g.Hwnd
            if !force && CoveredByFullscreen(h, fg) {
                yielded := true
                DllCall("SetWindowPos", "ptr", h, "ptr", -2, "int", 0, "int", 0, "int", 0, "int", 0, "uint", 0x213)   ; HWND_NOTOPMOST
                if !(WinGetExStyle(fg) & 0x8)        ; then just behind the app
                    DllCall("SetWindowPos", "ptr", h, "ptr", fg, "int", 0, "int", 0, "int", 0, "int", 0, "uint", 0x213)
            } else {
                DllCall("SetWindowPos", "ptr", h, "ptr", -1, "int", 0, "int", 0, "int", 0, "int", 0, "uint", 0x213)   ; HWND_TOPMOST
            }
        }
    }
    onTopYielded := yielded
}

; A window that lost its topmost style some other way gets it back.
CheckOnTop() {
    if onTopYielded
        return
    for g in [bar, padVisible ? pad : 0] {
        lost := false
        try lost := g && !(WinGetExStyle(g.Hwnd) & 0x8)
        if lost
            return RaiseOnTop()
    }
}

; Is fg a full-screen app on the screen that window h is on?
CoveredByFullscreen(h, fg) {
    if !fsYield || !fg
        return false
    try {
        if WinGetPID(fg) = ProcessExist()            ; one of PenBar's own windows
            return false
        cls := WinGetClass(fg)
        desktop := cls = "Progman" || cls = "WorkerW" || cls = "Shell_TrayWnd" || cls = "Shell_SecondaryTrayWnd"
        WinGetPos(&x, &y, &w, &hh, fg)
        mi := Buffer(40, 0), NumPut("uint", 40, mi)
        DllCall("GetMonitorInfo", "ptr", DllCall("MonitorFromWindow", "ptr", h, "uint", 2, "ptr"), "ptr", mi)
        mon := {l: NumGet(mi, 4, "int"), t: NumGet(mi, 8, "int"), r: NumGet(mi, 12, "int"), b: NumGet(mi, 16, "int")}
        return IsFullscreenWindow({l: x, t: y, r: x + w, b: y + hh}, mon,
            WinGetMinMax(fg) = 1, (WinGetStyle(fg) & 0xC00000) = 0xC00000, desktop)
    }
    return false
}

; ============================================================================
; Settings window (the gear on the bar, or "Settings..." in the tray menu).
; Every change applies at once and is saved; the tray menu has the same toggles.
; ============================================================================

settingsGui := 0, settingsStatus := 0, settingsDl := 0, settingsApps := 0, addAppGui := 0, arrangeGui := 0, lettersGui := 0, settingsLayout := 0, settingsTheme := 0, settingsInk := 0, settingsHotkey := 0, settingsLearned := 0

ShowSettings() {
    global settingsGui, settingsStatus, settingsDl
    if settingsGui {
        settingsGui.Show()
        return
    }
    g := Gui("+AlwaysOnTop -MinimizeBox", "PenBar Settings")
    g.SetFont("s10", "Segoe UI")
    g.MarginX := 14, g.MarginY := 12
    tabs := g.AddTab3("w476 h560", ["General", "Toolbar", "Apps", "Pad", "Keyboard", "Typing", "Customise"])

    ; ---- Toolbar
    tabs.UseTab(2)
    g.AddCheckbox("Section x30 y48 Checked" barLabels, "Show labels next to the icons").OnEvent("Click", (c, *) => SetBarLabels(c.Value))
    g.AddText("xs y+10 w70", "Position:")
    names := []
    for p in BAR_PLACES
        names.Push(p[3])
    global settingsPlace := g.AddDropDownList("x+2 yp-4 w160 Choose" BarPlace(), names)
    settingsPlace.OnEvent("Change", (c, *) => SetBarPlace(c.Value))
    g.AddText("x+14 yp+4 w40", "Size:")
    sizes := ["tiny", "small", "normal", "large", "xlarge"]
    g.AddDropDownList("x+2 yp-4 w130 Choose" IndexOf(sizes, btnSize), ["Tiny", "Small", "Normal", "Large", "Extra large"]).OnEvent("Change", (c, *) => SetButtonSize(sizes[c.Value]))
    g.AddText("xs y+10", "Rows (horizontal bar) or columns (vertical bar):")
    g.AddDropDownList("x+8 yp-4 w50 Choose" barLines, ["1", "2", "3"]).OnEvent("Change", (c, *) => SetBarLines(c.Value))
    g.AddText("xs y+10", "Settings, Dock and Move buttons:")
    g.AddDropDownList("x+8 yp-4 w180 Choose" (barCtlFirst ? 2 : 1), ["At the end", "At the start"]).OnEvent("Change", (c, *) => SetBarFlag("barCtlFirst", "controlsFirst", c.Value = 2))
    g.AddCheckbox("xs y+8 Checked" barStayFull, "Keep the whole toolbar open when the pad is closed").OnEvent("Click", (c, *) => SetStayFull(c.Value))
    g.AddCheckbox("xs y+6 Checked" barFullWithPad, "Show the whole toolbar when the pad opens").OnEvent("Click", (c, *) => SetBarFlag("barFullWithPad", "fullWithPad", c.Value))
    g.AddCheckbox("xs y+6 Checked" autoMin, "Minimize the bar when the keyboard is attached").OnEvent("Click", (c, *) => (c.Value != autoMin && ToggleAutoMin()))
    g.AddText("xs y+12 Section", "Buttons:")
    g.AddButton("x+10 yp-6 w150 h26", "Change the order...").OnEvent("Click", (*) => ShowArrange())
    BarItemTable(g)

    ; ---- Apps
    tabs.UseTab(3)
    g.AddText("Section x30 y50 w420", "Tick the apps to show on the toolbar, then tap one there to open it. "
        . "Add app adds a program. Add button makes one that types text, presses a shortcut or opens a website.")
    global settingsApps := g.AddListView("xs y+8 w430 r12 Checked -Multi NoSortHdr", ["App", "Status"])
    settingsApps.OnEvent("ItemCheck", AppsCheck)
    AppsFill()
    g.AddButton("xs y+8 w139", "Add app...").OnEvent("Click", (*) => ShowAddApp())
    g.AddButton("x+6 yp w139", "Add button...").OnEvent("Click", (*) => EditButton())
    g.AddButton("x+6 yp w140", "Edit...").OnEvent("Click", (*) => AppsEdit())
    g.AddButton("xs y+6 w139", "Move up").OnEvent("Click", (*) => AppsMove(-1))
    g.AddButton("x+6 yp w139", "Move down").OnEvent("Click", (*) => AppsMove(1))
    g.AddButton("x+6 yp w140", "Remove").OnEvent("Click", (*) => AppsRemove())
    g.AddButton("xs y+6 w430", "Settings for one app...").OnEvent("Click", (*) => ShowProfiles())

    ; ---- Pad
    tabs.UseTab(4)
    g.AddText("Section x30 y50", "Layout:")
    g.AddRadio("xs+8 y+6 Checked" (padStyle = "combined"), "Combined: handwriting above the keyboard (default)").OnEvent("Click", (*) => SetPadStyle("combined"))
    g.AddRadio("xs+8 y+6 Checked" (padStyle = "separate"), "Separate: switch between handwriting and keyboard").OnEvent("Click", (*) => SetPadStyle("separate"))
    g.AddCheckbox("xs y+12 Checked" padKeysTop, "Combined: put the keyboard above the handwriting").OnEvent("Click", (c, *) => SetPadOption("padKeysTop", "keyboardOnTop", c.Value))
    g.AddText("xs y+16 w170", "Key buttons:")
    AddChoice(g, "x+8 yp-4 w200", PAD_KEY_SIDES, padKeySide, (v) => SetPadOption("padKeySide", "keyButtons", v))
    g.AddText("xs y+4 w420 cGray", "(Space, Backspace, Tab and Enter on the separate handwriting panel)")
    g.AddText("xs y+12 w170", "Close button:")
    AddChoice(g, "x+8 yp-4 w200", [[0, "Right"], [1, "Left"]], padCloseLeft, (v) => SetPadOption("padCloseLeft", "closeLeft", v))
    g.AddText("xs y+12", "Also on the pad, next to Move:")
    for pair in [["mic", "Dictate button"], ["undo", "Undo button"], ["redo", "Redo button"], ["copy", "Copy button"], ["paste", "Paste button"]]
        g.AddCheckbox((A_Index = 1 || A_Index = 4 ? "xs+8 y+6" : "x+14 yp") " Checked" InArray(padExtras, pair[1]), pair[2]).OnEvent("Click", PadExtraFn(pair[1]))
    g.AddText("xs y+14 w170", "The pad opens:")
    AddChoice(g, "x+8 yp-4 w200", PAD_PLACES, padOpensAt, (v) => SetPadOption("padOpensAt", "opensAt", v))
    g.AddCheckbox("xs y+18 Checked" padPenOnly, "Write with the pen only: fingers and palms leave no ink").OnEvent("Click", (c, *) => SetPadOption("padPenOnly", "penOnly", c.Value))
    g.AddCheckbox("xs y+8 Checked" autoOpen, "Open the pad when tapping a text field").OnEvent("Click", (c, *) => (c.Value != autoOpen && ToggleAutoOpen()))
    g.AddCheckbox("xs y+8 Checked" tabletOnly, "Only in tablet mode (not with the keyboard attached)").OnEvent("Click", (c, *) => SetTabletOnly(c.Value))
    g.AddCheckbox("xs y+8 Checked" openOnClick, "Mouse clicks on a text field open it too").OnEvent("Click", (c, *) => (c.Value != openOnClick && ToggleOpenOnClick()))

    ; ---- Keyboard
    tabs.UseTab(5)
    g.AddText("Section x30 y54 w150", "Letters:")
    global settingsLayout := AddChoice(g, "x+8 yp-4 w240", KB_LAYOUT_LIST, kbLayoutName, PickKbLayout)
    g.AddButton("xs+158 y+6 w240 h28", "Edit my own letters...").OnEvent("Click", (*) => ShowLetterRows())
    g.AddButton("xs+158 y+6 w240 h28", "Change what keys do...").OnEvent("Click", (*) => ShowMyKeys())
    g.AddText("xs y+14 w150", "Shape:")
    AddChoice(g, "x+8 yp-4 w240", KB_SHAPES, kbShape, SetKbShape)
    g.AddCheckbox("xs y+14 Checked" kbNumberRow, "Show the number row (without it, hold a top letter for its digit)").OnEvent("Click", (c, *) => SetNumberRow(c.Value))
    g.AddCheckbox("xs y+8 Checked" kbHints, "Show the Shift symbol in the corner of a key").OnEvent("Click", (c, *) => SetKbHints(c.Value))
    g.AddText("xs y+16 w150", "Hold a key for accents:")
    names := [], holds := [], pick := 1
    for ms, name in HOLD_DELAYS
        names.Push(name), holds.Push(ms), pick := ms = kbHoldMs ? names.Length : pick
    g.AddDropDownList("x+8 yp-4 w240 Choose" pick, names).OnEvent("Change", (c, *) => SetHoldDelay(holds[c.Value]))
    AddSlider(g, "Key height:", 70, 160, 5, kbHeightPct, "%", SetKeyHeight)
    AddSlider(g, "Key text size:", 60, 150, 5, kbTextPct, "%", SetKeyText)

    ; ---- Typing
    tabs.UseTab(6)
    g.AddText("Section x30 y54 w150", "Language:")
    langs := [["auto", "Same as Windows"]]
    langs.Push(LANGUAGES*)
    AddChoice(g, "x+8 yp-4 w240", langs, langChoice, SetLanguage)
    g.AddText("xs y+4 w420 cGray", "(Word suggestions, swiping, handwriting and offline dictation.)")
    g.AddCheckbox("xs y+16 Checked" autoCaps, "Start sentences with a capital").OnEvent("Click", (c, *) => SetAutoCaps(c.Value))
    g.AddCheckbox("xs y+8 Checked" spaceTwice, "Space twice types a full stop").OnEvent("Click", (c, *) => SetDoubleSpace(c.Value))
    g.AddCheckbox("xs y+8 Checked" learnWords, "Learn the words I use often").OnEvent("Click", (c, *) => SetLearnWords(c.Value))
    global settingsLearned := g.AddButton("x+12 yp-5 w190 h28", ForgetLabel())
    settingsLearned.OnEvent("Click", (*) => ForgetWords())
    g.AddText("xs y+4 w420 cGray", "(Kept in a file on this PC only. Words typed into password boxes are never learned.)")
    g.AddCheckbox("xs y+16 Checked" autoSpace, "Add a space after each word").OnEvent("Click", (c, *) => (c.Value != autoSpace && ToggleAutoSpace()))
    g.AddCheckbox("xs y+8 Checked" undoWord, "Undo outside the pad deletes the last word (not Ctrl+Z)").OnEvent("Click", (c, *) => (c.Value != undoWord && ToggleUndoWord()))
    g.AddText("xs y+16", "Type handwriting after a pause of:")
    names := [], delayList := [], pick := 1
    for ms, name in DELAYS
        names.Push(name), delayList.Push(ms), pick := ms = delayMs ? names.Length : pick
    g.AddDropDownList("x+8 yp-4 w150 Choose" pick, names).OnEvent("Change", (c, *) => SetDelay(delayList[c.Value]))
    g.AddCheckbox("xs y+14 Checked" kbShiftClear, "Shift + Backspace clears the whole text box").OnEvent("Click", (c, *) => SetShiftClear(c.Value))
    g.AddText("xs y+16", "Dictation:")
    dmodes := ["offline", "windows"]
    g.AddDropDownList("x+8 yp-4 w330 Choose" IndexOf(dmodes, dictMode),
        ["Instant, offline (types straight into your app)", "Windows voice typing (Win+H)"]).OnEvent("Change", (c, *) => SetDictMode(dmodes[c.Value]))

    ; ---- Customise
    tabs.UseTab(7)
    g.AddText("Section x30 y54 w150", "Theme:")
    global settingsTheme := AddChoice(g, "x+8 yp-4 w240", THEME_LIST, themeName, SetTheme)
    g.AddText("xs y+10 w150", "My own colours:")
    g.AddButton("x+8 yp-4 w117 h28", "Background...").OnEvent("Click", (*) => SetCustomColor("customBack", PickColor(THEMES["custom"].bg)))
    g.AddButton("x+6 yp w117 h28", "Highlight...").OnEvent("Click", (*) => SetCustomColor("customAccent", PickColor(THEMES["custom"].active)))
    g.AddText("xs y+18 w150", "Ink colour:")
    global settingsInk := AddChoice(g, "x+8 yp-4 w150", INK_COLORS, inkColorName, (v) => SetInk("inkColor", v))
    g.AddButton("x+6 yp-1 w84 h28", "Pick...").OnEvent("Click", (*) => SetCustomInk(PickColor(BgrHex(INK_COLORS[-1][3]))))
    g.AddText("xs y+10 w150", "Ink thickness:")
    AddChoice(g, "x+8 yp-4 w240", INK_WIDTHS, inkWidthName, (v) => SetInk("inkWidth", v))
    AddSlider(g, "Toolbar size:", 60, 200, 5, barScale, "%", SetBarScale)
    AddSlider(g, "Label text size:", 7, 18, 1, LABEL_FONT, " pt", SetLabelSize)
    AddSlider(g, "Toolbar when not used:", 20, 100, 5, barOpacity, "%", SetBarOpacity)
    g.AddText("xs+158 y+2 w260 cGray", "(100% is solid; less fades it after 3 seconds)")
    g.AddCheckbox("xs y+12 Checked" barAutoHide, "Tuck a docked toolbar into the edge when it isn't used").OnEvent("Click", (c, *) => SetBarAutoHide(c.Value))

    ; ---- General
    tabs.UseTab(1)
    g.AddCheckbox("Section x30 y50 Checked" startup, "Start PenBar with Windows").OnEvent("Click", (c, *) => (c.Value != startup && ToggleStartup()))
    fs := g.AddCheckbox("xs y+8 w420 Checked" fsYield, "Let full-screen apps (videos, games) cover PenBar")
    fs.OnEvent("Click", (c, *) => SetFsYield(c.Value))
    g.AddText("xs y+22 w210", "Shortcut that opens the pad:")
    global settingsHotkey := g.AddButton("x+8 yp-5 w200 h28", padHotkey = "" ? "None" : ShortcutName(padHotkey))
    settingsHotkey.OnEvent("Click", (*) => EditPadHotkey())
    g.AddText("xs y+12 w210", "Pen's top button opens the pad:")
    AddChoice(g, "x+8 yp-4 w200", PEN_BUTTONS, penButton, SetPenButton)
    g.AddText("xs y+4 w420 cGray", "(For Bluetooth pens whose button can open apps in Windows' pen settings.)")
    g.AddText("xs y+22", "Updates:")
    g.AddCheckbox("xs y+8 Checked" updCheck, "Check for updates automatically (once a day)").OnEvent("Click", (c, *) => SetUpdateCheck(c.Value))
    g.AddButton("xs y+14 w150", "Check now").OnEvent("Click", (*) => CheckForUpdate(false))
    settingsDl := g.AddButton("x+8 yp w170 Hidden", "Download update")
    settingsDl.OnEvent("Click", (*) => Run(PENBAR_URL "/releases/latest"))
    settingsStatus := g.AddText("xs y+10 w400", updLatest != "" ? "PenBar " updLatest " is available." : "")
    if updLatest != ""
        settingsDl.Visible := true
    g.AddText("xs y+24", "PenBar " PENBAR_VERSION)
    g.AddLink("xs y+4", '<a href="' PENBAR_URL '">' PENBAR_URL '</a>')
    g.AddText("xs y+8 w420", "If you like PenBar, please give it a star on GitHub. It helps other people find it.")
    g.AddButton("xs y+14 w150", "Exit PenBar").OnEvent("Click", (*) => ExitApp())

    tabs.UseTab()
    g.AddButton("x14 y584 w80", "Import...").OnEvent("Click", (*) => ImportSettings())
    g.AddButton("x+8 yp w80", "Export...").OnEvent("Click", (*) => ExportSettings())
    g.AddButton("x+8 yp w130", "Reset to defaults").OnEvent("Click", (*) => ResetSettings())
    g.AddButton("x402 y584 w88 Default", "Close").OnEvent("Click", (*) => AfterEvent(CloseSettings))
    g.OnEvent("Close", (*) => AfterEvent(CloseSettings))
    g.OnEvent("Escape", (*) => AfterEvent(CloseSettings))
    settingsGui := g
    g.Show()
}

; Run fns once the event handler that calls this has ended. Every handler that
; closes or rebuilds its own window must do it this way: destroying a window
; while one of its handlers runs damages memory, and PenBar crashes a little
; later somewhere else ("Invalid memory read/write").
AfterEvent(fns*) {
    Critical("On")                                   ; the timer waits for the handler to end
    SetTimer(RunAll, -1)
    RunAll() {
        for fn in fns
            fn()
    }
}

; A drop-down list for a setting: choices are [value, name], fn gets the value.
AddChoice(g, opt, choices, value, fn) {
    names := [], pick := 1
    for c in choices
        names.Push(c[2]), pick := c[1] = value ? A_Index : pick
    ddl := g.AddDropDownList(opt " Choose" pick, names)
    ddl.OnEvent("Change", (c, *) => fn(choices[c.Value][1]))
    return ddl
}
; A slider with its value beside it. fn gets the value when it is let go.
AddSlider(g, label, lo, hi, step, value, unit, fn) {
    g.AddText("xs y+14 w150", label)
    sl := g.AddSlider("x+2 yp-4 w196 h28 NoTicks Range" lo "-" hi " Line" step " Page" step, value)
    txt := g.AddText("x+4 yp+4 w50", value unit)
    sl.OnEvent("Change", Changed)
    return sl
    Changed(c, *) {
        v := ClampInt(Round(c.Value / step) * step, lo, hi)
        if c.Value != v
            c.Value := v
        txt.Text := v unit
        fn(v)
    }
}
BgrHex(n) => Format("{:02X}{:02X}{:02X}", n & 0xFF, (n >> 8) & 0xFF, (n >> 16) & 0xFF)
PadExtraFn(id) => (c, *) => SetPadExtra(id, c.Value)

; Rebuilt each time it opens, so it always matches the tray menu.
CloseSettings() {
    global settingsGui, settingsStatus, settingsDl, settingsApps, settingsPlace, settingsLayout, settingsTheme, settingsInk, settingsHotkey, settingsLearned
    CloseAddApp(), CloseArrange(), CloseLetterRows(), CloseMyKeys(), CloseActionForm(), CloseProfiles()
    if settingsGui
        settingsGui.Destroy()
    settingsGui := 0, settingsStatus := 0, settingsDl := 0, settingsApps := 0, settingsPlace := 0, settingsLayout := 0, settingsTheme := 0, settingsInk := 0, settingsHotkey := 0, settingsLearned := 0
}

; The bar's buttons, each with a box for the toolbar and one for the minimal
; view (the bar while the pad is closed), in two halves side by side. Settings
; always stays on the toolbar; Minimize is the button that shows the whole
; toolbar again in the minimal view.
BAR_SETTING_ROWS() {
    rows := []
    for i, it in BAR_ITEMS
        rows.Push([it[1], it[2]])
    for r in [["apps", "App buttons"], ["add", "+ Add app"], ["settings", "Settings"], ["dock", "Dock"], ["move", "Move"], ["minimize", "Minimize"]]
        rows.Push(r)
    return rows
}
BarItemOn(id) => id = "settings" ? 1 : id = "add" ? appAddBtn : id = "minimize" ? barMinBtn : !InArray(barHidden, id)
MinimalItemOn(id) => id = "write" ? minimalPen : InArray(tinyItems, id)
BarItemTable(g) {
    global settingsItemBoxes := Map()
    rows := BAR_SETTING_ROWS(), half := Ceil(rows.Length / 2)
    loop 2 {
        x0 := (A_Index - 1) * 215
        g.AddText("xs+" (x0 + 100) " ys+20 w58 Center cGray", "Toolbar")
        g.AddText("xs+" (x0 + 156) " ys+20 w58 Center cGray", "Minimal")
    }
    for i, r in rows {
        right := i > half, x0 := right * 215, y := 44 + ((right ? i - half : i) - 1) * 25
        g.AddText("xs+" (x0 + 8) " ys+" (y + 1) " w92", r[2])
        tb := g.AddCheckbox("xs+" (x0 + 123) " ys+" y " w16 h20 Checked" BarItemOn(r[1]) (r[1] = "settings" ? " Disabled" : ""))
        tb.OnEvent("Click", BarItemFn(r[1], false))
        mn := g.AddCheckbox("xs+" (x0 + 179) " ys+" y " w16 h20 Checked" MinimalItemOn(r[1]))
        mn.OnEvent("Click", BarItemFn(r[1], true))
        settingsItemBoxes[r[1]] := [tb, mn]
    }
}
BarItemFn(id, minimal) => (c, *) => minimal ? (id = "write" ? SetMinimalPen(c.Value) : SetMinimalButton(id, c.Value))
    : id = "add" ? SetAppAddBtn(c.Value) : id = "minimize" ? SetMinimizeBtn(c.Value) : SetBarButton(id, c.Value)

SetMinimalPen(on) {
    global minimalPen := !!on
    IniWrite(minimalPen, iniFile, "Bar", "minimalPen")
    BuildBar()
}

; One of the toolbar's yes / no settings: its variable, its name in PenBar.ini.
SetBarFlag(name, key, on) {
    global barCtlFirst, barFullWithPad, barStayFull
    %name% := !!on
    IniWrite(%name%, iniFile, "Bar", key)
    BuildBar()
}

SetStayFull(on) {
    SetBarFlag("barStayFull", "stayFull", on)
    if !padVisible
        SetBarState(on ? "full" : "tiny", false)
}

SetMinimizeBtn(on) {
    global barMinBtn := !!on
    IniWrite(barMinBtn, iniFile, "Bar", "minimizeButton")
    BuildBar()
}




SetBarButton(icon, on) {
    if icon = "settings"                             ; the way to Settings: always there
        return
    global barHidden := ListSet(barHidden, icon, !on)
    IniWrite(JoinList(barHidden), iniFile, "Bar", "hiddenButtons")
    BuildBar()
}

SetMinimalButton(icon, on) {
    global tinyItems := ListSet(tinyItems, icon, on)
    IniWrite(JoinList(tinyItems), iniFile, "Bar", "minimalButtons")
    BuildBar()
}

SetButtonSize(sz) {
    global btnSize := sz
    IniWrite(sz, iniFile, "Bar", "buttonSize")
    ApplyBarSize()
}

SetBarScale(pct) {
    global barScale := pct
    IniWrite(pct, iniFile, "Bar", "sizePercent")
    ApplyBarSize()
}

SetLabelSize(pt) {
    global LABEL_FONT := pt
    IniWrite(pt, iniFile, "Bar", "textSize")
    ApplyBarSize()
}

ApplyBarSize() {
    global ICON_W := BarSize().w, ICON_FONT := BarSize().font
    BuildBar()                                       ; resizes the pad's buttons too
}

; "combined": one pad, handwriting over the keyboard. "separate": the older
; style, handwriting or keyboard with a button in the pad to switch.
SetPadStyle(st) {
    global padStyle := st
    IniWrite(st, iniFile, "Pad", "style")
    if pad
        SetPadMode(st = "separate" ? lastSingle : "both")
}

; One of the pad's layout settings: its variable, its name in PenBar.ini.
SetPadOption(name, key, value) {
    global padKeysTop, padKeySide, padCloseLeft, padOpensAt, padPenOnly
    %name% := value
    IniWrite(value, iniFile, "Pad", key)
    if pad
        PadFitMin(), PadLayout()
}

SetPadExtra(id, on) {
    global padExtras := ListSet(padExtras, id, on)
    IniWrite(JoinList(padExtras), iniFile, "Pad", "extraButtons")
    if pad
        PadFitMin(), PadLayout()                     ; more buttons can need a wider pad
}

SetTabletOnly(on) {
    global tabletOnly := !!on
    IniWrite(tabletOnly, iniFile, "Pad", "openInTabletModeOnly")
}

SetUpdateCheck(on) {
    global updCheck := !!on
    IniWrite(updCheck, iniFile, "General", "checkForUpdates")
}

SetBarLines(n) {
    global barLines := n
    IniWrite(n, iniFile, "Bar", "lines")
    BuildBar()
}

SetAppAddBtn(on) {
    global appAddBtn := !!on
    IniWrite(appAddBtn, iniFile, "Apps", "addButton")
    BuildBar()
}

; ---- Apps tab -----------------------------------------------------------------
; One row per app, in toolbar order; the tick shows it on the toolbar.

AppsFill(sel := 0) {
    lv := settingsApps
    if !lv
        return
    lv.Opt("-Redraw"), lv.Delete()
    for i, a in apps {
        st := a.preset ? (PresetResolve(a.preset) ? "Built in" : "Built in, not found on this PC")
            : (act := ButtonAction(a.target, a.args)) ? ActionHint(act) : "Your app"
        lv.Add((a.on ? "Check" : "") (i = sel ? " Select Focus Vis" : ""), a.name, st)
    }
    lv.ModifyCol(1, 190), lv.ModifyCol(2, 200)
    lv.Opt("+Redraw")
}

AppsCheck(lv, row, checked) {
    if row < 1 || row > apps.Length || apps[row].on = !!checked     ; filling the list, not a tap
        return
    apps[row].on := !!checked
    SaveApps()
    BuildBar()
}

AppsSelected() => settingsApps ? settingsApps.GetNext(0) : 0

AppsMove(d) {
    row := AppsSelected(), to := row + d
    if !row || to < 1 || to > apps.Length
        return
    a := apps[row], apps[row] := apps[to], apps[to] := a
    SaveApps()
    if barOrder.Length {                             ; an order of your own: the apps swap places in it too
        ids := []
        for a in apps
            ids.Push(a.id)
        SaveBarOrder(ReorderApps(barOrder, ids))
    } else {
        BuildBar()
    }
    AppsFill(to)
}

; ---- the order of the toolbar's buttons ----------------------------------------
; A list of every button in order, with a line for each gap between groups.

SaveBarOrder(order) {
    global barOrder := order
    IniWrite(JoinList(order), iniFile, "Bar", "order")
    BuildBar()
}

ResetBarOrder() {
    global barOrder := []
    try IniDelete(iniFile, "Bar", "order")
    BuildBar()
}

ButtonName(id) {
    if id = "-"
        return "—————  (gap)"
    for it in BAR_ITEMS
        if it[1] = id
            return it[2] (InArray(barHidden, id) ? "  (hidden)" : "")
    return id = "add" ? "+ Add app" (appAddBtn ? "" : "  (hidden)") : (i := AppIndex(id)) ? apps[i].name : id
}

ShowArrange() {
    global arrangeGui, arrangeList
    if arrangeGui
        return arrangeGui.Show()
    d := Gui("+AlwaysOnTop -MinimizeBox" (settingsGui ? " +Owner" settingsGui.Hwnd : ""), "Toolbar order")
    d.SetFont("s10", "Segoe UI")
    d.MarginX := 14, d.MarginY := 12
    d.AddText("w330", "Pick a button, then move it. A gap separates groups of buttons.")
    arrangeList := d.AddListView("w330 h400 -Multi -Hdr", ["Button"])
    d.AddButton("w105 h34 Section", "Move up").OnEvent("Click", (*) => ArrangeMove(-1))
    d.AddButton("x+6 yp w105 h34", "Move down").OnEvent("Click", (*) => ArrangeMove(1))
    d.AddButton("x+6 yp w108 h34", "Add a gap").OnEvent("Click", (*) => ArrangeGap(true))
    d.AddButton("xs y+6 w105 h34", "Remove gap").OnEvent("Click", (*) => ArrangeGap(false))
    d.AddButton("x+6 yp w105 h34", "Reset order").OnEvent("Click", (*) => (ResetBarOrder(), ArrangeFill()))
    d.AddButton("x+6 yp w108 h34 Default", "Done").OnEvent("Click", (*) => AfterEvent(CloseArrange))
    d.OnEvent("Close", (*) => AfterEvent(CloseArrange)), d.OnEvent("Escape", (*) => AfterEvent(CloseArrange))
    arrangeGui := d
    ArrangeFill()
    d.Show()
}

ArrangeFill(sel := 0) {
    arrangeList.Opt("-Redraw"), arrangeList.Delete()
    for i, id in CurrentOrder()
        arrangeList.Add(i = sel ? "Select Focus Vis" : "", ButtonName(id))
    arrangeList.Opt("+Redraw")
}

ArrangeMove(d) {
    row := arrangeList.GetNext(0), order := CurrentOrder()
    if !row || row + d < 1 || row + d > order.Length
        return
    id := order[row], order := MoveEntry(order, row, d)
    SaveBarOrder(order)
    if id != "-"                                     ; tidying may have dropped a gap at an end
        for i, x in CurrentOrder()
            if x = id
                return ArrangeFill(i)
    ArrangeFill(Min(row + d, CurrentOrder().Length))
}

; Add a gap below the picked button, or remove the picked gap.
ArrangeGap(add) {
    row := arrangeList.GetNext(0), order := CurrentOrder()
    if !row || (!add && order[row] != "-")
        return
    add ? order.InsertAt(row + 1, "-") : order.RemoveAt(row)
    SaveBarOrder(TidyGaps(order))
    ArrangeFill(add ? row : Min(row, CurrentOrder().Length))
}

CloseArrange() {
    global arrangeGui
    if arrangeGui
        arrangeGui.Destroy()
    arrangeGui := 0
}

AppsEdit() {
    row := AppsSelected()
    if row && ButtonAction(apps[row].target, apps[row].args)
        return EditButton(row)
    MsgBox("Pick a button you made with Add button. For an app, remove it and add it again.", "PenBar", "Iconi Owner" settingsGui.Hwnd)
}

AppsRemove() {
    row := AppsSelected()
    if !row
        return
    a := apps[row]
    if a.preset
        return MsgBox("Built-in apps can't be removed. Untick " a.name " to take it off the toolbar.", "PenBar", "Iconi Owner" settingsGui.Hwnd)
    try IniDelete(iniFile, "Apps", a.id)
    apps.RemoveAt(row)
    SaveApps()
    BuildBar()
    AppsFill(Min(row, apps.Length))
}

AddCustomApp(name, target, args := "") {
    n := 1
    while IniRead(iniFile, "Apps", "custom" n, "") != "" || AppIndex("custom" n)
        n++
    id := "custom" n
    IniWrite(AppEntryString(name, target, args), iniFile, "Apps", id)
    apps.Push({id: id, name: name, target: target, args: args, preset: 0, on: true})
    SaveApps()
    BuildBar()
    AppsFill(apps.Length)
}

AppIndex(id) {
    for i, a in apps
        if a.id = id
            return i
    return 0
}

; Pick an app from the Start menu (Store apps included) or browse for any
; program, shortcut or script.
ShowAddApp() {
    global addAppGui
    if addAppGui
        return addAppGui.Show()
    d := Gui("+AlwaysOnTop -MinimizeBox" (settingsGui ? " +Owner" settingsGui.Hwnd : ""), "Add an app")
    d.SetFont("s10", "Segoe UI")
    d.MarginX := 14, d.MarginY := 12
    d.AddText(, "Search the apps on this PC:")
    q := d.AddEdit("w400")
    lv := d.AddListView("w400 h300 -Multi -Hdr", ["App"])
    d.AddText(, "Name on the button:")
    nm := d.AddEdit("w400")
    d.AddButton("w190", "Browse for a program...").OnEvent("Click", Browse)
    d.AddButton("x+8 yp w95 Default", "Add").OnEvent("Click", AddIt)
    d.AddButton("x+8 yp w95", "Cancel").OnEvent("Click", (*) => AfterEvent(CloseAddApp))
    d.OnEvent("Close", (*) => AfterEvent(CloseAddApp))
    d.OnEvent("Escape", (*) => AfterEvent(CloseAddApp))
    st := {all: SortedByName(InstalledApps(true)), shown: [], target: ""}
    q.OnEvent("Change", Fill)
    lv.OnEvent("ItemSelect", Picked)
    lv.OnEvent("DoubleClick", (l, row) => row ? AddIt() : 0)
    Fill()
    addAppGui := d
    d.Show()

    Fill(*) {
        lv.Opt("-Redraw"), lv.Delete()
        st.shown := []
        for a in st.all
            if q.Value = "" || InStr(a.name, q.Value)
                st.shown.Push(a), lv.Add(, a.name)
        lv.Opt("+Redraw")
    }
    Picked(l, row, selected) {
        if !selected || row > st.shown.Length
            return
        nm.Value := st.shown[row].name
        st.target := "shell:AppsFolder\" st.shown[row].path
    }
    Browse(*) {
        d.Opt("+OwnDialogs")
        f := FileSelect(3, , "Choose a program", "Programs (*.exe; *.lnk; *.bat; *.cmd; *.ps1; *.url)")
        if f = ""
            return
        SplitPath(f, , , , &base)
        nm.Value := base, st.target := f
    }
    AddIt(*) {
        d.Opt("+OwnDialogs")
        if st.target = ""
            return MsgBox("Pick an app from the list, or browse for a program.", "Add an app", "Iconi")
        name := Trim(nm.Value) != "" ? Trim(nm.Value) : "App"
        target := st.target
        AfterEvent(CloseAddApp, AddCustomApp.Bind(name, target))
    }
}

CloseAddApp() {
    global addAppGui
    if addAppGui
        addAppGui.Destroy()
    addAppGui := 0
}


; ---- Customise tab ------------------------------------------------------------

SetKbLayout(name) {
    global kbLayoutName := KbLayoutId(name)
    IniWrite(kbLayoutName, iniFile, "Keyboard", "layout")
    ReloadKeys()
}

; The height of the keys and the size of their text, in percent.
SetKeyHeight(pct) {
    global kbHeightPct := pct
    IniWrite(pct, iniFile, "Keyboard", "keyHeight")
    if pad
        PadFitMin(), PadLayout()
}

SetKeyText(pct) {
    global kbTextPct := pct
    IniWrite(pct, iniFile, "Keyboard", "keyText")
    RedrawKeyboard()
}

SetKbShape(shape) {
    global kbShape := shape
    IniWrite(shape, iniFile, "Keyboard", "shape")
    RedrawKeyboard()
}

SetNumberRow(on) {
    global kbNumberRow := !!on
    IniWrite(kbNumberRow, iniFile, "Keyboard", "numberRow")
    RedrawKeyboard()
}

; Your own letters: three rows typed into a small window.
ShowLetterRows() {
    global lettersGui
    if lettersGui
        return lettersGui.Show()
    d := Gui("+AlwaysOnTop -MinimizeBox" (settingsGui ? " +Owner" settingsGui.Hwnd : ""), "My own keyboard layout")
    d.SetFont("s10", "Segoe UI")
    d.MarginX := 14, d.MarginY := 12
    d.AddText("w360", "Type the keys of each letter row, from left to right. Accented letters and punctuation are fine.")
    edits := []
    loop 3 {
        d.AddText("xm y+10 w60", "Row " A_Index ":")
        edits.Push(d.AddEdit("x+6 yp-3 w294", JoinChars(KbLetterRow(kbLayoutName, A_Index))))
    }
    d.AddButton("xm y+14 w110 h34 Default", "Use it").OnEvent("Click", UseIt)
    d.AddButton("x+8 yp w110 h34", "Cancel").OnEvent("Click", (*) => AfterEvent(CloseLetterRows))
    d.OnEvent("Close", (*) => AfterEvent(CloseLetterRows)), d.OnEvent("Escape", (*) => AfterEvent(CloseLetterRows))
    lettersGui := d
    d.Show()
    UseIt(*) {
        p := ParseLetterRows(edits[1].Value " " edits[2].Value " " edits[3].Value)
        if p.problem != "" {
            d.Opt("+OwnDialogs")
            return MsgBox(p.problem, "My own keyboard layout", "Iconi")
        }
        AfterEvent(CloseLetterRows, UseLetterRows.Bind(p.rows))
    }
}

UseLetterRows(rows) {
    KB_LETTER_ROWS["custom"] := rows
    IniWrite(rows[1] " " rows[2] " " rows[3], iniFile, "Keyboard", "customRows")
    SetKbLayout("custom")
    if settingsLayout
        settingsLayout.Choose(KB_LAYOUT_LIST.Length)
}

CloseLetterRows() {
    global lettersGui
    if lettersGui
        lettersGui.Destroy()
    lettersGui := 0
}

; A layout picked in Settings ("My own": its letters are asked for first).
PickKbLayout(name) => name = "custom" && !KB_LETTER_ROWS.Has("custom") ? ShowLetterRows() : SetKbLayout(name)

SetKbHints(on) {
    global kbHints := !!on
    IniWrite(kbHints, iniFile, "Keyboard", "keyHints")
    RedrawKeyboard()
}

SetShiftClear(on) {
    global kbShiftClear := !!on
    IniWrite(kbShiftClear, iniFile, "Keyboard", "shiftClear")
    RedrawKeyboard()
}

SetHoldDelay(ms) {
    global kbHoldMs := ms
    IniWrite(ms, iniFile, "Keyboard", "holdDelay")
}

; Forget every drawn key and draw the keyboard again (new letters or hints).
RedrawKeyboard() {
    global kbLayoutKey := "", kbCacheSize := ""
    if pad && kbBmp {
        RenderKeyboard()
        SetTimer(KbPrerender, -60)
    }
}

; ---- themes (lib\Theme.ahk) --------------------------------------------------
; Windows' own setting: do apps use the light theme?
SystemUsesLight() {
    try return RegRead("HKCU\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize", "AppsUseLightTheme") = 1
    return false
}

SetThemeColors() {
    global BG, BTN, BTN_HIT, PAD_BG, ACTIVE, FG, GRIP, KEY_BG, KEY_DARK, KEY_POPUP, KEY_HINT, THEME_INK, themeLight
    themeLight := SystemUsesLight()
    t := ThemeColors(themeName, themeLight)
    BG := t.bg, BTN := t.btn, BTN_HIT := t.hit, PAD_BG := t.pad, ACTIVE := t.active, FG := t.fg, GRIP := t.grip
    KEY_BG := t.key, KEY_DARK := t.keyDark, KEY_POPUP := t.popup, KEY_HINT := t.hint, THEME_INK := t.ink
}

; Windows' colour picker, starting at hex: the colour picked, or "".
PickColor(hex) {
    static saved := Buffer(64, 0xFF)
    p := A_PtrSize, cc := Buffer(p = 8 ? 72 : 36, 0)
    NumPut("uint", cc.Size, cc, 0), NumPut("ptr", settingsGui ? settingsGui.Hwnd : 0, cc, p)
    NumPut("uint", ThemeBGR(hex), cc, 3 * p), NumPut("ptr", saved.Ptr, cc, 4 * p)
    NumPut("uint", 0x3, cc, 5 * p)                   ; CC_RGBINIT | CC_FULLOPEN
    if !DllCall("comdlg32\ChooseColorW", "ptr", cc)
        return ""
    c := NumGet(cc, 3 * p, "uint")
    return Format("{:02X}{:02X}{:02X}", c & 0xFF, (c >> 8) & 0xFF, (c >> 16) & 0xFF)
}

; key: "customBack" or "customAccent". The theme changes to the user's own.
SetCustomColor(key, hex) {
    if !IsColor(hex)
        return
    t := THEMES["custom"]
    THEMES["custom"] := CustomTheme(key = "customBack" ? hex : t.bg, key = "customAccent" ? hex : IniRead(iniFile, "General", "customAccent", t.active))
    IniWrite(hex, iniFile, "General", key)
    SetTheme("custom")
    if settingsTheme
        settingsTheme.Choose(THEME_LIST.Length)
}

SetCustomInk(hex) {
    if !IsColor(hex)
        return
    IniWrite(hex, iniFile, "Pad", "inkCustom")
    INK_COLORS[-1][3] := ThemeBGR(hex)
    SetInk("inkColor", "custom")
    if settingsInk
        settingsInk.Choose(INK_COLORS.Length)
}

SetTheme(id) {
    global themeName := ThemeId(id)
    IniWrite(themeName, iniFile, "General", "theme")
    RefreshTheme()
}

; Repaint everything in the theme's colours: the bar is rebuilt, the pad recoloured.
RefreshTheme() {
    global kbCache, kbCacheSize
    SetThemeColors()
    BuildBar()
    if !pad
        return
    pad.BackColor := PAD_BG
    padGrip.Opt("Background" BTN), padGrip.SetFont("c" FG), padGrip.Redraw()
    btns := [padMicBtn, swapBtn, padUndoBtn, padRedoBtn, padCopyBtn, padPasteBtn, closeBtn, clearBtn, spaceBtn, backBtn, tabBtn, enterBtn, resizeBtn]
    for b in altBtns
        btns.Push(b)
    for b in btns
        for c in b.ctrls {
            if !(b.HasProp("draw") && c = b.icon)
                c.SetFont("c" FG)
            PaintCtrl(b, c, b.active ? ACTIVE : BTN)
        }
    if resizeGhost
        resizeGhost.BackColor := ACTIVE
    for k, hbm in kbCache
        DllCall("DeleteObject", "ptr", hbm)
    kbCache := Map(), kbCacheSize := ""
    CreateInkPen()
    PadLayout()
    RedrawInk()
}

; Windows switched between light and dark: follow it when the theme is "Match Windows".
OnSettingChange(wParam, lParam, *) {
    if wParam = 0x2F                                 ; SPI_SETWORKAREA: the taskbar moved or changed size
        return OnDisplayChange()
    if lParam && StrGet(lParam) = "ConvertibleSlateMode"      ; folded into a tablet, or back
        return CheckPosture()
    if themeName != "system" || !lParam || StrGet(lParam) != "ImmersiveColorSet"
        return
    if SystemUsesLight() != themeLight
        SetTimer(RefreshTheme, -300)
}

SetInk(key, value) {
    global inkColorName, inkWidthName
    if key = "inkColor"
        inkColorName := value
    else
        inkWidthName := value
    IniWrite(value, iniFile, "Pad", key)
    if pad {
        CreateInkPen()
        RedrawInk()
    }
}

; Round-capped ink pen in the colour and thickness from Settings.
CreateInkPen() {
    global inkPen
    color := ThemeBGR(THEME_INK), width := INK_WIDTHS[1][3]      ; Default: the theme's ink (dark on a light pad)
    for c in INK_COLORS
        if c[1] = inkColorName && A_Index > 1
            color := c[3]
    for wd in INK_WIDTHS
        if wd[1] = inkWidthName
            width := wd[3]
    lb := Buffer(16, 0)
    NumPut("uint", 0, "uint", color, lb)             ; BS_SOLID, colour
    old := inkPen
    inkPen := DllCall("ExtCreatePen", "uint", 0x10000, "uint", Max(1, Round(width * A_ScreenDPI / 96)), "ptr", lb, "uint", 0, "ptr", 0, "ptr")
    if old
        DllCall("DeleteObject", "ptr", old)
}

SetFsYield(on) {
    global fsYield := !!on
    IniWrite(fsYield, iniFile, "Bar", "hideBehindFullscreen")
    RaiseOnTop()
}

; ---- reset, export and import ----------------------------------------------------
; Settings are everything in PenBar.ini's setting sections except where the bar
; and pad sit and how big the pad is (see lib\Settings.ahk): those belong to
; one screen. Reset and import change the file, then restart PenBar so every
; part of it picks up the new settings, and open Settings again.

IniPairs(file, section) {
    try return ParseIniSection(IniRead(file, section))
    return []
}

ClearSharedSettings() {
    for sec in SETTINGS_SECTIONS
        for kv in IniPairs(iniFile, sec)
            if IsSharedSetting(sec, kv[1])
                IniDelete(iniFile, sec, kv[1])
}

RestartToSettings() {
    IniWrite(1, iniFile, "General", "openSettings")
    Reload()
}

ResetSettings() {
    if MsgBox("Put every setting back to its default?`n`nBar and pad positions are kept. PenBar restarts to apply the change.",
              "Reset PenBar settings", "OKCancel Icon? Default2 Owner" settingsGui.Hwnd) != "OK"
        return
    ClearSharedSettings()
    RestartToSettings()
}

ExportSettings() {
    SaveAll()
    path := FileSelect("S16", A_MyDocuments "\PenBar settings.ini", "Export PenBar settings", "PenBar settings (*.ini)")
    if path = ""
        return
    if !(path ~= "i)\.ini$")
        path .= ".ini"
    try ExportSettingsTo(path)
    catch as e
        return MsgBox("Couldn't save the settings file:`n" e.Message, "PenBar", "Icon! Owner" settingsGui.Hwnd)
    MsgBox("Settings exported to:`n" path, "PenBar", "Iconi Owner" settingsGui.Hwnd)
}

; Write the shared settings to path (replacing it). Returns how many.
ExportSettingsTo(path) {
    n := 0
    if FileExist(path)
        FileDelete(path)
    FileAppend("; PenBar " PENBAR_VERSION " settings, exported " FormatTime(, "yyyy-MM-dd HH:mm") "`n"
        . "; Import it from PenBar's Settings window on another device.`n", path, "UTF-16")
    for sec in SETTINGS_SECTIONS
        for kv in IniPairs(iniFile, sec)
            if IsSharedSetting(sec, kv[1])
                IniWrite(kv[2], path, sec, kv[1]), n++
    if !n                                            ; all defaults: still a file Import recognises
        IniWrite(kbLayoutName, path, "Keyboard", "layout")
    return n
}

; The settings in a file: [section, key, value] for each shared one.
ReadSettingsFile(path) {
    found := []
    for sec in SETTINGS_SECTIONS
        for kv in IniPairs(path, sec)
            if IsSharedSetting(sec, kv[1]) && !InStr(kv[2], "`n")
                found.Push([sec, kv[1], kv[2]])
    return found
}

; Replace the shared settings with found (from ReadSettingsFile).
ApplySettings(found) {
    ClearSharedSettings()
    for s in found
        IniWrite(s[3], iniFile, s[1], s[2])
}

ImportSettings() {
    path := FileSelect(1, A_MyDocuments, "Import PenBar settings", "PenBar settings (*.ini)")
    if path = ""
        return
    found := ReadSettingsFile(path)
    if !found.Length
        return MsgBox("That file has no PenBar settings in it.", "PenBar", "Icon! Owner" settingsGui.Hwnd)
    if MsgBox("Replace your settings with the " found.Length " from this file?`n`nSettings the file doesn't have go back to their defaults. "
              . "Bar and pad positions are kept. PenBar restarts to apply the change.",
              "Import PenBar settings", "OKCancel Icon? Owner" settingsGui.Hwnd) != "OK"
        return
    ApplySettings(found)
    RestartToSettings()
}

; ---- update check: the latest release on GitHub ------------------------------
; Asynchronous, so the bar never freezes while GitHub answers.
CheckForUpdate(silent := false) {
    static req := 0
    if req                                           ; already checking
        return
    SettingsStatusText("Checking GitHub...")
    try {
        req := ComObject("WinHttp.WinHttpRequest.5.1")
        req.Open("GET", "https://api.github.com/repos/z1ad/PenBar/releases/latest", true)
        req.SetRequestHeader("User-Agent", "PenBar/" PENBAR_VERSION)
        req.SetRequestHeader("Accept", "application/vnd.github+json")
        req.Send()
    } catch {
        req := 0
        return UpdateResult(silent, "Couldn't reach GitHub.")
    }
    start := A_TickCount
    Poll() {
        done := false, failed := false
        try done := req.WaitForResponse(0)
        catch
            failed := true
        if !done && !failed && A_TickCount - start < 15000
            return
        SetTimer(Poll, 0)
        r := req, req := 0
        if !done {
            try r.Abort()
            return UpdateResult(silent, "Couldn't reach GitHub.")
        }
        IniWrite(A_Now, iniFile, "General", "lastUpdateCheck")
        res := ReleaseCheck(r.Status, r.ResponseText, PENBAR_VERSION)   ; lib\Util.ahk
        UpdateResult(silent, res.msg, res.newer)
    }
    SetTimer(Poll, 250)
}

UpdateResult(silent, msg, newer := "") {
    global updLatest
    SettingsStatusText(msg)
    if newer != "" {
        if settingsDl
            settingsDl.Visible := true
        if updLatest != newer {
            updLatest := newer
            A_TrayMenu.Add("Download PenBar " newer, (*) => Run(PENBAR_URL "/releases/latest"))
        }
        if silent || !settingsGui
            TrayTip("Download it from the tray menu or Settings.", "PenBar " newer " is available")
    } else if !silent && !settingsGui {
        TrayTip(msg, "PenBar")
    }
}

SettingsStatusText(txt) {
    if settingsGui && settingsStatus
        try settingsStatus.Text := txt
}

; ============================================================================
; Tray menu + saving
; ============================================================================

BuildTrayMenu() {
    global delayMenu
    tm := A_TrayMenu
    tm.Add()
    tm.Add("Settings...", (*) => ShowSettings())
    tm.Add("Handwriting pad", (*) => TogglePad())
    tm.Add("Dock bar on right edge", (*) => SetMode("right"))
    tm.Add("Dock bar on top edge", (*) => SetMode("top"))
    tm.Add("Dock bar on bottom edge", (*) => SetMode("bottom"))
    tm.Add("Dock bar on left edge", (*) => SetMode("left"))
    tm.Add("Floating bar", (*) => SetMode("float"))
    tm.Add()
    tm.Add("Add a space after each word", ToggleAutoSpace)
    tm.Add("Undo outside the pad deletes last word (not Ctrl+Z)", ToggleUndoWord)
    tm.Add("Minimize bar when the keyboard is attached", ToggleAutoMin)
    tm.Add("Open pad when tapping a text field (tablet mode)", ToggleAutoOpen)
    tm.Add("Mouse clicks on a text field open it too", ToggleOpenOnClick)
    dm := Menu()
    dm.Add("Instant, offline (types straight into your app)", (*) => SetDictMode("offline"))
    dm.Add("Windows voice typing (Win+H)", (*) => SetDictMode("windows"))
    tm.Add("Dictation", dm)
    global dictMenu := dm
    tm.Add("Start with Windows", ToggleStartup)
    delayMenu := Menu()
    for ms, name in DELAYS
        delayMenu.Add(name, SetDelayFn(ms))
    tm.Add("Type text after a pause of", delayMenu)
    tm.Add("Reset bar and pad positions", ResetPositions)
    tm.Add()
    tm.Add("Check for updates", (*) => CheckForUpdate(false))
    tm.Add("About PenBar " PENBAR_VERSION " (GitHub)", (*) => Run(PENBAR_URL))
    UpdateTrayChecks()
}

SetDelayFn(ms) => (*) => SetDelay(ms)

UpdateTrayChecks() {
    tm := A_TrayMenu
    (mode = "right") ? tm.Check("Dock bar on right edge") : tm.Uncheck("Dock bar on right edge")
    (mode = "top") ? tm.Check("Dock bar on top edge") : tm.Uncheck("Dock bar on top edge")
    (mode = "bottom") ? tm.Check("Dock bar on bottom edge") : tm.Uncheck("Dock bar on bottom edge")
    (mode = "left") ? tm.Check("Dock bar on left edge") : tm.Uncheck("Dock bar on left edge")
    autoMin ? tm.Check("Minimize bar when the keyboard is attached") : tm.Uncheck("Minimize bar when the keyboard is attached")
    startup ? tm.Check("Start with Windows") : tm.Uncheck("Start with Windows")
    autoOpen ? tm.Check("Open pad when tapping a text field (tablet mode)") : tm.Uncheck("Open pad when tapping a text field (tablet mode)")
    openOnClick ? tm.Check("Mouse clicks on a text field open it too") : tm.Uncheck("Mouse clicks on a text field open it too")
    if IsSet(dictMenu) && dictMenu {
        (dictMode = "offline") ? dictMenu.Check("Instant, offline (types straight into your app)") : dictMenu.Uncheck("Instant, offline (types straight into your app)")
        (dictMode = "windows") ? dictMenu.Check("Windows voice typing (Win+H)") : dictMenu.Uncheck("Windows voice typing (Win+H)")
    }
    (mode = "float") ? tm.Check("Floating bar") : tm.Uncheck("Floating bar")
    autoSpace ? tm.Check("Add a space after each word") : tm.Uncheck("Add a space after each word")
    undoWord ? tm.Check("Undo outside the pad deletes last word (not Ctrl+Z)")
             : tm.Uncheck("Undo outside the pad deletes last word (not Ctrl+Z)")
    for ms, name in DELAYS
        (delayMs = ms) ? delayMenu.Check(name) : delayMenu.Uncheck(name)
}

ToggleAutoSpace(*) {
    global autoSpace := !autoSpace
    IniWrite(autoSpace, iniFile, "Pad", "autoSpace"), UpdateTrayChecks()
}

ToggleUndoWord(*) {
    global undoWord := !undoWord
    IniWrite(undoWord, iniFile, "Undo", "fallbackDeleteWord"), UpdateTrayChecks()
}

SetDelay(ms) {
    global delayMs := ms
    IniWrite(ms, iniFile, "Pad", "delay"), UpdateTrayChecks()
}

ResetPositions(*) {
    global barX := "", barY := "", dockY := "", dockX := "", padX := "", padY := "", barMonitor := ""
    for k in ["x", "y", "dockY", "dockX", "monitor"]
        try IniDelete(iniFile, "Bar", k)
    for k in ["x", "y"]
        try IniDelete(iniFile, "Pad", k)
    BuildBar()
    if pad {
        WinGetPos(, , &w, &h, pad)
        wa := WorkArea()
        WinMove(wa.l + (wa.r - wa.l - w) // 2, wa.b - h - 12, , , pad)
    }
}

; PenBar closes or restarts: Exit, Reset, Import, a second start, or Windows
; shutting down. The only exit handler, and it must return nothing: AutoHotkey
; takes any number but 0 as "don't exit" (DllCall returns 1 when it works).
Closing(*) {
    global tapHook
    SaveAll()
    StopDictation(true)
    SetTimer(HookTaps, 0)
    if tapHook
        DllCall("UnhookWindowsHookEx", "ptr", tapHook), tapHook := 0
}

SaveAll(*) {
    global barX, barY, dockY, dockX, padX, padY
    try {
        WinGetPos(&x, &y, , , bar)
        if mode = "right" || mode = "left"
            dockY := y, IniWrite(y, iniFile, "Bar", "dockY")
        else if mode = "top" || mode = "bottom"
            dockX := x, IniWrite(x, iniFile, "Bar", "dockX")
        else
            barX := x, barY := y, IniWrite(x, iniFile, "Bar", "x"), IniWrite(y, iniFile, "Bar", "y")
    }
    if pad {
        try {
            WinGetPos(&x, &y, , , pad)
            padX := x, padY := y
            IniWrite(x, iniFile, "Pad", "x"), IniWrite(y, iniFile, "Pad", "y")
        }
    }
}

#Include ui\Actions.ahk
#Include ui\Hotkeys.ahk
#Include ui\Idle.ahk
#Include ui\Profiles.ahk
#Include ui\Words.ahk
