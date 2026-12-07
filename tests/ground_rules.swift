// swiftc -parse-as-library app/GroundRules.swift tests/ground_rules.swift -o app/build/ground-rules-test && app/build/ground-rules-test
// A panel's painted drop and ledge live in a ground panel behind it: the interactive window is the card alone (the
// size it had before Soft 2), the ground reaches round it and holds the card where the window is.
import Foundation
import CoreGraphics

@main
enum GroundRulesTest {
    static var failed = 0
    static func check(_ ok: Bool, _ what: String) { if !ok { failed += 1; print("FAIL: \(what)") } }
    static func main() {
        typealias G = GroundRules
        let card = CGRect(x: 400, y: 300, width: 640, height: 470)
        check(G.interactive(card: card) == card && G.interactive(card: card).size == CGSize(width: 640, height: 470), "Pick: the window is main's 640x470 card")
        let g = G.frame(owner: card, .all(56))
        check(g == CGRect(x: 344, y: 244, width: 752, height: 582), "Pick: the ground reaches 56 round the card")
        check(g.contains(card), "the ground holds the whole card")
        let f = G.face(owner: card.size, .all(56))
        check(f == CGRect(x: 56, y: 56, width: 640, height: 470), "the card's place in the ground view")
        // the deck: only its 6 pt ledge under it
        let deck = CGRect(x: 10, y: 100, width: 300, height: 400), dg = G.frame(owner: deck, .under(6))
        check(dg == CGRect(x: 10, y: 94, width: 300, height: 406), "deck: the ground adds the ledge under it only")
        check(G.face(owner: deck.size, .under(6)) == CGRect(x: 0, y: 0, width: 300, height: 400), "deck: the card at the top of the ground view")
        check(G.frame(owner: deck, .all(0)) == deck, "no reach: the ground is the window")
        print(failed == 0 ? "ground rules: all passed" : "ground rules: \(failed) failed")
        if failed > 0 { exit(1) }
    }
}
