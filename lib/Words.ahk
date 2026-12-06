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
; and a capital first letter when the user started the word with one.
DisplayWord(w, capital := false) {
    d := WORD_DISPLAY.Has(w) ? WORD_DISPLAY[w] : w
    return capital ? StrUpper(SubStr(d, 1, 1)) SubStr(d, 2) : d
}

; Up to n longer words that start with what has been typed (the list is most
; common first). A capital first letter is kept.
Completions(words, typed, n) {
    pre := StrLower(StrReplace(typed, "'"))
    res := []
    if pre = "" || n < 1
        return res
    cap := SubStr(typed, 1, 1) ~= "[A-Z]"
    for w in words {
        if StrLen(w) > StrLen(pre) && SubStr(w, 1, StrLen(pre)) == pre {
            res.Push(DisplayWord(w, cap))
            if res.Length = n
                break
        }
    }
    return res
}

; The word list file: one word a line, lower case, each once, in order.
ParseWordList(text) {
    list := [], seen := Map()
    loop parse text, "`n", "`r" {
        w := StrLower(Trim(A_LoopField))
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
; (centers: letter -> [x, y]). 0 if a letter isn't on the keyboard.
WordPath(w, centers) {
    pts := [], last := ""
    loop parse w {
        if !centers.Has(A_LoopField)
            return 0
        if A_LoopField != last
            pts.Push(centers[A_LoopField])
        last := A_LoopField
    }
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
        if !centers.Has(f) || !centers.Has(l)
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
