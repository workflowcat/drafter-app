// swiftc -parse-as-library app/WelcomeRules.swift tests/welcome_rules.swift -o app/build/welcome-rules-test && app/build/welcome-rules-test
// Welcome's main button: Next on steps 1 to 5, Done on 6, and Next on the profile step saves what was changed.
import Foundation

@main
enum WelcomeRulesTest {
    static func main() {
        var failed = 0
        func check(_ ok: Bool, _ what: String) { if !ok { failed += 1; print("FAIL: \(what)") } }
        typealias W = WelcomeRules
        check((1...6).map { W.word(step: $0) } == ["Next", "Next", "Next", "Next", "Next", "Done"], "the words")
        for s in [1, 3, 4, 5] { check(W.press(step: s, edited: true, name: "") == .go(s + 1), "step \(s): to the next one") }
        check(W.press(step: 2, edited: false, name: "") == .go(3), "an untouched profile can be skipped")
        check(W.press(step: 2, edited: true, name: "Ana") == .saveThenGo(3), "a changed profile is saved first")
        check(W.press(step: 2, edited: true, name: "  ") == .needsName, "changed without a name: stays, nothing lost")
        check(W.press(step: 6, edited: true, name: "Ana") == .finish, "the last step closes")
        print(failed == 0 ? "welcome rules: all passed" : "welcome rules: \(failed) failed")
        exit(failed == 0 ? 0 : 1)
    }
}
