// The record window's Soft 2 look (build step 13, the S2Recorder and S2CallStudio boards), pure: the lid's size and
// swell, its words, and the click-target rule (no control larger than main's). The window itself: app/RecordWindow.swift.
import CoreGraphics

enum RecordLookRules {
    // MARK: the lid (`.s2p-rec`: the notch hanging inside the window's top, its bottom edge the live level)

    /// The lid's inset from the window's sides and top, its top corners, its body height, and its edge: the corner of
    /// the swell when quiet and its depth when loud (S2Swell, scaled to a window under 400 pt wide).
    static let lidInset: CGFloat = 12, lidCorner: CGFloat = 24, lidBody: CGFloat = 76
    static let lidEdge: CGFloat = 14, lidLoud: CGFloat = 36
    /// The room under the body the swell may take: the lid's whole height is body + this.
    static var lidRoom: CGFloat { lidLoud }
    /// One frame of the swell: fast up, slow down (S2Swell.smooth) while recording; flat while paused. Under Reduce
    /// Motion three still steps (S2Swell.step) instead, so `step` carries the step between frames.
    static func swell(_ prev: CGFloat, step: inout Int, level: CGFloat, dt: Double, paused: Bool, reduce: Bool) -> CGFloat {
        if paused { step = 0; return 0 }
        if reduce { step = S2Swell.step(step, level: level); return S2Swell.steps[step] }
        return S2Swell.smooth(prev, toward: level, dt: dt)
    }
    /// The lowest point of the edge for a swell 0...1.
    static func depth(_ swell: CGFloat) -> CGFloat { S2Swell.depth(swell, corner: lidEdge, loud: lidLoud) }
    /// Whether a new swell is worth a redraw (half a point at the deepest).
    static func moved(_ a: CGFloat, _ b: CGFloat) -> Bool { abs(depth(a) - depth(b)) >= 0.5 }

    // MARK: words (today's, only placed anew)

    /// The state word beside the character in the lid.
    static func stateWord(paused: Bool) -> String { paused ? "Paused" : "Recording" }
    static func pauseWord(paused: Bool) -> String { paused ? "Resume" : "Pause" }
    /// Stop asks for a second click within 3 s (RecordLive.stopClicked), as on main.
    static func stopWord(armed: Bool) -> String { armed ? "Click again to stop" : "Stop" }
    static let heardLabel = "Heard so far", notesLabel = "My notes", outlineLabel = "Notes"
    static let closingHint = "Closing this window never stops it."

    // MARK: whole lines (the outline and the words never end on a half line above My notes)

    /// The outline's rows, each its top and height in the list (from the list's top), `line` the text's line height,
    /// `room` the list's height: how many text lines fit whole, and where the last one ends (the list is cut there).
    /// A row of several lines may show its first lines only; a row that does not fit hides everything under it.
    static func wholeLines(rows: [(top: CGFloat, height: CGFloat)], line: CGFloat, room: CGFloat) -> (lines: Int, bottom: CGFloat) {
        var lines = 0, bottom: CGFloat = 0
        guard line > 0, room.isFinite else { return (0, 0) }
        for r in rows {
            let n = max(1, Int((r.height / line).rounded()))
            for k in 1...n {
                let b = r.top + CGFloat(k) * line
                if b > room + 0.5 { return (lines, bottom) }
                lines += 1; bottom = b
            }
            bottom = max(bottom, min(r.top + r.height, room))
        }
        return (lines, bottom)
    }
    /// The live words keep their newest line at the bottom: when they run longer than `room`, the view is cut to the
    /// fixed part (`fixed`: the padding under the last line) plus as many whole lines as fit, so the top line is whole.
    static func wordsHeight(content: CGFloat, room: CGFloat, line: CGFloat, fixed: CGFloat) -> (lines: Int, height: CGFloat) {
        guard line > 0, room.isFinite, content > room + 0.5 else { return (-1, room) }
        let n = max(0, Int(((room - fixed) / line).rounded(.down)))
        return (n, fixed + CGFloat(n) * line)
    }

    // MARK: click targets

    /// A control's size against main's: never wider or taller (half a point for rounding).
    static func noLarger(_ new: CGSize, than main: CGSize) -> Bool {
        new.width <= main.width + 0.5 && new.height <= main.height + 0.5
    }
}
