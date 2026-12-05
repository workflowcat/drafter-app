// Why an insert did not land, said once (insert reliability, 6 December 2026). Every path that puts a deck or a voice
// take into another app ends in one of these causes and logs one line with it (`line`); the two causes that can mend
// themselves (no focused field, front app changed) get a short, bounded wait first (`next`). Pure: no AppKit, no
// Accessibility; the hooks are CaptureNote.putIn, ShotSend.paste, ShotAgain, PutBack.check and Talk.insertNext.
// Tests: tests/insert_outcome_rules.swift.
//
// What 15 days of the log showed (21 November to 5 December 2026, 150 deck puts):
//  - 5 "did not land" were false: the ⌘V went out while the target had the keys, the user moved to another app within
//    the 1.6 s the clipboard is held, and the check after that called it "the front app changed" (`afterPaste`).
//  - 3 were "no field (no focus)" in an Electron app the user had just clicked into: its tree was not awake yet (no
//    accessibility asks while the deck is up) and nothing waited for it (`next`).
//  - 4 were a second ↵ on the deck that came back: the switch watch had stopped, so the put went for the app the shot
//    was taken in and gave up at once (`goesHere`).
import Foundation

enum InsertOutcomeRules {
    /// The fixed set. The raw value is what the log says.
    enum Cause: String, CaseIterable {
        case noField = "no focused field"
        case frontChanged = "front app changed"
        case secureInput = "secure input"            // secure input, a password field, a password app
        case skippedApp = "skipped app"              // the user's skip list: Drafter is off there
        case notAccepted = "paste not accepted"      // the app lost a window or its field right after the ⌘V
        case mismatch = "read-back mismatch"         // the field was read and does not hold the text
        case timedOut = "timed out"
        case unknown = "unknown"
    }

    /// The cause behind a reason string of the code that found it: Capture.targetWhyNot ("front app moved",
    /// "no field (no focus)", "secure input", …), Focus.spot's why ("no focus", "password field", …) and
    /// PutRules.landed ("the front app changed during the paste", …). Anything else: unknown (the line keeps the words).
    static func cause(_ why: String?) -> Cause {
        guard let w = why?.lowercased(), !w.isEmpty else { return .unknown }
        if w.contains("secure input") || w.contains("password") { return .secureInput }
        if w.contains("skipped app") || w.contains("drafter is off") { return .skippedApp }
        if w.contains("front app") || w.contains("no front app") || w.contains("origin is drafter")
            || w.contains("terminal not in front") || w.contains("keys moved") { return .frontChanged }
        if w.contains("window closed") || w.contains("field is gone") || w.contains("not accepted") { return .notAccepted }
        if w.contains("no field") || w.contains("no focus") || w.contains("no text field") || w.contains("no app") { return .noField }
        if w.contains("read-back") || w.contains("mismatch") { return .mismatch }
        if w.contains("timed out") { return .timedOut }
        return .unknown
    }

    /// The one log line of an insert that did not land. `who`: "shot", "shot again", "voice", "quick"…; `to`: the
    /// app it was meant for; `front`: the app with the keys now; `step` of `steps`: how far a put in several pastes
    /// got (0: no paste went out); `waited`: ms spent waiting for a field; `detail`: the finder's own words, never the
    /// user's text. Bundle ids and numbers only.
    static func line(who: String, cause: Cause, to: String?, front: String?, step: Int = 0, steps: Int = 0,
                     waitedMs: Int = 0, detail: String = "", kept: Bool = true) -> String {
        var parts = ["to \(to.flatMap { $0.isEmpty ? nil : $0 } ?? "?")", "front \(front.flatMap { $0.isEmpty ? nil : $0 } ?? "?")"]
        if steps > 0 { parts.append("pasted \(max(0, min(step, steps))) of \(steps)") }
        if waitedMs > 0 { parts.append("waited \(waitedMs) ms") }
        let d = detail.trimmingCharacters(in: .whitespaces)
        if !d.isEmpty, d.lowercased() != cause.rawValue { parts.append(d) }
        return "\(who): insert did not land: \(cause.rawValue) (\(parts.joined(separator: ", ")))\(kept ? ", on the clipboard" : "")"
    }

    // MARK: the bounded wait

    /// Only these two can mend themselves in a moment: the user is still clicking into the field, or an Electron app's tree
    /// is waking up. Secure input, a password field and a skipped app never wait and never get a paste.
    static func waits(_ c: Cause) -> Bool { c == .noField || c == .frontChanged }
    /// How long a put waits for a field, and how often it looks.
    static let waitFor = 1.5, waitStep = 0.1

    enum Next: Equatable { case go, again, giveUp(Cause) }
    /// One look during the wait. `why` nil: a field is there, go. `secure`: secure input is on right now. `never`:
    /// the app with the keys is a password app (InsertRules.neverInto). A cause that cannot mend gives up at once; the
    /// two that can are looked at again until `waitFor` has passed, then give up with their own cause.
    static func next(why: String?, secure: Bool, never: Bool, elapsed: Double) -> Next {
        if secure || never { return .giveUp(.secureInput) }
        // a look that ran late (a stalled main thread) never pastes long after the wait is over
        if elapsed + 0.001 >= waitFor { return .giveUp(why.map(cause) ?? .noField) }
        guard let why else { return .go }
        let c = cause(why)
        guard waits(c) else { return .giveUp(c) }
        return elapsed + 0.001 >= waitFor ? .giveUp(c) : .again
    }

    // MARK: where a put goes when the user is in another app

    /// PutRules.goesHere sends a deck to the app the user is in only when the switch watch saw the user's own input before the
    /// switch. A switch nobody saw (the watch stopped at the first ↵, ran out, or the shot's own app was never known)
    /// used to go for the shot's app and so to the clipboard at once. The user is looking at the app in front and pressed
    /// ↵ on the deck: there. A switch the system made still brings the shot's app back (PutRules.way).
    static func goesHere(front: PutRules.Front, moved: PutRules.Moved) -> Bool {
        front == .other && moved != .system
    }

    // MARK: the check after the last ⌘V

    /// `keySoon`: who had the keys a moment after the last ⌘V (`soon` s); `keyLater`: who has them when the user's
    /// clipboard is back. The target had them at the paste and the user moved on after it: the paste went where it was
    /// meant to, and the field cannot be asked any more (nil; the window count still can). Else PutRules.landed.
    static let soon = 0.25
    static func afterPaste(target: Int32, keySoon: Int32?, keyLater: Int32?, windowsBefore: Int, windowsAfter: Int,
                           field: Bool) -> String? {
        if let s = keySoon, s == target, keyLater != target {
            return windowsAfter < windowsBefore ? "a window closed during the paste" : nil
        }
        return PutRules.landed(target: target, keyApp: keyLater, windowsBefore: windowsBefore, windowsAfter: windowsAfter, field: field)
    }
    static func movedOn(target: Int32, keySoon: Int32?, keyLater: Int32?) -> Bool { keySoon == target && keyLater != target }

    /// A put in several pastes that stopped part-way (InsertRules.stepMayGo said no).
    static func stopped(secure: Bool) -> Cause { secure ? .secureInput : .frontChanged }

    // MARK: voice

    /// Why a voice take is not put in right now, in the order Talk.insertNext asks (nil: it may go), with the words
    /// the strip says. Secure input, a password field and a skipped app come first and never wait.
    static func voiceBlock(secure: Bool, why: String, skipped: Bool, own: Bool, spot: Bool, pasteTarget: Bool) -> (cause: Cause, say: String)? {
        if secure || why == "secure input" { return (.secureInput, "Secure input is on here") }
        if why == "password field" { return (.secureInput, "A password field: not put in") }
        if skipped || why == "skipped app" { return (.skippedApp, "Drafter is off in this app") }
        if own { return (.frontChanged, "No text field here") }
        if !spot, !pasteTarget { return (.noField, "No text field here") }
        return nil
    }

    // MARK: the last insert again

    enum Last: Equatable { case voice, shot }
    /// Right Option twice (or `againKey`): the newer of the last voice take and the last deck put goes in again.
    /// Times in seconds since 1970; nil: there is none.
    static func again(voiceAt: Double?, shotAt: Double?) -> Last? {
        switch (voiceAt, shotAt) {
        case (nil, nil): return nil
        case (_?, nil): return .voice
        case (nil, _?): return .shot
        case (let v?, let s?): return s > v ? .shot : .voice
        }
    }
    /// A deck put is kept for "again" this long (in memory only: pictures are not held for ever).
    static let shotKept = 600.0
    static func shotFresh(at: Double?, now: Double) -> Bool { at.map { now - $0 >= 0 && now - $0 <= shotKept } ?? false }
}
