; Words.ahk - the word list of the chosen language, the words the user has
; taught PenBar, and capitals at the start of a sentence. The decisions are in
; lib\Words.ahk and lib\History.ahk.

LearnedFile() => RegExReplace(iniFile, "i)\.ini$") ".learned.txt"      ; next to the settings, on this PC only

; Load the list for the chosen language; the user's own words come first.
; WORDS: the words, WORD_KEYS: the same without accents and capitals.
UseLanguage() {
    global wordLang, WORDS, WORD_KEYS, wordKnown, kbTemplates
    wordLang := LanguageFor(langChoice, DllCall("GetUserDefaultUILanguage", "ushort"))
    text := ""
    try text := FileRead(WordFile(wordLang), "UTF-8")
    list := ParseWordList(text, wordLang != "en")
    mine := learnWords ? LearnedWords() : []
    loop mine.Length                                 ; the newest first
        list.InsertAt(A_Index, mine[-A_Index])
    WORDS := list, WORD_KEYS := [], wordKnown := Map(), kbTemplates := Map()
    WORD_KEYS.Capacity := list.Length
    for w in list
        WORD_KEYS.Push(k := WordKey(w)), wordKnown[k] := 1
}

WordFile(lang) {
    if !A_IsCompiled
        return PENBAR_DIR (lang = "en" ? "\words.txt" : "\words\" lang ".txt")
    DirCreate(A_AppData "\PenBar")
    dest := A_AppData "\PenBar\words" (lang = "en" ? "" : "-" lang) ".txt"
    try switch lang {                                ; FileInstall starts its line so Ahk2Exe bundles the file
        case "en":
            FileInstall("words.txt", dest, 1)
        case "cs":
            FileInstall("words\cs.txt", dest, 1)
        case "da":
            FileInstall("words\da.txt", dest, 1)
        case "de":
            FileInstall("words\de.txt", dest, 1)
        case "es":
            FileInstall("words\es.txt", dest, 1)
        case "fr":
            FileInstall("words\fr.txt", dest, 1)
        case "it":
            FileInstall("words\it.txt", dest, 1)
        case "hu":
            FileInstall("words\hu.txt", dest, 1)
        case "nl":
            FileInstall("words\nl.txt", dest, 1)
        case "nb":
            FileInstall("words\nb.txt", dest, 1)
        case "pl":
            FileInstall("words\pl.txt", dest, 1)
        case "pt":
            FileInstall("words\pt.txt", dest, 1)
        case "ro":
            FileInstall("words\ro.txt", dest, 1)
        case "fi":
            FileInstall("words\fi.txt", dest, 1)
        case "sv":
            FileInstall("words\sv.txt", dest, 1)
        case "tr":
            FileInstall("words\tr.txt", dest, 1)
    }
    return dest
}

SetLanguage(id) {
    global langChoice := id
    IniWrite(id, iniFile, "Keyboard", "language")
    UseLanguage(), HideAlts()
    StopDictation(true)                              ; it starts again in the new language
    UpdateBarStates()
}

; ---- handwriting ---------------------------------------------------------------

; Recognizer context for the chosen language, or Windows' own choice.
InkContext() {
    static told := ""
    if LanguageLocale(langChoice) {
        try {
            rec := ComObject("msinkaut.InkRecognizers").GetDefaultRecognizer(LanguageLocale(langChoice))
            for id in rec.Languages
                if (id & 0x3FF) = (LanguageLocale(langChoice) & 0x3FF)
                    return rec.CreateRecognizerContext()
        }
        if told != langChoice {
            told := langChoice
            TrayTip("Handwriting for this language isn't installed. Add it in Windows Settings > Time & language > Language (language options).", "PenBar")
        }
    }
    return ComObject("msinkaut.InkRecognizerContext")
}

; ---- words of the user's own ------------------------------------------------------

LearnedWords() {
    try return ParseWordList(FileRead(LearnedFile(), "UTF-8"), true)
    return []
}

; A word was finished on the keyboard or written by hand. Words PenBar doesn't
; know are counted in memory and kept once they have been used three times;
; never what goes into a password box.
LearnWord(typed) {
    if !learnWords || typed = "" || wordKnown.Has(WordKey(typed)) || FieldIsSecret()
        return
    w := CountWord(wordCounts, typed)
    if w = "" || LearnedWords().Length >= LEARN_MAX
        return
    try FileAppend(w "`n", LearnedFile(), "UTF-8-RAW")
    WORDS.InsertAt(1, w), WORD_KEYS.InsertAt(1, WordKey(w)), wordKnown[WordKey(w)] := 1
    if settingsLearned
        settingsLearned.Text := ForgetLabel()
}

LearnText(text) {
    for w in StrSplit(text, [" ", "`n", "`t"], ".,;:!?…()[]{}«»“”" Chr(34))
        if !(w ~= "[\d@/\\_]")
            LearnWord(w)
}

; Is the text box with the focus one for a password? Can't tell: yes.
FieldIsSecret() {
    if secretField != ""
        return secretField
    try {
        if DllCall("IsHungAppWindow", "ptr", WinExist("A"))
            return true
        el := FocusedElement()
        return !el || UiaBool(el, 30019)             ; IsPassword
    }
    return true
}

SetLearnWords(on) {
    global learnWords := !!on, wordCounts := Map()
    IniWrite(learnWords, iniFile, "Keyboard", "learnWords")
    UseLanguage()
}

ForgetLabel() => "Forget my words (" LearnedWords().Length ")"

ForgetWords() {
    global wordCounts := Map()
    try FileDelete(LearnedFile())
    UseLanguage()
    if settingsLearned
        settingsLearned.Text := ForgetLabel()
}

; ---- sentences -------------------------------------------------------------------

; After each change to the text: does the next letter start a sentence?
UpdateAutoCap() {
    global kbAuto
    on := autoCaps && hist.Length && NewSentence(HistText(hist))
    if on = kbAuto
        return
    kbAuto := on
    if padVisible
        RenderKeyboard()
}

SetAutoCaps(on) {
    global autoCaps := !!on
    IniWrite(autoCaps, iniFile, "Keyboard", "autoCapitals")
    UpdateAutoCap()
}

SetDoubleSpace(on) {
    global spaceTwice := !!on
    IniWrite(spaceTwice, iniFile, "Keyboard", "doubleSpace")
}

; Space, twice quickly after a word: a full stop and one space.
SpaceKey(*) {
    global redoStack, kbWord
    static last := 0
    quick := A_TickCount - last < 500, last := A_TickCount
    if quick && spaceTwice {
        EnsureTarget()
        if HistValid() && (sp := DoubleSpace(HistText(hist))) != "" {
            last := 0, redoStack := [], kbWord := ""
            Out("{Backspace " StrLen(sp) "}"), OutText(". ")
            hist.Push({s: ". ", removed: sp})
            MarkHist()
            return
        }
    }
    TypeTracked(" ", "{Space}")
}
