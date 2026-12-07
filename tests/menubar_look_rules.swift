// swiftc -parse-as-library app/Soft2Rules.swift app/MenuBarLookRules.swift tests/menubar_look_rules.swift -o app/build/menubar-look-test && app/build/menubar-look-test
// The menu-bar menu's Soft 2 look: which of today's rows carry a mark, the state light, and that the menu never grows.
import Foundation
import CoreGraphics

@main
enum MenuBarLookTest {
    static var failed = 0
    static func check(_ ok: Bool, _ what: String) { if !ok { failed += 1; print("FAIL: \(what)") } }

    static func main() {
        typealias R = MenuBarLookRules
        check(R.mark(.meeting) == R.Mark(symbol: "mic.fill", tint: .cVoice), "meeting notes: the board's red mic (Record)")
        check(R.mark(.clipboard)?.tint == .cClip, "clipboard history: the board's green copy mark")
        check(R.mark(.openDrafter)?.tint == nil && R.mark(.quit)?.tint == nil, "Open Drafter and Quit: plain symbols, as the board")
        check(R.mark(.state) == nil, "the state line has its light, not a mark")
        check(R.Row.allCases.count == 7, "only today's rows: no new starters, Settings or Recent rows")
        check(R.markSide <= 15 && R.markGlyph < R.markSide && R.lightSide < R.markSide, "marks fit AppKit's image column (15 pt or less)")
        check(R.stateLight(paused: false, ready: true, recording: false, secure: false) == .ok, "ready: green")
        check(R.stateLight(paused: true, ready: true, recording: false, secure: false) == .g2, "paused: grey")
        check(R.stateLight(paused: false, ready: false, recording: false, secure: false) == .lightB, "loading: amber")
        check(R.stateLight(paused: false, ready: true, recording: false, secure: true) == .lightB, "secure input held: amber")
        check(R.stateLight(paused: true, ready: true, recording: true, secure: false) == .main, "recording wins: red")
        check(R.noLarger(CGSize(width: 536, height: 414), than: CGSize(width: 536, height: 414)), "the same size is fine")
        check(!R.noLarger(CGSize(width: 556, height: 414), than: CGSize(width: 536, height: 414)), "wider: no")
        check(!R.noLarger(CGSize(width: 536, height: 430), than: CGSize(width: 536, height: 414)), "taller: no")
        print(failed == 0 ? "menubar look rules: all passed" : "menubar look rules: \(failed) failed")
        if failed > 0 { exit(1) }
    }
}
