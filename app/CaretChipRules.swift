// A chip at the caret in Soft 2 (map 1.4 several fixes, 1.6 snippet, 1.7 person detail, 1.8 lookup, the boxed grey
// words): the caret tip's paper pill with a round glyph chip for what it offers, its words, and the key that takes it.
// Which chip gets which hue and symbol, and whether a key cap shows, is here; the key itself is KeyRules.tabRunsChip's
// (a chip Tab does not take shows no key: a click runs it). Look only: nothing here changes what a key does.
// swiftc -parse-as-library app/Soft2Rules.swift app/CaretChipRules.swift tests/caret_chip_rules.swift -o app/build/caret-chip-rules-test && app/build/caret-chip-rules-test
import Foundation

enum CaretChipRules {
    struct Look: Equatable {
        let fill: S2Token, glyph: S2Token
        /// An SF Symbol, or nil for the text kind's own "T" (S2Kind.textGlyph).
        let symbol: String?
    }

    /// The glyph chip for a chip's action id. Kinds keep the board's hues: a snippet or grey words are text, a person
    /// is solid, a fix is the main colour, words said are voice, anything that looks up or opens is link ink.
    static func look(_ id: String) -> Look {
        switch id {
        case "snippet", "next": return Look(fill: .cText, glyph: .onChip, symbol: nil)
        case "person", "email": return Look(fill: .solid, glyph: .onSolid, symbol: "person")
        case "proofread", "reader", "pauseRewrite": return Look(fill: .main, glyph: .onMain, symbol: "checkmark")
        case "preset": return Look(fill: .cLink, glyph: .onLink, symbol: "link")
        case "lookup": return Look(fill: .cLink, glyph: .onLink, symbol: "magnifyingglass")
        case "availability", "fact": return Look(fill: .cLink, glyph: .onLink, symbol: "calendar")
        case "translate": return Look(fill: .cLink, glyph: .onLink, symbol: "globe")
        default:
            if id.hasPrefix("voice.") { return Look(fill: .cVoice, glyph: .onChip, symbol: "mic") }
            return Look(fill: .cLink, glyph: .onLink, symbol: "doc.text")
        }
    }

    /// The key cap a chip shows: ⇥ when Tab takes it, none when only a click runs it.
    static func key(tabTakes: Bool) -> String? { tabTakes ? "⇥" : nil }

    /// The words: the chip's text without the old "⇥ " lead (the key cap says it now).
    static func words(_ chip: String) -> String { chip.hasPrefix("⇥ ") ? String(chip.dropFirst(2)) : chip }

    /// The pill's parts left to right (points): 6 in, a 24 pt glyph chip, 8, the words, then 8 and the key cap, 12 out
    /// (12 out with no key). Height: the caret tip's (a key cap on its ledge and 5 above and below), or the words' own
    /// with 6 above and below when they wrap (the pause rewrite).
    static let lead: CGFloat = 6, chip: CGFloat = 24, gap: CGFloat = 8, tail: CGFloat = 12, padV: CGFloat = 5
    static func width(words: CGFloat, key: CGFloat?) -> CGFloat {
        lead + chip + gap + words + (key.map { gap + $0 } ?? 0) + tail
    }
    static func height(words: CGFloat, capH: CGFloat) -> CGFloat { max(capH + 2 * padV, words + 12) }
}
