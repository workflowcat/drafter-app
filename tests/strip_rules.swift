// swiftc -parse-as-library app/StripRules.swift app/Look.swift tests/strip_rules.swift -o app/build/strip-rules-test && app/build/strip-rules-test
// The composer strip's layout (app/StripRules.swift): nothing readable behind the camera housing, the words below the
// band, the level never over text, 1-4 lines then scrolling, the Soft 2 notch's sizes (VSoft2Notch), and the colours on black.
import Foundation
import CoreGraphics
import AppKit

@main
struct StripRulesTest {
    static var failed = 0, checks = 0
    static func check(_ ok: Bool, _ what: String) { checks += 1; if !ok { failed += 1; print("FAIL " + what) } }
    static func main() {
        var modes: [StripMode] = [.long(call: true), .long(call: false), .offer(rows: 1), .offer(rows: 2)]
        for k in 0...6 { modes += [.take(lines: k, level: true), .take(lines: k, level: false), .take(lines: k, level: false, buttons: true)] }
        for k in 1...4 { modes += [.message(lines: k, button: false), .message(lines: k, button: true)] }
        modes += [.message(lines: 1, button: false, inBand: true), .message(lines: 1, button: true, inBand: true)]
        for n: CGFloat in [0, 160, 185, 200, 230] {
            for bar: CGFloat in [24, 28, 32, 37, 38] {
                for screen: CGFloat in [1280, 1512, 1728, 3008] {
                    for m in modes {
                        let bw: CGFloat = { if case .long = m { return 120 }; if case .offer = m { return 300 }; if case .message(_, true, _) = m { return 70 }; if case .take(_, _, true) = m { return 170 }; return 0 }()
                        let l = StripRules.layout(m, notch: n, bar: bar, screen: screen, buttons: bw)
                        let bad = StripRules.problems(l, m)
                        check(bad.isEmpty, "notch \(n) bar \(bar) screen \(screen) \(m): \(bad)")
                        check(l.size.width <= screen - 40, "fits the screen")
                        // a level update never touches letters: the swell and the character's rects stay off every text rect
                        for d in StripRules.levelDirty(l) {
                            for r in l.readable where d.intersects(r) { check(false, "level redraw over text: notch \(n) bar \(bar) \(m) \(d) \(r)") }
                        }
                        if case .take(_, true, _) = m { check(StripRules.levelDirty(l).count == 2, "a listening note redraws two parts") }
                        else { check(StripRules.levelDirty(l).isEmpty, "no level, no level redraw") }
                        if n > 0 { check(abs(l.notch.midX - l.centre) < 0.5 && l.hangs, "centred on the housing") }
                        else { check(!l.hangs && l.notch == .zero && l.top > bar, "a capsule under the menu bar") }
                    }
                }
            }
        }
        // speaking (made smaller, 7 December 2026): the housing and 50 a side, the character left, the time right, one
        // small line under the band, then the swell: 4 at rest, 12 at the loudest, its room part of the size
        let t = StripRules.layout(.take(lines: 2, level: true), notch: 185, bar: 38)
        check(t.size.width == 185 + 100 && t.state == nil && t.hints == nil && t.foot == nil, "speaking: no state word, no keys, no foot")
        check(t.mark.size == CGSize(width: 22, height: 22) && t.mark.maxX <= t.notch.minX && t.count!.minX >= t.notch.maxX + StripRules.gap, "left: the character, right: the time")
        check(t.text!.minY >= t.band && t.text!.height == 16 && t.body == 38 + 22 && t.size.height == t.body + 12, "one small line under the band: \(t.body)")
        check(t.level! == CGRect(x: 0, y: t.body, width: t.size.width, height: 12) && t.edge == 4, "the swell's room under the body")
        check(StripRules.below(t) == 22 + 12 && t.body + t.edge - 38 == 26, "under the menu bar: 26 at rest, 34 at the loudest")
        let dm = StripRules.levelDirty(t)[1]
        check(dm.minX <= t.mark.minX - 4 && dm.maxX >= t.mark.maxX + 4 && dm.minY <= t.mark.minY - 4 && dm.maxY >= t.mark.maxY + 4 && dm.maxY <= t.text!.minY, "the character's redraw: its room, above the words: \(dm)")
        let t4 = StripRules.layout(.take(lines: 4, level: true), notch: 185, bar: 38), t9 = StripRules.layout(.take(lines: 9, level: true), notch: 185, bar: 38)
        check(t4.size == t.size && t9.size == t.size && StripRules.layout(.take(lines: 0, level: true), notch: 185, bar: 38).size == t.size, "it never grows with the words")
        let f0 = StripRules.layout(.take(lines: 3, level: true), notch: 0, bar: 24)
        check(!f0.hangs && f0.size == CGSize(width: 300, height: 30 + 12) && f0.text!.minX >= f0.mark.maxX && f0.count!.minX >= f0.text!.maxX, "without a housing: one row, the character, the line, the time")
        // once the user stops: main's footprint, the state left, the keys right, lines of 20
        let k2 = StripRules.layout(.take(lines: 2, level: false), notch: 185, bar: 38)
        check(k2.size == CGSize(width: 185 + 344, height: 38 + 4 + 40 + 12) && k2.edge == 8 && k2.state!.maxX <= k2.notch.minX - StripRules.gap && k2.hints!.minX >= k2.notch.maxX, "a note once stopped: main's size")
        let d = StripRules.layout(.take(lines: 2, level: false, buttons: true), notch: 185, bar: 38, buttons: 170)
        check(d.buttons!.minY >= d.text!.maxY && abs(d.buttons!.maxX - (d.size.width - 12)) < 0.5 && d.foot!.maxX <= d.buttons!.minX && d.size.height == 38 + 4 + 40 + 4 + 26 + 10, "the draft's buttons under the words, right")
        // a short receipt in the band, beside the mark; its button right of the housing; the edge inside the band
        let rb = StripRules.layout(.message(lines: 1, button: true, inBand: true), notch: 185, bar: 38, buttons: 70)
        check(rb.size.height == 38 && rb.body + rb.edge == 38 && rb.text!.maxY <= rb.body && rb.buttons!.minX >= rb.notch.maxX && rb.text!.maxX <= rb.notch.minX, "a receipt in the band: \(rb.size.height)")
        // the offer: calm, its buttons right of the question, wide enough for the question
        let o = StripRules.layout(.offer(rows: 2), notch: 185, bar: 38, buttons: 300)
        check(o.text!.width >= 240 && o.buttons!.minX >= o.text!.maxX + 16 && o.level == nil && o.edge == 8, "the offer: question left, buttons right")
        // the line while speaking: the newest words that fit, "… " when older ones are left out, fewer words never wider
        let mm: (String) -> CGFloat = { CGFloat($0.count) * 8 }
        check(StripRules.tail("one two", room: 100, measure: mm) == "one two" && StripRules.tail("", room: 100, measure: mm) == "", "short words whole")
        let tl = StripRules.tail((1...40).map { "w\($0)" }.joined(separator: " "), room: 100, measure: mm)
        check(tl.hasPrefix("… ") && tl.hasSuffix("w40") && mm(tl) <= 100, "the newest words, cut at the start: \(tl)")
        let tw = StripRules.tail(String(repeating: "x", count: 40) + "END", room: 80, measure: mm)
        check(tw.hasSuffix("END") && mm(tw) <= 80, "a long word keeps its newest letters")
        // keys: words where there is room, glyphs where tight, one way everywhere
        check(StripRules.key(.shiftRightOption) == "⇧ Right Option" && StripRules.key(.shiftRightOption, tight: true) == "⇧⌥", "⇧ Right Option")
        check(StripRules.key(.rightOption) == "Right Option" && StripRules.key(.ret, tight: true) == "↩", "Right Option, ↩")
        for k in StripRules.Key.allCases { check(!StripRules.key(k).contains("right ⌥"), "never «right ⌥»") }
        check(StripRules.againKey(tap: true, chord: "⌃⌥R") == "⌥⌥" && StripRules.againKey(tap: true, chord: "", tight: false) == "Right Option twice", "again: the double tap first")
        check(StripRules.againKey(tap: false, chord: "⌃⌥R") == "⌃⌥R" && StripRules.againKey(tap: false, chord: " ") == nil, "again: his chord, else nothing")
        // negative checks: the rules catch what they are for
        var bad = t; bad.state = CGRect(x: 230, y: 20, width: 60, height: 24)
        check(!StripRules.problems(bad, .take(lines: 2, level: true)).isEmpty, "catches text behind the housing")
        bad = t; bad.text = CGRect(x: 18, y: 10, width: 100, height: 24)
        check(StripRules.problems(bad, .take(lines: 2, level: true)).contains("words in the band"), "catches words in the band")
        bad = t; bad.level = bad.count
        check(!StripRules.problems(bad, .take(lines: 2, level: true)).isEmpty, "catches the level over the time")
        var bk = k2; bk.text = CGRect(x: 18, y: 42, width: 400, height: 24)
        check(StripRules.problems(bk, .take(lines: 2, level: false)).contains("no room for 2 lines"), "catches lines without room")
        bk = k2; bk.hints = nil
        check(StripRules.problems(bk, .take(lines: 2, level: false)).contains("a note without its keys"), "catches a note without its keys")
        bad = t; bad.text = CGRect(x: 12, y: 40, width: 200, height: 10)
        check(StripRules.problems(bad, .take(lines: 2, level: true)).contains("no room for the line"), "catches the line without room")
        bad = t; bad.level = CGRect(x: 0, y: t.body - 20, width: t.size.width, height: 12)
        check(StripRules.problems(bad, .take(lines: 2, level: true)).contains("the swell inside the body"), "catches the swell over the body")
        // the lines: wrap, newest last, at most 4, "… " when older ones scroll away
        let m: (String) -> CGFloat = { CGFloat($0.count) * 8 }
        check(StripRules.lines("", room: 100, measure: m).isEmpty, "no words")
        check(StripRules.lines("one two", room: 100, measure: m) == ["one two"], "one line")
        let words = (1...40).map { "w\($0)" }.joined(separator: " ")
        let ls = StripRules.lines(words, room: 100, measure: m)
        check(ls.count == 4 && ls.last!.hasSuffix("w40") && ls[0].hasPrefix("… "), "scrolls: \(ls)")
        check(ls.allSatisfy { m($0) <= 100 }, "every line fits")
        let long = StripRules.lines(String(repeating: "x", count: 40) + "END", room: 80, measure: m)
        check(long.count == 1 && long[0].hasSuffix("END") && m(long[0]) <= 80, "a long word keeps its newest letters")
        check(StripRules.newestFrom("a bb ccc dddd", words: 3) == 2 && StripRules.newestFrom("a bb", words: 3) == 0, "newest words")
        // styles: two, old values read as composer
        check(StripStyle.of(nil) == .composer && StripStyle.of("a") == .composer && StripStyle.of("two") == .composer && StripStyle.of("classic") == .classic, "old values")
        // the colours: the strip is drawn in dark (it merges with the black housing) in both appearances, so the native
        // colours, resolved in dark, must read on black: words 4.5:1, the faintest hint 3:1.
        let jobs: [String: NSColor] = ["ink": Native.ink, "muted": Native.muted, "faint": Native.faint, "warn": Native.warn, "mint": Native.mint]
        func lum(_ c: NSColor) -> Double {
            func lin(_ x: Double) -> Double { x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }
            let a = Double(c.alphaComponent)   // over black
            return 0.2126 * lin(Double(c.redComponent) * a) + 0.7152 * lin(Double(c.greenComponent) * a) + 0.0722 * lin(Double(c.blueComponent) * a)
        }
        for job in StripRules.textJobs {
            guard let c0 = jobs[job] else { check(false, "a colour for \(job)"); continue }
            var c = NSColor.black
            NSAppearance(named: .darkAqua)!.performAsCurrentDrawingAppearance { c = c0.usingColorSpace(.sRGB) ?? .black }
            let r = (lum(c) + 0.05) / 0.05
            check(r >= (job == "faint" ? 3 : 4.5), "\(job) on black: \(String(format: "%.2f", r))")
        }
        print(failed == 0 ? "strip rules: all \(checks) checks pass" : "strip rules: \(failed) of \(checks) checks failed")
        exit(failed == 0 ? 0 : 1)
    }
}
