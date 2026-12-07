// swiftc -parse-as-library app/PickRules.swift app/PickLookRules.swift tests/pick_look_rules.swift -o app/build/pick-look-test && app/build/pick-look-test
// Pick parts in Soft 2: the foot keeps today's keys in today's order (Copy main, Insert beside it), main's click areas,
// the row pills inside the rows, and the no-larger rule.
import Foundation
import CoreGraphics

@main
enum PickLookTest {
    static var failed = 0
    static func check(_ ok: Bool, _ what: String) { if !ok { failed += 1; print("FAIL: \(what)") } }

    static func main() {
        typealias R = PickLookRules
        check(R.foot.map(\.key) == [.enter, .cmdEnter, .optEnter, .undo], "today's foot keys in today's order")
        check(R.foot.map(\.cap) == ["↵", "⌘↵", "⌥↵", "⌘Z"], "today's key caps (no ⌘C, no new keys)")
        check(R.foot[0].word == "Copy" && R.foot[0].style == .main, "↵ is the main button, Copy")
        check(R.foot[1].word == "Insert" && R.foot[1].style == .ink, "Insert beside it, never Put in")
        check(R.foot.filter { $0.style == .main }.count == 1, "one main button")
        check(!R.foot.contains { ["Rework", "Pin", "Actions", "Put in", "Edit"].contains($0.word) }, "no Rework, Pin, Actions or Edit")
        check(R.mainWord(.enter) == "Keep" && R.mainWord(.optEnter) == "Keep the rest", "main's words for main's areas")
        check(R.mainLevel(wordW: 50) == CGSize(width: 86, height: 26), "a level: 20 + 6 + word + 10, 26 high")
        check(R.mainAction(capW: 18, wordW: 30) == CGSize(width: 62, height: 24), "an action: cap slot at least 24")
        check(R.mainAction(capW: 30, wordW: 30).width == 68, "a wide cap keeps its width")
        check(R.mainMarks(wordW: 40) == CGSize(width: 90, height: 24), "Marks: main's 24 + 8 + word + 18 (review: not 8 more)")
        // main's places, and each new control inside main's rect for the same action
        let lv = R.mainLevelRects(widths: [100, 60, 90, 60, 70], W: 640, side: 16, headH: 44)
        check(lv[4] == CGRect(x: 554, y: 9, width: 70, height: 26) && lv[3].maxX == lv[4].minX - 2 && lv[0].minX == 624 - 380 - 8, "levels right to left, 2 apart")
        let ac = R.mainActionRects(widths: [63, 74, 121, 69], side: 16, top: 432)
        check(ac[0].minX == 16 && ac[1].minX == 16 + 63 + 16 && ac[3].maxX == 16 + 63 + 74 + 121 + 69 + 48, "actions left to right, 16 apart")
        check(R.mainMarksRect(width: 87, W: 640, side: 16, top: 432) == CGRect(x: 537, y: 432, width: 87, height: 24), "Marks at the right")
        let inn = R.inside(ac[1], width: 80, height: 24)
        check(ac[1].contains(inn) && inn.width == 74, "a control too wide for main's rect is cut to it")
        let inn2 = R.inside(lv[2], width: 80, height: 24)
        check(lv[2].contains(inn2) && abs(inn2.midX - lv[2].midX) <= 0.5, "a smaller control sits centred in main's rect")
        let list = CGRect(x: 0, y: 45, width: 640, height: 349)
        check(R.rowHit(CGRect(x: 0, y: 380, width: 640, height: 34), list: list) == CGRect(x: 0, y: 380, width: 640, height: 14), "a row under the foot takes clicks only in the list")
        check(R.rowHit(CGRect(x: 0, y: 400, width: 640, height: 34), list: list) == nil, "a row wholly under the foot takes none")
        check(R.width(natural: 90, main: 72) == 72 && R.width(natural: 60, main: 72) == 60, "a button is never wider than main's")
        check(R.pad(content: 50, in: 70) == 10 && R.pad(content: 69, in: 70) == 4, "padding centres, at least 4")
        let row = CGRect(x: 0, y: 45, width: 640, height: 34), pill = R.rowPill(row)
        check(row.contains(pill) && pill.height == 30, "the row's pill sits inside the row's click area")
        check(R.noLarger(CGSize(width: 72, height: 24), than: CGSize(width: 72, height: 24.4)), "as large as main's is fine")
        check(!R.noLarger(CGSize(width: 73, height: 24), than: CGSize(width: 72, height: 24)), "wider: no")
        check(!R.noLarger(CGSize(width: 70, height: 26), than: CGSize(width: 72, height: 24)), "taller: no")
        print(failed == 0 ? "pick look rules: all passed" : "pick look rules: \(failed) failed")
        if failed > 0 { exit(1) }
    }
}
