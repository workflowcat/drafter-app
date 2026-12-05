// swiftc -parse-as-library app/PutRules.swift app/InsertOutcomeRules.swift tests/insert_outcome_rules.swift -o app/build/insert-outcome-rules-test && app/build/insert-outcome-rules-test
import Foundation

@main
struct InsertOutcomeRulesTest {
    static var failed = 0
    static func check(_ ok: Bool, _ what: String, line: Int = #line) { if !ok { failed += 1; print("FAIL line \(line): \(what)") } }

    static func main() {
        typealias R = InsertOutcomeRules
        let me: Int32 = 1, chat: Int32 = 20, notes: Int32 = 30

        // 1. one cause from the fixed set, from the words of the code that found it
        check(R.cause("no field (no focus)") == .noField, "deck: no focus")
        check(R.cause("no focus") == .noField, "Focus.spot: no focus")
        check(R.cause("No text field here") == .noField, "voice: no text field")
        check(R.cause("front app moved") == .frontChanged, "deck: front app moved")
        check(R.cause("front app moved by unknown") == .frontChanged, "deck: moved by unknown")
        check(R.cause("front app moved (Drafter)") == .frontChanged, "deck: Drafter in front")
        check(R.cause("front app moved, then no field (no focus)") == .frontChanged, "brought back, still not there")
        check(R.cause("no front app") == .frontChanged, "nobody in front")
        check(R.cause("terminal not in front") == .frontChanged, "terminal gone")
        check(R.cause("the front app changed during the paste") == .frontChanged, "after the paste: another app")
        check(R.cause("secure input") == .secureInput, "secure input")
        check(R.cause("no field (secure input)") == .secureInput, "secure input, seen by the field read")
        check(R.cause("no field (password field)") == .secureInput, "a password field is secure input")
        check(R.cause("A password field: not put in") == .secureInput, "voice: password field")
        check(R.cause("skipped app") == .skippedApp, "skipped app")
        check(R.cause("no field (skipped app)") == .skippedApp, "skipped app, seen by the field read")
        check(R.cause("a window closed during the paste") == .notAccepted, "a window closed")
        check(R.cause("the field is gone") == .notAccepted, "the field went")
        check(R.cause("read-back unsure") == .mismatch, "read-back")
        check(R.cause("timed out") == .timedOut, "timed out")
        check(R.cause(nil) == .unknown && R.cause("") == .unknown && R.cause("something new") == .unknown, "unknown")
        check(R.Cause.allCases.count == 8, "a small fixed set")
        for c in R.Cause.allCases where c != .unknown { check(R.cause(c.rawValue) == c, "\(c.rawValue) reads back as itself") }

        // 2. the one line: who, the cause, both apps, how far it got, how long it waited; never the text
        check(R.line(who: "shot", cause: .noField, to: "com.example.chat", front: "com.example.chat", steps: 2, waitedMs: 1500, detail: "no field (no focus)")
              == "shot: insert did not land: no focused field (to com.example.chat, front com.example.chat, pasted 0 of 2, waited 1500 ms, no field (no focus)), on the clipboard",
              "the deck's line")
        check(R.line(who: "voice", cause: .mismatch, to: "com.example.notes", front: nil, kept: false)
              == "voice: insert did not land: read-back mismatch (to com.example.notes, front ?)", "voice, nothing copied")
        check(R.line(who: "shot", cause: .secureInput, to: nil, front: "com.example.chat", step: 1, steps: 2, kept: false)
              == "shot: insert did not land: secure input (to ?, front com.example.chat, pasted 1 of 2)", "stopped part-way")
        check(R.line(who: "shot", cause: .unknown, to: "", front: "", step: 3, steps: 2, detail: "something new").contains("unknown (to ?, front ?, pasted 2 of 2, something new)"),
              "unknown keeps the steps reached and the finder's words")
        check(!R.line(who: "voice", cause: .secureInput, to: "a", front: "a", detail: "secure input").contains("secure input, secure input")
              && !R.line(who: "voice", cause: .secureInput, to: "a", front: "a", detail: "secure input").hasSuffix("secure input), on the clipboard"),
              "a detail that only repeats the cause is left out")
        check(R.line(who: "x", cause: .timedOut, to: "a", front: "b").hasPrefix("x: insert did not land: timed out"), "every line starts the same way")

        // 3. the bounded wait: only no field and front changed wait, and only for waitFor
        check(R.waits(.noField) && R.waits(.frontChanged), "the two that can mend")
        for c in [R.Cause.secureInput, .skippedApp, .notAccepted, .mismatch, .timedOut, .unknown] { check(!R.waits(c), "\(c.rawValue) never waits") }
        check(R.next(why: nil, secure: false, never: false, elapsed: 0) == .go, "a field: go")
        check(R.next(why: "no field (no focus)", secure: false, never: false, elapsed: 0) == .again, "no field: look again")
        check(R.next(why: "front app moved", secure: false, never: false, elapsed: 0.7) == .again, "front changed: look again")
        check(R.next(why: "no field (no focus)", secure: false, never: false, elapsed: R.waitFor) == .giveUp(.noField), "no field after the wait: give up")
        check(R.next(why: "front app moved", secure: false, never: false, elapsed: 9) == .giveUp(.frontChanged), "front changed after the wait")
        check(R.next(why: nil, secure: false, never: false, elapsed: 1.2) == .go, "the field came up during the wait")
        check(R.next(why: nil, secure: false, never: false, elapsed: R.waitFor) == .giveUp(.noField), "a look that ran late never pastes")
        check(R.waitFor <= 2 && R.waitStep > 0 && R.waitFor / R.waitStep <= 30, "bounded: 2 s and 30 looks at most")
        // never a paste under secure input, into a password field, a password app or a skipped app; and no wait there
        check(R.next(why: nil, secure: true, never: false, elapsed: 0) == .giveUp(.secureInput), "secure input wins over a field")
        check(R.next(why: nil, secure: false, never: true, elapsed: 0) == .giveUp(.secureInput), "a password app wins over a field")
        check(R.next(why: "secure input", secure: false, never: false, elapsed: 0) == .giveUp(.secureInput), "secure input: at once")
        check(R.next(why: "no field (password field)", secure: false, never: false, elapsed: 0) == .giveUp(.secureInput), "password field: at once")
        check(R.next(why: "skipped app", secure: false, never: false, elapsed: 0) == .giveUp(.skippedApp), "skipped app: at once")
        check(R.next(why: "something new", secure: false, never: false, elapsed: 0) == .giveUp(.unknown), "unknown: at once")

        // 4. where the deck goes with another app in front
        check(R.goesHere(front: .other, moved: .user), "he moved there himself: there")
        check(R.goesHere(front: .other, moved: .unknown), "no switch seen (a second ↵ on the deck that came back): there")
        check(!R.goesHere(front: .other, moved: .system), "the system handed the focus over: the shot's app comes back")
        check(!R.goesHere(front: .target, moved: .unknown) && !R.goesHere(front: .drafter, moved: .user) && !R.goesHere(front: .none, moved: .user),
              "the shot's app, Drafter or nobody in front: as before")
        check(PutRules.goesHere(front: .other, moved: .user) && !PutRules.goesHere(front: .other, moved: .unknown), "the old rule is the narrower one")

        // 5. after the last ⌘V
        check(R.afterPaste(target: chat, keySoon: chat, keyLater: notes, windowsBefore: 1, windowsAfter: 1, field: false) == nil,
              "the target had the keys at the paste, he moved on after: it went in")
        check(R.movedOn(target: chat, keySoon: chat, keyLater: notes) && !R.movedOn(target: chat, keySoon: chat, keyLater: chat)
              && !R.movedOn(target: chat, keySoon: nil, keyLater: notes), "moved on only when it was seen there first")
        check(R.afterPaste(target: chat, keySoon: chat, keyLater: notes, windowsBefore: 2, windowsAfter: 1, field: false) == "a window closed during the paste",
              "moved on, but the target lost a window")
        check(R.afterPaste(target: chat, keySoon: notes, keyLater: notes, windowsBefore: 1, windowsAfter: 1, field: true) == "the front app changed during the paste",
              "another app had the keys right at the paste")
        check(R.afterPaste(target: chat, keySoon: nil, keyLater: notes, windowsBefore: 1, windowsAfter: 1, field: true) == "the front app changed during the paste",
              "not seen at the paste: as before")
        check(R.afterPaste(target: chat, keySoon: chat, keyLater: chat, windowsBefore: 1, windowsAfter: 1, field: true) == nil, "still there, a field: in")
        check(R.afterPaste(target: chat, keySoon: chat, keyLater: chat, windowsBefore: 1, windowsAfter: 1, field: false) == "the field is gone", "still there, no field")
        check(R.afterPaste(target: chat, keySoon: me, keyLater: chat, windowsBefore: 1, windowsAfter: 1, field: true) == nil, "back at the target with a field: in")
        check(R.soon < 0.5, "the look right after the paste is sooner than the shortest clipboard hold")
        check(R.stopped(secure: true) == .secureInput && R.stopped(secure: false) == .frontChanged, "a put stopped part-way")

        // 6. voice: the order of the reasons, and the words on the strip
        let v = { (secure: Bool, why: String, skipped: Bool, own: Bool, spot: Bool, paste: Bool) in
            R.voiceBlock(secure: secure, why: why, skipped: skipped, own: own, spot: spot, pasteTarget: paste) }
        check(v(false, "ok", false, false, true, false) == nil, "a spot: go")
        check(v(false, "mid-line", false, false, false, true) == nil, "no spot but a paste target: go")
        check(v(true, "ok", false, false, true, true)?.cause == .secureInput, "secure input first")
        check(v(false, "secure input", false, false, false, false)?.say == "Secure input is on here", "secure input, the words")
        check(v(false, "password field", false, false, false, true)?.cause == .secureInput
              && v(false, "password field", false, false, false, true)?.say == "A password field: not put in", "password field")
        check(v(false, "ok", true, false, true, true)?.cause == .skippedApp && v(false, "skipped app", false, false, false, false)?.say == "Drafter is off in this app", "skipped app")
        check(v(false, "ok", false, true, true, true)?.cause == .frontChanged, "Drafter itself in front")
        check(v(false, "no focus", false, false, false, false)?.cause == .noField && v(false, "no focus", false, false, false, false)?.say == "No text field here", "no field")
        check(v(true, "password field", true, true, false, false)?.cause == .secureInput, "secure input wins over everything")

        // 7. the last insert again: the newer of the take and the deck
        check(R.again(voiceAt: nil, shotAt: nil) == nil, "nothing yet")
        check(R.again(voiceAt: 100, shotAt: nil) == .voice && R.again(voiceAt: nil, shotAt: 100) == .shot, "the only one")
        check(R.again(voiceAt: 100, shotAt: 200) == .shot && R.again(voiceAt: 200, shotAt: 100) == .voice, "the newer one")
        check(R.again(voiceAt: 100, shotAt: 100) == .voice, "a tie: the take, as before")
        check(R.shotFresh(at: 1000, now: 1000 + R.shotKept) && !R.shotFresh(at: 1000, now: 1001 + R.shotKept) && !R.shotFresh(at: nil, now: 5)
              && !R.shotFresh(at: 1000, now: 900), "a deck is kept for a while only")

        print(failed == 0 ? "insert outcome rules: all passed" : "insert outcome rules: \(failed) failed")
        exit(failed == 0 ? 0 : 1)
    }
}
