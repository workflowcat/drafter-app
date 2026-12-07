// swiftc -parse-as-library app/WindowLookRules.swift tests/window_look_rules.swift -o app/build/window-look-rules-test && app/build/window-look-rules-test
// The main window's Soft 2 shell: the sidebar only where the page keeps main's room, places that take clicks over
// main's 54 x 42 at most, the keys the sidebar shows, and the window's lights inside the sidebar and the title bar.
import Foundation
import CoreGraphics

@main
enum WindowLookRulesTest {
    static var failed = 0
    static func check(_ ok: Bool, _ what: String) { if !ok { failed += 1; print("FAIL: \(what)") } }
    static func main() {
        typealias W = WindowLookRules
        // the sidebar: the full one at the window's usual size, the compact rail at main's smallest
        check(W.side(window: 1040) == .full, "1040 wide: the full sidebar")
        check(W.side(window: 520) == .compact, "520 wide (main's smallest): the compact rail")
        check(W.pageWidth(window: 520) == 520 - 68, "compact: the page keeps main's room")
        for w in stride(from: CGFloat(520), through: 2000, by: 2) {
            if W.pageWidth(window: w) < W.mainLeastPage { check(false, "\(w) wide: the page is narrower than main's least (\(W.pageWidth(window: w)))") }
        }
        let edge = W.fullColumn + W.pad + W.mainLeastPage
        check(W.side(window: edge) == .full && W.side(window: edge - 1) == .compact, "the switch is where the page would drop under main's least")
        check(W.pageWidth(window: 1040) == 1040 - 8 - 226 - 14 - 14, "1040 wide: the page beside the sidebar")
        // a place's clicks: main's 54 x 42 at most, at the row's start, in the row
        let row = CGSize(width: 206, height: 42), hit = W.placeHit(row: row)
        check(W.noLarger(hit.size, than: W.mainPlace), "a place takes clicks over main's 54 x 42 at most")
        check(hit == CGRect(x: 0, y: 0, width: 54, height: 42), "the click area is the row's start")
        check(CGRect(origin: .zero, size: row).contains(hit), "the click area is inside the row")
        check(W.placeHit(row: CGSize(width: 54, height: 42)).size == W.mainPlace, "the compact rail's button is main's")
        check(W.placeHit(row: CGSize(width: 206, height: 50)) == CGRect(x: 0, y: 4, width: 54, height: 42), "a taller row: the area centred in it")
        check(W.rowH <= W.mainPlace.height, "a row is never taller than main's button")
        check(!W.noLarger(CGSize(width: 206, height: 42), than: W.mainPlace), "a whole row would be larger than main's: it fails")
        // keys: as the board
        check(!W.showsKey("Journal") && !W.showsKey("Settings") && !W.showsKey("Help"), "Journal, Settings and Help show no key")
        check(["Names", "Links", "Screen", "Words", "Snippets"].allSatisfy(W.showsKey), "the five other places show their key")
        // the lights
        let mac = [CGPoint(x: 9, y: 9), CGPoint(x: 32, y: 9), CGPoint(x: 55, y: 9)]
        check(!W.lightsFit(mac), "where macOS puts them the lights sit on the sidebar's edge")
        let moved = W.lights(at: mac)
        check(W.lightsFit(moved), "moved, the lights are inside the sidebar and inside the title bar")
        check(moved[0] == CGPoint(x: 21, y: 16), "the first light's new place")
        print(failed == 0 ? "window look rules: all passed" : "window look rules: \(failed) failed")
        exit(failed == 0 ? 0 : 1)
    }
}
