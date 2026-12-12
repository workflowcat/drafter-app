// Welcome's main button (owner, 12 December 2026: it said Done on every step and closed the window): Next on steps 1 to 5,
// Done on the last. Next never skips saving: a changed profile on step 2 is saved first. Pure; the window is
// app/Welcome.swift. Test: tests/welcome_rules.swift.
import Foundation

enum WelcomeRules {
    static let last = 6, profile = 2
    static func word(step: Int) -> String { step >= last ? "Done" : "Next" }

    enum Press: Equatable {
        case go(Int)            // to this step
        case saveThenGo(Int)    // save the profile, go only when it was written
        case needsName          // changed fields but no name: Save is off too; stay and say so
        case finish             // the last step: close Welcome
    }
    static func press(step: Int, edited: Bool, name: String) -> Press {
        if step >= last { return .finish }
        guard step == profile, edited else { return .go(step + 1) }
        return name.trimmingCharacters(in: .whitespaces).isEmpty ? .needsName : .saveThenGo(step + 1)
    }
}
