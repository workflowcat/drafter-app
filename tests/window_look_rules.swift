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
        // a place's clicks: its whole drawn row at main's height, a named exception; nothing else may grow
        let row = CGSize(width: 206, height: 42), hit = W.placeHit(row: row)
        check(hit == CGRect(x: 0, y: 0, width: 206, height: 42), "a place takes clicks over its whole drawn row")
        check(!W.noLarger(hit.size, than: W.mainPlace), "the row is larger than main's button")
        check(W.allowed(hit.size, main: W.mainPlace, exception: "place", row: row), "allowed as the named exception for page navigation")
        check(!W.allowed(hit.size, main: W.mainPlace), "without the exception it fails")
        check(!W.allowed(hit.size, main: W.mainPlace, exception: "insert", row: row), "an exception nobody named fails")
        check(!W.allowed(CGSize(width: 206, height: 44), main: W.mainPlace, exception: "place", row: CGSize(width: 206, height: 44)), "the exception keeps main's height")
        check(!W.allowed(CGSize(width: 220, height: 42), main: W.mainPlace, exception: "place", row: row), "the exception stays inside the drawn row")
        check(W.placeHit(row: CGSize(width: 206, height: 50)) == CGRect(x: 0, y: 4, width: 206, height: 42), "a taller row: main's height, centred")
        check(W.placeHit(row: CGSize(width: 54, height: 42)).size == W.mainPlace, "the compact rail's button is main's")
        check(W.rowH <= W.mainPlace.height, "a row is never taller than main's button")
        check(W.exceptions.count == 1, "one named exception only")
        // keys: as the board
        check(!W.showsKey("Journal") && !W.showsKey("Settings") && !W.showsKey("Help"), "Journal, Settings and Help show no key")
        check(["Names", "Links & Files", "Dictionary", "Snippets"].allSatisfy(W.showsKey), "the places with room show their key")
        check(!W.showsKey("What Drafter sees"), "the longest name has no room for its cap")
        // the lights: where they go for macOS 26's title bar, another title bar, full screen and the compact rail
        let mac = W.macLights
        check(!W.lightsFit(mac, titlebarH: 32), "where macOS puts them the lights sit on the sidebar's edge")
        let moved = W.lightFrames(mac: mac, titlebarH: 32, sidebar: true, fullScreen: false)
        check(moved.map(\.origin) == [CGPoint(x: 21, y: 16), CGPoint(x: 44, y: 16), CGPoint(x: 67, y: 16)], "moved 12 right and 7 down")
        check(moved.map(\.size) == mac.map(\.size), "their size is AppKit's")
        check(W.lightsFit(moved, titlebarH: 32), "moved, they are inside the sidebar and the title bar")
        let low = W.lightFrames(mac: mac.map { $0.offsetBy(dx: 0, dy: -2) }, titlebarH: 28, sidebar: true, fullScreen: false)
        check(low.allSatisfy { $0.maxY <= 26 }, "a 28 pt title bar: kept 2 pt inside it")
        check(W.lightFrames(mac: mac, titlebarH: 32, sidebar: true, fullScreen: true) == mac, "full screen: left to AppKit")
        check(W.lightFrames(mac: mac, titlebarH: 32, sidebar: false, fullScreen: false) == mac, "the compact rail: left to AppKit")
        let other = [CGRect(x: 7, y: 6, width: 16, height: 16), CGRect(x: 29, y: 6, width: 16, height: 16), CGRect(x: 51, y: 6, width: 16, height: 16)]
        let o = W.lightFrames(mac: other, titlebarH: 32, sidebar: true, fullScreen: false)
        check(o[0] == CGRect(x: 19, y: 13, width: 16, height: 16) && W.lightsFit(o, titlebarH: 32), "another macOS layout: moved the same way, still inside")
        let f = CGRect(x: 9, y: 18, width: 14, height: 14)
        check(W.topLeft(f, barH: 32) == CGRect(x: 9, y: 0, width: 14, height: 14) && W.appKit(W.topLeft(f, barH: 32), barH: 32) == f, "AppKit's y-up frame and back")
        print(failed == 0 ? "window look rules: all passed" : "window look rules: \(failed) failed")
        exit(failed == 0 ? 0 : 1)
    }
}
