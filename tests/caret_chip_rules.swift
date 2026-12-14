import Foundation

// swiftc -parse-as-library app/Soft2Rules.swift app/CaretChipRules.swift tests/caret_chip_rules.swift -o app/build/caret-chip-rules-test && app/build/caret-chip-rules-test
// The caret chips' look (app/CaretChipRules.swift): each kind its hue and symbol, the key cap only when Tab takes the
// chip, the old "⇥ " lead gone from the words, and the pill's size.

@main
struct CaretChipRulesTest {
    static var failures = 0
    static func check(_ ok: Bool, _ what: String) { if !ok { print("FAIL: " + what); failures += 1 } }

    static func main() {
        typealias R = CaretChipRules
        check(R.look("snippet") == R.Look(fill: .cText, glyph: .onChip, symbol: nil), "a snippet is the text kind with its T")
        check(R.look("next") == R.look("snippet"), "boxed grey words look like a snippet")
        check(R.look("person").fill == .solid && R.look("email") == R.look("person"), "a person or a mail address is solid")
        check(R.look("proofread").fill == .main && R.look("pauseRewrite") == R.look("proofread") && R.look("reader") == R.look("proofread"), "a fix is the main colour")
        check(R.look("voice.better").fill == .cVoice, "words said are voice")
        check(R.look("lookup").symbol == "magnifyingglass" && R.look("lookup").fill == .cLink, "a lookup is link ink")
        check(R.look("availability").symbol == "calendar", "free times show a calendar")
        check(R.look("something new").fill == .cLink, "an unknown chip is link ink")
        // no blue anywhere, one hue per kind (the look's rule 5)
        for id in ["snippet", "person", "proofread", "preset", "lookup", "availability", "translate", "voice.x", "other"] {
            let l = R.look(id)
            check([.cText, .solid, .main, .cLink, .cVoice].contains(l.fill), "\(id): a board hue")
            for dark in [false, true] {
                check(S2RGBA.contrast(l.fill.rgba(dark: dark), l.glyph.rgba(dark: dark)) >= 3, "\(id): the glyph reads on its chip (\(dark ? "dark" : "light"))")
            }
        }
        check(R.key(tabTakes: true) == "⇥" && R.key(tabTakes: false) == nil, "the key cap only when Tab takes it")
        check(R.words("⇥ alex@example.com") == "alex@example.com" && R.words("Mila · phone") == "Mila · phone", "the old lead goes")
        check(R.width(words: 100, key: 24) == 6 + 24 + 8 + 100 + 8 + 24 + 12, "width with a key")
        check(R.width(words: 100, key: nil) == 6 + 24 + 8 + 100 + 12, "width without a key")
        check(R.height(words: 18, capH: 26) == 36 && R.height(words: 54, capH: 26) == 66, "height: the tip's, or the wrapped words'")
        if failures > 0 { print("\(failures) failed"); exit(1) }
        print("caret chip rules: all passed")
    }
}
