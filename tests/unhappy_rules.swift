// swiftc -parse-as-library app/UnhappyRules.swift app/Soft2Rules.swift tests/unhappy_rules.swift -o app/build/unhappy-rules-test && app/build/unhappy-rules-test
// Which short messages say something did not work, which say there is nothing; made-up words only.
import Foundation

@main struct UnhappyChecks {
    static func main() {
        var bad = 0
        func check(_ ok: Bool, _ what: String) { if !ok { bad += 1; print("FAIL " + what) } }
        let wrong = ["Microphone could not start", "No mic signal", "No microphone signal", "Recording was not saved", "Note was not saved",
                     "No speech found in the call", "No final transcript · review in Voice history", "Transcription timed out · review in Recordings",
                     "Not saved: the engine is not answering", "Could not save: the disk is full", "Capture needs Screen Recording for Drafter",
                     "Calendar access is off (System Settings › Privacy › Calendars)", "Тут немає поля для тексту", "Text has changed",
                     "Selection changed; revised text copied", "The shot's picture is gone", "No audio in this recording", "The field changed under the words",
                     "Notes changed elsewhere. Your draft is kept. Copy it before reloading.", "Other side not recorded: call audio did not start",
                     "The field takes no picture · it is on the clipboard", "Audio is no longer available (voice clips are kept for 14 days)",
                     "Finish the voice take first", "shot.png is gone", "Send to… is not ready yet", "Claude gave no answer", "Not audio or video: plan.txt"]
        for w in wrong { check(UnhappyRules.tone(w) == .wrong, "wrong: " + w) }
        for n in ["Nothing matches", "Nothing to undo", "No matching calls.", "No text on the clipboard", "No free times in the next week", "No other version", "Heard nothing", "Only a text has parts to pick"] {
            check(UnhappyRules.tone(n) == .nothing, "nothing: " + n)
        }
        for f in ["Saved", "Copied · ⌘V to paste", "On the clipboard", "Notes saved", "Replaced · ⌫ puts it back", "Learned: could not", "Saved · «not saved»",
                  "Already reading this recording", "Notebook opened", "", String(repeating: "word ", count: 40) + "could not"] {
            check(UnhappyRules.tone(f) == .fine, "fine: " + f)
        }
        for s in ["Could not combine: no room", "This recording has no audio to play", "Could not save the details: x", "No snippet with that key.", "Combining 3 into one recording…"] {
            check(NoticeRules.shows(s, optionsShown: false), "noticed: " + s)
        }
        for s in ["", "▶ Playing · 6 s", "3 picked · ⌘⇧E Combine", "Lantern · 1 of 3 · ↵ what to do · esc"] { check(!NoticeRules.shows(s, optionsShown: false), "has its own place: " + s) }
        check(!NoticeRules.shows("snippet · click to run", optionsShown: true), "under the command's own list")
        check(UnhappyRules.tone("This recording has no audio to play") == .wrong && UnhappyRules.tone("Could not combine: no room") == .wrong, "no tick")
        check(NoticeRules.busy("Combining 3 into one recording…") && !NoticeRules.busy("Saved"), "no tick while it runs")
        // each state's still moment shows what makes it that state
        func pose(_ s: S2CharState) -> S2CharPose { S2CharMotion.pose(s, calm: false, size: 64, t: UnhappyRules.moment(s), reduceMotion: false) }
        check(pose(.wrong).dropOpacity > 0.9 && pose(.wrong).bodyDegrees > 6, "went wrong leans with its drop out")
        check(pose(.asleep).zzOpacity > 0.9, "asleep shows its z z")
        check(pose(.idle).pupil.x > 2.5 && pose(.idle).eyeScaleY > 0.99, "idle looks aside with its eye open")
        check(!S2CharMotion.pose(.wrong, calm: true, size: 24, t: 0.9, reduceMotion: false).showDots, "calm has no satellite dots")
        print(bad == 0 ? "unhappy rules ok" : "\(bad) failed"); exit(bad == 0 ? 0 : 1)
    }
}
