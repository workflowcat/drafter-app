// Where the small record notch and the call offer sit, and where they take clicks (pure: Foundation and CoreGraphics
// only, tested by tests/notch_rules.swift). app/RecordWindow.swift draws them; app/NotchPanels.swift holds the panels.
//
// Soft 2 (VSoft2Notch) made both taller than before: the record notch has a soft edge under the menu-bar band and the
// call offer a bigger body. Those panels never take the mouse (review, 7 December 2026: a click on the painted edge
// opened the recording window and took the focus from the app under it). Clicks go through small hit panels only,
// never larger than the area that took clicks before Soft 2: the band of the notch (main: the housing plus 46 a side,
// the menu bar's height), and on the offer only its Record button and its Esc cap.
import Foundation
import CoreGraphics

enum NotchPlace {
    static let wing: CGFloat = 72
    /// Before Soft 2 the record notch was the housing plus 46 a side, the menu bar's height: its click area stays that.
    static let mainWing: CGFloat = 46
    /// The record notch's edge under the band: corners of 12, swelling to 18 with the room (S2Swell.small…).
    static let edgeRoom: CGFloat = 20
    /// The call offer (VSoft2Notch): 480 wide; under the top row a row for the question and the button, then a calm
    /// flat edge with corners of 26.
    static let offerWidth: CGFloat = 480, offerRow: CGFloat = 62, offerTop: CGFloat = 40, offerEdge: CGFloat = 28
    /// The offer's top row: the menu bar's height, at least room for the 30 pt Esc cap and its 3 pt ledge with a little
    /// air (a notched screen with a 28 pt menu bar would cut it at the top of the screen).
    static func offerBand(bar: CGFloat, notch: CGFloat) -> CGFloat { notch > 0 ? max(bar, offerTop) : offerTop }
    /// The record offer: the top row plus its row and edge under it (on a screen without a housing, just under the
    /// menu bar), centred.
    static func offer(screen: CGRect, notch: CGFloat, bar: CGFloat) -> CGRect {
        let w = max(offerWidth, notch + 2 * 140), h = offerBand(bar: bar, notch: notch) + offerRow + offerEdge
        if notch > 0 { return CGRect(x: screen.midX - w / 2, y: screen.maxY - h, width: w, height: h) }
        return CGRect(x: screen.midX - w / 2, y: screen.maxY - bar - 4 - h, width: w, height: h)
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
