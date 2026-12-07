// swiftc -parse-as-library app/NotchRules.swift app/NotchPanels.swift app/StripRules.swift tests/notch_rules.swift -o app/build/notch-rules-test && app/build/notch-rules-test
// The notch's windows (review of the Soft 2 notch, 7 December 2026): the record notch takes clicks only over the band
// it had before Soft 2 (never its painted edge), the call offer's top row fits the Esc cap on a short menu bar, and
// the drawing panels never take the mouse and never become key or main; the hit panels never become key or main.
import AppKit

@main
struct NotchRulesTest {
    static var failed = 0, checks = 0
    static func check(_ ok: Bool, _ what: String) { checks += 1; if !ok { failed += 1; print("FAIL " + what) } }
    static func main() {
        _ = NSApplication.shared
        for sw: CGFloat in [1280, 1512, 1728, 3024] {
            let screen = CGRect(x: 0, y: 0, width: sw, height: 900)
            for n: CGFloat in [0, 120, 185, 200, 230] {
                for bar: CGFloat in [22, 24, 28, 32, 37, 38] {
                    let f = NotchPlace.frame(screen: screen, notch: n, bar: bar), h = NotchPlace.hit(screen: screen, notch: n, bar: bar)
                    // before Soft 2 (main): the housing plus 46 a side, the bar's height; the capsule 86 wide
                    let main: CGRect = n > 0 ? CGRect(x: screen.midX - (n + 92) / 2, y: screen.maxY - bar, width: n + 92, height: bar)
                        : CGRect(x: screen.midX - 43, y: screen.maxY - bar + (bar - min(22, max(16, bar - 2))) / 2, width: 86, height: min(22, max(16, bar - 2)))
                    check(h == main, "notch \(n) bar \(bar): the click area is main's \(main), got \(h)")
                    check(f.contains(h), "the click area is inside the drawing")
                    if n > 0 {
                        check(h.minY >= f.minY + NotchPlace.edgeRoom - 0.01, "never over the painted edge")
                        check(f.width >= h.width && abs(f.midX - screen.midX) < 0.01, "the shape only widens, centred")
                    }
                    // the call offer: its top row holds the small Esc cap (18), its 2 pt ledge and some air
                    let band = NotchPlace.offerBand(bar: bar, notch: n)
                    check(n == 0 || (band >= 20 + 4 && band >= bar), "offer band \(band) for bar \(bar)")
                    let o = NotchPlace.offer(screen: screen, notch: n, bar: bar)
                    check(o.height == (n > 0 ? band + NotchPlace.offerRow + NotchPlace.offerEdge : NotchPlace.offerFlat) && o.maxY <= screen.maxY && o.width >= NotchPlace.offerWidth, "offer frame")
                    // the caps (the owner, 7 December 2026: "much smaller"): every state at most main's size
                    caps(screen: screen, notch: n, bar: bar)
                }
            }
        }
        // a rect drawn y down in a panel, on the screen (y up)
        check(NotchPlace.onScreen(CGRect(x: 10, y: 5, width: 20, height: 8), panel: CGRect(x: 100, y: 800, width: 300, height: 100)) == CGRect(x: 110, y: 887, width: 20, height: 8), "on screen")
        // the windows
        let draw = PassivePanel.make(mouse: false)
        check(draw.ignoresMouseEvents && !draw.canBecomeKey && !draw.canBecomeMain, "a drawing panel takes no mouse, never key or main")
        check(draw.styleMask.contains(.nonactivatingPanel) && draw.styleMask.contains(.borderless) && !draw.isOpaque, "non-activating, borderless, clear")
        let hit = NotchHit()
        check(!hit.panel.ignoresMouseEvents && !hit.panel.canBecomeKey && !hit.panel.canBecomeMain && hit.panel.styleMask.contains(.nonactivatingPanel), "a hit panel takes clicks, never key or main, never activates")
        var ran = 0
        hit.show(CGRect(x: 10, y: 10, width: 40, height: 30)) { ran += 1 }
        check(hit.panel.frame == CGRect(x: 10, y: 10, width: 40, height: 30), "the hit panel sits where it is told")
        hit.panel.contentView?.mouseDown(with: NSEvent())
        check(ran == 1, "a click runs its action")
        hit.hide()
        check(!hit.panel.isVisible, "hidden")
        // the call offer's Record and Esc take clicks over main's sizes at most, centred on what is drawn
        let rec = NotchPlace.hitArea(drawn: CGRect(x: 300, y: 50, width: 160, height: 40), main: CGSize(width: 120, height: 26))
        check(rec == CGRect(x: 320, y: 57, width: 120, height: 26), "a Record drawn larger takes clicks over main's size, centred (\(rec))")
        let esc = NotchPlace.hitArea(drawn: CGRect(x: 10, y: 5, width: 34, height: 30), main: NotchPlace.mainClose)
        check(esc.size == NotchPlace.mainClose && esc.midX == 27 && esc.midY == 20, "the Esc cap takes clicks over main's ✕ size, centred")
        let small = CGRect(x: 0, y: 0, width: 20, height: 20)
        check(NotchPlace.hitArea(drawn: small, main: NotchPlace.mainClose) == small, "a control smaller than main's keeps its own size")
        // the caps catch what they are for: the Soft 2 sizes before they were made smaller fail them
        let big = StripLayout(size: CGSize(width: 680, height: 58 + 8 + 36 + 4 + 10 + 33 + 6 + 72), hangs: true, top: 0, centre: 340,
                              notch: CGRect(x: 240, y: 0, width: 200, height: 58), band: 58, mark: .zero, level: CGRect(x: 0, y: 155, width: 680, height: 72), body: 155, edge: 26)
        check(speakingOver(big, notch: 200, bar: 38) != nil, "a 680 wide speaking notch fails the cap")
        // and the sizes before one width (066472d): a note once stopped was main's 529 wide, whatever the words
        var was = StripLayout(size: CGSize(width: 185 + 344, height: 38 + 4 + 40 + 12), hangs: true, top: 0, centre: 264.5,
                              notch: CGRect(x: 172, y: 0, width: 185, height: 38), band: 38, mark: .zero, body: 38 + 4 + 40 + 4, edge: 8)
        check(voiceOver(was, notch: 185, bar: 38, lines: 2, draft: false) != nil, "a 529 wide receipt fails the one width")
        was.size.height = 38 + 4 + 80 + 4 + 26 + 10; was.body = was.size.height - 8
        check(voiceOver(was, notch: 185, bar: 38, lines: 4, draft: true) != nil, "a 529 wide draft fails the one width")
        check(speakingOver(StripLayout(size: CGSize(width: 285, height: 72), hangs: true, top: 0, centre: 142.5, notch: CGRect(x: 50, y: 0, width: 185, height: 38),
                                       band: 38, mark: .zero, level: CGRect(x: 0, y: 60, width: 285, height: 12), body: 60, edge: 4, loud: 12), notch: 185, bar: 38) != nil,
              "the 285 wide speaking notch (wing 50, the record notch's 46) fails")
        check(StripRules.voiceWing == NotchPlace.wing && StripRules.speakCorner == NotchPlace.edgeCorner, "the voice notch's wing and corner are the record notch's")
        // a strip button takes clicks over main's size at most (its words + 26, 26 high), plus main's 4 and 3 around
        let drawnB = CGRect(x: 100, y: 10, width: 84, height: 29), mainB = CGSize(width: 76, height: 26)
        let cb = NotchCaps.buttonClicks(drawn: drawnB, main: mainB)
        check(cb.width == 76 + 8 && cb.height == 26 + 6 && cb.midX == drawnB.midX && cb.midY == drawnB.midY, "a Soft 2 button takes clicks over main's size: \(cb)")
        let smallB = CGRect(x: 0, y: 0, width: 50, height: 20)
        check(NotchCaps.buttonClicks(drawn: smallB, main: mainB) == smallB.insetBy(dx: -4, dy: -3), "a smaller button keeps its own size")
        check(NotchCaps.buttonClicks(drawn: drawnB, main: CGSize(width: 200, height: 40)).height == 26 + 6, "never taller than main's 26")
        check(StripRules.drawn(big).height > NotchCaps.mainNote(lines: 1, buttons: false, notch: 200, bar: 38).height, "and is larger than main's")
        print(failed == 0 ? "notch rules: all \(checks) checks pass" : "notch rules: \(failed) of \(checks) checks failed")
        exit(failed == 0 ? 0 : 1)
    }

    /// What is wrong with a voice note's size once the user stopped, or nil: the record notch's width; a receipt with
    /// words at most `receiptBelow` under the menu bar (none: the speaking notch's `speakBelow`); a draft at most main's
    /// largest draft.
    static func voiceOver(_ l: StripLayout, notch n: CGFloat, bar: CGFloat, lines k: Int, draft: Bool, screen: CGFloat = 1512) -> String? {
        let d = StripRules.drawn(l)
        // with a housing: how far it hangs under the menu bar; a capsule: its whole height, or under its first row for words
        let under = n > 0 ? d.height - bar : (draft || k == 0 ? d.height : d.height - StripRules.speakFloatRow)
        if n > 0, d.width > n + 2 * NotchCaps.speakWing + 0.01 { return "\(d.width) wide, cap \(n + 2 * NotchCaps.speakWing)" }
        if n == 0, d.width > NotchCaps.speakFloat.width + 0.01 { return "\(d.width) wide, cap \(NotchCaps.speakFloat.width)" }
        if draft {
            let main = NotchCaps.mainNote(lines: 4, buttons: true, notch: n, bar: bar, screen: screen).height - (n > 0 ? bar : 0)
            if under > main + 0.01 { return "a draft \(under) under the bar, main's largest \(main)" }
        } else {
            let cap = k > 0 ? NotchCaps.receiptBelow : (n > 0 ? NotchCaps.speakBelow : NotchCaps.speakFloat.height)
            if under > cap + 0.01 { return "\(under) under the bar, cap \(cap)" }
        }
        return nil
    }
    /// What is wrong with a speaking notch's size, or nil.
    static func speakingOver(_ l: StripLayout, notch n: CGFloat, bar: CGFloat) -> String? {
        let d = StripRules.drawn(l)
        if n > 0 {
            if d.width > n + 2 * NotchCaps.speakWing + 0.01 { return "speaking \(d.width) wide, cap \(n + 2 * NotchCaps.speakWing)" }
            if d.height - bar > NotchCaps.speakBelow + 0.01 { return "speaking \(d.height - bar) under the bar, cap \(NotchCaps.speakBelow)" }
        } else if d.width > NotchCaps.speakFloat.width + 0.01 || d.height > NotchCaps.speakFloat.height + 0.01 { return "speaking \(d), cap \(NotchCaps.speakFloat)" }
        return nil
    }
    /// Every state's drawn size against its cap.
    static func caps(screen: CGRect, notch n: CGFloat, bar: CGFloat) {
        let sw = screen.width
        func within(_ d: CGSize, _ cap: CGSize, _ what: String) {
            check(d.width <= cap.width + 0.01 && d.height <= cap.height + 0.01, "notch \(n) bar \(bar) screen \(sw) \(what): drawn \(d), cap \(cap)")
        }
        // a voice note: one width from the first word to the receipt, the record notch's; its panel is the record notch's
        let width = StripRules.layout(.take(lines: 0, level: true), notch: n, bar: bar, screen: sw).size.width
        if n > 0 { check(width + 2 == NotchPlace.frame(screen: screen, notch: n, bar: bar).width || width == sw - 40, "the voice notch's panel is the record notch's: \(width + 2)") }
        for k in 0...6 {
            let sp = StripRules.layout(.take(lines: k, level: true), notch: n, bar: bar, screen: sw)
            if let bad = speakingOver(sp, notch: n, bar: bar) { check(false, "notch \(n) bar \(bar) \(k) lines: " + bad) } else { check(true, "") }
            for (keys, what) in [(false, "a note"), (true, "a draft")] {
                let a = StripRules.layout(.take(lines: keys ? k : min(k, StripRules.keptLines), level: false, buttons: keys), notch: n, bar: bar, screen: sw, buttons: 170)
                check(a.size.width == width, "\(what), \(k) lines: one width (\(a.size.width), speaking \(width))")
                if let bad = voiceOver(a, notch: n, bar: bar, lines: keys ? k : min(k, StripRules.keptLines), draft: keys, screen: sw) { check(false, "notch \(n) bar \(bar) \(what), \(k) lines: " + bad) }
            }
        }
        for call in [true, false] { within(StripRules.drawn(StripRules.layout(.long(call: call), notch: n, bar: bar, screen: sw, buttons: 120)), NotchCaps.mainLong(notch: n, bar: bar, screen: sw), "a recording in the strip") }
        for rows in [1, 2] {
            // its height at most main's; its width main's, or the offer's 480 beside a housing narrower than any Mac's (136)
            let o = StripRules.drawn(StripRules.layout(.offer(rows: rows), notch: n, bar: bar, screen: sw, buttons: 170))
            var cap = NotchCaps.mainOffer(rows: rows, notch: n, bar: bar, screen: sw); cap.width = max(cap.width, min(StripRules.offerWidth, sw - 40))
            within(o, cap, "an offer, \(rows) rows")
        }
        for k in 1...4 { within(StripRules.drawn(StripRules.layout(.message(lines: k, button: true), notch: n, bar: bar, screen: sw, buttons: 70)), NotchCaps.mainMessage(lines: k, inBand: false, notch: n, bar: bar, screen: sw), "a message, \(k) lines") }
        if n > 0 { within(StripRules.drawn(StripRules.layout(.message(lines: 1, button: true, inBand: true), notch: n, bar: bar, screen: sw, buttons: 70)), NotchCaps.mainMessage(lines: 1, inBand: true, notch: n, bar: bar, screen: sw), "a receipt in the band") }
        // the record notch: main's width; its soft edge at most 8 under main's band at the loudest
        let f = NotchPlace.frame(screen: screen, notch: n, bar: bar), mr = NotchCaps.mainRecord(notch: n, bar: bar)
        let recordDrawn = n > 0 ? CGSize(width: f.width, height: bar + NotchPlace.edgeLoud) : f.size
        within(recordDrawn, CGSize(width: mr.width, height: mr.height + (n > 0 ? NotchCaps.recordBelow : 0)), "the record notch")
        check(n == 0 || f.height >= bar + NotchPlace.edgeLoud, "the record notch's panel holds its loudest edge")
        within(NotchPlace.offer(screen: screen, notch: n, bar: bar).size, NotchCaps.mainCallOffer(notch: n, bar: bar), "the call offer")
    }
}
