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
    /// The Marks switch: its 24 pt cap slot, 8, the word, 8, an 18 pt check room; 24 high.
    static func mainMarks(wordW: CGFloat) -> CGSize { CGSize(width: 24 + 8 + wordW + 8 + 18, height: 24) }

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
