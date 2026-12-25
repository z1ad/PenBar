; Words.ahk - word suggestions and swipe typing.
;
; Pure decisions only, like TapRules.ahk: the word list, the key centres and
; the swipe are passed in, so tests\run-tests.ahk can check them.

; Words in the list are stored without apostrophes or capitals.
WORD_DISPLAY := Map("i", "I", "im", "I'm", "ive", "I've", "id", "I'd", "dont", "don't", "doesnt", "doesn't",
    "didnt", "didn't", "isnt", "isn't", "arent", "aren't", "wasnt", "wasn't", "werent", "weren't",
    "cant", "can't", "couldnt", "couldn't", "wouldnt", "wouldn't", "shouldnt", "shouldn't", "wont", "won't",
    "thats", "that's", "whats", "what's", "theres", "there's", "lets", "let's", "youre", "you're",
    "youve", "you've", "monday", "Monday", "tuesday", "Tuesday", "wednesday", "Wednesday",
    "thursday", "Thursday", "friday", "Friday", "saturday", "Saturday", "sunday", "Sunday",
    "january", "January", "february", "February", "april", "April", "june", "June", "july", "July",
    "september", "September", "october", "October", "november", "November", "december", "December",
    "microsoft", "Microsoft", "google", "Google")

; How a word from the list is typed: its apostrophes and capitals put back,
; and a capital first letter when the user started the word with one. Only the
; English list needs them put back; other lists have the words as they are
; written.
DisplayWord(w, capital := false, lang := "en") {
    d := lang = "en" && WORD_DISPLAY.Has(w) ? WORD_DISPLAY[w] : w
    return capital ? KbCapital(SubStr(d, 1, 1), lang = "tr") SubStr(d, 2) : d
}

; Up to n longer words that start with what has been typed (the list is most
; common first). A capital first letter is kept. Accents may be left out:
; "ecol" and "écol" both find "école", and "ete" finds "été".
; keys: the words as WordKey gives them, when they aren't plain a to z.
Completions(words, typed, n, keys := 0, lang := "en") {
    exact := StrLower(StrReplace(StrReplace(typed, "’", "'"), "'"))
    pre := WordKey(typed), res := []
    if pre = "" || n < 1
        return res
    accents := !(exact == pre), len := StrLen(pre)
    cap := !(SubStr(typed, 1, 1) == StrLower(SubStr(typed, 1, 1)))
    for i, w in words {
        k := keys ? keys[i] : w
        if SubStr(k, 1, len) == pre && !(StrLower(w) == exact)
            && (!accents || SubStr(StrLower(StrReplace(w, "'")), 1, StrLen(exact)) == exact) {
            res.Push(DisplayWord(w, cap, lang))
            if res.Length = n
                break
        }
    }
    return res
}

; Letters with an accent, as the plain letters people type instead.
WORD_FOLD := Map()
for pair in [["a", "àáâãäåāăą"], ["c", "çćč"], ["d", "ďđð"], ["e", "èéêëēęě"], ["g", "ğģ"], ["i", "ìíîïīıį"], ["l", "ĺľł"], ["n", "ñńňņ"],
    ["o", "òóôõöøőō"], ["r", "řŕ"], ["s", "śšşș"], ["t", "ťţț"], ["u", "ùúûüūůűų"], ["y", "ýÿ"], ["z", "źżž"], ["ss", "ß"], ["ae", "æ"], ["oe", "œ"]]
    loop parse pair[2]
        WORD_FOLD[A_LoopField] := pair[1]

; A word without capitals, apostrophes and accents: "L'été" -> "lete".
WordKey(w) {
    w := StrReplace(StrReplace(StrLower(w), "'"), "’")
    if !(w ~= "[^ -~]")                              ; plain letters: most words
        return w
    out := ""
    loop parse w
        out .= WORD_FOLD.Has(A_LoopField) ? WORD_FOLD[A_LoopField] : A_LoopField
    return out
}

; The word list file: one word a line, each once, in order. Lower case, unless
; the list has the words as they are written (German nouns).
ParseWordList(text, asWritten := false) {
    list := [], seen := Map()
    loop parse text, "`n", "`r" {
        w := asWritten ? Trim(A_LoopField) : StrLower(Trim(A_LoopField))
        if w != "" && !seen.Has(w)
            seen[w] := 1, list.Push(w)
    }
    return list
}

Dist(a, b) => Sqrt((a[1] - b[1]) ** 2 + (a[2] - b[2]) ** 2)

PathLength(pts) {
    d := 0
    loop pts.Length - 1
        d += Dist(pts[A_Index], pts[A_Index + 1])
    return d
}

; n evenly spaced points along a path.
Resample(pts, n) {
    total := PathLength(pts)
    if pts.Length < 2 || total = 0 {
        out := []
        loop n
            out.Push(pts[1])
        return out
    }
    step := total / (n - 1), out := [pts[1]], acc := 0
    i := 2, prev := pts[1]
    while i <= pts.Length && out.Length < n {
        cur := pts[i], d := Dist(prev, cur)
        if acc + d >= step && d > 0 {
            t := (step - acc) / d
            q := [prev[1] + t * (cur[1] - prev[1]), prev[2] + t * (cur[2] - prev[2])]
            out.Push(q), prev := q, acc := 0
        } else {
            acc += d, prev := cur, i++
        }
    }
    while out.Length < n
        out.Push(pts[-1])
    return out
}

SWIPE_POINTS := 24

; The ideal swipe for a word: through the centre of each of its letters
; (centers: letter -> [x, y]). An accented letter without a key of its own is
; its plain letter's key. 0 if a letter isn't on the keyboard.
WordPath(w, centers) {
    pts := [], last := ""
    loop parse StrLower(StrReplace(w, "'")) {
        for c in centers.Has(A_LoopField) ? [A_LoopField] : StrSplit(WordKey(A_LoopField)) {
            if !centers.Has(c)
                return 0
            if c != last
                pts.Push(centers[c])
            last := c
        }
    }
    if !pts.Length
        return 0
    return Resample(pts, SWIPE_POINTS)
}

; The best n words for a swipe path, best first. Only words that start and
; end near the keys where the swipe starts and ends are compared; the shape
; counts most, then where it starts and ends, then how common the word is.
; cache: a Map kept between calls (word -> ideal swipe).
SwipeRank(path, words, centers, keyUnit, cache, n := 4) {
    if path.Length < 2 || !centers.Count
        return []
    kw := keyUnit
    up := Resample(path, SWIPE_POINTS)
    s0 := path[1], s1 := path[-1]
    scored := []
    for rank, w in words {
        if StrLen(w) < 2
            continue
        f := SubStr(w, 1, 1), l := SubStr(w, -1)
        if !centers.Has(f) && !centers.Has(f := SubStr(WordKey(f), 1, 1))      ; a capital, or no key for the accent
            continue
        if !centers.Has(l) && !centers.Has(l := SubStr(WordKey(l), -1))
            continue
        if Dist(centers[f], s0) > kw * 1.3 || Dist(centers[l], s1) > kw * 1.3
            continue
        tpl := cache.Has(w) ? cache[w] : cache[w] := WordPath(w, centers)
        if !tpl
            continue
        d := 0
        loop SWIPE_POINTS
            d += Dist(up[A_Index], tpl[A_Index])
        d := d / SWIPE_POINTS + 0.6 * Dist(tpl[1], s0) + 0.9 * Dist(tpl[SWIPE_POINTS], s1)
        scored.Push([d / kw + 0.25 * Ln(rank + 1) / Ln(words.Length + 1), w])
    }
    best := []
    loop Min(n, scored.Length) {
        bi := 1
        for i, sc in scored
            if sc[1] < scored[bi][1]
                bi := i
        best.Push(scored.RemoveAt(bi)[2])
    }
    return best
}

; ---- languages ---------------------------------------------------------------------
; Languages with a word list (words.txt, words\xx.txt), and the Windows locale
; that handwriting needs: [id, name, locale].
LANGUAGES := [["en", "English", 0x409], ["cs", "Čeština", 0x405], ["da", "Dansk", 0x406], ["de", "Deutsch", 0x407], ["es", "Español", 0xC0A],
    ["fr", "Français", 0x40C], ["it", "Italiano", 0x410], ["hu", "Magyar", 0x40E], ["nl", "Nederlands", 0x413], ["nb", "Norsk bokmål", 0x414],
    ["pl", "Polski", 0x415], ["pt", "Português", 0x416], ["ro", "Română", 0x418], ["fi", "Suomi", 0x40B], ["sv", "Svenska", 0x41D],
    ["tr", "Türkçe", 0x41F]]

LanguageLocale(id) {
    for l in LANGUAGES
        if l[1] = id
            return l[3]
    return 0
}

; The language to use: the chosen one, or for "auto" the one of Windows
; (locale), English when there is no list for it. The low 10 bits of a locale
; are its language: any kind of French is "fr".
LanguageFor(choice, locale) {
    if LanguageLocale(choice)
        return choice
    for l in LANGUAGES
        if (l[3] & 0x3FF) = (locale & 0x3FF)
            return l[1]
    return "en"
}

; ---- words of the user's own ----------------------------------------------------------
LEARN_AFTER := 3, LEARN_MAX := 1000

; A word was typed. counts: word key -> {n, w} for words not in the list, only
; in memory. Returns the word once it has been typed often enough, else "".
CountWord(counts, typed) {
    w := RegExReplace(typed, "^['’]+|['’]+$"), key := WordKey(w)
    if StrLen(key) < 3 || StrLen(key) > 30
        return ""
    if !counts.Has(key)
        counts[key] := {n: 0, w: w}
    c := counts[key], c.n++
    if w == StrLower(w)                              ; a capital may only have been the start of a sentence
        c.w := w
    if c.n < LEARN_AFTER
        return ""
    counts.Delete(key)
    return c.w
}
