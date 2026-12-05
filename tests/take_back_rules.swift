import Foundation

// swiftc -parse-as-library app/TakeBackRules.swift app/CorrectionRules.swift tests/take_back_rules.swift -o app/build/take-back-rules-test && app/build/take-back-rules-test

@main struct TakeBackRulesTests {
    static var failed = 0
    static func check(_ ok: Bool, _ what: String, line: Int = #line) { if !ok { failed += 1; print("FAIL line \(line): \(what)") } }

    static func main() {
        typealias R = TakeBackRules
        let chat = 1, note = 2
        // made-up words: "blorf" is the user's word, "blurb" what the typo fix makes of it; "зорбик" and "зорик" the same in Ukrainian
        check(R.key(" Blorf, ") == "blorf" && R.key("«Зорбик»\u{A0}") == "зорбик", "key: no space, punctuation or capitals")
        check(R.last("so the blorf ") == ("blorf", "so the "), "last word and its head, space typed")
        check(R.last("so the\u{A0}blorf") == ("blorf", "so the "), "no-break space, no space typed yet")
        check(R.last("blorf ") == ("blorf", ""), "field start")

        // 1. undo by Backspace: protected at once, kept in the field once it stands, counted once
        var s = R.State()
        var counts: [String: Int] = [:]
        s.fixed(old: "blorf ", new: "blurb ", before: "so the blorf ", field: chat, at: 100)
        check(!s.blocked("blorf", target: "blurb", field: chat, at: 100), "nothing undone yet: the fix may run")
        check(!s.undo(old: "blorf", new: "blurb ", field: chat, at: 101, sure: false), "a Backspace undo waits for the word to stand")
        check(s.blocked("blorf", target: "blurb", field: chat, at: 101.5), "protected while it waits")
        if s.settle(old: "blorf", field: chat, stands: true) { CorrectionRules.takeBack("blorf", counts: &counts) }
        check(counts["blorf"] == 1 && !CorrectionRules.kept(counts).contains("blorf"), "one undo: counted, not on the keep list yet")
        check(s.blocked("blorf", target: "blurb", field: chat, at: 9_000), "never again in this field this run")
        check(s.blocked("blorf", target: "bloat", field: chat, at: 9_000), "whatever the new word would be")
        check(!s.blocked("blorf", target: "blurb", field: note, at: 9_000), "another field: still corrected once")
        check(!s.settle(old: "blorf", field: chat, stands: true), "settled once only")

        // the user went on deleting into the word: it was their own typo, nothing is learned
        var own = R.State()
        own.fixed(old: "blorf ", new: "blurb ", before: "blorf ", field: chat, at: 0)
        own.undo(old: "blorf", new: "blurb", field: chat, at: 0.6, sure: false)
        check(!own.settle(old: "blorf", field: chat, stands: false), "edited: not counted")
        check(!own.blocked("blorf", target: "blurb", field: chat, at: 200), "edited: the word is corrected again later")
        check(own.blocked("blor", target: "blurb", field: chat, at: 30), "but hands off its variants for a minute")
        check(!own.blocked("blor", target: "blurb", field: chat, at: 61), "the minute ends")

        // 2. undo by retyping: the same word at the same place after a correction
        var t = R.State()
        t.fixed(old: "blorf ", new: "blurb ", before: "so the blorf ", field: chat, at: 100)
        check(t.retyped(before: "so the blurb ", field: chat, at: 100.2) == nil, "the corrected word standing is no retype")
        check(t.retyped(before: "so the blorf ", field: note, at: 103) == nil, "another field is no retype")
        check(t.retyped(before: "and then a blorf ", field: chat, at: 103) == nil, "the same typo elsewhere in the text is no retype")
        check(t.retyped(before: "so the blorf ", field: chat, at: 100 + R.retypeWithin + 1) == nil, "too late is no retype")
        let again = t.retyped(before: "so the\u{A0}blorf ", field: chat, at: 103)
        check(again?.new == "blurb", "typed again over the correction: an undo, no key and no popup")
        if let f = again { t.undo(old: f.old, new: f.new, field: chat, at: 103, sure: false) }
        check(t.blocked("blorf", target: "blurb", field: chat, at: 103), "left alone at this Space")
        check(t.retyped(before: "so the blorf ", field: chat, at: 104) == nil, "one correction is undone once")
        check(t.settle(old: "blorf", field: chat, stands: true), "it stands 2 s later: counts as one take-back")
        check(t.blocked("blorf", target: "blurb", field: chat, at: 9_000), "and stays for the run")

        // twice, in any field: on the keep list for good
        s.fixed(old: "blorf ", new: "blurb ", before: "blorf ", field: note, at: 300)
        if s.undo(old: "blorf", new: "blurb", field: note, at: 301, sure: true) { CorrectionRules.takeBack("blorf", counts: &counts) }
        check(counts["blorf"] == 2 && CorrectionRules.kept(counts).contains("blorf"), "second undo, another field: kept for good")
        check(!s.undo(old: "blorf", new: "blurb", field: note, at: 302, sure: true), "the chip twice in one field counts once")

        // 3. the second correcting path tries again (the "→ word" offer, the Fix chip, edit marks ask the same question)
        check(s.blocked("blorf", target: "bloat", field: chat, at: 400) && s.blocked("blorf,", target: "blurb", field: note, at: 400), "any path, any target, punctuation around it")
        var v = R.State()
        v.fixed(old: "blorf ", new: "blurb ", before: "blorf ", field: chat, at: 0)
        v.undo(old: "blorf", new: "blurb", field: chat, at: 1, sure: true)
        check(v.blocked("blorfs", target: "blurb", field: chat, at: 5), "a variant is not pulled to the refused word")
        check(!v.blocked("blorfs", target: "blorfus", field: chat, at: 5), "a variant may go to another word")
        check(!v.blocked("glimp", target: "blurb", field: chat, at: 5), "a far word may go to the refused one")
        check(!v.blocked("blurb", target: "blurb", field: chat, at: 5), "the refused word itself is not a variant")

        // 4. two different words
        check(!s.blocked("glimp", target: "glimpse", field: chat, at: 400), "another word is corrected as before")
        s.fixed(old: "glimp ", new: "glimpse ", before: "a glimp ", field: chat, at: 500)
        s.undo(old: "glimp", new: "glimpse", field: chat, at: 501, sure: true)
        check(s.blocked("glimp", target: "glimpse", field: chat, at: 502) && s.blocked("blorf", target: "blurb", field: chat, at: 502), "each word on its own")

        // 5. case differences
        check(s.blocked("Blorf", target: "Blurb", field: chat, at: 600) && s.blocked("BLORF", target: "blurb", field: chat, at: 600), "capitals do not matter")
        var c = R.State()
        c.fixed(old: "Blorf ", new: "Blurb ", before: "The Blorf ", field: chat, at: 0)
        check(c.retyped(before: "The blorf ", field: chat, at: 2) != nil, "retyped in another case: still the user's word")

        // 6. a Ukrainian and an English word, a layout fix
        var u = R.State()
        u.fixed(old: "зорик ", new: "зорбик ", before: "це мій зорик ", field: chat, at: 0)
        u.fixed(old: "pjhbr ", new: "зорик ", before: "pjhbr ", field: note, at: 0)
        check(u.retyped(before: "це мій зорик ", field: chat, at: 3)?.new == "зорбик", "Ukrainian word typed again")
        u.undo(old: "зорик", new: "зорбик", field: chat, at: 3, sure: false)
        check(u.settle(old: "Зорик", field: chat, stands: true), "it stands: counted")
        check(u.blocked("зорик", target: "зорбик", field: chat, at: 500) && !u.blocked("blorf", target: "blurb", field: chat, at: 500), "Ukrainian kept, English untouched")
        u.undo(old: "pjhbr", new: "зорик", field: note, at: 1, sure: true)
        check(u.blocked("pjhbr", target: "зорик", field: note, at: 2), "a layout fix taken back stays in the user's letters")

        // a forgotten field
        // the user left the field before the word could be looked at again: it stays theirs there, uncounted
        var h = TakeBackRules.State()
        h.undo(old: "blorf", new: "blur", field: chat, at: 0, sure: false)
        h.hold(old: "blorf", field: chat)
        check(h.blocked("blorf", target: "blur", field: chat, at: 500), "left the field: the word is still not corrected there")
        check(!h.settle(old: "blorf", field: chat, stands: true), "held: nothing left to count")
        h.forget(field: chat)
        check(!h.blocked("blorf", target: "blur", field: chat, at: 500), "the field is gone: forgotten")
        u.forget(field: chat)
        check(!u.blocked("зорик", target: "зорбик", field: chat, at: 600), "forgotten field")

        print(failed == 0 ? "PASS take-back rules" : "\(failed) failed")
        exit(failed == 0 ? 0 : 1)
    }
}
