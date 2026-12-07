// Where the small record notch and the call offer sit, and where they take clicks (pure: Foundation and CoreGraphics
// only, tested by tests/notch_rules.swift). app/RecordWindow.swift draws them; app/NotchPanels.swift holds the panels.
//
// Soft 2 (VSoft2Notch) made both taller than before; on 7 December 2026 the owner asked for a much smaller notch, so
// every state is back inside main's (pre-Soft 2) footprint (NotchCaps, below): the record notch is main's band with a
// soft edge of 3 to 8 pt under it, the call offer main's size. Those panels never take the mouse (review, 7 December 2026: a click on the painted edge
// opened the recording window and took the focus from the app under it). Clicks go through small hit panels only,
// never larger than the area that took clicks before Soft 2: the band of the notch (main: the housing plus 46 a side,
// the menu bar's height), and on the offer only its Record button and its Esc cap.
import Foundation
import CoreGraphics

enum NotchPlace {
    /// The record notch: the housing plus 46 a side (main's), the menu bar's height, a soft edge under it.
    static let wing: CGFloat = 46
    /// Before Soft 2 the record notch was the housing plus 46 a side, the menu bar's height: its click area stays that.
    static let mainWing: CGFloat = 46
    /// The record notch's edge under the band: corners of 3, swelling to 8 with the room.
    static let edgeCorner: CGFloat = 3, edgeLoud: CGFloat = 8, edgeRoom: CGFloat = 8
    /// The call offer, main's size: 400 wide (or the housing plus 46 a side), the top row beside the housing, then a
    /// row of 38 for the question and Record, then a calm edge of 8. Without a housing, one row of 48.
    static let offerWidth: CGFloat = 400, offerRow: CGFloat = 38, offerTop: CGFloat = 24, offerEdge: CGFloat = 8, offerFlat: CGFloat = 48
    /// The offer's top row: the menu bar's height, at least room for the small Esc cap (18 and its 2 pt ledge) with air.
    static func offerBand(bar: CGFloat, notch: CGFloat) -> CGFloat { notch > 0 ? max(bar, offerTop) : 0 }
    /// The record offer: the top row plus its row and edge under it, centred; on a screen without a housing one row
    /// just under the menu bar.
    static func offer(screen: CGRect, notch: CGFloat, bar: CGFloat) -> CGRect {
        let w = max(offerWidth, notch + 2 * mainWing)
        if notch > 0 {
            let h = offerBand(bar: bar, notch: notch) + offerRow + offerEdge
            return CGRect(x: screen.midX - w / 2, y: screen.maxY - h, width: w, height: h)
        }
        return CGRect(x: screen.midX - w / 2, y: screen.maxY - bar - 4 - offerFlat, width: w, height: offerFlat)
    }
    static func frame(screen: CGRect, notch: CGFloat, bar: CGFloat) -> CGRect {
        if notch > 0 {
            let w = notch + 2 * wing
            return CGRect(x: screen.midX - w / 2, y: screen.maxY - bar - edgeRoom, width: w, height: bar + edgeRoom)
        }
        let h = min(22, max(16, bar - 2)), w: CGFloat = 86
        return CGRect(x: screen.midX - w / 2, y: screen.maxY - bar + (bar - h) / 2, width: w, height: h)
    }
    /// Where the record notch takes a click (screen coordinates, y up): the band beside the housing as before Soft 2,
    /// never the painted edge under it.
    static func hit(screen: CGRect, notch: CGFloat, bar: CGFloat) -> CGRect {
        if notch > 0 {
            let w = notch + 2 * mainWing
            return CGRect(x: screen.midX - w / 2, y: screen.maxY - bar, width: w, height: bar)
        }
        return frame(screen: screen, notch: 0, bar: bar)   // the capsule is the size it was
    }
    /// The call offer's Record and Esc before Soft 2 (main): Record 26 high, its words + 22 wide; the ✕ 24 by 24. Both
    /// took clicks 4 pt around (`clickPad`), as they still do.
    static let mainRecordHeight: CGFloat = 26, mainRecordPad: CGFloat = 22, mainClose = CGSize(width: 24, height: 24)
    static let clickPad: CGFloat = 4
    /// Where a drawn control takes clicks: its rect, never wider or taller than main's `size`, centred on it.
    static func hitArea(drawn r: CGRect, main size: CGSize) -> CGRect {
        let w = min(r.width, size.width), h = min(r.height, size.height)
        return CGRect(x: r.midX - w / 2, y: r.midY - h / 2, width: w, height: h)
    }
    /// A rect drawn in a view that runs y down, inside a panel at `panel` (screen, y up), in screen coordinates.
    static func onScreen(_ r: CGRect, panel: CGRect) -> CGRect {
        CGRect(x: panel.minX + r.minX, y: panel.maxY - r.maxY, width: r.width, height: r.height)
    }
}

/// The largest each notch state may be drawn (the owner, 7 December 2026: "much smaller"; 8 December 2026: "one
/// [width] with no jump"). A voice note, from the first word to the receipt, is never wider than the record notch (the
/// housing plus 46 a side); while the user speaks, finishes or sees "In the field" it hangs at most 36 pt under the menu
/// bar; a receipt with its words at most 74; a draft never more than main's largest draft. A recording in the strip,
/// an offer and a message keep main's (pre-Soft 2) size. tests/notch_rules.swift measures every state against these.
enum NotchCaps {
    /// A voice note: the housing plus at most this a side (the record notch's wing); speaking, finishing and "In the
    /// field" at most `speakBelow` under the menu bar at the loudest; a receipt with words at most `receiptBelow`.
    static let speakWing: CGFloat = 46, speakBelow: CGFloat = 36, receiptBelow: CGFloat = 74
    /// Speaking without a housing: at most this wide and this tall (main's capsule was 560 by 68 and more).
    static let speakFloat = CGSize(width: 320, height: 44)
    /// The record notch's soft edge may hang this far under main's band (main had none; the edge is the room's level).
    static let recordBelow: CGFloat = 8

    /// Main's band and widths (pre-Soft 2 StripRules): the band, the width of a note, a recording or a message.
    static func mainBand(notch n: CGFloat, bar: CGFloat) -> CGFloat { n > 0 ? max(28, bar) : 32 }
    static func mainWidth(notch n: CGFloat, screen: CGFloat = 1512) -> CGFloat { min(n > 0 ? 2 * 172 + n : 560, screen - 40) }
    /// Main's note once stopped: the band, `lines` of 20 (+ 16), a row of buttons (+ 36).
    static func mainNote(lines k: Int, buttons: Bool, notch n: CGFloat, bar: CGFloat, screen: CGFloat = 1512) -> CGSize {
        let hb = mainBand(notch: n, bar: bar), kk = CGFloat(min(max(0, k), 4))
        var h = kk > 0 ? hb + 4 + kk * 20 + 12 : hb
        if buttons { h = (kk > 0 ? hb + 4 + kk * 20 + 4 : hb + 2) + 26 + 10 }
        return CGSize(width: mainWidth(notch: n, screen: screen), height: h)
    }
    static func mainLong(notch n: CGFloat, bar: CGFloat, screen: CGFloat = 1512) -> CGSize {
        CGSize(width: mainWidth(notch: n, screen: screen), height: mainBand(notch: n, bar: bar) + 4 + 20 + 36 + 6)
    }
    static func mainOffer(rows: Int, notch n: CGFloat, bar: CGFloat, screen: CGFloat = 1512) -> CGSize {
        CGSize(width: mainWidth(notch: n, screen: screen), height: mainBand(notch: n, bar: bar) + 4 + 20 + (rows >= 2 ? 20 : 0) + 6 + 26 + 12)
    }
    static func mainMessage(lines k: Int, inBand: Bool, notch n: CGFloat, bar: CGFloat, screen: CGFloat = 1512) -> CGSize {
        let hb = mainBand(notch: n, bar: bar), kk = CGFloat(max(1, k))
        if n == 0 { return CGSize(width: mainWidth(notch: 0, screen: screen), height: max(32, kk * 20 + 12)) }
        return CGSize(width: mainWidth(notch: n, screen: screen), height: inBand ? hb : hb + 6 + kk * 20 + 12)
    }
    /// Main's record notch (the band beside the housing, 46 a side; a capsule of 86 without one) and call offer.
    static func mainRecord(notch n: CGFloat, bar: CGFloat) -> CGSize {
        n > 0 ? CGSize(width: n + 92, height: bar) : CGSize(width: 86, height: min(22, max(16, bar - 2)))
    }
    static func mainCallOffer(notch n: CGFloat, bar: CGFloat) -> CGSize {
        CGSize(width: max(400, n + 92), height: n > 0 ? bar + 48 : 48)
    }
    /// A draft's buttons before Soft 2 (main's StripButton): 26 high, the words + 26 wide (+ 16 for a quiet one), and
    /// they took clicks 4 pt to each side and 3 above and below (HitView).
    static let mainButtonHeight: CGFloat = 26, mainButtonPad = CGSize(width: 4, height: 3)
    /// Where a strip button takes clicks (its view's coordinates): over what is drawn, never larger than main's button
    /// with the same words (`main`), plus main's pad around it.
    static func buttonClicks(drawn r: CGRect, main: CGSize) -> CGRect {
        NotchPlace.hitArea(drawn: r, main: CGSize(width: main.width, height: min(main.height, mainButtonHeight)))
            .insetBy(dx: -mainButtonPad.width, dy: -mainButtonPad.height)
    }
}
