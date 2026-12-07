// ⌫ as the very next key after Drafter replaced the user's words (a pause rewrite, a Claude voice cleanup, a voice
// edit): the user's own text comes back. Moved out of the ⌥Tab rework list when Rework was cut (owner, 7 December 2026,
// Soft 2 build step 17); the behaviour is the same as before.
import AppKit

enum TakeBack {
    struct Done { let el: AXUIElement; let old: String; let new: String; let revision: Int; let at: Date }
    static var last: Done?

    /// Backspace as the very next key after the replacement: the user's own text comes back.
    static func run() -> Bool {
        guard let d = last, Keys.shared.inputRevision == d.revision + 1, Date().timeIntervalSince(d.at) < 60 else { last = nil; return false }
        last = nil
        guard let now = Focus.focused(), CFEqual(now, d.el), Focus.before(now)?.hasSuffix(Fixer.norm(d.new)) ?? false else { return false }
        DispatchQueue.main.async {
            Fields.left(d.new.count, shift: true)
            Focus.paste(d.old)
            log("rework taken back")
        }
        return true
    }
}
