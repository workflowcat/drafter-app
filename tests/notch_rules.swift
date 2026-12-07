// swiftc -parse-as-library app/NotchRules.swift app/NotchPanels.swift tests/notch_rules.swift -o app/build/notch-rules-test && app/build/notch-rules-test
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
                    // the call offer: its top row holds the 30 pt Esc cap, its 3 pt ledge and some air
                    let band = NotchPlace.offerBand(bar: bar, notch: n)
                    check(band >= 33 + 4 && (n == 0 || band >= bar), "offer band \(band) for bar \(bar)")
                    let o = NotchPlace.offer(screen: screen, notch: n, bar: bar)
                    check(o.height == band + NotchPlace.offerRow + NotchPlace.offerEdge && o.maxY <= screen.maxY && o.width >= NotchPlace.offerWidth, "offer frame")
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
        print(failed == 0 ? "notch rules: all \(checks) checks pass" : "notch rules: \(failed) of \(checks) checks failed")
        exit(failed == 0 ? 0 : 1)
    }
}
