// swiftc -parse-as-library app/Soft2Rules.swift app/RecordLookRules.swift tests/record_look_rules.swift -o app/build/record-look-test && app/build/record-look-test
// The record window's Soft 2 look: the lid's swell, its words, the click-target rule.
import Foundation
import CoreGraphics

@main
enum RecordLookTest {
    static var failed = 0
    static func check(_ ok: Bool, _ what: String) { if !ok { failed += 1; print("FAIL: \(what)") } }

    static func main() {
        var step = 0
        check(RecordLookRules.swell(0.8, step: &step, level: 1, dt: 0.07, paused: true, reduce: false) == 0, "paused: the edge lies flat")
        let up = RecordLookRules.swell(0, step: &step, level: 1, dt: 0.066, paused: false, reduce: false)
        let down = RecordLookRules.swell(1, step: &step, level: 0, dt: 0.066, paused: false, reduce: false)
        check(up > 0.6, "loud: it swells fast (\(up))")
        check(down > 0.6 && down < 1, "quiet again: it settles slowly (\(down))")
        step = 0
        check(RecordLookRules.swell(0, step: &step, level: 0.5, dt: 0.066, paused: false, reduce: true) == 0.5 && step == 1, "Reduce Motion: a still step, no smoothing")
        check(RecordLookRules.swell(0.5, step: &step, level: 0.3, dt: 0.066, paused: false, reduce: true) == 0.5, "Reduce Motion: no flicker near a line")
        check(RecordLookRules.swell(0.3, step: &step, level: .nan, dt: 0.066, paused: false, reduce: false) < 0.3, "a level that is not a number counts as quiet")
        check(RecordLookRules.depth(0) == RecordLookRules.lidEdge && RecordLookRules.depth(1) == RecordLookRules.lidLoud, "the edge: flat corner at rest, the loud depth at full")
        check(RecordLookRules.depth(1) <= RecordLookRules.lidRoom, "the swell never leaves the lid's room")
        check(!RecordLookRules.moved(0.5, 0.505) && RecordLookRules.moved(0.2, 0.5), "a redraw only when the edge moved half a point")
        check(RecordLookRules.stateWord(paused: false) == "Recording" && RecordLookRules.stateWord(paused: true) == "Paused", "the state word")
        check(RecordLookRules.pauseWord(paused: false) == "Pause" && RecordLookRules.pauseWord(paused: true) == "Resume", "Pause and Resume as on main")
        check(RecordLookRules.stopWord(armed: false) == "Stop" && RecordLookRules.stopWord(armed: true) == "Click again to stop", "Stop's second click as on main")
        check(RecordLookRules.noLarger(CGSize(width: 80, height: 28), than: CGSize(width: 84, height: 28.4)), "a control as large as main's is fine")
        check(!RecordLookRules.noLarger(CGSize(width: 86, height: 28), than: CGSize(width: 84, height: 28)), "wider than main's: no")
        check(!RecordLookRules.noLarger(CGSize(width: 60, height: 32), than: CGSize(width: 84, height: 28)), "taller than main's: no")
        print(failed == 0 ? "record look rules: all passed" : "record look rules: \(failed) failed")
        if failed > 0 { exit(1) }
    }
}
