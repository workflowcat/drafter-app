// Pick parts in the Soft 2 look (build step 11, board S2Parts), pure: the words on the foot's buttons and which is the
// main one, where a picked row's tinted pill sits inside the row, and the click-target rule (each control no larger
// than main's). The pieces, keys, picks and what is copied or inserted stay app/PickRules.swift's; the panel is
// app/PickPanel.swift.
import CoreGraphics

enum PickLookRules {
    // MARK: the foot

    enum Style: Equatable { case main, ink, plain }
    /// The foot's buttons in today's order, with today's keys: ↵ keeps the pick as a new clip and puts it on the
    /// clipboard (the main button, "Copy"), ⌘↵ Insert beside it (ink), ⌥↵ Keep the rest, ⌘Z Undo (plain).
    static let foot: [(key: PickKey, cap: String, word: String, style: Style)] = [
        (.enter, "↵", "Copy", .main), (.cmdEnter, "⌘↵", "Insert", .ink),
        (.optEnter, "⌥↵", "Keep the rest", .plain), (.undo, "⌘Z", "Undo", .plain),
    ]
    /// Main's words for the same keys (their widths are main's click areas).
    static func mainWord(_ k: PickKey) -> String {
        switch k { case .enter: return "Keep"; case .cmdEnter: return "Insert"; case .optEnter: return "Keep the rest"; default: return "Undo" }
    }
    /// The list marks switch (M), right of the foot, as on main.
    static let marksCap = "M", marksWord = "Marks"

    // MARK: main's click areas (the pre-Soft 2 panel, app/PickPanel.swift before step 11)

    /// A level in the head: its digit's 20 pt slot, 6, the word, 10; 26 high.
    static func mainLevel(wordW: CGFloat) -> CGSize { CGSize(width: 20 + 6 + wordW + 10, height: 26) }
    /// A foot action: the key cap's slot (at least 24), 8, the word; 24 high.
    static func mainAction(capW: CGFloat, wordW: CGFloat) -> CGSize { CGSize(width: max(24, capW) + 8 + wordW, height: 24) }
    /// The Marks switch: its 24 pt cap slot, 8, the word, then main's 18 to the panel's side (where its check sat);
    /// 24 high. (Main: from W - 16 - 18 - word - 8 - 24 to W - 16.)
    static func mainMarks(wordW: CGFloat) -> CGSize { CGSize(width: 24 + 8 + wordW + 18, height: 24) }

    // MARK: main's places (each Soft 2 control sits inside main's rect for the same action, so a click that hit a
    // control on main hits the same one now, and a click outside main's rect hits nothing new)

    /// The five levels, right to left from the side, 2 apart, centred on the head's middle; `widths` in
    /// PickLevel.allCases order. Returned in the same order.
    static func mainLevelRects(widths: [CGFloat], W: CGFloat, side: CGFloat, headH: CGFloat) -> [CGRect] {
        var x = W - side, out = [CGRect](repeating: .zero, count: widths.count)
        for i in widths.indices.reversed() {
            let w = widths[i]
            out[i] = CGRect(x: x - w, y: headH / 2 - 13, width: w, height: 26)
            x -= w + 2
        }
        return out
    }
    /// The foot's actions left to right from the side at `top`, each its main width, 16 apart.
    static func mainActionRects(widths: [CGFloat], side: CGFloat, top: CGFloat) -> [CGRect] {
        var x = side
        return widths.map { w in defer { x += w + 16 }; return CGRect(x: x, y: top, width: w, height: 24) }
    }
    /// The Marks switch at the right of the foot.
    static func mainMarksRect(width: CGFloat, W: CGFloat, side: CGFloat, top: CGFloat) -> CGRect {
        CGRect(x: W - side - width, y: top, width: width, height: 24)
    }
    /// A Soft 2 control `w` by `h` inside main's rect, centred (never larger than it).
    static func inside(_ main: CGRect, width w: CGFloat, height h: CGFloat) -> CGRect {
        let ww = min(w, main.width), hh = min(h, main.height)
        return CGRect(x: (main.midX - ww / 2).rounded(), y: (main.midY - hh / 2).rounded(), width: ww, height: hh)
    }
    /// A row's click area: the row, only where the list shows it (a row running under the foot takes no clicks there).
    static func rowHit(_ row: CGRect, list: CGRect) -> CGRect? {
        let r = row.intersection(list)
        return r.isNull || r.isEmpty ? nil : r
    }

    // MARK: Soft 2 controls inside main's areas

    /// A button's width: its natural width, never wider than main's.
    static func width(natural: CGFloat, main: CGFloat) -> CGFloat { min(natural, main) }
    /// Side padding that centres `content` in a button `w` wide, at least `least`.
    static func pad(content: CGFloat, in w: CGFloat, least: CGFloat = 4) -> CGFloat { max(least, ((w - content) / 2).rounded(.down)) }
    /// A row's tinted pill (picked) or soft pill (the row the keys act on): inside the row's click area, 8 in from the
    /// sides, 2 from top and bottom, so its ledge stays inside the row too.
    static func rowPill(_ row: CGRect) -> CGRect { row.insetBy(dx: 8, dy: 2) }
    /// A control against main's: never wider or taller (half a point for rounding).
    static func noLarger(_ new: CGSize, than main: CGSize) -> Bool {
        new.width <= main.width + 0.5 && new.height <= main.height + 0.5
    }
}
