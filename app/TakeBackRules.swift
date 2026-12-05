// The user's word wins (6 December 2026): the one rule every correcting path asks before it changes a word. Pure, so it
// compiles alone in tests (tests/take_back_rules.swift); the app side is the last extension in app/Autocorrect.swift.
//
// The rule. Once the user has undone a correction (Backspace right after it, the chip, or simply typing their own word
// again over the corrected one), that word is never corrected again in that field for the rest of the run, by any path:
// the fix at Space (typo or layout), the "→ word" offer, the Fix chip, edit marks. The second undo of the same word, in
// another field or another run, puts it on the keep list for good (CorrectionRules.kept). For a minute after an undo a
// near variant of the word (a letter or two away) is not pulled to the refused word either: the user is still working
// on it by hand.
//
// Why (15 days of one live log, 21 November - 5 December 2026, counts only): 3,048 fixes at Space, 1,225 followed by a
// Backspace under half a second (the fix stays) and 311 by a later one (taken back). The same word was then corrected
// again within 15 s after 155 of the 1,225 and 28 of the 311, and after 5 of 14 chip undos, every time by the fix at
// Space. Nothing remembered the refusal past the next Space, and typing the word again was not an undo at all.
import Foundation

enum TakeBackRules {
    /// Typing the original again over a correction counts while the correction is this fresh (FixMarks keeps its line as long).
    static let retypeWithin = 120.0
    /// After an undo, near variants of the word are left alone for this long.
    static let handsOff = 60.0
    /// Characters before the word that must be the same for "the same place".
    static let headLength = 24

    /// A word as the keep list holds it: no space or punctuation around it, lowercase, a no-break space as a space.
    static func key(_ word: String) -> String {
        word.replacingOccurrences(of: "\u{A0}", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: .punctuationCharacters).lowercased()
    }

    /// The last word before the caret and what stands before it. `before` may end with the one space just typed.
    static func last(_ before: String) -> (word: String, head: String) {
        var t = before.replacingOccurrences(of: "\u{A0}", with: " ")
        if t.hasSuffix(" ") { t.removeLast() }
        let word = String(t.reversed().prefix { !$0.isWhitespace }.reversed())
        return (word, String(t.dropLast(word.count).suffix(headLength)))
    }

    struct Fix: Equatable { let field: Int, old: String, new: String, head: String, at: Double }
    struct Refusal: Equatable { let field: Int, old: String, new: String, at: Double }

    struct State {
        /// Per field: words never corrected there again this run.
        private(set) var kept: [Int: Set<String>] = [:]
        /// Put back with Backspace or typed again, not yet seen standing (`settle`): protected meanwhile.
        private(set) var unsure: [Int: Set<String>] = [:]
        private(set) var fixes: [Fix] = []
        private(set) var refusals: [Refusal] = []
        private var counted = Set<String>()
        init() {}

        /// A correction went in. `before`: the text before the caret just before it, ending with the user's word
        /// (and the space after it, if one was typed).
        mutating func fixed(old: String, new: String, before: String, field: Int, at: Double) {
            let o = TakeBackRules.key(old), n = TakeBackRules.key(new)
            guard !o.isEmpty, o != n else { return }
            fixes.append(Fix(field: field, old: o, new: n, head: TakeBackRules.last(before).head, at: at))
            if fixes.count > 12 { fixes.removeFirst() }
        }

        /// At a word end: the user typed their own word again where a correction of it stood. The correction, to undo.
        func retyped(before: String, field: Int, at: Double) -> Fix? {
            let (word, head) = TakeBackRules.last(before), w = TakeBackRules.key(word)
            guard !w.isEmpty else { return nil }
            return fixes.last { $0.field == field && $0.old == w && $0.head == head && at - $0.at <= TakeBackRules.retypeWithin && at >= $0.at }
        }

        /// The user undid the correction of `old` (to `new`) in this field. `sure`: an explicit undo (the chip); a
        /// Backspace or a retype is `settle`d once the word is seen standing. True = it counts one towards the keep
        /// list now (once per word and field).
        @discardableResult mutating func undo(old: String, new: String, field: Int, at: Double, sure: Bool) -> Bool {
            let o = TakeBackRules.key(old), n = TakeBackRules.key(new)
            guard !o.isEmpty else { return false }
            fixes.removeAll { $0.field == field && $0.old == o }
            refusals.append(Refusal(field: field, old: o, new: n, at: at))
            if refusals.count > 12 { refusals.removeFirst() }
            if sure || kept[field]?.contains(o) == true {
                unsure[field]?.remove(o); kept[field, default: []].insert(o)
                return counted.insert("\(field) \(o)").inserted
            }
            unsure[field, default: []].insert(o)
            return false
        }

        /// A little later: does the word the user got back still stand? If so it is kept in this field for the run
        /// (true = count one towards the keep list); if the user went on changing it, it was their own typo: forgotten.
        @discardableResult mutating func settle(old: String, field: Int, stands: Bool) -> Bool {
            let o = TakeBackRules.key(old)
            guard unsure[field]?.remove(o) != nil else { return false }
            guard stands else { return false }
            kept[field, default: []].insert(o)
            return counted.insert("\(field) \(o)").inserted
        }

        /// The word could not be looked at again (the user left the field): it stays theirs in this field for the run,
        /// and does not count towards the keep list.
        mutating func hold(old: String, field: Int) {
            let o = TakeBackRules.key(old)
            if unsure[field]?.remove(o) != nil { kept[field, default: []].insert(o) }
        }

        /// Asked by every correcting path: must `word` be left as it is in this field? `target` is what the path
        /// would put in its place.
        func blocked(_ word: String, target: String, field: Int, at: Double) -> Bool {
            let w = TakeBackRules.key(word), t = TakeBackRules.key(target)
            guard !w.isEmpty else { return false }
            if kept[field]?.contains(w) == true || unsure[field]?.contains(w) == true { return true }
            return refusals.contains { $0.field == field && $0.new == t && w != t && at >= $0.at && at - $0.at <= TakeBackRules.handsOff
                && CorrectionRules.distance(w, $0.old) <= 2 }
        }

        /// The field is gone (the app keeps a bounded list of them).
        mutating func forget(field: Int) {
            kept[field] = nil; unsure[field] = nil
            counted = counted.filter { !$0.hasPrefix("\(field) ") }
            fixes.removeAll { $0.field == field }; refusals.removeAll { $0.field == field }
        }
    }
}
